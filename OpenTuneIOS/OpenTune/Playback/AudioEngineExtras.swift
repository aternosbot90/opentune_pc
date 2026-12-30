import Foundation
import Combine
import AVFoundation

// MARK: - Android -> iOS mapping
// playback/CrossfadeAudio.kt + CrossfadeAudioProcessor.kt
//     -> CrossfadePlayer (two AVAudioPlayerNodes + equal-power volume ramps;
//        Android overlaps a second ExoPlayer / holds a PCM tail inside one
//        stream — iOS equivalent is two nodes summed through a mixer).
// playback/EqualizerModels.kt (+ MusicService EQ section)
//     -> EqualizerEngine (AVAudioUnitEQ, 5 bands 60/230/910/3600/14000 Hz,
//        same millibel levels, presets and UserDefaults keys as Android).
// playback/automix/TrackFeatures.kt + TransitionPlanner.kt
//     -> AutomixAnalyzer / AutomixTransitionPlanner (lite pure-Swift version;
//        Android uses a native C++ DSP analyzer + WSOLA time-stretch).
// playback/queues/{Queue,ListQueue,EmptyQueue,YouTubeQueue,LocalAlbumRadio,
//                  LocalMixQueue,YouTubeAlbumRadio}.kt
//     -> OTQueue protocol + EmptyQueue/ListQueue/YouTubeQueue/LocalAlbumRadio/
//        LocalMixQueue/YouTubeAlbumRadio structs (SongItem instead of MediaItem).
// playback/SleepTimer.kt -> SleepTimerExact (minutes + exact end-of-song).
// playback/DownloadUtil.kt / utils/YTPlayerUtils.kt
//     -> local-file resolution only (DownloadManager.localFileURL); stream
//        format choice already lives in InnerTube.playerStream (mp4a only).
//
// iOS LIMITS (captioned, not silently dropped):
//  * AVAudioEngine can only play LOCAL files (downloaded/imported). It cannot
//    tap AVPlayer's streamed output, so crossfade + EQ + automix apply to
//    downloaded/local songs only; streamed songs keep using PlayerEngine
//    (AVPlayer) with no overlap/EQ — same restriction Android does not have
//    because ExoPlayer exposes its PCM pipeline (CrossfadeAudioProcessor).
//  * No system AudioEffect EQ/BassBoost/Virtualizer on iOS: bass boost is
//    approximated with the low-shelf band, virtualizer has no equivalent
//    (value stored under the Android key, no audible effect).
//  * Automix: no WSOLA time-stretch / beat-grid phase alignment; planner
//    returns overlap/fade timing only, executed as an equal-power crossfade.
//  * Background playback of AVAudioEngine needs the audio background mode
//    (already in Info.plist) and an active .playback session.

// MARK: - Equalizer (EqualizerModels.kt)

/// EqSettings from EqualizerModels.kt.
struct EqSettings {
    var enabled: Bool
    var bandLevelsMb: [Int]
    var outputGainEnabled: Bool
    var outputGainMb: Int
    var bassBoostEnabled: Bool
    var bassBoostStrength: Int      // 0...1000, Android BassBoost strength
    var virtualizerEnabled: Bool
    var virtualizerStrength: Int    // stored only — no iOS equivalent
}

/// EqCapabilities from EqualizerModels.kt (fixed 5-band iOS graph).
struct EqCapabilities {
    var bandCount: Int
    var minBandLevelMb: Int
    var maxBandLevelMb: Int
    var centerFreqHz: [Int]
    var systemPresets: [String]
}

/// AVAudioUnitEQ wrapper. Attach `eqNode` between a source/mixer and the
/// engine's main mixer; CrossfadePlayer already does this. Standalone use:
///   let eq = EqualizerEngine(); engine.attach(eq.eqNode)
///   engine.connect(playerNode, to: eq.eqNode, format: file.processingFormat)
///   engine.connect(eq.eqNode, to: engine.mainMixerNode, format: nil)
@MainActor
final class EqualizerEngine: ObservableObject {
    static let bandFreqHz = EqualizerStore.bandFreqHz   // [60, 230, 910, 3600, 14000]
    static let minMb = EqualizerStore.minMb             // -1500
    static let maxMb = EqualizerStore.maxMb             //  1500

    let eqNode = AVAudioUnitEQ(numberOfBands: EqualizerStore.bandFreqHz.count)
    @Published private(set) var settings: EqSettings

    var capabilities: EqCapabilities {
        EqCapabilities(bandCount: Self.bandFreqHz.count,
                       minBandLevelMb: Self.minMb,
                       maxBandLevelMb: Self.maxMb,
                       centerFreqHz: Self.bandFreqHz,
                       systemPresets: EqualizerStore.systemPresets.map(\.name))
    }

    init() {
        settings = Self.loadSettings()
        configureBands()
        apply(settings)
    }

    private func configureBands() {
        for (index, band) in eqNode.bands.enumerated() {
            band.filterType = index == 0 ? .lowShelf
                : index == eqNode.bands.count - 1 ? .highShelf : .parametric
            band.frequency = Float(Self.bandFreqHz[index])
            band.bandwidth = 1.0
            band.bypass = false
        }
    }

    /// Push settings into the AVAudioUnitEQ (millibels -> dB, clamped ±15 dB
    /// to match Android's band level range).
    func apply(_ newSettings: EqSettings) {
        settings = newSettings
        eqNode.bypass = !newSettings.enabled
        for (index, band) in eqNode.bands.enumerated() {
            var mb = index < newSettings.bandLevelsMb.count ? newSettings.bandLevelsMb[index] : 0
            // BassBoost approximation: extra low-shelf lift scaled from the
            // Android 0...1000 strength (max +6 dB at full strength).
            if index == 0, newSettings.bassBoostEnabled {
                mb += Int(Double(newSettings.bassBoostStrength) / 1000.0 * 600)
            }
            band.gain = Float(min(max(mb, Self.minMb), Self.maxMb)) / 100.0
        }
        eqNode.globalGain = newSettings.outputGainEnabled
            ? Float(min(max(newSettings.outputGainMb, -1500), 1500)) / 100.0 : 0
        // Virtualizer: no iOS equivalent — intentionally no audible change.
    }

    func apply(profile: EqProfile) {
        var updated = settings
        updated.bandLevelsMb = profile.bandLevelsMb
        updated.outputGainMb = profile.outputGainMb
        updated.bassBoostStrength = profile.bassBoostStrength
        updated.virtualizerStrength = profile.virtualizerStrength
        apply(updated)
        EqualizerStore.saveBands(profile.bandLevelsMb)
        UserDefaults.standard.set(profile.id, forKey: "equalizerSelectedProfileId")
    }

    func applyFlatPreset() {   // MusicService.applyEqFlatPreset
        apply(profile: EqProfile(id: "flat", name: "Flat",
                                 bandLevelsMb: [Int](repeating: 0, count: Self.bandFreqHz.count)))
    }

    func reloadFromDefaults() { apply(Self.loadSettings()) }

    static func loadSettings() -> EqSettings {
        EqSettings(
            enabled: Prefs.bool(PrefKey.equalizerEnabled),
            bandLevelsMb: EqualizerStore.loadBands(),
            outputGainEnabled: Prefs.bool("equalizerOutputGainEnabled"),
            outputGainMb: Prefs.int("equalizerOutputGainMb"),
            bassBoostEnabled: Prefs.bool("equalizerBassBoostEnabled"),
            bassBoostStrength: Prefs.int("equalizerBassBoostStrength"),
            virtualizerEnabled: Prefs.bool("equalizerVirtualizerEnabled"),
            virtualizerStrength: Prefs.int("equalizerVirtualizerStrength"))
    }
}

// MARK: - Crossfade player (CrossfadeAudio.kt / CrossfadeAudioProcessor.kt)

/// Two-node AVAudioEngine player for LOCAL/downloaded files with equal-power
/// crossfade, mirroring Android's overlap-player crossfade. Streaming songs
/// cannot use this (AVPlayer output is not tappable) — PlayerEngine remains
/// the streaming path and crossfade simply does not overlap there.
@MainActor
final class CrossfadePlayer: ObservableObject {
    static let shared = CrossfadePlayer()

    @Published private(set) var isPlaying = false
    @Published private(set) var isCrossfading = false
    @Published private(set) var currentURL: URL?
    @Published private(set) var duration: TimeInterval = 0

    let equalizer = EqualizerEngine()

    private let engine = AVAudioEngine()
    private let nodeA = AVAudioPlayerNode()
    private let nodeB = AVAudioPlayerNode()
    private let summingMixer = AVAudioMixerNode()
    private var graphFormat: AVAudioFormat?
    private var activeIsA = true
    private var activeFile: AVAudioFile?
    private var startFrame: AVAudioFramePosition = 0
    private var fadeTask: Task<Void, Never>?
    private var generation = 0

    /// Called when the active file plays to its natural end (no crossfade
    /// scheduled) — SleepTimerExact / queue advance hook.
    var onTrackEnded: (() -> Void)?

    var crossfadeDuration: TimeInterval {
        TimeInterval(Prefs.int(PrefKey.audioCrossfadeDuration))
    }

    private var activeNode: AVAudioPlayerNode { activeIsA ? nodeA : nodeB }
    private var idleNode: AVAudioPlayerNode { activeIsA ? nodeB : nodeA }

    private init() {
        engine.attach(nodeA)
        engine.attach(nodeB)
        engine.attach(summingMixer)
        engine.attach(equalizer.eqNode)
    }

    // MARK: Graph

    private func ensureGraph(format: AVAudioFormat) throws {
        if let graphFormat, graphFormat.isEqual(format), engine.isRunning { return }
        let wasRunning = engine.isRunning
        if wasRunning { engine.stop() }
        engine.disconnectNodeOutput(nodeA)
        engine.disconnectNodeOutput(nodeB)
        engine.disconnectNodeOutput(summingMixer)
        engine.disconnectNodeOutput(equalizer.eqNode)
        engine.connect(nodeA, to: summingMixer, format: format)
        engine.connect(nodeB, to: summingMixer, format: format)
        engine.connect(summingMixer, to: equalizer.eqNode, format: format)
        engine.connect(equalizer.eqNode, to: engine.mainMixerNode, format: format)
        graphFormat = format
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try AVAudioSession.sharedInstance().setActive(true)
        try engine.start()
    }

    // MARK: Transport

    /// Hard-start a local file (no fade), replacing whatever was playing.
    func play(fileURL: URL, startAt seconds: TimeInterval = 0) throws {
        fadeTask?.cancel()
        isCrossfading = false
        generation += 1
        let file = try AVAudioFile(forReading: fileURL)
        try ensureGraph(format: file.processingFormat)
        nodeA.stop(); nodeB.stop()
        activeIsA = true
        schedule(file: file, on: nodeA, startAt: seconds, generation: generation)
        nodeA.volume = 1
        nodeB.volume = 0
        nodeA.play()
        activeFile = file
        currentURL = fileURL
        duration = Double(file.length) / file.processingFormat.sampleRate
        isPlaying = true
        equalizer.reloadFromDefaults()
    }

    /// Convenience: play a downloaded/local SongItem. Returns false when the
    /// song is streaming-only (caller should fall back to PlayerEngine).
    @discardableResult
    func play(song: SongItem) -> Bool {
        guard let url = Self.localURL(for: song) else { return false }
        do { try play(fileURL: url); return true } catch { return false }
    }

    static func localURL(for song: SongItem) -> URL? {
        if let path = song.localFilePath, FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return DownloadManager.shared.localFileURL(for: song.id)
    }

    /// Equal-power crossfade into the next local file over `seconds`
    /// (defaults to the audioCrossfadeDuration preference). With duration 0
    /// or nothing playing this degrades to a hard start, like Android when
    /// crossfade is disabled.
    func crossfade(to fileURL: URL, duration seconds: TimeInterval? = nil) throws {
        let fade = seconds ?? crossfadeDuration
        guard isPlaying, fade > 0 else { try play(fileURL: fileURL); return }
        let file = try AVAudioFile(forReading: fileURL)
        try ensureGraph(format: file.processingFormat)
        generation += 1
        let gen = generation
        let outgoing = activeNode
        let incoming = idleNode
        incoming.stop()
        schedule(file: file, on: incoming, startAt: 0, generation: gen)
        incoming.volume = 0
        incoming.play()
        activeIsA.toggle()
        activeFile = file
        currentURL = fileURL
        duration = Double(file.length) / file.processingFormat.sampleRate
        isCrossfading = true
        fadeTask?.cancel()
        fadeTask = Task { [weak self] in
            let steps = max(1, Int(fade * 20))          // 50 ms ramp ticks
            for step in 1...steps {
                if Task.isCancelled { return }
                let t = Double(step) / Double(steps)
                // Equal-power curve (CrossfadeAudioProcessor fade shape):
                // out = cos(t*pi/2), in = sin(t*pi/2) keeps total power flat.
                outgoing.volume = Float(cos(t * .pi / 2))
                incoming.volume = Float(sin(t * .pi / 2))
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard let self, gen == self.generation else { return }
            outgoing.stop()
            outgoing.volume = 0
            incoming.volume = 1
            self.isCrossfading = false
        }
    }

    @discardableResult
    func crossfade(to song: SongItem, duration seconds: TimeInterval? = nil) -> Bool {
        guard let url = Self.localURL(for: song) else { return false }
        do { try crossfade(to: url, duration: seconds); return true } catch { return false }
    }

    func pause() {
        activeNode.pause()
        if isCrossfading { idleNode.pause() }
        isPlaying = false
    }

    func resume() {
        guard currentURL != nil else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        if !engine.isRunning { try? engine.start() }
        activeNode.play()
        isPlaying = true
    }

    func stop() {
        fadeTask?.cancel()
        generation += 1
        nodeA.stop(); nodeB.stop()
        isPlaying = false
        isCrossfading = false
        currentURL = nil
        activeFile = nil
        duration = 0
    }

    func seek(to seconds: TimeInterval) {
        guard let file = activeFile, let url = currentURL else { return }
        let wasPlaying = isPlaying
        fadeTask?.cancel()
        isCrossfading = false
        generation += 1
        activeNode.stop()
        schedule(file: file, on: activeNode, startAt: seconds, generation: generation)
        activeNode.volume = 1
        idleNode.stop()
        idleNode.volume = 0
        if wasPlaying { activeNode.play() }
        _ = url
    }

    var currentTime: TimeInterval {
        guard let nodeTime = activeNode.lastRenderTime,
              let playerTime = activeNode.playerTime(forNodeTime: nodeTime),
              playerTime.sampleRate > 0 else { return 0 }
        let elapsed = Double(playerTime.sampleTime) / playerTime.sampleRate
        let offset = activeFile.map { Double(startFrame) / $0.processingFormat.sampleRate } ?? 0
        return max(0, offset + elapsed)
    }

    var remainingTime: TimeInterval { max(0, duration - currentTime) }

    private func schedule(file: AVAudioFile, on node: AVAudioPlayerNode,
                          startAt seconds: TimeInterval, generation gen: Int) {
        let sampleRate = file.processingFormat.sampleRate
        let start = AVAudioFramePosition(max(0, seconds) * sampleRate)
        let frames = AVAudioFrameCount(max(0, file.length - start))
        startFrame = start
        guard frames > 0 else { return }
        node.scheduleSegment(file, startingFrame: start, frameCount: frames, at: nil,
                             completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in
                guard let self, gen == self.generation, !self.isCrossfading else { return }
                self.isPlaying = false
                self.onTrackEnded?()
            }
        }
    }
}

// MARK: - Automix lite (automix/TrackFeatures.kt + TransitionPlanner.kt)

/// Subset of TrackFeatures.Features the transition policy reads.
struct TrackFeaturesLite {
    var duration: Double = 0
    var bpm: Double = 0
    var beatInterval: Double = 0
    var beatConfidence: Double = 0
    var key: String = ""                 // e.g. "A minor"; "" = unknown
    var keyConfidence: Double = 0
    var audibleStartTime: Double = 0
    var introEndTime: Double = 0
    var outroStartTime: Double = 0
    var contentEndTime: Double = 0
    var mixInTime: Double = 0
    var mixOutTime: Double = 0
    var vocalProbability: Double = 0     // stub: no vocal model on iOS
    var energyCurve: [Double] = []       // RMS per 0.5 s window, 0...1
    var meanEnergy: Double = 0
}

/// Pure-Swift envelope/tempo/key estimation over a local file. Android runs
/// a native C++ analyzer (autocorrelation beat grid, chroma key, vocal mask);
/// this lite version does RMS envelope + onset autocorrelation for tempo and
/// a Goertzel chroma for key. Analysis is optional evidence, exactly like
/// Android: failures return nil and the planner degrades to a plain fade.
enum AutomixAnalyzer {
    static func analyze(fileURL: URL) async -> TrackFeaturesLite? {
        await Task.detached(priority: .utility) { analyzeSync(fileURL: fileURL) }.value
    }

    static func analyzeSync(fileURL: URL) -> TrackFeaturesLite? {
        guard let file = try? AVAudioFile(forReading: fileURL) else { return nil }
        let format = file.processingFormat
        let sampleRate = format.sampleRate
        guard sampleRate > 0, file.length > 0 else { return nil }
        let duration = Double(file.length) / sampleRate

        // Read mono-mixed samples in chunks; keep a decimated copy (~11 kHz,
        // same working rate as TrackFeatures.sampleRate) for tempo/key.
        let hop = max(1, Int(sampleRate / 11025))
        var decimated: [Float] = []
        decimated.reserveCapacity(Int(duration * 11025) + 1)
        let chunkFrames: AVAudioFrameCount = 65536
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkFrames)
        else { return nil }
        var frameIndex = 0
        while file.framePosition < file.length {
            buffer.frameLength = 0
            do { try file.read(into: buffer, frameCount: chunkFrames) } catch { break }
            guard buffer.frameLength > 0, let channels = buffer.floatChannelData else { break }
            let channelCount = Int(format.channelCount)
            for frame in 0..<Int(buffer.frameLength) {
                if frameIndex % hop == 0 {
                    var sum: Float = 0
                    for ch in 0..<channelCount { sum += channels[ch][frame] }
                    decimated.append(sum / Float(max(1, channelCount)))
                }
                frameIndex += 1
            }
        }
        guard decimated.count > 11025 else { return nil }
        let rate = sampleRate / Double(hop)

        // RMS energy curve, 0.5 s windows.
        let window = max(1, Int(rate * 0.5))
        var energy: [Double] = []
        var i = 0
        while i < decimated.count {
            let end = min(decimated.count, i + window)
            var sum = 0.0
            for j in i..<end { sum += Double(decimated[j]) * Double(decimated[j]) }
            energy.append(sqrt(sum / Double(max(1, end - i))))
            i = end
        }
        let peak = energy.max() ?? 0
        guard peak > 0.001 else { return nil }
        let normalized = energy.map { $0 / peak }
        let meanEnergy = normalized.reduce(0, +) / Double(max(1, normalized.count))

        // Audible bounds: first/last window above 5% of peak.
        let firstAudible = normalized.firstIndex { $0 > 0.05 } ?? 0
        let lastAudible = normalized.lastIndex { $0 > 0.05 } ?? (normalized.count - 1)
        let audibleStart = Double(firstAudible) * 0.5
        let contentEnd = min(duration, Double(lastAudible + 1) * 0.5)

        // Tempo: autocorrelation of the onset (positive energy diff) envelope
        // over lags for 60...180 BPM, windows are 0.5 s so use a finer 50 ms
        // envelope for the lag search.
        let (bpm, confidence) = estimateTempo(samples: decimated, rate: rate)
        let (key, keyConfidence) = estimateKey(samples: decimated, rate: rate)

        var features = TrackFeaturesLite()
        features.duration = duration
        features.bpm = bpm
        features.beatInterval = bpm > 0 ? 60.0 / bpm : 0
        features.beatConfidence = confidence
        features.key = key
        features.keyConfidence = keyConfidence
        features.audibleStartTime = audibleStart
        features.introEndTime = min(contentEnd, audibleStart + 8)
        features.outroStartTime = max(audibleStart, contentEnd - 12)
        features.contentEndTime = contentEnd
        features.mixInTime = audibleStart
        features.mixOutTime = max(audibleStart, contentEnd - 8)
        features.energyCurve = normalized
        features.meanEnergy = meanEnergy
        return features
    }

    private static func estimateTempo(samples: [Float], rate: Double) -> (bpm: Double, confidence: Double) {
        let hopSeconds = 0.05
        let window = max(1, Int(rate * hopSeconds))
        var envelope: [Double] = []
        var i = 0
        while i < samples.count {
            let end = min(samples.count, i + window)
            var sum = 0.0
            for j in i..<end { sum += abs(Double(samples[j])) }
            envelope.append(sum / Double(max(1, end - i)))
            i = end
        }
        guard envelope.count > 200 else { return (0, 0) }
        var onset = [Double](repeating: 0, count: envelope.count)
        for j in 1..<envelope.count { onset[j] = max(0, envelope[j] - envelope[j - 1]) }
        let mean = onset.reduce(0, +) / Double(onset.count)
        for j in onset.indices { onset[j] -= mean }

        // Lag range for 60...180 BPM in 50 ms hops: 0.333...1.0 s.
        let minLag = Int(0.333 / hopSeconds)
        let maxLag = min(Int(1.0 / hopSeconds), onset.count / 2)
        guard maxLag > minLag else { return (0, 0) }
        var bestLag = 0
        var bestScore = -Double.infinity
        var totalScore = 0.0
        for lag in minLag...maxLag {
            var score = 0.0
            for j in lag..<onset.count { score += onset[j] * onset[j - lag] }
            score /= Double(onset.count - lag)
            totalScore += max(0, score)
            if score > bestScore { bestScore = score; bestLag = lag }
        }
        guard bestLag > 0, bestScore > 0 else { return (0, 0) }
        let bpm = 60.0 / (Double(bestLag) * hopSeconds)
        let confidence = min(1, bestScore / max(1e-9, totalScore / Double(maxLag - minLag + 1)) / 4)
        return (bpm, confidence)
    }

    /// Crude chroma via Goertzel filters at the 12 pitch classes (octaves
    /// 3-5 folded), matched against Krumhansl major/minor profiles.
    private static func estimateKey(samples: [Float], rate: Double) -> (key: String, confidence: Double) {
        // Analyze up to 30 s from the middle to bound cost.
        let maxSamples = Int(rate * 30)
        let start = max(0, samples.count / 2 - maxSamples / 2)
        let slice = Array(samples[start..<min(samples.count, start + maxSamples)])
        guard slice.count > Int(rate) else { return ("", 0) }
        var chroma = [Double](repeating: 0, count: 12)
        for pitchClass in 0..<12 {
            for octave in 0..<3 {
                // A4 = 440 Hz = pitch class 9; midi note for C3 = 48.
                let midi = 48 + octave * 12 + pitchClass
                let freq = 440.0 * pow(2.0, Double(midi - 69) / 12.0)
                chroma[pitchClass] += goertzel(samples: slice, rate: rate, frequency: freq)
            }
        }
        let total = chroma.reduce(0, +)
        guard total > 0 else { return ("", 0) }
        for j in chroma.indices { chroma[j] /= total }
        let majorProfile = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
        let minorProfile = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        var best = (key: "", score: -Double.infinity)
        var secondScore = -Double.infinity
        for root in 0..<12 {
            for (profile, suffix) in [(majorProfile, " major"), (minorProfile, " minor")] {
                var score = 0.0
                for pc in 0..<12 { score += chroma[(root + pc) % 12] * profile[pc] }
                if score > best.score {
                    secondScore = best.score
                    best = (names[root] + suffix, score)
                } else if score > secondScore {
                    secondScore = score
                }
            }
        }
        let confidence = best.score > 0
            ? min(1, max(0, (best.score - secondScore) / best.score * 3)) : 0
        return (best.key, confidence)
    }

    private static func goertzel(samples: [Float], rate: Double, frequency: Double) -> Double {
        let omega = 2 * Double.pi * frequency / rate
        let coeff = 2 * cos(omega)
        var s0 = 0.0, s1 = 0.0, s2 = 0.0
        for sample in samples {
            s0 = Double(sample) + coeff * s1 - s2
            s2 = s1
            s1 = s0
        }
        let power = s1 * s1 + s2 * s2 - coeff * s1 * s2
        return sqrt(max(0, power)) / Double(samples.count)
    }
}

/// TransitionPlan subset (TransitionPlanner.kt): how long to overlap and
/// where the bass swap / fade sits. Execution is CrossfadePlayer's
/// equal-power ramp — no WSOLA tempo matching on iOS (captioned limit).
struct AutomixTransitionPlan {
    var overlapSeconds: Double
    var overlapBeats: Int
    var fadeSeconds: Double
    var bassSwapFraction: Double   // 0...1 through the overlap
    var style: String              // "automix" | "crossfade" | "cut"
    var reason: String
}

enum AutomixTransitionPlanner {
    /// Mirrors TransitionPolicy degradation: without confident tempo/key
    /// evidence on both sides, fall back to the user's plain crossfade.
    static func plan(from outgoing: TrackFeaturesLite?,
                     to incoming: TrackFeaturesLite?,
                     crossfadeSeconds: Double) -> AutomixTransitionPlan {
        guard Prefs.bool("audio_automix_enabled"),
              let outgoing, let incoming,
              outgoing.bpm > 0, incoming.bpm > 0,
              outgoing.beatConfidence > 0.3, incoming.beatConfidence > 0.3
        else {
            return AutomixTransitionPlan(
                overlapSeconds: crossfadeSeconds, overlapBeats: 0,
                fadeSeconds: crossfadeSeconds, bassSwapFraction: 0.5,
                style: crossfadeSeconds > 0 ? "crossfade" : "cut",
                reason: "no confident automix evidence — plain crossfade")
        }
        // Tempo ratio folded to the nearest octave (half/double time mixes).
        var ratio = incoming.bpm / outgoing.bpm
        while ratio > 1.414 { ratio /= 2 }
        while ratio < 0.707 { ratio *= 2 }
        let tempoGap = abs(ratio - 1)
        // 16 beats at the outgoing tempo, capped 4...16 s, shrunk when the
        // tempi disagree or the outgoing outro is short.
        var overlap = min(16, max(4, 16 * outgoing.beatInterval))
        if tempoGap > 0.08 { overlap = min(overlap, 8) }
        if tempoGap > 0.16 { overlap = min(overlap, 4) }
        let outroAvailable = outgoing.contentEndTime - outgoing.mixOutTime
        if outroAvailable > 0 { overlap = min(overlap, max(2, outroAvailable)) }
        let beats = outgoing.beatInterval > 0
            ? Int((overlap / outgoing.beatInterval).rounded()) : 0
        return AutomixTransitionPlan(
            overlapSeconds: overlap,
            overlapBeats: beats,
            fadeSeconds: overlap,
            bassSwapFraction: 0.5,
            style: "automix",
            reason: "tempo \(Int(outgoing.bpm))->\(Int(incoming.bpm)) BPM, key \(outgoing.key)->\(incoming.key)")
    }
}

// MARK: - Queues (playback/queues/*.kt)

/// Queue.Status from Queue.kt (MediaItem -> SongItem).
struct OTQueueStatus {
    var title: String?
    var items: [SongItem]
    var mediaItemIndex: Int
    var position: TimeInterval = 0

    func filterExplicit(enabled: Bool = true) -> OTQueueStatus {
        guard enabled else { return self }
        var copy = self
        copy.items = items.filter { !$0.explicit }
        return copy
    }
}

/// Queue interface from Queue.kt. Reference-box state lets the Android
/// class-shaped queues (continuation tokens) stay Swift structs.
protocol OTQueue {
    var preloadItem: SongItem? { get }
    func getInitialStatus() async throws -> OTQueueStatus
    func hasNextPage() -> Bool
    func nextPage() async throws -> [SongItem]
}

/// EmptyQueue.kt
struct EmptyQueue: OTQueue {
    var preloadItem: SongItem? { nil }
    func getInitialStatus() async throws -> OTQueueStatus {
        OTQueueStatus(title: nil, items: [], mediaItemIndex: -1)
    }
    func hasNextPage() -> Bool { false }
    func nextPage() async throws -> [SongItem] { [] }
}

/// ListQueue.kt
struct ListQueue: OTQueue {
    var title: String?
    var items: [SongItem]
    var startIndex: Int = 0
    var position: TimeInterval = 0
    var preloadItem: SongItem? { nil }
    func getInitialStatus() async throws -> OTQueueStatus {
        OTQueueStatus(title: title, items: items,
                      mediaItemIndex: startIndex, position: position)
    }
    func hasNextPage() -> Bool { false }
    func nextPage() async throws -> [SongItem] { [] }  // Android throws; iOS returns empty
}

/// YouTubeQueue.kt — radio/up-next with continuation paging.
/// iOS InnerTube.next has no continuation token surface yet, so nextPage
/// re-queries radio from the last item and de-duplicates (same user-visible
/// behavior: endless related songs).
struct YouTubeQueue: OTQueue {
    private final class State {
        var seenIds: Set<String> = []
        var lastVideoId: String?
        var loaded = false
    }
    var videoId: String
    var playlistId: String?
    var preloadItem: SongItem?
    private let state = State()

    init(videoId: String, playlistId: String? = nil, preloadItem: SongItem? = nil) {
        self.videoId = videoId
        self.playlistId = playlistId
        self.preloadItem = preloadItem
    }

    static func radio(song: SongItem) -> YouTubeQueue {
        YouTubeQueue(videoId: song.id, playlistId: "RDAMVM\(song.id)", preloadItem: song)
    }

    func getInitialStatus() async throws -> OTQueueStatus {
        let songs = try await InnerTube.shared.next(videoId: videoId, playlistId: playlistId)
        state.loaded = true
        state.seenIds = Set(songs.map(\.id))
        state.lastVideoId = songs.last?.id ?? videoId
        let index = songs.firstIndex { $0.id == videoId } ?? 0
        return OTQueueStatus(title: nil, items: songs, mediaItemIndex: index)
    }

    func hasNextPage() -> Bool { state.loaded }

    func nextPage() async throws -> [SongItem] {
        guard let seed = state.lastVideoId else { return [] }
        let songs = try await InnerTube.shared.next(videoId: seed, playlistId: "RDAMVM\(seed)")
        let fresh = songs.filter { !state.seenIds.contains($0.id) }
        state.seenIds.formUnion(fresh.map(\.id))
        state.lastVideoId = fresh.last?.id ?? seed
        return fresh
    }
}

/// LocalAlbumRadio.kt — album songs first, then radio continuation.
struct LocalAlbumRadio: OTQueue {
    private final class State { var radioLoaded = false; var seenIds: Set<String> = [] }
    var albumTitle: String
    var songs: [SongItem]
    var startIndex: Int = 0
    var preloadItem: SongItem? { nil }
    private let state = State()

    func getInitialStatus() async throws -> OTQueueStatus {
        state.seenIds = Set(songs.map(\.id))
        return OTQueueStatus(title: albumTitle, items: songs, mediaItemIndex: startIndex)
    }

    func hasNextPage() -> Bool { !state.radioLoaded }

    func nextPage() async throws -> [SongItem] {
        guard !state.radioLoaded, let seed = songs.last else { return [] }
        state.radioLoaded = true
        let related = try await InnerTube.shared.next(
            videoId: seed.id, playlistId: "RDAMVM\(seed.id)")
        return related.filter { !state.seenIds.contains($0.id) }
    }
}

/// YouTubeAlbumRadio.kt — online album songs, then radio continuation.
struct YouTubeAlbumRadio: OTQueue {
    private final class State {
        var albumSongs: [SongItem] = []
        var radioLoaded = false
    }
    var browseId: String
    var preloadItem: SongItem? { nil }
    private let state = State()

    func getInitialStatus() async throws -> OTQueueStatus {
        let page = try await InnerTube.shared.album(browseId: browseId)
        state.albumSongs = page.songs
        return OTQueueStatus(title: page.album.title, items: page.songs, mediaItemIndex: 0)
    }

    func hasNextPage() -> Bool { !state.radioLoaded }

    func nextPage() async throws -> [SongItem] {
        guard !state.radioLoaded, let seed = state.albumSongs.last else { return [] }
        state.radioLoaded = true
        let albumIds = Set(state.albumSongs.map(\.id))
        let related = try await InnerTube.shared.next(
            videoId: seed.id, playlistId: "RDAMVM\(seed.id)")
        return related.filter { !albumIds.contains($0.id) }
    }
}

/// LocalMixQueue.kt — mix from a playlist's related songs, falling back to
/// YouTube next/related of the seed song. Related lookup is injected
/// (SwiftData RelatedSongMap query lives in the library layer).
struct LocalMixQueue: OTQueue {
    var playlistSongIds: [String]
    var relatedSongs: [SongItem] = []
    var maxMixSize: Int = 50
    var preloadItem: SongItem? { nil }

    func getInitialStatus() async throws -> OTQueueStatus {
        let playlistIds = Set(playlistSongIds)
        var seen = Set<String>()
        let localMix = relatedSongs.filter {
            !playlistIds.contains($0.id) && seen.insert($0.id).inserted
        }
        if !localMix.isEmpty {
            return OTQueueStatus(title: "Mix from Playlist",
                                 items: Array(localMix.prefix(maxMixSize)),
                                 mediaItemIndex: 0)
        }
        guard let seed = playlistSongIds.first else {
            return OTQueueStatus(title: "Mix from Playlist", items: [], mediaItemIndex: 0)
        }
        let next = (try? await InnerTube.shared.next(videoId: seed)) ?? []
        var onlineSeen = Set<String>()
        let onlineMix = next.filter {
            !playlistIds.contains($0.id) && onlineSeen.insert($0.id).inserted
        }
        return OTQueueStatus(title: "Mix from Playlist",
                             items: Array(onlineMix.prefix(maxMixSize)),
                             mediaItemIndex: 0)
    }

    func hasNextPage() -> Bool { false }
    func nextPage() async throws -> [SongItem] { [] }
}

// MARK: - Sleep timer exact (SleepTimer.kt)

/// SleepTimer.kt: start(minute) with minute == -1 meaning pause-when-song-
/// ends. PlayerEngine.setSleepTimer only handles minutes; this adds the
/// exact end-of-song mode (Android onMediaItemTransition / STATE_ENDED)
/// for both the AVPlayer path (PlayerEngine) and CrossfadePlayer.
@MainActor
final class SleepTimerExact: ObservableObject {
    static let shared = SleepTimerExact()

    @Published private(set) var triggerTime: Date?
    @Published private(set) var pauseWhenSongEnd = false
    var isActive: Bool { triggerTime != nil || pauseWhenSongEnd }

    private var task: Task<Void, Never>?

    /// minute == -1 -> pause at end of current song (Android semantics).
    func start(minute: Int) {
        clear()
        if minute == -1 {
            pauseWhenSongEnd = true
            watchSongEnd()
        } else if minute > 0 {
            triggerTime = Date().addingTimeInterval(TimeInterval(minute * 60))
            task = Task { [weak self] in
                try? await Task.sleep(for: .seconds(minute * 60))
                guard !Task.isCancelled else { return }
                self?.fire()
            }
        }
    }

    func startEndOfSong() { start(minute: -1) }

    func clear() {
        task?.cancel()
        task = nil
        pauseWhenSongEnd = false
        triggerTime = nil
    }

    private func fire() {
        PlayerEngine.shared.pause()
        CrossfadePlayer.shared.pause()
        triggerTime = nil
        pauseWhenSongEnd = false
        task = nil
    }

    /// Polls whichever engine is playing; fires exactly when the current
    /// song ends or transitions (seek-safe: remaining time is recomputed
    /// every tick, so scrubbing never fires early/late).
    private func watchSongEnd() {
        let startSongId = PlayerEngine.shared.currentSong?.id
        let startURL = CrossfadePlayer.shared.currentURL
        task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard let self, self.pauseWhenSongEnd else { return }
                let engine = PlayerEngine.shared
                let crossfade = CrossfadePlayer.shared
                if crossfade.isPlaying || crossfade.currentURL != nil {
                    if crossfade.currentURL != startURL || crossfade.remainingTime <= 0.05 {
                        self.fire(); return
                    }
                } else if engine.currentSong != nil {
                    let transitioned = engine.currentSong?.id != startSongId
                    let ended = engine.duration > 0
                        && engine.currentTime >= engine.duration - 0.05
                    if transitioned || ended {
                        self.fire(); return
                    }
                }
            }
        }
    }
}
