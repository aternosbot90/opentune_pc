import Foundation
import Combine
import AVFoundation
import MediaPlayer
import SwiftData
import UIKit

// Mirrors playback/MusicService.kt + PlayerConnection.kt + queues/*.kt +
// SleepTimer.kt on AVPlayer. Background audio via AVAudioSession (.playback)
// + MPNowPlayingInfoCenter + MPRemoteCommandCenter (Android MediaSession).

enum RepeatMode: Int, CaseIterable { case off, all, one }

@MainActor
final class PlayerEngine: ObservableObject {
    static let shared = PlayerEngine()

    @Published var queue: [SongItem] = []
    @Published var currentIndex: Int = -1
    @Published var isPlaying = false
    @Published var isBuffering = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var shuffleEnabled = false
    @Published var repeatMode: RepeatMode = .off
    @Published var errorMessage: String?
    @Published var sleepTimerEnd: Date?
    @Published var playbackRate: Float = 1.0

    var currentSong: SongItem? {
        queue.indices.contains(currentIndex) ? queue[currentIndex] : nil
    }

    private var player = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var consecutiveErrors = 0
    private var loadGeneration = 0
    private var sleepTask: Task<Void, Never>?
    private var playStartDate: Date?
    private var accumulatedPlayMs: Int64 = 0
    var modelContext: ModelContext?

    private init() {
        configureAudioSession()
        configureRemoteCommands()
        player.automaticallyWaitsToMinimizeStalling = true
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                self.currentTime = time.seconds.isFinite ? time.seconds : 0
                if let d = self.player.currentItem?.duration.seconds, d.isFinite, d > 0 {
                    self.duration = d
                }
                self.isBuffering = self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate
                if Int(self.currentTime) % 3 == 0, self.currentTime > 0 {
                    UserDefaults.standard.set(self.currentTime, forKey: "persistQueuePosition")
                }
            }
        }
    }

    private func configureAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { errorMessage = error.localizedDescription }
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: type) == .ended,
                  let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
                  AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
            else { return }
            Task { @MainActor in self?.play() }
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }; return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }; return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }; return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in await self?.next() }; return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in await self?.previous() }; return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: e.positionTime) }
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [10]
        center.skipBackwardCommand.preferredIntervals = [10]
        center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.seek(to: (self?.currentTime ?? 0) + 10) }; return .success
        }
        center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.seek(to: max(0, (self?.currentTime ?? 0) - 10)) }; return .success
        }
    }

    // MARK: Queue control (queues/ListQueue.kt, YouTubeQueue.kt, radio)

    func play(songs: [SongItem], startIndex: Int = 0, shuffle: Bool = false) async {
        queue = songs
        shuffleEnabled = shuffle || Prefs.bool(PrefKey.permanentShuffle)
        if shuffleEnabled && songs.count > 1 {
            let first = songs[startIndex]
            var rest = songs; rest.remove(at: startIndex); rest.shuffle()
            queue = [first] + rest
            currentIndex = 0
        } else {
            currentIndex = min(max(startIndex, 0), max(songs.count - 1, 0))
        }
        await loadCurrent(autoplay: true)
        persistQueue()
    }

    func playRadio(from song: SongItem) async {
        await play(songs: [song])
        if let related = try? await InnerTube.shared.next(videoId: song.id, playlistId: "RDAMVM\(song.id)") {
            let extra = related.filter { $0.id != song.id }
            if Prefs.bool(PrefKey.autoLoadMore, true) { queue.append(contentsOf: extra) }
        }
    }

    func addToQueue(_ song: SongItem) {
        queue.append(song); persistQueue()
    }

    func playNext(_ song: SongItem) {
        queue.insert(song, at: min(currentIndex + 1, queue.count)); persistQueue()
    }

    func removeFromQueue(at index: Int) {
        guard queue.indices.contains(index), index != currentIndex else { return }
        queue.remove(at: index)
        if index < currentIndex { currentIndex -= 1 }
        persistQueue()
    }

    func moveInQueue(from: Int, to: Int) {
        guard queue.indices.contains(from), queue.indices.contains(to), from != to else { return }
        let song = queue.remove(at: from)
        queue.insert(song, at: to)
        if currentIndex == from { currentIndex = to }
        persistQueue()
    }

    func clearQueue() {
        pause(); queue = []; currentIndex = -1
        player.replaceCurrentItem(with: nil)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        persistQueue()
    }

    // MARK: Transport

    func togglePlayPause() { isPlaying ? pause() : play() }

    func play() {
        guard currentSong != nil else { return }
        if player.currentItem == nil {
            Task { await loadCurrent(autoplay: true) }
            return
        }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        player.rate = playbackRate
        isPlaying = true
        playStartDate = .now
        updateNowPlaying()
    }

    func pause() {
        player.pause()
        isPlaying = false
        accumulatePlayTime()
        persistQueue()
        updateNowPlaying()
    }

    func seek(to seconds: TimeInterval) {
        player.seek(to: CMTime(seconds: max(0, seconds), preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = seconds
        UserDefaults.standard.set(seconds, forKey: "persistQueuePosition")
        updateNowPlaying()
    }

    func next(auto: Bool = false) async {
        accumulatePlayTime(record: true)
        if auto && repeatMode == .one {
            seek(to: 0); play(); return
        }
        var nextIndex = currentIndex + 1
        if nextIndex >= queue.count {
            if repeatMode == .all { nextIndex = 0 }
            else if auto, Prefs.bool(PrefKey.autoLoadMore, true), let song = currentSong,
                    let related = try? await InnerTube.shared.next(videoId: song.id) {
                let fresh = related.filter { r in !queue.contains { $0.id == r.id } }
                if !fresh.isEmpty {
                    queue.append(contentsOf: fresh)
                    nextIndex = currentIndex + 1
                } else { pause(); return }
            } else { pause(); return }
        }
        currentIndex = nextIndex
        await loadCurrent(autoplay: true)
    }

    func previous() async {
        if currentTime > 3 { seek(to: 0); return }
        guard currentIndex > 0 else { seek(to: 0); return }
        accumulatePlayTime(record: true)
        currentIndex -= 1
        await loadCurrent(autoplay: true)
    }

    func setRate(_ rate: Float) {
        playbackRate = rate
        if isPlaying { player.rate = rate }
    }

    // MARK: Sleep timer (playback/SleepTimer.kt)

    func setSleepTimer(minutes: Int?) {
        sleepTask?.cancel()
        guard let minutes else { sleepTimerEnd = nil; return }
        sleepTimerEnd = Date().addingTimeInterval(TimeInterval(minutes * 60))
        sleepTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(minutes * 60))
            guard !Task.isCancelled else { return }
            self?.pause()
            self?.sleepTimerEnd = nil
        }
    }

    // MARK: Loading

    private func loadCurrent(autoplay: Bool, isRetry: Bool = false) async {
        guard let song = currentSong else { return }
        loadGeneration += 1
        let generation = loadGeneration
        // Immediately stop the previous track so it never keeps playing while
        // the next track's stream URL is resolving.
        player.pause()
        player.replaceCurrentItem(with: nil)
        isPlaying = false
        isBuffering = true
        errorMessage = nil
        currentTime = 0
        duration = TimeInterval(song.duration ?? 0)
        accumulatedPlayMs = 0
        do {
            let url: URL
            var userAgent: String?
            if let local = song.localFilePath, FileManager.default.fileExists(atPath: local) {
                url = URL(fileURLWithPath: local)
            } else if let downloaded = DownloadManager.shared.localFileURL(for: song.id) {
                url = downloaded
            } else if let stream = try? await InnerTube.shared.playerStream(videoId: song.id) {
                url = stream.url
                userAgent = stream.userAgent
                if Prefs.bool(PrefKey.audioNormalization), let db = stream.loudnessDb {
                    player.volume = Float(min(1.0, pow(10.0, -db / 20.0)))
                } else { player.volume = 1.0 }
            } else if let fallback = await JossRed.streamURL(videoId: song.id) {
                url = fallback
                player.volume = 1.0
            } else {
                throw InnerTubeError.noStream
            }
            guard generation == loadGeneration else { return }
            // googlevideo URLs are bound to the requesting client's
            // User-Agent; AVPlayer's default UA gets 403 and silently
            // never plays. Pass the stream client's UA on the asset.
            let asset: AVURLAsset
            if let userAgent, !userAgent.isEmpty, url.isFileURL == false {
                asset = AVURLAsset(url: url, options: [
                    AVURLAssetHTTPUserAgentKey: userAgent,
                    "AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": userAgent],
                ])
            } else {
                asset = AVURLAsset(url: url)
            }
            let item = AVPlayerItem(asset: asset)
            item.preferredForwardBufferDuration = 10
            if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
            if let failObserver { NotificationCenter.default.removeObserver(failObserver) }
            endObserver = NotificationCenter.default.addObserver(
                forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in await self?.next(auto: true) }
            }
            failObserver = NotificationCenter.default.addObserver(
                forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main
            ) { [weak self] note in
                let err = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
                Task { @MainActor in
                    await self?.handleItemFailure(generation: generation, isRetry: isRetry, error: err)
                }
            }
            statusObservation?.invalidate()
            statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
                if item.status == .failed {
                    let err = item.error
                    Task { @MainActor in
                        await self?.handleItemFailure(generation: generation, isRetry: isRetry, error: err)
                    }
                } else if item.status == .readyToPlay {
                    Task { @MainActor in
                        guard let self, generation == self.loadGeneration else { return }
                        self.consecutiveErrors = 0
                        self.isBuffering = false
                    }
                }
            }
            player.replaceCurrentItem(with: item)
            if autoplay { play() }
            updateNowPlaying()
            if let modelContext { LibraryStore.upsert(song: song, context: modelContext) }
            ScrobbleManager.shared.nowPlaying(song)
        } catch {
            await handleItemFailure(generation: generation, isRetry: isRetry, error: error)
        }
        if generation == loadGeneration { isBuffering = false }
    }

    /// Item/stream failure: re-resolve once (expired/403 URL), then surface
    /// the error and auto-skip — capped like Android MAX_CONSECUTIVE_ERR=5
    /// so a broken queue does not skip every song instantly.
    private func handleItemFailure(generation: Int, isRetry: Bool, error: Error?) async {
        guard generation == loadGeneration, currentSong != nil else { return }
        if !isRetry, currentSong?.localFilePath == nil {
            await loadCurrent(autoplay: true, isRetry: true)
            return
        }
        consecutiveErrors += 1
        isPlaying = false
        isBuffering = false
        errorMessage = (error as? LocalizedError)?.errorDescription
            ?? error?.localizedDescription ?? InnerTubeError.noStream.errorDescription
        if Prefs.bool(PrefKey.autoSkipNextOnError, true),
           consecutiveErrors < 5, currentIndex + 1 < queue.count {
            try? await Task.sleep(for: .seconds(1))
            await next()
        }
    }

    private func accumulatePlayTime(record: Bool = false) {
        if let start = playStartDate {
            accumulatedPlayMs += Int64(Date().timeIntervalSince(start) * 1000)
            playStartDate = isPlaying ? .now : nil
        }
        if record, accumulatedPlayMs > 0, let song = currentSong, let modelContext,
           !Prefs.bool(PrefKey.pauseListenHistory) {
            LibraryStore.recordPlay(song: song, playTimeMs: accumulatedPlayMs, context: modelContext)
            ScrobbleManager.shared.scrobble(song, playTimeMs: accumulatedPlayMs)
            accumulatedPlayMs = 0
        }
    }

    private func updateNowPlaying() {
        guard let song = currentSong else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artistNames,
            MPMediaItemPropertyAlbumTitle: song.album?.name ?? "",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? playbackRate : 0,
        ]
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        if let thumb = song.thumbnailURL {
            Task {
                if let (data, _) = try? await URLSession.shared.data(from: thumb),
                   let image = UIImage(data: data) {
                    info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
                    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
                }
            }
        }
    }

    // MARK: Persistent queue (models/PersistQueue.kt)

    private func persistQueue() {
        guard Prefs.bool(PrefKey.persistentQueue, true) else { return }
        if let data = try? JSONEncoder().encode(queue) {
            UserDefaults.standard.set(data, forKey: "persistQueue")
            UserDefaults.standard.set(currentIndex, forKey: "persistQueueIndex")
            UserDefaults.standard.set(currentTime, forKey: "persistQueuePosition")
        }
    }

    func restoreQueue() {
        guard Prefs.bool(PrefKey.persistentQueue, true),
              let data = UserDefaults.standard.data(forKey: "persistQueue"),
              let songs = try? JSONDecoder().decode([SongItem].self, from: data),
              !songs.isEmpty else { return }
        queue = songs
        currentIndex = max(0, min(UserDefaults.standard.integer(forKey: "persistQueueIndex"), songs.count - 1))
        let savedPos = UserDefaults.standard.double(forKey: "persistQueuePosition")
        duration = TimeInterval(currentSong?.duration ?? 0)
        currentTime = savedPos
        Task {
            await loadCurrent(autoplay: false)
            if savedPos > 1 {
                seek(to: savedPos)
            }
        }
    }
}
