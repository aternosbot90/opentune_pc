import Foundation

final class OpenTuneAPI {
    static let shared = OpenTuneAPI()
    private let baseURL = "https://opentunepc-web.vercel.app"
    private let session: URLSession

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: cfg)
    }

    func search(query: String, type: SearchFilterType = .song, gl: String = "IN", hl: String = "en") async throws -> [SongItem] {
        var comps = URLComponents(string: "\(baseURL)/api/search")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: type.apiParam),
            URLQueryItem(name: "gl", value: gl),
            URLQueryItem(name: "hl", value: hl)
        ]
        let (data, _) = try await session.data(from: comps.url!)
        return parseSongs(from: data)
    }

    func fetchHomeSections(gl: String = "IN", hl: String = "en") async -> [HomeSection] {
        async let quickPicks = (try? search(query: "trending hindi punjabi pop hits", type: .song, gl: gl, hl: hl)) ?? []
        async let globalHits = (try? search(query: "top global music hits 2026", type: .song, gl: gl, hl: hl)) ?? []
        async let chillMix = (try? search(query: "lofi chill acoustic vibes", type: .song, gl: gl, hl: hl)) ?? []

        let (q, g, c) = await (quickPicks, globalHits, chillMix)
        var sections: [HomeSection] = []
        if !q.isEmpty { sections.append(HomeSection(title: "Quick picks", items: q)) }
        if !g.isEmpty { sections.append(HomeSection(title: "Keep listening", items: g)) }
        if !c.isEmpty { sections.append(HomeSection(title: "Forgotten favorites", items: c)) }
        return sections
    }

    func fetchCharts(gl: String = "IN", hl: String = "en") async -> [HomeSection] {
        async let topSongs = (try? search(query: "top 50 songs chart", type: .song, gl: gl, hl: hl)) ?? []
        async let newReleases = (try? search(query: "new music releases 2026", type: .song, gl: gl, hl: hl)) ?? []
        async let topVideos = (try? search(query: "trending music videos", type: .video, gl: gl, hl: hl)) ?? []

        let (t, n, v) = await (topSongs, newReleases, topVideos)
        var out: [HomeSection] = []
        if !t.isEmpty { out.append(HomeSection(title: "Top Charts", items: t)) }
        if !n.isEmpty { out.append(HomeSection(title: "New Releases", items: n)) }
        if !v.isEmpty { out.append(HomeSection(title: "Trending Videos", items: v)) }
        return out
    }

    func fetchRadioQueue(videoId: String, gl: String = "IN", hl: String = "en") async -> [SongItem] {
        var comps = URLComponents(string: "\(baseURL)/api/search")!
        comps.queryItems = [
            URLQueryItem(name: "action", value: "radio"),
            URLQueryItem(name: "videoId", value: videoId),
            URLQueryItem(name: "gl", value: gl),
            URLQueryItem(name: "hl", value: hl)
        ]
        guard let url = comps.url,
              let (data, _) = try? await session.data(from: url) else {
            return []
        }
        return parseSongs(from: data)
    }

    func audioStreamURL(for song: SongItem, quality: AudioQualityOption) -> URL? {
        var comps = URLComponents(string: "\(baseURL)/api/audio")!
        comps.queryItems = [
            URLQueryItem(name: "id", value: song.id),
            URLQueryItem(name: "title", value: song.title),
            URLQueryItem(name: "artist", value: song.artist),
            URLQueryItem(name: "quality", value: quality.rawValue),
            URLQueryItem(name: "proxy", value: "1")
        ]
        return comps.url
    }

    func videoStreamURL(for song: SongItem) -> URL? {
        var comps = URLComponents(string: "\(baseURL)/api/audio")!
        comps.queryItems = [
            URLQueryItem(name: "id", value: song.id),
            URLQueryItem(name: "video", value: "1"),
            URLQueryItem(name: "videoProxy", value: "1")
        ]
        return comps.url
    }

    func fetchLyrics(for song: SongItem, provider: LyricsProviderOption = .auto) async -> LyricsResult {
        var comps = URLComponents(string: "\(baseURL)/api/lyrics")!
        comps.queryItems = [
            URLQueryItem(name: "title", value: song.title),
            URLQueryItem(name: "artist", value: song.artist),
            URLQueryItem(name: "videoId", value: song.id),
            URLQueryItem(name: "duration", value: String(Int(song.duration))),
            URLQueryItem(name: "provider", value: provider.apiParam)
        ]
        if let url = comps.url,
           let (data, _) = try? await session.data(from: url),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let prov = (json["provider"] as? String) ?? "OpenTune Lyrics"
            if let syncedStr = json["syncedLyrics"] as? String, !syncedStr.isEmpty {
                let parsed = parseLRC(syncedStr)
                if !parsed.isEmpty {
                    return LyricsResult(lines: parsed, plainText: syncedStr, provider: prov, isSynced: true)
                }
            }
            if let linesArr = json["lines"] as? [[String: Any]], !linesArr.isEmpty {
                let lines = linesArr.compactMap { item -> LyricLine? in
                    guard let text = item["text"] as? String ?? item["words"] as? String else { return nil }
                    let ms = (item["timeMs"] as? Int) ?? (item["startTimeMs"] as? Int) ?? Int(((item["time"] as? Double) ?? 0) * 1000)
                    return LyricLine(timeMs: ms, text: text)
                }
                if !lines.isEmpty {
                    return LyricsResult(lines: lines, plainText: lines.map(\.text).joined(separator: "\n"), provider: prov, isSynced: true)
                }
            }
            if let plain = json["plainLyrics"] as? String ?? json["lyrics"] as? String, !plain.isEmpty {
                let lines = plain.split(separator: "\n").map { LyricLine(timeMs: 0, text: String($0)) }
                return LyricsResult(lines: lines, plainText: plain, provider: prov, isSynced: false)
            }
        }

        // Direct LRCLIB fallback
        var lrcComps = URLComponents(string: "https://lrclib.net/api/get")!
        lrcComps.queryItems = [
            URLQueryItem(name: "track_name", value: song.title),
            URLQueryItem(name: "artist_name", value: song.artist)
        ]
        if let lrcURL = lrcComps.url,
           let (data, _) = try? await session.data(from: lrcURL),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let synced = json["syncedLyrics"] as? String, !synced.isEmpty {
                let parsed = parseLRC(synced)
                if !parsed.isEmpty {
                    return LyricsResult(lines: parsed, plainText: synced, provider: "LRCLIB", isSynced: true)
                }
            }
            if let plain = json["plainLyrics"] as? String, !plain.isEmpty {
                let lines = plain.split(separator: "\n").map { LyricLine(timeMs: 0, text: String($0)) }
                return LyricsResult(lines: lines, plainText: plain, provider: "LRCLIB", isSynced: false)
            }
        }

        return LyricsResult(lines: [], plainText: "No lyrics found for this track.", provider: "None", isSynced: false)
    }

    func fetchComments(videoId: String) async -> [CommentItem] {
        var comps = URLComponents(string: "\(baseURL)/api/comments")!
        comps.queryItems = [URLQueryItem(name: "videoId", value: videoId)]
        guard let url = comps.url,
              let (data, _) = try? await session.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["comments"] as? [[String: Any]] else {
            return []
        }
        return list.compactMap { c in
            guard let text = c["text"] as? String, !text.isEmpty else { return nil }
            return CommentItem(
                author: (c["author"] as? String) ?? "Listener",
                text: text,
                likes: (c["likes"] as? String) ?? "",
                time: (c["time"] as? String) ?? ""
            )
        }
    }

    func importYouTubePlaylist(urlOrId: String) async -> (name: String, songs: [SongItem])? {
        var comps = URLComponents(string: "\(baseURL)/api/playlists")!
        comps.queryItems = [URLQueryItem(name: "url", value: urlOrId)]
        guard let url = comps.url,
              let (data, _) = try? await session.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let name = (json["title"] as? String) ?? "Imported Playlist"
        let songs = parseSongs(from: data)
        return songs.isEmpty ? nil : (name, songs)
    }

    func signInAccount(handle: String? = nil, cookie: String? = nil) async -> (ok: Bool, name: String, handle: String, error: String?) {
        guard let url = URL(string: "\(baseURL)/api/account") else {
            return (false, "", "", "Invalid URL")
        }
        var payload: [String: Any] = [:]
        if let cookie, !cookie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["cookie"] = cookie.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let handle, !handle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["handle"] = handle.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            return (false, "", "", "Enter a @handle or cookie")
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        guard let (data, _) = try? await session.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return (false, "", "", "Network error contacting account server")
        }
        let ok = (json["ok"] as? Bool) ?? false
        if ok {
            let name = (json["name"] as? String) ?? ""
            let h = (json["handle"] as? String) ?? ""
            return (true, name, h, nil)
        }
        return (false, "", "", (json["error"] as? String) ?? "Sign in failed")
    }

    func syncYouTubePlaylists(cookie: String) async -> [(name: String, songs: [SongItem])] {
        guard let url = URL(string: "\(baseURL)/api/playlists"),
              !cookie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["cookie": cookie])
        guard let (data, _) = try? await session.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let pls = json["playlists"] as? [[String: Any]] else {
            return []
        }
        return pls.compactMap { pl in
            let title = (pl["title"] as? String) ?? (pl["name"] as? String) ?? "YouTube Playlist"
            let rawTracks = (pl["tracks"] as? [[String: Any]]) ?? (pl["songs"] as? [[String: Any]]) ?? []
            let songs: [SongItem] = rawTracks.compactMap { dict in
                guard let id = dict["id"] as? String ?? dict["videoId"] as? String,
                      let t = dict["title"] as? String else { return nil }
                return SongItem(
                    id: id,
                    title: t,
                    artist: (dict["artist"] as? String) ?? "YouTube Music",
                    album: nil,
                    duration: 0,
                    durationText: nil,
                    thumbnailURL: dict["thumbnail"] as? String,
                    viewCount: nil
                )
            }
            return (title, songs)
        }
    }

    func toHinglish(_ text: String) -> String {
        let cf = NSMutableString(string: text) as CFMutableString
        CFStringTransform(cf, nil, kCFStringTransformToLatin, false)
        CFStringTransform(cf, nil, kCFStringTransformStripDiacritics, false)
        return cf as String
    }

    private func parseSongs(from data: Data) -> [SongItem] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        let rawList = (json["results"] as? [[String: Any]])
            ?? (json["items"] as? [[String: Any]])
            ?? (json["radio"] as? [[String: Any]])
            ?? (json["tracks"] as? [[String: Any]])
            ?? (json["songs"] as? [[String: Any]])
            ?? []

        return rawList.compactMap { dict in
            guard let id = dict["id"] as? String ?? dict["videoId"] as? String,
                  !id.isEmpty,
                  let title = dict["title"] as? String,
                  !title.isEmpty else { return nil }
            let artist = (dict["artist"] as? String) ?? (dict["subtitle"] as? String) ?? "Unknown Artist"
            let duration = (dict["duration"] as? Double) ?? Double((dict["duration"] as? Int) ?? 0)
            let durationText = dict["durationText"] as? String
            let thumb = (dict["thumbnail"] as? String) ?? (dict["artwork"] as? String)
            let views = dict["views"] as? String
            let explicit = (dict["isExplicit"] as? Bool) ?? false
            return SongItem(
                id: id,
                title: title,
                artist: artist,
                album: dict["album"] as? String,
                duration: duration,
                durationText: durationText,
                thumbnailURL: thumb,
                viewCount: views,
                isExplicit: explicit
            )
        }
    }

    private func parseLRC(_ lrc: String) -> [LyricLine] {
        let pattern = #"\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\](.*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var result: [LyricLine] = []
        for rawLine in lrc.components(separatedBy: .newlines) {
            let nsRange = NSRange(rawLine.startIndex..., in: rawLine)
            if let match = regex.firstMatch(in: rawLine, range: nsRange),
               let minR = Range(match.range(at: 1), in: rawLine),
               let secR = Range(match.range(at: 2), in: rawLine),
               let txtR = Range(match.range(at: 4), in: rawLine) {
                let mins = Int(rawLine[minR]) ?? 0
                let secs = Int(rawLine[secR]) ?? 0
                var msPart = 0
                if let msR = Range(match.range(at: 3), in: rawLine) {
                    let s = String(rawLine[msR])
                    msPart = s.count == 2 ? (Int(s) ?? 0) * 10 : (Int(s) ?? 0)
                }
                let text = String(rawLine[txtR]).trimmingCharacters(in: .whitespaces)
                if !text.isEmpty {
                    result.append(LyricLine(timeMs: mins * 60_000 + secs * 1000 + msPart, text: text))
                }
            }
        }
        return result.sorted { $0.timeMs < $1.timeMs }
    }
}
