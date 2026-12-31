import Foundation
import CryptoKit

// ============================================================================
// LINE-BY-LINE PORT — Batch 3B: :canvas (9 files) + :shazamkit (3 files)
//
// canvas/src/main/kotlin/com/arturo254/opentune/canvas/CanvasArtwork.kt (37)
// canvas/src/main/kotlin/com/arturo254/opentune/canvas/CanvasCacheManager.kt (293)
// canvas/src/main/kotlin/com/arturo254/opentune/canvas/models/CanvasArtworkModel.kt (32)
// canvas/src/main/kotlin/com/arturo254/opentune/canvas/providers/AppleMusicArtistBackgroundProvider.kt (176)
// canvas/src/main/kotlin/com/arturo254/opentune/canvas/providers/AppleMusicArtworkProvider.kt (296)
// canvas/src/main/kotlin/com/arturo254/opentune/canvas/providers/AppleMusicCanvasProvider.kt (401)
// canvas/src/main/kotlin/com/arturo254/opentune/canvas/providers/CustomCanvasProvider.kt (463)
// canvas/src/main/kotlin/com/arturo254/opentune/canvas/providers/GlobalLog.kt (62)
// canvas/src/main/kotlin/com/arturo254/opentune/canvas/providers/TidalCanvasProvider.kt (215)
// shazamkit/src/main/kotlin/com/arturo254/opentune/shazamkit/models/ShazamModels.kt (317)
// shazamkit/src/main/kotlin/com/arturo254/opentune/shazamkit/Shazam.kt (457)
// shazamkit/src/main/kotlin/com/arturo254/opentune/shazamkit/ShazamSignatureGenerator.kt (465)
// Total Kotlin: 3,214 lines.
//
// Mapping notes:
// - Kotlin `object` -> Swift `enum` with static members (or final class where
//   mutable state needs locking); ConcurrentHashMap -> NSLock-guarded dict;
//   runCatching{}.getOrNull() -> do/catch returning nil; Ktor -> URLSession
//   with the same timeouts (connect/request/socket collapsed to
//   timeoutIntervalForRequest/Resource, the closest URLSession equivalents).
// - Embedded credential values from Android (Apple Music web-player JWT in
//   AppleMusicCanvasProvider/AppleMusicArtistBackgroundProvider, Tidal embed
//   token in TidalCanvasProvider) are NOT copied. They are read from
//   UserDefaults keys "appleMusicToken" / "tidalToken" (placeholder caption
//   at each site); empty token -> provider returns nil, except the Apple
//   iTunes-web fallback which needs no token, exactly as Android.
// - Shazam: the DejaVu signature generator + amp.shazam.com client are ported
//   exactly. On iOS the preferred path is native ShazamKit (SHSession, see
//   MusicRecognizer in Integrations.swift); this port keeps the Android
//   signature/endpoint path available for parity/testing.
// ============================================================================

// MARK: - Shared JSON / HTTP helpers (Ktor + kotlinx.serialization equivalents)

typealias OTCanvasJSONObject = [String: Any]

enum OTCanvasJSON {
    static func object(_ data: Data) -> OTCanvasJSONObject? {
        (try? JSONSerialization.jsonObject(with: data)) as? OTCanvasJSONObject
    }
    static func dict(_ value: Any?) -> OTCanvasJSONObject? { value as? OTCanvasJSONObject }
    static func array(_ value: Any?) -> [Any]? { value as? [Any] }
    static func string(_ value: Any?) -> String? {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return nil
    }
    static func bool(_ value: Any?) -> Bool? {
        if let b = value as? Bool { return b }
        if let s = value as? String { return Bool(s) }
        return nil
    }
}

enum OTCanvasHTTP {
    /// Ktor client.get { parameter/header } equivalent. Returns (status, body).
    static func get(
        _ urlString: String,
        parameters: [(String, String)] = [],
        headers: [String: String] = [:],
        timeoutSeconds: TimeInterval = 25
    ) async -> (status: Int, data: Data)? {
        guard var components = URLComponents(string: urlString) else { return nil }
        if !parameters.isEmpty {
            components.queryItems = parameters.map { URLQueryItem(name: $0.0, value: $0.1) }
        }
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = timeoutSeconds
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = timeoutSeconds
        configuration.timeoutIntervalForResource = timeoutSeconds
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse else { return nil }
        return (http.statusCode, data)
    }
}

/// ConcurrentHashMap<String, CacheEntry> with 24h TTL, as in every provider.
final class OTCanvasTTLCache<Value> {
    private struct Entry { let value: Value?; let expiresAtMs: Int64 }
    private var storage: [String: Entry] = [:]
    private let lock = NSLock()
    let ttlMs: Int64

    init(ttlMs: Int64 = 1000 * 60 * 60 * 24) { self.ttlMs = ttlMs }

    /// Returns (hit, value): Kotlin `cache[key]?.takeIf { fresh }?.let { return it.value }`
    /// caches nulls too, so a hit may carry a nil value.
    func lookup(_ key: String) -> (hit: Bool, value: Value?) {
        lock.lock(); defer { lock.unlock() }
        guard let entry = storage[key],
              entry.expiresAtMs > OTCanvasTime.nowMs() else { return (false, nil) }
        return (true, entry.value)
    }

    func store(_ key: String, _ value: Value?) {
        lock.lock(); defer { lock.unlock() }
        storage[key] = Entry(value: value, expiresAtMs: OTCanvasTime.nowMs() + ttlMs)
    }
}

enum OTCanvasTime {
    static func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
}

enum OTCanvasText {
    /// Kotlin Regex.split with IGNORE_CASE.
    static func split(_ input: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return [input]
        }
        let ns = input as NSString
        var parts: [String] = []
        var lastEnd = 0
        for match in regex.matches(in: input, range: NSRange(location: 0, length: ns.length)) {
            parts.append(ns.substring(with: NSRange(location: lastEnd, length: match.range.location - lastEnd)))
            lastEnd = match.range.location + match.range.length
        }
        parts.append(ns.substring(from: lastEnd))
        return parts
    }

    static let artistSplitPattern =
        #"(?:\s*,\s*|\s*&\s*|\s+×\s+|\s+x\s+|\bfeat\.?\b|\bft\.?\b|\bfeaturing\b|\bwith\b)"#

    /// artistMatches() shared by AppleMusicCanvasProvider / TidalCanvasProvider.
    static func artistMatches(requested: String, returned: String) -> Bool {
        let req = split(requested, pattern: artistSplitPattern)
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }
        let ret = split(returned, pattern: artistSplitPattern)
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }
        return req.contains { r in ret.contains { $0.contains(r) || r.contains($0) } }
    }

    static func cacheKey(_ prefix: String, _ parts: [String]) -> String {
        prefix + "|" + parts.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .joined(separator: "|")
    }
}

// MARK: - CanvasArtwork.kt (37) + models/CanvasArtworkModel.kt (32)
// Both Kotlin files declare the same data class (canvas.CanvasArtwork and
// canvas.models.CanvasArtwork); ported once as OTCanvasArtworkModel.

struct OTCanvasArtworkModel: Codable, Equatable {
    var name: String?
    var artist: String?
    var albumId: String?
    var albumName: String?
    var `static`: String?
    /// URL horizontal/cuadrada animada (HLS .m3u8 o .mp4).
    var animated: String?
    /// URL vertical animada (9:16). Disponible en algunos proveedores.
    var animatedVertical: String?
    /// Alias legacy — algunos proveedores retornan la URL aquí.
    var videoUrl: String?
    var videoUrlVertical: String?

    /// URL de animación preferida (horizontal).
    var preferredAnimationUrl: String? { animated ?? videoUrl }
    /// URL de animación vertical (portrait).
    var preferredVerticalAnimationUrl: String? { animatedVertical ?? videoUrlVertical }
}

// MARK: - providers/GlobalLog.kt (62)

struct OTLogEntry: Equatable {
    let time: Int64
    let level: Int
    let tag: String?
    let message: String
}

/// Android Log priority constants used by GlobalLog.format.
enum OTAndroidLogLevel {
    static let verbose = 2
    static let debug = 3
    static let info = 4
    static let warn = 5
    static let error = 6
}

enum OTGlobalLog {
    private static let maxEntries = 500
    private static let lock = NSLock()
    private static var storage: [OTLogEntry] = []

    /// StateFlow<List<LogEntry>> equivalent (snapshot read).
    static var logs: [OTLogEntry] {
        lock.lock(); defer { lock.unlock() }
        return storage
    }

    static func append(level: Int, tag: String?, message: String) {
        let entry = OTLogEntry(time: OTCanvasTime.nowMs(), level: level, tag: tag, message: message)
        lock.lock(); defer { lock.unlock() }
        storage = Array((storage + [entry]).suffix(maxEntries))
    }

    static func clear() {
        lock.lock(); defer { lock.unlock() }
        storage = []
    }

    static func format(_ entry: OTLogEntry) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        let ts = formatter.string(from: Date(timeIntervalSince1970: Double(entry.time) / 1000))
        let lvl: String
        switch entry.level {
        case OTAndroidLogLevel.verbose: lvl = "V"
        case OTAndroidLogLevel.debug: lvl = "D"
        case OTAndroidLogLevel.info: lvl = "I"
        case OTAndroidLogLevel.warn: lvl = "W"
        case OTAndroidLogLevel.error: lvl = "E"
        default: lvl = "?"
        }
        return "[\(ts)] \(lvl)/\(entry.tag ?? ""): \(entry.message)"
    }
}

/// Timber.Tree that forwards logs to GlobalLog.
struct OTGlobalLogTree {
    func log(priority: Int, tag: String?, message: String, error: Error? = nil) {
        let final = error.map { "\(message)\n\($0)" } ?? message
        OTGlobalLog.append(level: priority, tag: tag, message: final)
    }
}

// MARK: - CanvasCacheManager.kt (293)

struct OTCachedCanvas: Codable, Equatable {
    let id: String
    let artist: String
    let album: String
    let song: String?
    let url: String
    let type: String
    let cachedAt: Int64
    let expiresAt: Int64
    let filePath: String
}

enum OTCanvasCacheManager {
    private static let cacheDirName = "canvas_video_cache"
    private static let metadataFileName = "canvas_metadata.json"

    private static let lock = NSLock()
    private static var cacheDir: URL?
    private static var metadataFile: URL?
    private static var memoryCache: [String: OTCachedCanvas] = [:]
    private static var urlCache: [String: String] = [:]
    private static var initialized = false

    /// init(context): filesDir -> Application Support.
    static func initialize() {
        lock.lock(); defer { lock.unlock() }
        if initialized { return }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent(cacheDirName, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        cacheDir = dir
        metadataFile = dir.appendingPathComponent(metadataFileName)
        loadMetadataLocked()
        initialized = true
    }

    private static func ensureInitialized() -> Bool { initialized }

    static func cacheCanvas(
        id: String, artist: String, album: String, song: String?,
        url: String, videoData: Data
    ) async -> Bool {
        guard ensureInitialized() else { return false }
        lock.lock(); defer { lock.unlock() }
        guard let dir = cacheDir else { return false }
        do {
            let fileName = "\(id).\(getFileExtension(url))"
            let videoFile = dir.appendingPathComponent(fileName)
            try videoData.write(to: videoFile)
            // ✅ SIN EXPIRACIÓN
            let cached = OTCachedCanvas(
                id: id, artist: artist, album: album, song: song, url: url,
                type: getFileExtension(url), cachedAt: OTCanvasTime.nowMs(),
                expiresAt: Int64.max, filePath: videoFile.path)
            memoryCache[id] = cached
            urlCache[url] = id
            saveMetadataLocked()
            return true
        } catch {
            return false
        }
    }

    static func getCachedCanvas(id: String) async -> OTCachedCanvas? {
        guard ensureInitialized() else { return nil }
        lock.lock(); defer { lock.unlock() }
        if let cached = memoryCache[id] {
            if FileManager.default.fileExists(atPath: cached.filePath) {
                // ✅ Nunca expira (o verifica si es Long.MAX_VALUE)
                if cached.expiresAt == Int64.max || OTCanvasTime.nowMs() < cached.expiresAt {
                    return cached
                }
                removeFromCacheLocked(id)
                return nil
            }
            removeFromCacheLocked(id)
            return nil
        }
        return nil
    }

    static func getCachedCanvasByUrl(_ url: String) async -> OTCachedCanvas? {
        guard ensureInitialized() else { return nil }
        let id: String? = {
            lock.lock(); defer { lock.unlock() }
            return urlCache[url]
        }()
        if let id { return await getCachedCanvas(id: id) }
        return nil
    }

    static func isCached(id: String) async -> Bool {
        guard ensureInitialized() else { return false }
        lock.lock(); defer { lock.unlock() }
        guard let cached = memoryCache[id] else { return false }
        return FileManager.default.fileExists(atPath: cached.filePath)
    }

    static func isCachedByUrl(_ url: String) async -> Bool {
        guard ensureInitialized() else { return false }
        let id: String? = {
            lock.lock(); defer { lock.unlock() }
            return urlCache[url]
        }()
        guard let id else { return false }
        return await isCached(id: id)
    }

    static func removeFromCache(id: String) async {
        guard ensureInitialized() else { return }
        lock.lock(); defer { lock.unlock() }
        removeFromCacheLocked(id)
    }

    private static func removeFromCacheLocked(_ id: String) {
        if let cached = memoryCache.removeValue(forKey: id) {
            urlCache.removeValue(forKey: cached.url)
            try? FileManager.default.removeItem(atPath: cached.filePath)
            saveMetadataLocked()
        }
    }

    static func clearCache() async {
        guard ensureInitialized() else { return }
        lock.lock(); defer { lock.unlock() }
        memoryCache.removeAll()
        urlCache.removeAll()
        if let dir = cacheDir,
           let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) {
            for name in files where name != metadataFileName {
                try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
            }
        }
        if let metadataFile { try? FileManager.default.removeItem(at: metadataFile) }
        saveMetadataLocked()
    }

    static func getCacheSize() async -> Int64 {
        guard ensureInitialized() else { return 0 }
        lock.lock(); defer { lock.unlock() }
        guard let dir = cacheDir,
              let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path)
        else { return 0 }
        var size: Int64 = 0
        for name in files where name != metadataFileName {
            let path = dir.appendingPathComponent(name).path
            if let attrs = try? FileManager.default.attributesOfItem(atPath: path),
               let fileSize = attrs[.size] as? NSNumber {
                size += fileSize.int64Value
            }
        }
        return size
    }

    static func getCacheCount() async -> Int {
        guard ensureInitialized() else { return 0 }
        lock.lock(); defer { lock.unlock() }
        return memoryCache.count
    }

    static func isInitialized() -> Bool { initialized }

    private static func loadMetadataLocked() {
        guard let file = metadataFile,
              let data = try? Data(contentsOf: file),
              let list = try? JSONDecoder().decode([OTCachedCanvas].self, from: data)
        else { return }
        let now = OTCanvasTime.nowMs()
        let valid = list.filter { $0.expiresAt == Int64.max || $0.expiresAt > now }
        for cached in valid where FileManager.default.fileExists(atPath: cached.filePath) {
            memoryCache[cached.id] = cached
            urlCache[cached.url] = cached.id
        }
        if valid.count != list.count { saveMetadataLocked() }
    }

    private static func saveMetadataLocked() {
        guard let file = metadataFile,
              let data = try? JSONEncoder().encode(Array(memoryCache.values))
        else { return }
        try? data.write(to: file)
    }

    private static func getFileExtension(_ url: String) -> String {
        guard let lastDot = url.lastIndex(of: "."),
              url.distance(from: url.startIndex, to: lastDot) > 0 else { return "mp4" }
        let ext = String(url[url.index(after: lastDot)...])
        return ext.count <= 5 ? ext : "mp4"
    }
}

// MARK: - providers/TidalCanvasProvider.kt (215)
// Proveedor de canvas de Tidal — usa el token público del embed player.
// Retorna MP4 directos (no HLS).
// NOTE: Android embeds TIDAL_TOKEN; not copied — read from UserDefaults
// "tidalToken" (placeholder). Empty token -> provider returns nil.

enum OTTidalCanvasProvider {
    private static let baseURL = "https://api.tidal.com/v1/"
    private static var tidalToken: String {
        UserDefaults.standard.string(forKey: "tidalToken") ?? ""
    }
    private static let cache = OTCanvasTTLCache<OTCanvasArtworkModel>()

    private static var countryCode: String {
        let country = Locale.current.region?.identifier ?? ""
        return country.count == 2 ? country.uppercased() : "US"
    }

    static func getBySongArtist(
        song: String, artist: String, album: String? = nil
    ) async -> OTCanvasArtworkModel? {
        let key = OTCanvasText.cacheKey("track", [song, artist, album ?? ""])
        let hit = cache.lookup(key)
        if hit.hit { return hit.value }
        let query = (album?.isEmpty == false) ? "\(album!) \(artist) \(song)" : "\(artist) \(song)"
        let result = await searchOnTidal(
            query: query, types: "TRACKS", songValidation: song, artistValidation: artist)
        cache.store(key, result)
        return result
    }

    static func getByAlbumArtist(album: String, artist: String) async -> OTCanvasArtworkModel? {
        let key = OTCanvasText.cacheKey("album", [album, artist])
        let hit = cache.lookup(key)
        if hit.hit { return hit.value }
        let result = await searchOnTidal(
            query: "\(album) \(artist)", types: "ALBUMS",
            songValidation: nil, artistValidation: artist, albumValidation: album)
        cache.store(key, result)
        return result
    }

    private static func searchOnTidal(
        query: String, types: String,
        songValidation: String? = nil, artistValidation: String? = nil,
        albumValidation: String? = nil
    ) async -> OTCanvasArtworkModel? {
        guard !tidalToken.isEmpty else { return nil }
        guard let response = await OTCanvasHTTP.get(
            baseURL + "search",
            parameters: [("query", query), ("limit", "10"),
                         ("types", types), ("countryCode", countryCode)],
            headers: ["X-Tidal-Token": tidalToken],
            timeoutSeconds: 30),
            response.status == 200,
            let root = OTCanvasJSON.object(response.data),
            let section = findSearchSection(root, key: types.lowercased()),
            let items = OTCanvasJSON.array(OTCanvasJSON.dict(section)?["items"])
        else { return nil }

        for item in items {
            guard let obj = OTCanvasJSON.dict(item) else { continue }
            let resultTitle = OTCanvasJSON.string(obj["title"])
            if let songValidation, let resultTitle,
               resultTitle.range(of: songValidation, options: .caseInsensitive) == nil {
                continue
            }
            if let albumValidation, let resultTitle,
               resultTitle.range(of: albumValidation, options: .caseInsensitive) == nil,
               albumValidation.range(of: resultTitle, options: .caseInsensitive) == nil {
                continue
            }
            let artists = OTCanvasJSON.array(obj["artists"])
            let primaryArtist =
                OTCanvasJSON.string(OTCanvasJSON.dict(obj["artist"])?["name"])
                ?? OTCanvasJSON.string(OTCanvasJSON.dict(artists?.first)?["name"])
            if let artistValidation, let primaryArtist,
               !OTCanvasText.artistMatches(requested: artistValidation, returned: primaryArtist) {
                continue
            }
            let albumObj = types == "TRACKS" ? OTCanvasJSON.dict(obj["album"]) : obj
            let videoCover = OTCanvasJSON.string(albumObj?["videoCover"])
            if let videoCover, !videoCover.isEmpty,
               let videoUrl = formatVideoUrl(videoCover) {
                return OTCanvasArtworkModel(
                    name: resultTitle ?? songValidation ?? albumValidation ?? "",
                    artist: primaryArtist ?? artistValidation ?? "",
                    albumName: types == "TRACKS"
                        ? OTCanvasJSON.string(albumObj?["title"]) : resultTitle,
                    videoUrl: videoUrl)
            }
        }
        return nil
    }

    private static func findSearchSection(_ source: Any, key: String) -> Any? {
        if let dict = source as? OTCanvasJSONObject {
            if OTCanvasJSON.array(dict["items"]) != nil { return dict }
            if let value = dict[key], let found = findSearchSection(value, key: key) {
                return found
            }
            for value in dict.values {
                if let found = findSearchSection(value, key: key) { return found }
            }
        } else if let array = source as? [Any] {
            for element in array {
                if let found = findSearchSection(element, key: key) { return found }
            }
        }
        return nil
    }

    static func formatVideoUrl(_ id: String) -> String? {
        let parts = id.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 5 else { return nil }
        return "https://resources.tidal.com/videos/\(parts[0])/\(parts[1])/\(parts[2])/\(parts[3])/\(parts[4])/1280x1280.mp4"
    }
}

// MARK: - providers/AppleMusicArtworkProvider.kt (296)
// API: https://artwork.m8tec.top/api/v1/
//   GET /artwork/search?artist=ARTIST&album=ALBUM&title=TRACK
//   GET /artwork/url?url=APPLE_MUSIC_URL

enum OTAppleMusicArtworkProvider {
    private static let apiBaseURL = "https://artwork.m8tec.top/api/v1"
    private static let appleMusicTimeoutMs: TimeInterval = 30
    private static let cache = OTCanvasTTLCache<OTCanvasArtworkModel>()

    static func getBySongArtist(
        song: String, artist: String, album: String? = nil
    ) async -> OTCanvasArtworkModel? {
        let key = OTCanvasText.cacheKey("song", [song, artist, album ?? ""])
        let hit = cache.lookup(key)
        if hit.hit { return hit.value }
        let result = await searchArtwork(artist: artist, album: album ?? song, title: song)
        cache.store(key, result)
        return result
    }

    static func getByAlbumArtist(album: String, artist: String) async -> OTCanvasArtworkModel? {
        let key = OTCanvasText.cacheKey("album", [album, artist])
        let hit = cache.lookup(key)
        if hit.hit { return hit.value }
        let result = await searchArtwork(artist: artist, album: album, title: nil)
        cache.store(key, result)
        return result
    }

    static func getByAppleMusicUrl(_ url: String) async -> OTCanvasArtworkModel? {
        if url.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
        let key = "url|\(url)"
        let hit = cache.lookup(key)
        if hit.hit { return hit.value }
        let result = await fetchArtworkByUrl(url)
        cache.store(key, result)
        return result
    }

    private static func searchArtwork(
        artist: String, album: String, title: String? = nil
    ) async -> OTCanvasArtworkModel? {
        var parameters = [("artist", artist), ("album", album)]
        if let title { parameters.append(("title", title)) }
        guard let response = await OTCanvasHTTP.get(
            apiBaseURL + "/artwork/search", parameters: parameters,
            timeoutSeconds: appleMusicTimeoutMs),
            response.status == 200,
            let root = OTCanvasJSON.object(response.data)
        else { return nil }
        return parseArtworkResponse(root)
    }

    private static func fetchArtworkByUrl(_ url: String) async -> OTCanvasArtworkModel? {
        guard let response = await OTCanvasHTTP.get(
            apiBaseURL + "/artwork/url", parameters: [("url", url)],
            timeoutSeconds: appleMusicTimeoutMs),
            response.status == 200,
            let root = OTCanvasJSON.object(response.data)
        else { return nil }
        return parseArtworkResponse(root)
    }

    private static func parseArtworkResponse(_ json: OTCanvasJSONObject) -> OTCanvasArtworkModel? {
        let name = OTCanvasJSON.string(json["name"])
        let artist = OTCanvasJSON.string(json["artistName"])
        let albumId = OTCanvasJSON.string(json["albumId"])
        let albumName = OTCanvasJSON.string(json["albumName"])
            ?? OTCanvasJSON.string(json["album"])
        let animatedUrl = OTCanvasJSON.string(json["url"])
            ?? OTCanvasJSON.string(json["hlsUrl"])
            ?? OTCanvasJSON.string(json["videoUrl"])
        let animatedVerticalUrl = OTCanvasJSON.string(json["tallUrl"])
            ?? OTCanvasJSON.string(json["verticalUrl"])
            ?? OTCanvasJSON.string(json["tall"])
        let staticUrl = OTCanvasJSON.string(json["static"])
            ?? OTCanvasJSON.string(json["staticUrl"])
            ?? OTCanvasJSON.string(json["image"])
        let data = OTCanvasJSON.dict(json["data"])
        let finalAnimatedUrl = animatedUrl
            ?? OTCanvasJSON.string(data?["url"])
            ?? OTCanvasJSON.string(data?["hlsUrl"])
        let finalTallUrl = animatedVerticalUrl
            ?? OTCanvasJSON.string(data?["tallUrl"])
            ?? OTCanvasJSON.string(data?["verticalUrl"])
        let finalStaticUrl = staticUrl
            ?? OTCanvasJSON.string(data?["static"])
            ?? OTCanvasJSON.string(data?["image"])
        guard finalAnimatedUrl != nil || finalTallUrl != nil else { return nil }
        return OTCanvasArtworkModel(
            name: name ?? albumName, artist: artist, albumId: albumId,
            albumName: albumName, static: finalStaticUrl,
            animated: finalAnimatedUrl, animatedVertical: finalTallUrl,
            videoUrl: finalAnimatedUrl, videoUrlVertical: finalTallUrl)
    }
}

// MARK: - providers/AppleMusicCanvasProvider.kt (401)
// Proveedor de canvas de Apple Music — usa el JWT público del web player.
// Retorna streams HLS (.m3u8).
// NOTE: Android embeds APPLE_MUSIC_TOKEN (web-player JWT); not copied —
// read from UserDefaults "appleMusicToken" (placeholder). The iTunes-web
// fallback needs no token and runs regardless, as in Android.

enum OTAppleMusicCanvasProvider {
    private static var appleMusicToken: String {
        UserDefaults.standard.string(forKey: "appleMusicToken") ?? ""
    }
    private static let ampBaseURL = "https://amp-api.music.apple.com"
    private static let cache = OTCanvasTTLCache<OTCanvasArtworkModel>()
    private static let userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"

    private static var ampHeaders: [String: String] {
        ["Authorization": "Bearer \(appleMusicToken)",
         "Origin": "https://music.apple.com",
         "Referer": "https://music.apple.com/",
         "User-Agent": userAgent]
    }

    static func getBySongArtist(
        song: String, artist: String, album: String? = nil, storefront: String = "us"
    ) async -> OTCanvasArtworkModel? {
        let key = OTCanvasText.cacheKey("song", [song, artist, album ?? "", storefront])
        let hit = cache.lookup(key)
        if hit.hit { return hit.value }
        var result = await searchAndFetchMotion(
            term: song, artist: artist, album: album, storefront: storefront, type: "songs")
        if result == nil {
            result = await fetchMotionFromItunesWeb(song: song, artist: artist, album: album)
        }
        cache.store(key, result)
        return result
    }

    private static func fetchMotionFromItunesWeb(
        song: String, artist: String, album: String?
    ) async -> OTCanvasArtworkModel? {
        let cleanArtist = artist.split(whereSeparator: { ",&•".contains($0) })
            .first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        let cleanTitle = song
            .replacingOccurrences(of: #"\([^)]*\)|\[[^\]]*\]"#, with: " ",
                                  options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        let albumTerm = (album?.isEmpty == false
            && album!.lowercased() != "single") ? album! : cleanTitle
        let term = [cleanArtist, albumTerm].filter { !$0.isEmpty }
            .joined(separator: " ").trimmingCharacters(in: .whitespaces)
        if term.isEmpty { return nil }

        guard let searchResp = await OTCanvasHTTP.get(
            "https://itunes.apple.com/search",
            parameters: [("term", term), ("entity", "song"), ("limit", "6")],
            headers: ["User-Agent": userAgent], timeoutSeconds: 25),
            searchResp.status == 200,
            let root = OTCanvasJSON.object(searchResp.data),
            let results = OTCanvasJSON.array(root["results"])
        else { return nil }

        let hit = results.compactMap { OTCanvasJSON.dict($0) }.first {
            (OTCanvasJSON.string($0["collectionViewUrl"]) ?? "")
                .hasPrefix("https://music.apple.com/")
        }
        guard let hit, let pageUrl = OTCanvasJSON.string(hit["collectionViewUrl"]),
              let htmlResp = await OTCanvasHTTP.get(
                pageUrl,
                headers: ["User-Agent": userAgent,
                          "Accept-Language": "en-US,en;q=0.9"],
                timeoutSeconds: 25),
              htmlResp.status == 200,
              let html = String(data: htmlResp.data, encoding: .utf8)
        else { return nil }

        let squarePattern = #""motion(?:DetailSquare|SquareVideo1x1)"\s*:\s*\{[^}]*"video"\s*:\s*"(https:[^"]+\.m3u8[^"]*)""#
        let mvodPattern = #"https://mvod\.itunes\.apple\.com/[^"'\\\s]+\.m3u8[^"'\\\s]*"#
        var rawUrl: String?
        if let regex = try? NSRegularExpression(pattern: squarePattern, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
           match.numberOfRanges > 1,
           let range = Range(match.range(at: 1), in: html) {
            rawUrl = String(html[range])
        } else if let regex = try? NSRegularExpression(pattern: mvodPattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                  let range = Range(match.range, in: html) {
            rawUrl = String(html[range])
        }
        guard let url = rawUrl?
            .replacingOccurrences(of: "\\u002F", with: "/")
            .replacingOccurrences(of: "\\/", with: "/")
        else { return nil }

        return OTCanvasArtworkModel(
            name: OTCanvasJSON.string(hit["trackName"]) ?? song,
            artist: OTCanvasJSON.string(hit["artistName"]) ?? artist,
            albumName: OTCanvasJSON.string(hit["collectionName"]) ?? album,
            animated: url)
    }

    static func getByAlbumArtist(
        album: String, artist: String, storefront: String = "us"
    ) async -> OTCanvasArtworkModel? {
        let key = OTCanvasText.cacheKey("album", [album, artist, storefront])
        let hit = cache.lookup(key)
        if hit.hit { return hit.value }
        let result = await searchAndFetchMotion(
            term: album, artist: artist, album: album, storefront: storefront, type: "albums")
        cache.store(key, result)
        return result
    }

    private static func searchAndFetchMotion(
        term: String, artist: String, album: String?, storefront: String, type: String
    ) async -> OTCanvasArtworkModel? {
        guard !appleMusicToken.isEmpty else { return nil }
        var query = term.range(of: artist, options: .caseInsensitive) != nil
            ? term : "\(artist) \(term)"
        if let album, !album.isEmpty,
           query.range(of: album, options: .caseInsensitive) == nil {
            query = "\(query) \(album)"
        }
        guard let response = await OTCanvasHTTP.get(
            "\(ampBaseURL)/v1/catalog/\(storefront)/search",
            parameters: [("term", query), ("types", type), ("limit", "10"),
                         ("extend", "editorialVideo"), ("include", "albums")],
            headers: ampHeaders, timeoutSeconds: 25),
            response.status == 200,
            let root = OTCanvasJSON.object(response.data),
            let results = OTCanvasJSON.array(
                OTCanvasJSON.dict(OTCanvasJSON.dict(root["results"])?[type])?["data"])
        else { return nil }

        let blacklist = ["playlist", "set list", "essentials", "dj mix", "mixed",
                         "apple music", "today's hits", "session"]
        var scored: [(Int, OTCanvasJSONObject)] = []
        for item in results {
            guard let obj = OTCanvasJSON.dict(item),
                  let attributes = OTCanvasJSON.dict(obj["attributes"]) else { continue }
            let resultArtistName = OTCanvasJSON.string(attributes["artistName"]) ?? ""
            let resultName = OTCanvasJSON.string(attributes["name"]) ?? ""
            let resultCollectionName = OTCanvasJSON.string(attributes["collectionName"]) ?? ""
            let nameLower = resultName.lowercased()
            let collLower = resultCollectionName.lowercased()
            if blacklist.contains(where: { nameLower.contains($0) || collLower.contains($0) }) {
                continue
            }
            if !OTCanvasText.artistMatches(requested: artist, returned: resultArtistName) {
                continue
            }
            var score = resultArtistName.lowercased() == artist.lowercased() ? 10 : 5
            let nameMatch = resultName.lowercased() == term.lowercased()
            let nameFuzzy = resultName.range(of: term, options: .caseInsensitive) != nil
                || term.range(of: resultName, options: .caseInsensitive) != nil
            score += nameMatch ? 15 : (nameFuzzy ? 7 : -10)
            for word in ["deluxe", "expanded", "remastered", "remix",
                         "version", "edit", "mix", "bonus"] {
                let inTerm = term.range(of: word, options: .caseInsensitive) != nil
                let inResult = resultName.range(of: word, options: .caseInsensitive) != nil
                if inTerm && inResult { score += 5 }
                else if !inTerm && inResult { score -= 3 }
            }
            if let album, !album.isEmpty, !resultCollectionName.isEmpty {
                if resultCollectionName.lowercased() == album.lowercased() { score += 20 }
                else if resultCollectionName.range(of: album, options: .caseInsensitive) != nil
                    || album.range(of: resultCollectionName, options: .caseInsensitive) != nil {
                    score += 10
                }
            }
            scored.append((score, obj))
        }
        scored.sort { $0.0 > $1.0 }

        for (score, obj) in scored {
            if score < 12 { continue }
            guard let attributes = OTCanvasJSON.dict(obj["attributes"]) else { continue }
            let resultArtistName = OTCanvasJSON.string(attributes["artistName"]) ?? ""
            let itemType = OTCanvasJSON.string(obj["type"])

            var targetAlbumId: String?
            if itemType == "songs" {
                targetAlbumId = OTCanvasJSON.string(
                    OTCanvasJSON.dict(OTCanvasJSON.array(
                        OTCanvasJSON.dict(OTCanvasJSON.dict(obj["relationships"])?["albums"])?["data"]
                    )?.first)?["id"])
                    ?? OTCanvasJSON.string(attributes["collectionId"])
                if targetAlbumId == nil,
                   let url = OTCanvasJSON.string(attributes["url"]) {
                    var id = url
                    if let range = id.range(of: "/album/") {
                        id = String(id[range.upperBound...])
                    } else { id = "" }
                    id = id.split(separator: "?").first.map(String.init) ?? ""
                    id = id.split(separator: "/").last.map(String.init) ?? ""
                    if !id.isEmpty, id.allSatisfy(\.isNumber) { targetAlbumId = id }
                }
            } else if itemType == "albums" {
                targetAlbumId = OTCanvasJSON.string(obj["id"])
            }
            guard let albumId = targetAlbumId, !albumId.hasPrefix("pl.") else { continue }

            if let ev = OTCanvasJSON.dict(attributes["editorialVideo"]),
               let hlsUrl = extractEditorialVideoUrl(ev) {
                let nameAttr = OTCanvasJSON.string(attributes["name"])
                let collAttr = OTCanvasJSON.string(attributes["collectionName"])
                return OTCanvasArtworkModel(
                    name: nameAttr, artist: resultArtistName, albumId: albumId,
                    albumName: itemType == "songs" ? collAttr : nameAttr,
                    animated: hlsUrl)
            }
            let fetched = await fetchMotionArtwork(
                albumId: albumId, storefront: storefront,
                fallbackArtist: resultArtistName,
                titleOverride: itemType == "songs"
                    ? OTCanvasJSON.string(attributes["name"]) : nil,
                artistOverride: itemType == "songs" ? resultArtistName : nil)
            if let fetched { return fetched }
        }
        return nil
    }

    private static func fetchMotionArtwork(
        albumId: String, storefront: String, fallbackArtist: String?,
        titleOverride: String? = nil, artistOverride: String? = nil
    ) async -> OTCanvasArtworkModel? {
        if albumId.hasPrefix("pl.") { return nil }
        guard let response = await OTCanvasHTTP.get(
            "\(ampBaseURL)/v1/catalog/\(storefront)/albums/\(albumId)",
            parameters: [("extend", "editorialVideo"), ("include", "tracks")],
            headers: ampHeaders, timeoutSeconds: 25),
            response.status == 200,
            let root = OTCanvasJSON.object(response.data),
            let data = OTCanvasJSON.array(root["data"]), !data.isEmpty,
            let albumObj = OTCanvasJSON.dict(data.first)
        else { return nil }
        let attributes = OTCanvasJSON.dict(albumObj["attributes"])
        let albumName = OTCanvasJSON.string(attributes?["name"]) ?? ""
        let artistName = OTCanvasJSON.string(attributes?["artistName"]) ?? fallbackArtist
        let nameLower = albumName.lowercased()
        let blacklisted = ["playlist", "set list", "essentials", "dj mix", "mixed",
                           "apple music", "today's hits", "session"]
            .contains { nameLower.contains($0) }
        if blacklisted { return nil }
        if let ev = OTCanvasJSON.dict(attributes?["editorialVideo"]),
           let hlsUrl = extractEditorialVideoUrl(ev) {
            return OTCanvasArtworkModel(
                name: titleOverride ?? albumName,
                artist: artistOverride ?? artistName,
                albumId: albumId, albumName: albumName, animated: hlsUrl)
        }
        return nil
    }

    private static func extractEditorialVideoUrl(_ ev: OTCanvasJSONObject) -> String? {
        let assets = [OTCanvasJSON.dict(ev["motionDetailRaw"]),
                      OTCanvasJSON.dict(ev["motionDetailSquare"]),
                      OTCanvasJSON.dict(ev["motionDetailTall"]),
                      OTCanvasJSON.dict(ev["motionDetailStatic"])].compactMap { $0 }
        for asset in assets {
            let url = OTCanvasJSON.string(asset["video"])
                ?? OTCanvasJSON.string(asset["videoUrl"])
                ?? OTCanvasJSON.string(asset["hlsUrl"])
                ?? OTCanvasJSON.string(asset["url"])
            if let url, !url.isEmpty { return url }
        }
        return nil
    }
}

// MARK: - providers/AppleMusicArtistBackgroundProvider.kt (176)
// Proveedor de fondo animado para la pantalla de artista (Apple Music
// editorial video). NOTE: embedded JWT not copied — UserDefaults
// "appleMusicToken" placeholder, same as OTAppleMusicCanvasProvider.

enum OTAppleMusicArtistBackgroundProvider {
    private static var appleMusicToken: String {
        UserDefaults.standard.string(forKey: "appleMusicToken") ?? ""
    }
    private static let ampBaseURL = "https://amp-api.music.apple.com"
    private static let cache = OTCanvasTTLCache<String>()
    private static let userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"

    private static var ampHeaders: [String: String] {
        ["Authorization": "Bearer \(appleMusicToken)",
         "Origin": "https://music.apple.com",
         "Referer": "https://music.apple.com/",
         "User-Agent": userAgent]
    }

    static func getByArtistName(
        artistName: String, storefront: String = "us"
    ) async -> String? {
        if artistName.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
        let key = "artist|\(artistName.trimmingCharacters(in: .whitespaces).lowercased())|\(storefront)"
        let hit = cache.lookup(key)
        if hit.hit { return hit.value }
        let result = await searchAndFetchArtistMotion(artistName: artistName, storefront: storefront)
        cache.store(key, result)
        return result
    }

    private static func searchAndFetchArtistMotion(
        artistName: String, storefront: String
    ) async -> String? {
        guard !appleMusicToken.isEmpty,
              let response = await OTCanvasHTTP.get(
                "\(ampBaseURL)/v1/catalog/\(storefront)/search",
                parameters: [("term", artistName), ("types", "artists"), ("limit", "3")],
                headers: ampHeaders, timeoutSeconds: 25),
              response.status == 200,
              let root = OTCanvasJSON.object(response.data),
              let results = OTCanvasJSON.array(
                OTCanvasJSON.dict(OTCanvasJSON.dict(root["results"])?["artists"])?["data"])
        else { return nil }

        var scored: [(Int, OTCanvasJSONObject)] = []
        for item in results {
            guard let obj = OTCanvasJSON.dict(item),
                  let attrs = OTCanvasJSON.dict(obj["attributes"]) else { continue }
            let resultName = OTCanvasJSON.string(attrs["name"]) ?? ""
            if resultName.range(of: artistName, options: .caseInsensitive) == nil,
               artistName.range(of: resultName, options: .caseInsensitive) == nil {
                continue
            }
            let score = resultName.lowercased() == artistName.lowercased() ? 10 : 5
            scored.append((score, obj))
        }
        scored.sort { $0.0 > $1.0 }
        for (score, obj) in scored {
            if score < 4 { continue }
            guard let artistId = OTCanvasJSON.string(obj["id"]) else { continue }
            if let url = await fetchArtistMotionByAppleId(artistId: artistId, storefront: storefront) {
                return url
            }
        }
        return nil
    }

    private static func fetchArtistMotionByAppleId(
        artistId: String, storefront: String
    ) async -> String? {
        guard let response = await OTCanvasHTTP.get(
            "\(ampBaseURL)/v1/catalog/\(storefront)/artists/\(artistId)",
            parameters: [("extend", "editorialVideo,editorialArtwork")],
            headers: ampHeaders, timeoutSeconds: 25),
            response.status == 200,
            let root = OTCanvasJSON.object(response.data),
            let data = OTCanvasJSON.array(root["data"]), !data.isEmpty,
            let artistObj = OTCanvasJSON.dict(data.first)
        else { return nil }
        let attributes = OTCanvasJSON.dict(artistObj["attributes"])
        if let ev = OTCanvasJSON.dict(attributes?["editorialVideo"]),
           let url = extractEditorialVideoUrl(ev) { return url }
        if let ea = OTCanvasJSON.dict(attributes?["editorialArtwork"]),
           let url = extractEditorialVideoUrl(ea) { return url }
        return nil
    }

    private static func extractEditorialVideoUrl(_ data: OTCanvasJSONObject) -> String? {
        let preferredKeys = ["motionDetailRaw", "motionDetailTall", "motionDetailSquare",
                             "motionSquareVideo1x1", "motionTallVideo3x4"]
        for key in preferredKeys {
            let url = OTCanvasJSON.string(OTCanvasJSON.dict(data[key])?["video"])
            if let url, !url.isEmpty { return url }
        }
        for (_, value) in data {
            let url = OTCanvasJSON.string(OTCanvasJSON.dict(value)?["video"])
            if let url, !url.isEmpty { return url }
        }
        return nil
    }
}

// MARK: - providers/CustomCanvasProvider.kt (463)

enum OTCustomCanvasProvider {
    private static let apiBaseURL =
        "https://opentune-canvas-api.cervantesarturo777.workers.dev"

    struct CanvasEntry: Codable, Equatable {
        let artist: String
        let album: String
        let song: String
        let url: String
    }

    private struct ListCacheEntry {
        let entries: [CanvasEntry]
        let expiresAtMs: Int64
    }

    private static let lock = NSLock()
    private static var listCache: ListCacheEntry?
    private static let listCacheTtlMs: Int64 = 1000 * 60 * 60 * 24
    private static let cache = OTCanvasTTLCache<OTCanvasArtworkModel>()
    private static let catalogFileName = "canvas_catalog.json"
    private static var initialized = false

    // ===================== INICIALIZACIÓN =====================

    /// init(context): filesDir -> Application Support; loads disk catalog.
    static func initialize() {
        lock.lock()
        initialized = true
        lock.unlock()
        _ = loadCatalogFromDisk()
        OTGlobalLog.append(level: OTAndroidLogLevel.info, tag: "CustomCanvas",
                           message: "🎵 CustomCanvasProvider inicializado")
    }

    // ===================== MÉTODOS PÚBLICOS =====================

    static func getBySongArtist(
        song: String? = nil, artist: String, album: String
    ) async -> OTCanvasArtworkModel? {
        let key = cacheKey(artist: artist, album: album, song: song)
        let hit = cache.lookup(key)
        if hit.hit { return hit.value }
        let result = await searchCanvas(artist: artist, album: album, song: song)
        cache.store(key, result)
        return result
    }

    static func getByAlbumArtist(
        album: String, artist: String
    ) async -> OTCanvasArtworkModel? {
        await getBySongArtist(song: nil, artist: artist, album: album)
    }

    // ===================== MÉTODOS DE DEPURACIÓN =====================

    static func isCatalogLoaded() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return listCache != nil && !(listCache?.entries.isEmpty ?? true)
    }

    static func forceRefreshCatalog() async {
        OTGlobalLog.append(level: OTAndroidLogLevel.info, tag: "CustomCanvas",
                           message: "🎵 CustomCanvas - Forzando recarga de catálogo...")
        lock.lock()
        listCache = nil
        lock.unlock()
        _ = await getCatalog()
        OTGlobalLog.append(level: OTAndroidLogLevel.info, tag: "CustomCanvas",
                           message: "🎵 CustomCanvas - Catálogo recargado")
    }

    // ===================== MÉTODOS PRIVADOS =====================

    private static func searchCanvas(
        artist: String, album: String, song: String? = nil
    ) async -> OTCanvasArtworkModel? {
        guard let entries = await getCatalog(), !entries.isEmpty else { return nil }
        let normArtist = normalize(artist)
        let normAlbum = normalize(album)
        let normSong = song.map(normalize)

        let candidates = entries.filter {
            artistMatches(normRequested: normArtist, normEntry: normalize($0.artist))
        }
        if candidates.isEmpty { return nil }

        let albumCandidates: [CanvasEntry]
        if !normAlbum.isEmpty {
            albumCandidates = candidates.filter {
                albumMatches(normRequested: normAlbum, normEntry: normalize($0.album))
            }
        } else {
            if let normSong, !normSong.isEmpty {
                let songMatches = candidates.filter { entry in
                    !entry.song.isEmpty
                        && (normalize(entry.song) == normSong
                            || normalize(entry.song).contains(normSong)
                            || normSong.contains(normalize(entry.song)))
                }
                if let first = songMatches.first {
                    return await createArtworkWithCache(
                        entry: first, matchType: "canción (sin álbum)")
                }
            }
            albumCandidates = candidates
        }
        guard let firstCandidate = albumCandidates.first else { return nil }

        let best: CanvasEntry
        if let normSong, !normSong.isEmpty {
            best = albumCandidates.first { entry in
                !entry.song.isEmpty
                    && (normalize(entry.song) == normSong
                        || normalize(entry.song).contains(normSong)
                        || normSong.contains(normalize(entry.song)))
            } ?? firstCandidate
        } else {
            best = firstCandidate
        }
        let matchType: String
        if best.song.isEmpty {
            matchType = "álbum (sin canción específica)"
        } else if let normSong, !normSong.isEmpty, normalize(best.song) == normSong {
            matchType = "canción exacta"
        } else {
            matchType = "álbum (con canción: \(best.song))"
        }
        return await createArtworkWithCache(entry: best, matchType: matchType)
    }

    private static func createArtworkWithCache(
        entry: CanvasEntry, matchType: String
    ) async -> OTCanvasArtworkModel? {
        let cacheKey = "\(entry.artist)|\(entry.album)|\(entry.song)"
        if let cached = await OTCanvasCacheManager.getCachedCanvas(id: cacheKey) {
            return OTCanvasArtworkModel(
                name: entry.song.isEmpty ? nil : entry.song,
                artist: entry.artist, albumName: entry.album,
                animated: cached.url, videoUrl: cached.url)
        }
        if let videoData = await downloadVideo(entry.url) {
            _ = await OTCanvasCacheManager.cacheCanvas(
                id: cacheKey, artist: entry.artist, album: entry.album,
                song: entry.song, url: entry.url, videoData: videoData)
        }
        return OTCanvasArtworkModel(
            name: entry.song.isEmpty ? nil : entry.song,
            artist: entry.artist, albumName: entry.album,
            animated: entry.url, videoUrl: entry.url)
    }

    private static func downloadVideo(_ url: String) async -> Data? {
        guard let response = await OTCanvasHTTP.get(url, timeoutSeconds: 25),
              response.status == 200 else { return nil }
        return response.data
    }

    private static func getCatalog() async -> [CanvasEntry]? {
        lock.lock()
        if let cached = listCache, cached.expiresAtMs > OTCanvasTime.nowMs() {
            lock.unlock()
            return cached.entries
        }
        lock.unlock()

        if let diskEntries = loadCatalogFromDisk() {
            lock.lock()
            listCache = ListCacheEntry(
                entries: diskEntries,
                expiresAtMs: OTCanvasTime.nowMs() + listCacheTtlMs)
            lock.unlock()
            return diskEntries
        }

        let fetched = await fetchCatalogFromNetwork()
        if let fetched {
            saveCatalogToDisk(fetched)
            lock.lock()
            listCache = ListCacheEntry(
                entries: fetched,
                expiresAtMs: OTCanvasTime.nowMs() + listCacheTtlMs)
            lock.unlock()
        }
        return fetched
    }

    private static func fetchCatalogFromNetwork() async -> [CanvasEntry]? {
        guard let response = await OTCanvasHTTP.get(
            apiBaseURL, parameters: [("action", "list")], timeoutSeconds: 25),
            response.status == 200,
            let rawBody = String(data: response.data, encoding: .utf8)
        else { return nil }
        let trimmed = rawBody.drop(while: { $0.isWhitespace })
        guard trimmed.hasPrefix("{") || trimmed.hasPrefix("["),
              let root = OTCanvasJSON.object(response.data),
              OTCanvasJSON.bool(root["success"]) == true,
              let canvasesArray = OTCanvasJSON.array(
                OTCanvasJSON.dict(root["data"])?["canvases"])
        else { return nil }

        return canvasesArray.compactMap { item in
            guard let obj = OTCanvasJSON.dict(item),
                  let url = OTCanvasJSON.string(obj["url"]),
                  let entryArtist = OTCanvasJSON.string(obj["artist"])
            else { return nil }
            return CanvasEntry(
                artist: entryArtist,
                album: OTCanvasJSON.string(obj["album"]) ?? "",
                song: OTCanvasJSON.string(obj["song"]) ?? "",
                url: url)
        }
    }

    private static var catalogFileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(catalogFileName)
    }

    private static func saveCatalogToDisk(_ entries: [CanvasEntry]) {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: catalogFileURL)
    }

    private static func loadCatalogFromDisk() -> [CanvasEntry]? {
        guard let data = try? Data(contentsOf: catalogFileURL),
              let entries = try? JSONDecoder().decode([CanvasEntry].self, from: data)
        else { return nil }
        return entries
    }

    /// Normalizer NFD + strip \p{Mn} + lowercase + collapse whitespace.
    private static func normalize(_ input: String) -> String {
        let decomposed = input.decomposedStringWithCanonicalMapping
        let withoutAccents = decomposed.unicodeScalars
            .filter { !CharacterSet.nonBaseCharacters.contains($0) }
        return String(String.UnicodeScalarView(withoutAccents))
            .lowercased()
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    private static let artistSplitPattern =
        #"(?:\s*,\s*|\s*&\s*|\s+x\s+|\bfeat\.?\b|\bft\.?\b|\bfeaturing\b|\bwith\b)"#

    private static func artistMatches(normRequested: String, normEntry: String) -> Bool {
        if normRequested == normEntry { return true }
        let requestedTokens = OTCanvasText.split(normRequested, pattern: artistSplitPattern)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let entryTokens = OTCanvasText.split(normEntry, pattern: artistSplitPattern)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return requestedTokens.contains { req in
            entryTokens.contains { $0.contains(req) || req.contains($0) }
        }
    }

    private static func albumMatches(normRequested: String, normEntry: String) -> Bool {
        if normEntry.isEmpty { return normRequested.isEmpty }
        if normRequested.isEmpty { return true }
        return normEntry == normRequested
            || normEntry.contains(normRequested)
            || normRequested.contains(normEntry)
    }

    private static func cacheKey(artist: String, album: String, song: String?) -> String {
        "custom|\(artist.lowercased())|\(album.lowercased())|\(song?.lowercased() ?? "")"
    }
}

// MARK: - shazamkit/models/ShazamModels.kt (317)

struct OTShazamRequestJson: Codable {
    struct Geolocation: Codable {
        let altitude: Double
        let latitude: Double
        let longitude: Double
    }
    struct Signature: Codable {
        let samplems: Int64
        let timestamp: Int64
        let uri: String
    }
    let geolocation: Geolocation
    let signature: Signature
    let timestamp: Int64
    let timezone: String
}

struct OTShazamResponseJson: Codable {
    struct Match: Codable {
        let id: String?
        let offset: Double?
        let timeskew: Double?
        let frequencyskew: Double?
    }
    struct Location: Codable {
        let latitude: Double?
        let longitude: Double?
        let altitude: Double?
        let accuracy: Double?
    }
    struct Track: Codable {
        struct Images: Codable {
            let background: String?
            let coverart: String?
            let coverarthq: String?
            let joecolor: String?
        }
        struct Share: Codable {
            let subject: String?
            let text: String?
            let href: String?
            let image: String?
            let twitter: String?
            let html: String?
            let avatar: String?
            let snapchat: String?
        }
        struct Hub: Codable {
            struct Action: Codable {
                let name: String?
                let type: String?
                let id: String?
                let uri: String?
            }
            struct Option: Codable {
                struct OptionAction: Codable {
                    let name: String?
                    let type: String?
                    let uri: String?
                    let id: String?
                }
                struct Beacondata: Codable {
                    let type: String?
                    let providername: String?
                }
                let caption: String?
                let actions: [OptionAction?]?
                let beacondata: Beacondata?
                let image: String?
                let type: String?
                let listcaption: String?
                let overflowimage: String?
                let colouroverflowimage: Bool?
                let providername: String?
            }
            struct Provider: Codable {
                struct ProviderImages: Codable {
                    let overflow: String?
                    let `default`: String?
                }
                struct ProviderAction: Codable {
                    let name: String?
                    let type: String?
                    let uri: String?
                }
                let caption: String?
                let images: ProviderImages?
                let actions: [ProviderAction?]?
                let type: String?
            }
            let type: String?
            let image: String?
            let actions: [Action?]?
            let options: [Option?]?
            let providers: [Provider?]?
            let explicit: Bool?
            let displayname: String?
        }
        struct Section: Codable {
            struct Metapage: Codable {
                let image: String?
                let caption: String?
            }
            struct Metadata: Codable {
                let title: String?
                let text: String?
            }
            let type: String?
            let metapages: [Metapage?]?
            let tabname: String?
            let metadata: [Metadata?]?
            let url: String?
            let text: [String]?
        }
        struct Artist: Codable {
            let id: String?
            let adamid: String?
        }
        struct Genres: Codable {
            let primary: String?
        }
        let layout: String?
        let type: String?
        let key: String?
        let title: String?
        let subtitle: String?
        let images: Images?
        let share: Share?
        let hub: Hub?
        let sections: [Section?]?
        let url: String?
        let artists: [Artist?]?
        let isrc: String?
        let genres: Genres?
        let relatedtracksurl: String?
        let albumadamid: String?
    }
    let matches: [Match?]?
    let location: Location?
    let timestamp: Int64?
    let timezone: String?
    let track: Track?
    let tagid: String?
}

struct OTRecognitionResult: Equatable {
    let trackId: String
    let title: String
    let artist: String
    let album: String?
    let coverArtUrl: String?
    let coverArtHqUrl: String?
    let genre: String?
    let releaseDate: String?
    let label: String?
    let lyrics: [String]?
    let shazamUrl: String?
    let appleMusicUrl: String?
    let spotifyUrl: String?
    let isrc: String?
    var youtubeVideoId: String? = nil
}

enum OTRecognitionStatus: Equatable {
    case ready
    case listening
    case processing
    case success(OTRecognitionResult)
    case noMatch(message: String = "No matches found")
    case error(message: String)
}

// MARK: - shazamkit/Shazam.kt (457)
// Shazam music recognition with built-in rate limiting and queue management.
// NOTE: iOS preferred path is native ShazamKit (SHSession); this client is
// the exact Android amp.shazam.com path, kept for parity.

enum OTShazamError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let text): return text }
    }
}

final class OTShazam: @unchecked Sendable {
    static let shared = OTShazam()

    // Configuration
    private let maxConcurrentRequests = 2
    private let minRequestIntervalMs: Int64 = 1000
    private let maxRetries = 3
    private let initialRetryDelayMs: Int64 = 2000
    private let cacheDurationMs: Int64 = 300_000
    private let maxQueueSize = 50

    // Internal State
    private let lock = NSLock()
    private var activeRequests = 0
    private var lastRequestTime: Int64 = 0
    private var requestQueue: [PendingRequest] = []
    private var resultCache: [String: CachedResult] = [:]
    private var nextRequestId: Int64 = 0
    private var isProcessingQueue = false

    private let userAgents = [
        "Dalvik/2.1.0 (Linux; U; Android 5.0.2; VS980 4G Build/LRX22G)",
        "Dalvik/1.6.0 (Linux; U; Android 4.4.2; SM-T210 Build/KOT49H)",
        "Dalvik/2.1.0 (Linux; U; Android 5.1.1; SM-P905V Build/LMY47X)",
        "Dalvik/2.1.0 (Linux; U; Android 6.0.1; SM-G920F Build/MMB29K)",
        "Dalvik/2.1.0 (Linux; U; Android 5.0; SM-G900F Build/LRX21T)",
    ]
    private let timezones = [
        "Europe/Paris", "Europe/London", "America/New_York",
        "America/Los_Angeles", "Asia/Tokyo", "Asia/Dubai",
    ]

    private init() {}

    /// Recognize music from audio signature (Shazam DejaVu format).
    func recognize(signature: String, sampleDurationMs: Int64) async throws -> OTRecognitionResult {
        let cacheKey = generateCacheKey(signature)
        if let cached = getCachedResult(cacheKey) { return cached }
        return try await enqueueRequest(signature: signature, sampleDurationMs: sampleDurationMs)
    }

    func getPendingRequestsCount() -> Int {
        lock.lock(); defer { lock.unlock() }
        return requestQueue.count
    }

    func getActiveRequestsCount() -> Int {
        lock.lock(); defer { lock.unlock() }
        return activeRequests
    }

    func clearCache() {
        lock.lock(); defer { lock.unlock() }
        resultCache.removeAll()
    }

    func cancelPendingRequests() {
        lock.lock(); defer { lock.unlock() }
        requestQueue.removeAll()
    }

    func cleanup() {
        cancelPendingRequests()
        clearCache()
    }

    private func enqueueRequest(
        signature: String, sampleDurationMs: Int64
    ) async throws -> OTRecognitionResult {
        let request: PendingRequest
        let shouldProcess: Bool
        lock.lock()
        if requestQueue.count >= maxQueueSize {
            lock.unlock()
            throw OTShazamError.message("Request queue is full. Please wait.")
        }
        request = PendingRequest(
            id: nextRequestId, signature: signature, sampleDurationMs: sampleDurationMs)
        nextRequestId += 1
        requestQueue.append(request)
        shouldProcess = !isProcessingQueue
        if shouldProcess { isProcessingQueue = true }
        lock.unlock()
        if shouldProcess {
            Task { await self.processQueue() }
        }
        return try await request.awaitResult()
    }

    private func processQueue() async {
        while true {
            lock.lock()
            guard !requestQueue.isEmpty else {
                isProcessingQueue = false
                lock.unlock()
                break
            }
            let request = requestQueue.removeFirst()
            lock.unlock()

            while getActiveRequestsCount() >= maxConcurrentRequests {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            lock.lock()
            activeRequests += 1
            lock.unlock()

            Task {
                do {
                    let result = try await self.executeRequest(
                        signature: request.signature,
                        sampleDurationMs: request.sampleDurationMs)
                    request.complete(with: .success(result))
                } catch {
                    request.complete(with: .failure(error))
                }
                self.lock.lock()
                self.activeRequests -= 1
                self.lock.unlock()
            }
            await enforceRateLimit()
        }
    }

    private func executeRequest(
        signature: String, sampleDurationMs: Int64
    ) async throws -> OTRecognitionResult {
        var lastException: Error?
        for attempt in 0..<maxRetries {
            do {
                await enforceRateLimit()
                let result = try await performRecognition(
                    signature: signature, sampleDurationMs: sampleDurationMs)
                cacheResult(generateCacheKey(signature), result)
                return result
            } catch {
                lastException = error
                let message = (error as? LocalizedError)?.errorDescription ?? "\(error)"
                if message.contains("429")
                    || message.range(of: "Too many requests", options: .caseInsensitive) != nil {
                    if attempt < maxRetries - 1 {
                        try? await Task.sleep(
                            nanoseconds: UInt64(calculateBackoffDelay(attempt)) * 1_000_000)
                        continue
                    }
                } else {
                    throw error
                }
            }
        }
        throw lastException
            ?? OTShazamError.message("Recognition failed after \(maxRetries) attempts")
    }

    private func performRecognition(
        signature: String, sampleDurationMs: Int64
    ) async throws -> OTRecognitionResult {
        let timestamp = Int64(Date().timeIntervalSince1970)
        let uuid1 = UUID().uuidString.uppercased()
        let uuid2 = UUID().uuidString.lowercased()
        let request = OTShazamRequestJson(
            geolocation: .init(
                altitude: Double.random(in: 0..<1) * 400 + 100,
                latitude: Double.random(in: 0..<1) * 180 - 90,
                longitude: Double.random(in: 0..<1) * 360 - 180),
            signature: .init(
                samplems: sampleDurationMs, timestamp: timestamp, uri: signature),
            timestamp: timestamp,
            timezone: timezones.randomElement() ?? "Europe/Paris")

        var components = URLComponents(
            string: "https://amp.shazam.com/discovery/v5/en/US/android/-/tag/\(uuid1)/\(uuid2)")!
        components.queryItems = [
            URLQueryItem(name: "sync", value: "true"),
            URLQueryItem(name: "webv3", value: "true"),
            URLQueryItem(name: "sampling", value: "true"),
            URLQueryItem(name: "connected", value: ""),
            URLQueryItem(name: "shazamapiversion", value: "v3"),
            URLQueryItem(name: "sharehub", value: "true"),
            URLQueryItem(name: "video", value: "v3"),
        ]
        var urlRequest = URLRequest(url: components.url!)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 30
        urlRequest.setValue(userAgents.randomElement(), forHTTPHeaderField: "User-Agent")
        urlRequest.setValue("en_US", forHTTPHeaderField: "Content-Language")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONEncoder().encode(request)

        let (data, response) = try await URLSession.shared.data(for: urlRequest)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(statusCode) else {
            switch statusCode {
            case 429: throw OTShazamError.message("Too many requests")
            case 404: throw OTShazamError.message("No match found")
            case 500...599:
                throw OTShazamError.message("Shazam service temporarily unavailable")
            default:
                throw OTShazamError.message("Recognition failed (error \(statusCode))")
            }
        }
        let shazamResponse = try JSONDecoder().decode(OTShazamResponseJson.self, from: data)
        guard let result = Self.toRecognitionResult(shazamResponse) else {
            throw OTShazamError.message("No match found")
        }
        return result
    }

    private func enforceRateLimit() async {
        lock.lock()
        let elapsed = OTCanvasTime.nowMs() - lastRequestTime
        let wait = elapsed < minRequestIntervalMs ? minRequestIntervalMs - elapsed : 0
        lock.unlock()
        if wait > 0 {
            try? await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000)
        }
        lock.lock()
        lastRequestTime = OTCanvasTime.nowMs()
        lock.unlock()
    }

    private func calculateBackoffDelay(_ attempt: Int) -> Int64 {
        initialRetryDelayMs * Int64(1 << attempt)
    }

    /// Kotlin String.hashCode() equivalent.
    private func generateCacheKey(_ signature: String) -> String {
        var hash: Int32 = 0
        for unit in signature.utf16 {
            hash = hash &* 31 &+ Int32(unit)
        }
        return String(hash)
    }

    private func getCachedResult(_ key: String) -> OTRecognitionResult? {
        lock.lock(); defer { lock.unlock() }
        guard let cached = resultCache[key] else { return nil }
        if OTCanvasTime.nowMs() - cached.timestamp > cacheDurationMs {
            resultCache.removeValue(forKey: key)
            return nil
        }
        return cached.result
    }

    private func cacheResult(_ key: String, _ result: OTRecognitionResult) {
        lock.lock()
        resultCache[key] = CachedResult(timestamp: OTCanvasTime.nowMs(), result: result)
        lock.unlock()
        cleanupCache()
    }

    private func cleanupCache() {
        lock.lock(); defer { lock.unlock() }
        guard resultCache.count >= 100 else { return }
        let now = OTCanvasTime.nowMs()
        resultCache = resultCache.filter { now - $0.value.timestamp <= cacheDurationMs }
    }

    private static func toRecognitionResult(
        _ response: OTShazamResponseJson
    ) -> OTRecognitionResult? {
        guard let track = response.track else { return nil }
        let songSection = track.sections?.compactMap { $0 }.first { $0.type == "SONG" }
        let metadata = songSection?.metadata?.compactMap { $0 }
        let album = metadata?.first { $0.title == "Album" }?.text
        let label = metadata?.first { $0.title == "Label" }?.text
        let releaseDate = metadata?.first { $0.title == "Released" }?.text
        let lyricsSection = track.sections?.compactMap { $0 }.first { $0.type == "LYRICS" }
        let lyrics = lyricsSection?.text
        let appleAction = track.hub?.options?.compactMap { $0 }.first {
            $0.providername?.range(of: "apple", options: .caseInsensitive) != nil
        }?.actions?.compactMap { $0 }.first
        let spotifyProvider = track.hub?.providers?.compactMap { $0 }.first {
            $0.caption?.range(of: "spotify", options: .caseInsensitive) != nil
        }
        let youtubeAction = track.hub?.options?.compactMap { $0 }.first {
            $0.type?.range(of: "video", options: .caseInsensitive) != nil
        }?.actions?.compactMap { $0 }.first
        var youtubeVideoId: String?
        if let uri = youtubeAction?.uri {
            if let range = uri.range(of: "v=", options: .backwards) {
                let candidate = String(uri[range.upperBound...])
                if !candidate.isEmpty { youtubeVideoId = candidate }
            }
            if youtubeVideoId == nil {
                let candidate = uri.split(separator: "/").last.map(String.init) ?? ""
                if candidate.count == 11 { youtubeVideoId = candidate }
            }
        }
        return OTRecognitionResult(
            trackId: track.key ?? response.tagid ?? "",
            title: track.title ?? "",
            artist: track.subtitle ?? "",
            album: album,
            coverArtUrl: track.images?.coverart,
            coverArtHqUrl: track.images?.coverarthq,
            genre: track.genres?.primary,
            releaseDate: releaseDate,
            label: label,
            lyrics: lyrics,
            shazamUrl: track.url,
            appleMusicUrl: appleAction?.uri,
            spotifyUrl: spotifyProvider?.actions?.compactMap { $0 }.first?.uri,
            isrc: track.isrc,
            youtubeVideoId: youtubeVideoId)
    }

    private final class PendingRequest: @unchecked Sendable {
        let id: Int64
        let signature: String
        let sampleDurationMs: Int64
        private let lock = NSLock()
        private var result: Result<OTRecognitionResult, Error>?
        private var isCompleted = false

        init(id: Int64, signature: String, sampleDurationMs: Int64) {
            self.id = id
            self.signature = signature
            self.sampleDurationMs = sampleDurationMs
        }

        func awaitResult() async throws -> OTRecognitionResult {
            while true {
                lock.lock()
                let done = isCompleted
                let value = result
                lock.unlock()
                if done {
                    guard let value else {
                        throw OTShazamError.message("Result not received")
                    }
                    return try value.get()
                }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }

        func complete(with result: Result<OTRecognitionResult, Error>) {
            lock.lock()
            self.result = result
            isCompleted = true
            lock.unlock()
        }
    }

    private struct CachedResult {
        let timestamp: Int64
        let result: OTRecognitionResult
    }
}

// MARK: - shazamkit/ShazamSignatureGenerator.kt (465)
// Exact algorithm port: 16kHz PCM16 mono, 2048 FFT, Hann-like window,
// peak spreading/recognition, DejaVu binary message + CRC32 + base64 URI.
// NOTE: native iOS ShazamKit (SHSession/SHSignatureGenerator) replaces this
// in the app path; this generator is kept line-by-line for parity.

struct OTShazamSignature: Equatable {
    let uri: String
    let sampleDurationMs: Int64
}

final class OTShazamSignatureGenerator {
    private let maxTimeSeconds: Double
    private let maxPeaks: Int

    private var pending: [Int] = []
    private var processedSamples = 0

    private let sampleRateHz = 16000
    private let fft = OTFft(2048)
    private let window: [Double] = (0..<2048).map { i in
        let n = 2050.0
        let j = Double(i + 1)
        return 0.5 - 0.5 * cos(2.0 * Double.pi * j / (n - 1))
    }
    private var realBuffer = [Double](repeating: 0, count: 2048)
    private var imagBuffer = [Double](repeating: 0, count: 2048)

    private var ringSamples = [Int](repeating: 0, count: 2048)
    private var ringSamplePos = 0

    private var fftOutputs = [[Double]](
        repeating: [Double](repeating: 0, count: 1025), count: 256)
    private var fftPos = 0
    private var fftWritten = 0

    private var spreadOutputs = [[Double]](
        repeating: [Double](repeating: 0, count: 1025), count: 256)
    private var spreadPos = 0
    private var spreadWritten = 0

    private var signatureNumberSamples = 0
    private var bandToPeaks: [FrequencyBand: [FrequencyPeak]] = [:]

    init(maxTimeSeconds: Double = 3.1, maxPeaks: Int = 255) {
        self.maxTimeSeconds = maxTimeSeconds
        self.maxPeaks = maxPeaks
    }

    func feedPcm16Mono(_ samples: [Int16]) {
        pending.append(contentsOf: samples.map { Int($0) })
    }

    func reset() {
        pending.removeAll()
        processedSamples = 0
        ringSamples = [Int](repeating: 0, count: 2048)
        ringSamplePos = 0
        fftPos = 0
        fftWritten = 0
        spreadPos = 0
        spreadWritten = 0
        signatureNumberSamples = 0
        bandToPeaks.removeAll()
    }

    func nextSignatureOrNull() -> OTShazamSignature? {
        if pending.count - processedSamples < 128 { return nil }
        while pending.count - processedSamples >= 128
            && (Double(signatureNumberSamples) / Double(sampleRateHz) < maxTimeSeconds
                || bandToPeaks.values.reduce(0) { $0 + $1.count } < maxPeaks) {
            processInput(start: processedSamples, endExclusive: processedSamples + 128)
            processedSamples += 128
        }
        if bandToPeaks.isEmpty { return nil }
        let message = DecodedMessage(
            sampleRateHz: sampleRateHz,
            numberSamples: signatureNumberSamples,
            frequencyBandToSoundPeaks: bandToPeaks)
        let signature = OTShazamSignature(
            uri: message.encodeToUri(),
            sampleDurationMs: Int64(signatureNumberSamples * 1000 / sampleRateHz))
        reset()
        return signature
    }

    private func processInput(start: Int, endExclusive: Int) {
        signatureNumberSamples += endExclusive - start
        var pos = start
        while pos < endExclusive {
            doFft(start: pos, endExclusive: pos + 128)
            doPeakSpreadingAndRecognition()
            pos += 128
        }
    }

    private func doFft(start: Int, endExclusive: Int) {
        var i = start
        while i < endExclusive {
            ringSamples[ringSamplePos] = pending[i]
            ringSamplePos += 1
            if ringSamplePos == ringSamples.count { ringSamplePos = 0 }
            i += 1
        }
        var p = ringSamplePos
        var idx = 0
        while idx < 2048 {
            if p == 2048 { p = 0 }
            realBuffer[idx] = Double(ringSamples[p]) * window[idx]
            imagBuffer[idx] = 0.0
            p += 1
            idx += 1
        }
        fft.fft(real: &realBuffer, imag: &imagBuffer)
        var k = 0
        while k <= 1024 {
            let re = realBuffer[k]
            let im = imagBuffer[k]
            let v = (re * re + im * im) / 131072.0
            fftOutputs[fftPos][k] = v <= 1e-10 ? 1e-10 : v
            k += 1
        }
        fftPos += 1
        if fftPos == fftOutputs.count { fftPos = 0 }
        fftWritten += 1
    }

    private func doPeakSpreadingAndRecognition() {
        doPeakSpreading()
        if spreadWritten >= 46 {
            doPeakRecognition()
        }
    }

    private func doPeakSpreading() {
        let lastFftIndex = floorMod(fftPos - 1, fftOutputs.count)
        let origin = fftOutputs[lastFftIndex]
        var originSpread = [Double](repeating: 0, count: 1025)
        var i = 0
        while i <= 1021 {
            originSpread[i] = max(origin[i], max(origin[i + 1], origin[i + 2]))
            i += 1
        }
        originSpread[1022] = origin[1022]
        originSpread[1023] = origin[1023]
        originSpread[1024] = origin[1024]

        let i1 = floorMod(spreadPos - 1, spreadOutputs.count)
        let i2 = floorMod(spreadPos - 3, spreadOutputs.count)
        let i3 = floorMod(spreadPos - 6, spreadOutputs.count)
        var bin = 0
        while bin < 1025 {
            let m1 = max(originSpread[bin], spreadOutputs[i1][bin])
            spreadOutputs[i1][bin] = m1
            let m2 = max(m1, spreadOutputs[i2][bin])
            spreadOutputs[i2][bin] = m2
            let m3 = max(m2, spreadOutputs[i3][bin])
            spreadOutputs[i3][bin] = m3
            bin += 1
        }
        spreadOutputs[spreadPos] = originSpread
        spreadPos += 1
        if spreadPos == spreadOutputs.count { spreadPos = 0 }
        spreadWritten += 1
    }

    private func doPeakRecognition() {
        let fftMinus46 = fftOutputs[floorMod(fftPos - 46, fftOutputs.count)]
        let spreadMinus49 = spreadOutputs[floorMod(spreadPos - 49, spreadOutputs.count)]
        var bin = 10
        while bin <= 1014 {
            let energy = fftMinus46[bin]
            if energy >= (1.0 / 64.0) && energy >= spreadMinus49[bin - 1] {
                var maxNeighbor = 0.0
                for offset in [-10, -7, -4, -3, 1, 2, 5, 8] {
                    maxNeighbor = max(maxNeighbor, spreadMinus49[bin + offset])
                }
                if energy > maxNeighbor {
                    var maxTimeNeighbor = maxNeighbor
                    let timeOffsets = [-53, -45, 165, 172, 179, 186, 193, 200,
                                       214, 221, 228, 235, 242, 249]
                    for offset in timeOffsets {
                        let idx = floorMod(spreadPos + offset, spreadOutputs.count)
                        maxTimeNeighbor = max(maxTimeNeighbor, spreadOutputs[idx][bin - 1])
                    }
                    if energy > maxTimeNeighbor {
                        let fftNumber = spreadWritten - 46
                        let peakMagnitude = log(max(1.0 / 64.0, energy)) * 1477.3 + 6144.0
                        let peakMagnitudeBefore =
                            log(max(1.0 / 64.0, fftMinus46[bin - 1])) * 1477.3 + 6144.0
                        let peakMagnitudeAfter =
                            log(max(1.0 / 64.0, fftMinus46[bin + 1])) * 1477.3 + 6144.0
                        let variation1 = peakMagnitude * 2.0
                            - peakMagnitudeBefore - peakMagnitudeAfter
                        if variation1 > 0.0 {
                            let variation2 = (peakMagnitudeAfter - peakMagnitudeBefore)
                                * 32.0 / variation1
                            let correctedBin = Double(bin) * 64.0 + variation2
                            let freqHz = correctedBin
                                * (Double(sampleRateHz) / 2.0 / 1024.0 / 64.0)
                            let band: FrequencyBand?
                            switch freqHz {
                            case 250.0...520.0: band = .hz250_520
                            case 520.0...1450.0 where freqHz > 520.0: band = .hz520_1450
                            case 1450.0...3500.0 where freqHz > 1450.0: band = .hz1450_3500
                            case 3500.0...5500.0 where freqHz > 3500.0: band = .hz3500_5500
                            default: band = nil
                            }
                            if let band {
                                bandToPeaks[band, default: []].append(FrequencyPeak(
                                    fftPassNumber: fftNumber,
                                    peakMagnitude: Int(peakMagnitude),
                                    correctedPeakFrequencyBin: Int(correctedBin)))
                            }
                        }
                    }
                }
            }
            bin += 1
        }
    }

    enum FrequencyBand: Int, Hashable {
        case hz250_520 = 0
        case hz520_1450 = 1
        case hz1450_3500 = 2
        case hz3500_5500 = 3
        var value: Int { rawValue }
    }

    struct FrequencyPeak: Equatable {
        let fftPassNumber: Int
        let peakMagnitude: Int
        let correctedPeakFrequencyBin: Int
    }

    struct DecodedMessage {
        let sampleRateHz: Int
        let numberSamples: Int
        let frequencyBandToSoundPeaks: [FrequencyBand: [FrequencyPeak]]

        func encodeToUri() -> String {
            "data:audio/vnd.shazam.sig;base64,"
                + encodeToBinary().base64EncodedString()
        }

        private func encodeToBinary() -> Data {
            var contents = Data()
            for (band, peaks) in frequencyBandToSoundPeaks
                .sorted(by: { $0.key.value < $1.key.value }) {
                var peaksBytes = Data()
                var lastFftPass = 0
                for peak in peaks {
                    var delta = peak.fftPassNumber - lastFftPass
                    if delta >= 255 {
                        peaksBytes.append(0xFF)
                        peaksBytes.appendLittleInt(Int32(bitPattern: UInt32(peak.fftPassNumber)))
                        lastFftPass = peak.fftPassNumber
                        delta = 0
                    }
                    peaksBytes.append(UInt8(min(max(delta, 0), 254)))
                    peaksBytes.appendLittleShort(Int16(truncatingIfNeeded: peak.peakMagnitude))
                    peaksBytes.appendLittleShort(
                        Int16(truncatingIfNeeded: peak.correctedPeakFrequencyBin))
                    lastFftPass = peak.fftPassNumber
                }
                contents.appendLittleInt(Int32(bitPattern: UInt32(0x60030040 + band.value)))
                contents.appendLittleInt(Int32(peaksBytes.count))
                contents.append(peaksBytes)
                let padding = floorMod(-peaksBytes.count, 4)
                for _ in 0..<padding { contents.append(0) }
            }
            let sizeMinusHeader = contents.count + 8
            var header = Data()
            header.appendLittleInt(Int32(bitPattern: 0xCAFE2580))
            header.appendLittleInt(0)
            header.appendLittleInt(Int32(sizeMinusHeader))
            header.appendLittleInt(Int32(bitPattern: 0x94119C00))
            header.appendLittleInt(0)
            header.appendLittleInt(0)
            header.appendLittleInt(0)
            let sampleRateId = 3
            header.appendLittleInt(Int32(sampleRateId << 27))
            header.appendLittleInt(0)
            header.appendLittleInt(0)
            header.appendLittleInt(
                Int32(Double(numberSamples) + Double(sampleRateHz) * 0.24))
            header.appendLittleInt(Int32((15 << 19) + 0x40000))

            var full = Data()
            full.append(header)
            full.appendLittleInt(0x40000000)
            full.appendLittleInt(Int32(sizeMinusHeader))
            full.append(contents)

            let crc = OTCRC32.checksum(full.dropFirst(8))
            full.replaceSubrange(4..<8, with: withUnsafeBytes(of: crc.littleEndian) { Data($0) })
            return full
        }
    }
}

private func floorMod(_ value: Int, _ mod: Int) -> Int {
    let r = value % mod
    return r < 0 ? r + mod : r
}

private extension Data {
    mutating func appendLittleInt(_ value: Int32) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }
    mutating func appendLittleShort(_ value: Int16) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }
}

/// java.util.zip.CRC32 equivalent.
enum OTCRC32 {
    private static let table: [UInt32] = (0..<256).map { i in
        var crc = UInt32(i)
        for _ in 0..<8 {
            crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1
        }
        return crc
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
        }
        return crc ^ 0xFFFF_FFFF
    }
}

private final class OTFft {
    private let n: Int
    private let cosTable: [Double]
    private let sinTable: [Double]
    private let bitReversal: [Int]

    init(_ n: Int) {
        self.n = n
        cosTable = (0..<(n / 2)).map { cos(2.0 * Double.pi * Double($0) / Double(n)) }
        sinTable = (0..<(n / 2)).map { sin(2.0 * Double.pi * Double($0) / Double(n)) }
        let bits = n.trailingZeroBitCount
        bitReversal = (0..<n).map { Self.reverseBits($0, bitCount: bits) }
    }

    func fft(real: inout [Double], imag: inout [Double]) {
        for i in 0..<n {
            let j = bitReversal[i]
            if j > i {
                real.swapAt(i, j)
                imag.swapAt(i, j)
            }
        }
        var len = 2
        while len <= n {
            let halfLen = len / 2
            let tableStep = n / len
            var i = 0
            while i < n {
                var j = 0
                var k = 0
                while j < halfLen {
                    let cosValue = cosTable[k]
                    let sinValue = sinTable[k]
                    let i1 = i + j
                    let i2 = i1 + halfLen
                    let r2 = real[i2]
                    let im2 = imag[i2]
                    let tpre = r2 * cosValue + im2 * sinValue
                    let tpim = -r2 * sinValue + im2 * cosValue
                    real[i2] = real[i1] - tpre
                    imag[i2] = imag[i1] - tpim
                    real[i1] += tpre
                    imag[i1] += tpim
                    j += 1
                    k += tableStep
                }
                i += len
            }
            len <<= 1
        }
    }

    private static func reverseBits(_ value: Int, bitCount: Int) -> Int {
        var x = value
        var y = 0
        for _ in 0..<bitCount {
            y = (y << 1) | (x & 1)
            x >>= 1
        }
        return y
    }
}
