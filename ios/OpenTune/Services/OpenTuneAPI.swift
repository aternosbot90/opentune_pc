import Foundation

final class OpenTuneAPI {
    static let shared = OpenTuneAPI()
    private let fallbackBaseURL = "https://opentunepc-web.vercel.app"
    private let session: URLSession
    private var streamCache: [String: (url: URL, contentLength: Int64, viewCount: String?, expireAt: Date)] = [:]

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: cfg)
    }

    // MARK: - Direct YouTube Music InnerTube Search (Zero External Server)

    func search(query: String, type: SearchFilterType = .song, gl: String = "IN", hl: String = "en") async throws -> [SongItem] {
        guard let url = URL(string: "https://music.youtube.com/youtubei/v1/search?prettyPrint=false") else { return [] }
        var body: [String: Any] = [
            "query": query,
            "context": [
                "client": [
                    "clientName": "WEB_REMIX",
                    "clientVersion": "1.20241118.01.00",
                    "hl": hl,
                    "gl": gl
                ]
            ]
        ]
        if let param = searchParams(for: type) {
            body["params"] = param
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        req.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, _) = try await session.data(for: req)
        if let json = try? JSONSerialization.jsonObject(with: data) {
            let direct = extractYTMusicItems(from: json)
            if !direct.isEmpty { return direct }
        }
        return []
    }

    func fetchSearchSuggestions(query: String, gl: String = "IN", hl: String = "en") async -> [String] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: "https://music.youtube.com/youtubei/v1/music/get_search_suggestions?prettyPrint=false") else {
            return []
        }
        let body: [String: Any] = [
            "input": trimmed,
            "context": [
                "client": [
                    "clientName": "WEB_REMIX",
                    "clientVersion": "1.20241118.01.00",
                    "hl": hl,
                    "gl": gl
                ]
            ]
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        guard let (data, _) = try? await session.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }
        var suggestions: [String] = []
        var seen = Set<String>()
        func walk(_ node: Any) {
            if let arr = node as? [Any] { arr.forEach(walk); return }
            guard let dict = node as? [String: Any] else { return }
            if let renderer = dict["searchSuggestionRenderer"] as? [String: Any],
               let sugObj = renderer["suggestion"] as? [String: Any] {
                let text = runsText(sugObj["runs"])
                if !text.isEmpty && !seen.contains(text.lowercased()) {
                    seen.insert(text.lowercased())
                    suggestions.append(text)
                }
                return
            }
            for (_, v) in dict { walk(v) }
        }
        walk(json)
        return Array(suggestions.prefix(8))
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

    // MARK: - Direct YouTube Music Radio Queue

    func fetchRadioQueue(videoId: String, gl: String = "IN", hl: String = "en") async -> [SongItem] {
        guard !videoId.isEmpty,
              let url = URL(string: "https://music.youtube.com/youtubei/v1/next?prettyPrint=false") else { return [] }
        let body: [String: Any] = [
            "videoId": videoId,
            "playlistId": "RDAMVM\(videoId)",
            "isAudioOnly": true,
            "context": [
                "client": [
                    "clientName": "WEB_REMIX",
                    "clientVersion": "1.20241118.01.00",
                    "hl": hl,
                    "gl": gl
                ]
            ]
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        guard let (data, _) = try? await session.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) else { return [] }
        return extractRadioItems(from: json, excludeId: videoId)
    }

    // MARK: - Direct On-Device YouTube Audio & Video Stream Resolution

    func resolveAudioStream(for song: SongItem, quality: AudioQualityOption, forceFallback: Bool = false) async -> (url: URL, contentLength: Int64, viewCount: String?)? {
        let key = "a:\(song.id):\(quality.rawValue)"
        if !forceFallback, let cached = streamCache[key], cached.expireAt > Date() {
            return (cached.url, cached.contentLength, cached.viewCount)
        }

        var viewCountMeta: String?
        if !forceFallback {
            // Try clients that support full-track range requests first; validate chunk 2 & 3 (>1MB / >2MB) with AppleCoreMedia UA
            for client in ["VISIONOS", "ANDROID_VR", "ANDROID", "IOS"] {
                if let direct = await resolveFromInnerTubePlayer(videoId: song.id, quality: quality, wantVideo: false, clientType: client, verifyChunk2: true) {
                    streamCache[key] = (direct.url, direct.contentLength, direct.viewCount, Date().addingTimeInterval(20 * 60))
                    return direct
                }
                if viewCountMeta == nil, let meta = await resolveFromInnerTubePlayer(videoId: song.id, quality: quality, wantVideo: false, clientType: "IOS", verifyChunk2: false) {
                    viewCountMeta = meta.viewCount
                }
            }
        }

        // Full-track 320kbps AAC M4A (supports native AVPlayer HEAD + Range 206 across entire track)
        if let saavn = await resolveFromSaavnFallback(title: song.title, artist: song.artist) {
            streamCache[key] = (saavn.url, saavn.contentLength, viewCountMeta, Date().addingTimeInterval(20 * 60))
            return (saavn.url, saavn.contentLength, viewCountMeta)
        }

        // Last-resort InnerTube IOS if no other source matched
        if let iosFallback = await resolveFromInnerTubePlayer(videoId: song.id, quality: quality, wantVideo: false, clientType: "IOS", verifyChunk2: false) {
            return iosFallback
        }
        return nil
    }

    func resolveAudioStreamURL(for song: SongItem, quality: AudioQualityOption) async -> URL? {
        await resolveAudioStream(for: song, quality: quality)?.url
    }

    func resolveVideoStream(for song: SongItem) async -> (url: URL, contentLength: Int64, viewCount: String?)? {
        let key = "v:\(song.id)"
        if let cached = streamCache[key], cached.expireAt > Date() {
            return (cached.url, cached.contentLength, cached.viewCount)
        }
        for client in ["VISIONOS", "ANDROID_VR", "ANDROID", "IOS"] {
            if let direct = await resolveFromInnerTubePlayer(videoId: song.id, quality: .high, wantVideo: true, clientType: client, verifyChunk2: true) {
                streamCache[key] = (direct.url, direct.contentLength, direct.viewCount, Date().addingTimeInterval(20 * 60))
                return direct
            }
        }
        return nil
    }

    func resolveVideoStreamURL(for song: SongItem) async -> URL? {
        await resolveVideoStream(for: song)?.url
    }

    func fetchAnimatedCoverURL(title: String, artist: String) async -> URL? {
        var comps = URLComponents(string: "\(fallbackBaseURL)/api/animated-cover")!
        comps.queryItems = [
            URLQueryItem(name: "title", value: title),
            URLQueryItem(name: "artist", value: artist)
        ]
        guard let url = comps.url,
              let (data, _) = try? await session.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let videoStr = (json["videoUrl"] as? String) ?? (json["url"] as? String),
              !videoStr.isEmpty else {
            return nil
        }
        return URL(string: videoStr)
    }

    private func formatViewCount(_ raw: String?) -> String? {
        guard let raw, let n = Double(raw), n > 0 else { return nil }
        if n >= 1_000_000_000 { return String(format: "%.1fB views", n / 1_000_000_000) }
        if n >= 1_000_000 { return String(format: "%.1fM views", n / 1_000_000) }
        if n >= 1_000 { return String(format: "%.1fK views", n / 1_000) }
        return "\(Int(n)) views"
    }

    private func resolveFromInnerTubePlayer(videoId: String, quality: AudioQualityOption, wantVideo: Bool, clientType: String, verifyChunk2: Bool = true) async -> (url: URL, contentLength: Int64, viewCount: String?)? {
        guard let url = URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false") else { return nil }

        let clientObj: [String: Any]
        let userAgent: String
        switch clientType {
        case "IOS":
            clientObj = [
                "clientName": "IOS",
                "clientVersion": "20.10.4",
                "deviceMake": "Apple",
                "deviceModel": "iPhone16,2",
                "osName": "iPhone",
                "osVersion": "18.3.1.22D72",
                "hl": "en",
                "gl": "IN"
            ]
            userAgent = "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_1 like Mac OS X;)"
        case "VISIONOS":
            clientObj = [
                "clientName": "VISIONOS",
                "clientVersion": "1.02",
                "deviceMake": "Apple",
                "deviceModel": "RealityDevice17,1",
                "osName": "visionOS",
                "osVersion": "26.5.23O471",
                "hl": "en",
                "gl": "US"
            ]
            userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)"
        case "ANDROID":
            clientObj = [
                "clientName": "ANDROID",
                "clientVersion": "20.10.38",
                "androidSdkVersion": 35,
                "osName": "Android",
                "osVersion": "15",
                "hl": "en",
                "gl": "IN"
            ]
            userAgent = "com.google.android.youtube/20.10.38 (Linux; U; Android 15; en_US; Pixel 9; Build/AP3A.241105.008) gzip"
        default:
            clientObj = [
                "clientName": "ANDROID_VR",
                "clientVersion": "1.60.19",
                "androidSdkVersion": 32,
                "osName": "Android",
                "osVersion": "12",
                "hl": "en",
                "gl": "IN"
            ]
            userAgent = "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1)"
        }

        let body: [String: Any] = [
            "videoId": videoId,
            "contentCheckOk": true,
            "racyCheckOk": true,
            "context": ["client": clientObj]
        ]

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let cookie = UserDefaults.standard.string(forKey: "ytCookie") ?? ""
        if !cookie.isEmpty {
            req.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        guard let (data, resp) = try? await session.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let streaming = json["streamingData"] as? [String: Any] else {
            return nil
        }

        let adaptive = (streaming["adaptiveFormats"] as? [[String: Any]]) ?? []
        let muxed = (streaming["formats"] as? [[String: Any]]) ?? []
        let viewText = formatViewCount((json["videoDetails"] as? [String: Any])?["viewCount"] as? String)

        if wantVideo {
            if let hls = streaming["hlsManifestUrl"] as? String, let hlsURL = URL(string: hls) {
                if await probeURL(hlsURL, userAgent: userAgent) {
                    return (hlsURL, 0, viewText)
                }
            }
            // Only muxed formats (video+audio in one MP4) — never silent video-only adaptiveFormats
            let videos = muxed.filter {
                guard let u = $0["url"] as? String, !u.isEmpty else { return false }
                return ($0["mimeType"] as? String ?? "").contains("video/mp4")
            }.sorted { ($0["bitrate"] as? Int ?? 0) > ($1["bitrate"] as? Int ?? 0) }
            for v in videos {
                if let u = v["url"] as? String, let parsed = URL(string: u) {
                    let len = Int64(v["contentLength"] as? String ?? "") ?? Int64(v["contentLength"] as? Int ?? 0)
                    if await probeStreamChunks(url: parsed, contentLength: len, userAgent: userAgent, verifyChunk2: verifyChunk2) {
                        return (parsed, len, viewText)
                    }
                }
            }
            return nil
        }

        let audioFormats = (adaptive + muxed).filter {
            guard let u = $0["url"] as? String, !u.isEmpty, !u.contains(".m3u8") else { return false }
            let mime = ($0["mimeType"] as? String) ?? ""
            return mime.hasPrefix("audio/")
        }
        guard !audioFormats.isEmpty else { return nil }

        let sorted = audioFormats.sorted { a, b in
            let aMp4 = (a["mimeType"] as? String ?? "").contains("audio/mp4") ? 1 : 0
            let bMp4 = (b["mimeType"] as? String ?? "").contains("audio/mp4") ? 1 : 0
            if aMp4 != bMp4 { return aMp4 > bMp4 }
            let aBr = a["bitrate"] as? Int ?? 0
            let bBr = b["bitrate"] as? Int ?? 0
            return quality == .low ? aBr < bBr : aBr > bBr
        }

        for candidate in sorted {
            guard let urlStr = candidate["url"] as? String, let parsed = URL(string: urlStr) else { continue }
            let len = Int64(candidate["contentLength"] as? String ?? "") ?? Int64(candidate["contentLength"] as? Int ?? 0)
            if !verifyChunk2 {
                return (parsed, len, viewText)
            }
            if await probeStreamChunks(url: parsed, contentLength: len, userAgent: userAgent, verifyChunk2: true) {
                return (parsed, len, viewText)
            }
        }
        return nil
    }

    private func probeURL(_ url: URL, userAgent: String) async -> Bool {
        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        guard let (_, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse else { return false }
        return (200...299).contains(http.statusCode)
    }

    private func probeStreamChunks(url: URL, contentLength: Int64, userAgent: String, verifyChunk2: Bool) async -> Bool {
        // Must match DirectStreamResourceLoader's User-Agent so googlevideo doesn't pass probe and 403 during playback
        let playbackUA = "AppleCoreMedia/1.0.0.21F90 (iPhone; U; CPU OS 17_5_1 like Mac OS X; en_us)"
        var r1 = URLRequest(url: url)
        r1.timeoutInterval = 6
        r1.setValue("bytes=0-1", forHTTPHeaderField: "Range")
        r1.setValue(playbackUA, forHTTPHeaderField: "User-Agent")
        guard let (_, resp1) = try? await session.data(for: r1),
              let http1 = resp1 as? HTTPURLResponse,
              (200...299).contains(http1.statusCode) else {
            return false
        }
        if !verifyChunk2 { return true }
        if contentLength > 0 && contentLength <= 1_048_576 { return true }

        var r2 = URLRequest(url: url)
        r2.timeoutInterval = 6
        r2.setValue("bytes=1048576-1048577", forHTTPHeaderField: "Range")
        r2.setValue(playbackUA, forHTTPHeaderField: "User-Agent")
        guard let (_, resp2) = try? await session.data(for: r2),
              let http2 = resp2 as? HTTPURLResponse,
              (200...299).contains(http2.statusCode) else {
            return false
        }

        if contentLength <= 0 || contentLength > 2_097_152 {
            var r3 = URLRequest(url: url)
            r3.timeoutInterval = 6
            r3.setValue("bytes=2097152-2097153", forHTTPHeaderField: "Range")
            r3.setValue(playbackUA, forHTTPHeaderField: "User-Agent")
            guard let (_, resp3) = try? await session.data(for: r3),
                  let http3 = resp3 as? HTTPURLResponse,
                  (200...299).contains(http3.statusCode) else {
                return false
            }
        }
        return true
    }

    private func resolveFromSaavnFallback(title: String, artist: String) async -> (url: URL, contentLength: Int64)? {
        let cleanTitle = title.components(separatedBy: CharacterSet(charactersIn: "([")).first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? title
        let cleanArtist = artist.components(separatedBy: CharacterSet(charactersIn: ",&")).first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? artist
        let query = "\(cleanTitle) \(cleanArtist)".trimmingCharacters(in: .whitespacesAndNewlines)
        let browserUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_3 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Mobile/15E148 Safari/604.1"
        guard !query.isEmpty,
              let qEnc = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let searchURL = URL(string: "https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=\(qEnc)&p=1&n=5") else {
            return nil
        }

        var sReq = URLRequest(url: searchURL)
        sReq.setValue(browserUA, forHTTPHeaderField: "User-Agent")
        guard let (sData, _) = try? await session.data(for: sReq),
              let sJson = try? JSONSerialization.jsonObject(with: sData) as? [String: Any],
              let results = sJson["results"] as? [[String: Any]] else {
            return nil
        }

        let targetWords = Set(cleanTitle.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count >= 2 })
        let matched = results.first { item in
            let cand = ((item["song"] as? String) ?? (item["title"] as? String) ?? "").lowercased()
            if targetWords.isEmpty { return true }
            let candWords = Set(cand.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count >= 2 })
            let overlap = targetWords.intersection(candWords).count
            return overlap >= max(1, targetWords.count / 2)
        } ?? results.first

        guard let songId = matched?["id"] as? String, !songId.isEmpty,
              let detailURL = URL(string: "https://www.jiosaavn.com/api.php?__call=song.getDetails&_format=json&_marker=0&cc=in&pids=\(songId)") else {
            return nil
        }
        var dReq = URLRequest(url: detailURL)
        dReq.setValue(browserUA, forHTTPHeaderField: "User-Agent")
        guard let (dData, _) = try? await session.data(for: dReq),
              let dJson = try? JSONSerialization.jsonObject(with: dData) as? [String: Any],
              let songObj = dJson[songId] as? [String: Any],
              let encUrl = songObj["encrypted_media_url"] as? String,
              let encParam = encUrl.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let authReqURL = URL(string: "https://www.jiosaavn.com/api.php?__call=song.generateAuthToken&url=\(encParam)&bitrate=320&api_version=4&_format=json&ctx=web6dot0&_marker=0") else {
            return nil
        }

        var aReq = URLRequest(url: authReqURL)
        aReq.setValue(browserUA, forHTTPHeaderField: "User-Agent")
        guard let (aData, _) = try? await session.data(for: aReq),
              let aJson = try? JSONSerialization.jsonObject(with: aData) as? [String: Any],
              let rawAuth = aJson["auth_url"] as? String else {
            return nil
        }

        let cleanStr: String
        if rawAuth.contains("web.saavncdn.com") {
            cleanStr = rawAuth
                .replacingOccurrences(of: "https://web.saavncdn.com", with: "https://aac.saavncdn.com")
                .components(separatedBy: "?").first ?? rawAuth
        } else {
            cleanStr = rawAuth
        }
        guard let finalURL = URL(string: cleanStr) else { return nil }

        var probe = URLRequest(url: finalURL)
        probe.httpMethod = "HEAD"
        probe.setValue("AppleCoreMedia/1.0.0.21F90 (iPhone; U; CPU OS 17_5_1 like Mac OS X; en_us)", forHTTPHeaderField: "User-Agent")
        guard let (_, resp) = try? await session.data(for: probe),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return nil
        }
        let totalLen = Int64(http.value(forHTTPHeaderField: "Content-Length") ?? "") ?? 0
        return (finalURL, totalLen)
    }

    // MARK: - Direct Lyrics (LRCLIB + Lyrics.ovh + Optional Fallback)

    func fetchLyrics(for song: SongItem, provider: LyricsProviderOption = .auto) async -> LyricsResult {
        if provider == .auto || provider == .lrclib {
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
        }

        if provider == .auto || provider == .lyricsovh {
            let art = song.artist.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? song.artist
            let ttl = song.title.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? song.title
            if let ovhURL = URL(string: "https://api.lyrics.ovh/v1/\(art)/\(ttl)"),
               let (data, _) = try? await session.data(from: ovhURL),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let plain = json["lyrics"] as? String, !plain.isEmpty {
                let lines = plain.split(separator: "\n").map { LyricLine(timeMs: 0, text: String($0)) }
                return LyricsResult(lines: lines, plainText: plain, provider: "Lyrics.ovh", isSynced: false)
            }
        }

        var comps = URLComponents(string: "\(fallbackBaseURL)/api/lyrics")!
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
            if let plain = json["plainLyrics"] as? String ?? json["lyrics"] as? String, !plain.isEmpty {
                let lines = plain.split(separator: "\n").map { LyricLine(timeMs: 0, text: String($0)) }
                return LyricsResult(lines: lines, plainText: plain, provider: prov, isSynced: false)
            }
        }

        return LyricsResult(lines: [], plainText: "No lyrics found for this track.", provider: "None", isSynced: false)
    }

    func fetchComments(videoId: String) async -> [CommentItem] {
        var comps = URLComponents(string: "\(fallbackBaseURL)/api/comments")!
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
        var comps = URLComponents(string: "\(fallbackBaseURL)/api/playlists")!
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
        guard let url = URL(string: "\(fallbackBaseURL)/api/account") else {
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
            return (true, (json["name"] as? String) ?? "", (json["handle"] as? String) ?? "", nil)
        }
        return (false, "", "", (json["error"] as? String) ?? "Sign in failed")
    }

    func syncYouTubePlaylists(cookie: String) async -> [(name: String, songs: [SongItem])] {
        guard let url = URL(string: "\(fallbackBaseURL)/api/playlists"),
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
                    id: id, title: t,
                    artist: (dict["artist"] as? String) ?? "YouTube Music",
                    album: nil, duration: 0, durationText: nil,
                    thumbnailURL: dict["thumbnail"] as? String, viewCount: nil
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

    // MARK: - InnerTube JSON Walkers

    private func searchParams(for type: SearchFilterType) -> String? {
        switch type {
        case .song: return "EgWKAQIIAWoKEAoQCRADEAQQBQ=="
        case .video: return "EgWKAQIQAWoKEAoQCRADEAQQBQ=="
        case .album: return "EgWKAQIYAWoKEAoQCRADEAQQBQ=="
        case .artist: return "EgWKAQIgAWoKEAoQCRADEAQQBQ=="
        case .playlist: return "EgWKAQIoAWoKEAoQCRADEAQQBQ=="
        }
    }

    private func runsText(_ runs: Any?) -> String {
        guard let arr = runs as? [[String: Any]] else { return "" }
        return arr.compactMap { $0["text"] as? String }.joined().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func bestThumb(_ thumbs: Any?) -> String? {
        guard let arr = thumbs as? [[String: Any]], !arr.isEmpty else { return nil }
        return (arr.last?["url"] as? String) ?? (arr.first?["url"] as? String)
    }

    private func parseDurationText(_ text: String) -> Double {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        if parts.count == 2 { return Double(parts[0] * 60 + parts[1]) }
        if parts.count == 3 { return Double(parts[0] * 3600 + parts[1] * 60 + parts[2]) }
        return 0
    }

    private func extractYTMusicItems(from root: Any) -> [SongItem] {
        var out: [SongItem] = []
        var seen = Set<String>()

        func walk(_ node: Any) {
            if let arr = node as? [Any] {
                for item in arr { walk(item) }
                return
            }
            guard let dict = node as? [String: Any] else { return }

            if let resp = dict["musicResponsiveListItemRenderer"] as? [String: Any] {
                let playlistData = resp["playlistItemData"] as? [String: Any]
                let nav = resp["navigationEndpoint"] as? [String: Any]
                let browse = nav?["browseEndpoint"] as? [String: Any]
                let watch = nav?["watchEndpoint"] as? [String: Any]
                let overlay = resp["overlay"] as? [String: Any]
                let playBtn = ((overlay?["musicItemThumbnailOverlayRenderer"] as? [String: Any])?["content"] as? [String: Any])?["musicPlayButtonRenderer"] as? [String: Any]
                let playWatch = (playBtn?["playNavigationEndpoint"] as? [String: Any])?["watchEndpoint"] as? [String: Any]

                let itemId = (playlistData?["videoId"] as? String)
                    ?? (playWatch?["videoId"] as? String)
                    ?? (watch?["videoId"] as? String)
                    ?? (browse?["browseId"] as? String)

                if let itemId, !itemId.isEmpty, !seen.contains(itemId) {
                    let cols = (resp["flexColumns"] as? [[String: Any]]) ?? []
                    let col0 = (cols.first?["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any]
                    let col1 = (cols.dropFirst().first?["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any]
                    let title = runsText(col0?["runs"])
                    let sub = runsText(col1?["runs"])
                    let parts = sub.components(separatedBy: "•").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                    let artist = parts.first ?? "YouTube Music"
                    let durText = parts.last(where: { $0.contains(":") }) ?? ""
                    let thumb = bestThumb(((resp["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any]? ?? nil)
                        ?? bestThumb((((resp["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any])?["thumbnails"])

                    if !title.isEmpty {
                        seen.insert(itemId)
                        out.append(SongItem(
                            id: itemId,
                            title: title,
                            artist: artist,
                            album: nil,
                            duration: parseDurationText(durText),
                            durationText: durText.isEmpty ? nil : durText,
                            thumbnailURL: thumb,
                            viewCount: nil
                        ))
                    }
                }
                return
            }

            for (k, v) in dict where k != "thumbnails" {
                walk(v)
            }
        }

        walk(root)
        return out
    }

    private func extractRadioItems(from root: Any, excludeId: String) -> [SongItem] {
        var out: [SongItem] = []
        var seen = Set<String>([excludeId])

        func walk(_ node: Any) {
            if let arr = node as? [Any] {
                for item in arr { walk(item) }
                return
            }
            guard let dict = node as? [String: Any] else { return }

            if let pvr = dict["playlistPanelVideoRenderer"] as? [String: Any],
               let vid = pvr["videoId"] as? String,
               !vid.isEmpty, !seen.contains(vid) {
                let title = runsText((pvr["title"] as? [String: Any])?["runs"])
                let byline = runsText(((pvr["longBylineText"] as? [String: Any]) ?? (pvr["shortBylineText"] as? [String: Any]))?["runs"])
                let artist = byline.components(separatedBy: "•").first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "YouTube Music"
                let durText = runsText((pvr["lengthText"] as? [String: Any])?["runs"])
                let thumb = bestThumb((pvr["thumbnail"] as? [String: Any])?["thumbnails"])
                if !title.isEmpty {
                    seen.insert(vid)
                    out.append(SongItem(
                        id: vid,
                        title: title,
                        artist: artist,
                        album: nil,
                        duration: parseDurationText(durText),
                        durationText: durText.isEmpty ? nil : durText,
                        thumbnailURL: thumb,
                        viewCount: nil
                    ))
                }
                return
            }

            for (_, v) in dict { walk(v) }
        }

        walk(root)
        return out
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
                id: id, title: title, artist: artist,
                album: dict["album"] as? String,
                duration: duration, durationText: durationText,
                thumbnailURL: thumb, viewCount: views, isExplicit: explicit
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
