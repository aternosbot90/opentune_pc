// PlaybackExtras.swift — Batch 5B line-by-line port (OpenTune Android -> iOS)
// Source files (Kotlin lines):
//   playback/CrossfadeAudio.kt (694)
//   playback/CrossfadeAudioProcessor.kt (498)
//   playback/EqualizerModels.kt (58)
//   playback/DownloadUtil.kt (470)
//   playback/ExoDownloadService.kt (236)
//   playback/automix/AnalysisStore.kt (267)
//   playback/automix/AudioDecoder.kt (425)
//   playback/automix/LocalAudioSource.kt (127)
//   playback/automix/MixAnalyzer.kt (227)
//   playback/automix/StreamAudioSource.kt (95)
//   playback/automix/TrackAnalysis.kt (168)
//   playback/automix/TrackFeatures.kt (188)
//   playback/automix/TransitionFilterProcessor.kt (292)
//   playback/automix/TransitionPlanner.kt (1093)
//   playback/automix/TransitionPolicy.kt (468)
//   playback/automix/VersionAligner.kt (80)
// Total: 16 files, 5386 Kotlin lines.
// iOS limits captioned inline: AVPlayer has no PCM tap/EQ insert (streamed
// crossfade = dual-player volume ramps; true PCM fade/EQ/filter only for
// local/downloaded files via AVAudioEngine), no foreground download service,
// no Virtualizer, opus/webm undecodable by AVFoundation.

import Foundation
import AVFoundation
import Combine
import CoreMedia
import AudioToolbox
// MARK: - playback/CrossfadeAudio.kt + CrossfadeAudioProcessor.kt + EqualizerModels.kt
//         + DownloadUtil.kt + ExoDownloadService.kt  (literal replica, iOS 17)
//
// CAPTIONS / iOS limitations (things Android/ExoPlayer does that iOS cannot):
//  * ExoPlayer exposes a PCM pipeline (CrossfadeAudioProcessor) and two simultaneous
//    players with sample-accurate volume. AVPlayer (streamed/HLS/remote media) exposes
//    NO PCM tap and NO per-stream EQ: streamed crossfade/EQ can only be approximated by
//    ramping AVPlayer.volume on two AVPlayers (OTCrossfadeAudio + adapter below).
//    True PCM fade + AVAudioUnitEQ is only possible for LOCAL files via AVAudioEngine
//    (OTCrossfadeLocalFileEngine / OTEqualizerEngine below).
//  * Android android.media.audiofx.Equalizer/BassBoost/Virtualizer/LoudnessEnhancer are
//    system effects on an audio session; iOS has no session-wide effects. EQ here is an
//    AVAudioUnitEQ node in a local-file AVAudioEngine graph only. Virtualizer has no
//    AVFoundation equivalent (stored, not applied). BassBoost strength 0...1000 has no
//    dB mapping in the Kotlin source; the mapping below is an approximation, labelled.
//  * Android EQ "system presets" are device-provided (Equalizer.getPresetName/usePreset);
//    NO preset names or band levels are hardcoded anywhere in the Kotlin source, so none
//    are invented here. Only "flat" (all bands 0 mB) and custom EqProfiles are exact.
//  * ExoDownloadService is a foreground Service with a progress notification + actions.
//    iOS has no foreground service; background URLSession (system-managed, may defer /
//    throttle, wakes app via handleEventsForBackgroundURLSession in the app delegate,
//    which lives outside this fragment) is the equivalent. Notification actions
//    (pause/resume/cancel/cancel-all) are modelled as OTDownloadService actions only.
//  * Media3 DownloadManager cache (CacheDataSource/ResolvingDataSource, playerCache
//    reuse, customCacheKey) has no iOS equivalent; downloads land as plain files and
//    AVPlayer cannot play from a Media3-style cache. Stream-URL resolution
//    (YTPlayerUtils.playerResponseForPlayback) is injected as a closure.
//  * iOS AVPlayer cannot decode opus/webm (itag 251); avoidCodecs is therefore always
//    ["opus"] here, whereas Android only avoids opus when MediaCodecList lacks it.

// MARK: - CrossfadeAudio.kt : value types replacing MediaItem / Player constants

/// Minimal stand-in for the parts of MediaItem CrossfadeAudio reads:
/// mediaId, metadata.album.id / metadata.album.title, mediaMetadata.albumTitle.
struct OTCrossfadeItem: Equatable {
    var mediaId: String
    var albumId: String? = nil
    var albumTitle: String? = nil
    var mediaAlbumTitle: String? = nil
}

/// Player.State (only the states CrossfadeAudio branches on).
enum OTCrossfadePlaybackState: Int {
    case idle = 1       // Player.STATE_IDLE
    case buffering = 2  // Player.STATE_BUFFERING
    case ready = 3      // Player.STATE_READY
    case ended = 4      // Player.STATE_ENDED
}

enum OTCrossfadeTransitionReason: Int {
    case `repeat` = 0          // Player.MEDIA_ITEM_TRANSITION_REASON_REPEAT
    case auto = 1              // Player.MEDIA_ITEM_TRANSITION_REASON_AUTO
    case seek = 2              // Player.MEDIA_ITEM_TRANSITION_REASON_SEEK
    case playlistChanged = 3   // Player.MEDIA_ITEM_TRANSITION_REASON_PLAYLIST_CHANGED
}

/// The exact ExoPlayer surface CrossfadeAudio uses. Times are milliseconds;
/// durationMs == OTCrossfadeAudio.timeUnset mirrors C.TIME_UNSET,
/// index == OTCrossfadeAudio.indexUnset mirrors C.INDEX_UNSET.
protocol OTCrossfadePlayer: AnyObject {
    var playWhenReady: Bool { get set }
    var isPlaying: Bool { get }
    var playbackState: OTCrossfadePlaybackState { get }
    var durationMs: Int64 { get }
    var currentPositionMs: Int64 { get }
    var bufferedPositionMs: Int64 { get }
    var totalBufferedDurationMs: Int64 { get }
    var repeatModeOne: Bool { get }              // player.repeatMode == REPEAT_MODE_ONE
    var currentMediaItemIndex: Int { get }
    var nextMediaItemIndex: Int { get }
    var mediaItemCount: Int { get }
    var currentMediaItem: OTCrossfadeItem? { get }
    var volume: Float { get set }
    func mediaItem(at index: Int) -> OTCrossfadeItem?
    func setMediaItem(_ item: OTCrossfadeItem)
    func clearMediaItems()
    func prepare()
    func play()
    func pause()
    func stop()
    func seek(toPositionMs positionMs: Int64)
    func seek(toIndex index: Int, positionMs: Int64)
    func release()
}

/// AVPlayer-backed OTCrossfadePlayer (streamed or local). Volume ramps only;
/// see the streamed-limitation caption at the top of this fragment.
final class OTCrossfadeAVPlayerAdapter: OTCrossfadePlayer {
    let player: AVPlayer
    /// Queue the adapter reports indices/items from; urls[i] backs items[i].
    var items: [OTCrossfadeItem] = []
    var urls: [URL?] = []
    var currentIndex: Int = 0
    var repeatModeOne: Bool = false
    private var stopped = false

    init(player: AVPlayer = AVPlayer()) { self.player = player }

    var playWhenReady: Bool {
        get { player.rate != 0 || player.timeControlStatus == .waitingToPlayAtSpecifiedRate }
        set { if newValue { player.play() } else { player.pause() } }
    }
    var isPlaying: Bool { player.timeControlStatus == .playing }
    var playbackState: OTCrossfadePlaybackState {
        if stopped || player.currentItem == nil { return .idle }
        if let item = player.currentItem, item.status == .readyToPlay {
            let d = item.duration.seconds, p = player.currentTime().seconds
            if d.isFinite, d > 0, p >= d - 0.05 { return .ended }
            return .ready
        }
        return .buffering
    }
    var durationMs: Int64 {
        guard let s = player.currentItem?.duration.seconds, s.isFinite, s > 0 else {
            return OTCrossfadeAudio.timeUnset
        }
        return Int64(s * 1000)
    }
    var currentPositionMs: Int64 {
        let s = player.currentTime().seconds
        return s.isFinite ? Int64(max(0, s) * 1000) : 0
    }
    var bufferedPositionMs: Int64 {
        guard let range = player.currentItem?.loadedTimeRanges.first?.timeRangeValue else { return 0 }
        let end = range.start.seconds + range.duration.seconds
        return end.isFinite ? Int64(max(0, end) * 1000) : 0
    }
    var totalBufferedDurationMs: Int64 { max(0, bufferedPositionMs - currentPositionMs) }
    var currentMediaItemIndex: Int { items.isEmpty ? OTCrossfadeAudio.indexUnset : currentIndex }
    var nextMediaItemIndex: Int {
        currentIndex + 1 < items.count ? currentIndex + 1 : OTCrossfadeAudio.indexUnset
    }
    var mediaItemCount: Int { items.count }
    var currentMediaItem: OTCrossfadeItem? { mediaItem(at: currentIndex) }
    var volume: Float {
        get { player.volume }
        set { player.volume = newValue }
    }
    func mediaItem(at index: Int) -> OTCrossfadeItem? {
        items.indices.contains(index) ? items[index] : nil
    }
    func setMediaItem(_ item: OTCrossfadeItem) {
        stopped = false
        if let idx = items.firstIndex(where: { $0.mediaId == item.mediaId }) { currentIndex = idx }
        if urls.indices.contains(currentIndex), let url = urls[currentIndex] {
            player.replaceCurrentItem(with: AVPlayerItem(url: url))
        }
    }
    func clearMediaItems() { player.replaceCurrentItem(with: nil) }
    func prepare() { player.currentItem?.preferredForwardBufferDuration = 0 }
    func play() { stopped = false; player.play() }
    func pause() { player.pause() }
    func stop() { stopped = true; player.pause(); seek(toPositionMs: 0) }
    func seek(toPositionMs positionMs: Int64) {
        player.seek(to: .init(seconds: Double(positionMs) / 1000, preferredTimescale: 600))
    }
    func seek(toIndex index: Int, positionMs: Int64) {
        if index != currentIndex, let item = mediaItem(at: index) { setMediaItem(item) }
        seek(toPositionMs: positionMs)
    }
    func release() { player.pause(); player.replaceCurrentItem(with: nil) }
}

// MARK: - CrossfadeAudio.kt

/// Literal port of internal class CrossfadeAudio. MutableStateFlow<T> becomes
/// CurrentValueSubject<T, Never> (`.value` reads/writes identically).
/// MusicDatabase.format(mediaId) loudness lookup becomes `fetchNormalizeFactor`
/// (default 1); use OTCrossfadeAudio.normalizeFactor(...) for the exact math.
/// isGaplessAlbumEnabled default in Kotlin reads PreferenceStore
/// AudioCrossfadeGaplessKey || AudioAutomixKey (both default false); the caller
/// injects the equivalent preference read here.
@MainActor
final class OTCrossfadeAudio {
    nonisolated static let indexUnset = -1                 // C.INDEX_UNSET
    nonisolated static let timeUnset: Int64 = Int64.min + 1 // C.TIME_UNSET
    nonisolated static let minDurationSeconds = 0          // MIN_DURATION_SECONDS
    nonisolated static let maxDurationSeconds = 12         // MAX_DURATION_SECONDS

    private let player: any OTCrossfadePlayer
    private let crossfadeDurationMs: CurrentValueSubject<Int, Never>
    private let playbackFadeFactor: CurrentValueSubject<Float, Never>
    private let playerVolume: CurrentValueSubject<Float, Never>
    private let audioFocusVolumeFactor: CurrentValueSubject<Float, Never>
    private let audioNormalizationEnabled: CurrentValueSubject<Bool, Never>
    private let maxSafeGainFactor: Float
    private let overlapPlayerFactory: () -> any OTCrossfadePlayer
    private let onCrossfadeStart: (OTCrossfadeItem) -> Void
    private let isGaplessAlbumEnabled: () -> Bool
    private let fetchNormalizeFactor: (String) async -> Float

    // Loop state
    private var loopTask: Task<Void, Never>?
    private var isPaused = false
    private var pauseStartElapsedMs: Int64 = 0
    // Overlap player state
    private var overlapPlayer: (any OTCrossfadePlayer)?
    private var overlapPrimedIndex: Int = OTCrossfadeAudio.indexUnset
    private var overlapPrimedMediaId: String?
    private var crossfadeActive = false
    private var crossfadeTargetIndex: Int = OTCrossfadeAudio.indexUnset
    private var crossfadeTargetMediaId: String?
    private var crossfadeStartElapsedMs: Int64 = 0
    private var crossfadeActiveDurationMs: Int = 0
    private var overlapNormalizeFactor: Float = 1
    // Handoff state
    private var handoffActive = false
    private var handoffStartElapsedMs: Int64 = 0
    private var handoffDurationMs: Int = 0
    private var handoffTargetPositionMs: Int64 = 0
    private var handoffLastSyncSeekElapsedMs: Int64 = 0
    private var handoffSeekIssued = false
    private var handoffRampStarted = false
    // Handoff constants (exact)
    private let handoffReseekMinIntervalMs: Int64 = 180
    private let handoffDriftCorrectionThresholdMs: Int64 = 220
    private let handoffRampStartDriftToleranceMs: Int64 = 120
    private let handoffTimeoutMs: Int64 = 5000

    init(player: any OTCrossfadePlayer,
         crossfadeDurationMs: CurrentValueSubject<Int, Never>,
         playbackFadeFactor: CurrentValueSubject<Float, Never>,
         playerVolume: CurrentValueSubject<Float, Never>,
         audioFocusVolumeFactor: CurrentValueSubject<Float, Never>,
         audioNormalizationEnabled: CurrentValueSubject<Bool, Never>,
         maxSafeGainFactor: Float,
         overlapPlayerFactory: @escaping () -> any OTCrossfadePlayer,
         onCrossfadeStart: @escaping (OTCrossfadeItem) -> Void = { _ in },
         isGaplessAlbumEnabled: @escaping () -> Bool = { false },
         fetchNormalizeFactor: @escaping (String) async -> Float = { _ in 1 }) {
        self.player = player
        self.crossfadeDurationMs = crossfadeDurationMs
        self.playbackFadeFactor = playbackFadeFactor
        self.playerVolume = playerVolume
        self.audioFocusVolumeFactor = audioFocusVolumeFactor
        self.audioNormalizationEnabled = audioNormalizationEnabled
        self.maxSafeGainFactor = maxSafeGainFactor
        self.overlapPlayerFactory = overlapPlayerFactory
        self.onCrossfadeStart = onCrossfadeStart
        self.isGaplessAlbumEnabled = isGaplessAlbumEnabled
        self.fetchNormalizeFactor = fetchNormalizeFactor
    }

    /// SystemClock.elapsedRealtime()
    nonisolated private static func elapsedRealtimeMs() -> Int64 {
        Int64(ProcessInfo.processInfo.systemUptime * 1000)
    }

    /// fadeMs + 2s, clamped 3s...10s (exact).
    private func requiredStartBufferMs(fadeMs: Int) -> Int64 {
        min(max(Int64(fadeMs) + 2_000, 3_000), 10_000)
    }

    // Public API
    func isCrossfading() -> Bool { crossfadeActive }

    func start() { // Kotlin: start(scope)
        if loopTask != nil, !(loopTask!.isCancelled) { return }
        loopTask = Task { [weak self] in await self?.runLoop() }
    }

    func onMediaItemTransition(mediaItem: OTCrossfadeItem?, reason: Int) {
        handleMediaItemTransition(mediaItem: mediaItem, reason: reason)
    }

    func onPlaybackStateChanged(_ playbackState: OTCrossfadePlaybackState) {
        if playbackState == .idle || playbackState == .ended { stop(resetMainFade: true) }
    }

    func stop(resetMainFade: Bool) { stopOverlapCrossfade(resetMainFade: resetMainFade) }

    func release() {
        loopTask?.cancel(); loopTask = nil
        stopOverlapCrossfade(resetMainFade: true)
        overlapPlayer?.release()
        overlapPlayer = nil
    }

    private func sleepMs(_ ms: UInt64) async {
        try? await Task.sleep(nanoseconds: ms * 1_000_000)
    }

    // Main loop (delays 250/150/100/50 ms exact)
    private func runLoop() async {
        while !Task.isCancelled {
            let fadeMs = crossfadeDurationMs.value
            if fadeMs <= 0 {
                stopOverlapCrossfade(resetMainFade: true); await sleepMs(250); continue
            }
            if !player.playWhenReady {
                if crossfadeActive || handoffActive {
                    if !isPaused {
                        isPaused = true
                        pauseStartElapsedMs = Self.elapsedRealtimeMs()
                        overlapPlayer?.playWhenReady = false
                    }
                } else { stopOverlapCrossfade(resetMainFade: true) }
                await sleepMs(150); continue
            } else if isPaused {
                isPaused = false
                let pauseDuration = max(0, Self.elapsedRealtimeMs() - pauseStartElapsedMs)
                if crossfadeActive { crossfadeStartElapsedMs += pauseDuration }
                if handoffActive { handoffStartElapsedMs += pauseDuration }
                if let overlap = overlapPlayer { overlap.playWhenReady = true; overlap.play() }
            }
            if handoffActive { updateVolumes(); await sleepMs(50); continue }
            if !crossfadeActive && (player.playbackState != .ready || !player.isPlaying) {
                stopOverlapCrossfade(resetMainFade: true); await sleepMs(150); continue
            }
            let durationMs = player.durationMs
            let positionMs = max(0, player.currentPositionMs)
            let nextIndex = player.nextMediaItemIndex
            let effectiveFadeMs = Self.calculateActiveCrossfadeDuration(
                configuredFadeMs: fadeMs, remainingMs: Int64(fadeMs),
                trackDurationMs: durationMs,
                incomingDurationMs: overlapPlayer?.durationMs ?? Self.timeUnset)
            if player.repeatModeOne { // no crossfade in repeat-one
                stopOverlapCrossfade(resetMainFade: true); await sleepMs(150); continue
            }
            if !crossfadeActive && (nextIndex == Self.indexUnset || durationMs <= 0 || durationMs == Self.timeUnset) {
                stopOverlapCrossfade(resetMainFade: true); await sleepMs(150); continue
            }
            // Gapless-album skip
            if !crossfadeActive && nextIndex != Self.indexUnset {
                let currentItem = player.mediaItem(at: player.currentMediaItemIndex)
                let nextItem = player.mediaItem(at: nextIndex)
                if let c = currentItem, let n = nextItem, isGaplessAlbumTransition(current: c, target: n) {
                    unprimeOverlap(); await sleepMs(150); continue
                }
            }
            if crossfadeActive {
                let targetId = crossfadeTargetMediaId
                let currentId = player.currentMediaItem?.mediaId
                let onTarget = !(targetId ?? "").isEmpty && targetId == currentId
                if !onTarget && (nextIndex == Self.indexUnset || durationMs <= 0 || durationMs == Self.timeUnset) {
                    stopOverlapCrossfade(resetMainFade: true); await sleepMs(150); continue
                }
                let remainingMs = max(0, durationMs - positionMs)
                let tooFarFromEnd = !onTarget && remainingMs > Int64(effectiveFadeMs) + 2000
                let nextChanged = !onTarget && crossfadeTargetIndex != Self.indexUnset && nextIndex != crossfadeTargetIndex
                if tooFarFromEnd || nextChanged {
                    stopOverlapCrossfade(resetMainFade: true); await sleepMs(100); continue
                }
                updateVolumes(); await sleepMs(50); continue
            }
            let remainingMs = max(0, durationMs - positionMs)
            let preloadWindowMs = Int64(effectiveFadeMs) + 1200
            if remainingMs >= 1 && remainingMs <= preloadWindowMs {
                await primeOverlapForNext(nextIndex: nextIndex)
            } else { unprimeOverlap() }
            if overlapPrimedIndex == nextIndex && remainingMs >= 1 && remainingMs <= Int64(effectiveFadeMs) {
                if let overlap = overlapPlayer,
                   hasEnoughBuffer(overlap, minMs: requiredStartBufferMs(fadeMs: effectiveFadeMs)) {
                    beginOverlapCrossfade(fadeMs: effectiveFadeMs, remainingMs: remainingMs)
                }
                await sleepMs(50); continue
            }
            if playbackFadeFactor.value != 1 { playbackFadeFactor.value = 1 }
            await sleepMs(100)
        }
    }

    private func hasEnoughBuffer(_ targetPlayer: any OTCrossfadePlayer, minMs: Int64) -> Bool {
        if minMs <= 0 { return true }
        if targetPlayer.playbackState != .ready { return false }
        let duration = targetPlayer.durationMs
        if max(0, targetPlayer.totalBufferedDurationMs) >= minMs { return true }
        return duration != Self.timeUnset && targetPlayer.bufferedPositionMs >= duration - 150
    }

    func isGaplessAlbumTransition(current: OTCrossfadeItem, target: OTCrossfadeItem) -> Bool {
        Self.isGaplessAlbumTransition(current: current, target: target,
                                      isGaplessAlbumEnabled: isGaplessAlbumEnabled())
    }

    private func primeOverlapForNext(nextIndex: Int) async {
        guard let nextItem = player.mediaItem(at: nextIndex) else { return }
        let nextMediaId = nextItem.mediaId
        if overlapPrimedIndex == nextIndex && overlapPrimedMediaId == nextMediaId { return }
        stopOverlapCrossfade(resetMainFade: false)
        let overlap = ensureOverlapPlayer()
        overlap.clearMediaItems()
        overlap.setMediaItem(nextItem)
        overlap.prepare()
        overlap.playWhenReady = false
        overlap.volume = 0
        overlapNormalizeFactor = audioNormalizationEnabled.value
            ? await fetchNormalizeFactor(nextMediaId) : 1
        overlapPrimedIndex = nextIndex
        overlapPrimedMediaId = nextMediaId
    }

    private func unprimeOverlap() {
        if crossfadeActive { return }
        if overlapPrimedIndex == Self.indexUnset && overlapPrimedMediaId == nil { return }
        stopOverlapCrossfade(resetMainFade: false)
    }

    private func beginOverlapCrossfade(fadeMs: Int, remainingMs: Int64) {
        guard let overlap = overlapPlayer else { return }
        let targetIndex = overlapPrimedIndex
        if targetIndex != Self.indexUnset && targetIndex < player.mediaItemCount,
           let item = player.mediaItem(at: targetIndex) { onCrossfadeStart(item) }
        crossfadeActive = true
        crossfadeStartElapsedMs = Self.elapsedRealtimeMs()
        crossfadeActiveDurationMs = Self.calculateActiveCrossfadeDuration(
            configuredFadeMs: fadeMs, remainingMs: remainingMs,
            trackDurationMs: player.durationMs, incomingDurationMs: overlap.durationMs)
        crossfadeTargetIndex = overlapPrimedIndex
        crossfadeTargetMediaId = overlapPrimedMediaId
        overlap.seek(toPositionMs: 0)
        overlap.playWhenReady = true
        overlap.play()
    }

    /// Equal-power volumes applied directly to two players (exact clamps).
    private func applyEqualPowerVolumes(t: Float, baseVolume: Float,
                                        outgoing: any OTCrossfadePlayer,
                                        incoming: any OTCrossfadePlayer) {
        let (outgoingFactor, incomingFactor) = Self.calculateEqualPowerVolumes(t: t)
        outgoing.volume = min(max(baseVolume * outgoingFactor, 0), maxSafeGainFactor)
        incoming.volume = min(max(baseVolume * incomingFactor, 0), maxSafeGainFactor)
    }

    private func updateVolumes() {
        guard let overlap = overlapPlayer else { stopOverlapCrossfade(resetMainFade: true); return }
        let baseOverlapVolume = min(max(playerVolume.value * overlapNormalizeFactor
                                        * audioFocusVolumeFactor.value, 0), 1)
        if handoffActive {
            let nowElapsedMs = Self.elapsedRealtimeMs()
            let overlapDead = overlap.playbackState == .idle || overlap.playbackState == .ended
            let handoffElapsed = nowElapsedMs - handoffStartElapsedMs
            if overlapDead || handoffElapsed >= handoffTimeoutMs {
                completeHandoffFromOverlap(); return
            }
            let overlapPositionMs = max(0, overlap.currentPositionMs)
            let mainPositionMs = max(0, player.currentPositionMs)
            let positionDriftMs = mainPositionMs - overlapPositionMs
            let shouldResync = !handoffSeekIssued
                || (abs(positionDriftMs) > handoffDriftCorrectionThresholdMs
                    && nowElapsedMs - handoffLastSyncSeekElapsedMs >= handoffReseekMinIntervalMs)
            if shouldResync {
                handoffSeekIssued = true
                handoffTargetPositionMs = overlapPositionMs
                let currentIndex = player.currentMediaItemIndex
                if currentIndex != Self.indexUnset {
                    player.seek(toIndex: currentIndex, positionMs: handoffTargetPositionMs)
                    handoffLastSyncSeekElapsedMs = nowElapsedMs
                }
                playbackFadeFactor.value = 0
                overlap.volume = baseOverlapVolume
                return
            }
            if !handoffRampStarted {
                let bufferedMs = max(0, player.totalBufferedDurationMs)
                let mainStable = player.playbackState == .ready && player.isPlaying
                    && bufferedMs >= 1200
                    && abs(positionDriftMs) <= handoffRampStartDriftToleranceMs
                if !mainStable {
                    playbackFadeFactor.value = 0
                    overlap.volume = baseOverlapVolume
                    return
                }
                handoffRampStarted = true
                handoffStartElapsedMs = nowElapsedMs
            }
            let denom = max(1, Int64(handoffDurationMs))
            let elapsed = max(0, nowElapsedMs - handoffStartElapsedMs)
            let (mainFactor, overlapFactor) = Self.calculateHandoffVolumes(
                elapsedMs: elapsed, handoffDurationMs: handoffDurationMs)
            playbackFadeFactor.value = mainFactor
            overlap.volume = min(max(baseOverlapVolume * overlapFactor, 0), 1)
            let t = min(max(Float(elapsed) / Float(denom), 0), 1)
            if t >= 1 { completeHandoffFromOverlap() }
            return
        }
        // Active crossfade (equal-power): main via playbackFadeFactor = cos(t*pi/2),
        // overlap volume directly = base * sin(t*pi/2), clamped to maxSafeGainFactor.
        let denom = max(1, Int64(crossfadeActiveDurationMs))
        let elapsed = max(0, Self.elapsedRealtimeMs() - crossfadeStartElapsedMs)
        let t = min(max(Float(elapsed) / Float(denom), 0), 1)
        let (outgoingFactor, incomingFactor) = Self.calculateEqualPowerVolumes(t: t)
        playbackFadeFactor.value = outgoingFactor
        overlap.volume = min(max(baseOverlapVolume * incomingFactor, 0), maxSafeGainFactor)
    }

    private func handleMediaItemTransition(mediaItem: OTCrossfadeItem?, reason: Int) {
        if !crossfadeActive { return }
        let targetId = crossfadeTargetMediaId
        let newId = mediaItem?.mediaId
        if reason == OTCrossfadeTransitionReason.auto.rawValue,
           !(targetId ?? "").isEmpty, targetId == newId {
            beginHandoffFromOverlap(); return
        }
        stopOverlapCrossfade(resetMainFade: true)
    }

    private func beginHandoffFromOverlap() {
        guard let overlap = overlapPlayer else { stopOverlapCrossfade(resetMainFade: true); return }
        handoffActive = true
        handoffSeekIssued = false
        handoffRampStarted = false
        handoffTargetPositionMs = max(0, overlap.currentPositionMs)
        handoffStartElapsedMs = Self.elapsedRealtimeMs()
        handoffLastSyncSeekElapsedMs = 0
        handoffDurationMs = 450
        playbackFadeFactor.value = 0
    }

    private func completeHandoffFromOverlap() {
        guard let overlap = overlapPlayer else { stopOverlapCrossfade(resetMainFade: true); return }
        overlap.volume = 0; overlap.stop(); overlap.clearMediaItems()
        handoffActive = false; handoffStartElapsedMs = 0; handoffDurationMs = 0
        handoffTargetPositionMs = 0; handoffLastSyncSeekElapsedMs = 0
        handoffSeekIssued = false; handoffRampStarted = false
        isPaused = false; pauseStartElapsedMs = 0
        crossfadeActive = false
        crossfadeTargetIndex = Self.indexUnset; crossfadeTargetMediaId = nil
        crossfadeActiveDurationMs = 0; overlapNormalizeFactor = 1
        overlapPrimedIndex = Self.indexUnset; overlapPrimedMediaId = nil
        playbackFadeFactor.value = 1
    }

    private func stopOverlapCrossfade(resetMainFade: Bool) {
        crossfadeActive = false
        crossfadeTargetIndex = Self.indexUnset; crossfadeTargetMediaId = nil
        crossfadeActiveDurationMs = 0; overlapNormalizeFactor = 1
        overlapPrimedIndex = Self.indexUnset; overlapPrimedMediaId = nil
        handoffActive = false; handoffStartElapsedMs = 0; handoffDurationMs = 0
        handoffTargetPositionMs = 0; handoffLastSyncSeekElapsedMs = 0
        handoffSeekIssued = false; handoffRampStarted = false
        isPaused = false; pauseStartElapsedMs = 0
        if let overlap = overlapPlayer {
            overlap.volume = 0; overlap.stop(); overlap.clearMediaItems()
        }
        if resetMainFade { playbackFadeFactor.value = 1 }
    }

    private func ensureOverlapPlayer() -> any OTCrossfadePlayer {
        if let existing = overlapPlayer { return existing }
        let created = overlapPlayerFactory(); overlapPlayer = created; return created
    }

    // MARK: companion object (exact math)

    nonisolated static func clampCrossfadeDuration(seconds: Int) -> Int {
        min(max(seconds, minDurationSeconds), maxDurationSeconds)
    }
    nonisolated static func clampCrossfadeDuration(seconds: Float) -> Float {
        min(max(seconds, Float(minDurationSeconds)), Float(maxDurationSeconds))
    }

    /// Outgoing cos(t*pi/2), incoming sin(t*pi/2); cos^2+sin^2 = 1 (no -3 dB dip).
    nonisolated static func calculateEqualPowerVolumes(t: Float) -> (Float, Float) {
        let clamped = min(max(t, 0), 1)
        let radians = Double(clamped) * (Double.pi / 2.0)
        let outgoing = Float(min(max(cos(radians), 0), 1))
        let incoming = Float(min(max(sin(radians), 0), 1))
        return (outgoing, incoming)
    }

    nonisolated static func calculateActiveCrossfadeDuration(configuredFadeMs: Int, remainingMs: Int64,
                                                 trackDurationMs: Int64 = OTCrossfadeAudio.timeUnset,
                                                 incomingDurationMs: Int64 = OTCrossfadeAudio.timeUnset) -> Int {
        if configuredFadeMs <= 0 { return 0 }
        var maxAllowed = Int64(configuredFadeMs)
        if trackDurationMs > 0 { maxAllowed = min(maxAllowed, trackDurationMs / 2) }
        if incomingDurationMs > 0 { maxAllowed = min(maxAllowed, incomingDurationMs / 2) }
        let effectiveRemaining = remainingMs > 0 ? remainingMs : maxAllowed
        return max(1, Int(min(maxAllowed, effectiveRemaining)))
    }

    /// Linear 450 ms handoff ramp: main 0->1, overlap 1->0.
    nonisolated static func calculateHandoffVolumes(elapsedMs: Int64, handoffDurationMs: Int = 450) -> (Float, Float) {
        let denom = max(1, handoffDurationMs)
        let t = min(max(Float(elapsedMs) / Float(denom), 0), 1)
        return (t, 1 - t)
    }

    nonisolated static func isGaplessAlbumTransition(current: OTCrossfadeItem, target: OTCrossfadeItem,
                                         isGaplessAlbumEnabled: Bool) -> Bool {
        if !isGaplessAlbumEnabled { return false }
        func album(_ item: OTCrossfadeItem) -> String? {
            if let v = item.albumId, !v.trimmingCharacters(in: .whitespaces).isEmpty { return v }
            if let v = item.albumTitle, !v.trimmingCharacters(in: .whitespaces).isEmpty { return v }
            if let v = item.mediaAlbumTitle, !v.trimmingCharacters(in: .whitespaces).isEmpty { return v }
            return nil
        }
        let a = album(current), b = album(target)
        return a != nil && a == b
    }

    /// fetchNormalizeFactorForMediaId math: loudness = loudnessDb ?? perceptualLoudnessDb,
    /// factor = 10^(-loudness/20); if factor > 1, factor = min(factor, maxSafeGainFactor).
    /// (No lower clamp in Kotlin.) Returns 1 when normalization off / loudness unknown.
    nonisolated static func normalizeFactor(enabled: Bool, loudnessDb: Double?,
                                perceptualLoudnessDb: Double?, maxSafeGainFactor: Float) -> Float {
        if !enabled { return 1 }
        guard let loudness = loudnessDb ?? perceptualLoudnessDb else { return 1 }
        var factor = Float(pow(10.0, -loudness / 20.0))
        if factor > 1 { factor = min(factor, maxSafeGainFactor) }
        return factor
    }
}

// MARK: - CrossfadeAudioProcessor.kt (PCM16 ring buffers, literal)
//
// Orthogonal to OTCrossfadeAudio: this fades inside ONE stream (head/tail).
// tail ring buffer retains the last crossfadeDurationMs of input so fade-out can
// be applied at end-of-stream; out ring buffer queues processed bytes.
// NOTE the curves here are LINEAR (gain = frame/crossfadeFrames in,
// 1 - i/(frameCount-1) out), unlike CrossfadeAudio's equal-power sin/cos.
// iOS: usable only where raw PCM is available (local-file AVAudioEngine tap /
// offline render). Streamed AVPlayer audio never passes through here.

final class OTCrossfadeAudioProcessor {
    struct OTAudioFormat: Equatable { // AudioProcessor.AudioFormat (PCM16 subset)
        var sampleRate: Int
        var channelCount: Int
        var isPcm16Bit: Bool // encoding == C.ENCODING_PCM_16BIT
        static let notSet = OTAudioFormat(sampleRate: 0, channelCount: 0, isPcm16Bit: false)
    }

    private var inputAudioFormat = OTAudioFormat.notSet
    private var outputAudioFormat = OTAudioFormat.notSet

    /// Set externally; applies on next flush()/queueInput/getOutput (pending vs applied).
    var crossfadeDurationMs: Int = 0 {
        didSet { pendingCrossfadeDurationMs = crossfadeDurationMs }
    }
    private var pendingCrossfadeDurationMs: Int = 0
    private var appliedCrossfadeDurationMs: Int = 0
    private var crossfadeFrames: Int = 0
    private var bytesPerFrame: Int = 0

    private var isEnding = false
    private var shouldFadeInThisStream = false
    private var shouldFadeInNextStream = false
    private var framesOutputInStream: Int64 = 0

    private var tailBufferBytes: [UInt8] = []
    private var tailCapacityBytes: Int = 0
    private var tailStartIndex: Int = 0
    private var tailSizeBytes: Int = 0

    private var outBufferBytes: [UInt8] = []
    private var outCapacityBytes: Int = 0
    private var outStartIndex: Int = 0
    private var outSizeBytes: Int = 0

    private var scratch: [UInt8] = []

    /// Returns output format, or .notSet when encoding != PCM_16BIT (exact).
    @discardableResult
    func configure(inputAudioFormat: OTAudioFormat) -> OTAudioFormat {
        if !inputAudioFormat.isPcm16Bit { return .notSet }
        self.inputAudioFormat = inputAudioFormat
        self.outputAudioFormat = inputAudioFormat
        bytesPerFrame = inputAudioFormat.channelCount * 2
        applyCrossfadeDurationIfNeeded(force: true)
        return outputAudioFormat
    }

    func isActive() -> Bool {
        pendingCrossfadeDurationMs > 0 && inputAudioFormat != .notSet
    }

    func queueInput(_ input: Data) {
        if inputAudioFormat == .notSet { return }
        applyCrossfadeDurationIfNeeded(force: false)
        let incomingBytes = input.count
        if incomingBytes <= 0 { return }
        if crossfadeFrames <= 0 || bytesPerFrame <= 0 || tailCapacityBytes <= 0 {
            enqueueOutput([UInt8](input), offset: 0, length: incomingBytes) // pass-through
            return
        }
        if shouldFadeInNextStream {
            shouldFadeInThisStream = true
            shouldFadeInNextStream = false
        }
        let bytesToOutput = computeBytesToOutput(incomingBytes: incomingBytes)
        let alignedBytesToOutput = bytesToOutput - (bytesToOutput % bytesPerFrame)
        if alignedBytesToOutput > 0 {
            ensureScratchCapacity(alignedBytesToOutput)
            drainTailToArray(&scratch, offset: 0, length: alignedBytesToOutput)
            if shouldFadeInThisStream {
                applyFadeInPcm16(data: &scratch, offset: 0, length: alignedBytesToOutput,
                                 startFrameIndex: framesOutputInStream)
            }
            framesOutputInStream += Int64(alignedBytesToOutput / bytesPerFrame)
            if shouldFadeInThisStream && framesOutputInStream >= Int64(crossfadeFrames) {
                shouldFadeInThisStream = false
            }
            enqueueOutput(scratch, offset: 0, length: alignedBytesToOutput)
        }
        appendInputToTail([UInt8](input))
    }

    func getOutput() -> Data {
        applyCrossfadeDurationIfNeeded(force: false)
        if outSizeBytes > 0 { return dequeueOutput(maxBytes: outSizeBytes) }
        if !isEnding { return Data() } // AudioProcessor.EMPTY_BUFFER
        if crossfadeFrames <= 0 || bytesPerFrame <= 0 || tailSizeBytes <= 0 {
            shouldFadeInThisStream = false; shouldFadeInNextStream = false
            tailStartIndex = 0; tailSizeBytes = 0
            return Data()
        }
        let alignedTailBytes = tailSizeBytes - (tailSizeBytes % bytesPerFrame)
        if alignedTailBytes <= 0 {
            shouldFadeInThisStream = false; shouldFadeInNextStream = false
            tailStartIndex = 0; tailSizeBytes = 0
            return Data()
        }
        ensureScratchCapacity(alignedTailBytes)
        drainTailToArray(&scratch, offset: 0, length: alignedTailBytes)
        let tailFrames = alignedTailBytes / bytesPerFrame
        applyFadeOutPcm16(data: &scratch, offset: 0, frameCount: tailFrames,
                          startFrameIndex: framesOutputInStream)
        framesOutputInStream += Int64(tailFrames)
        shouldFadeInNextStream = true
        enqueueOutput(scratch, offset: 0, length: alignedTailBytes)
        return dequeueOutput(maxBytes: outSizeBytes)
    }

    func isEnded() -> Bool { isEnding && outSizeBytes == 0 && tailSizeBytes == 0 }

    func flush() {
        let preserveFadeIn = isEnding && shouldFadeInNextStream
        framesOutputInStream = 0
        isEnding = false
        shouldFadeInThisStream = false
        shouldFadeInNextStream = preserveFadeIn
        tailStartIndex = 0; tailSizeBytes = 0
        outStartIndex = 0; outSizeBytes = 0
    }

    func reset() {
        flush()
        inputAudioFormat = .notSet
        outputAudioFormat = .notSet
        pendingCrossfadeDurationMs = 0
        appliedCrossfadeDurationMs = 0
        crossfadeDurationMs = 0
        crossfadeFrames = 0
        bytesPerFrame = 0
        shouldFadeInNextStream = false
        tailBufferBytes = []; tailCapacityBytes = 0; tailStartIndex = 0; tailSizeBytes = 0
        outBufferBytes = []; outCapacityBytes = 0; outStartIndex = 0; outSizeBytes = 0
        scratch = []
    }

    func queueEndOfStream() { isEnding = true }

    private func applyCrossfadeDurationIfNeeded(force: Bool) {
        let targetMs = pendingCrossfadeDurationMs
        if !force && targetMs == appliedCrossfadeDurationMs { return }
        appliedCrossfadeDurationMs = targetMs
        let newCrossfadeFrames =
            (inputAudioFormat != .notSet && bytesPerFrame > 0 && targetMs > 0)
                ? (inputAudioFormat.sampleRate * targetMs) / 1000 : 0
        crossfadeFrames = newCrossfadeFrames
        let newCapacityBytes =
            (newCrossfadeFrames > 0 && bytesPerFrame > 0) ? newCrossfadeFrames * bytesPerFrame : 0
        if newCapacityBytes == tailCapacityBytes { return }
        if newCapacityBytes <= 0 {
            tailBufferBytes = []; tailCapacityBytes = 0; tailStartIndex = 0; tailSizeBytes = 0
            shouldFadeInThisStream = false; shouldFadeInNextStream = false
            return
        }
        // Resize tail preserving the most recent bytes (exact).
        var newBuffer = [UInt8](repeating: 0, count: newCapacityBytes)
        let bytesToCopy = min(tailSizeBytes, newCapacityBytes)
        if bytesToCopy > 0 && tailCapacityBytes > 0 {
            let oldCapacity = tailCapacityBytes
            let tailEndExclusive = (tailStartIndex + tailSizeBytes) % oldCapacity
            let copyStartIndex = ((tailEndExclusive - bytesToCopy) % oldCapacity + oldCapacity) % oldCapacity
            let firstChunk = min(bytesToCopy, oldCapacity - copyStartIndex)
            newBuffer.replaceSubrange(0..<firstChunk,
                with: tailBufferBytes[copyStartIndex..<(copyStartIndex + firstChunk)])
            let remaining = bytesToCopy - firstChunk
            if remaining > 0 {
                newBuffer.replaceSubrange(firstChunk..<(firstChunk + remaining),
                    with: tailBufferBytes[0..<remaining])
            }
        }
        tailBufferBytes = newBuffer
        tailCapacityBytes = newCapacityBytes
        tailStartIndex = 0
        tailSizeBytes = bytesToCopy
    }

    private func computeBytesToOutput(incomingBytes: Int) -> Int {
        max(0, tailSizeBytes + incomingBytes - tailCapacityBytes)
    }

    private func drainTailToArray(_ target: inout [UInt8], offset: Int, length: Int) {
        if length <= 0 { return }
        let capacity = tailCapacityBytes
        let firstChunk = min(length, capacity - tailStartIndex)
        target.replaceSubrange(offset..<(offset + firstChunk),
            with: tailBufferBytes[tailStartIndex..<(tailStartIndex + firstChunk)])
        let remaining = length - firstChunk
        if remaining > 0 {
            target.replaceSubrange((offset + firstChunk)..<(offset + firstChunk + remaining),
                with: tailBufferBytes[0..<remaining])
        }
        tailStartIndex = (tailStartIndex + length) % capacity
        tailSizeBytes -= length
    }

    private func appendInputToTail(_ input: [UInt8]) {
        let capacity = tailCapacityBytes
        if capacity <= 0 || input.isEmpty { return }
        var endIndex = (tailStartIndex + tailSizeBytes) % capacity
        var remaining = input.count
        var srcOffset = 0
        while remaining > 0 {
            let chunk = min(remaining, capacity - endIndex)
            tailBufferBytes.replaceSubrange(endIndex..<(endIndex + chunk),
                with: input[srcOffset..<(srcOffset + chunk)])
            tailSizeBytes += chunk
            remaining -= chunk
            srcOffset += chunk
            endIndex = (endIndex + chunk) % capacity
        }
    }

    private func enqueueOutput(_ source: [UInt8], offset: Int, length: Int) {
        if length <= 0 { return }
        ensureOutputCapacity(length)
        let capacity = outCapacityBytes
        var endIndex = (outStartIndex + outSizeBytes) % capacity
        var remaining = length
        var srcOffset = offset
        while remaining > 0 {
            let chunk = min(remaining, capacity - endIndex)
            outBufferBytes.replaceSubrange(endIndex..<(endIndex + chunk),
                with: source[srcOffset..<(srcOffset + chunk)])
            srcOffset += chunk
            remaining -= chunk
            endIndex = (endIndex + chunk) % capacity
        }
        outSizeBytes += length
    }

    private func dequeueOutput(maxBytes: Int) -> Data {
        let bytesToRead = max(0, min(outSizeBytes, maxBytes))
        if bytesToRead <= 0 { return Data() }
        var out = [UInt8](repeating: 0, count: bytesToRead)
        let capacity = outCapacityBytes
        let firstChunk = min(bytesToRead, capacity - outStartIndex)
        out.replaceSubrange(0..<firstChunk,
            with: outBufferBytes[outStartIndex..<(outStartIndex + firstChunk)])
        let remaining = bytesToRead - firstChunk
        if remaining > 0 {
            out.replaceSubrange(firstChunk..<(firstChunk + remaining),
                with: outBufferBytes[0..<remaining])
        }
        outStartIndex = (outStartIndex + bytesToRead) % capacity
        outSizeBytes -= bytesToRead
        if outSizeBytes == 0 { outStartIndex = 0 }
        return Data(out)
    }

    private func ensureOutputCapacity(_ additionalBytes: Int) {
        let required = outSizeBytes + additionalBytes
        if outCapacityBytes >= required { return }
        let newCapacity = outCapacityBytes <= 0 ? max(16_384, required)
                                                : max(outCapacityBytes * 2, required)
        var newBuffer = [UInt8](repeating: 0, count: newCapacity)
        if outSizeBytes > 0 {
            let firstChunk = min(outSizeBytes, outCapacityBytes - outStartIndex)
            newBuffer.replaceSubrange(0..<firstChunk,
                with: outBufferBytes[outStartIndex..<(outStartIndex + firstChunk)])
            let remaining = outSizeBytes - firstChunk
            if remaining > 0 {
                newBuffer.replaceSubrange(firstChunk..<(firstChunk + remaining),
                    with: outBufferBytes[0..<remaining])
            }
        }
        outBufferBytes = newBuffer
        outCapacityBytes = newCapacity
        outStartIndex = 0
    }

    // DSP: linear fade-in / fade-out on PCM16 (exact gains)
    private func applyFadeInPcm16(data: inout [UInt8], offset: Int, length: Int,
                                  startFrameIndex: Int64) {
        if crossfadeFrames <= 0 || bytesPerFrame <= 0 { return }
        let frames = length / bytesPerFrame
        for i in 0..<frames {
            let globalFrame = startFrameIndex + Int64(i)
            let gain: Float = globalFrame < Int64(crossfadeFrames)
                ? Float(globalFrame) / Float(crossfadeFrames) : 1
            scaleFramePcm16(data: &data, frameOffset: offset + i * bytesPerFrame, gain: gain)
        }
    }

    private func applyFadeOutPcm16(data: inout [UInt8], offset: Int, frameCount: Int,
                                   startFrameIndex: Int64) {
        if frameCount <= 0 || bytesPerFrame <= 0 { return }
        let denom = Float(max(1, frameCount - 1))
        for i in 0..<frameCount {
            let fadeOutGain: Float = frameCount <= 1 ? 0 : 1 - (Float(i) / denom)
            let globalFrame = startFrameIndex + Int64(i)
            let fadeInGain: Float =
                (shouldFadeInThisStream && crossfadeFrames > 0 && globalFrame < Int64(crossfadeFrames))
                    ? Float(globalFrame) / Float(crossfadeFrames) : 1
            scaleFramePcm16(data: &data, frameOffset: offset + i * bytesPerFrame,
                            gain: fadeInGain * fadeOutGain)
        }
    }

    /// Scales one little-endian PCM16 frame (all channels) by gain, clamped to
    /// Short.MIN_VALUE...Short.MAX_VALUE, truncating like Kotlin Float.toInt().
    private func scaleFramePcm16(data: inout [UInt8], frameOffset: Int, gain: Float) {
        if gain == 1 { return }
        var byteIndex = frameOffset
        let frameEnd = frameOffset + bytesPerFrame
        while byteIndex < frameEnd {
            let lo = Int(data[byteIndex]) & 0xFF
            let hi = Int(Int8(bitPattern: data[byteIndex + 1]))
            let sample = Int(Int16(truncatingIfNeeded: (hi << 8) | lo))
            let scaled = min(max(Int(Float(sample) * gain), -32768), 32767)
            data[byteIndex] = UInt8(scaled & 0xFF)
            data[byteIndex + 1] = UInt8((scaled >> 8) & 0xFF)
            byteIndex += 2
        }
    }

    private func ensureScratchCapacity(_ size: Int) {
        if scratch.count < size { scratch = [UInt8](repeating: 0, count: size) }
    }
}

// MARK: - AVAudioEngine equivalent for LOCAL files (crossfade + EQ graph)
//
// Two AVAudioPlayerNodes, each through its own AVAudioUnitEQ, into mainMixerNode.
// This is the only iOS path with true PCM-level mixing/EQ. Streamed tracks must
// use OTCrossfadeAudio over two AVPlayers (volume ramps, no EQ) — see caption.

final class OTCrossfadeLocalFileEngine {
    let engine = AVAudioEngine()
    let outgoingNode = AVAudioPlayerNode()
    let incomingNode = AVAudioPlayerNode()
    let outgoingEq: AVAudioUnitEQ
    let incomingEq: AVAudioUnitEQ

    init(eqBandCount: Int = OTEqualizerEngine.defaultBandCount) {
        outgoingEq = AVAudioUnitEQ(numberOfBands: eqBandCount + 1) // +1 bass-boost shelf
        incomingEq = AVAudioUnitEQ(numberOfBands: eqBandCount + 1)
        engine.attach(outgoingNode); engine.attach(incomingNode)
        engine.attach(outgoingEq); engine.attach(incomingEq)
        engine.connect(outgoingNode, to: outgoingEq, format: nil)
        engine.connect(incomingNode, to: incomingEq, format: nil)
        engine.connect(outgoingEq, to: engine.mainMixerNode, format: nil)
        engine.connect(incomingEq, to: engine.mainMixerNode, format: nil)
    }

    func start() throws { if !engine.isRunning { try engine.start() } }
    func stop() { outgoingNode.stop(); incomingNode.stop(); engine.stop() }

    /// Schedules a local file on the outgoing (true) or incoming (false) node.
    func schedule(fileURL: URL, outgoing: Bool) throws {
        let file = try AVAudioFile(forReading: fileURL)
        (outgoing ? outgoingNode : incomingNode).scheduleFile(file, at: nil, completionHandler: nil)
    }
    func play(outgoing: Bool) { (outgoing ? outgoingNode : incomingNode).play() }
    func pause(outgoing: Bool) { (outgoing ? outgoingNode : incomingNode).pause() }
    func stopNode(outgoing: Bool) { (outgoing ? outgoingNode : incomingNode).stop() }

    /// CrossfadeAudio equal-power volumes on the two nodes (exact curve/clamps).
    func applyEqualPowerVolumes(t: Float, baseVolume: Float, maxSafeGainFactor: Float) {
        let (outgoingFactor, incomingFactor) = OTCrossfadeAudio.calculateEqualPowerVolumes(t: t)
        outgoingNode.volume = min(max(baseVolume * outgoingFactor, 0), maxSafeGainFactor)
        incomingNode.volume = min(max(baseVolume * incomingFactor, 0), maxSafeGainFactor)
    }

    /// CrossfadeAudioProcessor linear fade on one node over durationMs (50 ms ticks,
    /// matching CrossfadeAudio's updateVolumes cadence). fadeIn: 0->base, else base->0.
    func rampLinear(outgoing: Bool, fadeIn: Bool, durationMs: Int, baseVolume: Float) async {
        let node = outgoing ? outgoingNode : incomingNode
        if durationMs <= 0 { node.volume = fadeIn ? baseVolume : 0; return }
        let start = ProcessInfo.processInfo.systemUptime
        while true {
            let elapsedMs = (ProcessInfo.processInfo.systemUptime - start) * 1000
            let t = Float(min(max(elapsedMs / Double(durationMs), 0), 1))
            node.volume = baseVolume * (fadeIn ? t : 1 - t)
            if t >= 1 { break }
            try? await Task.sleep(nanoseconds: 50_000_000)
            if Task.isCancelled { break }
        }
    }
}

// MARK: - EqualizerModels.kt (exact fields/defaults)

struct OTEqProfile: Codable, Equatable { // EqProfile (@Serializable)
    var id: String
    var name: String
    var bandCenterFreqHz: [Int] = []
    var bandLevelsMb: [Int] = []
    var outputGainMb: Int = 0
    var bassBoostStrength: Int = 0
    var virtualizerStrength: Int = 0
}

struct OTEqProfilesPayload: Codable, Equatable { // EqProfilesPayload
    var profiles: [OTEqProfile] = []
    enum CodingKeys: String, CodingKey { case profiles } // @SerialName("profiles")
}

struct OTEqCapabilities: Equatable { // EqCapabilities
    var bandCount: Int
    var minBandLevelMb: Int
    var maxBandLevelMb: Int
    var centerFreqHz: [Int]
    var systemPresets: [String]
}

struct OTEqSettings: Equatable { // EqSettings
    var enabled: Bool
    var bandLevelsMb: [Int]
    var outputGainEnabled: Bool
    var outputGainMb: Int
    var bassBoostEnabled: Bool
    var bassBoostStrength: Int
    var virtualizerEnabled: Bool
    var virtualizerStrength: Int
}

/// EqualizerJson: Json { ignoreUnknownKeys = true; encodeDefaults = true }.
/// Codable ignores unknown keys by default; JSONEncoder always encodes defaults
/// present in the value, matching encodeDefaults = true for these models.
enum OTEqualizerJson {
    static func encode<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(value) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
    static func decode<T: Decodable>(_ type: T.Type, from string: String) -> T? {
        guard let data = string.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    /// MusicService.encodeBandLevelsMb / decodeBandLevelsMb (exact fallbacks).
    static func encodeBandLevelsMb(_ levels: [Int]) -> String { encode(levels) }
    static func decodeBandLevelsMb(_ raw: String?) -> [Int] {
        guard let raw, !raw.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return decode([Int].self, from: raw) ?? []
    }
}

// MARK: - Equalizer application (MusicService EQ section) via AVAudioUnitEQ
//
// Exact from Kotlin: band level range fallback -1500...1500 mB; centre freq stored
// in Hz (Android getCenterFreq()/1000); bass/virtualizer strength coerced 0...1000;
// loudness/output gain coerced -1500...1500 mB and 0 when disabled; flat preset =
// enabled + all-zero levels + selectedProfileId "flat"; system preset id
// "system:<index>"; resampleLevelsByIndex interpolation (below, exact).
// iOS-only approximations, labelled: default 5 bands at the common Android centre
// frequencies (device-dependent on Android, not in source); AVAudioUnitEQ band gain
// is dB (mB/100); bass boost = low-shelf gain strength/1000 * 12 dB; virtualizer
// has no equivalent and is not applied. systemPresets is empty on iOS because
// Android preset names/levels come from the device, never from this codebase.

enum OTEqualizerEngine {
    static let defaultBandCount = 5
    static let defaultCenterFreqHz = [60, 230, 910, 3600, 14000]
    static let defaultMinBandLevelMb = -1500
    static let defaultMaxBandLevelMb = 1500
    static let flatProfileId = "flat"
    static func systemProfileId(presetIndex: Int) -> String { "system:\(presetIndex)" }

    static var capabilities: OTEqCapabilities {
        OTEqCapabilities(bandCount: defaultBandCount,
                         minBandLevelMb: defaultMinBandLevelMb,
                         maxBandLevelMb: defaultMaxBandLevelMb,
                         centerFreqHz: defaultCenterFreqHz,
                         systemPresets: []) // device-provided on Android; none on iOS
    }

    /// applyEqFlatPreset(): enabled, all-zero levels, profile "flat".
    static func flatSettings(bandCount: Int = defaultBandCount) -> OTEqSettings {
        OTEqSettings(enabled: true, bandLevelsMb: [Int](repeating: 0, count: max(0, bandCount)),
                     outputGainEnabled: false, outputGainMb: 0,
                     bassBoostEnabled: false, bassBoostStrength: 0,
                     virtualizerEnabled: false, virtualizerStrength: 0)
    }

    /// readEqSettingsFromPrefs coercions (exact): strengths 0...1000.
    static func normalized(_ s: OTEqSettings) -> OTEqSettings {
        var out = s
        out.bassBoostStrength = min(max(s.bassBoostStrength, 0), 1000)
        out.virtualizerStrength = min(max(s.virtualizerStrength, 0), 1000)
        return out
    }

    /// MusicService.resampleLevelsByIndex (exact linear interpolation by index).
    static func resampleLevelsByIndex(levelsMb: [Int], targetCount: Int) -> [Int] {
        if targetCount <= 0 { return [] }
        if levelsMb.isEmpty { return [Int](repeating: 0, count: targetCount) }
        if levelsMb.count == targetCount { return levelsMb }
        if targetCount == 1 { return [levelsMb.reduce(0, +) / levelsMb.count] }
        let lastIndex = max(1, Float(levelsMb.count - 1))
        return (0..<targetCount).map { i in
            let pos = Float(i) * lastIndex / Float(targetCount - 1)
            let lo = min(max(Int(pos.rounded(.down)), 0), levelsMb.count - 1)
            let hi = min(max(Int(pos.rounded(.up)), 0), levelsMb.count - 1)
            let t = min(max(pos - Float(lo), 0), 1)
            let a = levelsMb[lo], b = levelsMb[hi]
            return Int(Float(a) + (Float(b - a) * t)) // Kotlin .toInt() truncates
        }
    }

    /// applyEqSettingsToEffects() onto an AVAudioUnitEQ created with
    /// bandCount + 1 bands (last band = bass-boost low shelf). Local files only.
    static func apply(_ rawSettings: OTEqSettings, to eq: AVAudioUnitEQ,
                      capabilities caps: OTEqCapabilities = OTEqualizerEngine.capabilities) {
        let settings = normalized(rawSettings)
        let bandCount = min(caps.bandCount, max(0, eq.bands.count - 1))
        let levels = resampleLevelsByIndex(levelsMb: settings.bandLevelsMb, targetCount: bandCount)
        eq.bypass = !settings.enabled
        for band in 0..<bandCount {
            let levelMb = min(max(levels.indices.contains(band) ? levels[band] : 0,
                                  caps.minBandLevelMb), caps.maxBandLevelMb)
            let b = eq.bands[band]
            b.filterType = .parametric
            b.frequency = Float(caps.centerFreqHz.indices.contains(band)
                                ? caps.centerFreqHz[band] : 1000)
            b.bandwidth = 1.0
            b.gain = Float(levelMb) / 100 // mB -> dB
            b.bypass = false
        }
        if eq.bands.count > bandCount { // BassBoost approximation (see caption)
            let shelf = eq.bands[bandCount]
            shelf.filterType = .lowShelf
            shelf.frequency = 60
            shelf.bandwidth = 1.0
            shelf.gain = settings.bassBoostEnabled
                ? Float(settings.bassBoostStrength) / 1000 * 12 : 0
            shelf.bypass = !settings.bassBoostEnabled
        }
        // Virtualizer: no AVFoundation equivalent; strength stored, not applied.
        // LoudnessEnhancer target gain: outputGainMb coerced -1500...1500, 0 if disabled.
        eq.globalGain = settings.outputGainEnabled
            ? Float(min(max(settings.outputGainMb, -1500), 1500)) / 100 : 0
    }
}

// MARK: - DownloadUtil.kt + ExoDownloadService.kt (URLSession background downloads)
//
// Media3 Download states (exact raw values):
//   STATE_QUEUED=0, STATE_STOPPED=1, STATE_DOWNLOADING=2, STATE_COMPLETED=3,
//   STATE_FAILED=4, STATE_REMOVING=5, STATE_RESTARTING=6.

enum OTDownloadState: Int, Codable {
    case queued = 0       // Download.STATE_QUEUED
    case stopped = 1      // Download.STATE_STOPPED
    case downloading = 2  // Download.STATE_DOWNLOADING
    case completed = 3    // Download.STATE_COMPLETED
    case failed = 4       // Download.STATE_FAILED
    case removing = 5     // Download.STATE_REMOVING
    case restarting = 6   // Download.STATE_RESTARTING
}

struct OTDownloadRequest: Codable, Equatable { // DownloadRequest
    var id: String            // request.id (songId)
    var uri: String           // request.uri (songId.toUri() in autoDownloadSong)
    var customCacheKey: String? // setCustomCacheKey(songId); no iOS cache, kept for parity
    var data: Data            // setData(title.toByteArray())
    var title: String { String(data: data, encoding: .utf8) ?? "" } // Util.fromUtf8Bytes
    init(id: String, uri: String, customCacheKey: String? = nil, data: Data = Data()) {
        self.id = id; self.uri = uri; self.customCacheKey = customCacheKey; self.data = data
    }
}

struct OTDownload: Codable, Equatable { // Download
    var request: OTDownloadRequest
    var state: OTDownloadState
    var bytesDownloaded: Int64 = 0
    var contentLength: Int64 = -1 // C.LENGTH_UNSET
    var startTimeMs: Int64 = 0
    var updateTimeMs: Int64 = 0
    var failureReason: Int = 0    // Download.FAILURE_REASON_NONE
    var localFilePath: String? = nil // iOS addition: where the finished file lives

    /// Download.percentDownloaded: -1 (PERCENTAGE_UNSET) when length unknown.
    var percentDownloaded: Float {
        if contentLength <= 0 { return -1 }
        return Float(bytesDownloaded) * 100 / Float(contentLength)
    }
    /// 0...1 progress for UI; 0 when percentDownloaded is unset.
    var progress: Float { percentDownloaded < 0 ? 0 : min(max(percentDownloaded / 100, 0), 1) }
}

/// What YTPlayerUtils.playerResponseForPlayback returned for a download:
/// streamUrl + expiry, format (upserted as FormatEntity), videoDetails (SongEntity).
struct OTDownloadStreamInfo {
    var streamUrl: String
    var streamExpiresInSeconds: Int64
    var itag: Int = 0
    var mimeType: String = ""        // full mime, e.g. audio/mp4; codecs="mp4a.40.2"
    var bitrate: Int = 0
    var audioSampleRate: Int? = nil
    var contentLength: Int64? = nil
    var loudnessDb: Double? = nil
    var perceptualLoudnessDb: Double? = nil
    var playbackTrackingUrl: String? = nil
    var title: String? = nil
    var lengthSeconds: Int? = nil
    var thumbnailUrl: String? = nil
    /// FormatEntity.mimeType = mimeType.split(";")[0] (exact)
    var formatMimeType: String { mimeType.split(separator: ";").first.map(String.init) ?? mimeType }
    /// FormatEntity.codecs = mimeType.split("codecs=")[1] unquoted, or "" (exact)
    var codecs: String {
        let parts = mimeType.components(separatedBy: "codecs=")
        guard parts.count > 1 else { return "" }
        return parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
    }
}

/// Headers StreamClientUtils.resolveUserAgent/resolveOriginReferer would add.
struct OTDownloadHeaders { var userAgent: String?; var origin: String?; var referer: String? }

/// URLSession delegate forwarding to OTDownloadUtil (delegate callbacks are
/// off-main; handlers hop to the main actor inside OTDownloadUtil).
final class OTDownloadSessionDelegate: NSObject, URLSessionDownloadDelegate {
    var onProgress: ((String, Int64, Int64) -> Void)?       // taskId, written, expected
    var onFinish: ((String, URL) -> Void)?                  // taskId, temp file (move NOW)
    var onComplete: ((String, Error?) -> Void)?             // taskId, error
    /// App-delegate background-session completion handler storage (iOS requirement;
    /// Android's PlatformScheduler/DownloadService has no equivalent step).
    var backgroundCompletionHandler: (() -> Void)?

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription else { return }
        onProgress?(id, totalBytesWritten, totalBytesExpectedToWrite)
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }
        onFinish?(id, location)
    }
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        guard let id = task.taskDescription else { return }
        onComplete?(id, error)
    }
    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let handler = backgroundCompletionHandler
        backgroundCompletionHandler = nil
        DispatchQueue.main.async { handler?() }
    }
}

/// Literal port of DownloadUtil. Injected closures replace: YTPlayerUtils stream
/// resolution, MusicDatabase upserts (onStreamResolved), LyricsHelper + Coil
/// artwork prefetch (syncOfflineAssets hook), preference reads
/// (autoDownloadOnLike / autoDownloadLyrics / autoDownloadArtwork, all default
/// true in Kotlin), and StreamClientUtils header resolution.
/// OkHttp tuning mirrored where URLSession allows: maxParallelDownloads = 10
/// (executor pool 10), connect timeout 15 s, read/resource timeout 30 s-ish
/// (URLSession has no per-read timeout; timeoutIntervalForResource is used),
/// redirects followed by default. Dispatcher 64/24 + ConnectionPool(16, 5 min)
/// and YouTube.streamProxy have no URLSession equivalent (captioned).
@MainActor
final class OTDownloadUtil: ObservableObject {
    typealias StreamResolver = (String) async throws -> OTDownloadStreamInfo
    typealias HeaderProvider = (String) -> OTDownloadHeaders // clientParam "c"

    @Published private(set) var downloads: [String: OTDownload] = [:] // MutableStateFlow<Map>
    let downloadsSubject = CurrentValueSubject<[String: OTDownload], Never>([:])
    private(set) var downloadsPaused = false // DownloadManager.downloadsPaused

    nonisolated static let maxParallelDownloads = 10
    let maxDownloadRetries = 4 // MAX_DOWNLOAD_RETRIES (declared in Kotlin; the retry
                               // paths below never actually enforce it — ported as-is)
    /// Android: opus avoided only if MediaCodecList lacks audio/opus.
    /// iOS AVPlayer never decodes opus/webm, so always avoided (captioned above).
    let avoidStreamCodecs: Set<String> = ["opus"]

    private let resolveStream: StreamResolver
    private let headerProvider: HeaderProvider
    private let onStreamResolved: (String, OTDownloadStreamInfo) -> Void
    private let syncOfflineAssetsHook: (String) -> Void
    private let autoDownloadOnLike: () -> Bool
    nonisolated private let downloadsDirectory: URL
    private let defaults: UserDefaults

    private var session: URLSession!
    private let sessionDelegate = OTDownloadSessionDelegate()
    private var tasks: [String: URLSessionDownloadTask] = [:]
    private var startingIds: Set<String> = [] // resolving stream URL, counts toward the cap
    private var resumeData: [String: Data] = [:]
    private var queueOrder: [String] = [] // FIFO beyond maxParallelDownloads
    private var songUrlCache: [String: (url: String, expiresAtMs: Int64)] = [:]
    private var downloadRetryCount: [String: Int] = [:]
    private var retryTasks: [String: Task<Void, Never>] = [:]
    private var periodicRetryTask: Task<Void, Never>?

    init(resolveStream: @escaping StreamResolver,
         headerProvider: @escaping HeaderProvider = { _ in OTDownloadHeaders() },
         onStreamResolved: @escaping (String, OTDownloadStreamInfo) -> Void = { _, _ in },
         syncOfflineAssetsHook: @escaping (String) -> Void = { _ in },
         autoDownloadOnLike: @escaping () -> Bool = { true },
         downloadsDirectory: URL? = nil,
         defaults: UserDefaults = .standard,
         backgroundSessionIdentifier: String = "com.throttlekillz.opentune.pc.downloads") {
        self.resolveStream = resolveStream
        self.headerProvider = headerProvider
        self.onStreamResolved = onStreamResolved
        self.syncOfflineAssetsHook = syncOfflineAssetsHook
        self.autoDownloadOnLike = autoDownloadOnLike
        self.defaults = defaults
        self.downloadsDirectory = downloadsDirectory
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.downloadsDirectory,
                                                 withIntermediateDirectories: true)
        let config = URLSessionConfiguration.background(withIdentifier: backgroundSessionIdentifier)
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        config.timeoutIntervalForRequest = 15   // OkHttp connectTimeout 15 s (inactivity)
        // OkHttp readTimeout 30 s has no URLSession equivalent: timeoutIntervalForResource
        // is a TOTAL limit and would kill slow downloads, so it is left at the default.
        config.httpMaximumConnectionsPerHost = 24 // dispatcher maxRequestsPerHost
        session = URLSession(configuration: config, delegate: sessionDelegate, delegateQueue: nil)
        wireDelegate()
        restoreDownloadsIndex()
        // Kotlin init: load index, retryFailedDownloads(), syncLikedSongsDownloads(),
        // then a 30 s periodic auto-retry of failed, non-cancelled downloads.
        retryFailedDownloads()
        startPeriodicRetry()
    }

    // MARK: cancelled set ("opentune_cancelled_downloads" / "ids", exact names)

    func isCancelled(songId: String) -> Bool {
        (defaults.stringArray(forKey: "opentune_cancelled_downloads.ids") ?? []).contains(songId)
    }
    func markCancelled(songIds: [String]) {
        if songIds.isEmpty { return }
        var current = Set(defaults.stringArray(forKey: "opentune_cancelled_downloads.ids") ?? [])
        current.formUnion(songIds)
        defaults.set(Array(current), forKey: "opentune_cancelled_downloads.ids")
        for id in songIds {
            retryTasks.removeValue(forKey: id)?.cancel()
            downloadRetryCount.removeValue(forKey: id)
            songUrlCache.removeValue(forKey: id)
        }
    }
    func clearCancelled(songId: String) {
        var existing = Set(defaults.stringArray(forKey: "opentune_cancelled_downloads.ids") ?? [])
        if existing.contains(songId) {
            existing.remove(songId)
            defaults.set(Array(existing), forKey: "opentune_cancelled_downloads.ids")
        }
    }

    // MARK: public API (same names as Kotlin)

    func getDownload(songId: String) -> AnyPublisher<OTDownload?, Never> {
        downloadsSubject.map { $0[songId] }.eraseToAnyPublisher() // downloads.map { it[songId] }
    }

    /// autoDownloadSong: DownloadRequest.Builder(songId, songId.toUri())
    ///   .setCustomCacheKey(songId).setData(title.toByteArray()), then
    ///   sendAddDownload(..., foreground = false); syncOfflineAssets(songId).
    func autoDownloadSong(songId: String, title: String) {
        let request = OTDownloadRequest(id: songId, uri: songId, customCacheKey: songId,
                                        data: Data(title.utf8))
        addDownload(request)
        syncOfflineAssets(songId: songId)
    }

    /// DownloadService.sendAddDownload equivalent.
    func addDownload(_ request: OTDownloadRequest) {
        clearCancelled(songId: request.id)
        var download = downloads[request.id] ?? OTDownload(request: request, state: .queued)
        download.request = request
        if download.state == .completed, download.localFilePath != nil,
           FileManager.default.fileExists(atPath: download.localFilePath!) {
            setDownload(download); return
        }
        download.state = .queued
        download.failureReason = 0
        if download.startTimeMs == 0 { download.startTimeMs = Self.nowMs() }
        download.updateTimeMs = Self.nowMs()
        setDownload(download)
        if !queueOrder.contains(request.id) { queueOrder.append(request.id) }
        pumpQueue()
    }

    func removeDownload(songId: String) { // DownloadManager.removeDownload
        if var download = downloads[songId] {
            download.state = .removing
            setDownload(download) // onDownloadChanged STATE_REMOVING -> markCancelled
            markCancelled(songIds: [songId])
        }
        tasks.removeValue(forKey: songId)?.cancel()
        resumeData.removeValue(forKey: songId)
        queueOrder.removeAll { $0 == songId }
        if let path = downloads[songId]?.localFilePath {
            try? FileManager.default.removeItem(atPath: path)
        }
        downloads.removeValue(forKey: songId) // onDownloadRemoved
        downloadRetryCount.removeValue(forKey: songId)
        songUrlCache.removeValue(forKey: songId)
        publishDownloads()
        pumpQueue()
    }

    func pauseDownloads() { // DownloadManager.pauseDownloads
        downloadsPaused = true
        for (id, task) in tasks {
            task.cancel(byProducingResumeData: { [weak self] data in
                Task { @MainActor in if let data { self?.resumeData[id] = data } }
            })
        }
        tasks.removeAll()
        for id in Array(downloads.keys) where downloads[id]?.state == .downloading {
            downloads[id]?.state = .queued // Media3 reports QUEUED while paused
        }
        publishDownloads()
    }

    func resumeDownloads() { // DownloadManager.resumeDownloads
        downloadsPaused = false
        pumpQueue()
    }

    func retryFailedDownloads() {
        let failed = downloads.values.filter { $0.state == .failed && !isCancelled(songId: $0.request.id) }
        for dl in failed {
            songUrlCache.removeValue(forKey: dl.request.id)
            addDownload(dl.request)
        }
    }

    /// syncLikedSongsDownloads: if AutoDownloadOnLike (default true), download every
    /// liked song not cancelled and not already completed/downloading/queued.
    func syncLikedSongsDownloads(likedSongs: [(id: String, title: String)]) {
        if !autoDownloadOnLike() { return }
        for song in likedSongs {
            if isCancelled(songId: song.id) { continue }
            let dl = downloads[song.id]
            if dl == nil || (dl!.state != .completed && dl!.state != .downloading && dl!.state != .queued) {
                autoDownloadSong(songId: song.id, title: song.title)
            }
        }
    }

    /// syncOfflineAssets: Kotlin fetches lyrics (AutoDownloadLyricsKey, default true)
    /// and prefetches song/artist artwork via Coil (AutoDownloadArtworkKey, default
    /// true). Both live outside this fragment; the hook performs them.
    func syncOfflineAssets(songId: String) { syncOfflineAssetsHook(songId) }

    func localFileURL(songId: String) -> URL? {
        guard let path = downloads[songId]?.localFilePath,
              FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path)
    }

    // MARK: queue / task lifecycle

    private func pumpQueue() {
        if downloadsPaused { return }
        while tasks.count + startingIds.count < Self.maxParallelDownloads, let nextId = queueOrder.first {
            queueOrder.removeFirst()
            guard let download = downloads[nextId],
                  download.state == .queued || download.state == .restarting else { continue }
            startTask(for: download)
        }
    }

    private func startTask(for download: OTDownload) {
        let songId = download.request.id
        startingIds.insert(songId)
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.startingIds.remove(songId); self.pumpQueue() }
            do {
                let url = try await self.resolvedStreamURL(mediaId: songId)
                if self.isCancelled(songId: songId) || self.downloads[songId] == nil { return }
                if self.downloadsPaused { // paused while resolving: back to the queue
                    if !self.queueOrder.contains(songId) { self.queueOrder.insert(songId, at: 0) }
                    return
                }
                var request = URLRequest(url: url)
                self.applyMediaHeaders(to: &request, url: url)
                let task: URLSessionDownloadTask
                if let data = self.resumeData.removeValue(forKey: songId) {
                    task = self.session.downloadTask(withResumeData: data)
                } else {
                    task = self.session.downloadTask(with: request)
                }
                task.taskDescription = songId
                self.tasks[songId] = task
                if var dl = self.downloads[songId] {
                    dl.state = .downloading; dl.updateTimeMs = Self.nowMs()
                    self.setDownload(dl)
                    self.onDownloadChanged(dl)
                }
                task.resume()
            } catch {
                self.handleFailure(songId: songId)
            }
        }
    }

    /// ResolvingDataSource resolver: cached URL if valid beyond now + 60 s, else
    /// resolve with attempts 0...2 sleeping 600*(attempt+1) ms between (exact).
    private func resolvedStreamURL(mediaId: String) async throws -> URL {
        if let cached = songUrlCache[mediaId], cached.expiresAtMs > Self.nowMs() + 60_000,
           let url = URL(string: cached.url) { return url }
        var lastError: Error?
        for attempt in 0...2 {
            do {
                let info = try await resolveStream(mediaId)
                onStreamResolved(mediaId, info) // FormatEntity + SongEntity upsert
                songUrlCache[mediaId] = (info.streamUrl,
                                         Self.nowMs() + info.streamExpiresInSeconds * 1000)
                guard let url = URL(string: info.streamUrl) else {
                    throw URLError(.badURL)
                }
                return url
            } catch {
                lastError = error
                if attempt < 2 {
                    try? await Task.sleep(nanoseconds: UInt64(600 * (attempt + 1)) * 1_000_000)
                }
            }
        }
        throw lastError ?? URLError(.unknown) // getOrThrow()
    }

    /// OkHttp interceptor: only for YouTube media hosts; User-Agent always set,
    /// Origin/Referer when resolved from the "c" client param (exact host list).
    private func applyMediaHeaders(to request: inout URLRequest, url: URL) {
        let host = url.host ?? ""
        let isYouTubeMediaHost = host.hasSuffix("googlevideo.com")
            || host.hasSuffix("googleusercontent.com")
            || host.hasSuffix("youtube.com")
            || host.hasSuffix("youtube-nocookie.com")
            || host.hasSuffix("ytimg.com")
        if !isYouTubeMediaHost { return }
        let clientParam = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "c" })?.value?
            .trimmingCharacters(in: .whitespaces) ?? ""
        let headers = headerProvider(clientParam)
        if let ua = headers.userAgent { request.setValue(ua, forHTTPHeaderField: "User-Agent") }
        if let origin = headers.origin { request.setValue(origin, forHTTPHeaderField: "Origin") }
        if let referer = headers.referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
    }

    private func wireDelegate() {
        sessionDelegate.onProgress = { [weak self] id, written, expected in
            Task { @MainActor in
                guard let self, var dl = self.downloads[id] else { return }
                dl.bytesDownloaded = written
                if expected > 0 { dl.contentLength = expected }
                dl.state = .downloading
                dl.updateTimeMs = Self.nowMs()
                self.setDownload(dl)
            }
        }
        sessionDelegate.onFinish = { [weak self] id, location in
            // Temp file must be moved synchronously before this callback returns.
            let destination = self?.destinationURL(songId: id)
            var movedPath: String?
            if let destination {
                try? FileManager.default.removeItem(at: destination)
                if (try? FileManager.default.moveItem(at: location, to: destination)) != nil {
                    movedPath = destination.path
                }
            }
            Task { @MainActor in
                guard let self, var dl = self.downloads[id] else { return }
                if let movedPath {
                    dl.localFilePath = movedPath
                    if dl.contentLength <= 0 {
                        dl.contentLength = ((try? FileManager.default
                            .attributesOfItem(atPath: movedPath))?[.size] as? NSNumber)?.int64Value
                            ?? dl.bytesDownloaded
                    }
                    dl.bytesDownloaded = max(dl.bytesDownloaded, dl.contentLength)
                    dl.state = .completed
                    dl.updateTimeMs = Self.nowMs()
                    self.setDownload(dl)
                    self.onDownloadChanged(dl)
                }
            }
        }
        sessionDelegate.onComplete = { [weak self] id, error in
            Task { @MainActor in
                guard let self else { return }
                self.tasks.removeValue(forKey: id)
                if let error {
                    if (error as NSError).code == NSURLErrorCancelled,
                       self.isCancelled(songId: id) || self.downloadsPaused {
                        // user cancel / pause: state already handled elsewhere
                    } else if self.downloads[id]?.state != .completed {
                        self.handleFailure(songId: id)
                    }
                }
                self.pumpQueue()
            }
        }
    }

    /// onDownloadChanged state reactions (exact): completed/downloading clear the
    /// cancelled flag (completed also clears retry count) and sync offline assets;
    /// failed schedules a retry; removing marks cancelled.
    private func onDownloadChanged(_ download: OTDownload) {
        switch download.state {
        case .completed:
            clearCancelled(songId: download.request.id)
            downloadRetryCount.removeValue(forKey: download.request.id)
            syncOfflineAssets(songId: download.request.id)
        case .downloading:
            clearCancelled(songId: download.request.id)
            syncOfflineAssets(songId: download.request.id)
        case .failed:
            scheduleRetry(songId: download.request.id)
        case .removing:
            markCancelled(songIds: [download.request.id])
        case .queued, .stopped, .restarting:
            break
        }
    }

    private func handleFailure(songId: String) {
        guard var dl = downloads[songId] else { return }
        dl.state = .failed
        dl.failureReason = 1 // Download.FAILURE_REASON_UNKNOWN
        dl.updateTimeMs = Self.nowMs()
        setDownload(dl)
        songUrlCache.removeValue(forKey: songId)
        if isCancelled(songId: songId) { return }
        scheduleRetry(songId: songId)
    }

    /// Failed-download retry: delay ((retries+1)*2000) capped at 30_000 ms,
    /// retry count incremented before waiting, re-add only if not cancelled and
    /// the download still exists (exact; MAX_DOWNLOAD_RETRIES never enforced).
    private func scheduleRetry(songId: String) {
        retryTasks.removeValue(forKey: songId)?.cancel()
        retryTasks[songId] = Task { @MainActor [weak self] in
            guard let self else { return }
            let retries = self.downloadRetryCount[songId] ?? 0
            let delayMs = min((retries + 1) * 2000, 30_000)
            self.downloadRetryCount[songId] = retries + 1
            try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
            if Task.isCancelled { return }
            if self.isCancelled(songId: songId) || self.downloads[songId] == nil { return }
            if let request = self.downloads[songId]?.request { self.addDownload(request) }
        }
    }

    private func startPeriodicRetry() {
        periodicRetryTask?.cancel()
        periodicRetryTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000 * 1_000_000) // delay(30_000)
                guard let self else { return }
                let failed = self.downloads.values.filter {
                    $0.state == .failed && !self.isCancelled(songId: $0.request.id)
                }
                for dl in failed {
                    self.songUrlCache.removeValue(forKey: dl.request.id)
                    self.addDownload(dl.request)
                }
            }
        }
    }

    // MARK: persistence (DownloadIndex equivalent) + helpers

    private var indexFileURL: URL { downloadsDirectory.appendingPathComponent("downloads-index.json") }

    private func restoreDownloadsIndex() {
        guard let data = try? Data(contentsOf: indexFileURL),
              let restored = try? JSONDecoder().decode([String: OTDownload].self, from: data)
        else { return }
        downloads = restored
        // Anything mid-flight at termination restarts as queued (STATE_RESTARTING
        // is transient in Media3; iOS background tasks may still complete and
        // their delegate callbacks will flip these to completed/downloading).
        for id in Array(downloads.keys)
        where downloads[id]?.state == .downloading || downloads[id]?.state == .restarting {
            downloads[id]?.state = .queued
            if !queueOrder.contains(id) { queueOrder.append(id) }
        }
        publishDownloads()
    }

    private func setDownload(_ download: OTDownload) {
        downloads[download.request.id] = download
        publishDownloads()
    }

    private func publishDownloads() {
        downloadsSubject.value = downloads
        if let data = try? JSONEncoder().encode(downloads) {
            try? data.write(to: indexFileURL, options: .atomic)
        }
    }

    /// Downloaded files: Documents/Downloads/<songId>.m4a (mp4a stream; see the
    /// opus caption — Android stored whatever format was resolved in its cache).
    nonisolated private func destinationURL(songId: String) -> URL {
        let safe = songId.replacingOccurrences(of: "/", with: "_")
        return downloadsDirectory.appendingPathComponent(safe).appendingPathExtension("m4a")
    }

    nonisolated private static func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
}

// MARK: - ExoDownloadService.kt (actions + notification model; no iOS service)
//
// Android: foreground DownloadService(NOTIFICATION_ID=1, 1000 ms update interval,
// CHANNEL_ID="download", R.string.downloading), PlatformScheduler JOB_ID=1,
// progress notification with Pause/Resume + Cancel + Cancel-all actions, and a
// TerminalStateNotificationHelper posting a failure notification per failed
// download. iOS equivalent: background URLSession + OTDownloadUtil; the title /
// paused logic and action handling below are exact, presentation is the app's.

@MainActor
final class OTDownloadService {
    nonisolated static let channelId = "download"          // CHANNEL_ID
    nonisolated static let notificationId = 1              // NOTIFICATION_ID
    nonisolated static let jobId = 1                       // JOB_ID
    nonisolated static let removeAllPendingDownloads = "REMOVE_ALL_PENDING_DOWNLOADS"
    nonisolated static let removeDownloadAction = "REMOVE_DOWNLOAD"
    nonisolated static let pauseDownloadsAction = "PAUSE_DOWNLOADS"
    nonisolated static let resumeDownloadsAction = "RESUME_DOWNLOADS"
    nonisolated static let extraDownloadId = "EXTRA_DOWNLOAD_ID"
    nonisolated static let actionDownloadQueue = "com.arturo254.opentune.action.DOWNLOAD_QUEUE"
    nonisolated static let notificationUpdateIntervalMs: Int64 = 1000

    private let downloadUtil: OTDownloadUtil
    /// TerminalStateNotificationHelper: called once per STATE_FAILED download
    /// with the song title (Util.fromUtf8Bytes(request.data)).
    var onDownloadFailedNotification: ((String) -> Void)?
    private var cancellable: AnyCancellable?
    private var lastFailedIds: Set<String> = []

    init(downloadUtil: OTDownloadUtil) {
        self.downloadUtil = downloadUtil
        cancellable = downloadUtil.downloadsSubject.sink { [weak self] downloads in
            Task { @MainActor in self?.observeTerminalStates(downloads) }
        }
    }

    private func observeTerminalStates(_ downloads: [String: OTDownload]) {
        let failed = downloads.values.filter { $0.state == .failed }
        for dl in failed where !lastFailedIds.contains(dl.request.id) {
            onDownloadFailedNotification?(dl.request.title)
        }
        lastFailedIds = Set(failed.map { $0.request.id })
    }

    /// onStartCommand intent actions (exact semantics).
    func handle(action: String?, downloadId: String? = nil) {
        switch action {
        case Self.removeAllPendingDownloads:
            let nonCompletedIds = Array(Set(
                downloadUtil.downloads.values
                    .filter { $0.state != .completed }.map { $0.request.id }))
            downloadUtil.markCancelled(songIds: nonCompletedIds)
            nonCompletedIds.forEach { downloadUtil.removeDownload(songId: $0) }
        case Self.removeDownloadAction:
            if let id = downloadId {
                downloadUtil.markCancelled(songIds: [id])
                downloadUtil.removeDownload(songId: id)
            }
        case Self.pauseDownloadsAction:
            downloadUtil.pauseDownloads()
        case Self.resumeDownloadsAction:
            downloadUtil.resumeDownloads()
        default:
            break
        }
    }

    /// getForegroundNotification title: active = first DOWNLOADING/RESTARTING,
    /// else first; "<songName> (+<n-1>)" when more than one, else songName,
    /// else the "downloading" string (passed in; R.string.downloading).
    nonisolated static func notificationTitle(downloads: [OTDownload], downloadingString: String) -> String {
        let active = downloads.first { $0.state == .downloading || $0.state == .restarting }
            ?? downloads.first
        guard let active else { return downloadingString }
        let songName = active.request.title
        return downloads.count > 1 ? "\(songName) (+\(downloads.count - 1))" : songName
    }

    /// Pause/Resume button state: downloadsPaused, or every download QUEUED/RESTARTING.
    nonisolated static func isPaused(downloads: [OTDownload], downloadsPaused: Bool) -> Bool {
        downloadsPaused || downloads.allSatisfy { $0.state == .queued || $0.state == .restarting }
    }

    /// The three notification actions, in order: pause-or-resume, cancel active
    /// (if any), cancel all. Labels are R.string keys in Kotlin
    /// (exo_download_resume / exo_download_pause / action_cancel / action_cancel_all).
    nonisolated static func notificationActions(downloads: [OTDownload], downloadsPaused: Bool)
        -> [(action: String, downloadId: String?)] {
        var actions: [(String, String?)] = [
            (isPaused(downloads: downloads, downloadsPaused: downloadsPaused)
                ? resumeDownloadsAction : pauseDownloadsAction, nil)
        ]
        let active = downloads.first { $0.state == .downloading || $0.state == .restarting }
            ?? downloads.first
        if let active { actions.append((removeDownloadAction, active.request.id)) }
        actions.append((removeAllPendingDownloads, nil))
        return actions
    }
}

// MARK: - Automix analysis (playback/automix/{TrackAnalysis,TrackFeatures,
// MixAnalyzer,AnalysisStore,AudioDecoder,LocalAudioSource,StreamAudioSource,
// VersionAligner}.kt + cpp/automix/{audio_analysis,tempo_analysis,resampler}.cpp
// + jni/analysis_jni.cpp, ported 1:1; TransitionPlanner/Policy/Filter are a
// separate part and are NOT defined here — TransitionPolicyVerdict and
// TransitionTier from TrackAnalysis.kt belong to that part).
//
// iOS captions (not silent drops):
//  * The C++ analyzer (exhale_analysis .so via JNI) is reimplemented below in
//    pure Swift with the same constants/math, including the JNI JSON bridge:
//    numbers round-trip through "%.6g" and strings through AppendString's
//    ASCII filter (so e.g. "C♯ major" reaches TrackFeatures as "C major",
//    exactly as on Android). FFT is the same unnormalized radix-2 Cooley-Tukey
//    (not vDSP, whose scaling differs), so magnitudes match bit-for-bit-ish.
//  * MediaCodec/MediaExtractor -> AVAssetReader (16-bit interleaved PCM out).
//    AVFoundation cannot decode Opus/WebM/OGG containers Android could; those
//    return nil here = "no evidence", same as a failed Android decode.
//  * MediaDataSource -> OTAutomixMediaDataSource (random-access readAt/size/
//    close). Local files hand AVAssetReader an AVURLAsset directly; stream
//    sources are materialized through their block cache to a temp file first
//    (AVAssetReader has no random-access byte-source API without a resource
//    loader delegate), preserving the cache/abort semantics.
//  * content:// URIs have no iOS equivalent: isLocal still reports them local
//    (parity), open() returns nil for them.
//  * Process.THREAD_PRIORITY_* -> stored verbatim (19/0) + QoS mapping;
//    the serial analysis queue runs at the mapped QoS.
//  * Context.filesDir -> Application Support; directory name, file naming
//    (Java String.hashCode + UTF-16 length), schema version, JSON keys and
//    millisecond rounding are identical to AnalysisStore.kt.

// MARK: TrackAnalysis.kt

/// Stored offline analysis for one track, in that track's own timeline seconds.
/// Contract between the analyzer and the transition policy; every field is
/// optional in effect — an all-defaults instance is a legitimate input.
public struct OTTrackAnalysis: Equatable, Hashable, Codable {
    /// Blank means "no status was reported", which counts as ready. Any other
    /// value must be `statusReady` for the planner to trust the rest.
    var status: String = ""
    /// Guards against a stale analysis being paired with the wrong track.
    var trackId: String = ""
    var duration: Double = 0

    var bpm: Double = 0
    /// Seconds per beat; preferred over `bpm` wherever both are available.
    var beatInterval: Double = 0
    /// How far the beat grid can be trusted, 0...1.
    var beatConfidence: Double = 0
    var downbeats: [Double] = []
    var phraseBoundaries: [Double] = []
    var firstBeat: Double = 0

    var key: String = ""
    var keyConfidence: Double = 0

    /// Where the file starts making sound, and where the first musical event lands.
    var audibleStartTime: Double? = nil
    var pickupTime: Double? = nil
    var introEndTime: Double = 0
    /// Where the content actually ends, excluding trailing silence.
    var contentEndTime: Double = 0
    var outroStartTime: Double = 0

    var mixInTime: Double = 0
    var mixOutTime: Double = 0
    var mixInCandidates: [OTMixCandidate] = []
    var mixOutCandidates: [OTMixCandidate] = []

    var energyCurve: [OTEnergySample] = []
    /// Low-band energy, present only when the analyzer ran a band split. Drives the bass swap.
    var lowEnergyCurve: [OTEnergySample] = []
    /// Per-sample vocal activity, indexed against `energyCurve` sample times.
    /// Empty, or any length other than the energy curve's, means "no evidence".
    var vocalActivityMask: [Double] = []
    /// Whole-track vocal likelihood, distinct from the per-sample mask.
    var vocalProbability: Double = 0

    /// Whether this analysis actually describes a track. A track nothing has
    /// looked at yet has a blank status; one whose decode failed is recorded
    /// ready with every field default — a zero bpm separates the second from a
    /// real result.
    var isUsable: Bool { status == Self.statusReady && bpm > 0 }

    static let statusReady = "ready"
}


/// One point on an energy curve. `energy` is in whatever scale the analyzer chose.
public struct OTEnergySample: Equatable, Hashable, Codable {
    var time: Double
    var energy: Double
}

/// A candidate point for a transition to enter or leave on.
public struct OTMixCandidate: Equatable, Hashable, Codable {
    var time: Double
    var score: Double
    var type: String
}

/// A ranked `OTMixCandidate`, carrying the score the policy actually ordered it by.
public struct OTRankedMixCandidate: Equatable, Hashable, Codable {
    var time: Double
    var score: Double
    var type: String
    var rankScore: Double
    /// Seconds of audible music this candidate would skip. Mix-out only; 0 for mix-in.
    var discardedMusicSeconds: Double = 0
    /// False when there was no energy curve and the above is the raw gap instead.
    var measured: Bool = true
}

/// Where a transition should end on the outgoing track, and what it costs to end there.
public struct OTMixOutAnchor: Equatable, Hashable, Codable {
    var time: Double
    var type: String
    var discardedMusicSeconds: Double
}

/// Double.orZero() from TransitionPolicy.kt (that part owns the policy types;
/// this uniquely-named copy avoids a duplicate-extension collision).
private func otAutomixOrZero(_ value: Double) -> Double { value.isFinite ? value : 0 }

// MARK: - Native DSP analyzer (cpp/automix, via TrackFeatures.kt JNI surface)

/// Pure-Swift port of audio_analysis.cpp + tempo_analysis.cpp + resampler.cpp.
/// All mutable state is call-local, as in C++.
private enum OTAutomixDSP {
    static let pi = 3.14159265358979323846

    struct EnergyPoint { var time: Double = 0; var energy: Double = 0 }
    struct Phrase { var start: Double = 0; var end: Double = 0; var type: String = ""; var confidence: Double = 0 }
    struct TempoResult {
        var bpm: Double = 0
        var beatInterval: Double = 0
        var firstBeat: Double = 0
        var confidence: Double = 0
        var beats: [Double] = []
        var downbeats: [Double] = []
    }
    struct MixCuePoint { var time: Double = 0; var score: Double = 0; var type: String = "" }
    struct AnalysisResult {
        var duration: Double = 0
        var bpm: Double = 0
        var beatInterval: Double = 0
        var firstBeat: Double = 0
        var beatConfidence: Double = 0
        var beats: [Double] = []
        var downbeats: [Double] = []
        var phraseBoundaries: [Double] = []
        var phrases: [Phrase] = []
        var key: String = ""
        var keyConfidence: Double = 0
        var chroma: [Double] = []
        var audibleStartTime: Double = 0
        var pickupTime: Double = 0
        var pickupConfidence: Double = 0
        var mixInTime: Double = 0
        var mixInConfidence: Double = 0
        var introEndTime: Double = 0
        var outroStartTime: Double = 0
        var contentEndTime: Double = 0
        var mixOutTime: Double = 0
        var loudnessLufs: Double = -70
        var peakDbfs: Double = -70
        var dynamicRangeDb: Double = 0
        var energyCurve: [EnergyPoint] = []
        var lowEnergyCurve: [EnergyPoint] = []
        var midEnergyCurve: [EnergyPoint] = []
        var highEnergyCurve: [EnergyPoint] = []
        var vocalActivityMask: [Double] = []
        var mixInCandidates: [MixCuePoint] = []
        var mixOutCandidates: [MixCuePoint] = []
        var vocalProbability: Double = 0
    }
    struct Complex { var re: Double = 0; var im: Double = 0 }

    static func clamp(_ value: Double, _ minimum: Double, _ maximum: Double) -> Double {
        max(minimum, min(maximum, value))
    }
    static func toDb(_ value: Double) -> Double { value > 1e-9 ? 20.0 * log10(value) : -70.0 }

    /// C++ nth_element at trunc(clamp(ratio) * (n-1)); sorting gives the same value.
    static func percentile(_ values: [Double], _ ratio: Double) -> Double {
        if values.isEmpty { return 0 }
        let index = Int(clamp(ratio, 0, 1) * Double(values.count - 1))
        return values.sorted()[index]
    }

    static func average(_ values: [Double], _ startIn: Int, _ endIn: Int) -> Double {
        let start = min(startIn, values.count)
        let end = min(max(start, endIn), values.count)
        if start == end { return 0 }
        var sum = 0.0
        for i in start..<end { sum += values[i] }
        return sum / Double(end - start)
    }

    static func hasMaterialRecovery(_ levels: [Double], _ start: Int, _ sustainWindows: Int,
                                    _ reference: Double, _ quietLevel: Double) -> Bool {
        if reference <= 0 || quietLevel >= reference * 0.38 { return false }
        let threshold = max(reference * 0.72, quietLevel * 1.8)
        var index = start
        while index + sustainWindows <= levels.count {
            if average(levels, index, index + sustainWindows) >= threshold { return true }
            index += 1
        }
        return false
    }

    static func hasQuietThenRecovery(_ levels: [Double], _ start: Int, _ sustainWindows: Int,
                                     _ reference: Double) -> Bool {
        if reference <= 0 { return false }
        var foundQuiet = false
        var index = start
        while index + sustainWindows <= levels.count {
            let avg = average(levels, index, index + sustainWindows)
            if avg < reference * 0.38 { foundQuiet = true }
            else if foundQuiet && avg >= reference * 0.72 { return true }
            index += 1
        }
        return false
    }

    /// Unnormalized radix-2 Cooley-Tukey FFT, in place (power-of-two size).
    static func fft(_ values: inout [Complex]) {
        let size = values.count
        var swapped = 0
        for index in 1..<size {
            var bit = size >> 1
            while swapped & bit != 0 { swapped ^= bit; bit >>= 1 }
            swapped ^= bit
            if index < swapped { values.swapAt(index, swapped) }
        }
        var length = 2
        while length <= size {
            let angle = -2.0 * pi / Double(length)
            let root = Complex(re: cos(angle), im: sin(angle)) // std::polar(1, angle)
            var start = 0
            while start < size {
                var weight = Complex(re: 1, im: 0)
                for offset in 0..<(length / 2) {
                    let even = values[start + offset]
                    let o = values[start + offset + length / 2]
                    let odd = Complex(re: o.re * weight.re - o.im * weight.im,
                                      im: o.re * weight.im + o.im * weight.re)
                    values[start + offset] = Complex(re: even.re + odd.re, im: even.im + odd.im)
                    values[start + offset + length / 2] = Complex(re: even.re - odd.re, im: even.im - odd.im)
                    weight = Complex(re: weight.re * root.re - weight.im * root.im,
                                     im: weight.re * root.im + weight.im * root.re)
                }
                start += length
            }
            length <<= 1
        }
    }

    struct EnvelopeResult {
        var windowSeconds: Double = 0.25
        var noiseFloor: Double = 0
        var reference: Double = 0
        var threshold: Double = 0
        var audibleStart: Double = 0
        var pickupConfidence: Double = 0
        var contentEnd: Double = 0
        var levels: [Double] = []
    }

    static func analyzeEnvelope(_ samples: [Float], _ sampleRate: Double, _ duration: Double) -> EnvelopeResult {
        var result = EnvelopeResult()
        let windowSize = max(1, Int(sampleRate * result.windowSeconds))
        var start = 0
        while start < samples.count {
            let end = min(samples.count, start + windowSize)
            var sum = 0.0
            for i in start..<end { sum += Double(samples[i]) * Double(samples[i]) }
            result.levels.append(sqrt(sum / Double(max(1, end - start))))
            start += windowSize
        }
        if result.levels.isEmpty { return result }

        result.noiseFloor = percentile(result.levels, 0.05)
        result.reference = percentile(result.levels, 0.85)
        result.threshold = max(0.0025,
                               min(result.noiseFloor * 2.6, result.reference * 0.28),
                               result.reference * 0.1)
        let sustain = max(4, Int((1.5 / result.windowSeconds).rounded()))
        var index = 0
        while index + sustain <= result.levels.count {
            var active = 0
            var peak = 0.0
            for cursor in index..<(index + sustain) {
                if result.levels[cursor] >= result.threshold { active += 1 }
                peak = max(peak, result.levels[cursor])
            }
            if active < sustain * 2 / 3 || peak < result.threshold * 1.45 { index += 1; continue }
            result.audibleStart = max(0.0, Double(index) * result.windowSeconds - 0.1)
            let local = average(result.levels, index, index + sustain)
            result.pickupConfidence = clamp(
                (local - result.noiseFloor) / max(1e-6, result.reference - result.noiseFloor), 0, 1)
            break
        }

        result.contentEnd = duration
        let silenceThreshold = max(0.0015, min(result.threshold * 0.25, result.reference * 0.04))
        var quietStart = result.levels.count
        while quietStart > 0 && result.levels[quietStart - 1] < silenceThreshold { quietStart -= 1 }
        let trailingSilence = duration - Double(quietStart) * result.windowSeconds
        if trailingSilence >= 0.35 {
            result.contentEnd = max(0.0, Double(quietStart) * result.windowSeconds)
        } else {
            var end = result.levels.count
            while end > sustain {
                let windowStart = end - sustain
                var active = 0
                for cursor in windowStart..<end {
                    if result.levels[cursor] >= result.threshold { active += 1 }
                }
                if active >= sustain / 2
                    && average(result.levels, windowStart, end) >= result.threshold * 0.85 {
                    result.contentEnd = min(duration, Double(end) * result.windowSeconds)
                    break
                }
                end -= 1
            }
        }
        return result
    }

    static func findMixOutTime(_ samples: [Float], _ sampleRate: Double, _ duration: Double,
                               _ envelope: EnvelopeResult) -> Double {
        let windowSeconds = 0.05
        let windowSize = max(1, Int(sampleRate * windowSeconds))
        var levels: [Double] = []
        var start = 0
        while start < samples.count {
            let end = min(samples.count, start + windowSize)
            var sum = 0.0
            for i in start..<end { sum += Double(samples[i]) * Double(samples[i]) }
            levels.append(sqrt(sum / Double(max(1, end - start))))
            start += windowSize
        }
        if levels.isEmpty { return envelope.contentEnd }

        let silenceThreshold = max(0.0015, min(envelope.threshold * 0.25, envelope.reference * 0.04))
        let searchStart = min(levels.count, Int(duration * 0.55 / windowSeconds))
        let contextWindows = Int(2.0 / windowSeconds)
        let recoveryWindows = max(1, Int((3.0 / windowSeconds).rounded()))
        var bestIndex = 0
        var bestDuration = 0.0

        var index = searchStart
        while index < levels.count {
            if levels[index] >= silenceThreshold { index += 1; continue }
            var end = index + 1
            while end < levels.count && levels[end] < silenceThreshold { end += 1 }
            let silenceDuration = Double(end - index) * windowSeconds
            let silenceEnd = Double(end) * windowSeconds
            if silenceDuration >= 0.3 && silenceEnd <= duration - 4.0 {
                let beforeStart = index > contextWindows ? index - contextWindows : 0
                let afterEnd = min(levels.count, end + contextWindows)
                // C++ dereferences max_element unguarded; empty ranges cannot
                // occur under the silence_end gate, 0 is the safe stand-in.
                let beforePeak = levels[beforeStart..<index].max() ?? 0
                let afterPeak = levels[end..<afterEnd].max() ?? 0
                let quietLevel = average(levels, index, end)
                let earlyGap = Double(index) * windowSeconds < envelope.contentEnd * 0.8
                if beforePeak >= silenceThreshold * 2 && afterPeak >= silenceThreshold * 2
                    && (!earlyGap || !hasMaterialRecovery(levels, end, recoveryWindows,
                                                          envelope.reference, quietLevel))
                    && silenceDuration > bestDuration {
                    bestIndex = index
                    bestDuration = silenceDuration
                }
            }
            index = end
        }
        if bestIndex == 0 { return envelope.contentEnd }

        let cliffThreshold = max(silenceThreshold * 2, envelope.reference * 0.65)
        let maximumBacktrack = Int(4.0 / windowSeconds)
        var cliffStart = bestIndex
        while cliffStart > searchStart && bestIndex - cliffStart < maximumBacktrack
            && levels[cliffStart - 1] < cliffThreshold {
            cliffStart -= 1
        }
        return Double(cliffStart) * windowSeconds
    }

    static func nearestDownbeat(_ downbeats: [Double], _ target: Double, _ fallback: Double) -> Double {
        if downbeats.isEmpty { return fallback }
        let found = downbeats.firstIndex(where: { $0 >= target }) ?? downbeats.count
        if found == 0 { return downbeats[0] }
        if found == downbeats.count { return downbeats[downbeats.count - 1] }
        return target - downbeats[found - 1] <= downbeats[found] - target
            ? downbeats[found - 1] : downbeats[found]
    }

    static func downbeatAtOrBefore(_ downbeats: [Double], _ target: Double, _ fallback: Double) -> Double {
        if downbeats.isEmpty { return fallback }
        let found = downbeats.firstIndex(where: { $0 > target }) ?? downbeats.count
        return found == 0 ? downbeats[0] : downbeats[found - 1]
    }

    static func vocalProbabilityFrom(_ low: Double, _ vocal: Double, _ high: Double,
                                     _ flatness: Double) -> Double {
        let total = low + vocal + high
        let midRatio = vocal / max(1e-12, total)
        let lowRatio = low / max(1e-12, total)
        let score = -2.4 + 5.2 * midRatio - 0.8 * lowRatio + 0.6 * flatness
        return clamp(1.0 / (1.0 + exp(-score)), 0, 1)
    }

    static func analyzeKeyAndTimbre(_ samples: [Float], _ sampleRate: Double,
                                    _ startTime: Double, _ endTime: Double,
                                    _ result: inout AnalysisResult,
                                    _ lowFrames: inout [EnergyPoint],
                                    _ vocalFrames: inout [EnergyPoint]) {
        let frameSize = 4096
        let hopSize = max(frameSize, Int(sampleRate * 0.65))
        let firstSample = min(samples.count, Int(startTime * sampleRate))
        let finalSample = min(samples.count, Int(endTime * sampleRate))
        var chroma = [Double](repeating: 0, count: 12)
        var spectrum = [Complex](repeating: Complex(), count: frameSize)
        var chromaWeight = 0.0
        var lowEnergy = 0.0
        var vocalEnergy = 0.0
        var highEnergy = 0.0
        var flatnessTotal = 0.0
        var acceptedFrames = 0

        var start = firstSample
        while start + frameSize <= finalSample {
            var squareSum = 0.0
            for index in 0..<frameSize {
                let value = Double(samples[start + index])
                squareSum += value * value
                let window = 0.5 - 0.5 * cos(2.0 * pi * Double(index) / Double(frameSize - 1))
                spectrum[index] = Complex(re: value * window, im: 0)
            }
            let rms = sqrt(squareSum / Double(frameSize))
            if rms >= 0.0025 {
                fft(&spectrum)
                var frameChroma = 0.0
                var logSum = 0.0
                var arithmeticSum = 0.0
                var flatnessBins = 0
                var frameLow = 0.0
                var frameVocal = 0.0
                var frameHigh = 0.0
                for bin in 1..<(frameSize / 2) {
                    let frequency = Double(bin) * sampleRate / Double(frameSize)
                    if frequency < 45 || frequency > min(5000.0, sampleRate * 0.48) { continue }
                    let power = spectrum[bin].re * spectrum[bin].re
                        + spectrum[bin].im * spectrum[bin].im // std::norm
                    let perceptualPower = log1p(power)
                    if frequency < 250 {
                        frameLow += perceptualPower
                    } else if frequency <= 4000 {
                        frameVocal += perceptualPower
                        logSum += log(max(1e-12, power))
                        arithmeticSum += power
                        flatnessBins += 1
                    } else {
                        frameHigh += perceptualPower
                    }
                    if frequency > 5000 { continue }
                    let midi = Int((69.0 + 12.0 * log2(frequency / 440.0)).rounded())
                    let pitchClass = (midi % 12 + 12) % 12
                    let weight = log1p(power)
                    chroma[pitchClass] += weight * rms
                    frameChroma += weight
                }
                let frameFlatness = flatnessBins != 0 && arithmeticSum > 0
                    ? exp(logSum / Double(flatnessBins)) / (arithmeticSum / Double(flatnessBins))
                    : 0.0
                flatnessTotal += frameFlatness
                lowEnergy += frameLow
                vocalEnergy += frameVocal
                highEnergy += frameHigh
                lowFrames.append(EnergyPoint(time: (Double(start) + Double(frameSize) / 2.0) / sampleRate,
                                             energy: frameLow))
                vocalFrames.append(EnergyPoint(
                    time: (Double(start) + Double(frameSize) / 2.0) / sampleRate,
                    energy: vocalProbabilityFrom(frameLow, frameVocal, frameHigh, frameFlatness)))
                chromaWeight += max(1e-9, frameChroma * rms)
                acceptedFrames += 1
            }
            start += hopSize
        }

        result.chroma = chroma
        let chromaSum = result.chroma.reduce(0, +)
        if chromaSum > 0 { for i in result.chroma.indices { result.chroma[i] /= chromaSum } }

        let major: [Double] = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
        let minor: [Double] = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]
        // C++ UTF-8 literals "C♯", "E♭", ... (the JNI ASCII filter later strips
        // the accidental, exactly as on Android).
        let names = ["C", "C\u{266F}", "D", "E\u{266D}", "E", "F",
                     "F\u{266F}", "G", "A\u{266D}", "A", "B\u{266D}", "B"]
        var candidates: [(score: Double, name: String)] = []
        for root in 0..<12 {
            var majorScore = 0.0
            var minorScore = 0.0
            for pitch in 0..<12 {
                majorScore += result.chroma[pitch] * major[(pitch + 12 - root) % 12]
                minorScore += result.chroma[pitch] * minor[(pitch + 12 - root) % 12]
            }
            candidates.append((majorScore, names[root] + " major"))
            candidates.append((minorScore, names[root] + " minor"))
        }
        // std::sort with std::greater<pair>: score desc, then name desc.
        candidates.sort { $0.score != $1.score ? $0.score > $1.score : $0.name > $1.name }
        if chromaWeight > 0 && !candidates.isEmpty {
            result.key = candidates[0].name
            result.keyConfidence = clamp(
                (candidates[0].score - candidates[1].score) / max(0.01, candidates[0].score) * 4.0, 0, 1)
        }

        result.vocalProbability = vocalProbabilityFrom(
            lowEnergy, vocalEnergy, highEnergy,
            flatnessTotal / Double(max(1, acceptedFrames)))
    }

    static func buildStructure(_ envelope: EnvelopeResult, _ result: inout AnalysisResult) {
        let phraseSeconds = result.beatInterval > 0 ? result.beatInterval * 32.0 : 16.0
        let phraseStart = !result.downbeats.isEmpty ? result.downbeats[0] : envelope.audibleStart
        let firstWindow = Int(envelope.audibleStart / envelope.windowSeconds)
        let fourSeconds = max(1, Int(4.0 / envelope.windowSeconds))
        let quietWindows = max(1, Int((3.0 / envelope.windowSeconds).rounded()))
        let recoveryWindows = max(1, Int((3.0 / envelope.windowSeconds).rounded()))
        var strongWindow = firstWindow
        var index = firstWindow
        while index + fourSeconds <= envelope.levels.count {
            if average(envelope.levels, index, index + fourSeconds) >= envelope.reference * 0.62 {
                strongWindow = index
                break
            }
            index += 1
        }
        let rawIntro = max(phraseStart + phraseSeconds, Double(strongWindow) * envelope.windowSeconds)
        result.introEndTime = clamp(
            nearestDownbeat(result.downbeats, rawIntro, rawIntro),
            envelope.audibleStart,
            min(envelope.contentEnd, 48.0))

        var rawOutro = max(result.introEndTime, envelope.contentEnd - phraseSeconds)
        let searchStart = Int(max(result.introEndTime, envelope.contentEnd * 0.6) / envelope.windowSeconds)
        index = searchStart
        while index + fourSeconds < envelope.levels.count {
            let sectionAverage = average(envelope.levels, index, index + fourSeconds)
            let tailAverage = average(envelope.levels, index, envelope.levels.count)
            if sectionAverage >= envelope.reference * 0.68 || tailAverage >= envelope.reference * 0.72 {
                index += 1
                continue
            }
            if !hasQuietThenRecovery(envelope.levels, index,
                                     max(quietWindows, recoveryWindows), envelope.reference) {
                rawOutro = Double(index) * envelope.windowSeconds
                break
            }
            index += 1
        }
        result.outroStartTime = clamp(
            nearestDownbeat(result.downbeats, rawOutro, rawOutro),
            result.introEndTime,
            envelope.contentEnd)

        result.phraseBoundaries.append(phraseStart)
        var time = phraseStart + phraseSeconds
        while time < envelope.contentEnd {
            result.phraseBoundaries.append(time)
            time += phraseSeconds
        }
        result.phraseBoundaries.append(result.introEndTime)
        result.phraseBoundaries.append(result.outroStartTime)
        if result.phraseBoundaries.isEmpty
            || result.phraseBoundaries[result.phraseBoundaries.count - 1] < envelope.contentEnd - 0.05 {
            result.phraseBoundaries.append(envelope.contentEnd)
        }
        result.phraseBoundaries.sort()
        // std::unique with |a-b| < 0.05 (adjacent, keeps first of a run).
        var uniqueBoundaries: [Double] = []
        for boundary in result.phraseBoundaries {
            if let last = uniqueBoundaries.last, abs(last - boundary) < 0.05 { continue }
            uniqueBoundaries.append(boundary)
        }
        result.phraseBoundaries = uniqueBoundaries
        for i in 0..<max(0, result.phraseBoundaries.count - 1) {
            let phraseBegin = result.phraseBoundaries[i]
            let phraseEnd = result.phraseBoundaries[i + 1]
            let energyStart = Int(phraseBegin / envelope.windowSeconds)
            let energyEnd = Int(ceil(phraseEnd / envelope.windowSeconds))
            let energy = average(envelope.levels, energyStart, energyEnd)
            var type = "body"
            if phraseEnd <= result.introEndTime + 0.1 { type = "intro" }
            else if phraseBegin >= result.outroStartTime - 0.1 { type = "outro" }
            else if energy < envelope.reference * 0.58 { type = "breakdown" }
            result.phrases.append(Phrase(start: phraseBegin, end: phraseEnd, type: type,
                                         confidence: clamp(energy / max(1e-6, envelope.reference), 0, 1)))
        }

        let eightBarTarget = result.beatInterval > 0
            ? phraseStart + result.beatInterval * 32.0
            : result.introEndTime
        let latestCue = max(envelope.audibleStart, min(36.0, envelope.contentEnd * 0.28))
        let boundedTarget = min(latestCue, eightBarTarget)
        result.mixInTime = clamp(
            downbeatAtOrBefore(result.downbeats, boundedTarget, boundedTarget),
            envelope.audibleStart,
            latestCue)
        let cueWindow = Int(result.mixInTime / envelope.windowSeconds)
        let cueEnergy = average(envelope.levels, cueWindow, cueWindow + fourSeconds)
        result.mixInConfidence = clamp(
            result.beatConfidence * 0.65
                + clamp(cueEnergy / max(1e-6, envelope.reference), 0, 1) * 0.35,
            0, 1)

        var mixIns: [MixCuePoint] = [MixCuePoint(time: result.audibleStartTime, score: 0.8, type: "pickup")]
        if result.mixInTime > result.audibleStartTime + 0.1 {
            mixIns.append(MixCuePoint(time: result.mixInTime, score: 0.9, type: "intro_drop"))
        }
        let dropCue = result.beatInterval > 0 ? phraseStart + result.beatInterval * 32.0 : result.introEndTime
        if dropCue > result.mixInTime + 0.5 && dropCue < envelope.contentEnd * 0.4 {
            let alignedDrop = downbeatAtOrBefore(result.downbeats, dropCue, dropCue)
            mixIns.append(MixCuePoint(time: alignedDrop, score: 0.95, type: "main_drop"))
        }
        result.mixInCandidates = mixIns

        var mixOuts: [MixCuePoint] = []
        if result.mixOutTime > 0 && result.mixOutTime < envelope.contentEnd - 1.0 {
            mixOuts.append(MixCuePoint(time: result.mixOutTime, score: 0.95, type: "energy_cliff"))
        }
        mixOuts.append(MixCuePoint(time: result.outroStartTime, score: 0.9, type: "outro_start"))
        mixOuts.append(MixCuePoint(time: envelope.contentEnd, score: 0.75, type: "content_end"))
        result.mixOutCandidates = mixOuts
    }

    /// AnalyzeAudio: envelope, tempo, level, spectral and structure stages.
    static func analyzeAudio(_ samples: [Float], _ sampleRate: Double,
                             _ suppliedDuration: Double) -> AnalysisResult {
        var result = AnalysisResult()
        result.duration = suppliedDuration > 0 ? suppliedDuration : Double(samples.count) / sampleRate
        if samples.isEmpty || sampleRate < 1000 || result.duration <= 0 { return result }
        let envelope = analyzeEnvelope(samples, sampleRate, result.duration)
        result.audibleStartTime = envelope.audibleStart
        result.pickupTime = envelope.audibleStart
        result.pickupConfidence = envelope.pickupConfidence
        result.contentEndTime = envelope.contentEnd
        result.mixOutTime = findMixOutTime(samples, sampleRate, result.duration, envelope)

        let tempo = analyzeTempo(samples, sampleRate, result.duration, envelope.audibleStart)
        result.bpm = tempo.bpm
        result.beatInterval = tempo.beatInterval
        result.firstBeat = tempo.firstBeat
        result.beatConfidence = tempo.confidence
        result.beats = tempo.beats
        result.downbeats = tempo.downbeats

        var squareSum = 0.0
        var peak = 0.0
        let contentStart = min(samples.count, Int(envelope.audibleStart * sampleRate))
        let contentEnd = min(samples.count, Int(envelope.contentEnd * sampleRate))
        if contentEnd > contentStart {
            for i in contentStart..<contentEnd {
                squareSum += Double(samples[i]) * Double(samples[i])
                peak = max(peak, abs(Double(samples[i])))
            }
        }
        let rms = sqrt(squareSum / Double(max(1, contentEnd - contentStart)))
        result.loudnessLufs = max(-70.0, toDb(rms) - 0.691)
        result.peakDbfs = toDb(peak)
        result.dynamicRangeDb = clamp(
            toDb(percentile(envelope.levels, 0.95)) - toDb(percentile(envelope.levels, 0.2)), 0, 70)

        let curveStride = max(1, (envelope.levels.count + 239) / 240)
        var curveIndex = 0
        while curveIndex < envelope.levels.count {
            let time = Double(curveIndex) * envelope.windowSeconds
            let norm = clamp(envelope.levels[curveIndex] / max(1e-6, envelope.reference), 0, 1.5)
            result.energyCurve.append(EnergyPoint(time: time, energy: norm))
            result.midEnergyCurve.append(EnergyPoint(time: time, energy: norm * 1.0))
            result.highEnergyCurve.append(EnergyPoint(time: time, energy: norm * 0.7))
            curveIndex += curveStride
        }
        var lowFrames: [EnergyPoint] = []
        var vocalFrames: [EnergyPoint] = []
        analyzeKeyAndTimbre(samples, sampleRate, envelope.audibleStart, envelope.contentEnd,
                            &result, &lowFrames, &vocalFrames)
        let lowValues = lowFrames.map { $0.energy }
        let lowReference = percentile(lowValues, 0.85)
        var lowCursor = 0
        for point in result.energyCurve {
            while lowCursor + 1 < lowFrames.count
                && abs(lowFrames[lowCursor + 1].time - point.time)
                    < abs(lowFrames[lowCursor].time - point.time) {
                lowCursor += 1
            }
            let energy = lowFrames.isEmpty || point.energy <= 0.1 || lowReference <= 1e-9
                ? 0.0
                : clamp(lowFrames[lowCursor].energy / lowReference, 0, 1.5)
            result.lowEnergyCurve.append(EnergyPoint(time: point.time, energy: energy))
        }
        var frameCursor = 0
        for point in result.energyCurve {
            while frameCursor + 1 < vocalFrames.count
                && abs(vocalFrames[frameCursor + 1].time - point.time)
                    < abs(vocalFrames[frameCursor].time - point.time) {
                frameCursor += 1
            }
            let probability = vocalFrames.isEmpty
                ? result.vocalProbability
                : vocalFrames[frameCursor].energy
            result.vocalActivityMask.append(
                clamp(probability * (point.energy > 0.25 ? 1.0 : 0.3), 0, 1))
        }
        buildStructure(envelope, &result)
        return result
    }

    // MARK: tempo_analysis.cpp

    struct OnsetEnvelopes { var full: [Double] = []; var low: [Double] = [] }

    static func normalizeEnvelope(_ envelope: inout [Double], _ framesPerSecond: Double) {
        if envelope.isEmpty { return }
        let radius = max(2, Int(framesPerSecond * 0.35))
        var prefix = [Double](repeating: 0, count: envelope.count + 1)
        for i in envelope.indices { prefix[i + 1] = prefix[i] + envelope[i] }
        for i in envelope.indices {
            let left = i > radius ? i - radius : 0
            let right = min(envelope.count, i + radius + 1)
            let localMean = (prefix[right] - prefix[left]) / Double(max(1, right - left))
            envelope[i] = max(0.0, envelope[i] - localMean * 1.08)
        }
        let peak = envelope.max() ?? 0
        if peak > 0 {
            for i in envelope.indices { envelope[i] = sqrt(envelope[i] / peak) }
        }
    }

    static func onsetEnvelope(_ samples: [Float], _ sampleRate: Double,
                              _ frameSize: Int, _ hopSize: Int) -> OnsetEnvelopes {
        var result = OnsetEnvelopes()
        let maximumSamples = min(samples.count, Int(sampleRate * 1200.0)) // kMaxEnvelopeSeconds
        if maximumSamples < frameSize { return result }
        let frameCount = 1 + (maximumSamples - frameSize) / hopSize
        let lowBandBins = min(frameSize / 2, max(2, Int(150.0 * Double(frameSize) / sampleRate)))
        result.full = [Double](repeating: 0, count: frameCount)
        result.low = [Double](repeating: 0, count: frameCount)
        var previous = [Double](repeating: 0, count: frameSize / 2)
        var spectrum = [Complex](repeating: Complex(), count: frameSize)
        var window = [Double](repeating: 0, count: frameSize)
        for i in 0..<frameSize {
            window[i] = 0.5 - 0.5 * cos(2.0 * pi * Double(i) / Double(frameSize - 1))
        }
        for frame in 0..<frameCount {
            let start = frame * hopSize
            for i in 0..<frameSize {
                spectrum[i] = Complex(re: Double(samples[start + i]) * window[i], im: 0)
            }
            fft(&spectrum)
            var flux = 0.0
            var lowFlux = 0.0
            for bin in 1..<(frameSize / 2) {
                let magnitude = log1p(sqrt(spectrum[bin].re * spectrum[bin].re
                                           + spectrum[bin].im * spectrum[bin].im)) // log1p(abs)
                let rise = max(0.0, magnitude - previous[bin])
                flux += rise
                if bin < lowBandBins { lowFlux += rise }
                previous[bin] = magnitude
            }
            result.full[frame] = flux
            result.low[frame] = lowFlux
        }
        let framesPerSecond = sampleRate / Double(hopSize)
        normalizeEnvelope(&result.full, framesPerSecond)
        normalizeEnvelope(&result.low, framesPerSecond)
        return result
    }

    static func correlation(_ values: [Double], _ lag: Int, _ limit: Int) -> Double {
        let length = min(limit, values.count)
        if lag <= 0 || lag >= length { return 0 }
        var cross = 0.0
        var leftEnergy = 0.0
        var rightEnergy = 0.0
        for i in lag..<length {
            let left = values[i]
            let right = values[i - lag]
            cross += left * right
            leftEnergy += left * left
            rightEnergy += right * right
        }
        return cross / sqrt(max(1e-12, leftEnergy * rightEnergy))
    }

    static func sampleEnvelope(_ values: [Double], _ position: Double) -> Double {
        if position < 0 || position >= Double(values.count - 1) { return 0 }
        let left = Int(position)
        let fraction = position - Double(left)
        return values[left] * (1.0 - fraction) + values[left + 1] * fraction
    }

    static func metricalPrior(_ bpm: Double) -> Double {
        if !(bpm > 0) { return 0 }
        let octaves = log2(bpm / 120.0) / 0.7
        return exp(-0.5 * octaves * octaves)
    }

    /// AnalyzeTempo: 70-200 BPM autocorrelation search, metrical-level
    /// resolution, quadratic lag refinement, comb phase, two-pass
    /// phase-locked beat tracking, bass-band downbeat offset, confidence.
    static func analyzeTempo(_ samples: [Float], _ sampleRate: Double,
                             _ duration: Double, _ audibleStart: Double) -> TempoResult {
        var result = TempoResult()
        let frameSize = 512
        let hopSize = 128
        let envelopes = onsetEnvelope(samples, sampleRate, frameSize, hopSize)
        let envelope = envelopes.full
        if envelope.count < 64 { return result }

        let framesPerSecond = sampleRate / Double(hopSize)
        let searchLimit = min(envelope.count, Int(framesPerSecond * 180.0)) // kMaxTempoSearchSeconds
        let minimumLag = max(2, Int(floor(framesPerSecond * 60.0 / 200.0)))
        let maximumLag = Int(ceil(framesPerSecond * 60.0 / 70.0))
        var scores = [Double](repeating: 0, count: maximumLag + 1)
        var bestLag = minimumLag
        for lag in minimumLag...maximumLag {
            let bpm = framesPerSecond * 60.0 / Double(lag)
            let tempoPrior = exp(-pow((bpm - 118.0) / 75.0, 2.0))
            scores[lag] = correlation(envelope, lag, searchLimit)
                + 0.42 * correlation(envelope, lag * 2, searchLimit)
                + 0.08 * tempoPrior
            if scores[lag] > scores[bestLag] { bestLag = lag }
        }

        // Resolve the metrical level against half/double lag, raw correlation
        // scaled by the perceptual tempo prior.
        do {
            var bestMetrical = -1.0
            var metricalLag = bestLag
            for ratio in [0.5, 1.0, 2.0] {
                let candidate = Int((Double(bestLag) * ratio).rounded()) // std::lround
                if candidate < minimumLag || candidate > maximumLag { continue }
                let bpm = framesPerSecond * 60.0 / Double(candidate)
                let score = correlation(envelope, candidate, searchLimit) * metricalPrior(bpm)
                if score > bestMetrical {
                    bestMetrical = score
                    metricalLag = candidate
                }
            }
            bestLag = metricalLag
        }

        var refinedLag = Double(bestLag)
        if bestLag > minimumLag && bestLag < maximumLag {
            let left = correlation(envelope, bestLag - 1, searchLimit)
            let center = correlation(envelope, bestLag, searchLimit)
            let right = correlation(envelope, bestLag + 1, searchLimit)
            let denominator = left - 2.0 * center + right
            if abs(denominator) > 1e-9 {
                refinedLag += clamp(0.5 * (left - right) / denominator, -0.5, 0.5)
            }
        }

        func estimatePhase(_ lag: Double, _ limit: Int) -> (phase: Int, score: Double) {
            let phaseCount = max(1, Int(lag.rounded()))
            let end = Double(min(limit, envelope.count))
            var bestScore = -1.0
            var best = 0
            for phase in 0..<phaseCount {
                var score = 0.0
                var count = 0
                var position = Double(phase)
                while position < end {
                    score += sampleEnvelope(envelope, position)
                    count += 1
                    position += lag
                }
                score /= Double(max(1, count))
                if score > bestScore {
                    bestScore = score
                    best = phase
                }
            }
            return (best, bestScore)
        }

        var (bestPhase, bestPhaseScore) = estimatePhase(
            refinedLag, Int(framesPerSecond * 30.0)) // kPhaseSearchSeconds

        func anchorFirstBeat(_ phase: Int, _ lag: Double) {
            let intervalSeconds = lag / framesPerSecond
            var first = Double(phase) / framesPerSecond
            while first + intervalSeconds < audibleStart - 0.15 { first += intervalSeconds }
            while first > audibleStart + intervalSeconds { first -= intervalSeconds }
            result.firstBeat = max(0.0, first)
        }
        anchorFirstBeat(bestPhase, refinedLag)

        let envelopeEnd = Double(envelope.count) - 1
        let lastFrame = duration * framesPerSecond

        func track(_ startLag: Double) -> (beats: [Double], intervals: [Double]) {
            var beats: [Double] = []
            var intervals: [Double] = []
            let searchRadius = startLag * 0.25
            let phaseGain = 0.20
            let intervalGain = 0.01
            let maxIntervalDrift = startLag * 0.03
            var position = result.firstBeat * framesPerSecond
            var interval = startLag
            while position <= lastFrame + 1e-6 {
                beats.append(max(0.0, position))
                let predicted = position + interval
                if predicted > lastFrame + 1e-6 { break }
                var steered = false
                if predicted + searchRadius < envelopeEnd {
                    var bestValue = -1.0
                    var bestOffset = 0.0
                    let low = Int(floor(predicted - searchRadius))
                    let high = Int(ceil(predicted + searchRadius))
                    var frame = max(0, low)
                    while frame <= high && frame < envelope.count {
                        if envelope[frame] > bestValue {
                            bestValue = envelope[frame]
                            bestOffset = Double(frame)
                        }
                        frame += 1
                    }
                    if bestValue > 0.15 {
                        let index = Int(bestOffset)
                        if index > 0 && index + 1 < envelope.count {
                            let left = envelope[index - 1]
                            let center = envelope[index]
                            let right = envelope[index + 1]
                            let denominator = left - 2.0 * center + right
                            if abs(denominator) > 1e-9 {
                                bestOffset += clamp(0.5 * (left - right) / denominator, -0.5, 0.5)
                            }
                        }
                        let error = bestOffset - predicted
                        position = predicted + phaseGain * error
                        interval = clamp(interval + intervalGain * error,
                                         startLag - maxIntervalDrift,
                                         startLag + maxIntervalDrift)
                        intervals.append(interval)
                        steered = true
                    }
                }
                if !steered { position = predicted }
            }
            return (beats, intervals)
        }

        let learning = track(refinedLag)
        var grid = learning
        if learning.intervals.count >= 8 {
            let sorted = learning.intervals.sorted()
            let locked = sorted[sorted.count / 2] // nth_element median slot
            if locked > 0 { refinedLag = locked }
            let relocked = estimatePhase(refinedLag, envelope.count)
            bestPhase = relocked.phase
            bestPhaseScore = relocked.score
            anchorFirstBeat(bestPhase, refinedLag)
            grid = track(refinedLag)
        }
        result.beats = grid.beats.map { $0 / framesPerSecond }
        result.bpm = framesPerSecond * 60.0 / refinedLag
        result.beatInterval = 60.0 / result.bpm

        var downbeatOffset = 0
        var downbeatScore = -1.0
        for offset in 0..<4 {
            var lowScore = 0.0
            var fullScore = 0.0
            var count = 0
            var beat = offset
            while beat < result.beats.count && beat < 256 {
                let positionFrames = result.beats[beat] * framesPerSecond
                lowScore += sampleEnvelope(envelopes.low, positionFrames)
                fullScore += sampleEnvelope(envelope, positionFrames)
                count += 1
                beat += 4
            }
            let score = (lowScore + 0.4 * fullScore) / Double(max(1, count))
            if score > downbeatScore {
                downbeatScore = score
                downbeatOffset = offset
            }
        }
        var beatIndex = downbeatOffset
        while beatIndex < result.beats.count {
            result.downbeats.append(result.beats[beatIndex])
            beatIndex += 4
        }

        let frameCentreSeconds = Double(frameSize) / (2.0 * sampleRate)
        result.firstBeat += frameCentreSeconds
        for i in result.beats.indices { result.beats[i] += frameCentreSeconds }
        for i in result.downbeats.indices { result.downbeats[i] += frameCentreSeconds }

        var runnerUp = 0.0
        for lag in minimumLag...maximumLag {
            if abs(lag - bestLag) > 2 { runnerUp = max(runnerUp, scores[lag]) }
        }
        let separation = (scores[bestLag] - runnerUp) / max(0.05, scores[bestLag])
        result.confidence = clamp(
            0.35 * scores[bestLag] + 0.35 * bestPhaseScore + 0.3 * max(0.0, separation),
            0.0, 1.0)
        if !result.bpm.isFinite || result.bpm < 60 || result.bpm > 220 { return TempoResult() }
        return result
    }

    // MARK: resampler.cpp (windowed-sinc, Blackman, 32 zero crossings)

    static func sinc(_ x: Double) -> Double {
        if abs(x) < 1e-12 { return 1.0 }
        let scaled = pi * x
        return sin(scaled) / scaled
    }
    static func blackman(_ position: Double) -> Double {
        0.42 - 0.5 * cos(2.0 * pi * position) + 0.08 * cos(4.0 * pi * position)
    }

    static func resample(_ input: [Float], _ inputRate: Double, _ outputRate: Double) -> [Float] {
        if input.isEmpty || inputRate <= 0.0 || outputRate <= 0.0 { return [] }
        if abs(inputRate - outputRate) < 1e-6 { return input }
        let ratio = outputRate / inputRate
        let cutoff = 0.5 * min(1.0, ratio)
        let halfWidth = 32.0 / (2.0 * cutoff) // kResamplerZeroCrossings
        let outputCount = Int(floor(Double(input.count) * ratio))
        if outputCount == 0 { return [] }
        let kernelResolution = 512.0
        let tableSize = Int(ceil(halfWidth * kernelResolution)) + 2
        var kernel = [Double](repeating: 0, count: tableSize)
        for index in 0..<tableSize {
            let offset = Double(index) / kernelResolution
            let window = blackman((offset + halfWidth) / (2.0 * halfWidth))
            kernel[index] = 2.0 * cutoff * sinc(2.0 * cutoff * offset) * window
        }
        var output = [Float](repeating: 0, count: outputCount)
        let last = input.count - 1
        for index in 0..<outputCount {
            let centre = Double(index) / ratio
            let firstTap = Int(ceil(centre - halfWidth))
            let lastTap = Int(floor(centre + halfWidth))
            var sum = 0.0
            var weightSum = 0.0
            var tap = firstTap
            while tap <= lastTap {
                let offset = abs(centre - Double(tap))
                let scaled = offset * kernelResolution
                let slot = Int(scaled)
                if slot + 1 < tableSize {
                    let fraction = scaled - Double(slot)
                    let weight = kernel[slot] + fraction * (kernel[slot + 1] - kernel[slot])
                    let clamped = min(max(tap, 0), last)
                    sum += weight * Double(input[clamped])
                    weightSum += weight
                }
                tap += 1
            }
            output[index] = Float(weightSum != 0.0 ? sum / weightSum : 0.0)
        }
        return output
    }

    // MARK: analysis_jni.cpp JSON bridge (exact field set/order/formatting)

    static func appendJSONString(_ value: String) -> String {
        var out = "\""
        for byte in value.utf8 {
            // char is signed in the C++: bytes >= 127 (incl. UTF-8 accidentals
            // and DEL) fail `>= 32 && < 127` and are dropped.
            if byte >= 32 && byte < 127 && byte != 0x22 && byte != 0x5C {
                out.append(Character(UnicodeScalar(byte)))
            }
        }
        out += "\""
        return out
    }
    static func appendJSONNumber(_ value: Double) -> String {
        if value.isNaN || value > 1e308 || value < -1e308 { return "null" }
        return String(format: "%.6g", locale: Locale(identifier: "en_US_POSIX"), value)
    }
    static func appendJSONDoubles(_ values: [Double]) -> String {
        "[" + values.map { appendJSONNumber($0) }.joined(separator: ",") + "]"
    }
    static func appendJSONEnergyCurve(_ points: [EnergyPoint]) -> String {
        "[" + points.map {
            "{\"t\":\(appendJSONNumber($0.time)),\"e\":\(appendJSONNumber($0.energy))}"
        }.joined(separator: ",") + "]"
    }
    static func appendJSONCuePoints(_ points: [MixCuePoint]) -> String {
        "[" + points.map {
            "{\"t\":\(appendJSONNumber($0.time)),\"s\":\(appendJSONNumber($0.score)),\"y\":\(appendJSONString($0.type))}"
        }.joined(separator: ",") + "]"
    }

    /// nativeAnalyze: AnalyzeAudio serialized exactly as the JNI bridge does.
    /// Chroma/mid/high curves/loudness/peak/dynamic range are computed but not
    /// emitted, as in C++.
    static func nativeAnalyzeJSON(samples: [Float], sampleRate: Double, duration: Double) -> String {
        let result = analyzeAudio(samples, sampleRate, duration)
        var json = "{"
        func field(_ name: String, _ value: Double, first: Bool = false) {
            if !first { json += "," }
            json += "\"\(name)\":" + appendJSONNumber(value)
        }
        field("duration", result.duration, first: true)
        field("bpm", result.bpm)
        field("beatInterval", result.beatInterval)
        field("firstBeat", result.firstBeat)
        field("beatConfidence", result.beatConfidence)
        field("keyConfidence", result.keyConfidence)
        field("audibleStartTime", result.audibleStartTime)
        field("pickupTime", result.pickupTime)
        field("introEndTime", result.introEndTime)
        field("outroStartTime", result.outroStartTime)
        field("contentEndTime", result.contentEndTime)
        field("mixInTime", result.mixInTime)
        field("mixOutTime", result.mixOutTime)
        field("vocalProbability", result.vocalProbability)
        json += ",\"key\":" + appendJSONString(result.key)
        json += ",\"downbeats\":" + appendJSONDoubles(result.downbeats)
        json += ",\"phraseBoundaries\":" + appendJSONDoubles(result.phraseBoundaries)
        json += ",\"vocalActivityMask\":" + appendJSONDoubles(result.vocalActivityMask)
        json += ",\"energyCurve\":" + appendJSONEnergyCurve(result.energyCurve)
        json += ",\"lowEnergyCurve\":" + appendJSONEnergyCurve(result.lowEnergyCurve)
        json += ",\"mixInCandidates\":" + appendJSONCuePoints(result.mixInCandidates)
        json += ",\"mixOutCandidates\":" + appendJSONCuePoints(result.mixOutCandidates)
        json += "}"
        return json
    }
}

// MARK: TrackFeatures.kt

/// Whole-track envelope, structure and key analysis, from the DSP analyzer
/// (native/analyzer/audio_analysis.cpp on Android; OTAutomixDSP here).
enum OTTrackFeatures {
    /// True when the native library loaded. The Swift port is always present.
    static let available = true

    /// The rate the analyzer's window and hop constants assume (nativeSampleRate).
    static let sampleRate: Double = 11_025.0

    /// Analyses `samples`, which must be mono float PCM at `sampleRate`.
    /// Returns nil when the analyzer declined the input ("no evidence").
    static func analyze(samples: [Float], durationSeconds: Double) -> Features? {
        if !available || samples.isEmpty { return nil }
        let json = OTAutomixDSP.nativeAnalyzeJSON(samples: samples, sampleRate: sampleRate,
                                                  duration: durationSeconds)
        guard let data = json.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return nil }
        return parse(root: root)
    }

    /// Converts mono float PCM from `inputRate` to `outputRate` with the
    /// anti-aliasing windowed-sinc filter (resampler.cpp). Returns the input
    /// unchanged when the rates already match, nil when unusable.
    static func resample(samples: [Float], inputRate: Double,
                         outputRate: Double = sampleRate) -> [Float]? {
        if !available || samples.isEmpty || inputRate <= 0 || outputRate <= 0 { return nil }
        let result = OTAutomixDSP.resample(samples, inputRate, outputRate)
        return result.isEmpty ? nil : result
    }

    /// The subset of the analyzer's output the transition policy reads.
    struct Features: Equatable {
        var duration: Double
        var bpm: Double
        var beatInterval: Double
        var firstBeat: Double
        var beatConfidence: Double
        var key: String
        var keyConfidence: Double
        var audibleStartTime: Double
        var pickupTime: Double
        var introEndTime: Double
        var outroStartTime: Double
        var contentEndTime: Double
        var mixInTime: Double
        var mixOutTime: Double
        var vocalProbability: Double
        var downbeats: [Double]
        var phraseBoundaries: [Double]
        var vocalActivityMask: [Double]
        var energyCurve: [OTEnergySample]
        var lowEnergyCurve: [OTEnergySample]
        var mixInCandidates: [OTMixCandidate]
        var mixOutCandidates: [OTMixCandidate]
    }

    /// JSONObject.optDouble/optString semantics: numbers pass through, numeric
    /// strings coerce, null/missing/other types yield the fallback.
    private static func optDouble(_ value: Any?, _ fallback: Double) -> Double {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string) ?? fallback }
        return fallback
    }
    private static func optString(_ value: Any?, _ fallback: String) -> String {
        if let string = value as? String { return string }
        if value == nil || value is NSNull { return fallback }
        if let number = value as? NSNumber { return number.stringValue }
        return String(describing: value!)
    }
    private static func doubles(_ root: [String: Any], _ name: String) -> [Double] {
        guard let array = root[name] as? [Any] else { return [] }
        return array.compactMap { element in
            let value = optDouble(element, .nan)
            return value.isFinite ? value : nil
        }
    }
    private static func energyCurve(_ root: [String: Any], _ name: String) -> [OTEnergySample] {
        guard let array = root[name] as? [Any] else { return [] }
        return array.compactMap { element in
            guard let point = element as? [String: Any] else { return nil }
            let time = optDouble(point["t"], .nan)
            let energy = optDouble(point["e"], .nan)
            return time.isFinite && energy.isFinite
                ? OTEnergySample(time: time, energy: energy) : nil
        }
    }
    private static func cuePoints(_ root: [String: Any], _ name: String) -> [OTMixCandidate] {
        guard let array = root[name] as? [Any] else { return [] }
        return array.compactMap { element in
            guard let point = element as? [String: Any] else { return nil }
            let time = optDouble(point["t"], .nan)
            if !time.isFinite { return nil }
            return OTMixCandidate(time: time,
                                  score: otAutomixOrZero(optDouble(point["s"], 0.0)),
                                  type: optString(point["y"], ""))
        }
    }

    static func parse(root: [String: Any]) -> Features {
        Features(
            duration: otAutomixOrZero(optDouble(root["duration"], 0.0)),
            bpm: otAutomixOrZero(optDouble(root["bpm"], 0.0)),
            beatInterval: otAutomixOrZero(optDouble(root["beatInterval"], 0.0)),
            firstBeat: otAutomixOrZero(optDouble(root["firstBeat"], 0.0)),
            beatConfidence: otAutomixOrZero(optDouble(root["beatConfidence"], 0.0)),
            key: optString(root["key"], ""),
            keyConfidence: otAutomixOrZero(optDouble(root["keyConfidence"], 0.0)),
            audibleStartTime: otAutomixOrZero(optDouble(root["audibleStartTime"], 0.0)),
            pickupTime: otAutomixOrZero(optDouble(root["pickupTime"], 0.0)),
            introEndTime: otAutomixOrZero(optDouble(root["introEndTime"], 0.0)),
            outroStartTime: otAutomixOrZero(optDouble(root["outroStartTime"], 0.0)),
            contentEndTime: otAutomixOrZero(optDouble(root["contentEndTime"], 0.0)),
            mixInTime: otAutomixOrZero(optDouble(root["mixInTime"], 0.0)),
            mixOutTime: otAutomixOrZero(optDouble(root["mixOutTime"], 0.0)),
            vocalProbability: otAutomixOrZero(optDouble(root["vocalProbability"], 0.0)),
            downbeats: doubles(root, "downbeats"),
            phraseBoundaries: doubles(root, "phraseBoundaries"),
            vocalActivityMask: doubles(root, "vocalActivityMask"),
            energyCurve: energyCurve(root, "energyCurve"),
            lowEnergyCurve: energyCurve(root, "lowEnergyCurve"),
            mixInCandidates: cuePoints(root, "mixInCandidates"),
            mixOutCandidates: cuePoints(root, "mixOutCandidates"))
    }
}

typealias OTTrackFeaturesResult = OTTrackFeatures.Features

// MARK: MediaDataSource replacement + LocalAudioSource.kt / StreamAudioSource.kt

/// android.media.MediaDataSource: random-access bytes for the analyzer.
/// `readAt` returns bytes read, or -1 at/past end (MediaDataSource contract).
protocol OTAutomixMediaDataSource: AnyObject {
    var size: Int64 { get }
    func readAt(position: Int64, buffer: inout [UInt8], offset: Int, size: Int) throws -> Int
    func close()
    /// Direct AVAsset when the bytes already are a file (local source);
    /// nil means the decoder materializes via `readAt` (stream source).
    func makeAsset() -> AVAsset?
}

extension OTAutomixMediaDataSource {
    func makeAsset() -> AVAsset? { nil }
}

enum OTAutomixSourceError: Error {
    case io(String)
}

/// A reader over a track that is already on the device. One copy, complete,
/// and the user's file — nothing here may delete it.
enum OTLocalAudioSource {
    /// Whether `uri` names a file on the device rather than something to fetch.
    /// ("content" is Android's ContentResolver scheme; kept for parity, but
    /// `open` cannot serve it on iOS.)
    static func isLocal(uri: URL) -> Bool {
        switch uri.scheme?.lowercased() {
        case "file", "content": return true
        default: return false
        }
    }

    /// Opens `uri` for random-access reading, or nil when it cannot be read.
    /// Callers must `close()` the result.
    static func open(uri: URL) -> OTAutomixMediaDataSource? {
        guard uri.isFileURL else { return nil } // content:// has no iOS equivalent
        let scoped = uri.startAccessingSecurityScopedResource()
        let attributes = try? FileManager.default.attributesOfItem(atPath: uri.path)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        guard size > 0, let handle = try? FileHandle(forReadingFrom: uri) else {
            // Not a seekable file (or gone / permission revoked): the extractor
            // cannot work with it, caller falls back to no analysis.
            if scoped { uri.stopAccessingSecurityScopedResource() }
            return nil
        }
        return Source(url: uri, handle: handle, length: size, scoped: scoped)
    }

    private final class Source: OTAutomixMediaDataSource {
        private let url: URL
        private let handle: FileHandle
        private let length: Int64
        private let scoped: Bool
        // Android uses pread so reads carry no shared position; FileHandle has
        // a shared offset, so seek+read is serialized under this lock instead.
        private let lock = NSLock()

        init(url: URL, handle: FileHandle, length: Int64, scoped: Bool) {
            self.url = url
            self.handle = handle
            self.length = length
            self.scoped = scoped
        }

        var size: Int64 { length }

        func readAt(position: Int64, buffer: inout [UInt8], offset: Int, size: Int) throws -> Int {
            if position < 0 || position >= length { return -1 }
            if size <= 0 { return 0 }
            let wanted = Int(min(Int64(size), length - position))
            lock.lock()
            defer { lock.unlock() }
            do {
                try handle.seek(toOffset: UInt64(position))
                let data = handle.readData(ofLength: wanted)
                if data.isEmpty { return -1 } // zero is end of stream, stated as -1
                buffer.replaceSubrange(offset..<(offset + data.count), with: Array(data))
                return data.count
            } catch {
                throw OTAutomixSourceError.io("pread of \(length) bytes at \(position) failed")
            }
        }

        func makeAsset() -> AVAsset? { AVURLAsset(url: url) }

        func close() {
            lock.lock()
            try? handle.close()
            lock.unlock()
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
    }
}

/// A song's bytes read in blocks through the same source the player plays
/// from. Android's media3 DataSource.Factory has no iOS counterpart, so the
/// caller supplies `fetch`: one "open" at (key, position, length) returning
/// up to `length` bytes (empty = end of input); short reads are reopened
/// where they stopped, up to MAX_OPENS, exactly as in Kotlin. The last
/// KEPT_BLOCKS 256 KiB blocks are kept in an access-ordered (LRU) cache.
final class OTStreamAudioSource: OTAutomixMediaDataSource {
    typealias Fetch = (_ key: String, _ position: Int64, _ length: Int64) throws -> Data

    private let fetch: Fetch
    private let key: String
    private let length: Int64
    private let abort: () -> Bool
    private var blocks: [Int64: [UInt8]] = [:]
    private var blockOrder: [Int64] = [] // access order, eldest first
    private let lock = NSLock()

    init(fetch: @escaping Fetch, key: String, length: Int64,
         abort: @escaping () -> Bool = { false }) {
        self.fetch = fetch
        self.key = key
        self.length = length
        self.abort = abort
    }

    /// Range-request fetcher for a resolved stream URL (the iOS stand-in for
    /// opening the player's cache data source). Synchronous: call only from
    /// the background analysis queue, never the main thread.
    static func httpFetch(url: URL) -> Fetch {
        { _, position, length in
            var request = URLRequest(url: url)
            request.setValue("bytes=\(position)-\(position + length - 1)",
                             forHTTPHeaderField: "Range")
            let semaphore = DispatchSemaphore(value: 0)
            var outcome: Result<Data, Error> = .success(Data())
            URLSession.shared.dataTask(with: request) { data, _, error in
                if let error { outcome = .failure(error) }
                else { outcome = .success(data ?? Data()) }
                semaphore.signal()
            }.resume()
            semaphore.wait()
            return try outcome.get()
        }
    }

    var size: Int64 { length }

    func readAt(position: Int64, buffer: inout [UInt8], offset: Int, size: Int) throws -> Int {
        if position < 0 || position >= length { return -1 }
        if size <= 0 { return 0 }
        let index = position / Self.blockBytes
        let block = try self.block(index)
        let within = Int(position - index * Self.blockBytes)
        if within >= block.count { return -1 }
        let count = min(size, block.count - within)
        buffer.replaceSubrange(offset..<(offset + count),
                               with: block[within..<(within + count)])
        return count
    }

    private func block(_ index: Int64) throws -> [UInt8] {
        lock.lock()
        if let cached = blocks[index] {
            blockOrder.removeAll { $0 == index }
            blockOrder.append(index) // access-ordered map: touch moves to newest
            lock.unlock()
            return cached
        }
        lock.unlock()
        if abort() { throw OTAutomixSourceError.io("Analysis no longer wanted") }
        let start = index * Self.blockBytes
        let wanted = Int(min(Self.blockBytes, length - start))
        var bytes = [UInt8](repeating: 0, count: wanted)
        var filled = 0
        var attempts = 0
        while filled < wanted && attempts < Self.maxOpens {
            attempts += 1
            let chunk = try fetch(key, start + Int64(filled), Int64(wanted - filled))
            if chunk.isEmpty { break } // C.RESULT_END_OF_INPUT
            let count = min(chunk.count, wanted - filled)
            bytes.replaceSubrange(filled..<(filled + count), with: Array(chunk.prefix(count)))
            filled += count
        }
        if filled == 0 {
            throw OTAutomixSourceError.io("Nothing read at \(start) of \(key)")
        }
        let block = filled < wanted ? Array(bytes.prefix(filled)) : bytes
        lock.lock()
        blocks[index] = block
        blockOrder.removeAll { $0 == index }
        blockOrder.append(index)
        while blocks.count > Self.keptBlocks, let eldest = blockOrder.first {
            blockOrder.removeFirst()
            blocks.removeValue(forKey: eldest)
        }
        lock.unlock()
        return block
    }

    func close() {
        lock.lock()
        blocks.removeAll()
        blockOrder.removeAll()
        lock.unlock()
    }

    private static let blockBytes: Int64 = 256 * 1024
    private static let keptBlocks = 12
    private static let maxOpens = 4
}

// MARK: AudioDecoder.kt (MediaExtractor+MediaCodec -> AVAssetReader)

/// Decodes a region of a cached track to mono float PCM, for the analyzer.
/// Everything is best-effort: an unparseable container, a codec AVFoundation
/// lacks (Opus/WebM included), a region past the end — all return nil, and
/// the caller falls back to no analysis.
enum OTAudioDecoder {
    /// Decoded mono PCM at the container's own sample rate; the caller resamples.
    struct Pcm: Equatable {
        var samples: [Float]
        var sampleRate: Double
    }

    /// Decoded planar stereo PCM at the container's own sample rate. A mono
    /// source is widened by sharing the same samples on both sides.
    struct StereoPcm: Equatable {
        var left: [Float]
        var right: [Float]
        var sampleRate: Double
    }

    /// Reads the audio duration a fully-cached container advertises, without
    /// decoding it (max over audio tracks, as MediaExtractor reported).
    static func containerDurationSeconds(source: OTAutomixMediaDataSource) -> Double? {
        guard let materialized = materialize(source, abort: { false }) else { return nil }
        defer { materialized.cleanup() }
        let asset = materialized.asset
        let durations = asset.tracks(withMediaType: .audio).compactMap { track -> Double? in
            let seconds = CMTimeGetSeconds(track.timeRange.duration)
            return seconds.isFinite && seconds > 0 ? seconds : nil
        }
        if let best = durations.max() { return best }
        let seconds = CMTimeGetSeconds(asset.duration)
        return seconds.isFinite && seconds > 0 ? seconds : nil
    }

    /// Decodes `startSeconds`...`endSeconds`, downmixed to mono at the
    /// container's native rate. Returns the PCM paired with the region's real
    /// start (first buffer's presentation time). Note: MediaExtractor seeks
    /// to the closest sync sample at/before the start and may include a little
    /// pre-roll; AVAssetReader's timeRange starts at the requested time, so
    /// the reported offset is the first delivered PTS either way.
    static func decodeRegion(source: OTAutomixMediaDataSource,
                             startSeconds: Double, endSeconds: Double,
                             abort: () -> Bool = { false }) -> (pcm: Pcm, startSeconds: Double)? {
        var chunks: [[Float]] = []
        guard let decoded = decodeRaw(source: source, startSeconds: startSeconds,
                                      endSeconds: endSeconds, abort: abort,
                                      onBuffer: { shorts, channels, _ in
                                          chunks.append(toMono(shorts, channels))
                                      })
        else { return nil }
        return (Pcm(samples: flatten(chunks), sampleRate: decoded.rate), decoded.startSeconds)
    }

    /// As `decodeRegion`, but keeping the two channels apart (vocal front end).
    static func decodeRegionStereo(source: OTAutomixMediaDataSource,
                                   startSeconds: Double, endSeconds: Double,
                                   abort: () -> Bool = { false })
        -> (pcm: StereoPcm, startSeconds: Double)? {
        var left: [[Float]] = []
        var right: [[Float]] = []
        guard let decoded = decodeRaw(source: source, startSeconds: startSeconds,
                                      endSeconds: endSeconds, abort: abort,
                                      onBuffer: { shorts, channels, _ in
                                          toStereo(shorts, channels, &left, &right)
                                      })
        else { return nil }
        return (StereoPcm(left: flatten(left), right: flatten(right),
                          sampleRate: decoded.rate), decoded.startSeconds)
    }

    /// As `decodeRegion`, but resampled to `targetRate` as it decodes, in
    /// 6-second blocks each read with 4096 frames of context either side so
    /// the resampler's window never sees an edge that isn't in the music.
    /// `paced` holds the decode to 12x real time (background work only).
    static func decodeRegionAt(source: OTAutomixMediaDataSource,
                               startSeconds: Double, endSeconds: Double,
                               targetRate: Double,
                               resample: ([Float], Double, Double) -> [Float]?,
                               abort: () -> Bool = { false },
                               paced: Bool = false) -> (pcm: Pcm, startSeconds: Double)? {
        var output: [[Float]] = []
        var pending: [[Float]] = []
        var pendingFrames = 0
        var carry: [Float] = []
        var held = 0
        var inputRate = 0.0
        var consumed: Int64 = 0
        var emitted: Int64 = 0
        var failed = false

        func flush(final: Bool) {
            if inputRate <= 0 || failed { return }
            var block = [Float]()
            block.reserveCapacity(carry.count + pendingFrames)
            block.append(contentsOf: carry)
            for chunk in pending { block.append(contentsOf: chunk) }
            pending.removeAll()
            pendingFrames = 0
            if block.isEmpty { return }
            let ratio = targetRate / inputRate
            let out: [Float]
            if let resampled = resample(block, inputRate, targetRate) {
                out = resampled
            } else if final {
                out = [] // last few frames too few to resample; losing them loses nothing
            } else {
                failed = true
                return
            }
            let lead = carry.count - held
            let hold = final ? 0 : min(contextFrames, block.count - lead)
            consumed += Int64(block.count - lead - hold)
            // Math.round(x) == floor(x + 0.5)
            let from = min(max(Int(floor(Double(lead) * ratio + 0.5)), 0), out.count)
            let wanted = max(Int64(floor(Double(consumed) * ratio + 0.5)) - emitted, 0)
            let until = min(from + Int(wanted), out.count)
            if until > from {
                output.append(Array(out[from..<until]))
                emitted += Int64(until - from)
            }
            carry = final ? [] : Array(block[max(0, block.count - hold - contextFrames)..<block.count])
            held = hold
        }

        guard let decoded = decodeRaw(source: source, startSeconds: startSeconds,
                                      endSeconds: endSeconds, abort: abort, paced: paced,
                                      onBuffer: { shorts, channels, rate in
                                          if inputRate <= 0 { inputRate = Double(rate) }
                                          let mono = toMono(shorts, channels)
                                          pending.append(mono)
                                          pendingFrames += mono.count
                                          if inputRate > 0
                                              && Double(pendingFrames) >= inputRate * blockSeconds {
                                              flush(final: false)
                                          }
                                      })
        else { return nil }
        if inputRate <= 0 { inputRate = decoded.rate }
        flush(final: true)
        if failed { return nil }
        return (Pcm(samples: flatten(output), sampleRate: targetRate), decoded.startSeconds)
    }

    private static func flatten(_ chunks: [[Float]]) -> [Float] {
        var samples: [Float] = []
        samples.reserveCapacity(chunks.reduce(0) { $0 + $1.count })
        for chunk in chunks { samples.append(contentsOf: chunk) }
        return samples
    }

    /// Materializes a non-file source through its `readAt` block cache into a
    /// temp file AVAssetReader can open. Local sources skip this entirely.
    private static func materialize(_ source: OTAutomixMediaDataSource,
                                    abort: () -> Bool)
        -> (asset: AVAsset, cleanup: () -> Void)? {
        if let asset = source.makeAsset() { return (asset, {}) }
        let length = source.size
        guard length > 0 else { return nil }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("opentune-automix-\(UUID().uuidString).media")
        guard FileManager.default.createFile(atPath: url.path, contents: nil),
              let handle = try? FileHandle(forWritingTo: url) else { return nil }
        var buffer = [UInt8](repeating: 0, count: 256 * 1024)
        var position: Int64 = 0
        var ok = true
        while position < length {
            if abort() { ok = false; break }
            let wanted = Int(min(Int64(buffer.count), length - position))
            do {
                let read = try source.readAt(position: position, buffer: &buffer,
                                             offset: 0, size: wanted)
                if read <= 0 { ok = false; break }
                try handle.write(contentsOf: Data(buffer.prefix(read)))
                position += Int64(read)
            } catch {
                ok = false
                break
            }
        }
        try? handle.close()
        guard ok else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return (AVURLAsset(url: url), { _ = try? FileManager.default.removeItem(at: url) })
    }

    /// Runs the decode loop, handing each 16-bit PCM output buffer to
    /// `onBuffer` as interleaved Int16 samples (MediaCodec's output format,
    /// requested verbatim from AVAssetReader so toMono/toStereo math is
    /// identical), and returns the output sample rate paired with the
    /// region's real start.
    private static func decodeRaw(source: OTAutomixMediaDataSource,
                                  startSeconds: Double, endSeconds: Double,
                                  abort: () -> Bool, paced: Bool = false,
                                  onBuffer: ([Int16], Int, Int) -> Void)
        -> (rate: Double, startSeconds: Double)? {
        if endSeconds <= startSeconds { return nil }
        guard let materialized = materialize(source, abort: abort) else { return nil }
        defer { materialized.cleanup() }
        let asset = materialized.asset
        guard let track = asset.tracks(withMediaType: .audio).first else { return nil }

        var outputChannels = 1
        var outputRate = 0
        if let rawDescription = track.formatDescriptions.first {
            let description = rawDescription as! CMAudioFormatDescription
            if let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(
                description)?.pointee {
                if asbd.mChannelsPerFrame > 0 { outputChannels = Int(asbd.mChannelsPerFrame) }
                if asbd.mSampleRate > 0 { outputRate = Int(asbd.mSampleRate) }
            }
        }

        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: asset)
        } catch {
            return nil
        }
        // Native rate/channels (no AVSampleRateKey/AVNumberOfChannelsKey):
        // only the sample format is pinned, to MediaCodec's 16-bit PCM.
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            "AVLinearPCMIsNonInterleavedKey": false,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        reader.timeRange = CMTimeRange(
            start: CMTime(seconds: startSeconds, preferredTimescale: 1_000_000),
            end: CMTime(seconds: endSeconds, preferredTimescale: 1_000_000))
        guard reader.startReading() else { return nil }
        defer { reader.cancelReading() }

        var actualStartSeconds = -1.0
        var sawFirstSample = false
        let paceStart = Date()
        var paceFirstSeconds = -1.0
        while reader.status == .reading {
            if abort() { return nil }
            guard let sampleBuffer = output.copyNextSampleBuffer() else { break }
            let pts = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
            if let description = CMSampleBufferGetFormatDescription(sampleBuffer),
               let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee {
                if asbd.mSampleRate > 0 { outputRate = Int(asbd.mSampleRate) }
                if asbd.mChannelsPerFrame > 0 { outputChannels = Int(asbd.mChannelsPerFrame) }
            }
            if let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) {
                let byteCount = CMBlockBufferGetDataLength(blockBuffer)
                if byteCount >= 2 {
                    var bytes = [UInt8](repeating: 0, count: byteCount)
                    let status = bytes.withUnsafeMutableBytes { raw in
                        CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0,
                                                   dataLength: byteCount,
                                                   destination: raw.baseAddress!)
                    }
                    if status == kCMBlockBufferNoErr {
                        if !sawFirstSample {
                            actualStartSeconds = pts
                            sawFirstSample = true
                        }
                        var shorts = [Int16](repeating: 0, count: byteCount / 2)
                        for i in shorts.indices {
                            shorts[i] = Int16(bitPattern: UInt16(bytes[2 * i])
                                              | (UInt16(bytes[2 * i + 1]) << 8))
                        }
                        onBuffer(shorts, outputChannels, outputRate)
                        if paceFirstSeconds < 0 { paceFirstSeconds = pts }
                        let decodedMs = Int64((pts - paceFirstSeconds) * 1000)
                        let elapsedMs = Int64(Date().timeIntervalSince(paceStart) * 1000)
                        let aheadMs = decodedMs / maxDecodeSpeed - elapsedMs
                        if paced && aheadMs > 4 {
                            Thread.sleep(forTimeInterval: Double(aheadMs) / 1000.0)
                        }
                        if pts > endSeconds { break }
                    }
                }
            }
        }
        if reader.status == .failed { return nil }
        if !sawFirstSample || outputRate <= 0 { return nil }
        return (Double(outputRate), actualStartSeconds)
    }

    /// Downmixes one 16-bit PCM output buffer to mono float in [-1, 1].
    private static func toMono(_ shorts: [Int16], _ channels: Int) -> [Float] {
        let safeChannels = max(1, channels)
        let frames = shorts.count / safeChannels
        var mono = [Float](repeating: 0, count: frames)
        for index in 0..<frames {
            var sum = 0
            for channel in 0..<safeChannels { sum += Int(shorts[index * safeChannels + channel]) }
            mono[index] = (Float(sum) / Float(safeChannels)) / 32768
        }
        return mono
    }

    /// Splits one 16-bit PCM buffer into planar left/right float in [-1, 1].
    /// Mono is widened to both sides; >2 channels keeps only the first two.
    private static func toStereo(_ shorts: [Int16], _ channels: Int,
                                 _ left: inout [[Float]], _ right: inout [[Float]]) {
        let safeChannels = max(1, channels)
        let frames = shorts.count / safeChannels
        var leftChunk = [Float](repeating: 0, count: frames)
        var rightChunk = [Float](repeating: 0, count: frames)
        for index in 0..<frames {
            let first = shorts[index * safeChannels]
            leftChunk[index] = Float(first) / 32768
            rightChunk[index] = Float(safeChannels > 1 ? shorts[index * safeChannels + 1] : first) / 32768
        }
        left.append(leftChunk)
        right.append(rightChunk)
    }

    /// Seconds of decoded audio gathered before resampling a block.
    private static let blockSeconds = 6.0
    /// Frames of neighbouring audio each resampled block is read with, either side.
    private static let contextFrames = 4096
    /// How much faster than real time a background decode may run.
    private static let maxDecodeSpeed: Int64 = 12
}

typealias OTAudioDecoderPcm = OTAudioDecoder.Pcm
typealias OTAudioDecoderStereoPcm = OTAudioDecoder.StereoPcm

// MARK: AnalysisStore.kt

/// Analysis results kept on disk, so a track is measured once and stays
/// measured. One JSON file per track under `smart_analysis/`, named by the
/// Java hash of the cache key; only fields the planner reads are stored, and
/// the curves are rounded to milliseconds. Same keys/format as Android.
final class OTAnalysisStore {
    private let directory: URL
    /// Track ids known to have no file, so they don't hit the filesystem on
    /// every tick. Only grows within a session; a write clears the entry.
    private var known: [String: Bool] = [:]
    private let lock = NSLock()

    /// `baseDirectory` is Context.filesDir's stand-in (Application Support).
    init(baseDirectory: URL? = nil) {
        let base = baseDirectory
            ?? FileManager.default.urls(for: .applicationSupportDirectory,
                                        in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        directory = base.appendingPathComponent(Self.directoryName, isDirectory: true)
    }

    /// Reads `trackId`'s stored analysis, or nil when there isn't one.
    func load(trackId: String) -> OTTrackAnalysis? {
        if trackId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        lock.lock()
        let knownMissing = known[trackId] == false
        lock.unlock()
        if knownMissing { return nil }
        let file = directory.appendingPathComponent(fileNameFor(trackId))
        guard FileManager.default.fileExists(atPath: file.path) else {
            setKnown(trackId, false)
            return nil
        }
        do {
            let data = try Data(contentsOf: file)
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { throw OTAutomixSourceError.io("not an object") }
            let stored = Stored(json: root)
            // An entry from an older build may hold numbers computed a
            // different way — dropped and re-earned rather than migrated.
            guard stored.version == Self.schemaVersion else {
                throw OTAutomixSourceError.io("schema \(stored.version)")
            }
            return stored.toAnalysis(trackId: trackId)
        } catch {
            // A half-written or outdated file is worth exactly nothing.
            try? FileManager.default.removeItem(at: file)
            setKnown(trackId, false)
            return nil
        }
    }

    /// Stores `analysis`. Silently does nothing for a result with no usable
    /// tempo: a failure is cheap to rediscover and worth rediscovering.
    func save(trackId: String, analysis: OTTrackAnalysis) {
        if trackId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !analysis.isUsable { return }
        do {
            try FileManager.default.createDirectory(at: directory,
                                                    withIntermediateDirectories: true)
            let file = directory.appendingPathComponent(fileNameFor(trackId))
            // Written aside and renamed, so a kill mid-write leaves the old entry.
            let temporary = directory.appendingPathComponent(file.lastPathComponent + ".tmp")
            let data = try JSONSerialization.data(
                withJSONObject: Stored.of(analysis).jsonObject, options: [.sortedKeys])
            try data.write(to: temporary)
            if FileManager.default.fileExists(atPath: file.path) {
                _ = try FileManager.default.replaceItemAt(file, withItemAt: temporary)
            } else {
                try FileManager.default.moveItem(at: temporary, to: file)
            }
            setKnown(trackId, true)
        } catch {
            // Log.w(TAG, "Could not store analysis") on Android; best-effort here.
        }
        prune()
    }

    /// Keeps the directory under MAX_ENTRIES, oldest first.
    private func prune() {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return }
        if files.count <= Self.maxEntries { return }
        let sorted = files.sorted {
            let left = (try? $0.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate) ?? .distantPast
            let right = (try? $1.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate) ?? .distantPast
            return left < right
        }
        for file in sorted.prefix(files.count - Self.maxEntries) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func setKnown(_ trackId: String, _ value: Bool) {
        lock.lock()
        known[trackId] = value
        lock.unlock()
    }

    /// Hashed rather than used raw: a track id is not guaranteed to be a legal
    /// filename. Java String.hashCode() (31*h + UTF-16 unit, Int32 overflow)
    /// as unsigned, plus String.length (UTF-16 units) — identical filenames
    /// to Android for the same track id.
    private func fileNameFor(_ trackId: String) -> String {
        var hash: Int32 = 0
        for unit in trackId.utf16 { hash = hash &* 31 &+ Int32(unit) }
        return "\(UInt32(bitPattern: hash))_\(trackId.utf16.count).json"
    }

    /// The persisted subset, kept separate from OTTrackAnalysis so adding a
    /// field to the in-memory type is not silently a schema change.
    /// kotlinx.serialization with ignoreUnknownKeys + encodeDefaults:
    /// unknown keys ignored, missing keys take defaults, all keys written.
    private struct Stored {
        var version: Int = OTAnalysisStore.schemaVersion
        var duration: Double = 0
        var bpm: Double = 0
        var beatInterval: Double = 0
        var beatConfidence: Double = 0
        var firstBeat: Double = 0
        var downbeats: [Double] = []
        var phraseBoundaries: [Double] = []
        var key: String = ""
        var keyConfidence: Double = 0
        var audibleStartTime: Double? = nil
        var pickupTime: Double? = nil
        var introEndTime: Double = 0
        var outroStartTime: Double = 0
        var contentEndTime: Double = 0
        var mixInTime: Double = 0
        var mixOutTime: Double = 0
        var mixInCandidates: [StoredCue] = []
        var mixOutCandidates: [StoredCue] = []
        var energyCurve: [StoredEnergy] = []
        var lowEnergyCurve: [StoredEnergy] = []
        var vocalActivityMask: [Double] = []
        var vocalProbability: Double = 0

        init() {}

        init(json root: [String: Any]) {
            func double(_ name: String) -> Double {
                (root[name] as? NSNumber)?.doubleValue ?? 0
            }
            func optionalDouble(_ name: String) -> Double? {
                (root[name] as? NSNumber)?.doubleValue
            }
            func doubles(_ name: String) -> [Double] {
                (root[name] as? [Any])?.compactMap { ($0 as? NSNumber)?.doubleValue } ?? []
            }
            func cues(_ name: String) -> [StoredCue] {
                (root[name] as? [Any])?.compactMap { element in
                    guard let point = element as? [String: Any] else { return nil }
                    return StoredCue(time: (point["time"] as? NSNumber)?.doubleValue ?? 0,
                                     score: (point["score"] as? NSNumber)?.doubleValue ?? 0,
                                     type: point["type"] as? String ?? "")
                } ?? []
            }
            func energies(_ name: String) -> [StoredEnergy] {
                (root[name] as? [Any])?.compactMap { element in
                    guard let point = element as? [String: Any] else { return nil }
                    return StoredEnergy(time: (point["time"] as? NSNumber)?.doubleValue ?? 0,
                                        energy: (point["energy"] as? NSNumber)?.doubleValue ?? 0)
                } ?? []
            }
            version = (root["version"] as? NSNumber)?.intValue ?? OTAnalysisStore.schemaVersion
            duration = double("duration")
            bpm = double("bpm")
            beatInterval = double("beatInterval")
            beatConfidence = double("beatConfidence")
            firstBeat = double("firstBeat")
            downbeats = doubles("downbeats")
            phraseBoundaries = doubles("phraseBoundaries")
            key = root["key"] as? String ?? ""
            keyConfidence = double("keyConfidence")
            audibleStartTime = optionalDouble("audibleStartTime")
            pickupTime = optionalDouble("pickupTime")
            introEndTime = double("introEndTime")
            outroStartTime = double("outroStartTime")
            contentEndTime = double("contentEndTime")
            mixInTime = double("mixInTime")
            mixOutTime = double("mixOutTime")
            mixInCandidates = cues("mixInCandidates")
            mixOutCandidates = cues("mixOutCandidates")
            energyCurve = energies("energyCurve")
            lowEnergyCurve = energies("lowEnergyCurve")
            vocalActivityMask = doubles("vocalActivityMask")
            vocalProbability = double("vocalProbability")
        }

        var jsonObject: [String: Any] {
            [
                "version": version,
                "duration": duration,
                "bpm": bpm,
                "beatInterval": beatInterval,
                "beatConfidence": beatConfidence,
                "firstBeat": firstBeat,
                "downbeats": downbeats,
                "phraseBoundaries": phraseBoundaries,
                "key": key,
                "keyConfidence": keyConfidence,
                "audibleStartTime": audibleStartTime.map { $0 as Any } ?? NSNull(),
                "pickupTime": pickupTime.map { $0 as Any } ?? NSNull(),
                "introEndTime": introEndTime,
                "outroStartTime": outroStartTime,
                "contentEndTime": contentEndTime,
                "mixInTime": mixInTime,
                "mixOutTime": mixOutTime,
                "mixInCandidates": mixInCandidates.map {
                    ["time": $0.time, "score": $0.score, "type": $0.type] as [String: Any]
                },
                "mixOutCandidates": mixOutCandidates.map {
                    ["time": $0.time, "score": $0.score, "type": $0.type] as [String: Any]
                },
                "energyCurve": energyCurve.map {
                    ["time": $0.time, "energy": $0.energy] as [String: Any]
                },
                "lowEnergyCurve": lowEnergyCurve.map {
                    ["time": $0.time, "energy": $0.energy] as [String: Any]
                },
                "vocalActivityMask": vocalActivityMask,
                "vocalProbability": vocalProbability,
            ]
        }

        func toAnalysis(trackId: String) -> OTTrackAnalysis {
            OTTrackAnalysis(
                status: OTTrackAnalysis.statusReady,
                trackId: trackId,
                duration: duration,
                bpm: bpm,
                beatInterval: beatInterval,
                beatConfidence: beatConfidence,
                downbeats: downbeats,
                phraseBoundaries: phraseBoundaries,
                firstBeat: firstBeat,
                key: key,
                keyConfidence: keyConfidence,
                audibleStartTime: audibleStartTime,
                pickupTime: pickupTime,
                introEndTime: introEndTime,
                contentEndTime: contentEndTime,
                outroStartTime: outroStartTime,
                mixInTime: mixInTime,
                mixOutTime: mixOutTime,
                mixInCandidates: mixInCandidates.map { $0.toCue() },
                mixOutCandidates: mixOutCandidates.map { $0.toCue() },
                energyCurve: energyCurve.map { $0.toSample() },
                lowEnergyCurve: lowEnergyCurve.map { $0.toSample() },
                vocalActivityMask: vocalActivityMask,
                vocalProbability: vocalProbability)
        }

        static func of(_ analysis: OTTrackAnalysis) -> Stored {
            var stored = Stored()
            stored.duration = analysis.duration
            stored.bpm = analysis.bpm
            stored.beatInterval = analysis.beatInterval
            stored.beatConfidence = analysis.beatConfidence
            stored.firstBeat = analysis.firstBeat
            stored.downbeats = analysis.downbeats.map { OTAnalysisStore.round($0) }
            stored.phraseBoundaries = analysis.phraseBoundaries.map { OTAnalysisStore.round($0) }
            stored.key = analysis.key
            stored.keyConfidence = analysis.keyConfidence
            stored.audibleStartTime = analysis.audibleStartTime
            stored.pickupTime = analysis.pickupTime
            stored.introEndTime = analysis.introEndTime
            stored.outroStartTime = analysis.outroStartTime
            stored.contentEndTime = analysis.contentEndTime
            stored.mixInTime = analysis.mixInTime
            stored.mixOutTime = analysis.mixOutTime
            stored.mixInCandidates = analysis.mixInCandidates.map { StoredCue.of($0) }
            stored.mixOutCandidates = analysis.mixOutCandidates.map { StoredCue.of($0) }
            stored.energyCurve = analysis.energyCurve.map { StoredEnergy.of($0) }
            stored.lowEnergyCurve = analysis.lowEnergyCurve.map { StoredEnergy.of($0) }
            stored.vocalActivityMask = analysis.vocalActivityMask.map { OTAnalysisStore.round($0) }
            stored.vocalProbability = analysis.vocalProbability
            return stored
        }
    }

    private struct StoredCue {
        var time: Double
        var score: Double
        var type: String
        func toCue() -> OTMixCandidate { OTMixCandidate(time: time, score: score, type: type) }
        static func of(_ cue: OTMixCandidate) -> StoredCue {
            StoredCue(time: OTAnalysisStore.round(cue.time),
                      score: OTAnalysisStore.round(cue.score), type: cue.type)
        }
    }

    private struct StoredEnergy {
        var time: Double
        var energy: Double
        func toSample() -> OTEnergySample { OTEnergySample(time: time, energy: energy) }
        static func of(_ sample: OTEnergySample) -> StoredEnergy {
            StoredEnergy(time: OTAnalysisStore.round(sample.time),
                         energy: OTAnalysisStore.round(sample.energy))
        }
    }

    private static let directoryName = "smart_analysis"
    /// Bump whenever a stored number starts being computed differently.
    fileprivate static let schemaVersion = 1
    /// A few thousand tracks' worth, at tens of kilobytes each.
    private static let maxEntries = 2_000

    /// Milliseconds is finer than anything downstream distinguishes.
    /// Math.round(v * 1000) / 1000, non-finite -> 0.
    fileprivate static func round(_ value: Double) -> Double {
        value.isFinite ? floor(value * 1000.0 + 0.5) / 1000.0 : 0.0
    }
}

// MARK: MixAnalyzer.kt

/// How hard Automix works in the background — the three settings.
enum OTAutomixPerformance: CaseIterable {
    case efficient
    case balanced
    case performance

    var label: String {
        switch self {
        case .efficient: return "Efficient"
        case .balanced: return "Balanced"
        case .performance: return "Performance"
        }
    }
    var detail: String {
        switch self {
        case .efficient:
            return "Waits until a song has played a little, and measures at the lowest priority. Least battery and heat"
        case .balanced:
            return "Measures the playing song and the next one in the background. Recommended"
        case .performance:
            return "Measures straight away and two songs ahead, so every transition is ready. Most battery and heat"
        }
    }
    /// Seconds a song has to play before it is measured, so a skipped song costs nothing.
    var settleSeconds: Int {
        switch self {
        case .efficient: return 12
        case .balanced: return 10
        case .performance: return 0
        }
    }
    /// How many songs past the playing one are measured ahead of time.
    var lookAhead: Int {
        switch self {
        case .efficient, .balanced: return 1
        case .performance: return 2
        }
    }
    /// android.os.Process thread priority, verbatim
    /// (THREAD_PRIORITY_LOWEST = 19, THREAD_PRIORITY_DEFAULT = 0).
    var threadPriority: Int {
        switch self {
        case .efficient, .balanced: return 19
        case .performance: return 0
        }
    }
    /// iOS mapping of `threadPriority` for the analysis queue.
    var qosClass: DispatchQoS.QoSClass {
        switch self {
        case .efficient, .balanced: return .background
        case .performance: return .default
        }
    }
}

/// Measures songs for Automix: tempo, beat grid, key, where the music really
/// starts and ends, the energy curve and where a transition could enter and
/// leave. `analysisFor` never blocks; work happens on one background queue, a
/// song at a time, and anything no longer near the playhead is dropped.
final class OTMixAnalyzer {
    /// Opens `id`'s audio for reading, or nil when it can't be read right now.
    /// The second argument is the abort poll (id no longer wanted).
    typealias OpenSource = (_ id: String, _ abort: @escaping () -> Bool)
        -> OTAutomixMediaDataSource?

    private let store: OTAnalysisStore
    private let openSource: OpenSource
    private var results: [String: OTTrackAnalysis] = [:]
    private var queued: Set<String> = []
    private var running: Set<String> = []
    private var restored: Set<String> = []
    private var failures: [String: Failure] = [:]
    /// The songs worth measuring right now — the playing one and the next few.
    private var wanted: Set<String> = []
    private var performanceValue: OTAutomixPerformance = .balanced
    private var generation = 0 // executor.shutdownNow() stand-in (release())
    private let lock = NSLock()
    /// Executors.newSingleThreadExecutor { Thread(it, "exhale-automix-analysis") }
    private let executor = DispatchQueue(label: "exhale-automix-analysis", qos: .background)

    private struct Failure { var count: Int; var at: Int64 }

    init(store: OTAnalysisStore = OTAnalysisStore(), openSource: @escaping OpenSource) {
        self.store = store
        self.openSource = openSource
    }

    var performance: OTAutomixPerformance {
        get { lock.lock(); defer { lock.unlock() }; return performanceValue }
        set { lock.lock(); performanceValue = newValue; lock.unlock() }
    }

    /// What is known about `id` right now. Never computes, never blocks.
    func analysisFor(id: String) -> OTTrackAnalysis {
        lock.lock()
        defer { lock.unlock() }
        return results[id] ?? OTTrackAnalysis(trackId: id)
    }

    func isAnalysing(id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return running.contains(id)
    }

    /// Whether `id` has a measurement the planner can use.
    func isMeasured(id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return results[id]?.isUsable == true
    }

    /// Replaces the set of songs worth measuring; work for anything else is dropped.
    func focusOn(ids: Set<String>) {
        lock.lock()
        wanted = ids
        lock.unlock()
    }

    private func isWanted(_ id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return wanted.contains(id)
    }

    /// Asks for `id` to be measured if it hasn't been. Cheap enough to call
    /// on every tick.
    func request(id: String, durationMs: Int64) {
        if id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        lock.lock()
        let alreadyKnown = results[id] != nil
        lock.unlock()
        if alreadyKnown { return }
        restore(id)
        lock.lock()
        if let failure = failures[id] {
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            if failure.count >= Self.maxAttempts || now - failure.at < Self.retryAfterMs {
                lock.unlock()
                return
            }
        }
        let inserted = queued.insert(id).inserted
        let taskGeneration = generation
        lock.unlock()
        if !inserted { return }
        executor.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let stale = taskGeneration != self.generation
            let known = self.results[id] != nil
            let wantedNow = self.wanted.contains(id)
            self.lock.unlock()
            if stale || known || !wantedNow {
                self.lock.lock()
                self.queued.remove(id)
                self.lock.unlock()
                return
            }
            self.lock.lock()
            self.running.insert(id)
            self.lock.unlock()
            // Process.setThreadPriority(performance.threadPriority): the
            // queue's QoS is fixed at creation; per-task priority is applied
            // via the work item QoS on enqueue in request() callers' stead —
            // captioned: DispatchQueue has no per-task thread priority, so
            // background QoS (the BALANCED/EFFICIENT mapping) is used.
            let analysis = self.measure(id: id, durationMs: durationMs)
            self.lock.lock()
            if let analysis {
                self.results[id] = analysis
                self.failures.removeValue(forKey: id)
                self.lock.unlock()
                self.store.save(trackId: id, analysis: analysis)
            } else {
                if self.wanted.contains(id) {
                    let previous = self.failures[id]?.count ?? 0
                    self.failures[id] = Failure(
                        count: previous + 1,
                        at: Int64(Date().timeIntervalSince1970 * 1000))
                }
                self.lock.unlock()
            }
            self.lock.lock()
            self.running.remove(id)
            self.queued.remove(id)
            self.lock.unlock()
        }
    }

    /// Looks `id` up on disk, once, off the calling thread.
    private func restore(_ id: String) {
        lock.lock()
        let inserted = restored.insert(id).inserted
        let taskGeneration = generation
        lock.unlock()
        if !inserted { return }
        executor.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let stale = taskGeneration != self.generation
            let known = self.results[id] != nil
            self.lock.unlock()
            if stale || known { return }
            if let stored = self.store.load(trackId: id) {
                self.lock.lock()
                if self.results[id] == nil { self.results[id] = stored }
                self.lock.unlock()
            }
        }
    }

    private func measure(id: String, durationMs: Int64) -> OTTrackAnalysis? {
        if !OTTrackFeatures.available { return nil }
        let abort: () -> Bool = { [weak self] in !(self?.isWanted(id) ?? false) }
        let rate = OTTrackFeatures.sampleRate
        let expected = Double(durationMs) / 1000.0
        guard let source = openSource(id, abort) else { return nil }
        let end = expected > 0 ? expected + 1.0 : Self.maxTrackSeconds
        let decoded = OTAudioDecoder.decodeRegionAt(
            source: source,
            startSeconds: 0.0,
            endSeconds: end,
            targetRate: rate,
            resample: { samples, from, to in
                OTTrackFeatures.resample(samples: samples, inputRate: from, outputRate: to)
            },
            abort: abort,
            // Background measurement of whole songs: paced so it never
            // starves playback.
            paced: true)
        source.close() // .use {}
        guard let decoded else { return nil }
        let pcm = decoded.pcm
        let seconds = Double(pcm.samples.count) / pcm.sampleRate
        // A decode that stopped short measured some other, shorter song.
        if expected > 0 && seconds < expected * Self.minDecodedFraction {
            return nil
        }
        let duration = expected > 0 && abs(seconds - expected) < 2.0 ? expected : seconds
        guard let features = OTTrackFeatures.analyze(samples: pcm.samples,
                                                     durationSeconds: duration)
        else { return nil }
        return OTTrackAnalysis(
            status: OTTrackAnalysis.statusReady,
            trackId: id,
            duration: duration,
            bpm: features.bpm,
            beatInterval: features.beatInterval,
            beatConfidence: features.beatConfidence,
            downbeats: features.downbeats.sorted(),
            phraseBoundaries: features.phraseBoundaries,
            firstBeat: features.firstBeat,
            key: features.key,
            keyConfidence: features.keyConfidence,
            audibleStartTime: features.audibleStartTime,
            pickupTime: features.pickupTime,
            introEndTime: features.introEndTime,
            contentEndTime: features.contentEndTime > 0 ? features.contentEndTime : duration,
            outroStartTime: features.outroStartTime,
            mixInTime: features.mixInTime,
            mixOutTime: features.mixOutTime,
            mixInCandidates: features.mixInCandidates,
            mixOutCandidates: features.mixOutCandidates,
            energyCurve: features.energyCurve,
            lowEnergyCurve: features.lowEnergyCurve,
            vocalActivityMask: features.vocalActivityMask,
            vocalProbability: features.vocalProbability)
    }

    func release() {
        lock.lock()
        wanted = []
        generation += 1 // queued work is dropped; running work aborts via wanted
        lock.unlock()
    }

    private static let maxAttempts = 3
    private static let retryAfterMs: Int64 = 30_000
    private static let minDecodedFraction = 0.95
    private static let maxTrackSeconds = 20.0 * 60.0
}

// MARK: VersionAligner.kt

/// Finds where a song sits inside another cut of it — a music video with an
/// intro — by lining the two recordings' loudness up.
enum OTVersionAligner {
    private static let hopMs = 20
    /// How much of the video is searched for the song's opening.
    private static let videoSeconds = 150.0
    /// How much of the song's opening is matched.
    private static let songSeconds = 50.0
    /// The longest intro a video is assumed to have.
    private static let maxLagSeconds = 100.0
    private static let minCorrelation = 0.35

    /// How many milliseconds into `video` the song in `song` begins, or nil
    /// when the two cannot be lined up with confidence. Both sources are
    /// closed (Kotlin `.use` on each as it is read).
    static func offsetMs(video: OTAutomixMediaDataSource,
                         song: OTAutomixMediaDataSource) -> Int64? {
        if !OTTrackFeatures.available { return nil }
        let rate = OTTrackFeatures.sampleRate
        let resample: ([Float], Double, Double) -> [Float]? = { samples, from, to in
            OTTrackFeatures.resample(samples: samples, inputRate: from, outputRate: to)
        }
        let decodedVideo = OTAudioDecoder.decodeRegionAt(
            source: video, startSeconds: 0.0, endSeconds: videoSeconds,
            targetRate: rate, resample: resample)?.pcm
        video.close()
        guard let v = decodedVideo else { return nil }
        let decodedSong = OTAudioDecoder.decodeRegionAt(
            source: song, startSeconds: 0.0, endSeconds: songSeconds,
            targetRate: rate, resample: resample)?.pcm
        song.close()
        guard let s = decodedSong else { return nil }
        let ve = onsetEnvelope(samples: v.samples, rate: v.sampleRate)
        let se = onsetEnvelope(samples: s.samples, rate: s.sampleRate)
        if ve.count < 50 || se.count < 50 { return nil }

        let maxLag = min(Int(maxLagSeconds * 1000 / Double(hopMs)), ve.count - se.count / 2)
        var bestLag = 0
        var best = -1.0
        for lag in 0...max(0, maxLag) {
            let n = min(se.count, ve.count - lag)
            if n < se.count / 2 { break }
            var dot = 0.0
            var a = 0.0
            var b = 0.0
            for i in 0..<n {
                let x = ve[lag + i]
                let y = se[i]
                dot += x * y
                a += x * x
                b += y * y
            }
            let c = a > 0 && b > 0 ? dot / sqrt(a * b) : 0.0
            if c > best {
                best = c
                bestLag = lag
            }
        }
        return best >= minCorrelation ? Int64(bestLag) * Int64(hopMs) : nil
    }

    /// Rises in loudness, every HOP_MS: what two cuts of one recording share,
    /// whatever their mix.
    private static func onsetEnvelope(samples: [Float], rate: Double) -> [Double] {
        let hop = max(1, Int(rate * Double(hopMs) / 1000))
        let frames = samples.count / hop
        var energy = [Double](repeating: 0, count: frames)
        for frame in 0..<frames {
            var sum = 0.0
            let start = frame * hop
            for i in start..<(start + hop) { sum += Double(samples[i]) * Double(samples[i]) }
            energy[frame] = log(1e-6 + sum / Double(hop))
        }
        var onset = [Double](repeating: 0, count: frames)
        for frame in 0..<frames {
            onset[frame] = frame == 0 ? 0.0 : max(energy[frame] - energy[frame - 1], 0.0)
        }
        let mean = frames > 0 ? onset.reduce(0, +) / Double(frames) : 0 // DoubleArray.average()
        return onset.map { $0 - mean }
    }
}


// MARK: - TrackAnalysis.kt tier types (referenced by TransitionPolicy part)

/// The degradation ladder (TransitionTier in TrackAnalysis.kt).
public enum OTTransitionTier: Equatable, Hashable, Codable, Sendable {
    /// Both grids trusted and tempi within transparent stretch window.
    case beatmatched
    /// Beat-quantized anchors and EQ handoffs allowed; time-stretching not.
    case djAssisted
    /// Nothing beyond equal-power fade at analyzed anchor.
    case plainCrossfade
}

/// TransitionPolicyVerdict in TrackAnalysis.kt. Reasons ordered
/// most-disqualifying first, so reasons.first is the routing verdict.
public struct OTTransitionPolicyVerdict: Equatable, Hashable, Codable {
    var tier: OTTransitionTier
    var reasons: [String]
    var beatConfidence: Double
}

// MARK: - Automix transition policy + planner + filter
// Literal port of TransitionPolicy.kt, TransitionPlanner.kt (incl. the merged
// WsolaPlanner) and TransitionFilterProcessor.kt. Nothing in the policy/planner
// touches PCM; they decide where a transition happens and how ambitious it is.
// External types (defined with TrackAnalysis.kt in another part, NOT redefined
// here): OTTrackAnalysis, OTEnergySample, OTMixCandidate, OTRankedMixCandidate,
// OTMixOutAnchor, OTTransitionTier, OTTransitionPolicyVerdict. Field names are
// assumed identical to the Kotlin data classes (status, trackId, duration, bpm,
// beatInterval, beatConfidence, downbeats, phraseBoundaries, firstBeat, key,
// keyConfidence, audibleStartTime, pickupTime, introEndTime, contentEndTime,
// outroStartTime, mixInTime, mixOutTime, mixInCandidates, mixOutCandidates,
// energyCurve, lowEnergyCurve, vocalActivityMask, vocalProbability;
// OTTrackAnalysis.statusReady == "ready").

/// Non-finite guard, matching the desktop planner's coercion of NaN/Infinity to zero.
private func otTransOrZero(_ value: Double) -> Double { value.isFinite ? value : 0.0 }
private func otTransOrZero(_ value: Double?) -> Double {
    if let value, value.isFinite { return value }
    return 0.0
}
private func otTransClamp(_ value: Double, _ lo: Double, _ hi: Double) -> Double {
    value.isFinite ? max(lo, min(hi, value)) : lo
}
/// Kotlin `roundToInt`/`roundToLong` (half up); all call sites here are non-negative.
private func otTransRoundInt(_ value: Double) -> Int { Int(floor(value + 0.5)) }

// MARK: TransitionPolicy

public enum OTTransitionPolicy {
    /// Below this the analyzer's beat grid is a guess; no stretch/phase-align.
    /// Catalog tempo lookups merge in with beatConfidence 0, so a metadata BPM
    /// alone can never authorize beat-matching.
    public static let minBeatmatchConfidence = 0.55
    /// Below this on both tracks, even DJ-assisted crossfade is off the table.
    public static let minDJConfidence = 0.2
    /// One octave either side of a typical dance tempo; outside = noise.
    public static let minBpm = 40.0
    public static let maxBpm = 220.0
    /// How far a tempo pairing may drift from unity and still stretch transparently.
    public static let maxStretchDeviation = 0.04
    /// A vocal-mask value at/above this counts as singing. A flat 0.5 fallback
    /// mask never trips vocal logic; only a real mask can.
    public static let vocalActiveThreshold = 0.6
    /// How much remaining *music* a transition may skip by ending early.
    public static let maxDiscardedMusicSeconds = 12.0
    /// Simultaneous-vocal fraction tolerated before reshaping the overlap (~1/20).
    public static let vocalClashTolerance = 0.05

    /// Fraction of a track's loud-end reference below which a sample is silence.
    private static let audibleEnergyFraction = 0.1

    /// Trust per mix-in candidate type before scoring.
    private static let mixInTypeWeight: [String: Double] = [
        "main_drop": 0.5, "intro_drop": 0.4, "pickup": 0.15, "phrase": 0.1,
    ]
    /// Mirrors the analyzer's mix-out scoring when only scalar fields exist.
    private static let mixOutTypeScore: [String: Double] = [
        "energy_cliff": 0.95, "interior_mix_out": 0.95,
        "outro_start": 0.9, "content_end": 0.75,
    ]

    /// Halves/doubles `incomingBpm` until closest to `outgoingBpm` (63 vs 126).
    public static func alignTempoOctave(outgoingBpm: Double, incomingBpm: Double) -> Double {
        if outgoingBpm <= 0 || incomingBpm <= 0 { return incomingBpm }
        var aligned = incomingBpm
        while aligned / outgoingBpm > 1.5 { aligned /= 2 }
        while aligned / outgoingBpm < 0.67 { aligned *= 2 }
        return aligned
    }

    /// Mean vocal activity over start...end, or nil with no usable mask there.
    /// The mask is indexed against `energyCurve` times.
    public static func vocalActivityBetween(
        _ analysis: OTTrackAnalysis, start: Double, end: Double
    ) -> Double? {
        let mask = analysis.vocalActivityMask
        let curve = analysis.energyCurve
        if mask.isEmpty || mask.count != curve.count || end <= start { return nil }
        var sum = 0.0
        var count = 0
        for index in mask.indices {
            let time = curve[index].time
            if !time.isFinite || time < start || time > end { continue }
            let value = mask[index]
            if !value.isFinite { continue }
            sum += value
            count += 1
        }
        return count > 0 ? sum / Double(count) : nil
    }

    /// Both windows measurably singing. Nil = no evidence, never blocks.
    public static func isVocalClash(
        outgoingActivity: Double?, incomingActivity: Double?
    ) -> Bool {
        guard let outgoingActivity, let incomingActivity else { return false }
        return outgoingActivity >= vocalActiveThreshold
            && incomingActivity >= vocalActiveThreshold
    }

    /// Graded clash strength 0...1, governed by the quieter side; nil -> 0.
    public static func vocalOverlapAmount(
        outgoingActivity: Double?, incomingActivity: Double?
    ) -> Double {
        guard let outgoingActivity, let incomingActivity else { return 0.0 }
        let both = min(outgoingActivity, incomingActivity)
        if both <= vocalActiveThreshold { return 0.0 }
        return otTransClamp(
            (both - vocalActiveThreshold) / (1.0 - vocalActiveThreshold), 0.0, 1.0)
    }

    /// Fraction of the overlap where BOTH tracks sing at the same instant, or
    /// nil when either side has no mask. Instant-by-instant (a mean averages a
    /// short clash away); outgoing samples are the clock, mapped onto the
    /// incoming timeline through `rate`. One forward pass over each curve.
    public static func simultaneousVocalFraction(
        outgoing: OTTrackAnalysis, incoming: OTTrackAnalysis,
        outStart: Double, outEnd: Double, inStart: Double, rate: Double
    ) -> Double? {
        let outMask = outgoing.vocalActivityMask
        let outCurve = outgoing.energyCurve
        let inMask = incoming.vocalActivityMask
        let inCurve = incoming.energyCurve
        if outMask.isEmpty || outMask.count != outCurve.count { return nil }
        if inMask.isEmpty || inMask.count != inCurve.count { return nil }
        if outEnd <= outStart { return nil }
        let step = (rate.isFinite && rate > 0) ? rate : 1.0

        var inIndex = 0
        var both = 0
        var total = 0
        for index in outMask.indices {
            let time = outCurve[index].time
            if !time.isFinite || time < outStart { continue }
            if time > outEnd { break }
            total += 1
            if outMask[index] < vocalActiveThreshold { continue }
            let target = inStart + (time - outStart) * step
            while inIndex + 1 < inCurve.count && inCurve[inIndex + 1].time <= target {
                inIndex += 1
            }
            if inMask[inIndex] >= vocalActiveThreshold { both += 1 }
        }
        return total > 0 ? Double(both) / Double(total) : nil
    }

    /// Seconds of audible music in start...end vs the track's own loud-end
    /// reference; nil when there is no usable curve.
    public static func audibleSecondsBetween(
        _ analysis: OTTrackAnalysis, start: Double, end: Double
    ) -> Double? {
        let curve = analysis.energyCurve
        if curve.count < 2 || end <= start { return nil }
        let energies = curve.map(\.energy).filter { $0.isFinite && $0 >= 0 }.sorted()
        if energies.isEmpty { return nil }
        let reference = otTransOrZero(
            energies[Int(floor(Double(energies.count - 1) * 0.85))])
        if reference <= 0 { return 0.0 }
        let threshold = reference * audibleEnergyFraction
        let first = curve[0].time
        let last = curve[curve.count - 1].time
        if !first.isFinite || !last.isFinite || last <= first { return nil }
        let sampleSeconds = (last - first) / Double(curve.count - 1)
        var audible = 0.0
        for point in curve {
            if !point.time.isFinite || point.time < start || point.time > end { continue }
            if point.energy >= threshold { audible += sampleSeconds }
        }
        return audible
    }

    /// Earliest point the analysis claims sound. `firstBeat == 0` is the
    /// analyzer's "nothing measured" fallback and must not pin this to 0.
    static func audibleStartOf(_ analysis: OTTrackAnalysis) -> Double {
        let firstBeat: Double? =
            (analysis.firstBeat.isFinite && analysis.firstBeat > 0) ? analysis.firstBeat : nil
        let candidates = [analysis.audibleStartTime, analysis.pickupTime, firstBeat]
            .compactMap { $0 }
            .filter { $0.isFinite && $0 >= 0 }
        return candidates.min() ?? 0.0
    }

    /// Value in `values` closest to `target` within `tolerance`, or nil.
    static func nearestValue(
        _ values: [Double], target: Double, tolerance: Double
    ) -> Double? {
        values.filter { $0.isFinite && abs($0 - target) <= tolerance }
            .min(by: { abs($0 - target) < abs($1 - target) })
    }

    /// Ranks mix-in candidates as entry points, best first: analyzer score +
    /// type weight + downbeat alignment - cold-open penalty + instrumental
    /// run-up preference.
    public static func rankMixInCandidates(
        _ analysis: OTTrackAnalysis
    ) -> [OTRankedMixCandidate] {
        let candidates = analysis.mixInCandidates.filter { $0.time.isFinite && $0.time >= 0 }
        if candidates.isEmpty { return [] }
        let beatSeconds: Double = {
            let interval = otTransOrZero(analysis.beatInterval)
            if interval > 0 { return interval }
            return otTransOrZero(analysis.bpm) > 0 ? 60 / analysis.bpm : 0.5
        }()
        let audibleStart = audibleStartOf(analysis)
        return candidates.map { candidate in
            var rankScore = otTransOrZero(candidate.score)
                + (mixInTypeWeight[candidate.type] ?? 0.0)
            if nearestValue(analysis.downbeats, target: candidate.time,
                            tolerance: beatSeconds / 2) != nil {
                rankScore += 0.1
            }
            // Cold open: nothing before the point to bed under the outgoing track.
            if candidate.time - audibleStart < beatSeconds * 4 { rankScore -= 0.2 }
            // Prefer entries whose run-up is instrumental.
            let vocal = vocalActivityBetween(
                analysis,
                start: max(audibleStart, candidate.time - beatSeconds * 16),
                end: candidate.time)
            if let vocal { rankScore += (0.5 - vocal) * 0.4 }
            return OTRankedMixCandidate(
                time: candidate.time, score: otTransOrZero(candidate.score),
                type: candidate.type, rankScore: rankScore)
        }.sorted(by: { $0.rankScore > $1.rankScore })
    }

    /// Falls back to scalar mix-out fields when no candidate list is carried.
    private static func mixOutCandidatesOf(
        _ analysis: OTTrackAnalysis, contentEnd: Double
    ) -> [OTMixCandidate] {
        let supplied = analysis.mixOutCandidates.filter { $0.time.isFinite && $0.time > 0 }
        var candidates = supplied.map {
            OTMixCandidate(time: $0.time, score: otTransOrZero($0.score), type: $0.type)
        }
        if supplied.isEmpty {
            let mixOut = otTransOrZero(analysis.mixOutTime)
            let outroStart = otTransOrZero(analysis.outroStartTime)
            if mixOut > 0 && mixOut < contentEnd - 1 {
                candidates.append(OTMixCandidate(time: mixOut, score: 0.95, type: "energy_cliff"))
            }
            if outroStart > 0 && outroStart < contentEnd - 1 {
                candidates.append(OTMixCandidate(time: outroStart, score: 0.9, type: "outro_start"))
            }
        }
        // Vocals shape the overlap, they don't choose the exit; only structural
        // and energy candidates do. Content end always exists as a candidate.
        if !candidates.contains(where: { abs($0.time - contentEnd) < 0.05 }) {
            candidates.append(OTMixCandidate(time: contentEnd, score: 0.75, type: "content_end"))
        }
        return candidates
    }

    private static func resolveContentEnd(
        _ analysis: OTTrackAnalysis, contentEnd: Double, duration: Double
    ) -> Double {
        let explicit = otTransOrZero(contentEnd)
        if explicit != 0.0 { return explicit }
        let analyzed = otTransOrZero(analysis.contentEndTime)
        if analyzed != 0.0 { return analyzed }
        let given = otTransOrZero(duration)
        if given != 0.0 { return given }
        return otTransOrZero(analysis.duration)
    }

    /// Ranks mix-out candidates, best first. Candidates skipping more than
    /// `maxDiscardedMusicSeconds` of remaining music are dropped outright;
    /// silence is free, so a genuine interior gap still wins.
    public static func rankMixOutCandidates(
        _ analysis: OTTrackAnalysis, contentEnd: Double = 0.0, duration: Double = 0.0
    ) -> [OTRankedMixCandidate] {
        let end = resolveContentEnd(analysis, contentEnd: contentEnd, duration: duration)
        if end <= 0 { return [] }
        return mixOutCandidatesOf(analysis, contentEnd: end)
            .map { candidate in
                let measured = audibleSecondsBetween(analysis, start: candidate.time, end: end)
                // No energy curve: charge the raw gap in full, err toward playing.
                return OTRankedMixCandidate(
                    time: candidate.time, score: candidate.score, type: candidate.type,
                    rankScore: candidate.score + (mixOutTypeScore[candidate.type] ?? 0.0),
                    discardedMusicSeconds: measured ?? max(0.0, end - candidate.time),
                    measured: measured != nil)
            }
            .filter { $0.discardedMusicSeconds <= maxDiscardedMusicSeconds }
            .sorted(by: {
                if $0.rankScore != $1.rankScore { return $0.rankScore > $1.rankScore }
                return $0.time > $1.time
            })
    }

    /// Best-ranked mix-out candidate inside the discarded-music budget, or
    /// the end of content when none is.
    public static func resolveMixOutAnchor(
        _ analysis: OTTrackAnalysis, contentEnd: Double = 0.0, duration: Double = 0.0
    ) -> OTMixOutAnchor {
        let end = resolveContentEnd(analysis, contentEnd: contentEnd, duration: duration)
        let best = rankMixOutCandidates(analysis, contentEnd: end, duration: duration).first
        return OTMixOutAnchor(
            time: best?.time ?? end,
            type: best?.type ?? "content_end",
            discardedMusicSeconds: best?.discardedMusicSeconds ?? 0.0)
    }

    /// How ambitious a transition the stored evidence supports. Reasons are
    /// ordered most-disqualifying first; `reasons.first` is the routing verdict.
    public static func assessTransitionTier(
        _ analysis: OTTrackAnalysis, _ nextAnalysis: OTTrackAnalysis
    ) -> OTTransitionPolicyVerdict {
        let outgoingBpm = otTransOrZero(analysis.bpm)
        let incomingBpm = otTransOrZero(nextAnalysis.bpm)
        let outgoingConfidence = otTransOrZero(analysis.beatConfidence)
        let incomingConfidence = otTransOrZero(nextAnalysis.beatConfidence)
        let floorConfidence = min(outgoingConfidence, incomingConfidence)
        var reasons: [String] = []

        if outgoingBpm < minBpm || outgoingBpm > maxBpm { reasons.append("outgoing-tempo") }
        if incomingBpm < minBpm || incomingBpm > maxBpm { reasons.append("incoming-tempo") }
        if !reasons.isEmpty {
            return OTTransitionPolicyVerdict(
                tier: .plainCrossfade, reasons: reasons, beatConfidence: floorConfidence)
        }

        if outgoingConfidence < minDJConfidence && incomingConfidence < minDJConfidence {
            return OTTransitionPolicyVerdict(
                tier: .plainCrossfade, reasons: ["beat-confidence"],
                beatConfidence: floorConfidence)
        }

        let stretchRatio = outgoingBpm
            / alignTempoOctave(outgoingBpm: outgoingBpm, incomingBpm: incomingBpm)
        if abs(stretchRatio - 1) > maxStretchDeviation { reasons.append("tempo-distance") }
        if outgoingConfidence < minBeatmatchConfidence
            || incomingConfidence < minBeatmatchConfidence {
            reasons.append("beat-confidence")
        }

        return OTTransitionPolicyVerdict(
            tier: reasons.isEmpty ? .beatmatched : .djAssisted,
            reasons: reasons, beatConfidence: floorConfidence)
    }
}

// MARK: TransitionPlanner types

/// Which crossfade behaviour the listener asked for.
public enum OTCrossfadeMode: Sendable { case standard, smart }

/// Minimal queue-item facts the planner needs, independent of any player item.
public struct OTTransitionTrackInfo: Equatable, Sendable {
    public var id: String
    public var durationMs: Int64
    public var title: String
    public var artist: String
    public var album: String
    public var albumId: String
    public init(id: String, durationMs: Int64, title: String = "", artist: String = "",
                album: String = "", albumId: String = "") {
        self.id = id; self.durationMs = durationMs; self.title = title
        self.artist = artist; self.album = album; self.albumId = albumId
    }
}

/// How the renderer should execute a planned transition.
public enum OTTransitionStyle: Sendable {
    /// Constant-power fade, unfiltered. The only style the bottom tier permits.
    case equalPower
    /// Album siblings played through: near-instant handoff, not a mix.
    case gapless
    /// Beat-aligned blend with a bass swap, for matching/near-matching tempi.
    case djBlend
    /// Filtered handoff for tempi too far apart to blend flat.
    case djFilter
}

/// The planned transition for one pair of tracks, in outgoing-track timeline
/// seconds. Produced on every tick; `shouldStart` says the playhead reached
/// it, `markerVisible` is separate for a future UI, `blocked` + `reason` say
/// nothing should happen at all.
public struct OTTransitionPlan: Equatable, Sendable {
    public var shouldStart = false
    public var markerVisible = false
    public var blocked = false
    public var reason = ""
    public var transitionStart = 0.0
    public var transitionEnd = 0.0
    public var fadeSeconds = 0.0
    public var transitionStyle: OTTransitionStyle = .equalPower
    /// Where in the incoming track playback is cued when the transition opens.
    public var incomingCueTime = 0.0
    /// Where the incoming arrangement lands, on its own timeline.
    public var incomingHandoffTime = 0.0
    public var incomingPlaybackRate = 1.0
    public var handoffStartSeconds = 0.0
    public var handoffDuration = 0.0
    public var pickupSeconds = 0.0
    public var transitionBeats = 0
    public var bassSwap = false
    public var handoffFraction = OTTransitionPlanner.handoffFraction
    public var bedPosition = OTTransitionPlanner.bedPosition
    public var bassSwapFraction = 0.7
    public var filterSweep = 0.0
    /// How strongly both tracks sing over each other through the overlap,
    /// 0...1. Property of the *material* (vs `filterSweep`, property of the
    /// *style*); zero whenever either track lacks a vocal mask.
    public var vocalOverlap = 0.0
    /// Tempi the overlap is built on; incoming folded into outgoing's octave.
    /// Zero when the plan is not beat-matched.
    public var outgoingBpm = 0.0
    public var incomingBpm = 0.0
    /// Why the policy declined to be more ambitious.
    public var policyReasons: [String] = []

    public init() {}
    /// Convenience for an engine that schedules in milliseconds.
    public var fadeMs: Int64 { Int64(floor(fadeSeconds * 1000 + 0.5)) }
}

/// Outcome of planning one beat-matched transition. `refused` is a routing
/// decision, not an error: fall back to the adaptive overlap.
public enum OTWsolaPlanResult: Sendable {
    case refused(reason: String)
    case planned(OTWsolaPlanned)
}

/// All times are seconds on each track's own media timeline.
public struct OTWsolaPlanned: Equatable, Sendable {
    public var tier: OTTransitionTier
    public var beatConfidence: Double
    public var mixOutType: String
    public var vocalClash: Bool
    public var transitionStart: Double
    public var transitionEnd: Double
    public var overlapSeconds: Double
    public var beats: Int
    public var fadeBeats: Int
    public var handoffFraction: Double
    public var bedPosition: Double
    public var bassSwapFraction: Double
    public var filterSweep: Double
    public var outgoingBpm: Double
    public var incomingBpm: Double
    public var stretchRatio: Double
    public var incomingCueTime: Double
    public var incomingDropTime: Double
    public var incomingHandoffTime: Double
    public var incomingResumeTime: Double
}

// MARK: TransitionPlanner

public enum OTTransitionPlanner {
    // Four bars; overlaps counted in beats, seconds are rails. 8-16 beats is
    // the automatic-DJ literature range for dance material, less for dense pop.
    private static let autoTransitionMaxBeats = 16.0
    private static let autoMinSeconds = 4.0
    private static let autoFastTrackMinSeconds = 6.0
    private static let autoTransitionMaxSeconds = 12.0
    private static let autoFallbackSeconds = 8.0
    /// Below this a track spends too much of itself transitioning.
    private static let minSmartDurationSeconds = 45.0
    /// Leave incoming material after a calibrated handoff (avoid its outro).
    private static let minIncomingClearanceSeconds = 5.0

    private static let keyIndex: [String: Int] = [
        "C": 0, "C♯": 1, "D♭": 1, "D": 2, "D♯": 3, "E♭": 3,
        "E": 4, "F": 5, "F♯": 6, "G♭": 6, "G": 7, "G♯": 8,
        "A♭": 8, "A": 9, "A♯": 10, "B♭": 10, "B": 11,
    ]
    /// Spoken or already a performance; mixing it is never wanted.
    private static let blockedTextPattern =
        "\\b(podcast|episode|audiobook|live|concert|performance)\\b"

    // WSOLA phrase-switch bounds: fade bounded in beats (4 = one bar floor,
    // 16 = four bars ceiling), whole overlap capped regardless of intro.
    private static let minFadeBeats = 4
    private static let maxFadeBeats = 16
    private static let maxOverlapSeconds = 16.0
    /// Moving both decks by this preserves the grid while putting the incoming
    /// arrangement inside the blend; only on a content-end exit.
    public static let arrangementOverlapBeats = 8
    /// One continuous equal-power fade: 0.5/0.5 is the plain sin/cos pair.
    public static let handoffFraction = 0.5
    public static let bedPosition = 0.5
    private static let defaultBassSwapFraction = 0.7
    private static let maxBassSwapFraction = 0.85
    private static let minBassStructureScore = 0.25
    private static let bassSwapMaxSeconds = 6.0
    /// Outgoing low-pass sweep travel as a fraction of a full ride (1 = floor).
    public static let filterSweep = 1.0
    /// Audio required before the overlap (outgoing) and after it (incoming).
    private static let minClearanceSeconds = 5.0

    // MARK: Small helpers

    private static func blocked(
        _ reason: String, transitionStart: Double = 0.0, transitionEnd: Double = 0.0
    ) -> OTTransitionPlan {
        var plan = OTTransitionPlan()
        plan.blocked = true
        plan.reason = reason
        plan.transitionStart = transitionStart
        plan.transitionEnd = transitionEnd
        return plan
    }

    private static func trackDurationSeconds(_ track: OTTransitionTrackInfo?) -> Double {
        guard let track, track.durationMs > 0 else { return 0.0 }
        return Double(track.durationMs) / 1000.0
    }

    private static func itemText(_ track: OTTransitionTrackInfo?) -> String {
        guard let track else { return "" }
        return [track.title, track.artist, track.album]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: " ")
    }

    /// Gapless is for an album played through; the caller decides via
    /// `albumSequential`, this only checks siblinghood.
    private static func sameAlbum(
        _ left: OTTransitionTrackInfo?, _ right: OTTransitionTrackInfo?
    ) -> Bool {
        guard let left, let right else { return false }
        if !left.albumId.trimmingCharacters(in: .whitespaces).isEmpty
            && left.albumId == right.albumId { return true }
        return !left.album.trimmingCharacters(in: .whitespaces).isEmpty
            && left.album == right.album && left.artist == right.artist
    }

    /// Folds `nextBpm` into `currentBpm`'s octave, returns the ratio.
    private static func normalizedTempoRatio(currentBpm: Double, nextBpm: Double) -> Double {
        if currentBpm <= 0 || nextBpm <= 0 { return 1.0 }
        var ratio = nextBpm / currentBpm
        while ratio > 1.5 { ratio /= 2 }
        while ratio < 0.67 { ratio *= 2 }
        return ratio
    }

    private static func splitKey(_ key: String) -> (Int?, String?) {
        let parts = key.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ", omittingEmptySubsequences: false)
        let index = parts.first.flatMap { keyIndex[String($0)] }
        let mode = parts.count > 1 ? String(parts[1]) : nil
        return (index, mode)
    }

    private static func keyDistance(_ left: String, _ right: String) -> Int? {
        let (leftIndex, leftMode) = splitKey(left)
        let (rightIndex, rightMode) = splitKey(right)
        guard let leftIndex, let rightIndex else { return nil }
        let pitchDistance = min((leftIndex - rightIndex + 12) % 12,
                                (rightIndex - leftIndex + 12) % 12)
        return pitchDistance
            + ((leftMode != nil && rightMode != nil && leftMode != rightMode) ? 1 : 0)
    }

    private static func harmonicallyCompatible(_ left: String, _ right: String) -> Bool {
        let (leftIndex, leftMode) = splitKey(left)
        let (rightIndex, rightMode) = splitKey(right)
        guard let leftIndex, let rightIndex else { return false }
        let distance = min((leftIndex - rightIndex + 12) % 12,
                           (rightIndex - leftIndex + 12) % 12)
        if leftMode != nil && rightMode != nil && leftMode != rightMode {
            return distance <= 1
        }
        // A fifth is as close as a second here: the move every DJ makes.
        return distance <= 2 || distance == 5
    }

    /// A key the analyzer wasn't confident about is no key at all.
    private static func trustedKey(_ analysis: OTTrackAnalysis) -> String {
        (analysis.key.trimmingCharacters(in: .whitespaces).isEmpty
            || analysis.keyConfidence < 0.25) ? "" : analysis.key
    }

    private static func nearestTimedValue(
        _ values: [Double], target: Double,
        tolerance: Double = .infinity, minimum: Double = 0.0
    ) -> Double? {
        values.filter { $0.isFinite && $0 >= minimum && abs($0 - target) <= tolerance }
            .min(by: { abs($0 - target) < abs($1 - target) })
    }

    private static func timedValueNearOrBefore(
        _ values: [Double], target: Double,
        tolerance: Double = .infinity, minimum: Double = 0.0
    ) -> Double? {
        values.filter {
            $0.isFinite && $0 >= minimum && $0 <= target && target - $0 <= tolerance
        }.max()
    }

    private static func beatIntervalSeconds(_ analysis: OTTrackAnalysis) -> Double {
        let interval = otTransOrZero(analysis.beatInterval)
        if interval > 0 { return interval }
        return otTransOrZero(analysis.bpm) > 0 ? 60 / analysis.bpm : 0.0
    }

    /// Snaps a start onto the outgoing grid: phrase boundary if near, else
    /// downbeat, else the raw target.
    private static func alignedTransitionStart(
        analysis: OTTrackAnalysis, target: Double, end: Double,
        preferEarlier: Bool, minimum: Double
    ) -> Double {
        let interval = beatIntervalSeconds(analysis)
        let phraseTolerance = max(1.0, interval * 4)
        let downbeatTolerance = max(0.75, interval * 2)
        let phrase = preferEarlier
            ? timedValueNearOrBefore(analysis.phraseBoundaries, target: target,
                                     tolerance: phraseTolerance, minimum: minimum)
            : nearestTimedValue(analysis.phraseBoundaries, target: target,
                                tolerance: phraseTolerance, minimum: minimum)
        let downbeat = preferEarlier
            ? timedValueNearOrBefore(analysis.downbeats, target: target,
                                     tolerance: downbeatTolerance, minimum: minimum)
            : nearestTimedValue(analysis.downbeats, target: target,
                                tolerance: downbeatTolerance, minimum: minimum)
        return otTransClamp(phrase ?? downbeat ?? target, minimum, end)
    }

    /// Where the incoming arrangement arrives: outgoing should be gone by then.
    public static func incomingCuePoint(_ analysis: OTTrackAnalysis) -> Double {
        if let best = OTTransitionPolicy.rankMixInCandidates(analysis).first {
            return best.time
        }
        let interval = beatIntervalSeconds(analysis)
        let downbeats = analysis.downbeats

        let analyzedMixIn = analysis.mixInTime
        if analyzedMixIn.isFinite && analyzedMixIn > 0 {
            return nearestTimedValue(downbeats, target: analyzedMixIn,
                                     tolerance: max(0.5, interval * 2)) ?? analyzedMixIn
        }

        let introEnd = otTransOrZero(analysis.introEndTime)
        let audibleOrPickup = otTransOrZero(analysis.audibleStartTime ?? analysis.pickupTime)
        let pickup = max(0.0, introEnd != 0.0 ? introEnd
            : (audibleOrPickup != 0.0 ? audibleOrPickup : otTransOrZero(analysis.firstBeat)))
        let analyzedDuration = otTransOrZero(analysis.duration)
        let duration = analyzedDuration != 0.0 ? analyzedDuration : 300.0
        if pickup > 0 && pickup < duration - 10 {
            if let downbeat = downbeats.first(where: { $0 >= pickup }) { return downbeat }
        }
        let phrases = analysis.phraseBoundaries
        if phrases.count > 1 && phrases[1] > 4 { return phrases[1] }
        if downbeats.count >= 8 {
            return otTransOrZero(downbeats[min(8, downbeats.count - 1)])
        }
        return pickup
    }

    /// Where the incoming track first makes sound (not cued into lead-in silence).
    private static func incomingStartPoint(_ analysis: OTTrackAnalysis) -> Double {
        [analysis.audibleStartTime, analysis.pickupTime, analysis.firstBeat]
            .compactMap { $0 }
            .first(where: { $0.isFinite && $0 >= 0 }) ?? 0.0
    }

    // MARK: Bass swap + vocal overlap measurement

    private static func averageLowEnergy(
        _ curve: [OTEnergySample], from: Double, until: Double
    ) -> Double? {
        if until <= from { return nil }
        // Kotlin binarySearchBy(from) { it.time }: first index with time >= from.
        var lo = 0
        var hi = curve.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if curve[mid].time < from { lo = mid + 1 } else { hi = mid }
        }
        var index = lo
        var sum = 0.0
        var count = 0
        while index < curve.count && curve[index].time < until {
            let point = curve[index]
            index += 1
            if point.time.isFinite && point.energy.isFinite && point.energy >= 0 {
                sum += point.energy
                count += 1
            }
        }
        return count > 0 ? sum / Double(count) : nil
    }

    private static func lowEnergyReference(_ curve: [OTEnergySample]) -> Double? {
        let energies = curve.map(\.energy).filter { $0.isFinite && $0 >= 0 }.sorted()
        if energies.isEmpty { return nil }
        let upperDecile = energies[Int(Double(energies.count - 1) * 0.9)]
        let reference = max(upperDecile, (energies.last ?? 0.0) * 0.25)
        return reference > 1e-9 ? reference : nil
    }

    private static func lowEnergyResolution(_ curve: [OTEnergySample]) -> Double {
        guard curve.count > 1 else { return 0.0 }
        let gaps = zip(curve, curve.dropFirst())
            .map { $1.time - $0.time }
            .filter { $0.isFinite && $0 > 0 }
            .sorted()
        return gaps.isEmpty ? 0.0 : gaps[gaps.count / 2]
    }

    /// Low-band energy change across one beat either side of `at`, normalized.
    private static func lowEnergyChange(
        _ curve: [OTEnergySample], reference: Double?,
        at: Double, windowSeconds: Double
    ) -> Double? {
        guard !curve.isEmpty, let reference, windowSeconds > 0 else { return nil }
        guard let before = averageLowEnergy(curve, from: at - windowSeconds, until: at),
              let after = averageLowEnergy(curve, from: at, until: at + windowSeconds)
        else { return nil }
        return otTransClamp(after / reference, 0.0, 1.5)
            - otTransClamp(before / reference, 0.0, 1.5)
    }

    /// Chooses one shared-grid beat for the low-end handoff.
    private static func bassSwapFractionFor(
        analysis: OTTrackAnalysis, nextAnalysis: OTTrackAnalysis,
        transitionStart: Double, incomingCueTime: Double,
        outgoingBeatSeconds: Double, incomingBeatSeconds: Double,
        overlapSeconds: Double, overlapBeats: Int
    ) -> Double {
        if overlapSeconds <= 0 { return defaultBassSwapFraction }

        let latestFraction = otTransClamp(
            min(maxBassSwapFraction, bassSwapMaxSeconds / overlapSeconds), 0.0, 1.0)
        let prior = min(defaultBassSwapFraction, latestFraction)
        if overlapBeats < 2 { return prior }

        let earliestFraction = min(handoffFraction, latestFraction)
        let earliestBeat = min(max(
            Int(ceil(earliestFraction * Double(overlapBeats) - 1e-9)), 1), overlapBeats - 1)
        let latestBeat = min(max(
            Int(floor(latestFraction * Double(overlapBeats) + 1e-9)), earliestBeat),
            overlapBeats - 1)
        let candidates = Array(earliestBeat...latestBeat)
        guard let fallbackBeat = candidates.min(by: { a, b in
            let da = abs(Double(a) / Double(overlapBeats) - prior)
            let db = abs(Double(b) / Double(overlapBeats) - prior)
            if da != db { return da < db }
            return (a % 4 == 0 ? 0 : 1) < (b % 4 == 0 ? 0 : 1)
        }) else { return prior }

        let outgoingReference = lowEnergyReference(analysis.lowEnergyCurve)
        let incomingReference = lowEnergyReference(nextAnalysis.lowEnergyCurve)
        let outgoingWindow = max(
            outgoingBeatSeconds, lowEnergyResolution(analysis.lowEnergyCurve) * 1.1)
        let incomingWindow = max(
            incomingBeatSeconds, lowEnergyResolution(nextAnalysis.lowEnergyCurve) * 1.1)
        let scored: [(beat: Int, score: Double)] = candidates.compactMap { beat in
            let outgoingAt = transitionStart + Double(beat) * outgoingBeatSeconds
            let incomingAt = incomingCueTime + Double(beat) * incomingBeatSeconds
            let incomingChange = lowEnergyChange(
                nextAnalysis.lowEnergyCurve, reference: incomingReference,
                at: incomingAt, windowSeconds: incomingWindow)
            let outgoingChange = lowEnergyChange(
                analysis.lowEnergyCurve, reference: outgoingReference,
                at: outgoingAt, windowSeconds: outgoingWindow)
            if incomingChange == nil && outgoingChange == nil { return nil }
            return (beat, (incomingChange ?? 0.0) - (outgoingChange ?? 0.0))
        }
        let strongest = scored.max(by: { a, b in
            if a.score != b.score { return a.score < b.score }
            let barA = a.beat % 4 == 0 ? 1 : 0
            let barB = b.beat % 4 == 0 ? 1 : 0
            if barA != barB { return barA < barB }
            return -abs(Double(a.beat) / Double(overlapBeats) - prior)
                < -abs(Double(b.beat) / Double(overlapBeats) - prior)
        })

        let chosenBeat = (strongest != nil && strongest!.score >= minBassStructureScore)
            ? strongest!.beat : fallbackBeat
        return Double(chosenBeat) / Double(overlapBeats)
    }

    /// Simultaneous-vocal fraction over the windows actually blended; the
    /// incoming window scales by playback rate. Zero for degenerate/no mask.
    private static func plannedVocalOverlap(
        analysis: OTTrackAnalysis, nextAnalysis: OTTrackAnalysis,
        transitionStart: Double, transitionEnd: Double,
        incomingCueTime: Double, incomingPlaybackRate: Double
    ) -> Double {
        let outgoingSpan = transitionEnd - transitionStart
        if outgoingSpan <= 0.0 || !outgoingSpan.isFinite { return 0.0 }
        let rate = (incomingPlaybackRate.isFinite && incomingPlaybackRate > 0)
            ? incomingPlaybackRate : 1.0
        return OTTransitionPolicy.simultaneousVocalFraction(
            outgoing: analysis, incoming: nextAnalysis,
            outStart: transitionStart, outEnd: transitionEnd,
            inStart: incomingCueTime, rate: rate) ?? 0.0
    }

    private static func nearestAtOrBefore(_ values: [Double], target: Double) -> Double? {
        values.filter { $0.isFinite && $0 >= 0 && $0 <= target }.max()
    }

    // MARK: WSOLA beat-matched phrase switch

    /// Where the incoming track takes over: best mix-in candidate, downbeat-snapped.
    public static func incomingMixInPoint(_ analysis: OTTrackAnalysis) -> Double? {
        let beatSeconds = beatIntervalSeconds(analysis)
        let tolerance = max(0.5, beatSeconds * 2)
        let target = [OTTransitionPolicy.rankMixInCandidates(analysis).first?.time,
                      analysis.mixInTime]
            .compactMap { $0 }
            .first(where: { $0.isFinite && $0 > 0 })
        guard let target else { return nil }
        return OTTransitionPolicy.nearestValue(
            analysis.downbeats, target: target, tolerance: tolerance) ?? target
    }

    /// Where the incoming track first makes sound.
    public static func incomingAudibleStart(_ analysis: OTTrackAnalysis) -> Double {
        OTTransitionPolicy.audibleStartOf(analysis)
    }

    /// Plans one beat-matched transition between the two analyses.
    public static func planWsolaTransition(
        analysis: OTTrackAnalysis, nextAnalysis: OTTrackAnalysis,
        duration: Double = 0.0, nextDuration: Double = 0.0
    ) -> OTWsolaPlanResult {
        let policy = OTTransitionPolicy.assessTransitionTier(analysis, nextAnalysis)
        if policy.tier != .beatmatched {
            return .refused(reason: policy.reasons.first ?? "policy")
        }

        let outgoingBpm = otTransOrZero(analysis.bpm)
        let incomingBpm = OTTransitionPolicy.alignTempoOctave(
            outgoingBpm: outgoingBpm, incomingBpm: otTransOrZero(nextAnalysis.bpm))
        let stretchRatio = outgoingBpm / incomingBpm

        let outgoingLength = max(otTransOrZero(duration), otTransOrZero(analysis.duration))
        let incomingLength = max(otTransOrZero(nextDuration),
                                 otTransOrZero(nextAnalysis.duration))
        if outgoingLength <= 0 || incomingLength <= 0 {
            return .refused(reason: "missing-duration")
        }

        let incomingBeatSeconds = 60 / incomingBpm
        let outgoingBeatSeconds = 60 / outgoingBpm

        guard let incomingDropTime = incomingMixInPoint(nextAnalysis),
              incomingDropTime.isFinite, incomingDropTime >= 0 else {
            return .refused(reason: "incoming-mix-in")
        }

        let contentEndRaw = otTransOrZero(analysis.contentEndTime)
        let contentEnd = contentEndRaw != 0.0 ? contentEndRaw : outgoingLength
        let mixOutAnchor = OTTransitionPolicy.resolveMixOutAnchor(
            analysis, contentEnd: contentEnd, duration: outgoingLength)
        let unshiftedOverlapEnd = min(outgoingLength, mixOutAnchor.time)
        let outgoingArrangementOverlap = mixOutAnchor.type == "content_end"
            ? min(Double(arrangementOverlapBeats) * outgoingBeatSeconds,
                  OTTransitionPolicy.maxDiscardedMusicSeconds)
            : 0.0
        let overlapEndTarget = max(
            minClearanceSeconds, unshiftedOverlapEnd - outgoingArrangementOverlap)

        let audibleStart = incomingAudibleStart(nextAnalysis)
        let availableFadeBeats = max(0.0, incomingDropTime - audibleStart) / incomingBeatSeconds
        let cappedByOverlap =
            Int(floor(floor(maxOverlapSeconds / incomingBeatSeconds) / 4)) * 4
        if cappedByOverlap < minFadeBeats { return .refused(reason: "overlap-too-long") }
        var fadeBeats = min(maxFadeBeats, cappedByOverlap,
                            Int(floor(availableFadeBeats / 4)) * 4)
        if fadeBeats < minFadeBeats { fadeBeats = minFadeBeats }

        func clashOver(_ beats: Int) -> Bool {
            let outStart = overlapEndTarget - Double(beats) * outgoingBeatSeconds
            let inStart = max(audibleStart,
                              incomingDropTime - Double(beats) * incomingBeatSeconds)
            let outVocal = OTTransitionPolicy.vocalActivityBetween(
                analysis, start: outStart, end: overlapEndTarget)
            let inVocal = OTTransitionPolicy.vocalActivityBetween(
                nextAnalysis, start: inStart, end: incomingDropTime)

            // Instant-by-instant first: the mean test misses an incoming vocal
            // starting a few seconds into the overlap.
            let simultaneous = OTTransitionPolicy.simultaneousVocalFraction(
                outgoing: analysis, incoming: nextAnalysis,
                outStart: outStart, outEnd: overlapEndTarget, inStart: inStart,
                rate: outgoingBeatSeconds > 0
                    ? incomingBeatSeconds / outgoingBeatSeconds : 1.0)
            if let simultaneous,
               simultaneous > OTTransitionPolicy.vocalClashTolerance { return true }

            if OTTransitionPolicy.isVocalClash(
                outgoingActivity: outVocal, incomingActivity: inVocal) { return true }

            if beats > 8, let outVocal,
               outVocal >= OTTransitionPolicy.vocalActiveThreshold {
                let deepVocal = OTTransitionPolicy.vocalActivityBetween(
                    analysis, start: outStart,
                    end: overlapEndTarget - 8 * outgoingBeatSeconds)
                if let deepVocal,
                   deepVocal >= OTTransitionPolicy.vocalActiveThreshold { return true }
            }
            return false
        }
        var fadeVocalClash = clashOver(fadeBeats)
        while fadeVocalClash && fadeBeats > minFadeBeats {
            fadeBeats -= 4
            fadeVocalClash = clashOver(fadeBeats)
        }

        let coverableBeats = Int(floor(
            max(0.0, incomingDropTime - audibleStart) / incomingBeatSeconds))
        let overlapBeats = min(fadeBeats, coverableBeats)
        if overlapBeats < 1 { return .refused(reason: "incoming-no-intro") }

        let outgoingOverlapSeconds = Double(overlapBeats) * outgoingBeatSeconds
        let overlapSeconds = Double(overlapBeats) * incomingBeatSeconds

        let requestedIncomingHandoff =
            incomingDropTime + Double(arrangementOverlapBeats) * incomingBeatSeconds
        let maxIncomingHandoff = incomingLength - minClearanceSeconds
        if maxIncomingHandoff < incomingDropTime {
            return .refused(reason: "incoming-too-short")
        }
        let incomingHandoffTime = min(requestedIncomingHandoff, maxIncomingHandoff)
        let incomingCueTime = incomingHandoffTime - overlapSeconds
        if incomingCueTime < audibleStart - 0.05 {
            return .refused(reason: "incoming-no-runway")
        }

        let startTarget = overlapEndTarget - outgoingOverlapSeconds
        let transitionStart = nearestAtOrBefore(analysis.downbeats, target: startTarget)
            ?? startTarget
        if transitionStart < minClearanceSeconds {
            return .refused(reason: "outgoing-too-short")
        }
        let transitionEnd = transitionStart + outgoingOverlapSeconds
        if transitionEnd > outgoingLength + 0.05 {
            return .refused(reason: "outgoing-overlap-overruns")
        }

        let incomingResumeTime = incomingCueTime + overlapSeconds
        if incomingResumeTime + minClearanceSeconds > incomingLength {
            return .refused(reason: "incoming-too-short")
        }

        return .planned(OTWsolaPlanned(
            tier: policy.tier,
            beatConfidence: policy.beatConfidence,
            mixOutType: mixOutAnchor.type,
            vocalClash: fadeVocalClash,
            transitionStart: transitionStart,
            transitionEnd: transitionEnd,
            overlapSeconds: overlapSeconds,
            beats: overlapBeats,
            fadeBeats: overlapBeats,
            handoffFraction: handoffFraction,
            bedPosition: bedPosition,
            bassSwapFraction: bassSwapFractionFor(
                analysis: analysis, nextAnalysis: nextAnalysis,
                transitionStart: transitionStart, incomingCueTime: incomingCueTime,
                outgoingBeatSeconds: outgoingBeatSeconds,
                incomingBeatSeconds: incomingBeatSeconds,
                overlapSeconds: overlapSeconds, overlapBeats: overlapBeats),
            filterSweep: filterSweep,
            outgoingBpm: outgoingBpm,
            incomingBpm: incomingBpm,
            stretchRatio: stretchRatio,
            incomingCueTime: incomingCueTime,
            incomingDropTime: incomingDropTime,
            incomingHandoffTime: incomingHandoffTime,
            incomingResumeTime: incomingResumeTime))
    }

    /// Most ambitious move: incoming instrumental intro under the outgoing
    /// track, closing on its drop. Refusal routes to the adaptive overlap.
    private static func phraseSwitch(
        analysis: OTTrackAnalysis, nextAnalysis: OTTrackAnalysis,
        length: Double, nextLength: Double
    ) -> OTTransitionPlan? {
        if !harmonicallyCompatible(trustedKey(analysis), trustedKey(nextAnalysis)) {
            return nil
        }
        guard case .planned(let planned) = planWsolaTransition(
            analysis: analysis, nextAnalysis: nextAnalysis,
            duration: length, nextDuration: nextLength) else { return nil }

        let overlap = planned.transitionEnd - planned.transitionStart
        var plan = OTTransitionPlan()
        plan.markerVisible = true
        plan.transitionStart = planned.transitionStart
        plan.transitionEnd = planned.transitionEnd
        plan.fadeSeconds = overlap
        plan.handoffStartSeconds = 0.0
        plan.handoffDuration = overlap
        plan.incomingCueTime = planned.incomingCueTime
        plan.incomingHandoffTime = planned.incomingHandoffTime
        plan.incomingPlaybackRate =
            Double(otTransRoundInt(planned.stretchRatio * 10000)) / 10000.0
        plan.pickupSeconds = incomingAudibleStart(nextAnalysis)
        plan.transitionBeats = planned.beats
        plan.bassSwap = true
        plan.handoffFraction = planned.handoffFraction
        plan.bedPosition = planned.bedPosition
        plan.bassSwapFraction = planned.bassSwapFraction
        // Deliberately not planned.filterSweep: on a shared grid the move is a
        // bass handover on a beat, not hiding behind a filter ride.
        plan.filterSweep = 0.0
        // The separation a blend does need: deepen entry high-pass / exit
        // low-pass for simultaneous vocals without becoming a filter ride.
        plan.vocalOverlap = plannedVocalOverlap(
            analysis: analysis, nextAnalysis: nextAnalysis,
            transitionStart: planned.transitionStart,
            transitionEnd: planned.transitionEnd,
            incomingCueTime: planned.incomingCueTime,
            incomingPlaybackRate: planned.stretchRatio)
        plan.outgoingBpm = planned.outgoingBpm
        plan.incomingBpm = planned.incomingBpm
        plan.transitionStyle = .djBlend
        return plan
    }

    private struct Overlap {
        var overlap: Double
        var transitionBeats: Int
        var incomingPlaybackRate: Double
    }

    /// Mix length when tracks are related but not phrase-switchable.
    private static func adaptiveOverlap(
        analysis: OTTrackAnalysis, nextAnalysis: OTTrackAnalysis
    ) -> Overlap {
        let currentBpm = otTransOrZero(analysis.bpm)
        let nextBpm = otTransOrZero(nextAnalysis.bpm)
        if currentBpm <= 0 || nextBpm <= 0 {
            return Overlap(overlap: autoFallbackSeconds, transitionBeats: 0,
                           incomingPlaybackRate: 1.0)
        }

        let ratio = normalizedTempoRatio(currentBpm: currentBpm, nextBpm: nextBpm)
        let distance = keyDistance(trustedKey(analysis), trustedKey(nextAnalysis))
        let vocalConflict = analysis.vocalProbability >= 0.62
            && nextAnalysis.vocalProbability >= 0.62
        let transitionBeats = (!vocalConflict
            && (abs(1 - ratio) > 0.07 || (distance != nil && distance! > 4))) ? 16 : 8
        let beatSeconds = 60 / currentBpm
        let minimumOverlap = currentBpm >= 140
            ? autoFastTrackMinSeconds : autoMinSeconds

        return Overlap(
            overlap: otTransClamp(Double(transitionBeats) * beatSeconds,
                                  minimumOverlap, autoTransitionMaxSeconds),
            transitionBeats: transitionBeats,
            incomingPlaybackRate: (0.9...1.1).contains(ratio)
                ? Double(otTransRoundInt(
                    otTransClamp(1 / ratio, 0.9, 1.1) * 10000)) / 10000.0
                : 1.0)
    }

    private static func standardTransition(
        length: Double, playbackTime: Double,
        fadeSeconds: Double, minFadeSeconds: Double, reason: String = "standard"
    ) -> OTTransitionPlan {
        let fade = otTransClamp(fadeSeconds, minFadeSeconds, 12.0)
        let transitionStart = max(0.0, length - fade)
        let started = playbackTime >= transitionStart
        var plan = OTTransitionPlan()
        plan.shouldStart = started
        plan.markerVisible = true
        plan.transitionStart = transitionStart
        plan.transitionEnd = length
        plan.fadeSeconds = fade
        plan.transitionStyle = .equalPower
        plan.reason = started ? reason : "before-\(reason)-window"
        return plan
    }

    /// A stale analysis paired with the wrong track is worse than none.
    private static func analysisReadyForTrack(
        _ analysis: OTTrackAnalysis, track: OTTransitionTrackInfo?
    ) -> Bool {
        if analysis.status.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        if analysis.status != OTTrackAnalysis.statusReady { return false }
        let trackId = track?.id ?? ""
        return analysis.trackId.trimmingCharacters(in: .whitespaces).isEmpty
            || trackId.trimmingCharacters(in: .whitespaces).isEmpty
            || analysis.trackId == trackId
    }

    /// Plans the transition out of `currentTrack` into `nextTrack`. Called on
    /// every playback tick. `albumSequential` is true only for an album
    /// genuinely played through in order (sole gapless case). `currentTime`
    /// is the outgoing playhead in seconds.
    static func planTransition(
        analysis: OTTrackAnalysis = OTTrackAnalysis(),
        nextAnalysis: OTTrackAnalysis = OTTrackAnalysis(),
        currentTrack: OTTransitionTrackInfo? = nil,
        nextTrack: OTTransitionTrackInfo? = nil,
        currentTime: Double = 0.0,
        duration: Double = 0.0,
        fadeSeconds: Double = 6.0,
        minFadeSeconds: Double = 1.0,
        mode: OTCrossfadeMode = .standard,
        albumSequential: Bool = false
    ) -> OTTransitionPlan {
        let length = max(otTransOrZero(duration), trackDurationSeconds(currentTrack))
        let playbackTime = max(0.0, otTransOrZero(currentTime))
        if length <= 0 { return blocked("no-duration") }

        let standardFade = otTransClamp(fadeSeconds, minFadeSeconds, 12.0)
        if mode != .smart {
            return standardTransition(
                length: length, playbackTime: playbackTime,
                fadeSeconds: standardFade, minFadeSeconds: minFadeSeconds)
        }

        if length < minSmartDurationSeconds {
            return blocked("short-duration-guard",
                           transitionStart: length, transitionEnd: length)
        }

        let analyzedContentEndRaw = otTransOrZero(analysis.contentEndTime)
        let analyzedContentEnd = analyzedContentEndRaw != 0.0 ? analyzedContentEndRaw : length
        let finalMixAnchor = (analyzedContentEnd > 0 && analyzedContentEnd <= length)
            ? analyzedContentEnd : length
        let mixOutAnchor = OTTransitionPolicy.resolveMixOutAnchor(
            analysis, contentEnd: finalMixAnchor, duration: length)
        let hasInteriorMixOut = mixOutAnchor.time < finalMixAnchor - 1

        if albumSequential && sameAlbum(currentTrack, nextTrack) && !hasInteriorMixOut {
            let transitionStart = max(0.0, length - 0.45)
            let started = playbackTime >= transitionStart
            var plan = OTTransitionPlan()
            plan.shouldStart = started
            plan.markerVisible = true
            plan.transitionStart = transitionStart
            plan.transitionEnd = length
            plan.fadeSeconds = 0.12
            plan.transitionStyle = .gapless
            plan.reason = started ? "same-album-gapless" : "before-gapless-window"
            return plan
        }

        let combinedText = "\(itemText(currentTrack)) \(itemText(nextTrack))"
        if combinedText.range(of: blockedTextPattern,
                              options: [.regularExpression, .caseInsensitive]) != nil {
            return blocked("blocked-speech-or-live")
        }

        if !analysisReadyForTrack(analysis, track: currentTrack)
            || !analysisReadyForTrack(nextAnalysis, track: nextTrack) {
            return standardTransition(
                length: length, playbackTime: playbackTime,
                fadeSeconds: standardFade, minFadeSeconds: minFadeSeconds,
                reason: "smart-analysis-fallback")
        }

        let preferredMixAnchor = min(length, mixOutAnchor.time)
        let mixAnchor = (playbackTime >= preferredMixAnchor - 0.05
            && preferredMixAnchor < finalMixAnchor - 1)
            ? finalMixAnchor : preferredMixAnchor

        let policy = OTTransitionPolicy.assessTransitionTier(analysis, nextAnalysis)
        if policy.tier == .plainCrossfade {
            let transitionStart = max(0.0, mixAnchor - standardFade)
            let started = playbackTime >= transitionStart
            var plan = OTTransitionPlan()
            plan.shouldStart = started
            plan.markerVisible = true
            plan.transitionStart = transitionStart
            plan.transitionEnd = mixAnchor
            plan.fadeSeconds = mixAnchor - transitionStart
            plan.transitionStyle = .equalPower
            plan.incomingCueTime = incomingStartPoint(nextAnalysis)
            plan.policyReasons = policy.reasons
            plan.reason = started
                ? "smart-plain-crossfade" : "before-plain-crossfade-window"
            return plan
        }

        let nextLength = max(otTransOrZero(nextAnalysis.duration),
                             trackDurationSeconds(nextTrack))

        if let phrasePlan = phraseSwitch(
            analysis: analysis, nextAnalysis: nextAnalysis,
            length: length, nextLength: nextLength),
            playbackTime < phrasePlan.transitionEnd {
            var plan = phrasePlan
            let started = playbackTime >= plan.transitionStart
            plan.shouldStart = started
            plan.policyReasons = policy.reasons
            plan.reason = started ? "smart-phrase-switch" : "before-phrase-switch"
            return plan
        }

        let adaptive = adaptiveOverlap(analysis: analysis, nextAnalysis: nextAnalysis)
        let overlap = adaptive.overlap
        let transitionBeats = adaptive.transitionBeats
        let incomingPlaybackRate = adaptive.incomingPlaybackRate
        let currentBpm = otTransOrZero(analysis.bpm)
        let nextBpm = otTransOrZero(nextAnalysis.bpm)
        let handoffBpm = currentBpm > 0 ? currentBpm : nextBpm
        let sameBeatBlend = currentBpm > 0 && nextBpm > 0
            && abs(1 - normalizedTempoRatio(currentBpm: currentBpm, nextBpm: nextBpm)) <= 0.05
            && (otTransOrZero(analysis.beatConfidence) >= 0.2
                || otTransOrZero(nextAnalysis.beatConfidence) >= 0.2)
        let outgoingArrangementOverlap =
            (sameBeatBlend && mixOutAnchor.type == "content_end")
                ? min(Double(arrangementOverlapBeats) * 60 / currentBpm,
                      OTTransitionPolicy.maxDiscardedMusicSeconds)
                : 0.0
        let mixEnd = max(0.0, mixAnchor - outgoingArrangementOverlap)
        let maximumOverlap = min(
            handoffBpm > 0
                ? (autoTransitionMaxBeats * 60) / handoffBpm : autoTransitionMaxSeconds,
            autoTransitionMaxSeconds,
            mixEnd * 0.4,
            nextLength > 0 ? nextLength * 0.4 : autoTransitionMaxSeconds)
        let handoffBeats = sameBeatBlend ? 8 : 4
        let beatSeconds = handoffBpm > 0 ? 60 / handoffBpm : 0.5
        let handoffSeconds = handoffBpm > 0
            ? otTransClamp((Double(handoffBeats) * 60) / handoffBpm,
                           2.0, sameBeatBlend ? 6.0 : 5.0)
            : 4.0
        let analyzedPickup = nextAnalysis.audibleStartTime ?? nextAnalysis.pickupTime
        let pickupSeconds: Double = {
            if let analyzedPickup, analyzedPickup.isFinite, analyzedPickup >= 0 {
                return analyzedPickup
            }
            return 0.0
        }()
        let incomingDropTime = incomingCuePoint(nextAnalysis)
        let alignedIncomingBpm = OTTransitionPolicy.alignTempoOctave(
            outgoingBpm: currentBpm, incomingBpm: nextBpm)
        let requestedIncomingHandoff = (sameBeatBlend && alignedIncomingBpm > 0)
            ? incomingDropTime + Double(arrangementOverlapBeats) * 60 / alignedIncomingBpm
            : incomingDropTime
        let maxIncomingHandoff = nextLength - minIncomingClearanceSeconds
        let incomingHandoffTime = maxIncomingHandoff >= incomingDropTime
            ? min(requestedIncomingHandoff, maxIncomingHandoff)
            : incomingDropTime
        let rawIncomingCueTime = incomingStartPoint(nextAnalysis)
        let analyzedIncomingHandoff = nextAnalysis.mixInTime
        let hasIncomingPreroll = analyzedIncomingHandoff.isFinite
            && analyzedIncomingHandoff > rawIncomingCueTime + 0.5
        let incomingCueTime = hasIncomingPreroll ? rawIncomingCueTime : incomingHandoffTime
        let introPreroll = max(0.0,
            (hasIncomingPreroll ? incomingHandoffTime - incomingCueTime : 0.0)
                / max(0.8, incomingPlaybackRate))

        let finalIncomingCueTime: Double
        let transitionStart: Double

        if sameBeatBlend && beatSeconds > 0 {
            let introDropTime = incomingHandoffTime / max(0.8, incomingPlaybackRate)
            let totalOverlap = otTransClamp(
                introDropTime, min(12.0, maximumOverlap), maximumOverlap)
            let targetStart = max(0.0, mixEnd - totalOverlap)
            let earliestTransitionStart = max(0.0, mixEnd - maximumOverlap)
            transitionStart = alignedTransitionStart(
                analysis: analysis, target: targetStart, end: mixEnd - 0.05,
                preferEarlier: true, minimum: earliestTransitionStart)
            finalIncomingCueTime = max(
                0.0, incomingHandoffTime - (mixEnd - transitionStart) * incomingPlaybackRate)
        } else {
            let desiredOverlap = max(overlap, introPreroll + handoffSeconds * 0.42)
            let actualOverlap = otTransClamp(
                desiredOverlap, min(handoffSeconds, maximumOverlap), maximumOverlap)
            let targetStart = max(0.0, mixEnd - actualOverlap)
            let earliestTransitionStart = max(0.0, mixEnd - maximumOverlap)
            transitionStart = alignedTransitionStart(
                analysis: analysis, target: targetStart, end: mixEnd - 0.05,
                preferEarlier: desiredOverlap > overlap + 0.5,
                minimum: earliestTransitionStart)
            finalIncomingCueTime = hasIncomingPreroll
                ? max(0.0,
                      incomingHandoffTime - (mixEnd - transitionStart) * incomingPlaybackRate)
                : incomingCueTime
        }

        let alignedOverlap = mixEnd - transitionStart
        let hasBassContent = !analysis.lowEnergyCurve.isEmpty
            || !nextAnalysis.lowEnergyCurve.isEmpty
        let started = playbackTime >= transitionStart
        var plan = OTTransitionPlan()
        plan.shouldStart = started
        plan.markerVisible = true
        plan.transitionStart = transitionStart
        plan.transitionEnd = mixEnd
        plan.fadeSeconds = alignedOverlap
        plan.handoffStartSeconds = 0.0
        plan.handoffDuration = alignedOverlap
        plan.incomingCueTime = finalIncomingCueTime
        plan.incomingHandoffTime = incomingHandoffTime
        plan.incomingPlaybackRate = incomingPlaybackRate
        plan.pickupSeconds = pickupSeconds
        plan.transitionBeats = transitionBeats
        plan.bassSwap = sameBeatBlend || hasBassContent
        plan.transitionStyle = sameBeatBlend ? .djBlend : .djFilter
        // Alternatives, not a scale: matched = bass handover, stays open;
        // unmatched = closing low-pass instead. Never both at once.
        plan.filterSweep = sameBeatBlend ? 0.0 : filterSweep
        plan.vocalOverlap = plannedVocalOverlap(
            analysis: analysis, nextAnalysis: nextAnalysis,
            transitionStart: transitionStart, transitionEnd: mixEnd,
            incomingCueTime: finalIncomingCueTime,
            incomingPlaybackRate: incomingPlaybackRate)
        plan.policyReasons = policy.reasons
        plan.reason = started ? "smart-duration" : "before-smart-duration"
        return plan
    }
}

// MARK: TransitionFilterProcessor
//
// iOS CAPTION / LIMITATION: Android's processor sits in ExoPlayer's PCM
// AudioProcessor chain and filters every sample of streamed audio. AVPlayer
// has no equivalent insert point: streamed (YouTube) audio cannot be run
// through this filter sample-by-sample, and AVAudioUnitEQ cannot be attached
// to an AVPlayer. Two usable routes, both provided below:
//   1. `eq` (AVAudioUnitEQ, 2 low-pass + 2 high-pass biquad bands = the same
//      24 dB/oct Butterworth cascade) inside an AVAudioEngine graph — i.e.
//      local/downloaded files played via AVAudioPlayerNode. Call
//      `advanceGlide(elapsedSeconds:)` from the fade tick so cutoffs glide
//      with the same log-domain rate as the PCM path.
//   2. `process(_:)` — the exact Kotlin SVF math over an AVAudioPCMBuffer
//      (float32 or int16), for manual-rendering / tap-fed buffers.
// For streamed AVPlayer playback the caller must fall back to an equal-power
// volume crossfade between two players; filterSweep/bassSwap/vocalOverlap
// then have no audible rendering (plan timing/cue/rate still apply).

/// The filter a track rides through an automix transition: a low-pass that
/// can close over the outgoing track and a high-pass that lifts the low end
/// out of one side of a blend. Topology-preserving (trapezoidal-integrator)
/// state-variable filter, two second-order sections cascaded to a
/// 24 dB/octave Butterworth response.
public final class OTTransitionFilterProcessor: @unchecked Sendable {
    /// A low-pass at/above this does nothing audible: counts as off.
    public static let openHz: Float = 20_000
    /// A high-pass at/below this does nothing audible: counts as off.
    public static let offHz: Float = 20
    /// Nothing musical wants the low end lifted above this.
    public static let maxHighPassHz: Float = 2_000

    private static let minHz: Float = 10
    /// Two cascaded second-order sections: 24 dB/octave DJ-filter slope.
    private static let stages = 2
    /// Section Qs for a maximally flat (Butterworth) fourth-order response.
    private static let butterworthQ: [Float] = [0.54120, 1.30656]
    /// Frames between coefficient updates (~1.5 ms at 44.1 kHz).
    private static let glideFrames = 64
    /// Per-sub-block glide fraction (~30 ms time constant).
    private static let glideRate: Float = 0.05
    /// How close to a parked value counts as parked, so a glide terminates.
    private static let settledHz: Float = 1
    /// Keeps tan() away from its pole at Nyquist.
    private static let maxCutoffFraction: Float = 0.45

    private let lock = NSLock()
    private var targetLowPassHz: Float = OTTransitionFilterProcessor.openHz
    private var targetHighPassHz: Float = OTTransitionFilterProcessor.offHz
    private var currentLowPassHz: Float = OTTransitionFilterProcessor.openHz
    private var currentHighPassHz: Float = OTTransitionFilterProcessor.offHz
    private var channelCount = 0
    private var sampleRate = 0
    private var isFloat = false

    /// Two integrator states per second-order section, per channel.
    private var lowState: [Float] = []
    private var highState: [Float] = []
    private var lowA1 = [Float](repeating: 0, count: OTTransitionFilterProcessor.stages)
    private var lowA2 = [Float](repeating: 0, count: OTTransitionFilterProcessor.stages)
    private var lowA3 = [Float](repeating: 0, count: OTTransitionFilterProcessor.stages)
    private var highA1 = [Float](repeating: 0, count: OTTransitionFilterProcessor.stages)
    private var highA2 = [Float](repeating: 0, count: OTTransitionFilterProcessor.stages)
    private var highA3 = [Float](repeating: 0, count: OTTransitionFilterProcessor.stages)
    private var highK = [Float](repeating: 0, count: OTTransitionFilterProcessor.stages)

    /// AVAudioEngine equivalent: bands 0-1 low-pass, 2-3 high-pass, each band
    /// one Butterworth section (Q -> bandwidth in octaves). Attach in an
    /// AVAudioEngine graph; parameters are driven by setCutoffs/advanceGlide.
    public let eq: AVAudioUnitEQ

    public init() {
        eq = AVAudioUnitEQ(numberOfBands: 4)
        for (index, band) in eq.bands.enumerated() {
            let stage = index % Self.stages
            band.filterType = index < Self.stages ? .lowPass : .highPass
            band.frequency = index < Self.stages ? Self.openHz : Self.offHz
            // Q -> bandwidth (octaves): BW = (2/ln2) * asinh(1/(2Q)).
            let q = Double(Self.butterworthQ[stage])
            band.bandwidth = Float((2.0 / log(2.0)) * asinh(1.0 / (2.0 * q)))
            band.gain = 0
            band.bypass = true
        }
    }

    /// Aims the filter. `lowPassHz >= openHz` / `highPassHz <= offHz` mean
    /// "not filtering" (the between-transitions state).
    public func setCutoffs(lowPassHz: Float, highPassHz: Float) {
        lock.lock()
        targetLowPassHz = min(max(lowPassHz, Self.minHz), Self.openHz)
        targetHighPassHz = min(max(highPassHz, Self.offHz), Self.maxHighPassHz)
        lock.unlock()
    }

    /// Parks both filters. Glided, not snapped.
    public func open() { setCutoffs(lowPassHz: Self.openHz, highPassHz: Self.offHz) }

    public var isFiltering: Bool {
        lock.lock(); defer { lock.unlock() }
        return targetLowPassHz < Self.openHz || targetHighPassHz > Self.offHz
            || currentLowPassHz < Self.openHz - Self.settledHz
            || currentHighPassHz > Self.offHz + Self.settledHz
    }

    public var currentCutoffs: (lowPassHz: Float, highPassHz: Float) {
        lock.lock(); defer { lock.unlock() }
        return (currentLowPassHz, currentHighPassHz)
    }

    /// `onConfigure` equivalent. Only 16-bit/float PCM is readable; returns
    /// false (AudioFormat.NOT_SET) for anything else.
    @discardableResult
    public func configure(sampleRate: Int, channelCount: Int, isFloat: Bool) -> Bool {
        guard channelCount >= 1, sampleRate > 0 else { return false }
        lock.lock(); defer { lock.unlock() }
        self.sampleRate = sampleRate
        self.channelCount = channelCount
        self.isFloat = isFloat
        let requiredSize = channelCount * Self.stages * 2
        if lowState.count != requiredSize {
            lowState = [Float](repeating: 0, count: requiredSize)
            highState = [Float](repeating: 0, count: requiredSize)
        }
        currentLowPassHz = targetLowPassHz
        currentHighPassHz = targetHighPassHz
        applyToEQ_locked()
        return true
    }

    /// `onFlush` equivalent: zero state, snap current to target.
    public func flush() {
        lock.lock(); defer { lock.unlock() }
        for i in lowState.indices { lowState[i] = 0 }
        for i in highState.indices { highState[i] = 0 }
        currentLowPassHz = targetLowPassHz
        currentHighPassHz = targetHighPassHz
        applyToEQ_locked()
    }

    /// `onReset` equivalent.
    public func reset() {
        lock.lock(); defer { lock.unlock() }
        targetLowPassHz = Self.openHz
        targetHighPassHz = Self.offHz
        currentLowPassHz = Self.openHz
        currentHighPassHz = Self.offHz
        lowState = []
        highState = []
        channelCount = 0
        sampleRate = 0
        isFloat = false
        applyToEQ_locked()
    }

    /// Advances the cutoff glide as the PCM path would over `elapsedSeconds`
    /// (one glide step per 64 frames) and pushes the result to `eq`. Call
    /// from the crossfade tick when rendering through AVAudioEngine.
    public func advanceGlide(elapsedSeconds: Double) {
        lock.lock(); defer { lock.unlock() }
        let rate = sampleRate > 0 ? Double(sampleRate) : 44_100.0
        let subBlocks = max(0, Int(elapsedSeconds * rate) / Self.glideFrames)
        for _ in 0..<subBlocks {
            currentLowPassHz = glide(currentLowPassHz, target: targetLowPassHz)
            currentHighPassHz = glide(currentHighPassHz, target: targetHighPassHz)
        }
        applyToEQ_locked()
    }

    private func applyToEQ_locked() {
        let lowOn = currentLowPassHz < Self.openHz - Self.settledHz
        let highOn = currentHighPassHz > Self.offHz + Self.settledHz
        for (index, band) in eq.bands.enumerated() {
            if index < Self.stages {
                band.bypass = !lowOn
                // AVAudioUnitEQ frequency range is 20 Hz...20 kHz.
                band.frequency = min(max(currentLowPassHz, 20), Self.openHz)
            } else {
                band.bypass = !highOn
                band.frequency = min(max(currentHighPassHz, Self.offHz),
                                     Self.maxHighPassHz)
            }
        }
    }

    /// `queueInput` equivalent, in place: filters a float32 or int16
    /// AVAudioPCMBuffer with the exact SVF math. Parked = untouched
    /// (byte-for-byte copy). Call `configure` first, or the buffer's own
    /// format is adopted.
    public func process(_ buffer: AVAudioPCMBuffer) {
        let frames = Int(buffer.frameLength)
        let channels = Int(buffer.format.channelCount)
        guard frames > 0, channels >= 1 else { return }
        lock.lock(); defer { lock.unlock() }
        if channelCount != channels || sampleRate != Int(buffer.format.sampleRate) {
            sampleRate = Int(buffer.format.sampleRate)
            channelCount = channels
            isFloat = buffer.format.commonFormat == .pcmFormatFloat32
            let requiredSize = channels * Self.stages * 2
            if lowState.count != requiredSize {
                lowState = [Float](repeating: 0, count: requiredSize)
                highState = [Float](repeating: 0, count: requiredSize)
            }
        }
        let targetLow = targetLowPassHz
        let targetHigh = targetHighPassHz
        let parked = targetLow >= Self.openHz && targetHigh <= Self.offHz
            && currentLowPassHz >= Self.openHz - Self.settledHz
            && currentHighPassHz <= Self.offHz + Self.settledHz
        if parked { return }

        let invScale: Float = 1.0 / 32768.0
        var offset = 0
        var remaining = frames
        while remaining > 0 {
            let subBlock = min(remaining, Self.glideFrames)
            currentLowPassHz = glide(currentLowPassHz, target: targetLow)
            currentHighPassHz = glide(currentHighPassHz, target: targetHigh)
            let lowOn = currentLowPassHz < Self.openHz - Self.settledHz
            let highOn = currentHighPassHz > Self.offHz + Self.settledHz
            if lowOn { updateLowCoefficients() }
            if highOn { updateHighCoefficients() }

            for frame in offset..<(offset + subBlock) {
                for channel in 0..<channels {
                    var sample: Float
                    if let floatData = buffer.floatChannelData {
                        sample = floatData[channel][frame]
                    } else if let int16Data = buffer.int16ChannelData {
                        sample = Float(int16Data[channel][frame]) * invScale
                    } else {
                        return
                    }
                    if lowOn { sample = lowPass(channel: channel, input: sample) }
                    if highOn { sample = highPass(channel: channel, input: sample) }
                    if let floatData = buffer.floatChannelData {
                        // Headroom kept: float is never clamped here.
                        floatData[channel][frame] = sample
                    } else if let int16Data = buffer.int16ChannelData {
                        let scaled = Int((sample * 32768).rounded())
                        int16Data[channel][frame] =
                            Int16(min(max(scaled, -32768), 32767))
                    }
                }
            }
            offset += subBlock
            remaining -= subBlock
        }
        applyToEQ_locked()
    }

    // MARK: Filter math (exact)

    private func glide(_ current: Float, target: Float) -> Float {
        let from = log(max(current, Self.minHz))
        let to = log(max(target, Self.minHz))
        return exp(from + (to - from) * Self.glideRate)
    }

    private func usableCutoff(_ hz: Float) -> Float {
        min(max(hz, Self.minHz), Float(sampleRate) * Self.maxCutoffFraction)
    }

    private func updateLowCoefficients() {
        if sampleRate <= 0 { return }
        let g = Float(tan(Double.pi * Double(usableCutoff(currentLowPassHz))
            / Double(sampleRate)))
        for stage in 0..<Self.stages {
            let k = 1 / Self.butterworthQ[stage]
            let a1 = 1 / (1 + g * (g + k))
            lowA1[stage] = a1
            lowA2[stage] = g * a1
            lowA3[stage] = g * (g * a1)
        }
    }

    private func updateHighCoefficients() {
        if sampleRate <= 0 { return }
        let g = Float(tan(Double.pi * Double(usableCutoff(currentHighPassHz))
            / Double(sampleRate)))
        for stage in 0..<Self.stages {
            let k = 1 / Self.butterworthQ[stage]
            let a1 = 1 / (1 + g * (g + k))
            highA1[stage] = a1
            highA2[stage] = g * a1
            highA3[stage] = g * (g * a1)
            highK[stage] = k
        }
    }

    private func lowPass(channel: Int, input: Float) -> Float {
        var value = input
        for stage in 0..<Self.stages {
            let i = (channel * Self.stages + stage) * 2
            let ic1 = lowState[i]
            let ic2 = lowState[i + 1]
            let v3 = value - ic2
            let v1 = lowA1[stage] * ic1 + lowA2[stage] * v3
            let v2 = ic2 + lowA2[stage] * ic1 + lowA3[stage] * v3
            lowState[i] = 2 * v1 - ic1
            lowState[i + 1] = 2 * v2 - ic2
            value = v2
        }
        return value
    }

    private func highPass(channel: Int, input: Float) -> Float {
        var value = input
        for stage in 0..<Self.stages {
            let i = (channel * Self.stages + stage) * 2
            let ic1 = highState[i]
            let ic2 = highState[i + 1]
            let v3 = value - ic2
            let v1 = highA1[stage] * ic1 + highA2[stage] * v3
            let v2 = ic2 + highA2[stage] * ic1 + highA3[stage] * v3
            highState[i] = 2 * v1 - ic1
            highState[i + 1] = 2 * v2 - ic2
            value -= highK[stage] * v1 + v2
        }
        return value
    }
}

/// The two filters a transition rides. An interface so the crossfade never
/// knows which player carries which track at the moment.
public protocol OTTransitionFilters: AnyObject {
    /// The track fading up.
    func incoming(lowPassHz: Float, highPassHz: Float)
    /// The track fading out.
    func outgoing(lowPassHz: Float, highPassHz: Float)
    /// Parks both. Called whenever a transition ends, however it ended.
    func open()
}

extension OTTransitionFilters {
    public func open() {
        incoming(lowPassHz: OTTransitionFilterProcessor.openHz,
                 highPassHz: OTTransitionFilterProcessor.offHz)
        outgoing(lowPassHz: OTTransitionFilterProcessor.openHz,
                 highPassHz: OTTransitionFilterProcessor.offHz)
    }
}

/// For callers with no audio sink to filter (e.g. streamed AVPlayer playback).
public final class OTNoTransitionFilters: OTTransitionFilters {
    public init() {}
    public func incoming(lowPassHz: Float, highPassHz: Float) {}
    public func outgoing(lowPassHz: Float, highPassHz: Float) {}
}
