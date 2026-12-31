import Foundation
import CryptoKit

// Line-by-line port (Batch 2A) of:
//   innertube/InnerTube.kt              (807 lines)
//   innertube/PlaybackAuthState.kt      (102 lines)
//   innertube/utils/Utils.kt            (167 lines)
//   innertube/utils/PoTokenGenerator.kt (110 lines)
//   innertube/proxy/ProxyConfig.kt      (12 lines)
//   innertube/proxy/RotatingProxyClient.kt   (73 lines)
//   innertube/proxy/RotatingProxySelector.kt (78 lines)
// Types are OT-prefixed to avoid colliding with the existing InnerTube struct
// in Networking/InnerTube.swift. Client/context/body models come from
// InnerTubeModels/ModelsA.swift + ModelsB.swift (OTYouTubeClient, OTContext,
// OT*Body, OTAction, OTMediaInfo).
//
// iOS platform notes (captioned, not silently dropped):
// - Ktor/OkHttp -> URLSession. OkHttp Dns override has no URLSession
//   equivalent (custom DNS-over-HTTPS cannot be injected); `dns` is stored
//   for parity but not applied.
// - Proxy: URLSession connectionProxyDictionary (HTTP proxy + auth via
//   Proxy-Authorization header is not supported by URLSession for HTTP
//   proxies; credentials go in the proxy dictionary where possible).
// - PoToken BotGuard/WebView attestation cannot run on iOS; the cold-start
//   token generator below is the exact Kotlin algorithm, and manually
//   pasted tokens (PlaybackAuthState) are used as-is.

// MARK: - PlaybackAuthState.kt

struct OTPlaybackAuthState: Equatable {
    var cookie: String?
    var visitorData: String?
    var dataSyncId: String?
    var poToken: String?
    var poTokenGvs: String?
    var poTokenPlayer: String?
    var webClientPoTokenEnabled: Bool = false

    var hasLoginCookie: Bool {
        guard let cookie else { return false }
        return OTInnerTubeUtils.parseCookieString(cookie)["SAPISID"] != nil
    }

    var hasPlaybackLoginContext: Bool {
        hasLoginCookie && !(dataSyncId?.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
    }

    var sessionId: String? {
        hasPlaybackLoginContext ? dataSyncId : visitorData
    }

    var fingerprint: String {
        OTInnerTubeUtils.sha1([
            cookie ?? "",
            visitorData ?? "",
            dataSyncId ?? "",
            poToken ?? "",
            poTokenGvs ?? "",
            poTokenPlayer ?? "",
            webClientPoTokenEnabled ? "true" : "false",
        ].joined(separator: "\u{0}"))
    }

    func normalized() -> OTPlaybackAuthState {
        var copy = self
        copy.cookie = Self.normalizeAuthValue(cookie)
        copy.visitorData = Self.normalizeAuthValue(visitorData)
        copy.dataSyncId = Self.normalizeDataSyncId(dataSyncId)
        copy.poToken = Self.normalizeAuthValue(poToken)
        copy.poTokenGvs = Self.normalizeAuthValue(poTokenGvs)
        copy.poTokenPlayer = Self.normalizeAuthValue(poTokenPlayer)
        return copy
    }

    func resolvePlayerPoToken(client: OTYouTubeClient,
                              explicitPoToken: String? = nil) -> String? {
        if let explicit = Self.normalizeAuthValue(explicitPoToken) { return explicit }
        if !webClientPoTokenEnabled { return nil }
        if !Self.needsServiceIntegrity(client) { return nil }
        return poTokenPlayer ?? poToken
    }

    func resolveGvsPoToken(client: OTYouTubeClient? = nil) -> String? {
        if let client, !Self.needsServiceIntegrity(client) { return nil }
        if !webClientPoTokenEnabled { return nil }
        return poTokenGvs ?? poToken
    }

    static let EMPTY = OTPlaybackAuthState()

    static func needsServiceIntegrity(_ client: OTYouTubeClient) -> Bool {
        switch client.clientName.uppercased() {
        case "WEB", "WEB_REMIX", "WEB_CREATOR", "MWEB",
             "WEB_EMBEDDED_PLAYER", "TVHTML5",
             "TVHTML5_SIMPLY_EMBEDDED_PLAYER", "TVHTML5_SIMPLY":
            return true
        default:
            return false
        }
    }

    private static func normalizeAuthValue(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty, trimmed.lowercased() != "null" else { return nil }
        return trimmed
    }

    private static func normalizeDataSyncId(_ value: String?) -> String? {
        guard let normalized = normalizeAuthValue(value) else { return nil }
        if !normalized.contains("||") { return normalized }
        if normalized.hasSuffix("||") {
            return String(normalized.dropLast(2))
        }
        return normalized.components(separatedBy: "||").dropFirst().joined(separator: "||")
    }
}

// MARK: - proxy/ProxyConfig.kt

struct OTProxyConfig: Equatable, Hashable {
    var host: String
    var port: Int
}

// MARK: - proxy/RotatingProxySelector.kt

/// Round-robin proxy pool with 60s cooldown on connect failure.
/// (Java ProxySelector -> manual selection for URLSession configs.)
final class OTRotatingProxySelector {
    private struct Pool {
        var proxies: [OTProxyConfig] = []
        var deadUntil: [Int64] = []
    }

    private let lock = NSLock()
    private var pool = Pool()
    private var index = 0
    private static let cooldownMs: Int64 = 60_000

    func loadProxies(_ configs: [OTProxyConfig]) {
        lock.lock(); defer { lock.unlock() }
        pool = Pool(proxies: configs,
                    deadUntil: [Int64](repeating: 0, count: configs.count))
        index = 0
    }

    func activeCount() -> Int {
        lock.lock(); defer { lock.unlock() }
        let now = Self.nowMs()
        return pool.deadUntil.filter { $0 <= now }.count
    }

    func rotate() {
        lock.lock(); defer { lock.unlock() }
        if !pool.proxies.isEmpty { index += 1 }
    }

    /// Kotlin select(): next live proxy in rotation, else the start proxy,
    /// else NO_PROXY (nil here).
    func select() -> OTProxyConfig? {
        lock.lock(); defer { lock.unlock() }
        guard !pool.proxies.isEmpty else { return nil }
        let now = Self.nowMs()
        let start = ((index % pool.proxies.count) + pool.proxies.count) % pool.proxies.count
        index += 1
        for offset in 0..<pool.proxies.count {
            let i = (start + offset) % pool.proxies.count
            if pool.deadUntil[i] <= now { return pool.proxies[i] }
        }
        return pool.proxies[start]
    }

    /// Kotlin connectFailed(): mark matching proxy dead for COOLDOWN_MS.
    func connectFailed(_ config: OTProxyConfig) {
        lock.lock(); defer { lock.unlock() }
        for i in pool.proxies.indices where pool.proxies[i] == config {
            pool.deadUntil[i] = Self.nowMs() + Self.cooldownMs
            return
        }
    }

    private static func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }
}

// MARK: - proxy/RotatingProxyClient.kt

final class OTRotatingProxyClient {
    private let selector = OTRotatingProxySelector()

    func proxySelector() -> OTRotatingProxySelector { selector }
    func activeCount() -> Int { selector.activeCount() }
    func rotate() { selector.rotate() }
    func loadProxies(_ configs: [OTProxyConfig]) { selector.loadProxies(configs) }

    /// Kotlin get(url): GET through the rotating proxy, 10s connect / 15s read,
    /// retryOnConnectionFailure = false.
    func get(_ url: String) async throws -> String {
        guard let target = URL(string: url) else { throw URLError(.badURL) }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 25
        if let proxy = selector.select() {
            config.connectionProxyDictionary = [
                kCFNetworkProxiesHTTPEnable as String: true,
                kCFNetworkProxiesHTTPProxy as String: proxy.host,
                kCFNetworkProxiesHTTPPort as String: proxy.port,
                kCFNetworkProxiesHTTPSEnable as String: true,
                kCFNetworkProxiesHTTPSProxy as String: proxy.host,
                kCFNetworkProxiesHTTPSPort as String: proxy.port,
            ]
            do {
                let (data, _) = try await URLSession(configuration: config).data(from: target)
                return String(data: data, encoding: .utf8) ?? ""
            } catch {
                selector.connectFailed(proxy)
                throw error
            }
        }
        let (data, _) = try await URLSession(configuration: config).data(from: target)
        return String(data: data, encoding: .utf8) ?? ""
    }

    func fetchAndLoad() async {
        let configs = await fetchProxyConfigs()
        selector.loadProxies(configs)
    }

    private func fetchProxyConfigs() async -> [OTProxyConfig] {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 35
        guard let url = URL(string:
                "https://raw.githubusercontent.com/TheSpeedX/PROXY-List/master/http.txt"),
              let (data, response) = try? await URLSession(configuration: config).data(from: url),
              let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let text = String(data: data, encoding: .utf8)
        else { return [] }
        return Array(text.split(separator: "\n")
            .compactMap { Self.parseProxyLine(String($0)) }
            .prefix(100))
    }

    static func parseProxyLine(_ line: String) -> OTProxyConfig? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let colonIdx = trimmed.lastIndex(of: ":") else { return nil }
        let host = String(trimmed[..<colonIdx])
        guard let port = Int(trimmed[trimmed.index(after: colonIdx)...]),
              (1...65535).contains(port), !host.isEmpty else { return nil }
        return OTProxyConfig(host: host, port: port)
    }
}

// MARK: - utils/PoTokenGenerator.kt

enum OTPoTokenGenerator {
    private static let tokenVersion: UInt8 = 0x22
    private static let magicHeader: UInt8 = 0x0A
    private static let innerTag: UInt8 = 0x38
    private static let timestampTag: UInt8 = 0x02

    static func generateColdStartToken(identifier: String,
                                       clientState: String = "") -> String {
        let timestamp = Int64(Date().timeIntervalSince1970 * 1000)
        let identifierBytes = [UInt8](identifier.utf8)
        let stateBytes = [UInt8](clientState.utf8)

        var keyBytes = [UInt8](repeating: 0, count: 16)
        for i in keyBytes.indices { keyBytes[i] = UInt8.random(in: .min ... .max) }

        let encryptedId = xorEncrypt(identifierBytes, keyBytes)

        let timestampBytes = encodeLong(timestamp)
        var innerPayload: [UInt8] = []
        innerPayload.append(innerTag)
        appendVarInt(stateBytes.count, to: &innerPayload)
        innerPayload.append(contentsOf: stateBytes)
        innerPayload.append(timestampTag)
        appendVarInt(timestampBytes.count, to: &innerPayload)
        innerPayload.append(contentsOf: timestampBytes)

        var tokenPayload: [UInt8] = []
        tokenPayload.append(magicHeader)
        appendVarInt(keyBytes.count, to: &tokenPayload)
        tokenPayload.append(contentsOf: keyBytes)
        tokenPayload.append(tokenVersion)
        appendVarInt(encryptedId.count, to: &tokenPayload)
        tokenPayload.append(contentsOf: encryptedId)
        tokenPayload.append(contentsOf: innerPayload)

        // Base64.UrlSafe, padding trimmed (Kotlin trimEnd('='))
        return Data(tokenPayload).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func generateSessionToken(identifier: String) -> String {
        generateColdStartToken(identifier: identifier, clientState: "session")
    }

    static func generateContentToken(identifier: String, videoId: String) -> String {
        generateColdStartToken(identifier: identifier, clientState: videoId)
    }

    private static func xorEncrypt(_ data: [UInt8], _ key: [UInt8]) -> [UInt8] {
        data.enumerated().map { i, byte in byte ^ key[i % key.count] }
    }

    private static func encodeLong(_ value: Int64) -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: 8)
        var v = UInt64(bitPattern: value)
        for i in 0..<8 {
            buf[i] = UInt8(v & 0xFF)
            v >>= 8
        }
        var len = 8
        while len > 1 && buf[len - 1] == 0 { len -= 1 }
        return Array(buf.prefix(len))
    }

    private static func appendVarInt(_ value: Int, to list: inout [UInt8]) {
        var v = value
        while v >= 0x80 {
            list.append(UInt8((v | 0x80) & 0xFF))
            v >>= 7
        }
        list.append(UInt8(v & 0xFF))
    }
}

// MARK: - utils/Utils.kt

enum OTInnerTubeUtils {
    static func toHex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func sha1(_ string: String) -> String {
        toHex([UInt8](Insecure.SHA1.hash(data: Data(string.utf8))))
    }

    static func parseCookieString(_ cookie: String) -> [String: String] {
        var result: [String: String] = [:]
        for part in cookie.split(separator: ";") {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            guard let splitIndex = trimmed.firstIndex(of: "=") else { continue }
            let key = String(trimmed[..<splitIndex])
                .trimmingCharacters(in: .whitespaces)
            if key.isEmpty { continue }
            result[key] = String(trimmed[trimmed.index(after: splitIndex)...])
                .trimmingCharacters(in: .whitespaces)
        }
        return result
    }

    /// String.parseTime(): "3:45" / "1:02:03" -> seconds, tolerant of
    /// full-width separators and format characters, like Kotlin.
    static func parseTime(_ string: String) -> Int? {
        var normalized = ""
        for char in string {
            if let digit = char.wholeNumberValue, char.isNumber {
                normalized.append(String(digit))
            } else if isDurationSeparator(char) {
                normalized.append(":")
            } else if isIgnorableDurationChar(char) {
                continue
            } else {
                return nil
            }
        }
        let parts = normalized.split(separator: ":", omittingEmptySubsequences: false)
            .map(String.init)
        if parts.contains(where: { $0.isEmpty || $0.count > 3 }) { return nil }
        if !(2...3).contains(parts.count) { return nil }
        if parts.dropFirst().contains(where: { !(1...2).contains($0.count) }) { return nil }
        var values: [Int] = []
        for part in parts {
            guard let value = Int(part) else { return nil }
            values.append(value)
        }
        if values.dropFirst().contains(where: { !(0...59).contains($0) }) { return nil }
        switch values.count {
        case 2: return values[0] * 60 + values[1]
        case 3: return values[0] * 3600 + values[1] * 60 + values[2]
        default: return nil
        }
    }

    private static func isDurationSeparator(_ char: Character) -> Bool {
        [":", ".", ",", "：", "．", "﹕", "꞉", "∶", "٫"].contains(char)
    }

    private static func isIgnorableDurationChar(_ char: Character) -> Bool {
        char.isWhitespace
            || char.unicodeScalars.allSatisfy {
                $0.properties.generalCategory == .format
            }
    }

    static func isPrivateId(_ browseId: String) -> Bool {
        browseId.contains("privately")
    }

    static func normalizedContinuation(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        return value
    }

    // completePlaylistPage / completed() — continuation paging with the same
    // guards as Kotlin: max 50 requests, stop on repeated continuation,
    // stop after 2 consecutive empty pages.
    static func completePlaylistPage<Song>(
        songs initialSongs: [Song],
        songsContinuation: String?,
        continuation initialContinuation: String?,
        fetchContinuationPage: (String) async -> (songs: [Song], continuation: String?)?
    ) async -> [Song] {
        var songs = initialSongs
        var continuation = normalizedContinuation(songsContinuation)
            ?? normalizedContinuation(initialContinuation)
        var seenContinuations = Set<String>()
        var requestCount = 0
        let maxRequests = 50
        var consecutiveEmptyResponses = 0

        while let current = continuation, requestCount < maxRequests {
            if seenContinuations.contains(current) { break }
            seenContinuations.insert(current)
            requestCount += 1

            guard let page = await fetchContinuationPage(current) else { break }
            if page.songs.isEmpty {
                consecutiveEmptyResponses += 1
                if consecutiveEmptyResponses >= 2 { break }
            } else {
                consecutiveEmptyResponses = 0
                songs.append(contentsOf: page.songs)
            }
            continuation = normalizedContinuation(page.continuation)
        }
        return songs
    }

    /// LibraryPage.completed() equivalent (items variant).
    static func completeLibraryPage<Item>(
        items initialItems: [Item],
        continuation initialContinuation: String?,
        fetchContinuationPage: (String) async -> (items: [Item], continuation: String?)?
    ) async -> [Item] {
        var items = initialItems
        var continuation = initialContinuation
        var seenContinuations = Set<String>()
        var requestCount = 0
        let maxRequests = 50
        var consecutiveEmptyResponses = 0

        while let current = continuation, requestCount < maxRequests {
            if seenContinuations.contains(current) { break }
            seenContinuations.insert(current)
            requestCount += 1

            guard let page = await fetchContinuationPage(current) else { break }
            if page.items.isEmpty {
                consecutiveEmptyResponses += 1
                if consecutiveEmptyResponses >= 2 { break }
            } else {
                consecutiveEmptyResponses = 0
                items.append(contentsOf: page.items)
            }
            continuation = page.continuation
        }
        return items
    }
}

// MARK: - InnerTube.kt

struct OTInnerTubeHTTPError: LocalizedError {
    var statusCode: Int
    var url: String
    var body: String
    var errorDescription: String? {
        "HTTP \(statusCode) for \(url): \(body.prefix(300))"
    }
}

/// Provide access to InnerTube endpoints.
/// For making HTTP requests, not parsing response. (InnerTube.kt doc)
final class OTInnerTubeCore {
    private var session: URLSession

    var locale = OTYouTubeLocale(
        gl: Locale.current.region?.identifier ?? "US",
        hl: Locale.current.identifier.replacingOccurrences(of: "_", with: "-"))
    private let queueLocale = OTYouTubeLocale(gl: "US", hl: "en")

    private let lock = NSLock()
    private var _authState = OTPlaybackAuthState.EMPTY

    var visitorData: String? {
        get { lock.lock(); defer { lock.unlock() }; return _authState.visitorData }
        set {
            lock.lock(); defer { lock.unlock() }
            _authState.visitorData = newValue
            _authState = _authState.normalized()
        }
    }
    var dataSyncId: String? {
        get { lock.lock(); defer { lock.unlock() }; return _authState.dataSyncId }
        set {
            lock.lock(); defer { lock.unlock() }
            _authState.dataSyncId = newValue
            _authState = _authState.normalized()
        }
    }
    var poToken: String? {
        get { lock.lock(); defer { lock.unlock() }; return _authState.poToken }
        set {
            lock.lock(); defer { lock.unlock() }
            _authState.poToken = newValue
            _authState = _authState.normalized()
        }
    }
    var cookie: String? {
        get { lock.lock(); defer { lock.unlock() }; return _authState.cookie }
        set {
            lock.lock(); defer { lock.unlock() }
            _authState.cookie = newValue
            _authState = _authState.normalized()
        }
    }

    var proxy: OTProxyConfig? {
        didSet { recreateSession() }
    }
    var proxyUsername: String? {
        didSet { recreateSession() }
    }
    var proxyPassword: String? {
        didSet { recreateSession() }
    }
    var proxySelector: OTRotatingProxySelector? {
        didSet { recreateSession() }
    }
    /// OkHttp Dns — stored for parity; URLSession cannot inject custom DNS.
    var dnsDescription: String = "SYSTEM" {
        didSet { recreateSession() }
    }

    var useLoginForBrowse: Bool = false

    init() {
        session = Self.makeSession(proxy: nil, username: nil, password: nil,
                                   selector: nil)
    }

    func currentAuthState() -> OTPlaybackAuthState {
        lock.lock(); defer { lock.unlock() }
        return _authState
    }

    func applyAuthState(_ value: OTPlaybackAuthState) {
        lock.lock(); defer { lock.unlock() }
        _authState = value.normalized()
    }

    private func recreateSession() {
        session.invalidateAndCancel()
        session = Self.makeSession(proxy: proxy, username: proxyUsername,
                                   password: proxyPassword, selector: proxySelector)
    }

    /// createClient(): expectSuccess, JSON (ignoreUnknownKeys, explicitNulls
    /// false, encodeDefaults), gzip/deflate, timeouts 15s/10s/15s,
    /// base URL = API_URL_YOUTUBE_MUSIC.
    private static func makeSession(proxy: OTProxyConfig?, username: String?,
                                    password: String?,
                                    selector: OTRotatingProxySelector?) -> URLSession {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 25
        config.httpAdditionalHeaders = ["Accept-Encoding": "gzip, deflate"]
        let effectiveProxy = selector?.select() ?? proxy
        if let effectiveProxy {
            var dict: [String: Any] = [
                kCFNetworkProxiesHTTPEnable as String: true,
                kCFNetworkProxiesHTTPProxy as String: effectiveProxy.host,
                kCFNetworkProxiesHTTPPort as String: effectiveProxy.port,
                kCFNetworkProxiesHTTPSEnable as String: true,
                kCFNetworkProxiesHTTPSProxy as String: effectiveProxy.host,
                kCFNetworkProxiesHTTPSPort as String: effectiveProxy.port,
            ]
            if let username, !username.isEmpty,
               let password, !password.isEmpty {
                dict[kCFProxyUsernameKey as String] = username
                dict[kCFProxyPasswordKey as String] = password
            }
            config.connectionProxyDictionary = dict
        }
        return URLSession(configuration: config)
    }

    // MARK: ytClient headers

    private func applyYtClientHeaders(to request: inout URLRequest,
                                      client: OTYouTubeClient,
                                      setLogin: Bool = false,
                                      authState: OTPlaybackAuthState) {
        let requestOrigin = client.requestOrigin()
        let requestReferer = client.requestReferer()
        let cookieMap = authState.cookie.map(OTInnerTubeUtils.parseCookieString) ?? [:]
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "X-Goog-Api-Format-Version")
        request.setValue(client.clientId, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(client.clientVersion, forHTTPHeaderField: "X-YouTube-Client-Version")
        request.setValue(requestOrigin, forHTTPHeaderField: "X-Origin")
        request.setValue(requestReferer, forHTTPHeaderField: "Referer")
        if let visitorData = authState.visitorData {
            request.setValue(visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }
        if setLogin && client.loginSupported, let cookie = authState.cookie {
            request.setValue(cookie, forHTTPHeaderField: "cookie")
            if let sapisid = cookieMap["SAPISID"] {
                let currentTime = Int64(Date().timeIntervalSince1970)
                let sapisidHash = OTInnerTubeUtils.sha1(
                    "\(currentTime) \(sapisid) \(requestOrigin)")
                request.setValue("SAPISIDHASH \(currentTime)_\(sapisidHash)",
                                 forHTTPHeaderField: "Authorization")
            }
        }
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
    }

    // MARK: withRetry

    /// Simple retry wrapper for transient IO errors (socket aborts, timeouts).
    /// Retries up to maxAttempts times with exponential backoff. (InnerTube.kt)
    private func withRetry<T>(maxAttempts: Int = 3,
                              initialDelayMs: UInt64 = 500,
                              factor: Double = 2.0,
                              block: () async throws -> T) async throws -> T {
        var currentDelay = initialDelayMs
        var attempt = 0
        while true {
            do {
                return try await block()
            } catch let error as URLError {
                attempt += 1
                if attempt >= maxAttempts { throw error }
                try await Task.sleep(nanoseconds: currentDelay * 1_000_000)
                currentDelay = UInt64(Double(currentDelay) * factor)
            }
        }
    }

    // MARK: Request plumbing

    private func post<Body: Encodable>(endpoint: String,
                                       client: OTYouTubeClient,
                                       setLogin: Bool,
                                       authState: OTPlaybackAuthState,
                                       body: Body,
                                       query: [(String, String?)] = []) async throws -> Data {
        var components = URLComponents(
            string: OTYouTubeClient.API_URL_YOUTUBE_MUSIC + endpoint)!
        var items = [URLQueryItem(name: "prettyPrint", value: "false")]
        for (name, value) in query {
            if let value { items.append(URLQueryItem(name: name, value: value)) }
        }
        components.queryItems = items
        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        applyYtClientHeaders(to: &request, client: client,
                             setLogin: setLogin, authState: authState)
        let encoder = JSONEncoder()
        request.httpBody = try encoder.encode(body)
        return try await execute(request)
    }

    private func get(urlString: String,
                     client: OTYouTubeClient?,
                     setLogin: Bool,
                     authState: OTPlaybackAuthState,
                     query: [(String, String?)] = []) async throws -> Data {
        var components = URLComponents(string: urlString)!
        var items = components.queryItems ?? []
        if client != nil {
            items.append(URLQueryItem(name: "prettyPrint", value: "false"))
        }
        for (name, value) in query {
            if let value { items.append(URLQueryItem(name: name, value: value)) }
        }
        components.queryItems = items.isEmpty ? nil : items
        var request = URLRequest(url: components.url!)
        if let client {
            applyYtClientHeaders(to: &request, client: client,
                                 setLogin: setLogin, authState: authState)
        } else {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return try await execute(request)
    }

    /// expectSuccess = true: non-2xx throws (ClientRequestException analog).
    private func execute(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse,
           !(200...299).contains(http.statusCode) {
            throw OTInnerTubeHTTPError(
                statusCode: http.statusCode,
                url: request.url?.absoluteString ?? "",
                body: String(data: data, encoding: .utf8) ?? "")
        }
        return data
    }

    // MARK: Endpoints (same order as InnerTube.kt)

    func search(client: OTYouTubeClient,
                query: String? = nil,
                params: String? = nil,
                continuation: String? = nil) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "search", client: client, setLogin: useLoginForBrowse,
                authState: currentAuthState(),
                body: OTSearchBody(
                    context: client.toContext(
                        locale: locale, visitorData: visitorData,
                        dataSyncId: useLoginForBrowse ? dataSyncId : nil),
                    query: query, params: params),
                query: [("continuation", continuation), ("ctoken", continuation)])
        }
    }

    func player(client: OTYouTubeClient,
                videoId: String,
                playlistId: String?,
                signatureTimestamp: Int?,
                poToken: String? = nil,
                setLogin: Bool = true,
                authState: OTPlaybackAuthState? = nil) async throws -> Data {
        let authState = authState ?? currentAuthState()
        return try await withRetry {
            let includeDataSyncId = setLogin && client.loginSupported
                && !(authState.dataSyncId?.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
            do {
                return try await executePlayerRequest(
                    client: client, videoId: videoId, playlistId: playlistId,
                    signatureTimestamp: signatureTimestamp, poToken: poToken,
                    setLogin: setLogin, authState: authState,
                    includeDataSyncId: includeDataSyncId)
            } catch {
                if !shouldRetryPlayerRequestWithoutDataSyncId(
                    error, includeDataSyncId: includeDataSyncId) {
                    throw error
                }
                return try await executePlayerRequest(
                    client: client, videoId: videoId, playlistId: playlistId,
                    signatureTimestamp: signatureTimestamp, poToken: poToken,
                    setLogin: setLogin, authState: authState,
                    includeDataSyncId: false)
            }
        }
    }

    private func executePlayerRequest(client: OTYouTubeClient,
                                      videoId: String,
                                      playlistId: String?,
                                      signatureTimestamp: Int?,
                                      poToken: String?,
                                      setLogin: Bool,
                                      authState: OTPlaybackAuthState,
                                      includeDataSyncId: Bool) async throws -> Data {
        var context = client.toContext(
            locale: locale,
            visitorData: authState.visitorData,
            dataSyncId: includeDataSyncId ? authState.dataSyncId : nil)
        if client.isEmbedded {
            context.thirdParty = OTContext.ThirdParty(
                embedUrl: "https://www.youtube.com/watch?v=\(videoId)")
        }
        return try await post(
            endpoint: "player", client: client, setLogin: setLogin,
            authState: authState,
            body: OTPlayerBody(
                context: context,
                videoId: videoId,
                playlistId: playlistId,
                playbackContext: (client.useSignatureTimestamp && signatureTimestamp != nil)
                    ? OTPlayerBody.PlaybackContext(
                        contentPlaybackContext: .init(
                            signatureTimestamp: signatureTimestamp!))
                    : nil,
                serviceIntegrityDimensions: poToken.map {
                    OTPlayerBody.ServiceIntegrityDimensions(poToken: $0)
                }))
    }

    private func shouldRetryPlayerRequestWithoutDataSyncId(
        _ failure: Error, includeDataSyncId: Bool) -> Bool {
        if !includeDataSyncId { return false }
        guard let clientError = failure as? OTInnerTubeHTTPError else { return false }
        if clientError.statusCode != 400 { return false }
        let message = clientError.errorDescription ?? ""
        if !message.lowercased().contains("/youtubei/v1/player") { return false }
        return message.lowercased().contains("invalid_argument")
            || message.lowercased().contains("invalid argument")
    }

    func registerPlayback(url: String,
                          cpn: String,
                          playlistId: String?,
                          poToken: String? = nil,
                          client: OTYouTubeClient = .WEB_REMIX,
                          authState: OTPlaybackAuthState? = nil) async throws -> Data {
        let authState = authState ?? currentAuthState()
        return try await withRetry {
            var query: [(String, String?)] = [
                ("ver", "2"), ("c", client.clientName), ("cpn", cpn),
            ]
            if let poToken, !poToken.trimmingCharacters(in: .whitespaces).isEmpty {
                query.append(("pot", poToken))
            }
            if let playlistId {
                query.append(("list", playlistId))
                query.append(("referrer",
                              "https://music.youtube.com/playlist?list=\(playlistId)"))
            }
            return try await get(urlString: url, client: client, setLogin: true,
                                 authState: authState, query: query)
        }
    }

    func browse(client: OTYouTubeClient,
                browseId: String? = nil,
                params: String? = nil,
                continuation: String? = nil,
                setLogin: Bool = false) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "browse", client: client,
                setLogin: setLogin || useLoginForBrowse,
                authState: currentAuthState(),
                body: OTBrowseBody(
                    context: client.toContext(
                        locale: locale, visitorData: visitorData,
                        dataSyncId: (setLogin || useLoginForBrowse) ? dataSyncId : nil),
                    browseId: browseId, params: params, continuation: continuation))
        }
    }

    func next(client: OTYouTubeClient,
              videoId: String?,
              playlistId: String?,
              playlistSetVideoId: String?,
              index: Int?,
              params: String?,
              continuation: String? = nil) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "next", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTNextBody(
                    context: client.toContext(locale: queueLocale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId),
                    videoId: videoId, playlistId: playlistId,
                    playlistSetVideoId: playlistSetVideoId, index: index,
                    params: params, continuation: continuation))
        }
    }

    func getSearchSuggestions(client: OTYouTubeClient,
                              input: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "music/get_search_suggestions", client: client,
                setLogin: false, authState: currentAuthState(),
                body: OTGetSearchSuggestionsBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: nil),
                    input: input))
        }
    }

    func getQueue(client: OTYouTubeClient,
                  videoIds: [String]?,
                  playlistId: String?) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "music/get_queue", client: client, setLogin: false,
                authState: currentAuthState(),
                body: OTGetQueueBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: nil),
                    videoIds: videoIds, playlistId: playlistId))
        }
    }

    /// Kotlin sends the WEB API key as `?key=`; fill `transcriptApiKey`
    /// from the Android source value to enable (not copied here).
    var transcriptApiKey: String = ""

    func getTranscript(client: OTYouTubeClient,
                       videoId: String) async throws -> Data {
        try await withRetry {
            // params = Base64("\n" + 11.toChar() + videoId)
            let raw = Data([0x0A, 11] + [UInt8](videoId.utf8))
            let body = OTGetTranscriptBody(
                context: client.toContext(locale: locale, visitorData: nil,
                                          dataSyncId: nil),
                params: raw.base64EncodedString())
            var components = URLComponents(
                string: "https://music.youtube.com/youtubei/v1/get_transcript")!
            if !transcriptApiKey.isEmpty {
                components.queryItems = [URLQueryItem(name: "key", value: transcriptApiKey)]
            }
            var request = URLRequest(url: components.url!)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
            return try await execute(request)
        }
    }

    func getSwJsData() async throws -> Data {
        try await withRetry {
            try await get(urlString: "https://music.youtube.com/sw.js_data",
                          client: nil, setLogin: false,
                          authState: currentAuthState())
        }
    }

    func accountMenu(client: OTYouTubeClient) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "account/account_menu", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTAccountMenuBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId)))
        }
    }

    func likeVideo(client: OTYouTubeClient, videoId: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "like/like", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTLikeBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId),
                    target: .video(.init(videoId: videoId))))
        }
    }

    func unlikeVideo(client: OTYouTubeClient, videoId: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "like/removelike", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTLikeBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId),
                    target: .video(.init(videoId: videoId))))
        }
    }

    func subscribeChannel(client: OTYouTubeClient,
                          channelId: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "subscription/subscribe", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTSubscribeBody(
                    channelIds: [channelId],
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId)))
        }
    }

    func unsubscribeChannel(client: OTYouTubeClient,
                            channelId: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "subscription/unsubscribe", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTSubscribeBody(
                    channelIds: [channelId],
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId)))
        }
    }

    func likePlaylist(client: OTYouTubeClient,
                      playlistId: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "like/like", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTLikeBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId),
                    target: .playlist(.init(playlistId: playlistId))))
        }
    }

    func unlikePlaylist(client: OTYouTubeClient,
                        playlistId: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "like/removelike", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTLikeBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId),
                    target: .playlist(.init(playlistId: playlistId))))
        }
    }

    func addToPlaylist(client: OTYouTubeClient,
                       playlistId: String,
                       videoId: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "browse/edit_playlist", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTEditPlaylistBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId),
                    playlistId: Self.removeVLPrefix(playlistId),
                    actions: [.addVideo(.init(addedVideoId: videoId))]))
        }
    }

    func addPlaylistToPlaylist(client: OTYouTubeClient,
                               playlistId: String,
                               addPlaylistId: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "browse/edit_playlist", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTEditPlaylistBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId),
                    playlistId: Self.removeVLPrefix(playlistId),
                    actions: [.addPlaylist(.init(addedFullListId: addPlaylistId))]))
        }
    }

    func removeFromPlaylist(client: OTYouTubeClient,
                            playlistId: String,
                            videoId: String,
                            setVideoId: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "browse/edit_playlist", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTEditPlaylistBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId),
                    playlistId: Self.removeVLPrefix(playlistId),
                    actions: [.removeVideo(.init(setVideoId: setVideoId,
                                                 removedVideoId: videoId))]))
        }
    }

    func moveSongPlaylist(client: OTYouTubeClient,
                          playlistId: String,
                          setVideoId: String,
                          successorSetVideoId: String?) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "browse/edit_playlist", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTEditPlaylistBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId),
                    playlistId: playlistId,
                    actions: [.moveVideo(.init(
                        setVideoId: setVideoId,
                        movedSetVideoIdSuccessor: successorSetVideoId))]))
        }
    }

    func createPlaylist(client: OTYouTubeClient,
                        title: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "playlist/create", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTCreatePlaylistBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId),
                    title: title))
        }
    }

    func renamePlaylist(client: OTYouTubeClient,
                        playlistId: String,
                        name: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "browse/edit_playlist", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTEditPlaylistBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId),
                    playlistId: playlistId,
                    actions: [.renamePlaylist(.init(playlistName: name))]))
        }
    }

    func deletePlaylist(client: OTYouTubeClient,
                        playlistId: String) async throws -> Data {
        try await withRetry {
            try await post(
                endpoint: "playlist/delete", client: client, setLogin: true,
                authState: currentAuthState(),
                body: OTPlaylistDeleteBody(
                    context: client.toContext(locale: locale,
                                              visitorData: visitorData,
                                              dataSyncId: dataSyncId),
                    playlistId: playlistId))
        }
    }

    private func returnYouTubeDislike(videoId: String) async throws -> Data {
        try await withRetry {
            try await get(
                urlString: "https://returnyoutubedislikeapi.com/Votes?videoId=\(videoId)",
                client: nil, setLogin: false, authState: currentAuthState())
        }
    }

    func getMediaInfo(videoId: String) async throws -> OTMediaInfo {
        let data = try await next(client: .WEB, videoId: videoId, playlistId: nil,
                                  playlistSetVideoId: nil, index: nil,
                                  params: nil, continuation: nil)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let contents = JSONWalk.collect(json, key: "content")
        _ = contents
        let secondary = JSONWalk.first(json, key: "videoSecondaryInfoRenderer")
        let primary = JSONWalk.first(json, key: "videoPrimaryInfoRenderer")
        let owner = JSONWalk.dict(secondary?["owner"])
            .flatMap { JSONWalk.dict($0["videoOwnerRenderer"]) }

        let dislikeData = try await returnYouTubeDislike(videoId: videoId)
        let dislike = (try? JSONSerialization.jsonObject(with: dislikeData))
            as? [String: Any] ?? [:]

        let authorThumbnail = JSONWalk.arr(
            JSONWalk.dict(owner?["thumbnail"])?["thumbnails"])
            .compactMap { JSONWalk.dict($0) }
            .first { ($0["height"] as? Int) == 48 }
            .flatMap { JSONWalk.str($0["url"]) }?
            .replacingOccurrences(of: "s48", with: "s960")

        return OTMediaInfo(
            videoId: videoId,
            title: JSONWalk.runs(primary?["title"]).first
                .flatMap { JSONWalk.str($0["text"]) },
            author: JSONWalk.runs(owner?["title"]).first
                .flatMap { JSONWalk.str($0["text"]) },
            authorId: JSONWalk.dict(owner?["navigationEndpoint"])
                .flatMap { JSONWalk.dict($0["browseEndpoint"]) }
                .flatMap { JSONWalk.str($0["browseId"]) },
            authorThumbnail: authorThumbnail,
            description: JSONWalk.dict(secondary?["attributedDescription"])
                .flatMap { JSONWalk.str($0["content"]) },
            uploadDate: JSONWalk.dict(primary?["dateText"])
                .flatMap { JSONWalk.str($0["simpleText"]) },
            subscribers: JSONWalk.dict(owner?["subscriberCountText"])
                .flatMap { JSONWalk.str($0["simpleText"]) }?
                .split(separator: " ").first.map(String.init),
            viewCount: dislike["viewCount"] as? Int,
            like: dislike["likes"] as? Int,
            dislike: dislike["dislikes"] as? Int)
    }

    private static func removeVLPrefix(_ playlistId: String) -> String {
        playlistId.hasPrefix("VL") ? String(playlistId.dropFirst(2)) : playlistId
    }
}
