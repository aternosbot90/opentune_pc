import Foundation
import AVFoundation
import MediaPlayer
import Combine
import SwiftUI
import UIKit

@MainActor
final class AudioPlayerManager: ObservableObject {
    static let shared = AudioPlayerManager()

    @Published var currentSong: SongItem?
    @Published var queue: [SongItem] = []
    @Published var currentIndex: Int = -1
    @Published var isPlaying: Bool = false
    @Published var isLoading: Bool = false
    @Published var isVideoMode: Bool = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var shuffleEnabled: Bool = false
    @Published var repeatMode: RepeatMode = .off

    @Published var likedSongs: [SongItem] = []
    @Published var historySongs: [SongItem] = []
    @Published var downloadedSongs: [SongItem] = []
    @Published var downloadingIds: Set<String> = []
    @Published var playlists: [UserPlaylist] = []
    @Published var playCounts: [String: Int] = [:]

    @Published var lyrics: LyricsResult?
    @Published var isLoadingLyrics: Bool = false
    @Published var aiExplanation: String?
    @Published var showAiOverlay: Bool = false
    @Published var dynamicAccentColor: Color?
    @Published var sleepTimerMinutesRemaining: Int = 0

    let player = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: Any?
    private var itemStatusObservation: NSKeyValueObservation?
    private var retryCountForTrack: Int = 0
    private var aiDismissTask: Task<Void, Never>?
    private var sleepTimerTask: Task<Void, Never>?

    private let likesKey = "opentune_liked_v1"
    private let historyKey = "opentune_history_v1"
    private let downloadsKey = "opentune_downloads_v1"
    private let playlistsKey = "opentune_playlists_v1"
    private let queueKey = "opentune_queue_v1"
    private let queueIdxKey = "opentune_queue_idx_v1"
    private let playCountsKey = "opentune_play_counts_v1"

    var audioQuality: AudioQualityOption = .auto

    private init() {
        configureAudioSession()
        configureRemoteCommands()
        loadPersistedState()
        attachObservers()
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            print("[OpenTune] AVAudioSession setup error: \(error)")
        }
    }

    private func attachObservers() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self else { return }
            let sec = CMTimeGetSeconds(time)
            if sec.isFinite { self.currentTime = sec }
            if let itemDur = self.player.currentItem?.duration {
                let d = CMTimeGetSeconds(itemDur)
                if d.isFinite && d > 0 { self.duration = d }
            }
            self.isPlaying = self.player.timeControlStatus == .playing
            self.updateNowPlayingElapsed()
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.handleTrackFinished()
            }
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in await self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in await self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: posEvent.positionTime) }
            return .success
        }
    }

    func play(song: SongItem, queue newQueue: [SongItem]? = nil) async {
        configureAudioSession()
        if let newQueue, !newQueue.isEmpty {
            self.queue = newQueue
            self.currentIndex = newQueue.firstIndex(where: { $0.id == song.id }) ?? 0
        } else if let existingIdx = queue.firstIndex(where: { $0.id == song.id }) {
            self.currentIndex = existingIdx
        } else {
            self.queue = [song]
            self.currentIndex = 0
        }
        persistQueueIfNeeded()
        await startCurrentTrack(song)

        if queue.count <= 2 {
            Task {
                let s = SettingsStore.shared
                let radio = await OpenTuneAPI.shared.fetchRadioQueue(videoId: song.id, gl: s.contentCountry, hl: s.contentLang)
                let existingIds = Set(self.queue.map(\.id))
                let fresh = radio.filter { !existingIds.contains($0.id) }
                if !fresh.isEmpty {
                    self.queue.append(contentsOf: fresh)
                    self.persistQueueIfNeeded()
                }
            }
        }
    }

    private func startCurrentTrack(_ song: SongItem) async {
        let settings = SettingsStore.shared
        audioQuality = settings.audioQuality
        retryCountForTrack = 0
        isLoading = true
        currentSong = song
        currentTime = 0
        duration = max(song.duration, 1)
        aiExplanation = nil
        showAiOverlay = false
        recordHistory(song)
        updateNowPlayingMetadata(song)

        let localURL = downloadedFileURL(for: song.id)
        let streamURL: URL?
        if !isVideoMode && FileManager.default.fileExists(atPath: localURL.path) {
            streamURL = localURL
        } else if isVideoMode {
            streamURL = await OpenTuneAPI.shared.resolveVideoStreamURL(for: song)
        } else {
            streamURL = await OpenTuneAPI.shared.resolveAudioStreamURL(for: song, quality: audioQuality)
        }

        if let streamURL {
            playAsset(url: streamURL, speed: settings.playbackSpeed, song: song)
        }
        isLoading = false

        isLoadingLyrics = true
        lyrics = await OpenTuneAPI.shared.fetchLyrics(for: song, provider: settings.lyricsProvider)
        isLoadingLyrics = false
    }

    private func playAsset(url: URL, speed: Double, song: SongItem) {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let item = AVPlayerItem(asset: asset)
        itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] playerItem, _ in
            guard let self else { return }
            if playerItem.status == .failed {
                Task { @MainActor in
                    guard self.currentSong?.id == song.id, self.retryCountForTrack < 1 else { return }
                    self.retryCountForTrack += 1
                    if let fallback = await OpenTuneAPI.shared.resolveAudioStreamURL(for: song, quality: .low) {
                        self.playAsset(url: fallback, speed: speed, song: song)
                    }
                }
            }
        }
        player.automaticallyWaitsToMinimizeStalling = true
        player.replaceCurrentItem(with: item)
        player.play()
        player.rate = Float(speed)
        isPlaying = true
    }

    func applyPlaybackSpeed(_ speed: Double) {
        if isPlaying {
            player.rate = Float(speed)
        }
    }

    func toggleVideoMode() async {
        isVideoMode.toggle()
        guard let song = currentSong else { return }
        let savedTime = currentTime
        await startCurrentTrack(song)
        seek(to: savedTime)
    }

    func togglePlayPause() {
        if isPlaying { pause() } else { resume() }
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlayingElapsed()
    }

    func resume() {
        configureAudioSession()
        if player.currentItem == nil, let song = currentSong {
            Task { await startCurrentTrack(song) }
            return
        }
        player.play()
        player.rate = Float(SettingsStore.shared.playbackSpeed)
        isPlaying = true
        updateNowPlayingElapsed()
    }

    func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, duration > 0 ? duration : seconds))
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: CMTimeScale(NSEC_PER_SEC)))
        currentTime = clamped
        updateNowPlayingElapsed()
    }

    func seekBy(_ delta: Double) {
        seek(to: currentTime + delta)
    }

    func next() async {
        guard !queue.isEmpty else { return }
        if shuffleEnabled && queue.count > 1 {
            var nextIdx = Int.random(in: 0..<queue.count)
            if nextIdx == currentIndex { nextIdx = (currentIndex + 1) % queue.count }
            currentIndex = nextIdx
        } else if currentIndex + 1 < queue.count {
            currentIndex += 1
        } else if repeatMode == .all {
            currentIndex = 0
        } else {
            let lastId = currentSong?.id ?? queue.last?.id ?? ""
            let s = SettingsStore.shared
            let radio = await OpenTuneAPI.shared.fetchRadioQueue(videoId: lastId, gl: s.contentCountry, hl: s.contentLang)
            let existing = Set(queue.map(\.id))
            let fresh = radio.filter { !existing.contains($0.id) }
            if !fresh.isEmpty {
                queue.append(contentsOf: fresh)
                currentIndex += 1
            } else {
                return
            }
        }
        persistQueueIfNeeded()
        await startCurrentTrack(queue[currentIndex])
    }

    func previous() async {
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        guard !queue.isEmpty, currentIndex > 0 else {
            seek(to: 0)
            return
        }
        currentIndex -= 1
        persistQueueIfNeeded()
        await startCurrentTrack(queue[currentIndex])
    }

    private func handleTrackFinished() async {
        if repeatMode == .one, let song = currentSong {
            seek(to: 0)
            player.play()
            player.rate = Float(SettingsStore.shared.playbackSpeed)
            updateNowPlayingMetadata(song)
            return
        }
        await next()
    }

    func toggleLike(_ song: SongItem) {
        if let idx = likedSongs.firstIndex(where: { $0.id == song.id }) {
            likedSongs.remove(at: idx)
        } else {
            likedSongs.insert(song, at: 0)
        }
        save(likedSongs, key: likesKey)
    }

    func isLiked(_ song: SongItem) -> Bool {
        likedSongs.contains(where: { $0.id == song.id })
    }

    func isDownloaded(_ song: SongItem) -> Bool {
        FileManager.default.fileExists(atPath: downloadedFileURL(for: song.id).path)
    }

    func downloadSong(_ song: SongItem) async {
        guard !downloadingIds.contains(song.id), !isDownloaded(song) else { return }
        guard let url = await OpenTuneAPI.shared.resolveAudioStreamURL(for: song, quality: .high) else { return }
        downloadingIds.insert(song.id)
        defer { downloadingIds.remove(song.id) }
        do {
            let (tmpURL, _) = try await URLSession.shared.download(from: url)
            let dest = downloadedFileURL(for: song.id)
            try? FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.moveItem(at: tmpURL, to: dest)
            if !downloadedSongs.contains(where: { $0.id == song.id }) {
                downloadedSongs.insert(song, at: 0)
                save(downloadedSongs, key: downloadsKey)
            }
        } catch {
            print("[OpenTune] Download failed: \(error)")
        }
    }

    func deleteAllDownloads() {
        let dir = downloadedFileURL(for: "dummy").deletingLastPathComponent()
        try? FileManager.default.removeItem(at: dir)
        downloadedSongs = []
        save(downloadedSongs, key: downloadsKey)
    }

    func clearCache() {
        URLCache.shared.removeAllCachedResponses()
    }

    func createPlaylist(name: String, songs: [SongItem] = []) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        playlists.insert(UserPlaylist(id: UUID().uuidString, name: trimmed, songs: songs, createdAt: Date()), at: 0)
        save(playlists, key: playlistsKey)
    }

    func addSong(_ song: SongItem, toPlaylist id: String) {
        guard let idx = playlists.firstIndex(where: { $0.id == id }) else { return }
        if !playlists[idx].songs.contains(where: { $0.id == song.id }) {
            playlists[idx].songs.append(song)
            save(playlists, key: playlistsKey)
        }
    }

    func triggerAiExplain() {
        guard let song = currentSong else { return }
        aiDismissTask?.cancel()
        aiExplanation = "\"\(song.title)\" by \(song.artist) — Best part highlights the hook around \(song.displayDuration) with layered vocals and melodic bass."
        showAiOverlay = true
        aiDismissTask = Task {
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            if !Task.isCancelled {
                self.showAiOverlay = false
            }
        }
    }

    func setSleepTimer(minutes: Int) {
        sleepTimerTask?.cancel()
        sleepTimerMinutesRemaining = minutes
        guard minutes > 0 else { return }
        sleepTimerTask = Task {
            var remaining = minutes
            while remaining > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                if Task.isCancelled { return }
                remaining -= 1
                self.sleepTimerMinutesRemaining = remaining
            }
            if !Task.isCancelled {
                self.pause()
                self.sleepTimerMinutesRemaining = 0
            }
        }
    }

    private func downloadedFileURL(for id: String) -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("Downloads", isDirectory: true).appendingPathComponent("\(id).m4a")
    }

    private func recordHistory(_ song: SongItem) {
        guard !SettingsStore.shared.pauseHistory else { return }
        historySongs.removeAll { $0.id == song.id }
        historySongs.insert(song, at: 0)
        if historySongs.count > 150 { historySongs.removeLast(historySongs.count - 150) }
        save(historySongs, key: historyKey)

        playCounts[song.id, default: 0] += 1
        save(playCounts, key: playCountsKey)
    }

    private func persistQueueIfNeeded() {
        guard SettingsStore.shared.persistentQueue else { return }
        save(queue, key: queueKey)
        UserDefaults.standard.set(currentIndex, forKey: queueIdxKey)
    }

    private func updateNowPlayingMetadata(_ song: SongItem) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyAlbumTitle: song.album ?? "OpenTune",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? SettingsStore.shared.playbackSpeed : 0.0
        ]
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info

        if let thumbURL = song.highResThumbnailURL {
            Task {
                if let (data, _) = try? await URLSession.shared.data(from: thumbURL),
                   let image = UIImage(data: data) {
                    if let dom = ThemeResolver.extractDominantColor(from: image) {
                        self.dynamicAccentColor = dom
                    }
                    let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
                    info[MPMediaItemPropertyArtwork] = artwork
                    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
                }
            }
        }
    }

    private func updateNowPlayingElapsed() {
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPMediaItemPropertyPlaybackDuration] = duration
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? SettingsStore.shared.playbackSpeed : 0.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func loadPersistedState() {
        if let d = UserDefaults.standard.data(forKey: likesKey),
           let v = try? JSONDecoder().decode([SongItem].self, from: d) { likedSongs = v }
        if let d = UserDefaults.standard.data(forKey: historyKey),
           let v = try? JSONDecoder().decode([SongItem].self, from: d) { historySongs = v }
        if let d = UserDefaults.standard.data(forKey: downloadsKey),
           let v = try? JSONDecoder().decode([SongItem].self, from: d) { downloadedSongs = v }
        if let d = UserDefaults.standard.data(forKey: playlistsKey),
           let v = try? JSONDecoder().decode([UserPlaylist].self, from: d) { playlists = v }
        if let d = UserDefaults.standard.data(forKey: playCountsKey),
           let v = try? JSONDecoder().decode([String: Int].self, from: d) { playCounts = v }
        if SettingsStore.shared.persistentQueue,
           let d = UserDefaults.standard.data(forKey: queueKey),
           let q = try? JSONDecoder().decode([SongItem].self, from: d), !q.isEmpty {
            queue = q
            let idx = UserDefaults.standard.integer(forKey: queueIdxKey)
            if idx >= 0 && idx < q.count {
                currentIndex = idx
                currentSong = q[idx]
            }
        }
    }
}
