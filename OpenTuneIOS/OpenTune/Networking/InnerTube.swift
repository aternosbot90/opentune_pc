import Foundation
import CryptoKit

// Re-implementation of the missing :innertube module surface used by the Android app:
// YouTube.search / browse / album / artist / playlist / next / player / suggestions.
// Talks to the same youtubei/v1 endpoints with the same client contexts.

enum InnerTubeError: LocalizedError {
    case http(Int), noStream, parse(String)
    var errorDescription: String? {
        switch self {
        case .http(let c): return "YouTube Music request failed (HTTP \(c))"
        case .noStream: return "No playable audio stream found for this song"
        case .parse(let m): return m
        }
    }
}

typealias JSON = [String: Any]

enum JSONWalk {
    static func dict(_ v: Any?) -> JSON? { v as? JSON }
    static func arr(_ v: Any?) -> [Any] { (v as? [Any]) ?? [] }
    static func str(_ v: Any?) -> String? { v as? String }

    /// Recursively collect every value stored under `key` anywhere in the tree.
    static func collect(_ node: Any?, key: String, into: inout [JSON]) {
        if let d = node as? JSON {
            for (k, v) in d {
                if k == key, let hit = v as? JSON { into.append(hit) }
                collect(v, key: key, into: &into)
            }
        } else if let a = node as? [Any] {
            for v in a { collect(v, key: key, into: &into) }
        }
    }
    static func collect(_ node: Any?, key: String) -> [JSON] {
        var out: [JSON] = []; collect(node, key: key, into: &out); return out
    }
    static func first(_ node: Any?, key: String) -> JSON? { collect(node, key: key).first }

    /// runs[] -> plain text
    static func runsText(_ node: Any?) -> String {
        guard let d = dict(node) else { return "" }
        if let simple = str(d["simpleText"]) { return simple }
        return arr(d["runs"]).compactMap { str(dict($0)?["text"]) }.joined()
    }
    static func runs(_ node: Any?) -> [JSON] {
        arr(dict(node)?["runs"]).compactMap { dict($0) }
    }
}

private actor VisitorDataCache {
    static let shared = VisitorDataCache()
    private var value: String?
    private var expiresAt: Date = .distantPast

    func get() -> String? {
        guard let v = value, Date() < expiresAt else { return nil }
        return v
    }

    func set(_ vd: String) {
        value = vd
        expiresAt = Date().addingTimeInterval(15 * 60)
    }

    func invalidate() {
        value = nil
        expiresAt = .distantPast
    }
}

struct InnerTube {
    static let shared = InnerTube()
    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.httpAdditionalHeaders = ["User-Agent":
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"]
        return URLSession(configuration: cfg)
    }()

    private var context: JSON {
        // Android Context: visitorData/onBehalfOfUser are null (omitted) when
        // absent. Sending "" makes YouTube reject player/browse requests.
        var client: JSON = [
            "clientName": "WEB_REMIX",
            "clientVersion": "1.20260114.01.00",
            "hl": Prefs.string(PrefKey.contentLanguage, "en"),
            "gl": Prefs.string(PrefKey.contentCountry, "IN"),
        ]
        let vd = Prefs.string(PrefKey.visitorData)
        if !vd.isEmpty { client["visitorData"] = vd }
        var user: JSON = ["lockedSafetyMode": false]
        let dsid = Prefs.string("dataSyncId")
        if !dsid.isEmpty { user["onBehalfOfUser"] = dsid }
        return ["client": client, "user": user]
    }

    func post(_ endpoint: String, body: JSON, clientContext: JSON? = nil,
              extraHeaders: [String: String] = [:], sendLogin: Bool = true) async throws -> JSON {
        var req = URLRequest(url: URL(string: "https://music.youtube.com/youtubei/v1/\(endpoint)?prettyPrint=false")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        req.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")
        req.setValue("1", forHTTPHeaderField: "X-Goog-Api-Format-Version")
        let vd = sendLogin ? Prefs.string(PrefKey.visitorData) : ""
        if !vd.isEmpty { req.setValue(vd, forHTTPHeaderField: "X-Goog-Visitor-Id") }
        // InnerTube.kt ytClient: cookie/SAPISIDHASH only when setLogin &&
        // client.loginSupported. Sending login to ANDROID_VR/IOS_MUSIC etc.
        // (loginSupported=false) breaks anonymous playback.
        let cookie = sendLogin ? Prefs.string(PrefKey.innertubeCookie) : ""
        if !cookie.isEmpty {
            req.setValue(cookie, forHTTPHeaderField: "Cookie")
            // InnerTube.kt: Authorization: SAPISIDHASH <ts>_<sha1(ts + " " + SAPISID + " " + origin)>
            let cookieMap = Dictionary(uniqueKeysWithValues: cookie.split(separator: ";").compactMap { part -> (String, String)? in
                let kv = part.split(separator: "=", maxSplits: 1)
                guard kv.count == 2 else { return nil }
                return (kv[0].trimmingCharacters(in: .whitespaces), String(kv[1]))
            })
            if let sapisid = cookieMap["SAPISID"] {
                let ts = Int(Date().timeIntervalSince1970)
                let hash = Insecure.SHA1.hash(data: Data("\(ts) \(sapisid) https://music.youtube.com".utf8))
                    .map { String(format: "%02x", $0) }.joined()
                req.setValue("SAPISIDHASH \(ts)_\(hash)", forHTTPHeaderField: "Authorization")
                req.setValue("https://music.youtube.com", forHTTPHeaderField: "X-Origin")
            }
        }
        for (k, v) in extraHeaders { req.setValue(v, forHTTPHeaderField: k) }
        var payload = body
        payload["context"] = clientContext ?? context
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
            throw InnerTubeError.http(http.statusCode)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? JSON else {
            throw InnerTubeError.parse("Invalid response from YouTube Music")
        }
        if let vd = JSONWalk.str(JSONWalk.dict(json["responseContext"])?["visitorData"]), !vd.isEmpty {
            UserDefaults.standard.set(vd, forKey: PrefKey.visitorData)
        }
        return json
    }

    // MARK: - Item parsing (musicResponsiveListItemRenderer / musicTwoRowItemRenderer)

    private func thumbnail(_ renderer: JSON) -> URL? {
        let thumbs = JSONWalk.collect(renderer, key: "thumbnails")
            .flatMap { JSONWalk.arr($0["thumbnails"]) }
        // musicThumbnailRenderer -> thumbnail -> thumbnails[]
        var urls: [(Int, String)] = []
        func scan(_ node: Any?) {
            if let d = node as? JSON {
                if let list = d["thumbnails"] as? [Any] {
                    for t in list {
                        if let td = t as? JSON, let u = td["url"] as? String {
                            urls.append(((td["width"] as? Int) ?? 0, u))
                        }
                    }
                }
                for v in d.values { scan(v) }
            } else if let a = node as? [Any] { for v in a { scan(v) } }
        }
        scan(renderer)
        _ = thumbs
        guard let best = urls.sorted(by: { $0.0 < $1.0 }).last?.1 else { return nil }
        // upscale googleusercontent thumbnails like Android's resize() util
        let upscaled = best.replacingOccurrences(
            of: #"=w\d+-h\d+[^&]*"#, with: "=w544-h544-l90-rj", options: .regularExpression)
        return URL(string: upscaled)
    }

    private func isExplicit(_ renderer: JSON) -> Bool {
        JSONWalk.collect(renderer, key: "musicInlineBadgeRenderer").contains {
            JSONWalk.str(JSONWalk.dict($0["icon"])?["iconType"]) == "MUSIC_EXPLICIT_BADGE"
        }
    }

    private func parseDuration(_ text: String) -> Int? {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 || parts.count == 3, text.allSatisfy({ $0.isNumber || $0 == ":" }) else { return nil }
        return parts.reduce(0) { $0 * 60 + $1 }
    }

    /// Parse one renderer into a YTItem, mirroring Innertube's parse*Item functions.
    func parseItem(_ renderer: JSON) -> YTItem? {
        let thumb = thumbnail(renderer)
        let explicit = isExplicit(renderer)

        // Title + endpoint
        var title = ""
        var videoId: String?
        var browseId: String?
        var pageType: String?
        var subtitleRuns: [JSON] = []

        if let flex = renderer["flexColumns"] as? [Any] {           // list item
            let cols = flex.compactMap { JSONWalk.dict(JSONWalk.dict($0)?["musicResponsiveListItemFlexColumnRenderer"])?["text"] }
            if let first = cols.first {
                title = JSONWalk.runsText(first)
                if let run = JSONWalk.runs(first).first,
                   let ep = JSONWalk.dict(run["navigationEndpoint"]) {
                    videoId = JSONWalk.str(JSONWalk.dict(ep["watchEndpoint"])?["videoId"])
                    let browse = JSONWalk.dict(ep["browseEndpoint"])
                    browseId = JSONWalk.str(browse?["browseId"])
                    pageType = JSONWalk.collect(ep, key: "browseEndpointContextMusicConfig")
                        .compactMap { JSONWalk.str($0["pageType"]) }.first
                }
            }
            if cols.count > 1 { subtitleRuns = JSONWalk.runs(cols[1]) }
            if let overlay = JSONWalk.first(renderer, key: "musicItemThumbnailOverlayRenderer"),
               let play = JSONWalk.first(overlay, key: "musicPlayButtonRenderer"),
               let ep = JSONWalk.dict(play["playNavigationEndpoint"]) {
                videoId = videoId ?? JSONWalk.str(JSONWalk.dict(ep["watchEndpoint"])?["videoId"])
                if let pid = JSONWalk.str(JSONWalk.dict(ep["watchPlaylistEndpoint"])?["playlistId"]) {
                    browseId = browseId ?? "VL" + pid
                }
            }
        } else {                                                      // two-row (grid) item
            title = JSONWalk.runsText(renderer["title"])
            subtitleRuns = JSONWalk.runs(renderer["subtitle"])
            if let ep = JSONWalk.dict(renderer["navigationEndpoint"]) {
                videoId = JSONWalk.str(JSONWalk.dict(ep["watchEndpoint"])?["videoId"])
                let browse = JSONWalk.dict(ep["browseEndpoint"])
                browseId = JSONWalk.str(browse?["browseId"])
                pageType = JSONWalk.collect(ep, key: "browseEndpointContextMusicConfig")
                    .compactMap { JSONWalk.str($0["pageType"]) }.first
            }
            if let run = JSONWalk.runs(renderer["title"]).first,
               let ep = JSONWalk.dict(run["navigationEndpoint"]) {
                videoId = videoId ?? JSONWalk.str(JSONWalk.dict(ep["watchEndpoint"])?["videoId"])
                browseId = browseId ?? JSONWalk.str(JSONWalk.dict(ep["browseEndpoint"])?["browseId"])
                pageType = pageType ?? JSONWalk.collect(ep, key: "browseEndpointContextMusicConfig")
                    .compactMap { JSONWalk.str($0["pageType"]) }.first
            }
        }
        guard !title.isEmpty else { return nil }

        // Subtitle: artists / album / year / duration / type label, separated by " • "
        var artists: [ArtistRef] = []
        var album: ArtistRef?
        var year: Int?
        var duration: Int?
        var typeLabel: String?
        for run in subtitleRuns {
            guard let text = JSONWalk.str(run["text"])?.trimmingCharacters(in: .whitespaces),
                  !text.isEmpty, text != "•", text != "&", text != "," else { continue }
            if let d = parseDuration(text) { duration = d; continue }
            if let y = Int(text), (1900...2100).contains(y) { year = y; continue }
            let ep = JSONWalk.dict(run["navigationEndpoint"])
            let runBrowse = JSONWalk.str(JSONWalk.dict(ep?["browseEndpoint"])?["browseId"])
            let runPage = ep.flatMap {
                JSONWalk.collect($0, key: "browseEndpointContextMusicConfig")
                    .compactMap { JSONWalk.str($0["pageType"]) }.first
            }
            if runPage == "MUSIC_PAGE_TYPE_ARTIST" || (runBrowse?.hasPrefix("UC") ?? false) {
                artists.append(ArtistRef(id: runBrowse, name: text))
            } else if runPage == "MUSIC_PAGE_TYPE_ALBUM" || (runBrowse?.hasPrefix("MPRE") ?? false) {
                album = ArtistRef(id: runBrowse, name: text)
            } else if ["Song", "Video", "Album", "Single", "EP", "Artist", "Playlist", "Profile"].contains(text) {
                typeLabel = text
            } else if runBrowse == nil && artists.isEmpty && typeLabel == nil {
                // plain-text artist/author name
                artists.append(ArtistRef(id: nil, name: text))
            }
        }

        if let videoId {
            return .song(SongItem(id: videoId, title: title, artists: artists, album: album,
                                  duration: duration, thumbnailURL: thumb, explicit: explicit))
        }
        guard let browseId else { return nil }
        switch pageType {
        case "MUSIC_PAGE_TYPE_ARTIST":
            return .artist(ArtistItem(id: browseId, name: title, thumbnailURL: thumb))
        case "MUSIC_PAGE_TYPE_ALBUM":
            return .album(AlbumItem(id: browseId, title: title, artists: artists, year: year,
                                    thumbnailURL: thumb, explicit: explicit))
        case "MUSIC_PAGE_TYPE_PLAYLIST":
            return .playlist(PlaylistItem(id: browseId, title: title, author: artists.first,
                                          thumbnailURL: thumb))
        default:
            if browseId.hasPrefix("UC") {
                return .artist(ArtistItem(id: browseId, name: title, thumbnailURL: thumb))
            }
            if browseId.hasPrefix("MPRE") {
                return .album(AlbumItem(id: browseId, title: title, artists: artists, year: year,
                                        thumbnailURL: thumb, explicit: explicit))
            }
            if browseId.hasPrefix("VL") || browseId.hasPrefix("PL") || browseId.hasPrefix("RD") || typeLabel == "Playlist" {
                return .playlist(PlaylistItem(id: browseId, title: title, author: artists.first,
                                              thumbnailURL: thumb))
            }
            return nil
        }
    }

    func parseItems(_ root: Any?) -> [YTItem] {
        var seen = Set<String>()
        var items: [YTItem] = []
        for key in ["musicResponsiveListItemRenderer", "musicTwoRowItemRenderer"] {
            for renderer in JSONWalk.collect(root, key: key) {
                if let item = parseItem(renderer), !seen.contains(item.id) {
                    seen.insert(item.id); items.append(item)
                }
            }
        }
        return items
    }

    func parseSections(_ root: Any?) -> [HomeSection] {
        var sections: [HomeSection] = []
        for shelf in JSONWalk.collect(root, key: "musicCarouselShelfRenderer") +
                     JSONWalk.collect(root, key: "musicShelfRenderer") {
            let header = JSONWalk.first(shelf, key: "musicCarouselShelfBasicHeaderRenderer")
            let title = JSONWalk.runsText(header?["title"])
                .ifEmpty(JSONWalk.runsText(shelf["title"]))
            let items = parseItems(shelf["contents"] ?? shelf)
            if !items.isEmpty {
                sections.append(HomeSection(title: title.isEmpty ? "Music" : title, items: items))
            }
        }
        if sections.isEmpty {
            let items = parseItems(root)
            if !items.isEmpty { sections = [HomeSection(title: "Music", items: items)] }
        }
        return sections
    }

    // MARK: - Endpoints (YouTube.kt equivalents)

    func home() async throws -> [HomeSection] {
        parseSections(try await post("browse", body: ["browseId": "FEmusic_home"]))
    }

    func explore() async throws -> [HomeSection] {
        parseSections(try await post("browse", body: ["browseId": "FEmusic_explore"]))
    }

    func charts() async throws -> [HomeSection] {
        parseSections(try await post("browse", body: ["browseId": "FEmusic_charts"]))
    }

    func newReleases() async throws -> [HomeSection] {
        parseSections(try await post("browse", body: ["browseId": "FEmusic_new_releases"]))
    }

    func moodAndGenres() async throws -> [HomeSection] {
        parseSections(try await post("browse", body: ["browseId": "FEmusic_moods_and_genres"]))
    }

    func browse(browseId: String, params: String? = nil) async throws -> JSON {
        var body: JSON = ["browseId": browseId]
        if let params { body["params"] = params }
        return try await post("browse", body: body)
    }

    func search(query: String, filter: SearchFilter = .all) async throws -> [HomeSection] {
        var body: JSON = ["query": query]
        if let params = filter.params { body["params"] = params }
        let json = try await post("search", body: body)
        var sections = parseSections(json)
        if filter != .all {
            sections = sections.map { s in
                var s = s
                s.items = s.items.filter {
                    switch (filter, $0) {
                    case (.songs, .song), (.albums, .album), (.artists, .artist), (.playlists, .playlist): return true
                    default: return false
                    }
                }
                return s
            }.filter { !$0.items.isEmpty }
        }
        if Prefs.bool(PrefKey.hideExplicit) {
            sections = sections.map { s in
                var s = s
                s.items = s.items.filter { if case .song(let song) = $0 { return !song.explicit }; return true }
                return s
            }
        }
        return sections
    }

    func searchSuggestions(query: String) async throws -> [String] {
        let json = try await post("music/get_search_suggestions", body: ["input": query])
        return JSONWalk.collect(json, key: "searchSuggestionRenderer")
            .map { JSONWalk.runsText($0["suggestion"]) }
            .filter { !$0.isEmpty }
    }

    func album(browseId: String) async throws -> AlbumPage {
        let json = try await browse(browseId: browseId)
        let header = JSONWalk.first(json, key: "musicResponsiveHeaderRenderer")
            ?? JSONWalk.first(json, key: "musicDetailHeaderRenderer") ?? [:]
        let title = JSONWalk.runsText(header["title"])
        let subtitle = JSONWalk.runs(header["subtitle"])
        let artists = subtitle.compactMap { run -> ArtistRef? in
            guard let name = JSONWalk.str(run["text"]),
                  let bid = JSONWalk.str(JSONWalk.dict(JSONWalk.dict(run["navigationEndpoint"])?["browseEndpoint"])?["browseId"]),
                  bid.hasPrefix("UC") else { return nil }
            return ArtistRef(id: bid, name: name)
        }
        let year = subtitle.compactMap { JSONWalk.str($0["text"]).flatMap(Int.init) }
            .first { (1900...2100).contains($0) }
        var songs: [SongItem] = []
        for item in parseItems(json) {
            if case .song(var s) = item {
                if s.artists.isEmpty { s.artists = artists }
                if s.album == nil { s.album = ArtistRef(id: browseId, name: title) }
                if s.thumbnailURL == nil { s.thumbnailURL = thumbnail(header) }
                songs.append(s)
            }
        }
        return AlbumPage(
            album: AlbumItem(id: browseId, title: title.isEmpty ? "Album" : title,
                             artists: artists, year: year, thumbnailURL: thumbnail(header)),
            songs: songs,
            description: JSONWalk.runsText(JSONWalk.first(json, key: "musicDescriptionShelfRenderer")?["description"] as Any?).nilIfEmpty)
    }

    func artist(browseId: String) async throws -> ArtistPage {
        let json = try await browse(browseId: browseId)
        let header = JSONWalk.first(json, key: "musicImmersiveHeaderRenderer")
            ?? JSONWalk.first(json, key: "musicVisualHeaderRenderer") ?? [:]
        let name = JSONWalk.runsText(header["title"])
        return ArtistPage(
            artist: ArtistItem(id: browseId, name: name.isEmpty ? "Artist" : name,
                               thumbnailURL: thumbnail(header),
                               subscriberCountText: JSONWalk.runsText(header["subscriptionButton"] as Any?).nilIfEmpty),
            sections: parseSections(json),
            description: JSONWalk.runsText(JSONWalk.first(json, key: "musicDescriptionShelfRenderer")?["description"] as Any?).nilIfEmpty)
    }

    func playlist(browseId: String) async throws -> PlaylistPage {
        let json = try await browse(browseId: browseId)
        let header = JSONWalk.first(json, key: "musicResponsiveHeaderRenderer")
            ?? JSONWalk.first(json, key: "musicEditablePlaylistDetailHeaderRenderer")
            ?? JSONWalk.first(json, key: "musicDetailHeaderRenderer") ?? [:]
        let title = JSONWalk.runsText(header["title"])
        var songs: [SongItem] = []
        for item in parseItems(json) { if case .song(let s) = item { songs.append(s) } }
        return PlaylistPage(
            playlist: PlaylistItem(id: browseId, title: title.isEmpty ? "Playlist" : title,
                                   thumbnailURL: thumbnail(header)),
            songs: songs,
            description: JSONWalk.runsText(header["description"] as Any?).nilIfEmpty)
    }

    /// Radio / up-next queue (YouTube.next)
    func next(videoId: String, playlistId: String? = nil) async throws -> [SongItem] {
        var body: JSON = ["videoId": videoId, "isAudioOnly": true]
        if let playlistId { body["playlistId"] = playlistId }
        let json = try await post("next", body: body)
        var songs: [SongItem] = []
        var seen = Set<String>()
        for renderer in JSONWalk.collect(json, key: "playlistPanelVideoRenderer") {
            guard let vid = JSONWalk.str(renderer["videoId"]) else { continue }
            let title = JSONWalk.runsText(renderer["title"])
            let byline = JSONWalk.runs(renderer["longBylineText"] ?? renderer["shortBylineText"])
            let artists = byline.compactMap { run -> ArtistRef? in
                guard let name = JSONWalk.str(run["text"]), name != " • " else { return nil }
                let bid = JSONWalk.str(JSONWalk.dict(JSONWalk.dict(run["navigationEndpoint"])?["browseEndpoint"])?["browseId"])
                return ArtistRef(id: bid, name: name.trimmingCharacters(in: .whitespaces))
            }.filter { !$0.name.isEmpty }
            let duration = JSONWalk.runsText(renderer["lengthText"] as Any?)
            if seen.insert(vid).inserted {
                songs.append(SongItem(id: vid, title: title, artists: artists,
                                      duration: parseDuration(duration),
                                      thumbnailURL: thumbnail(renderer)))
            }
        }
        return songs
    }

    // MARK: - Stream resolution (utils/YTPlayerUtils.kt equivalent)

    struct StreamFormat {
        var url: URL
        var itag: Int
        var bitrate: Int
        var mimeType: String
        var loudnessDb: Double?
        var contentLength: Int64
        var userAgent: String = ""
    }

    /// Clients tried in order — exact presets/order from Android
    private func freshVisitorData(videoId: String) async -> String? {
        if let cached = await VisitorDataCache.shared.get() { return cached }
        // Fast 200-byte visitor_id endpoint (~5x faster than fetching 728KB watch HTML)
        if let url = URL(string: "https://www.youtube.com/youtubei/v1/visitor_id?prettyPrint=false") {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 4
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let body: JSON = ["context": ["client": ["clientName": "WEB", "clientVersion": "2.20260114.01.00"]]]
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
            if let (data, _) = try? await session.data(for: req),
               let json = try? JSONSerialization.jsonObject(with: data) as? JSON,
               let vd = JSONWalk.str(JSONWalk.dict(json["responseContext"])?["visitorData"]),
               !vd.isEmpty {
                await VisitorDataCache.shared.set(vd)
                return vd
            }
        }
        if let url = URL(string: "https://www.youtube.com/watch?v=\(videoId)") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 6
            req.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0.0.0 Safari/537.36", forHTTPHeaderField: "User-Agent")
            if let (data, _) = try? await session.data(for: req),
               let html = String(data: data, encoding: .utf8),
               let r = html.range(of: #""VISITOR_DATA":"([^"]+)""#, options: .regularExpression) {
                let match = String(html[r])
                let vd = match.replacingOccurrences(of: "\"VISITOR_DATA\":\"", with: "")
                    .replacingOccurrences(of: "\"", with: "")
                if !vd.isEmpty {
                    await VisitorDataCache.shared.set(vd)
                    return vd
                }
            }
        }
        return nil
    }

    /// YouTubeClient.kt + YTPlayerUtils STREAM_FALLBACK_CLIENTS, no-auth
    /// clients first (they return plain, non-ciphered URLs). Formats with
    /// only signatureCipher are skipped (no JS decipherer on iOS).
    func playerStream(videoId: String) async throws -> StreamFormat {
        struct Client { let name, version, id, ua: String; let login: Bool; let extra: JSON }
        let clients: [Client] = [
            .init(name: "VISIONOS", version: "0.1", id: "101",
                  ua: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
                  login: false,
                  extra: ["osName": "visionOS", "osVersion": "1.3.21O771", "deviceMake": "Apple", "deviceModel": "RealityDevice14,1"]),
            .init(name: "IOS", version: "20.10.4", id: "5",
                  ua: "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
                  login: false,
                  extra: ["osName": "iPhone", "osVersion": "18.3.2.22D82", "deviceMake": "Apple", "deviceModel": "iPhone16,2"]),
            .init(name: "ANDROID_VR", version: "1.61.48", id: "28",
                  ua: "com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1; Cronet/132.0.6808.3)",
                  login: false,
                  extra: ["osName": "Android", "osVersion": "12", "deviceMake": "Oculus", "deviceModel": "Quest 3", "androidSdkVersion": "32"]),
            .init(name: "ANDROID_VR", version: "1.43.32", id: "28",
                  ua: "com.google.android.apps.youtube.vr.oculus/1.43.32 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1; Cronet/107.0.5284.2)",
                  login: false,
                  extra: ["osName": "Android", "osVersion": "12", "deviceMake": "Oculus", "deviceModel": "Quest 3", "androidSdkVersion": "32"]),
            .init(name: "IOS_MUSIC", version: "7.27.0", id: "26",
                  ua: "com.google.ios.youtubemusic/7.27.0 (iPhone16,2; U; CPU iOS 17_5_1 like Mac OS X;)",
                  login: false,
                  extra: ["osName": "iOS", "osVersion": "17.5.1.21F90", "deviceMake": "Apple", "deviceModel": "iPhone16,2"]),
            .init(name: "ANDROID_TESTSUITE", version: "1.9", id: "30",
                  ua: "com.google.android.youtube/1.9 (Linux; U; Android 15; en_US; Pixel 9 Pro; Build/AP4A.250205.002) gzip",
                  login: false,
                  extra: ["osName": "Android", "osVersion": "15", "deviceMake": "Google", "deviceModel": "Pixel 9 Pro", "androidSdkVersion": "35"]),
            .init(name: "TVHTML5_SIMPLY_EMBEDDED_PLAYER", version: "2.0", id: "85",
                  ua: "Mozilla/5.0 (PlayStation; PlayStation 4/12.02) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.4 Safari/605.1.15",
                  login: true, extra: [:]),
            .init(name: "ANDROID_MUSIC", version: "7.27.52", id: "21",
                  ua: "com.google.android.apps.youtube.music/7.27.52 (Linux; U; Android 15; en_US; Pixel 9 Pro; Build/AP4A.250205.002; Cronet/132.0.6834.79) gzip",
                  login: true,
                  extra: ["osName": "Android", "osVersion": "15", "deviceMake": "Google", "deviceModel": "Pixel 9 Pro", "androidSdkVersion": "35"]),
            .init(name: "WEB_REMIX", version: "1.20260114.01.00", id: "67",
                  ua: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0.0.0 Safari/537.36",
                  login: true, extra: [:]),
        ]
        let freshVD = await freshVisitorData(videoId: videoId)
        let quality = Prefs.string(PrefKey.audioQuality, "AUTO")
        for client in clients {
            var clientDict: JSON = [
                "clientName": client.name, "clientVersion": client.version,
                "hl": "en", "gl": Prefs.string(PrefKey.contentCountry, "IN"),
            ]
            for (k, v) in client.extra { clientDict[k] = v }
            var headers = ["User-Agent": client.ua,
                           "X-YouTube-Client-Name": client.id,
                           "X-YouTube-Client-Version": client.version]
            if client.name == "VISIONOS", let freshVD {
                clientDict["visitorData"] = freshVD
                headers["X-Goog-Visitor-Id"] = freshVD
            } else if client.login {
                let vd = Prefs.string(PrefKey.visitorData)
                if !vd.isEmpty { clientDict["visitorData"] = vd }
            }
            var user: JSON = ["lockedSafetyMode": false]
            let dsid = Prefs.string("dataSyncId")
            if client.login && !dsid.isEmpty { user["onBehalfOfUser"] = dsid }
            var ctx: JSON = ["client": clientDict, "user": user]
            if client.name == "TVHTML5_SIMPLY_EMBEDDED_PLAYER" {
                ctx["thirdParty"] = ["embedUrl": "https://www.youtube.com/watch?v=\(videoId)"] as JSON
            }
            if client.name.hasPrefix("TVHTML5") {
                headers["Origin"] = "https://www.youtube.com"
                headers["Referer"] = "https://www.youtube.com/tv"
                headers["X-Origin"] = "https://www.youtube.com"
            }
            // No playbackContext/signatureTimestamp: Android only sends it
            // for useSignatureTimestamp clients with a fresh sts; a stale
            // hardcoded sts makes every response ciphered/unplayable.
            guard let json = try? await post(
                "player", body: ["videoId": videoId],
                clientContext: ctx, extraHeaders: headers, sendLogin: client.login)
            else { continue }
            let status = JSONWalk.str(JSONWalk.dict(json["playabilityStatus"])?["status"])
            guard status == "OK" else { continue }
            let streaming = JSONWalk.dict(json["streamingData"])
            let loudness = JSONWalk.dict(json["playerConfig"])
                .flatMap { JSONWalk.dict($0["audioConfig"]) }
                .flatMap { $0["loudnessDb"] as? Double }

            // If IOS/client provides a native HLS manifest, AVPlayer plays the full song reliably.
            if let hlsStr = JSONWalk.str(streaming?["hlsManifestUrl"]),
               let hlsUrl = URL(string: hlsStr),
               await validateStreamURL(hlsUrl, userAgent: client.ua, range: nil) {
                return StreamFormat(
                    url: hlsUrl, itag: 0, bitrate: 128_000,
                    mimeType: "application/x-mpegURL",
                    loudnessDb: loudness, contentLength: 0, userAgent: client.ua)
            }

            let formats = (JSONWalk.arr(streaming?["adaptiveFormats"]) +
                           JSONWalk.arr(streaming?["formats"]))
                .compactMap { JSONWalk.dict($0) }
            // iOS AVPlayer plays AAC/mp4a only — opus/webm (itag 251,
            // Android's preference) fails. Filter to audio/mp4 with plain URL.
            let audio = formats.filter {
                let mime = JSONWalk.str($0["mimeType"]) ?? ""
                return mime.hasPrefix("audio/mp4") && JSONWalk.str($0["url"]) != nil
            }
            guard !audio.isEmpty else { continue }
            let sorted = audio.sorted {
                (($0["bitrate"] as? Int) ?? 0) < (($1["bitrate"] as? Int) ?? 0)
            }
            let chosen = quality == "LOW" ? sorted.first! : sorted.last!
            guard let url = URL(string: JSONWalk.str(chosen["url"]) ?? "") else { continue }
            let cl = Int64(JSONWalk.str(chosen["contentLength"]) ?? "") ?? 0
            let candidate = StreamFormat(
                url: url,
                itag: (chosen["itag"] as? Int) ?? 0,
                bitrate: (chosen["bitrate"] as? Int) ?? 0,
                mimeType: JSONWalk.str(chosen["mimeType"]) ?? "",
                loudnessDb: loudness,
                contentLength: cl,
                userAgent: client.ua)
            // Probe the tail of the stream: YouTube caps unauthenticated IOS/ANDROID
            // URLs at 1 MB (~59s) and returns 403 for the tail (causing AVPlayer
            // "unknown error" at 0:00). Only accept URLs whose tail returns 200/206.
            let probeRange = cl > 2048 ? "bytes=\(cl - 2048)-\(cl - 1)" : "bytes=0-0"
            if await validateStreamURL(url, userAgent: client.ua, range: probeRange) {
                return candidate
            }
        }
        // Fallback: extract full pot-signed / HLS stream via offscreen WKWebView.
        if let extracted = await WKWebViewStreamExtractor.shared.extractAudio(videoId: videoId) {
            return StreamFormat(
                url: extracted.url,
                itag: extracted.isHLS ? 0 : 140,
                bitrate: 128_000,
                mimeType: extracted.isHLS ? "application/x-mpegURL" : "audio/mp4",
                loudnessDb: nil,
                contentLength: 0,
                userAgent: extracted.userAgent)
        }
        throw InnerTubeError.noStream
    }

    /// Direct audio/mp4 stream (never HLS .m3u8) for offline file downloads.
    func downloadableAudioStream(videoId: String) async throws -> StreamFormat {
        let visUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        if let freshVD = await freshVisitorData(videoId: videoId) {
            let ctx: JSON = [
                "client": [
                    "clientName": "VISIONOS", "clientVersion": "0.1",
                    "hl": "en", "gl": Prefs.string(PrefKey.contentCountry, "IN"),
                    "visitorData": freshVD,
                    "osName": "visionOS", "osVersion": "1.3.21O771",
                    "deviceMake": "Apple", "deviceModel": "RealityDevice14,1"
                ],
                "user": ["lockedSafetyMode": false]
            ]
            let headers = [
                "User-Agent": visUA,
                "X-YouTube-Client-Name": "101",
                "X-YouTube-Client-Version": "0.1",
                "X-Goog-Visitor-Id": freshVD
            ]
            if let json = try? await post("player", body: ["videoId": videoId],
                                          clientContext: ctx, extraHeaders: headers, sendLogin: false),
               JSONWalk.str(JSONWalk.dict(json["playabilityStatus"])?["status"]) == "OK" {
                let sd = JSONWalk.dict(json["streamingData"])
                let formats = JSONWalk.arr(sd?["adaptiveFormats"]).compactMap { JSONWalk.dict($0) }
                let audio = formats.filter {
                    (JSONWalk.str($0["mimeType"]) ?? "").hasPrefix("audio/mp4") && JSONWalk.str($0["url"]) != nil
                }.sorted { (($0["bitrate"] as? Int) ?? 0) < (($1["bitrate"] as? Int) ?? 0) }
                let quality = Prefs.string(PrefKey.audioQuality, "AUTO")
                if let chosen = (quality == "LOW" ? audio.first : audio.last),
                   let url = URL(string: JSONWalk.str(chosen["url"]) ?? "") {
                    let cl = Int64(JSONWalk.str(chosen["contentLength"]) ?? "") ?? 0
                    return StreamFormat(
                        url: url,
                        itag: (chosen["itag"] as? Int) ?? 140,
                        bitrate: (chosen["bitrate"] as? Int) ?? 128_000,
                        mimeType: JSONWalk.str(chosen["mimeType"]) ?? "audio/mp4",
                        loudnessDb: nil,
                        contentLength: cl,
                        userAgent: visUA)
                }
            }
        }
        return try await playerStream(videoId: videoId)
    }

    private func validateStreamURL(_ url: URL, userAgent: String, range: String?) async -> Bool {
        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if let range { req.setValue(range, forHTTPHeaderField: "Range") }
        do {
            let (_, resp) = try await session.data(for: req)
            if let http = resp as? HTTPURLResponse {
                return http.statusCode == 200 || http.statusCode == 206
            }
        } catch {}
        return false
    }

    func searchYouTubeVideos(query: String) async -> [SongItem] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let q = clean.isEmpty ? "official music video" : clean
        var results: [SongItem] = []
        var seen = Set<String>()
        if let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let url = URL(string: "https://www.youtube.com/results?search_query=\(enc)") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
            if let (data, resp) = try? await session.data(for: req),
               let http = resp as? HTTPURLResponse, http.statusCode == 200,
               let html = String(data: data, encoding: .utf8) {
                let pattern = #""videoId":"([a-zA-Z0-9_-]{11})".*?"title":\{"runs":\[\{"text":"((?:[^"\\]|\\.)+)""#
                let ownerPattern = #""ownerText":\{"runs":\[\{"text":"((?:[^"\\]|\\.)+)""#
                if let regex = try? NSRegularExpression(pattern: pattern),
                   let ownerRegex = try? NSRegularExpression(pattern: ownerPattern) {
                    let ns = html as NSString
                    let matches = regex.matches(in: html, range: NSRange(location: 0, length: ns.length))
                    for m in matches {
                        let vid = ns.substring(with: m.range(at: 1))
                        guard seen.insert(vid).inserted else { continue }
                        let rawTitle = ns.substring(with: m.range(at: 2))
                            .replacingOccurrences(of: "\\u0026", with: "&")
                            .replacingOccurrences(of: "\\\"", with: "\"")
                            .replacingOccurrences(of: "\\/", with: "/")
                        let start = m.range.location
                        let sliceLen = min(1800, ns.length - start)
                        var owner = ""
                        if let om = ownerRegex.firstMatch(in: html, range: NSRange(location: start, length: sliceLen)) {
                            owner = ns.substring(with: om.range(at: 1))
                                .replacingOccurrences(of: "\\u0026", with: "&")
                                .replacingOccurrences(of: "\\\"", with: "\"")
                        }
                        results.append(SongItem(
                            id: vid,
                            title: rawTitle,
                            artists: owner.isEmpty ? [] : [ArtistRef(id: nil, name: owner)],
                            thumbnailURL: URL(string: "https://i.ytimg.com/vi/\(vid)/hqdefault.jpg"),
                            explicit: false
                        ))
                        if results.count >= 15 { break }
                    }
                }
            }
        }
        if results.isEmpty, let sections = try? await search(query: q, filter: .all) {
            for item in sections.flatMap(\.items) {
                if case .song(let s) = item, seen.insert(s.id).inserted {
                    results.append(s)
                }
            }
        }
        return results
    }

    func resolveVideoStream(videoId: String) async -> (url: URL, userAgent: String?)? {
        if let freshVD = await freshVisitorData(videoId: videoId) {
            let visUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
            let visCtx: JSON = [
                "client": [
                    "clientName": "VISIONOS", "clientVersion": "0.1",
                    "hl": "en", "gl": Prefs.string(PrefKey.contentCountry, "IN"),
                    "visitorData": freshVD,
                    "osName": "visionOS", "osVersion": "1.3.21O771",
                    "deviceMake": "Apple", "deviceModel": "RealityDevice14,1"
                ],
                "user": ["lockedSafetyMode": false]
            ]
            let visHeaders = [
                "User-Agent": visUA,
                "X-YouTube-Client-Name": "101",
                "X-YouTube-Client-Version": "0.1",
                "X-Goog-Visitor-Id": freshVD
            ]
            if let json = try? await post("player", body: ["videoId": videoId],
                                          clientContext: visCtx, extraHeaders: visHeaders, sendLogin: false),
               JSONWalk.str(JSONWalk.dict(json["playabilityStatus"])?["status"]) == "OK",
               let hlsStr = JSONWalk.str(JSONWalk.dict(json["streamingData"])?["hlsManifestUrl"]),
               let hlsUrl = URL(string: hlsStr),
               await validateStreamURL(hlsUrl, userAgent: visUA, range: nil) {
                return (hlsUrl, visUA)
            }
        }
        let iosUA = "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"
        let ctx: JSON = [
            "client": [
                "clientName": "IOS", "clientVersion": "20.10.4",
                "hl": "en", "gl": Prefs.string(PrefKey.contentCountry, "IN"),
                "osName": "iPhone", "osVersion": "18.3.2.22D82",
                "deviceMake": "Apple", "deviceModel": "iPhone16,2"
            ],
            "user": ["lockedSafetyMode": false]
        ]
        let headers = [
            "User-Agent": iosUA,
            "X-YouTube-Client-Name": "5",
            "X-YouTube-Client-Version": "20.10.4"
        ]
        if let json = try? await post("player", body: ["videoId": videoId],
                                      clientContext: ctx, extraHeaders: headers, sendLogin: false),
           JSONWalk.str(JSONWalk.dict(json["playabilityStatus"])?["status"]) == "OK" {
            let sd = JSONWalk.dict(json["streamingData"])
            if let hlsStr = JSONWalk.str(sd?["hlsManifestUrl"]),
               let hlsUrl = URL(string: hlsStr),
               await validateStreamURL(hlsUrl, userAgent: iosUA, range: nil) {
                return (hlsUrl, iosUA)
            }
            let muxed = JSONWalk.arr(sd?["formats"]).compactMap { JSONWalk.dict($0) }
                .filter { (JSONWalk.str($0["mimeType"]) ?? "").hasPrefix("video/mp4") && JSONWalk.str($0["url"]) != nil }
                .sorted { (($0["height"] as? Int) ?? 0) > (($1["height"] as? Int) ?? 0) }
            for fmt in muxed {
                if let url = URL(string: JSONWalk.str(fmt["url"]) ?? "") {
                    let cl = Int64(JSONWalk.str(fmt["contentLength"]) ?? "") ?? 0
                    let probe = cl > 2048 ? "bytes=\(cl - 2048)-\(cl - 1)" : "bytes=0-0"
                    if await validateStreamURL(url, userAgent: iosUA, range: probe) {
                        return (url, iosUA)
                    }
                }
            }
        }
        if let extracted = await WKWebViewStreamExtractor.shared.extractVideo(videoId: videoId) {
            return (extracted.url, extracted.userAgent)
        }
        return nil
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
