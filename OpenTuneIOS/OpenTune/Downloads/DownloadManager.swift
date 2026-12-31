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
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        // Guard against corrupt/empty/HTML/M3U8 files from older downloaders
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if size < 16_384 {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        if let fh = try? FileHandle(forReadingFrom: url) {
            let head = (try? fh.read(upToCount: 32)) ?? Data()
            try? fh.close()
            if let str = String(data: head, encoding: .utf8),
               str.hasPrefix("#EXTM3U") || str.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<") {
                try? FileManager.default.removeItem(at: url)
                return nil
            }
        }
        return url
    }

    func download(_ song: SongItem) async {
        guard localFileURL(for: song.id) == nil, downloading[song.id] == nil else { return }
        downloading[song.id] = 0
        do {
            let stream = try await InnerTube.shared.downloadableAudioStream(videoId: song.id)
            guard stream.mimeType != "application/x-mpegURL", !stream.url.absoluteString.contains(".m3u8") else {
                downloading[song.id] = nil
                return
            }
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("\(song.id)_\(UUID().uuidString).m4a")
            FileManager.default.createFile(atPath: tmp.path, contents: nil)
            let fh = try FileHandle(forWritingTo: tmp)
            defer { try? fh.close() }

            let total = stream.contentLength
            let chunkSize: Int64 = 524_288
            var offset: Int64 = 0

            if total > 0 {
                while offset < total {
                    let end = min(total - 1, offset + chunkSize - 1)
                    var req = URLRequest(url: stream.url)
                    req.timeoutInterval = 20
                    if !stream.userAgent.isEmpty {
                        req.setValue(stream.userAgent, forHTTPHeaderField: "User-Agent")
                    }
                    req.setValue("bytes=\(offset)-\(end)", forHTTPHeaderField: "Range")
                    let (data, resp) = try await URLSession.shared.data(for: req)
                    guard let http = resp as? HTTPURLResponse,
                          http.statusCode == 200 || http.statusCode == 206,
                          !data.isEmpty else {
                        throw URLError(.cannotOpenFile)
                    }
                    try fh.write(contentsOf: data)
                    offset += Int64(data.count)
                    downloading[song.id] = min(1.0, Double(offset) / Double(total))
                }
            } else {
                var req = URLRequest(url: stream.url)
                req.timeoutInterval = 30
                if !stream.userAgent.isEmpty {
                    req.setValue(stream.userAgent, forHTTPHeaderField: "User-Agent")
                }
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard let http = resp as? HTTPURLResponse,
                      http.statusCode == 200 || http.statusCode == 206,
                      data.count > 16_384 else {
                    throw URLError(.cannotOpenFile)
                }
                try fh.write(contentsOf: data)
                downloading[song.id] = 1.0
            }

            try fh.close()
            let dest = downloadsDirectory.appendingPathComponent("\(song.id).m4a")
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: tmp, to: dest)
            downloading[song.id] = nil
            refresh()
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
