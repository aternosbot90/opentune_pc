import Foundation
import Combine
import CryptoKit
import AVFoundation
#if canImport(ShazamKit)
import ShazamKit
#endif

// Ports of the dependency modules from opentune_app_0_5z6q.zip:
// :kugou, :simpmusic, :betterlyrics, :lastfm, :spotify, :canvas,
// :shazamkit, :kizzy (Discord RPC), :jossredconnect.

// MARK: - KuGou lyrics (:kugou KuGou.kt)

struct KuGouProvider: LyricsProvider {
    let name = "KuGou"
    func lyrics(for song: SongItem) async throws -> String? {
        let keyword = "\(song.artists.first?.name ?? "") - \(song.title)"
        var search = URLComponents(string: "https://lyrics.kugou.com/search")!
        search.queryItems = [
            .init(name: "ver", value: "1"), .init(name: "man", value: "yes"),
            .init(name: "client", value: "mobi"),
            .init(name: "keyword", value: keyword),
            .init(name: "duration", value: String((song.duration ?? 0) * 1000)),
            .init(name: "hash", value: ""),
        ]
        let (data, _) = try await URLSession.shared.data(from: search.url!)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? JSON,
              let candidate = (json["candidates"] as? [Any])?.first as? JSON,
              let id = candidate["id"].map({ "\($0)" }),
              let accessKey = JSONWalk.str(candidate["accesskey"]) else { return nil }
        var download = URLComponents(string: "https://lyrics.kugou.com/download")!
        download.queryItems = [
            .init(name: "ver", value: "1"), .init(name: "client", value: "pc"),
            .init(name: "id", value: id), .init(name: "accesskey", value: accessKey),
            .init(name: "fmt", value: "lrc"), .init(name: "charset", value: "utf8"),
        ]
        let (dlData, _) = try await URLSession.shared.data(from: download.url!)
        guard let dl = try JSONSerialization.jsonObject(with: dlData) as? JSON,
              let content = JSONWalk.str(dl["content"]),
              let decoded = Data(base64Encoded: content) else { return nil }
        return String(data: decoded, encoding: .utf8)
    }
}

// MARK: - SimpMusic lyrics (:simpmusic SimpMusicLyrics.kt)

struct SimpMusicProvider: LyricsProvider {
    let name = "SimpMusic"
    func lyrics(for song: SongItem) async throws -> String? {
        var req = URLRequest(url: URL(string: "https://api-lyrics.simpmusic.org/v1/\(song.id)")!)
        req.setValue("SimpMusicLyrics/1.0", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? JSON,
              (json["success"] as? Bool) == true,
              let first = (json["data"] as? [Any])?.first as? JSON else { return nil }
        return JSONWalk.str(first["syncedLyrics"]) ?? JSONWalk.str(first["plainLyric"])
            ?? JSONWalk.str(first["plainLyrics"])
    }
}

// MARK: - BetterLyrics (:betterlyrics BetterLyrics.kt + TTMLParser.kt)

struct BetterLyricsProvider: LyricsProvider {
    let name = "BetterLyrics"
    func lyrics(for song: SongItem) async throws -> String? {
        var comps = URLComponents(string: "https://lyrics-api.boidu.dev/getLyrics")!
        comps.queryItems = [
            .init(name: "s", value: song.title),
            .init(name: "a", value: song.artists.first?.name ?? ""),
            .init(name: "d", value: song.duration.map(String.init)),
        ]
        let (data, resp) = try await URLSession.shared.data(from: comps.url!)
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? JSON else { return nil }
        if let ttml = JSONWalk.str(json["ttml"]) { return TTMLParser.toLRC(ttml) }
        return JSONWalk.str(json["lyrics"])
    }
}

enum TTMLParser {
    /// TTML <p begin="mm:ss.mmm">text</p> -> LRC lines.
    static func toLRC(_ ttml: String) -> String {
        let pattern = #"<p[^>]*begin="([^"]+)"[^>]*>(.*?)</p>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators])
        else { return ttml }
        let ns = ttml as NSString
        var out: [String] = []
        for match in regex.matches(in: ttml, range: NSRange(location: 0, length: ns.length)) {
            let begin = ns.substring(with: match.range(at: 1))
            var text = ns.substring(with: match.range(at: 2))
            text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            let parts = begin.split(separator: ":").compactMap { Double($0) }
            let seconds = parts.reduce(0) { $0 * 60 + $1 }
            out.append(String(format: "[%02d:%05.2f]%@",
                              Int(seconds) / 60,
                              seconds.truncatingRemainder(dividingBy: 60),
                              text.trimmingCharacters(in: .whitespaces)))
        }
        return out.joined(separator: "\n")
    }
}

// MARK: - Last.fm (:lastfm LastFM.kt)

enum LastFM {
    static var apiKey = ""      // set from Settings / build config, same as Android initialize()
    static var secret = ""
    static var sessionKey: String { Prefs.string("lastfmSession") }

    private static func sign(_ params: [String: String]) -> String {
        let joined = params.sorted { $0.key < $1.key }
            .map { $0.key + $0.value }.joined() + secret
        return Insecure.MD5.hash(data: Data(joined.utf8))
            .map { String(format: "%02x", $0) }.joined()
    }

    static func call(method: String, params: [String: String]) async throws -> JSON {
        var all = params
        all["method"] = method
        all["api_key"] = apiKey
        all["format"] = "json"
        if !sessionKey.isEmpty { all["sk"] = sessionKey }
        var signed = all
        signed.removeValue(forKey: "format")
        all["api_sig"] = sign(signed)
        var req = URLRequest(url: URL(string: "https://ws.audioscrobbler.com/2.0/")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = all.map {
            "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? $0.value)"
        }.joined(separator: "&").data(using: .utf8)
        let (data, _) = try await URLSession.shared.data(for: req)
        return (try JSONSerialization.jsonObject(with: data) as? JSON) ?? [:]
    }

    static func updateNowPlaying(_ song: SongItem) async {
        guard !apiKey.isEmpty, !sessionKey.isEmpty else { return }
        _ = try? await call(method: "track.updateNowPlaying", params: [
            "artist": song.artists.first?.name ?? "", "track": song.title,
            "album": song.album?.name ?? "",
            "duration": String(song.duration ?? 0),
        ])
    }

    static func scrobble(_ song: SongItem) async {
        guard !apiKey.isEmpty, !sessionKey.isEmpty else { return }
        _ = try? await call(method: "track.scrobble", params: [
            "artist": song.artists.first?.name ?? "", "track": song.title,
            "album": song.album?.name ?? "",
            "timestamp": String(Int(Date().timeIntervalSince1970)),
        ])
    }
}

// MARK: - Spotify (:spotify Spotify.kt / SpotifyAuth.kt, library import only)

struct SpotifyTrack: Codable, Identifiable {
    var id: String
    var name: String
    var artists: [String]
    var albumName: String?
    var durationMs: Int?
    var imageURL: URL?
    var searchQuery: String { "\(artists.first ?? "") \(name)" }
}

enum SpotifyAPI {
    static var accessToken: String { Prefs.string("spotifyAccessToken") }

    static func get(_ path: String) async throws -> JSON {
        var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/\(path)")!)
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
            throw InnerTubeError.http(http.statusCode)
        }
        return (try JSONSerialization.jsonObject(with: data) as? JSON) ?? [:]
    }

    static func savedTracks(limit: Int = 50) async throws -> [SpotifyTrack] {
        let json = try await get("me/tracks?limit=\(limit)")
        return parseTracks(JSONWalk.arr(json["items"]).compactMap { JSONWalk.dict(JSONWalk.dict($0)?["track"]) })
    }

    static func playlistTracks(id: String) async throws -> [SpotifyTrack] {
        let json = try await get("playlists/\(id)/tracks?limit=100")
        return parseTracks(JSONWalk.arr(json["items"]).compactMap { JSONWalk.dict(JSONWalk.dict($0)?["track"]) })
    }

    private static func parseTracks(_ tracks: [JSON]) -> [SpotifyTrack] {
        tracks.compactMap { track in
            guard let id = JSONWalk.str(track["id"]), let name = JSONWalk.str(track["name"])
            else { return nil }
            let artists = JSONWalk.arr(track["artists"])
                .compactMap { JSONWalk.str(JSONWalk.dict($0)?["name"]) }
            let album = JSONWalk.dict(track["album"])
            let image = JSONWalk.arr(album?["images"]).first
                .flatMap { JSONWalk.str(JSONWalk.dict($0)?["url"]) }
            return SpotifyTrack(id: id, name: name, artists: artists,
                                albumName: JSONWalk.str(album?["name"]),
                                durationMs: track["duration_ms"] as? Int,
                                imageURL: image.flatMap(URL.init(string:)))
        }
    }

    /// Resolve a Spotify track to a playable YouTube song (SpotifyPlaybackResolver.kt).
    static func resolveToYouTube(_ track: SpotifyTrack) async -> SongItem? {
        guard let sections = try? await InnerTube.shared.search(query: track.searchQuery, filter: .songs)
        else { return nil }
        for item in sections.flatMap(\.items) {
            if case .song(let song) = item { return song }
        }
        return nil
    }
}

// MARK: - Canvas artwork (:canvas providers)

enum CanvasArtwork {
    /// Apple Music animated artwork search (AppleMusicCanvasProvider equivalent,
    /// via the public iTunes Search API; motion artwork needs an Apple Music token).
    static func artworkURL(title: String, artist: String) async -> URL? {
        var comps = URLComponents(string: "https://itunes.apple.com/search")!
        comps.queryItems = [
            .init(name: "term", value: "\(artist) \(title)"),
            .init(name: "entity", value: "song"), .init(name: "limit", value: "1"),
        ]
        guard let (data, _) = try? await URLSession.shared.data(from: comps.url!),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? JSON,
              let first = (json["results"] as? [Any])?.first as? JSON,
              let art = JSONWalk.str(first["artworkUrl100"]) else { return nil }
        return URL(string: art.replacingOccurrences(of: "100x100", with: "1200x1200"))
    }
}

// MARK: - JossRed stream fallback (:jossredconnect JossRedClient.kt)

enum JossRed {
    static func streamURL(videoId: String) async -> URL? {
        let encoded = videoId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? videoId
        guard let url = URL(string: "https://jossred.josprox.com/yt/v2/stream/\(encoded)")
        else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 10
        guard let (_, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode)
        else { return nil }
        return url
    }
}

// MARK: - Discord RPC (:kizzy gateway) — user-token gateway presence

@MainActor
final class DiscordRPC: ObservableObject {
    static let shared = DiscordRPC()
    @Published var connected = false
    private var socket: URLSessionWebSocketTask?
    private var heartbeatTask: Task<Void, Never>?

    func connect(token: String) {
        guard !token.isEmpty else { return }
        let url = URL(string: "wss://gateway.discord.gg/?v=10&encoding=json")!
        socket = URLSession.shared.webSocketTask(with: url)
        socket?.resume()
        Task { await listen(token: token) }
    }

    func disconnect() {
        heartbeatTask?.cancel()
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        connected = false
    }

    private func send(_ payload: JSON) async {
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8) else { return }
        try? await socket?.send(.string(text))
    }

    private func listen(token: String) async {
        while let socket {
            guard let message = try? await socket.receive() else { break }
            guard case .string(let text) = message,
                  let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? JSON
            else { continue }
            switch json["op"] as? Int {
            case 10: // HELLO -> identify + heartbeat
                let interval = (JSONWalk.dict(json["d"])?["heartbeat_interval"] as? Int) ?? 41250
                await send(["op": 2, "d": [
                    "token": token,
                    "properties": ["os": "iOS", "browser": "OpenTune", "device": "OpenTune"] as JSON,
                    "presence": ["status": "online", "afk": false] as JSON,
                ] as JSON])
                heartbeatTask?.cancel()
                heartbeatTask = Task { [weak self] in
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .milliseconds(interval))
                        await self?.send(["op": 1, "d": NSNull()])
                    }
                }
            case 0:
                if JSONWalk.str(json["t"]) == "READY" { connected = true }
            default:
                break
            }
        }
        connected = false
    }

    func updatePresence(song: SongItem, isPlaying: Bool) async {
        guard connected else { return }
        await send(["op": 3, "d": [
            "since": NSNull(), "status": "online", "afk": false,
            "activities": [[
                "name": "OpenTune", "type": 2,
                "details": song.title, "state": song.artistNames,
            ] as JSON],
        ] as JSON])
    }
}

// MARK: - Music recognition (:shazamkit) — native iOS ShazamKit

#if canImport(ShazamKit)
@MainActor
final class MusicRecognizer: NSObject, ObservableObject, SHSessionDelegate {
    @Published var result: String?
    @Published var isListening = false
    private var session: SHSession?
    private var audioEngine = AVAudioEngine()

    func start() {
        session = SHSession()
        session?.delegate = self
        let input = audioEngine.inputNode
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 4096, format: input.outputFormat(forBus: 0)) {
            [weak self] buffer, time in
            self?.session?.matchStreamingBuffer(buffer, at: time)
        }
        try? AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement)
        try? AVAudioSession.sharedInstance().setActive(true)
        audioEngine.prepare()
        try? audioEngine.start()
        isListening = true
    }

    func stop() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        isListening = false
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    nonisolated func session(_ session: SHSession, didFind match: SHMatch) {
        let item = match.mediaItems.first
        Task { @MainActor in
            self.result = [item?.title, item?.artist].compactMap { $0 }.joined(separator: " — ")
            self.stop()
        }
    }

    nonisolated func session(_ session: SHSession, didNotFindMatchFor signature: SHSignature,
                             error: Error?) {
        Task { @MainActor in
            self.result = "No match found"
            self.stop()
        }
    }
}
#endif
