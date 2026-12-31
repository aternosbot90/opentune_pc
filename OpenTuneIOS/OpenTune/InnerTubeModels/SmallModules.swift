// SmallModules.swift — LINE-BY-LINE port, Batch 2B (small modules).
//
// Kotlin files ported in full (every file, nothing skipped):
//   full-src/kugou/src/main/kotlin/com/arturo254/opentune/kugou/KuGou.kt (199 lines)
//   full-src/kugou/src/main/kotlin/com/arturo254/opentune/kugou/models/DownloadLyricsResponse.kt (16 lines)
//   full-src/kugou/src/main/kotlin/com/arturo254/opentune/kugou/models/Keyword.kt (11 lines)
//   full-src/kugou/src/main/kotlin/com/arturo254/opentune/kugou/models/SearchLyricsResponse.kt (31 lines)
//   full-src/kugou/src/main/kotlin/com/arturo254/opentune/kugou/models/SearchSongResponse.kt (30 lines)
//   full-src/lrclib/src/main/kotlin/com/arturo254/opentune/lrclib/LrcLib.kt (211 lines)
//   full-src/lrclib/src/main/kotlin/com/arturo254/opentune/lrclib/models/Track.kt (126 lines)
//   full-src/simpmusic/src/main/kotlin/com/arturo254/opentune/simpmusic/SimpMusicLyrics.kt (130 lines)
//   full-src/simpmusic/src/main/kotlin/com/arturo254/opentune/simpmusic/models/LyricsResponse.kt (38 lines)
//   full-src/betterlyrics/src/main/kotlin/com/arturo254/opentune/betterlyrics/BetterLyrics.kt (197 lines)
//   full-src/betterlyrics/src/main/kotlin/com/arturo254/opentune/betterlyrics/TTMLParser.kt (579 lines)
//   full-src/betterlyrics/src/main/kotlin/com/arturo254/opentune/betterlyrics/models/Track.kt (54 lines)
//   full-src/betterlyrics/src/main/kotlin/TestTTML.kt (33 lines) — ported as OTTtmlTest.run()
//   full-src/lastfm/src/main/kotlin/com/arturo254/opentune/lastfm/LastFM.kt (185 lines)
//   full-src/lastfm/src/main/kotlin/com/arturo254/opentune/lastfm/models/Authentication.kt (34 lines)
// Total: 15 Kotlin files, 1874 lines.
//
// Mapping notes: Ktor HttpClient -> URLSession with the same timeouts
// (request/socket timeout -> timeoutIntervalForRequest, connect timeout has no
// URLSession equivalent); kotlinx.serialization -> Codable with the same
// SerialName keys and ignoreUnknownKeys semantics; runCatching -> Result;
// org.w3c.dom -> a small DOM built on Foundation XMLParser (namespaces NOT
// processed, so attribute names keep prefixes like "ttm:agent" / "xml:lang",
// matching DocumentBuilderFactory.isNamespaceAware=true + tagName usage).
// All types are OT-prefixed to avoid collisions with the earlier condensed
// providers (KuGouProvider, LastFM, TTMLParser, ... in Integrations.swift).

import Foundation
import CryptoKit

// MARK: - Shared HTTP helper (Ktor client equivalent)

enum OTSmallModuleError: LocalizedError {
    case httpStatus(Int)
    case illegalState(String)
    case illegalArgument(String)
    var errorDescription: String? {
        switch self {
        case .httpStatus(let code): return "HTTP \(code)"
        case .illegalState(let message): return message
        case .illegalArgument(let message): return message
        }
    }
}

enum OTSmallHTTP {
    /// Ktor `client.get(url) { parameter(...) }` + `body<T>()`.
    /// Parameters with nil values are omitted, exactly like Ktor's
    /// `parameter(name, null)`. `expectSuccess` mirrors Ktor's flag:
    /// when true a non-2xx status throws.
    static func get<T: Decodable>(
        _ urlString: String,
        parameters: [(String, String?)] = [],
        headers: [String: String] = [:],
        timeout: TimeInterval,
        expectSuccess: Bool
    ) async throws -> T {
        let data = try await getData(urlString, parameters: parameters,
                                     headers: headers, timeout: timeout,
                                     expectSuccess: expectSuccess)
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func getData(
        _ urlString: String,
        parameters: [(String, String?)] = [],
        headers: [String: String] = [:],
        timeout: TimeInterval,
        expectSuccess: Bool
    ) async throws -> Data {
        var components = URLComponents(string: urlString)
        let items = parameters.compactMap { name, value in
            value.map { URLQueryItem(name: name, value: $0) }
        }
        if !items.isEmpty {
            let existing = components?.queryItems ?? []
            components?.queryItems = existing + items
        }
        guard let url = components?.url else {
            throw OTSmallModuleError.illegalArgument("Invalid URL: \(urlString)")
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let (data, response) = try await URLSession.shared.data(for: request)
        if expectSuccess, let http = response as? HTTPURLResponse,
           !(200...299).contains(http.statusCode) {
            throw OTSmallModuleError.httpStatus(http.statusCode)
        }
        return data
    }
}

extension String {
    /// Kotlin `String.lines()` — splits on \n, \r\n and \r.
    var kotlinLines: [String] {
        components(separatedBy: .newlines)
    }
    /// Kotlin `Regex.matches(input)` — the WHOLE string must match.
    func kotlinMatches(_ pattern: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: "^(?:\(pattern))$") else { return false }
        let range = NSRange(startIndex..., in: self)
        return regex.firstMatch(in: self, range: range) != nil
    }
    /// Kotlin `String.replace(Regex, replacement)`.
    func kotlinReplacing(_ pattern: String, with replacement: String) -> String {
        replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
    }
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

// MARK: - :kugou models
// DownloadLyricsResponse.kt / Keyword.kt / SearchLyricsResponse.kt / SearchSongResponse.kt

struct OTDownloadLyricsResponse: Codable {
    let content: String
}

struct OTKeyword: Equatable {
    let title: String
    let artist: String
}

struct OTSearchLyricsResponse: Codable {
    let status: Int
    let info: String
    let errcode: Int
    let errmsg: String
    let expire: Int
    let candidates: [Candidate]

    struct Candidate: Codable {
        let id: Int64
        let productFrom: String // Consider choosing '官方推荐歌词'
        let duration: Int64
        let accesskey: String

        enum CodingKeys: String, CodingKey {
            case id
            case productFrom = "product_from"
            case duration
            case accesskey
        }
    }
}

struct OTSearchSongResponse: Codable {
    let status: Int
    let errcode: Int
    let error: String
    let data: Data

    struct Data: Codable {
        let info: [Info]

        struct Info: Codable {
            let duration: Int
            let hash: String
        }
    }
}

// MARK: - :kugou KuGou.kt
//
// Ktor client config in Kotlin: expectSuccess = true, ContentNegotiation JSON
// (ignoreUnknownKeys, explicitNulls = false, encodeDefaults = true; also
// registered for text/html and text/plain), ContentEncoding gzip+deflate
// (URLSession does this automatically), HttpTimeout request 15000ms /
// connect 10000ms / socket 15000ms.

private let otKuGouPageSize = 8          // PAGE_SIZE
private let otKuGouHeadCutLimit = 30     // HEAD_CUT_LIMIT

/// KuGou Lyrics Library. Modified from ViMusic (https://github.com/vfsfitvnm/ViMusic).
enum OTKuGou {
    static var useTraditionalChinese: Bool = false

    private static let timeout: TimeInterval = 15

    static func getLyrics(title: String, artist: String, duration: Int) async -> Result<String, Error> {
        do {
            let keyword = generateKeyword(title: title, artist: artist)
            if let candidate = try await getLyricsCandidate(keyword: keyword, duration: duration) {
                let downloaded = try await downloadLyrics(id: candidate.id, accessKey: candidate.accesskey)
                guard let decoded = Data(base64Encoded: downloaded.content),
                      let text = String(data: decoded, encoding: .utf8) else {
                    throw OTSmallModuleError.illegalState("No lyrics candidate")
                }
                return .success(normalize(text))
            }
            throw OTSmallModuleError.illegalState("No lyrics candidate")
        } catch {
            return .failure(error)
        }
    }

    static func getAllPossibleLyricsOptions(
        title: String, artist: String, duration: Int, callback: (String) -> Void
    ) async throws {
        let keyword = generateKeyword(title: title, artist: artist)
        for song in try await searchSongs(keyword: keyword).data.info {
            if duration == -1 || abs(song.duration - duration) <= durationTolerance {
                if let candidate = try await searchLyricsByHash(hash: song.hash).candidates.first {
                    let downloaded = try await downloadLyrics(id: candidate.id, accessKey: candidate.accesskey)
                    if let decoded = Data(base64Encoded: downloaded.content),
                       let text = String(data: decoded, encoding: .utf8) {
                        callback(normalize(text))
                    }
                }
            }
        }
        for candidate in try await searchLyricsByKeyword(keyword: keyword, duration: duration).candidates {
            let downloaded = try await downloadLyrics(id: candidate.id, accessKey: candidate.accesskey)
            if let decoded = Data(base64Encoded: downloaded.content),
               let text = String(data: decoded, encoding: .utf8) {
                callback(normalize(text))
            }
        }
    }

    static func getLyricsCandidate(
        keyword: OTKeyword, duration: Int
    ) async throws -> OTSearchLyricsResponse.Candidate? {
        for song in try await searchSongs(keyword: keyword).data.info {
            if duration == -1 || abs(song.duration - duration) <= durationTolerance {
                // if duration == -1, we don't care duration
                let candidate = try await searchLyricsByHash(hash: song.hash).candidates.first
                if let candidate { return candidate }
            }
        }
        return try await searchLyricsByKeyword(keyword: keyword, duration: duration).candidates.first
    }

    static func searchSongs(keyword: OTKeyword) async throws -> OTSearchSongResponse {
        // Kotlin appends keyword via url.encodedParameters with
        // encodeURLParameter(spaceToPlus = false) — URLComponents percent-
        // encodes the same way (space as %20).
        try await OTSmallHTTP.get(
            "https://mobileservice.kugou.com/api/v3/search/song",
            parameters: [
                ("version", "9108"),
                ("plat", "0"),
                ("pagesize", String(otKuGouPageSize)),
                ("showtype", "0"),
                ("keyword", "\(keyword.title) - \(keyword.artist)"),
            ],
            timeout: timeout, expectSuccess: true)
    }

    private static func searchLyricsByKeyword(keyword: OTKeyword, duration: Int) async throws -> OTSearchLyricsResponse {
        try await OTSmallHTTP.get(
            "https://lyrics.kugou.com/search",
            parameters: [
                ("ver", "1"),
                ("man", "yes"),
                ("client", "pc"),
                // if duration == -1, we don't care duration
                ("duration", duration != -1 ? String(duration * 1000) : nil),
                ("keyword", "\(keyword.title) - \(keyword.artist)"),
            ],
            timeout: timeout, expectSuccess: true)
    }

    private static func searchLyricsByHash(hash: String) async throws -> OTSearchLyricsResponse {
        try await OTSmallHTTP.get(
            "https://lyrics.kugou.com/search",
            parameters: [
                ("ver", "1"),
                ("man", "yes"),
                ("client", "pc"),
                ("hash", hash),
            ],
            timeout: timeout, expectSuccess: true)
    }

    private static func downloadLyrics(id: Int64, accessKey: String) async throws -> OTDownloadLyricsResponse {
        try await OTSmallHTTP.get(
            "https://lyrics.kugou.com/download",
            parameters: [
                ("fmt", "lrc"),
                ("charset", "utf8"),
                ("client", "pc"),
                ("ver", "1"),
                ("id", String(id)),
                ("accesskey", accessKey),
            ],
            timeout: timeout, expectSuccess: true)
    }

    private static func normalizeTitle(_ title: String) -> String {
        title.kotlinReplacing("\\(.*\\)", with: "")
            .kotlinReplacing("（.*）", with: "")
            .kotlinReplacing("「.*」", with: "")
            .kotlinReplacing("『.*』", with: "")
            .kotlinReplacing("<.*>", with: "")
            .kotlinReplacing("《.*》", with: "")
            .kotlinReplacing("〈.*〉", with: "")
            .kotlinReplacing("＜.*＞", with: "")
    }

    private static func normalizeArtist(_ artist: String) -> String {
        artist.replacingOccurrences(of: ", ", with: "、")
            .replacingOccurrences(of: " & ", with: "、")
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: "和", with: "、")
            .kotlinReplacing("\\(.*\\)", with: "")
            .kotlinReplacing("（.*）", with: "")
    }

    static func generateKeyword(title: String, artist: String) -> OTKeyword {
        OTKeyword(title: normalizeTitle(title), artist: normalizeArtist(artist))
    }

    /// Kotlin `private fun String.normalize()`.
    private static func normalize(_ string: String) -> String {
        let lines = string.replacingOccurrences(of: "&apos;", with: "'")
            .kotlinLines
            .filter { $0.kotlinMatches(acceptedRegex) }
        // Remove useless information such as singer, writer, composer, guitar, etc.
        var headCutLine = 0
        if !lines.isEmpty {
            for i in stride(from: min(otKuGouHeadCutLimit, lines.count - 1), through: 0, by: -1) {
                if lines[i].kotlinMatches(bannedRegex) {
                    headCutLine = i + 1
                    break
                }
            }
        }
        let filteredLines = Array(lines.dropFirst(headCutLine))

        var tailCutLine = 0
        if !lines.isEmpty {
            for i in stride(from: min(lines.count - otKuGouHeadCutLimit, lines.count - 1), through: 0, by: -1) {
                if lines[lines.count - 1 - i].kotlinMatches(bannedRegex) {
                    tailCutLine = i + 1
                    break
                }
            }
        }
        let finalLines = Array(filteredLines.dropLast(tailCutLine))

        return finalLines.joined(separator: "\n")
    }

    private static let acceptedRegex = "\\[(\\d\\d):(\\d\\d)\\.(\\d{2,3})\\].*"
    private static let bannedRegex = ".+].+[:：].+"

    private static let durationTolerance = 8 // DURATION_TOLERANCE
}

// MARK: - :lrclib models/Track.kt

struct OTLrcLibTrack: Codable {
    let id: Int
    let trackName: String
    let artistName: String
    let duration: Double
    let plainLyrics: String?
    let syncedLyrics: String?
}

extension Array where Element == OTLrcLibTrack {
    /// `internal fun List<Track>.bestMatchingFor(duration: Int)`
    func bestMatchingFor(duration: Int) -> OTLrcLibTrack? {
        if isEmpty { return nil }

        if duration == -1 {
            return first { $0.syncedLyrics != nil } ?? first
        }

        guard let best = self.min(by: {
            abs(Int($0.duration) - duration) < abs(Int($1.duration) - duration)
        }) else { return nil }
        return abs(Int(best.duration) - duration) <= 2 ? best : nil
    }

    /// `internal fun List<Track>.bestMatchingFor(duration, trackName, artistName)`
    func bestMatchingFor(
        duration: Int,
        trackName: String? = nil,
        artistName: String? = nil
    ) -> OTLrcLibTrack? {
        if isEmpty { return nil }

        if duration == -1 {
            if let trackName, let artistName {
                return findBestMatch(trackName: trackName, artistName: artistName)
            }
            return first { $0.syncedLyrics != nil } ?? first
        }

        guard let best = self.min(by: {
            abs(Int($0.duration) - duration) < abs(Int($1.duration) - duration)
        }) else { return nil }
        return abs(Int(best.duration) - duration) <= 2 ? best : nil
    }

    private func findBestMatch(trackName: String, artistName: String) -> OTLrcLibTrack? {
        let normalizedTrackName = trackName.trimmingCharacters(in: .whitespaces).lowercased()
        let normalizedArtistName = artistName.trimmingCharacters(in: .whitespaces).lowercased()

        let best = self.max { a, b in
            score(a) < score(b)
        }
        func score(_ track: OTLrcLibTrack) -> Double {
            let trackNameSimilarity = OTLrcLibTrackSimilarity.calculateSimilarity(
                normalizedTrackName, track.trackName.trimmingCharacters(in: .whitespaces).lowercased())
            let artistNameSimilarity = OTLrcLibTrackSimilarity.calculateSimilarity(
                normalizedArtistName, track.artistName.trimmingCharacters(in: .whitespaces).lowercased())
            var score = (trackNameSimilarity + artistNameSimilarity) / 2.0
            if track.syncedLyrics != nil { score += 0.1 }
            return score
        }
        guard let best else { return nil }
        let trackNameSimilarity = OTLrcLibTrackSimilarity.calculateSimilarity(
            normalizedTrackName, best.trackName.trimmingCharacters(in: .whitespaces).lowercased())
        let artistNameSimilarity = OTLrcLibTrackSimilarity.calculateSimilarity(
            normalizedArtistName, best.artistName.trimmingCharacters(in: .whitespaces).lowercased())
        return (trackNameSimilarity + artistNameSimilarity) / 2.0 > 0.6 ? best : nil
    }
}

/// Private helpers of lrclib/models/Track.kt.
enum OTLrcLibTrackSimilarity {
    static func calculateSimilarity(_ str1: String, _ str2: String) -> Double {
        if str1 == str2 { return 1.0 }
        if str1.isEmpty || str2.isEmpty { return 0.0 }

        let containsScore = (str1.contains(str2) || str2.contains(str1)) ? 0.8 : 0.0

        let maxLength = max(str1.count, str2.count)
        let distance = levenshteinDistance(str1, str2)
        let distanceScore = 1.0 - (Double(distance) / Double(maxLength))

        return max(containsScore, distanceScore)
    }

    static func levenshteinDistance(_ str1: String, _ str2: String) -> Int {
        let a = Array(str1)
        let b = Array(str2)
        let len1 = a.count
        let len2 = b.count
        var matrix = Array(repeating: Array(repeating: 0, count: len2 + 1), count: len1 + 1)

        for i in 0...len1 { matrix[i][0] = i }
        for j in 0...len2 { matrix[0][j] = j }

        if len1 > 0 && len2 > 0 {
            for i in 1...len1 {
                for j in 1...len2 {
                    let cost = a[i - 1] == b[j - 1] ? 0 : 1
                    matrix[i][j] = min(
                        matrix[i - 1][j] + 1,       // deletion
                        matrix[i][j - 1] + 1,       // insertion
                        matrix[i - 1][j - 1] + cost // substitution
                    )
                }
            }
        }

        return matrix[len1][len2]
    }
}

// MARK: - :lrclib LrcLib.kt
//
// Ktor client: CIO engine, ContentNegotiation JSON (isLenient,
// ignoreUnknownKeys), HttpTimeout request 15000 / connect 10000 /
// socket 15000, defaultRequest url("https://lrclib.net"), expectSuccess = true.

enum OTLrcLib {
    private static let timeout: TimeInterval = 15

    private static func queryLyrics(
        artist: String,
        title: String,
        album: String? = nil
    ) async throws -> [OTLrcLibTrack] {
        let tracks: [OTLrcLibTrack] = try await OTSmallHTTP.get(
            "https://lrclib.net/api/search",
            parameters: [
                ("track_name", title),
                ("artist_name", artist),
                ("album_name", album),
            ],
            timeout: timeout, expectSuccess: true)
        return tracks.filter { $0.syncedLyrics != nil }
    }

    static func getLyrics(
        title: String,
        artist: String,
        duration: Int,
        album: String? = nil
    ) async -> Result<String, Error> {
        do {
            let tracks = try await queryLyrics(artist: artist, title: title, album: album)

            let res: Lyrics?
            if duration == -1 {
                res = tracks.bestMatchingFor(duration: duration, trackName: title, artistName: artist)?
                    .syncedLyrics.map(Lyrics.init)
            } else {
                res = tracks.bestMatchingFor(duration: duration)?.syncedLyrics.map(Lyrics.init)
            }

            if let res {
                return .success(res.text)
            } else {
                throw OTSmallModuleError.illegalState("Lyrics unavailable")
            }
        } catch {
            return .failure(error)
        }
    }

    static func getAllLyrics(
        title: String,
        artist: String,
        duration: Int,
        album: String? = nil,
        callback: (String) -> Void
    ) async throws {
        let tracks = try await queryLyrics(artist: artist, title: title, album: album)
        var count = 0
        var plain = 0

        let sortedTracks: [OTLrcLibTrack]
        if duration == -1 {
            sortedTracks = tracks.sorted { a, b in
                score(a) > score(b)
            }
            func score(_ track: OTLrcLibTrack) -> Double {
                var score = 0.0
                if track.syncedLyrics != nil { score += 1.0 }
                let titleSimilarity = calculateStringSimilarity(title, track.trackName)
                let artistSimilarity = calculateStringSimilarity(artist, track.artistName)
                score += (titleSimilarity + artistSimilarity) / 2.0
                return score
            }
        } else {
            sortedTracks = tracks.sorted {
                abs(Int($0.duration) - duration) < abs(Int($1.duration) - duration)
            }
        }

        for track in sortedTracks {
            try Task.checkCancellation() // currentCoroutineContext().ensureActive()
            if count <= 4 {
                if let synced = track.syncedLyrics, duration == -1 {
                    count += 1
                    callback(synced)
                } else {
                    if let synced = track.syncedLyrics,
                       abs(Int(track.duration) - duration) <= 2 {
                        count += 1
                        callback(synced)
                    }
                    if let plainLyrics = track.plainLyrics,
                       abs(Int(track.duration) - duration) <= 2 && plain == 0 {
                        count += 1
                        plain += 1
                        callback(plainLyrics)
                    }
                }
            }
        }
    }

    private static func calculateStringSimilarity(_ str1: String, _ str2: String) -> Double {
        let s1 = str1.trimmingCharacters(in: .whitespaces).lowercased()
        let s2 = str2.trimmingCharacters(in: .whitespaces).lowercased()

        if s1 == s2 { return 1.0 }
        if s1.isEmpty || s2.isEmpty { return 0.0 }

        if s1.contains(s2) || s2.contains(s1) {
            return 0.8
        } else {
            let maxLength = max(s1.count, s2.count)
            let distance = levenshteinDistance(s1, s2)
            return 1.0 - (Double(distance) / Double(maxLength))
        }
    }

    private static func levenshteinDistance(_ str1: String, _ str2: String) -> Int {
        // Same implementation as models/Track.kt (duplicated in Kotlin too).
        OTLrcLibTrackSimilarity.levenshteinDistance(str1, str2)
    }

    static func lyrics(
        artist: String,
        title: String
    ) async -> Result<[OTLrcLibTrack], Error> {
        do {
            return .success(try await queryLyrics(artist: artist, title: title, album: nil))
        } catch {
            return .failure(error)
        }
    }

    /// Kotlin `@JvmInline value class Lyrics(val text: String)`.
    struct Lyrics {
        let text: String

        var sentences: [Int64: String]? {
            // runCatching { buildMap { ... } }.getOrNull()
            var map: [Int64: String] = [:]
            map[0] = ""
            for line in text.trimmingCharacters(in: .whitespacesAndNewlines).kotlinLines
            where line.count >= 10 {
                let chars = Array(line)
                func digit(_ index: Int) -> Int64? {
                    chars[index].wholeNumberValue.map(Int64.init)
                }
                guard let d8 = digit(8), let d7 = digit(7), let d5 = digit(5),
                      let d4 = digit(4), let d2 = digit(2), let d1 = digit(1) else {
                    return nil // digitToInt() throws -> getOrNull() == nil
                }
                let key = d8 * 10
                    + d7 * 100
                    + d5 * 1000
                    + d4 * 10000
                    + d2 * 60 * 1000
                    + d1 * 600 * 1000
                map[key] = String(chars[10...])
            }
            return map
        }
    }
}

// MARK: - :simpmusic models/LyricsResponse.kt

struct OTLyricsData: Codable {
    var id: String? = nil
    var videoId: String? = nil
    var title: String? = nil        // @SerialName("songTitle")
    var artist: String? = nil       // @SerialName("artistName")
    var album: String? = nil        // @SerialName("albumName")
    var duration: Int? = nil        // @SerialName("durationSeconds")
    var syncedLyrics: String? = nil
    var plainLyrics: String? = nil  // @SerialName("plainLyric")
    var richSyncLyrics: String? = nil
    var vote: Int? = nil

    enum CodingKeys: String, CodingKey {
        case id
        case videoId
        case title = "songTitle"
        case artist = "artistName"
        case album = "albumName"
        case duration = "durationSeconds"
        case syncedLyrics
        case plainLyrics = "plainLyric"
        case richSyncLyrics
        case vote
    }
}

struct OTSimpMusicApiResponse: Codable {
    var type: String? = nil
    var data: [OTLyricsData] = []

    var success: Bool { type == "success" }
}

// MARK: - :simpmusic SimpMusicLyrics.kt
//
// Ktor client: CIO, JSON (isLenient, ignoreUnknownKeys, explicitNulls=false),
// HttpTimeout 15000/10000/15000, defaultRequest url(BASE_URL) +
// Accept: application/json, User-Agent: SimpMusicLyrics/1.0,
// Content-Type: application/json, expectSuccess = false.

enum OTSimpMusicLyrics {
    private static let baseURL = "https://api-lyrics.simpmusic.org/v1/" // BASE_URL
    private static let timeout: TimeInterval = 15
    private static let headers = [
        "Accept": "application/json",
        "User-Agent": "SimpMusicLyrics/1.0",
        "Content-Type": "application/json",
    ]

    static func getLyricsByVideoId(videoId: String) async -> [OTLyricsData] {
        // runCatching { ... }.getOrDefault(emptyList())
        do {
            guard let url = URL(string: baseURL + videoId) else { return [] }
            var request = URLRequest(url: url)
            request.timeoutInterval = timeout
            for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
            let (data, response) = try await URLSession.shared.data(for: request)
            if (response as? HTTPURLResponse)?.statusCode == 200 {
                let apiResponse = try JSONDecoder().decode(OTSimpMusicApiResponse.self, from: data)
                if apiResponse.success {
                    return apiResponse.data
                } else {
                    return []
                }
            } else {
                return []
            }
        } catch {
            return []
        }
    }

    static func getLyrics(
        videoId: String,
        duration: Int = 0
    ) async -> Result<String, Error> {
        do {
            let tracks = await getLyricsByVideoId(videoId: videoId)

            if tracks.isEmpty {
                throw OTSmallModuleError.illegalState("Lyrics unavailable")
            }

            let bestMatch: OTLyricsData?
            if duration > 0 && tracks.count > 1 {
                bestMatch = tracks.min {
                    abs(($0.duration ?? 0) - duration) < abs(($1.duration ?? 0) - duration)
                }
            } else {
                bestMatch = tracks.first
            }

            guard let lyrics = bestMatch?.syncedLyrics ?? bestMatch?.plainLyrics else {
                throw OTSmallModuleError.illegalState("Lyrics unavailable")
            }

            return .success(lyrics)
        } catch {
            return .failure(error)
        }
    }

    static func getAllLyrics(
        videoId: String,
        duration: Int = 0,
        callback: (String) -> Void
    ) async {
        let tracks = await getLyricsByVideoId(videoId: videoId)
        var count = 0
        var plain = 0

        let sortedTracks: [OTLyricsData]
        if duration > 0 {
            sortedTracks = tracks.sorted {
                abs(($0.duration ?? 0) - duration) < abs(($1.duration ?? 0) - duration)
            }
        } else {
            sortedTracks = tracks
        }

        for track in sortedTracks {
            if count <= 4 {
                if let synced = track.syncedLyrics,
                   abs((track.duration ?? 0) - duration) <= 5 {
                    count += 1
                    callback(synced)
                }
                if let plainLyrics = track.plainLyrics,
                   abs((track.duration ?? 0) - duration) <= 5 && plain == 0 {
                    count += 1
                    plain += 1
                    callback(plainLyrics)
                }
            }
        }
    }
}

// MARK: - :betterlyrics models/Track.kt

struct OTTtmlResponse: Codable {
    /// @JsonNames("ttml", "lyrics")
    var ttml: String = ""
    var provider: String? = nil

    enum CodingKeys: String, CodingKey {
        case ttml
        case lyrics
        case provider
    }

    init(ttml: String = "", provider: String? = nil) {
        self.ttml = ttml
        self.provider = provider
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ttml = try container.decodeIfPresent(String.self, forKey: .ttml)
            ?? container.decodeIfPresent(String.self, forKey: .lyrics)
            ?? ""
        provider = try container.decodeIfPresent(String.self, forKey: .provider)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ttml, forKey: .ttml)
        try container.encodeIfPresent(provider, forKey: .provider)
    }
}

struct OTBetterLyricsSearchResponse: Codable {
    let results: [OTBetterLyricsTrack]
}

struct OTBetterLyricsTrack: Codable {
    let title: String
    let artist: String
    var album: String? = nil
    let duration: Double
    var lyrics: OTBetterLyricsLyrics? = nil
}

struct OTBetterLyricsLyrics: Codable {
    let lines: [OTBetterLyricsLine]
}

struct OTBetterLyricsLine: Codable {
    let text: String
    let startTime: Double
    var words: [OTBetterLyricsWord]? = nil
}

struct OTBetterLyricsWord: Codable {
    let text: String
    let startTime: Double
    let endTime: Double
}

// MARK: - :betterlyrics BetterLyrics.kt
//
// Ktor client: OkHttp engine, ContentNegotiation JSON (isLenient,
// ignoreUnknownKeys, coerceInputValues), HttpTimeout request 20000 /
// connect 15000 / socket 20000, defaultRequest url("https://lyrics-api.boidu.dev/"),
// expectSuccess = false (don't throw on non-2xx, handle gracefully).

enum OTBetterLyrics {
    private static let apiBaseURL = "https://lyrics-api.boidu.dev/" // API_BASE_URL
    private static let ttmlLyricsPath = "getLyrics"                 // TTML_LYRICS_PATH
    private static let kugouLyricsPath = "kugou/getLyrics"          // KUGOU_LYRICS_PATH
    private static let timeout: TimeInterval = 20

    static var logger: ((String) -> Void)? = nil

    private static func fetchLyrics(
        artist: String,
        title: String,
        album: String?,
        durationSeconds: Int
    ) async -> String? {
        let cleanTitle = title.trimmingCharacters(in: .whitespaces)
        let cleanArtist = artist.trimmingCharacters(in: .whitespaces)
        let cleanAlbum = album?.trimmingCharacters(in: .whitespaces) ?? ""

        if cleanTitle.isBlank || cleanArtist.isBlank { return nil }

        let endpoints = [ttmlLyricsPath, kugouLyricsPath]

        for endpoint in endpoints {
            if let lyrics = await fetchLyricsFromEndpoint(
                endpoint: endpoint,
                title: cleanTitle,
                artist: cleanArtist,
                album: cleanAlbum,
                durationSeconds: durationSeconds
            ) {
                return lyrics
            }
        }

        return nil
    }

    private static func fetchLyricsFromEndpoint(
        endpoint: String,
        title: String,
        artist: String,
        album: String,
        durationSeconds: Int
    ) async -> String? {
        logger?(buildRequestLog(endpoint: endpoint, title: title, artist: artist,
                                album: album, durationSeconds: durationSeconds))

        do {
            var components = URLComponents(string: apiBaseURL + endpoint)
            var items = [
                URLQueryItem(name: "s", value: title),
                URLQueryItem(name: "a", value: artist),
            ]
            if !album.isBlank { items.append(URLQueryItem(name: "al", value: album)) }
            if durationSeconds > 0 { items.append(URLQueryItem(name: "d", value: String(durationSeconds))) }
            components?.queryItems = items
            guard let url = components?.url else { return nil }
            var request = URLRequest(url: url)
            request.timeoutInterval = timeout
            let (data, response) = try await URLSession.shared.data(for: request)
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0

            logger?("\(endpoint) response status: \(statusCode)")

            let responseText = String(data: data, encoding: .utf8) ?? ""
            if !(200...299).contains(statusCode) {
                logger?("\(endpoint) request failed with status: \(statusCode)")
                return nil
            }

            let lyrics: String
            do {
                lyrics = try decodeLyrics(responseText)
            } catch {
                logger?("\(endpoint) parse error: \(error.localizedDescription)")
                lyrics = ""
            }

            logger?("\(endpoint) lyrics length: \(lyrics.count)")
            return lyrics.isBlank ? nil : lyrics
        } catch {
            logger?("\(endpoint) error fetching lyrics: \(error)")
            return nil
        }
    }

    private static func decodeLyrics(_ responseText: String) throws -> String {
        let trimmed = responseText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("<") { return trimmed }
        return try JSONDecoder().decode(OTTtmlResponse.self, from: Data(responseText.utf8)).ttml
    }

    private static func buildRequestLog(
        endpoint: String,
        title: String,
        artist: String,
        album: String,
        durationSeconds: Int
    ) -> String {
        var log = ""
        log += "Sending request to "
        log += apiBaseURL
        log += endpoint
        log += " (s="
        log += title
        log += ", a="
        log += artist
        if !album.isBlank {
            log += ", al="
            log += album
        }
        if durationSeconds > 0 {
            log += ", d="
            log += String(durationSeconds)
        }
        log += ")"
        return log
    }

    static func getLyrics(
        title: String,
        artist: String,
        album: String? = nil,
        durationSeconds: Int = -1
    ) async -> Result<String, Error> {
        do {
            // require(title.isNotBlank() && artist.isNotBlank())
            guard !title.isBlank && !artist.isBlank else {
                throw OTSmallModuleError.illegalArgument("Song title and artist are required")
            }
            guard let ttml = await fetchLyrics(
                artist: artist,
                title: title,
                album: album,
                durationSeconds: durationSeconds
            ) else {
                throw OTSmallModuleError.illegalState("Lyrics unavailable")
            }
            return .success(ttml)
        } catch {
            return .failure(error)
        }
    }

    static func getAllLyrics(
        title: String,
        artist: String,
        album: String? = nil,
        durationSeconds: Int = -1,
        callback: (String) -> Void
    ) async {
        let result = await getLyrics(
            title: title,
            artist: artist,
            album: album,
            durationSeconds: durationSeconds
        )
        if case .success(let ttml) = result {
            callback(ttml)
        }
    }
}

// MARK: - :betterlyrics TTMLParser.kt
//
// org.w3c.dom equivalent: a minimal DOM (element/text nodes, attributes in
// document order, textContent, getElementsByTagName("*") in document order)
// built with Foundation XMLParser. Namespaces are NOT processed, so tag and
// attribute names keep their prefixes ("ttm:agent", "xml:lang"), matching how
// the Kotlin code reads tagName / nodeName with isNamespaceAware = true.

final class OTXMLElement {
    let tagName: String
    var attributes: [(name: String, value: String)] = []
    var childNodes: [OTXMLNode] = []

    init(tagName: String) { self.tagName = tagName }

    /// Element.getAttribute(name) — "" when absent, like DOM.
    func getAttribute(_ name: String) -> String {
        attributes.first { $0.name == name }?.value ?? ""
    }

    /// Node.textContent — concatenation of all descendant text.
    var textContent: String {
        childNodes.map { node in
            switch node {
            case .text(let text): return text
            case .element(let element): return element.textContent
            }
        }.joined()
    }

    /// Element.getElementsByTagName("*") — all descendant elements,
    /// document order (does not include self).
    func getElementsByTagNameStar() -> [OTXMLElement] {
        var result: [OTXMLElement] = []
        for node in childNodes {
            if case .element(let element) = node {
                result.append(element)
                result.append(contentsOf: element.getElementsByTagNameStar())
            }
        }
        return result
    }
}

enum OTXMLNode {
    case element(OTXMLElement)
    case text(String)

    var isElement: Bool { if case .element = self { return true }; return false }
    var isText: Bool { if case .text = self { return true }; return false }
}

private final class OTXMLDOMBuilder: NSObject, XMLParserDelegate {
    private var stack: [OTXMLElement] = []
    private(set) var root: OTXMLElement?

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String]
    ) {
        let element = OTXMLElement(tagName: elementName)
        // XMLParser gives attributes as a dictionary; order is not preserved
        // (DOM NamedNodeMap order is implementation-defined in Kotlin too).
        element.attributes = attributeDict.map { (name: $0.key, value: $0.value) }
        if let parent = stack.last {
            parent.childNodes.append(.element(element))
        } else if root == nil {
            root = element
        }
        stack.append(element)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        if !stack.isEmpty { stack.removeLast() }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        stack.last?.childNodes.append(.text(string))
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let text = String(data: CDATABlock, encoding: .utf8) {
            stack.last?.childNodes.append(.text(text))
        }
    }
}

enum OTTtmlParser {
    struct ParsedLine {
        let text: String
        let startTime: Double
        let endTime: Double
        let words: [ParsedWord]
        var isBackground: Bool = false
        var agent: String? = nil
        var providerRomanizedText: String? = nil
        var providerRomanizedWords: [String]? = nil
        var providerRomanizedLanguage: String? = nil
        var providerTranslationText: String? = nil
    }

    struct ParsedWord {
        var text: String
        let startTime: Double
        let endTime: Double
        var isBackground: Bool = false
    }

    private struct TimingContext {
        let tickRate: Double
        let frameRate: Double
    }

    private struct ParsedTransliteration {
        let text: String
        let words: [String]
        let language: String?
    }

    private static let whitespaceRegex = "\\s+"

    static func parseTTML(_ ttml: String) -> [ParsedLine] {
        var lines: [ParsedLine] = []

        // try { ... } catch (e: Exception) { e.printStackTrace(); return emptyList() }
        let builder = OTXMLDOMBuilder()
        let parser = XMLParser(data: Data(ttml.utf8))
        parser.delegate = builder
        parser.shouldProcessNamespaces = false
        guard parser.parse(), let documentElement = builder.root else {
            return []
        }
        let timingContext = readTimingContext(documentElement)
        let transliterations = parseTransliterations(documentElement)
        let translations = parseTranslations(documentElement)

        let divElements = documentElement.getElementsByTagNameStar()

        for divElement in divElements {
            if !divElement.tagName.lowercased().hasSuffix("div") { continue }

            let pElements = divElement.getElementsByTagNameStar()

            for pElement in pElements {
                if !pElement.tagName.lowercased().hasSuffix("p") { continue }
                if let line = parseParagraph(
                    pElement, timingContext: timingContext,
                    transliterations: transliterations, translations: translations) {
                    lines.append(line)
                }
            }
        }

        if lines.isEmpty {
            let pElements = documentElement.getElementsByTagNameStar()

            for pElement in pElements {
                if !pElement.tagName.lowercased().hasSuffix("p") { continue }
                if let line = parseParagraph(
                    pElement, timingContext: timingContext,
                    transliterations: transliterations, translations: translations) {
                    lines.append(line)
                }
            }
        }

        return lines.sorted { $0.startTime < $1.startTime }
    }

    /// The <p> handling block, identical in both loops of the Kotlin original.
    private static func parseParagraph(
        _ pElement: OTXMLElement,
        timingContext: TimingContext,
        transliterations: [String: ParsedTransliteration],
        translations: [String: String]
    ) -> ParsedLine? {
        let begin = pElement.getAttribute("begin")
        let end = pElement.getAttribute("end")
        let dur = pElement.getAttribute("dur")
        if begin.isEmpty { return nil }

        let startTime = parseTime(begin, timingContext: timingContext)
        let endTime: Double
        if !end.isEmpty {
            endTime = parseTime(end, timingContext: timingContext)
        } else if !dur.isEmpty {
            endTime = startTime + parseTime(dur, timingContext: timingContext)
        } else {
            endTime = startTime + 5.0
        }

        let agentAttr = pElement.getAttribute("ttm:agent")
        let fallbackAgentAttr = pElement.attributes
            .first { $0.name.lowercased().hasSuffix("agent") }?
            .value
        let agent: String? = !agentAttr.isEmpty ? agentAttr : (fallbackAgentAttr?.isEmpty == false ? fallbackAgentAttr : nil)
        let lineKey = readAttributeBySuffix(pElement, suffix: "key")
        let transliteration = lineKey.flatMap { transliterations[$0] }
        let translation = lineKey.flatMap { translations[$0] }

        var words: [ParsedWord] = []
        var lineText = ""

        parseSpanElements(pElement, words: &words, lineText: &lineText,
                          lineStartTime: startTime, lineEndTime: endTime,
                          isBackground: false, timingContext: timingContext)

        if lineText.isEmpty {
            let directText = getDirectTextContent(pElement)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !directText.isEmpty {
                lineText += directText
            }
        }

        if !lineText.isEmpty {
            return ParsedLine(
                text: lineText.trimmingCharacters(in: .whitespacesAndNewlines),
                startTime: startTime,
                endTime: endTime,
                words: words,
                isBackground: false,
                agent: agent,
                providerRomanizedText: transliteration?.text,
                providerRomanizedWords: transliteration?.words,
                providerRomanizedLanguage: transliteration?.language,
                providerTranslationText: translation
            )
        }
        return nil
    }

    private static func parseTransliterations(_ root: OTXMLElement) -> [String: ParsedTransliteration] {
        var latinTransliterations: [String: ParsedTransliteration] = [:]
        var fallbackTransliterations: [String: ParsedTransliteration] = [:]
        let elements = root.getElementsByTagNameStar()

        for transliterationElement in elements {
            if !transliterationElement.tagName.lowercased().hasSuffix("transliteration") { continue }

            let language = readAttributeBySuffix(transliterationElement, suffix: "lang")
            let isLatin = language?.lowercased().contains("latn") == true

            let textElements = transliterationElement.getElementsByTagNameStar()
            for textElement in textElements {
                if !textElement.tagName.lowercased().hasSuffix("text") { continue }

                guard let lineKey = readAttributeBySuffix(textElement, suffix: "for") else { continue }
                let parsed = parseTransliterationLine(textElement, language: language)
                if !parsed.text.isBlank {
                    if isLatin {
                        if latinTransliterations[lineKey] == nil {
                            latinTransliterations[lineKey] = parsed
                        }
                    } else {
                        if fallbackTransliterations[lineKey] == nil {
                            fallbackTransliterations[lineKey] = parsed
                        }
                    }
                }
            }
        }

        // return fallbackTransliterations.apply { putAll(latinTransliterations) }
        for (key, value) in latinTransliterations {
            fallbackTransliterations[key] = value
        }
        return fallbackTransliterations
    }

    private static func parseTranslations(_ root: OTXMLElement) -> [String: String] {
        var translations: [String: String] = [:]
        let elements = root.getElementsByTagNameStar()

        for translationElement in elements {
            if !translationElement.tagName.lowercased().hasSuffix("translation") { continue }

            let textElements = translationElement.getElementsByTagNameStar()
            for textElement in textElements {
                if !textElement.tagName.lowercased().hasSuffix("text") { continue }

                guard let lineKey = readAttributeBySuffix(textElement, suffix: "for") else { continue }
                guard let translatedText = normalizeProvidedRomanization(textElement.textContent)
                else { continue }
                translations[lineKey] = translatedText
            }
        }

        return translations
    }

    private static func parseTransliterationLine(
        _ element: OTXMLElement,
        language: String?
    ) -> ParsedTransliteration {
        var lineText = ""
        var words: [String] = []
        parseTransliterationNodes(element, lineText: &lineText, words: &words)

        return ParsedTransliteration(
            text: normalizeProvidedRomanization(lineText) ?? "",
            words: words.compactMap(normalizeProvidedRomanization),
            language: language
        )
    }

    private static func parseTransliterationNodes(
        _ element: OTXMLElement,
        lineText: inout String,
        words: inout [String]
    ) {
        for node in element.childNodes {
            switch node {
            case .element(let childElement):
                if childElement.tagName.lowercased().hasSuffix("span") {
                    let rawText = childElement.textContent
                    lineText += rawText
                    if let normalized = normalizeProvidedRomanization(rawText) {
                        words.append(normalized)
                    }
                } else {
                    parseTransliterationNodes(childElement, lineText: &lineText, words: &words)
                }
            case .text(let text):
                lineText += text
            }
        }
    }

    private static func normalizeProvidedRomanization(_ text: String) -> String? {
        let normalized = text
            .kotlinReplacing(whitespaceRegex, with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? nil : normalized
    }

    private static func parseSpanElements(
        _ element: OTXMLElement,
        words: inout [ParsedWord],
        lineText: inout String,
        lineStartTime: Double,
        lineEndTime: Double,
        isBackground: Bool,
        timingContext: TimingContext
    ) {
        for node in element.childNodes {
            switch node {
            case .element(let childElement):
                if childElement.tagName.lowercased().hasSuffix("span") {
                    let roleAttr = childElement.getAttribute("role")
                    let role = !roleAttr.isEmpty ? roleAttr : childElement.getAttribute("ttm:role")
                    let isBgSpan = role == "x-bg" || isBackground

                    let wordBegin = childElement.getAttribute("begin")
                    let wordEnd = childElement.getAttribute("end")
                    let wordDur = childElement.getAttribute("dur")
                    let hasExplicitTiming =
                        !wordBegin.isEmpty && (!wordEnd.isEmpty || !wordDur.isEmpty)

                    let nestedSpans = childElement.getElementsByTagNameStar()
                    if !nestedSpans.isEmpty && hasDirectSpanChildren(childElement) && !hasExplicitTiming {
                        parseSpanElements(childElement, words: &words, lineText: &lineText,
                                          lineStartTime: lineStartTime, lineEndTime: lineEndTime,
                                          isBackground: isBgSpan, timingContext: timingContext)
                    } else {
                        let wordText = !nestedSpans.isEmpty
                            ? childElement.textContent
                            : getDirectTextContent(childElement)
                        if !wordText.isEmpty {
                            lineText += wordText

                            if hasExplicitTiming {
                                let rawWordStart = parseTime(wordBegin, timingContext: timingContext)
                                let rawWordEnd = !wordEnd.isEmpty
                                    ? parseTime(wordEnd, timingContext: timingContext)
                                    : rawWordStart + parseTime(wordDur, timingContext: timingContext)
                                let wordStartTime = normalizeChildTime(
                                    raw: rawWordStart,
                                    lineStartTime: lineStartTime,
                                    lineEndTime: lineEndTime,
                                    fallback: lineStartTime
                                )
                                let wordEndTime = max(
                                    normalizeChildTime(
                                        raw: rawWordEnd,
                                        lineStartTime: lineStartTime,
                                        lineEndTime: lineEndTime,
                                        fallback: lineEndTime
                                    ),
                                    wordStartTime)
                                let trimmedText = wordText.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !trimmedText.isEmpty {
                                    words.append(
                                        ParsedWord(
                                            text: trimmedText,
                                            startTime: wordStartTime,
                                            endTime: wordEndTime,
                                            isBackground: isBgSpan
                                        )
                                    )
                                }
                            }
                        }
                    }
                }
            case .text(let text):
                if !text.isBlank {
                    lineText += text
                } else if !text.isEmpty && !text.contains("\n") {
                    if let last = words.last, !last.text.hasSuffix(" ") {
                        lineText += " "
                        words[words.count - 1] = ParsedWord(
                            text: last.text + " ",
                            startTime: last.startTime,
                            endTime: last.endTime,
                            isBackground: last.isBackground)
                    }
                }
            }
        }
    }

    private static func hasDirectSpanChildren(_ element: OTXMLElement) -> Bool {
        for node in element.childNodes {
            if case .element(let childElement) = node {
                if childElement.tagName.lowercased().hasSuffix("span") {
                    return true
                }
            }
        }
        return false
    }

    private static func getDirectTextContent(_ element: OTXMLElement) -> String {
        var textBuilder = ""
        for node in element.childNodes {
            if case .text(let text) = node {
                textBuilder += text
            }
        }
        return textBuilder
    }

    private static func normalizeChildTime(
        raw: Double?,
        lineStartTime: Double,
        lineEndTime: Double,
        fallback: Double
    ) -> Double {
        guard let raw, !raw.isNaN, !raw.isInfinite else { return fallback }
        let lineDuration = max(lineEndTime - lineStartTime, 0.0)
        let isProbablyRelative =
            raw < (lineStartTime - 0.25) && raw <= (lineDuration + 1.0)
        let adjusted = isProbablyRelative ? lineStartTime + raw : raw
        return min(max(adjusted, max(lineStartTime, 0.0)), max(lineEndTime, lineStartTime))
    }

    private static func readTimingContext(_ root: OTXMLElement) -> TimingContext {
        func getAttrBySuffix(_ suffix: String) -> String? {
            for attr in root.attributes {
                if attr.name.lowercased().hasSuffix(suffix.lowercased()) {
                    let v = attr.value.trimmingCharacters(in: .whitespaces)
                    if !v.isEmpty { return v }
                }
            }
            return nil
        }

        let baseFrameRate = getAttrBySuffix("frameRate").flatMap(Double.init) ?? 30.0
        let frameRateMultiplierRaw = getAttrBySuffix("frameRateMultiplier")
        let frameRateMultiplier: Double = {
            guard let raw = frameRateMultiplierRaw else { return 1.0 }
            let parts = raw.split(whereSeparator: { $0.isWhitespace })
                .compactMap { Double($0) }
            guard parts.count == 2, parts[1] != 0.0 else { return 1.0 }
            return parts[0] / parts[1]
        }()
        let frameRate = max(baseFrameRate * frameRateMultiplier, 1.0)

        let tickRate = getAttrBySuffix("tickRate").flatMap(Double.init)
            ?? max(frameRate * 1.0, 1.0)

        return TimingContext(
            tickRate: tickRate,
            frameRate: frameRate
        )
    }

    private static func readAttributeBySuffix(
        _ element: OTXMLElement,
        suffix: String
    ) -> String? {
        let directValue = element.getAttribute(suffix)
        if !directValue.isBlank { return directValue }

        for attr in element.attributes {
            let name = attr.name
            if name.lowercased() == suffix.lowercased()
                || name.lowercased().hasSuffix(":\(suffix.lowercased())") {
                let value = attr.value.trimmingCharacters(in: .whitespaces)
                if !value.isEmpty { return value }
            }
        }
        return nil
    }

    private static func parseTime(
        _ timeStr: String,
        timingContext: TimingContext
    ) -> Double {
        let raw = timeStr.trimmingCharacters(in: .whitespaces)
        if raw.isEmpty { return 0.0 }

        // offsetRegex = ^([0-9]+(?:\.[0-9]+)?)(h|ms|m|s|f|t)$ IGNORE_CASE, matchEntire
        if let regex = try? NSRegularExpression(
            pattern: "^([0-9]+(?:\\.[0-9]+)?)(h|ms|m|s|f|t)$",
            options: [.caseInsensitive]),
           let match = regex.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)),
           let valueRange = Range(match.range(at: 1), in: raw),
           let unitRange = Range(match.range(at: 2), in: raw) {
            guard let value = Double(raw[valueRange]) else { return 0.0 }
            switch raw[unitRange].lowercased() {
            case "h": return value * 3600.0
            case "m": return value * 60.0
            case "s": return value
            case "ms": return value / 1000.0
            case "f": return value / timingContext.frameRate
            case "t": return value / timingContext.tickRate
            default: return value
            }
        }

        var cleanClock = raw.replacingOccurrences(of: ";", with: ":")
        while let last = cleanClock.last, last.isLetter {
            cleanClock.removeLast() // trimEnd { it.isLetter() }
        }

        if cleanClock.contains(":") {
            let parts = cleanClock.split(separator: ":", omittingEmptySubsequences: false)
            switch parts.count {
            case 2:
                let minutes = Double(parts[0]) ?? 0.0
                let seconds = Double(parts[1]) ?? 0.0
                return minutes * 60.0 + seconds
            case 3:
                let hours = Double(parts[0]) ?? 0.0
                let minutes = Double(parts[1]) ?? 0.0
                let seconds = Double(parts[2]) ?? 0.0
                return hours * 3600.0 + minutes * 60.0 + seconds
            case 4:
                let hours = Double(parts[0]) ?? 0.0
                let minutes = Double(parts[1]) ?? 0.0
                let seconds = Double(parts[2]) ?? 0.0
                let frames = Double(parts[3]) ?? 0.0
                return hours * 3600.0 + minutes * 60.0 + seconds + (frames / timingContext.frameRate)
            default:
                return Double(cleanClock) ?? 0.0
            }
        }

        return Double(raw) ?? 0.0
    }
}

// MARK: - TestTTML.kt (ported as a test helper)

enum OTTtmlTest {
    /// Kotlin `fun main(args: Array<String>)` — returns the printed output
    /// instead of printing, so it can be asserted in a unit test.
    static func run() -> String {
        let ttml = """
            <?xml version="1.0" encoding="utf-8"?>
            <tt xmlns="http://www.w3.org/ns/ttml">
              <body>
                <div>
                  <p begin="00:00:01.000" end="00:00:05.000">
                    <span begin="00:00:01.000" end="00:00:02.000">mi</span>
                    <span begin="00:00:02.000" end="00:00:03.000">ne,</span>
                  </p>
                </div>
              </body>
            </tt>
            """

        var output = ""
        let lines = OTTtmlParser.parseTTML(ttml)
        for line in lines {
            output += "Line: '\(line.text)'\n"
            for word in line.words {
                output += "  Word: '\(word.text)' (bg=\(word.isBackground)) [\(word.startTime) -> \(word.endTime)]\n"
            }
        }
        return output
    }
}

// MARK: - :lastfm models/Authentication.kt

struct OTAuthentication: Codable {
    let session: Session

    struct Session: Codable {
        let name: String       // Username
        let key: String        // Session Key
        let subscriber: Int    // Last.fm Pro?
    }
}

struct OTTokenResponse: Codable {
    let token: String
}

struct OTLastFmError: Codable {
    let error: Int
    let message: String
}

// MARK: - :lastfm LastFM.kt
//
// Ktor client: OkHttp, ContentNegotiation JSON (isLenient, ignoreUnknownKeys),
// defaultRequest url("https://ws.audioscrobbler.com/2.0/"), expectSuccess = false.
// Every call POSTs application/x-www-form-urlencoded with
// User-Agent "OpenTune (https://codeberg.org/Arturo254/OpenTune)" and an
// api_sig = MD5(sorted key+value concatenation + secret), format=json appended
// AFTER signing (format is not part of the signature).

enum OTLastFM {
    static var sessionKey: String? = nil

    private static let baseURL = "https://ws.audioscrobbler.com/2.0/"

    /// Kotlin `Map<String, String>.apiSig(secret)`.
    private static func apiSig(_ params: [String: String], secret: String) -> String {
        let sorted = params.sorted { $0.key < $1.key }
        let toHash = sorted.map { $0.key + $0.value }.joined() + secret
        let digest = Insecure.MD5.hash(data: Data(toHash.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Kotlin `HttpRequestBuilder.lastfmParams(...)` — builds the signed
    /// form body. Parameter order in the body follows Kotlin's map insertion
    /// order (method, api_key, sk?, extra..., api_sig, format).
    private static func lastfmRequest(
        method: String,
        apiKey: String,
        secret: String,
        sessionKey: String? = nil,
        extra: [(String, String)] = [],
        format: String = "json"
    ) -> URLRequest {
        var paramsForSig: [(String, String)] = [
            ("method", method),
            ("api_key", apiKey),
        ]
        if let sessionKey { paramsForSig.append(("sk", sessionKey)) }
        paramsForSig.append(contentsOf: extra)

        let sig = apiSig(Dictionary(uniqueKeysWithValues: paramsForSig), secret: secret)

        var bodyParams = paramsForSig
        bodyParams.append(("api_sig", sig))
        bodyParams.append(("format", format))

        var request = URLRequest(url: URL(string: baseURL)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("OpenTune (https://codeberg.org/Arturo254/OpenTune)",
                         forHTTPHeaderField: "User-Agent")
        request.httpBody = bodyParams
            .map { "\(formEncode($0.0))=\(formEncode($0.1))" }
            .joined(separator: "&")
            .data(using: .utf8)
        return request
    }

    /// Ktor FormDataContent / Parameters encoding (application/x-www-form-urlencoded).
    private static func formEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._*")
        return value
            .addingPercentEncoding(withAllowedCharacters: allowed)?
            .replacingOccurrences(of: "%20", with: "+") ?? value
    }

    private static func post<T: Decodable>(_ request: URLRequest) async throws -> T {
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode(T.self, from: data)
    }

    // OAuth methods (kept for backward compatibility)

    static func getToken() async -> Result<OTTokenResponse, Error> {
        do {
            let response: OTTokenResponse = try await post(lastfmRequest(
                method: "auth.getToken",
                apiKey: apiKey,
                secret: secret
            ))
            return .success(response)
        } catch {
            return .failure(error)
        }
    }

    static func getSession(token: String) async -> Result<OTAuthentication, Error> {
        do {
            let response: OTAuthentication = try await post(lastfmRequest(
                method: "auth.getSession",
                apiKey: apiKey,
                secret: secret,
                extra: [("token", token)]
            ))
            return .success(response)
        } catch {
            return .failure(error)
        }
    }

    static func getAuthUrl(token: String) -> String {
        "https://www.last.fm/api/auth/?api_key=\(apiKey)&token=\(token)"
    }

    // Mobile session authentication

    static func getMobileSession(username: String, password: String) async -> Result<OTAuthentication, Error> {
        do {
            var request = lastfmRequest(
                method: "auth.getMobileSession",
                apiKey: apiKey,
                secret: secret,
                extra: [("username", username), ("password", password)]
            )
            // Kotlin also adds parameter("format", "json") as a query parameter.
            if let url = request.url,
               var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
                components.queryItems = [URLQueryItem(name: "format", value: "json")]
                request.url = components.url
            }
            let (data, _) = try await URLSession.shared.data(for: request)
            let responseText = String(data: data, encoding: .utf8) ?? ""
            if responseText.contains("\"error\"") {
                let error = try JSONDecoder().decode(OTLastFmError.self, from: Data(responseText.utf8))
                throw OTLastFmException(code: error.error, message: error.message)
            }
            return .success(try JSONDecoder().decode(OTAuthentication.self, from: Data(responseText.utf8)))
        } catch {
            return .failure(error)
        }
    }

    struct OTLastFmException: LocalizedError, CustomStringConvertible {
        let code: Int
        let message: String
        var errorDescription: String? { message }
        var description: String { "LastFmException(code=\(code), message=\(message))" }
    }

    static func updateNowPlaying(
        artist: String, track: String,
        album: String? = nil, trackNumber: Int? = nil, duration: Int? = nil
    ) async -> Result<Void, Error> {
        do {
            guard let sessionKey else {
                // Kotlin: sessionKey!! throws NullPointerException inside runCatching.
                throw OTSmallModuleError.illegalState("sessionKey is null")
            }
            var extra: [(String, String)] = [
                ("artist", artist),
                ("track", track),
            ]
            if let album { extra.append(("album", album)) }
            if let trackNumber { extra.append(("trackNumber", String(trackNumber))) }
            if let duration { extra.append(("duration", String(duration))) }
            _ = try await URLSession.shared.data(for: lastfmRequest(
                method: "track.updateNowPlaying",
                apiKey: apiKey,
                secret: secret,
                sessionKey: sessionKey,
                extra: extra
            ))
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    static func scrobble(
        artist: String, track: String, timestamp: Int64,
        album: String? = nil, trackNumber: Int? = nil, duration: Int? = nil
    ) async -> Result<Void, Error> {
        do {
            guard let sessionKey else {
                throw OTSmallModuleError.illegalState("sessionKey is null")
            }
            var extra: [(String, String)] = [
                ("artist[0]", artist),
                ("track[0]", track),
                ("timestamp[0]", String(timestamp)),
            ]
            if let album { extra.append(("album[0]", album)) }
            if let trackNumber { extra.append(("trackNumber[0]", String(trackNumber))) }
            if let duration { extra.append(("duration[0]", String(duration))) }
            _ = try await URLSession.shared.data(for: lastfmRequest(
                method: "track.scrobble",
                apiKey: apiKey,
                secret: secret,
                sessionKey: sessionKey,
                extra: extra
            ))
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    // (loaded from BuildConfig/GitHub Secrets)
    private static var apiKey = ""   // API_KEY
    private static var secret = ""   // SECRET

    static func initialize(apiKey: String, secret: String) {
        self.apiKey = apiKey
        self.secret = secret
    }

    static func isInitialized() -> Bool { !apiKey.isEmpty && !secret.isEmpty }

    static let defaultScrobbleDelayPercent: Float = 0.5   // DEFAULT_SCROBBLE_DELAY_PERCENT
    static let defaultScrobbleMinSongDuration = 30        // DEFAULT_SCROBBLE_MIN_SONG_DURATION
    static let defaultScrobbleDelaySeconds = 180          // DEFAULT_SCROBBLE_DELAY_SECONDS
}
