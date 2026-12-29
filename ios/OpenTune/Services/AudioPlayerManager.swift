import Foundation
import AVFoundation
import MediaPlayer
import Combine
import SwiftUI
import UIKit
import UniformTypeIdentifiers

final class DirectStreamResourceLoader: NSObject, AVAssetResourceLoaderDelegate {
    private let remoteURL: URL
    private var knownContentLength: Int64
    private let isVideo: Bool
    private var tasks: [ObjectIdentifier: Task<Void, Never>] = [:]
    private let lock = NSLock()

    init(remoteURL: URL, contentLength: Int64, isVideo: Bool) {
        self.remoteURL = remoteURL
        self.knownContentLength = contentLength
        self.isVideo = isVideo
        super.init()
    }

    func cancelAll() {
        lock.lock()
        let active = Array(tasks.values)
        tasks.removeAll()
        lock.unlock()
        active.forEach { $0.cancel() }
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        if let infoReq = loadingRequest.contentInformationRequest {
            infoReq.contentType = isVideo ? UTType.mpeg4Movie.identifier : UTType.mpeg4Audio.identifier
            infoReq.isByteRangeAccessSupported = true
            if knownContentLength > 0 {
                infoReq.contentLength = knownContentLength
                if loadingRequest.dataRequest == nil {
                    loadingRequest.finishLoading()
                    return true
                }
            } else {
                // Probe 2 bytes with GET (never HEAD, since googlevideo returns 403 to HEAD)
                var req = URLRequest(url: remoteURL)
                req.setValue("bytes=0-1", forHTTPHeaderField: "Range")
                req.setValue("AppleCoreMedia/1.0.0.21F90 (iPhone; U; CPU OS 17_5_1 like Mac OS X; en_us)", forHTTPHeaderField: "User-Agent")
                if remoteURL.host?.contains("saavncdn") == true {
                    req.setValue("https://www.jiosaavn.com/", forHTTPHeaderField: "Referer")
                }
                let task = URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
                    guard let self else { return }
                    if let http = resp as? HTTPURLResponse,
                       let cr = http.value(forHTTPHeaderField: "Content-Range"),
                       let slashIdx = cr.lastIndex(of: "/"),
                       let total = Int64(cr[cr.index(after: slashIdx)...]) {
                        self.knownContentLength = total
                        infoReq.contentLength = total
                    }
                    if let dataReq = loadingRequest.dataRequest {
                        self.startDataRequest(loadingRequest: loadingRequest, dataReq: dataReq)
                    } else if let err {
                        loadingRequest.finishLoading(with: err)
                    } else {
                        loadingRequest.finishLoading()
                    }
                }
                task.resume()
                return true
            }
        }

        if let dataReq = loadingRequest.dataRequest {
            startDataRequest(loadingRequest: loadingRequest, dataReq: dataReq)
            return true
        }
        return false
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, didCancel loadingRequest: AVAssetResourceLoadingRequest) {
        let key = ObjectIdentifier(loadingRequest)
        lock.lock()
        let task = tasks.removeValue(forKey: key)
        lock.unlock()
        task?.cancel()
    }

    private func startDataRequest(loadingRequest: AVAssetResourceLoadingRequest, dataReq: AVAssetResourceLoadingDataRequest) {
        let start = dataReq.currentOffset > 0 ? dataReq.currentOffset : dataReq.requestedOffset
        let reqLen = Int64(dataReq.requestedLength)
        let targetEnd: Int64? = (!dataReq.requestsAllDataToEndOfResource && reqLen > 0) ? (start + reqLen - 1) : nil

        let key = ObjectIdentifier(loadingRequest)
        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                self.lock.lock()
                self.tasks.removeValue(forKey: key)
                self.lock.unlock()
            }
            do {
                var offset = start
                let chunkSize: Int64 = 1_048_576 // 1MB closed Range (googlevideo 403s open-ended ranges)
                while !Task.isCancelled {
                    if let targetEnd, offset > targetEnd { break }
                    if self.knownContentLength > 0, offset >= self.knownContentLength { break }

                    var chunkEnd = offset + chunkSize - 1
                    if let targetEnd { chunkEnd = min(chunkEnd, targetEnd) }
                    if self.knownContentLength > 0 { chunkEnd = min(chunkEnd, self.knownContentLength - 1) }

                    var req = URLRequest(url: self.remoteURL)
                    req.setValue("bytes=\(offset)-\(chunkEnd)", forHTTPHeaderField: "Range")
                    req.setValue("AppleCoreMedia/1.0.0.21F90 (iPhone; U; CPU OS 17_5_1 like Mac OS X; en_us)", forHTTPHeaderField: "User-Agent")
                    if self.remoteURL.host?.contains("saavncdn") == true {
                        req.setValue("https://www.jiosaavn.com/", forHTTPHeaderField: "Referer")
                    }

                    let (data, resp) = try await URLSession.shared.data(for: req)
                    if Task.isCancelled { return }
                    if let http = resp as? HTTPURLResponse {
                        if http.statusCode >= 400 {
                            loadingRequest.finishLoading(with: NSError(domain: "OpenTuneStream", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Stream HTTP \(http.statusCode)"]))
                            return
                        }
                        if self.knownContentLength <= 0,
                           let cr = http.value(forHTTPHeaderField: "Content-Range"),
                           let slash = cr.lastIndex(of: "/"),
                           let total = Int64(cr[cr.index(after: slash)...]) {
                            self.knownContentLength = total
                        }
                    }
                    if data.isEmpty { break }
                    dataReq.respond(with: data)
                    offset += Int64(data.count)
                }
                if !Task.isCancelled {
                    loadingRequest.finishLoading()
                }
            } catch is CancellationError {
                return
            } catch {
                loadingRequest.finishLoading(with: error)
            }
        }
        lock.lock()
        tasks[key] = task
        lock.unlock()
    }
}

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
    @Published var playbackError: String?
    @Published var currentViewCountText: String?
    @Published var animatedCoverURL: URL?

    let player = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: Any?
    private var itemStatusObservation: NSKeyValueObservation?
    private var activeResourceLoader: DirectStreamResourceLoader?
    private let loaderQueue = DispatchQueue(label: "com.opentune.resourceloader")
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
        playbackError = nil
        currentViewCountText = song.viewCount
        animatedCoverURL = nil
        if !isVideoMode && FileManager.default.fileExists(atPath: localURL.path) {
            playAsset(url: localURL, contentLength: 0, isLocalOrHLS: true, speed: settings.playbackSpeed, song: song)
        } else if isVideoMode {
            if let video = await OpenTuneAPI.shared.resolveVideoStream(for: song) {
                if let vc = video.viewCount, !vc.isEmpty {
                    currentViewCountText = vc
                }
                let isHLS = video.url.absoluteString.contains(".m3u8")
                playAsset(url: video.url, contentLength: video.contentLength, isLocalOrHLS: isHLS, speed: settings.playbackSpeed, song: song)
            } else if let stream = await OpenTuneAPI.shared.resolveAudioStream(for: song, quality: audioQuality) {
                isVideoMode = false
                if let vc = stream.viewCount, !vc.isEmpty {
                    currentViewCountText = vc
                }
                playbackError = "Video stream unavailable — playing audio"
                playAsset(url: stream.url, contentLength: stream.contentLength, isLocalOrHLS: false, speed: settings.playbackSpeed, song: song)
            } else {
                playbackError = "Video stream unavailable"
            }
        } else if let stream = await OpenTuneAPI.shared.resolveAudioStream(for: song, quality: audioQuality) {
            if let vc = stream.viewCount, !vc.isEmpty {
                currentViewCountText = vc
            }
            let useNativePlayer = !(stream.url.host?.contains("googlevideo.com") ?? false)
            playAsset(url: stream.url, contentLength: stream.contentLength, isLocalOrHLS: useNativePlayer, speed: settings.playbackSpeed, song: song)
        } else {
            playbackError = "Could not resolve audio stream"
        }
        isLoading = false

        if settings.coverAnim {
            Task {
                if let animURL = await OpenTuneAPI.shared.fetchAnimatedCoverURL(title: song.title, artist: song.artist),
                   self.currentSong?.id == song.id {
                    self.animatedCoverURL = animURL
                }
            }
        }

        isLoadingLyrics = true
        lyrics = await OpenTuneAPI.shared.fetchLyrics(for: song, provider: settings.lyricsProvider)
        isLoadingLyrics = false
    }

    private func playAsset(url: URL, contentLength: Int64, isLocalOrHLS: Bool, speed: Double, song: SongItem) {
        activeResourceLoader?.cancelAll()
        activeResourceLoader = nil

        let asset: AVURLAsset
        if isLocalOrHLS {
            asset = AVURLAsset(url: url)
        } else {
            let ext = isVideoMode ? "mp4" : "m4a"
            let customURL = URL(string: "opentune-stream://track/\(song.id).\(ext)")!
            let loader = DirectStreamResourceLoader(remoteURL: url, contentLength: contentLength, isVideo: isVideoMode)
            activeResourceLoader = loader
            asset = AVURLAsset(url: customURL)
            asset.resourceLoader.setDelegate(loader, queue: loaderQueue)
        }

        let item = AVPlayerItem(asset: asset)
        itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] playerItem, _ in
            guard let self else { return }
            if playerItem.status == .failed {
                let errMsg = playerItem.error?.localizedDescription ?? "Playback failed"
                Task { @MainActor in
                    guard self.currentSong?.id == song.id else { return }
                    if self.retryCountForTrack < 1, let fallback = await OpenTuneAPI.shared.resolveAudioStream(for: song, quality: .low, forceFallback: true) {
                        self.retryCountForTrack += 1
                        let useNativePlayer = !(fallback.url.host?.contains("googlevideo.com") ?? false)
                        self.playAsset(url: fallback.url, contentLength: fallback.contentLength, isLocalOrHLS: useNativePlayer, speed: speed, song: song)
                    } else {
                        self.playbackError = errMsg
                    }
                }
            } else if playerItem.status == .readyToPlay {
                Task { @MainActor in
                    self.playbackError = nil
                }
            }
        }
        player.automaticallyWaitsToMinimizeStalling = true
        player.replaceCurrentItem(with: item)
        player.play()
        if speed != 1.0 {
            player.rate = Float(speed)
        }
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

    func playNext(_ song: SongItem) {
        if queue.isEmpty {
            Task { await play(song: song) }
            return
        }
        queue.removeAll { $0.id == song.id }
        let insertIdx = min(queue.count, max(0, currentIndex + 1))
        queue.insert(song, at: insertIdx)
        persistQueueIfNeeded()
    }

    func addToQueue(_ song: SongItem) {
        if queue.isEmpty {
            Task { await play(song: song) }
            return
        }
        if !queue.contains(where: { $0.id == song.id }) {
            queue.append(song)
            persistQueueIfNeeded()
        }
    }

    func removeFromQueue(at offsets: IndexSet) {
        queue.remove(atOffsets: offsets)
        if let cur = currentSong, let idx = queue.firstIndex(where: { $0.id == cur.id }) {
            currentIndex = idx
        } else {
            currentIndex = min(currentIndex, max(-1, queue.count - 1))
        }
        persistQueueIfNeeded()
    }

    func moveInQueue(from source: IndexSet, to destination: Int) {
        queue.move(fromOffsets: source, toOffset: destination)
        if let cur = currentSong, let idx = queue.firstIndex(where: { $0.id == cur.id }) {
            currentIndex = idx
        }
        persistQueueIfNeeded()
    }

    func downloadPlaylist(_ songs: [SongItem]) {
        Task {
            for song in songs where !isDownloaded(song) {
                await downloadSong(song)
            }
        }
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
        guard let stream = await OpenTuneAPI.shared.resolveAudioStream(for: song, quality: .high) else { return }
        downloadingIds.insert(song.id)
        defer { downloadingIds.remove(song.id) }
        do {
            var fullData = Data()
            var offset: Int64 = 0
            var totalLen = stream.contentLength
            let chunkSize: Int64 = 1_048_576
            while true {
                if totalLen > 0 && offset >= totalLen { break }
                let end = totalLen > 0 ? min(totalLen - 1, offset + chunkSize - 1) : (offset + chunkSize - 1)
                var req = URLRequest(url: stream.url)
                req.setValue("bytes=\(offset)-\(end)", forHTTPHeaderField: "Range")
                req.setValue("AppleCoreMedia/1.0.0.21F90 (iPhone; U; CPU OS 17_5_1 like Mac OS X; en_us)", forHTTPHeaderField: "User-Agent")
                if stream.url.host?.contains("saavncdn") == true {
                    req.setValue("https://www.jiosaavn.com/", forHTTPHeaderField: "Referer")
                }
                let (chunk, resp) = try await URLSession.shared.data(for: req)
                if let http = resp as? HTTPURLResponse {
                    if http.statusCode >= 400 { throw NSError(domain: "Download", code: http.statusCode) }
                    if totalLen <= 0,
                       let cr = http.value(forHTTPHeaderField: "Content-Range"),
                       let slash = cr.lastIndex(of: "/"),
                       let parsed = Int64(cr[cr.index(after: slash)...]) {
                        totalLen = parsed
                    }
                }
                if chunk.isEmpty { break }
                fullData.append(chunk)
                offset += Int64(chunk.count)
            }
            let dest = downloadedFileURL(for: song.id)
            try? FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fullData.write(to: dest, options: .atomic)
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
        if let existingIdx = playlists.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            let existingIds = Set(playlists[existingIdx].songs.map(\.id))
            let newSongs = songs.filter { !existingIds.contains($0.id) }
            if !newSongs.isEmpty {
                playlists[existingIdx].songs.append(contentsOf: newSongs)
                save(playlists, key: playlistsKey)
            }
            return
        }
        playlists.insert(UserPlaylist(id: UUID().uuidString, name: trimmed, songs: songs, createdAt: Date()), at: 0)
        save(playlists, key: playlistsKey)
    }

    func deletePlaylist(id: String) {
        playlists.removeAll { $0.id == id }
        save(playlists, key: playlistsKey)
    }

    func removeSong(_ song: SongItem, fromPlaylist id: String) {
        guard let idx = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[idx].songs.removeAll { $0.id == song.id }
        save(playlists, key: playlistsKey)
    }

    func clearQueue() {
        if let cur = currentSong {
            queue = [cur]
            currentIndex = 0
        } else {
            queue = []
            currentIndex = -1
        }
        persistQueueIfNeeded()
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
