import Foundation
import Combine

// Mirrors playback/DownloadUtil.kt + ExoDownloadService.kt (URLSession instead of ExoPlayer cache).

@MainActor
final class DownloadManager: ObservableObject {
    static let shared = DownloadManager()
    @Published var downloading: [String: Double] = [:]   // songId -> progress
    @Published var downloadedIds: Set<String> = []

    private var tasks: [String: URLSessionDownloadTask] = [:]
    private lazy var session: URLSession = URLSession(
        configuration: .background(withIdentifier: "com.throttlekillz.opentune.downloads"),
        delegate: DownloadDelegate.shared, delegateQueue: nil)

    var downloadsDirectory: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private init() { refresh() }

    func refresh() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: downloadsDirectory, includingPropertiesForKeys: nil)) ?? []
        downloadedIds = Set(files.map { $0.deletingPathExtension().lastPathComponent })
    }

    func localFileURL(for songId: String) -> URL? {
        let url = downloadsDirectory.appendingPathComponent("\(songId).m4a")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func download(_ song: SongItem) async {
        guard localFileURL(for: song.id) == nil, downloading[song.id] == nil else { return }
        downloading[song.id] = 0
        do {
            let stream = try await InnerTube.shared.playerStream(videoId: song.id)
            var req = URLRequest(url: stream.url)
            if !stream.userAgent.isEmpty {
                req.setValue(stream.userAgent, forHTTPHeaderField: "User-Agent")
            }
            let task = session.downloadTask(with: req)
            task.taskDescription = song.id
            tasks[song.id] = task
            DownloadDelegate.shared.onFinish = { [weak self] id, location in
                Task { @MainActor in
                    guard let self else { return }
                    if let location {
                        let dest = self.downloadsDirectory.appendingPathComponent("\(id).m4a")
                        try? FileManager.default.removeItem(at: dest)
                        try? FileManager.default.moveItem(at: location, to: dest)
                    }
                    self.downloading[id] = nil
                    self.tasks[id] = nil
                    self.refresh()
                }
            }
            DownloadDelegate.shared.onProgress = { [weak self] id, fraction in
                Task { @MainActor in self?.downloading[id] = fraction }
            }
            task.resume()
        } catch {
            downloading[song.id] = nil
        }
    }

    func cancel(_ songId: String) {
        tasks[songId]?.cancel()
        tasks[songId] = nil
        downloading[songId] = nil
    }

    func delete(_ songId: String) {
        if let url = localFileURL(for: songId) { try? FileManager.default.removeItem(at: url) }
        refresh()
    }

    var totalSizeBytes: Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: downloadsDirectory, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }
}

final class DownloadDelegate: NSObject, URLSessionDownloadDelegate {
    static let shared = DownloadDelegate()
    var onFinish: ((String, URL?) -> Void)?
    var onProgress: ((String, Double) -> Void)?

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        // Move synchronously: the temp file is deleted when this returns.
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + ".m4a")
        try? FileManager.default.moveItem(at: location, to: tmp)
        onFinish?(downloadTask.taskDescription ?? "", tmp)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        onProgress?(downloadTask.taskDescription ?? "",
                    Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if error != nil { onFinish?(task.taskDescription ?? "", nil) }
    }
}

// Mirrors utils/ScrobbleManager.kt (Last.fm / ListenBrainz).
enum ScrobbleManager {
    static let shared = ScrobbleManagerImpl()
}
final class ScrobbleManagerImpl {
    func nowPlaying(_ song: SongItem) {
        if Prefs.bool(PrefKey.listenBrainzEnabled) { listenBrainz(song, playingNow: true) }
        // Last.fm requires the missing :lastfm module's API key/session flow — stub.
    }
    func scrobble(_ song: SongItem, playTimeMs: Int64) {
        guard playTimeMs > 30_000 else { return }
        if Prefs.bool(PrefKey.listenBrainzEnabled) { listenBrainz(song, playingNow: false) }
    }
    private func listenBrainz(_ song: SongItem, playingNow: Bool) {
        let token = Prefs.string(PrefKey.listenBrainzToken)
        guard !token.isEmpty else { return }
        var req = URLRequest(url: URL(string: "https://api.listenbrainz.org/1/submit-listens")!)
        req.httpMethod = "POST"
        req.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: JSON = [
            "listen_type": playingNow ? "playing_now" : "single",
            "payload": [[
                "listened_at": Int(Date().timeIntervalSince1970),
                "track_metadata": [
                    "artist_name": song.artists.first?.name ?? "",
                    "track_name": song.title,
                    "release_name": song.album?.name ?? "",
                ] as JSON,
            ] as JSON],
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        URLSession.shared.dataTask(with: req).resume()
    }
}
