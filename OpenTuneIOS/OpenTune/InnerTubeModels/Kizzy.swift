import Foundation
import os

// ============================================================================
// LINE-BY-LINE PORT: full-src/kizzy/src (21 Kotlin files, 1,214 lines)
//   -> OpenTuneIOS/OpenTune/InnerTubeModels/Kizzy.swift
//
// Files ported (path under full-src/kizzy/src/main/kotlin/com/my/kizzy/):
//   KizzyLogger.kt                                          45 lines
//   gateway/DiscordWebSocket.kt                            287 lines
//   gateway/entities/HeartBeat.kt                           21 lines
//   gateway/entities/Identify.kt                            49 lines
//   gateway/entities/Payload.kt                             25 lines
//   gateway/entities/Ready.kt                               24 lines
//   gateway/entities/Resume.kt                              21 lines
//   gateway/entities/op/OpCode.kt                           49 lines
//   gateway/entities/op/OpCodesSerializer.kt                29 lines
//   gateway/entities/presence/Activity.kt                   44 lines
//   gateway/entities/presence/Assets.kt                     23 lines
//   gateway/entities/presence/Metadata.kt                   17 lines
//   gateway/entities/presence/Presence.kt                   23 lines
//   gateway/entities/presence/Timestamps.kt                 19 lines
//   remote/ApiResponse.kt                                   17 lines
//   remote/ApiService.kt                                    53 lines
//   repository/KizzyRepository.kt                           85 lines
//   rpc/KizzyRPC.kt                                        285 lines
//   rpc/RpcImage.kt                                         37 lines
//   rpc/UserInfo.kt                                         17 lines
//   utils/Ext.kt                                            44 lines
//                                                  TOTAL 1,214 lines
//
// Mapping rules: every type OT-prefixed; kotlinx.serialization @SerialName
// -> CodingKeys with identical wire names; Ktor WebSocket ->
// URLSessionWebSocketTask; Ktor HttpClient -> URLSession; coroutines ->
// async/await + Task; Result<T> -> Swift Result; sealed class -> enum.
// Deviations (noted inline): (1) token prefix is never logged (Kotlin
// logged token.take(8)); (2) unknown OpCode decodes to .unknown instead of
// throwing; (3) HttpCache -> URLCache via URLSessionConfiguration.
// ============================================================================

// MARK: - KizzyLogger.kt (45 lines)

/// Small logging abstraction so the kizzy module can remain platform-only
/// while the app can inject its own implementation.
protocol OTKizzyLogger {
    func info(_ message: String)
    func fine(_ message: String)
    func warning(_ message: String)
    func severe(_ message: String)
}

/// Default logger falling back to os.Logger (java.util.logging equivalent).
struct OTDefaultKizzyLogger: OTKizzyLogger {
    private let logger: Logger
    init(tag: String = "Kizzy") {
        logger = Logger(subsystem: "com.throttlekillz.opentune.pc", category: tag)
    }
    func info(_ message: String) { logger.info("\(message, privacy: .public)") }
    func fine(_ message: String) { logger.debug("\(message, privacy: .public)") }
    func warning(_ message: String) { logger.warning("\(message, privacy: .public)") }
    func severe(_ message: String) { logger.error("\(message, privacy: .public)") }
}

// MARK: - gateway/entities/op/OpCode.kt (49 lines) + OpCodesSerializer.kt (29)

/// Discord gateway opcodes; raw values identical to Kotlin OpCode.value.
/// OpCodesSerializer: encodes as primitive Int; Kotlin throws on unknown,
/// Swift decodes unknown values to .unknown (safer, noted deviation).
enum OTOpCode: Int, Codable {
    /// An event was dispatched.
    case dispatch = 0
    /// Fired periodically by the client to keep the connection alive.
    case heartbeat = 1
    /// Starts a new session during the initial handshake.
    case identify = 2
    /// Update the client's presence.
    case presenceUpdate = 3
    /// Joins/leaves or moves between voice channels.
    case voiceState = 4
    /// Resume a previous session that was disconnected.
    case resume = 6
    /// You should attempt to reconnect and resume immediately.
    case reconnect = 7
    /// Request information about offline guild members in a large guild.
    case requestGuildMembers = 8
    /// The session has been invalidated. You should reconnect and identify/resume accordingly.
    case invalidSession = 9
    /// Sent immediately after connecting, contains the heartbeat_interval to use.
    case hello = 10
    /// Sent in response to receiving a heartbeat to acknowledge that it has been received.
    case heartbeatAck = 11
    /// For future use or unknown opcodes.
    case unknown = -1

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(Int.self)
        self = OTOpCode(rawValue: value) ?? .unknown
    }
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

// MARK: - gateway/entities/Payload.kt (25 lines)

/// JsonElement equivalent for Payload.d.
enum OTJsonElement: Codable, Equatable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([OTJsonElement])
    case object([String: OTJsonElement])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let v = try? container.decode(Bool.self) { self = .bool(v) }
        else if let v = try? container.decode(Int64.self) { self = .int(v) }
        else if let v = try? container.decode(Double.self) { self = .double(v) }
        else if let v = try? container.decode(String.self) { self = .string(v) }
        else if let v = try? container.decode([OTJsonElement].self) { self = .array(v) }
        else if let v = try? container.decode([String: OTJsonElement].self) { self = .object(v) }
        else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value") }
    }
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let v): try container.encode(v)
        case .int(let v): try container.encode(v)
        case .double(let v): try container.encode(v)
        case .string(let v): try container.encode(v)
        case .array(let v): try container.encode(v)
        case .object(let v): try container.encode(v)
        }
    }

    /// decodeFromJsonElement<T> equivalent.
    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let data = try JSONEncoder().encode(self)
        return try JSONDecoder().decode(T.self, from: data)
    }
    /// encodeToJsonElement equivalent.
    static func encode<T: Encodable>(_ value: T) throws -> OTJsonElement {
        let data = try JSONEncoder().encode(value)
        return try JSONDecoder().decode(OTJsonElement.self, from: data)
    }
}

struct OTPayload: Codable {
    var t: String? = nil
    var s: Int? = nil
    var op: OTOpCode? = nil
    var d: OTJsonElement? = nil
}

// MARK: - gateway/entities/HeartBeat.kt (21 lines)

struct OTHeartbeat: Codable {
    var heartbeatInterval: Int64
    enum CodingKeys: String, CodingKey { case heartbeatInterval = "heartbeat_interval" }
}

// MARK: - gateway/entities/Identify.kt (49 lines)

struct OTIdentifyProperties: Codable {
    var browser: String
    var device: String
    var os: String
}

struct OTIdentify: Codable {
    var capabilities: Int
    var compress: Bool
    var largeThreshold: Int
    var properties: OTIdentifyProperties
    var token: String

    /// String.toIdentifyPayload() companion equivalent.
    static func identifyPayload(token: String) -> OTIdentify {
        OTIdentify(
            capabilities: 65,
            compress: false,
            largeThreshold: 100,
            properties: OTIdentifyProperties(
                browser: "Discord Client",
                device: "ktor",
                os: "Windows"
            ),
            token: token
        )
    }
}

extension String {
    /// Kotlin: fun String.toIdentifyPayload()
    func toOTIdentifyPayload() -> OTIdentify { OTIdentify.identifyPayload(token: self) }
}

// MARK: - gateway/entities/Ready.kt (24 lines)

struct OTReady: Codable {
    var resumeGatewayUrl: String? = nil
    var sessionId: String? = nil
    enum CodingKeys: String, CodingKey {
        case resumeGatewayUrl = "resume_gateway_url"
        case sessionId = "session_id"
    }
}

// MARK: - gateway/entities/Resume.kt (21 lines)

struct OTResume: Codable {
    var seq: Int
    var sessionId: String?
    var token: String
    enum CodingKeys: String, CodingKey {
        case seq
        case sessionId = "session_id"
        case token
    }
}

// MARK: - gateway/entities/presence/Timestamps.kt (19 lines)

struct OTTimestamps: Codable {
    var start: Int64? = nil
    var end: Int64? = nil
    init(start: Int64? = nil, end: Int64? = nil) {
        self.start = start
        self.end = end
    }
}

// MARK: - gateway/entities/presence/Assets.kt (23 lines)

struct OTAssets: Codable {
    var largeImage: String?
    var smallImage: String?
    var largeText: String? = nil
    var smallText: String? = nil
    enum CodingKeys: String, CodingKey {
        case largeImage = "large_image"
        case smallImage = "small_image"
        case largeText = "large_text"
        case smallText = "small_text"
    }
    // encodeDefaults=true + explicit nulls, as kotlinx.serialization.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(largeImage, forKey: .largeImage)
        try c.encode(smallImage, forKey: .smallImage)
        try c.encode(largeText, forKey: .largeText)
        try c.encode(smallText, forKey: .smallText)
    }
}

// MARK: - gateway/entities/presence/Metadata.kt (17 lines)

struct OTMetadata: Codable {
    var buttonUrls: [String?]?
    enum CodingKeys: String, CodingKey { case buttonUrls = "button_urls" }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(buttonUrls, forKey: .buttonUrls)
    }
}

// MARK: - gateway/entities/presence/Activity.kt (44 lines)

struct OTActivity: Codable {
    var name: String?
    var state: String? = nil
    var stateUrl: String? = nil
    var details: String? = nil
    var detailsUrl: String? = nil
    var type: Int? = 0
    var statusDisplayType: Int? = 0
    var timestamps: OTTimestamps? = nil
    var platform: String? = nil
    var assets: OTAssets? = nil
    var buttons: [String?]? = nil
    var metadata: OTMetadata? = nil
    var applicationId: String? = nil
    var url: String? = nil

    enum CodingKeys: String, CodingKey {
        case name, state
        case stateUrl = "state_url"
        case details
        case detailsUrl = "details_url"
        case type
        case statusDisplayType = "status_display_type"
        case timestamps, platform, assets, buttons, metadata
        case applicationId = "application_id"
        case url
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(state, forKey: .state)
        try c.encode(stateUrl, forKey: .stateUrl)
        try c.encode(details, forKey: .details)
        try c.encode(detailsUrl, forKey: .detailsUrl)
        try c.encode(type, forKey: .type)
        try c.encode(statusDisplayType, forKey: .statusDisplayType)
        try c.encode(timestamps, forKey: .timestamps)
        try c.encode(platform, forKey: .platform)
        try c.encode(assets, forKey: .assets)
        try c.encode(buttons, forKey: .buttons)
        try c.encode(metadata, forKey: .metadata)
        try c.encode(applicationId, forKey: .applicationId)
        try c.encode(url, forKey: .url)
    }
}

// MARK: - gateway/entities/presence/Presence.kt (23 lines)

struct OTPresence: Codable {
    var activities: [OTActivity?]?
    var afk: Bool? = false
    var since: Int64? = nil
    var status: String? = "online"

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(activities, forKey: .activities)
        try c.encode(afk, forKey: .afk)
        try c.encode(since, forKey: .since)
        try c.encode(status, forKey: .status)
    }
    enum CodingKeys: String, CodingKey { case activities, afk, since, status }
}

// MARK: - gateway/DiscordWebSocket.kt (287 lines)

/// Modified by Arturo254 (Kotlin). Ktor DefaultClientWebSocketSession ->
/// URLSessionWebSocketTask; CoroutineScope -> @MainActor + Task.
@MainActor
class OTKizzyDiscordWebSocket {
    private let token: String
    private let gatewayUrl = "wss://gateway.discord.gg/?v=10&encoding=json"
    private var websocket: URLSessionWebSocketTask?
    private var sequence = 0
    private var sessionId: String?
    private var heartbeatInterval: Int64 = 0
    private var resumeGatewayUrl: String?
    private var heartbeatTask: Task<Void, Never>?
    private var receiveTask: Task<Void, Never>?
    private var connected = false
    private let logger = OTDefaultKizzyLogger(tag: "Kizzy")
    // Json { ignoreUnknownKeys = true; encodeDefaults = true } -> Codable
    // ignores unknown keys by default; explicit-null encodes above.
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(token: String) {
        self.token = token
    }

    func connect() {
        receiveTask?.cancel()
        receiveTask = Task { [weak self] in
            guard let self else { return }
            do {
                self.logger.info("Gateway: Connect called")
                let urlString = self.resumeGatewayUrl ?? self.gatewayUrl
                guard let url = URL(string: urlString) else {
                    throw URLError(.badURL)
                }
                let task = URLSession.shared.webSocketTask(with: url)
                self.websocket = task
                task.resume()
                // start receiving messages
                while !Task.isCancelled {
                    let message = try await task.receive()
                    switch message {
                    case .string(let jsonString):
                        if let data = jsonString.data(using: .utf8),
                           let payload = try? self.decoder.decode(OTPayload.self, from: data) {
                            await self.onMessage(payload)
                        }
                    case .data(let data):
                        if let payload = try? self.decoder.decode(OTPayload.self, from: data) {
                            await self.onMessage(payload)
                        }
                    @unknown default:
                        break
                    }
                }
                await self.handleClose()
            } catch {
                if !Task.isCancelled {
                    self.logger.info("Gateway: \(error.localizedDescription)")
                    await self.handleClose()
                }
            }
        }
    }

    private func handleClose() async {
        heartbeatTask?.cancel()
        connected = false
        let closeCode = websocket?.closeCode.rawValue ?? 0
        let closeReason = websocket?.closeReason.flatMap { String(data: $0, encoding: .utf8) }
        logger.info("Gateway: Closed with code: \(closeCode), reason: \(closeReason ?? "nil"),  can_reconnect: \(closeCode == 4000)")
        if closeCode == 4000 {
            try? await Task.sleep(for: .milliseconds(200))
            connect()
        } else {
            close()
        }
    }

    private func onMessage(_ payload: OTPayload) async {
        logger.info("Gateway: Received op:\(String(describing: payload.op)), seq:\(String(describing: payload.s)), event :\(payload.t ?? "nil")")
        if let s = payload.s {
            sequence = s
        }
        switch payload.op {
        case .dispatch: handleDispatch(payload)
        case .heartbeat: await sendHeartBeat()
        case .reconnect: reconnectWebSocket()
        case .invalidSession: await handleInvalidSession()
        case .hello: await handleHello(payload)
        default: break
        }
    }

    /// open fun Payload.handleDispatch() — open for subclass override in
    /// Kotlin; Swift class is not final, method overridable in-module.
    func handleDispatch(_ payload: OTPayload) {
        switch payload.t ?? "null" {
        case "READY":
            guard let d = payload.d,
                  let ready = try? d.decode(OTReady.self) else { return }
            sessionId = ready.sessionId
            resumeGatewayUrl = (ready.resumeGatewayUrl ?? "") + "/?v=10&encoding=json"
            logger.info("Gateway: resume_gateway_url updated to \(resumeGatewayUrl ?? "nil")")
            logger.info("Gateway: session_id updated to \(sessionId ?? "nil")")
            connected = true
            return
        case "RESUMED":
            logger.info("Gateway: Session Resumed")
        default:
            break
        }
    }

    private func handleInvalidSession() async {
        logger.info("Gateway: Handling Invalid Session")
        logger.info("Gateway: Sending Identify after 150ms")
        try? await Task.sleep(for: .milliseconds(150))
        await sendIdentify()
    }

    private func handleHello(_ payload: OTPayload) async {
        if sequence > 0 && !(sessionId ?? "").isEmpty {
            await sendResume()
        } else {
            await sendIdentify()
        }
        if let d = payload.d, let heartbeat = try? d.decode(OTHeartbeat.self) {
            heartbeatInterval = heartbeat.heartbeatInterval
        }
        logger.info("Gateway: Setting heartbeatInterval= \(heartbeatInterval)")
        startHeartbeatJob(interval: heartbeatInterval)
    }

    private func sendHeartBeat() async {
        logger.info("Gateway: Sending \(OTOpCode.heartbeat) with seq: \(sequence)")
        // Kotlin sends d as the *string* "null" / sequence.toString()
        // (JsonElement string) — preserved literally.
        await send(op: .heartbeat, d: sequence == 0 ? "null" : String(sequence))
    }

    private func reconnectWebSocket() {
        websocket?.cancel(with: URLSessionWebSocketTask.CloseCode(rawValue: 4000) ?? .goingAway,
                          reason: "Attempting to reconnect".data(using: .utf8))
    }

    private func sendIdentify() async {
        logger.info("Gateway: Sending \(OTOpCode.identify)")
        await send(op: .identify, d: token.toOTIdentifyPayload())
    }

    private func sendResume() async {
        logger.info("Gateway: Sending \(OTOpCode.resume)")
        await send(op: .resume, d: OTResume(seq: sequence, sessionId: sessionId, token: token))
    }

    private func startHeartbeatJob(interval: Int64) {
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.sendHeartBeat()
                try? await Task.sleep(for: .milliseconds(interval))
            }
        }
    }

    private func isSocketConnectedToAccount() -> Bool {
        connected && websocket?.state == .running
    }

    func isWebSocketConnected() -> Bool {
        websocket != nil && websocket?.state == .running
    }

    func isFullyConnected() -> Bool {
        isSocketConnectedToAccount()
    }

    func waitForConnection(timeoutMs: Int64 = 15000) async -> Bool {
        let startTime = Date()
        while !isSocketConnectedToAccount() {
            if Date().timeIntervalSince(startTime) * 1000 > Double(timeoutMs) {
                logger.info("Gateway: Connection timeout after \(timeoutMs)ms")
                return false
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return true
    }

    private func send<T: Encodable>(op: OTOpCode, d: T?) async {
        guard websocket?.state == .running else { return }
        let element = d.flatMap { try? OTJsonElement.encode($0) }
        let payload = OTPayload(op: op, d: element)
        guard let data = try? encoder.encode(payload),
              let text = String(data: data, encoding: .utf8) else { return }
        try? await websocket?.send(.string(text))
    }

    func close() {
        heartbeatTask?.cancel()
        heartbeatTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        resumeGatewayUrl = nil
        sessionId = nil
        connected = false
        websocket?.cancel(with: .goingAway, reason: nil)
        websocket = nil
        logger.severe("Gateway: Connection to gateway closed")
    }

    func sendActivity(_ presence: OTPresence) async -> Bool {
        let startTime = Date()
        let timeout: TimeInterval = 15
        while !isSocketConnectedToAccount() {
            if Date().timeIntervalSince(startTime) > timeout {
                logger.info("Gateway: sendActivity timeout - not connected to account")
                return false
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        logger.info("Gateway: Sending \(OTOpCode.presenceUpdate)")
        await send(op: .presenceUpdate, d: presence)
        return true
    }
}

// MARK: - remote/ApiResponse.kt (17 lines)

struct OTApiResponse: Codable {
    var id: String
}

// MARK: - remote/ApiService.kt (53 lines)

/// Modified by Arturo254 (Kotlin). Ktor HttpClient (ContentNegotiation +
/// HttpTimeout 30s + HttpCache) -> URLSession with 30s timeouts + URLCache.
final class OTKizzyApiService {
    static let baseUrl = "https://metrolist-discord-rpc-api.fullerbread2032.workers.dev"

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 30
        config.urlCache = URLCache.shared
        config.requestCachePolicy = .useProtocolCachePolicy
        return URLSession(configuration: config)
    }()

    /// suspend fun getImage(url) = runCatching { client.get("$BASE_URL/image?url=") }
    func getImage(url: String) async -> Result<(Data, HTTPURLResponse), Error> {
        do {
            var components = URLComponents(string: "\(Self.baseUrl)/image")!
            components.queryItems = [URLQueryItem(name: "url", value: url)]
            let (data, response) = try await session.data(from: components.url!)
            guard let http = response as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            return .success((data, http))
        } catch {
            return .failure(error)
        }
    }
}

// MARK: - utils/Ext.kt (44 lines)

/// suspend fun HttpResponse.toImageAsset(): String?
func otToImageAsset(_ result: Result<(Data, HTTPURLResponse), Error>) -> String? {
    guard case .success(let (data, response)) = result,
          response.statusCode == 200 else { return nil }
    return (try? JSONDecoder().decode(OTApiResponse.self, from: data))?.id
}

extension String {
    /// fun String.toRpcImage(): RpcImage?
    func toOTRpcImage() -> OTRpcImage? {
        if trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        if hasPrefix("attachments") { return .discordImage(self) }
        if hasPrefix("mp:") { return .discordImage(String(dropFirst(3))) }
        if hasPrefix("b7.") { return .discordImage(self) }
        if hasPrefix("external/") { return .discordImage(self) }
        if lowercased().hasPrefix("http://") || lowercased().hasPrefix("https://") {
            return .externalImage(self)
        }
        return .discordImage(self)
    }
}

// MARK: - repository/KizzyRepository.kt (85 lines)

/// Modified by Arturo254 (Kotlin).
final class OTKizzyRepository {
    private let api = OTKizzyApiService()

    // Simple in-memory LRU cache for resolved image ids (max 64), as Kotlin.
    private let lock = NSLock()
    private var cacheMap: [String: String] = [:]
    private var cacheOrder: [String] = []   // access order, eldest first
    private let maxSize = 64

    private func cacheGet(_ key: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        guard let value = cacheMap[key] else { return nil }
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)
        return value
    }
    private func cachePut(_ key: String, _ value: String) {
        lock.lock(); defer { lock.unlock() }
        cacheMap[key] = value
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)
        if cacheMap.count > maxSize, let eldest = cacheOrder.first {
            cacheOrder.removeFirst()
            cacheMap.removeValue(forKey: eldest)
        }
    }
    private func cacheRemove(_ key: String) {
        lock.lock(); defer { lock.unlock() }
        cacheMap.removeValue(forKey: key)
        cacheOrder.removeAll { $0 == key }
    }

    /// Seed the in-memory cache from callers.
    func putToCache(key: String?, value: String?) {
        guard let key, !key.trimmingCharacters(in: .whitespaces).isEmpty,
              let value, !value.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        cachePut(key, value)
    }

    /// Peek the in-memory cache for a key.
    func peekCache(key: String?) -> String? {
        guard let key, !key.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return cacheGet(key)
    }

    /// Remove a mapping from in-memory cache.
    func removeCache(key: String?) {
        guard let key, !key.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        cacheRemove(key)
    }

    func getImage(url: String) async -> String? {
        if let cached = cacheGet(url) { return cached }
        let result = otToImageAsset(await api.getImage(url: url))
        if let result { cachePut(url, result) }
        return result
    }

    /// Prefetch image in background; returns resolved id or null.
    func prefetchImage(url: String) async -> String? {
        await getImage(url: url)
    }
}

// MARK: - rpc/RpcImage.kt (37 lines)

/// Modified by Arturo254 (Kotlin). Sealed class -> enum with associated values.
enum OTRpcImage {
    case discordImage(String)
    case externalImage(String)

    func resolveImage(repository: OTKizzyRepository) async -> String? {
        switch self {
        case .discordImage(let image):
            return image.hasPrefix("mp:") ? image : "mp:\(image)"
        case .externalImage(let image):
            if image.hasPrefix("mp:") || image.hasPrefix("external/") || image.hasPrefix("attachments/") {
                return image.hasPrefix("mp:") ? image : "mp:\(image)"
            }
            return await repository.getImage(url: image)
        }
    }
}

// MARK: - rpc/UserInfo.kt (17 lines)

/// Created by Zion Huang (Kotlin).
struct OTUserInfo {
    var username: String
    var name: String
}

// MARK: - rpc/KizzyRPC.kt (285 lines)

/// Modified by Arturo254 (Kotlin).
@MainActor
class OTKizzyRPC {
    private let token: String
    private let kizzyRepository = OTKizzyRepository()
    private let discordWebSocket: OTKizzyDiscordWebSocket
    private var platform: String?
    private let logTag = "RPC"
    private let logger: OTKizzyLogger

    init(token: String, injectedLogger: OTKizzyLogger? = nil) {
        self.token = token
        self.discordWebSocket = OTKizzyDiscordWebSocket(token: token)
        self.logger = injectedLogger ?? OTDefaultKizzyLogger(tag: "MainRPC")
        _ = logTag
    }

    func closeRPC() { discordWebSocket.close() }

    func isRpcRunning() -> Bool { discordWebSocket.isWebSocketConnected() }

    func stopActivity() async {
        if !isRpcRunning() {
            discordWebSocket.connect()
            let connected = await discordWebSocket.waitForConnection(timeoutMs: 10000)
            if !connected {
                logger.warning("stopActivity: connection timeout, skipping")
                return
            }
        }
        _ = await discordWebSocket.sendActivity(OTPresence(activities: []))
    }

    @discardableResult
    func setPlatform(_ platform: String? = nil) -> OTKizzyRPC {
        self.platform = platform
        return self
    }

    /// Pre-resolve an RpcImage using the internal repository.
    func preloadImage(_ image: OTRpcImage?) async -> String? {
        await image?.resolveImage(repository: kizzyRepository)
    }

    private func sanitize(_ value: String) -> String {
        value.count > 128 ? String(value.prefix(128)) : value
    }

    private func makePresence(
        name: String,
        state: String?,
        stateUrl: String? = nil,
        details: String?,
        detailsUrl: String? = nil,
        largeImage: OTRpcImage?,
        smallImage: OTRpcImage?,
        largeText: String? = nil,
        smallText: String? = nil,
        buttons: [(String, String)]? = nil,
        startTime: Int64? = nil,
        endTime: Int64? = nil,
        type: OTType = .listening,
        statusDisplayType: OTStatusDisplayType = .name,
        streamUrl: String? = nil,
        applicationId: String? = nil,
        status: String? = "online",
        since: Int64? = nil
    ) async -> OTPresence {
        let resolvedLarge = await largeImage?.resolveImage(repository: kizzyRepository)
        let resolvedSmall = await smallImage?.resolveImage(repository: kizzyRepository)
        logger.info("Resolved assets: large=\(resolvedLarge ?? "nil") small=\(resolvedSmall ?? "nil")")
        let finalApplicationId = applicationId

        return OTPresence(
            activities: [
                OTActivity(
                    name: name,
                    state: state,
                    stateUrl: stateUrl,
                    details: details,
                    detailsUrl: detailsUrl,
                    type: type.value,
                    statusDisplayType: statusDisplayType.value,
                    timestamps: OTTimestamps(start: startTime, end: endTime),
                    platform: platform.map { sanitize($0) },
                    assets: OTAssets(
                        largeImage: resolvedLarge,
                        smallImage: resolvedSmall,
                        largeText: largeText,
                        smallText: smallText
                    ),
                    buttons: buttons?.map { $0.0 },
                    metadata: OTMetadata(buttonUrls: buttons?.map { $0.1 }),
                    applicationId: finalApplicationId,
                    url: streamUrl
                )
            ],
            afk: false,
            since: since,
            status: status ?? "online"
        )
    }

    func buildActivity(
        name: String,
        state: String?,
        stateUrl: String? = nil,
        details: String?,
        detailsUrl: String? = nil,
        largeImage: OTRpcImage?,
        smallImage: OTRpcImage?,
        largeText: String? = nil,
        smallText: String? = nil,
        buttons: [(String, String)]? = nil,
        startTime: Int64? = nil,
        endTime: Int64? = nil,
        type: OTType = .listening,
        statusDisplayType: OTStatusDisplayType = .name,
        streamUrl: String? = nil,
        applicationId: String? = nil,
        status: String? = "online",
        since: Int64? = nil
    ) async throws {
        if !isRpcRunning() {
            // Kotlin logged a token prefix; never log credentials on iOS.
            logger.fine("trying to connect WebSocket")
            discordWebSocket.connect()
            let connected = await discordWebSocket.waitForConnection(timeoutMs: 15000)
            if !connected {
                logger.severe("WebSocket connection timeout")
                throw NSError(domain: "KizzyRPC", code: -1,
                              userInfo: [NSLocalizedDescriptionKey: "WebSocket connection timeout"])
            }
        }
        let success = await discordWebSocket.sendActivity(
            await makePresence(
                name: name, state: state, stateUrl: stateUrl, details: details,
                detailsUrl: detailsUrl, largeImage: largeImage, smallImage: smallImage,
                largeText: largeText, smallText: smallText, buttons: buttons,
                startTime: startTime, endTime: endTime, type: type,
                statusDisplayType: statusDisplayType, streamUrl: streamUrl,
                applicationId: applicationId, status: status, since: since
            )
        )
        if !success {
            logger.warning("sendActivity returned false - presence may not have been sent")
        }
    }

    func updateActivity(
        name: String,
        state: String?,
        stateUrl: String? = nil,
        details: String?,
        detailsUrl: String? = nil,
        largeImage: OTRpcImage?,
        smallImage: OTRpcImage?,
        largeText: String? = nil,
        smallText: String? = nil,
        buttons: [(String, String)]? = nil,
        startTime: Int64? = nil,
        endTime: Int64? = nil,
        type: OTType = .listening,
        statusDisplayType: OTStatusDisplayType = .name,
        streamUrl: String? = nil,
        applicationId: String? = nil,
        status: String? = "online",
        since: Int64? = nil
    ) async -> Bool {
        if !discordWebSocket.isFullyConnected() {
            logger.warning("updateActivity skipped - WebSocket not fully connected")
            return false
        }
        return await discordWebSocket.sendActivity(
            await makePresence(
                name: name, state: state, stateUrl: stateUrl, details: details,
                detailsUrl: detailsUrl, largeImage: largeImage, smallImage: smallImage,
                largeText: largeText, smallText: smallText, buttons: buttons,
                startTime: startTime, endTime: endTime, type: type,
                statusDisplayType: statusDisplayType, streamUrl: streamUrl,
                applicationId: applicationId, status: status, since: since
            )
        )
    }

    func refreshRPC(
        name: String,
        state: String?,
        stateUrl: String? = nil,
        details: String?,
        detailsUrl: String? = nil,
        largeImage: OTRpcImage?,
        smallImage: OTRpcImage?,
        largeText: String? = nil,
        smallText: String? = nil,
        buttons: [(String, String)]? = nil,
        startTime: Int64? = nil,
        endTime: Int64? = nil,
        type: OTType = .listening,
        statusDisplayType: OTStatusDisplayType = .name,
        streamUrl: String? = nil,
        applicationId: String? = nil,
        status: String? = "online",
        since: Int64? = nil
    ) async throws {
        if discordWebSocket.isFullyConnected() {
            let success = await updateActivity(
                name: name, state: state, stateUrl: stateUrl, details: details,
                detailsUrl: detailsUrl, largeImage: largeImage, smallImage: smallImage,
                largeText: largeText, smallText: smallText, buttons: buttons,
                startTime: startTime, endTime: endTime, type: type,
                statusDisplayType: statusDisplayType, streamUrl: streamUrl,
                applicationId: applicationId, status: status, since: since
            )
            if !success {
                logger.warning("refreshRPC: updateActivity failed, trying buildActivity")
                try await buildActivity(
                    name: name, state: state, stateUrl: stateUrl, details: details,
                    detailsUrl: detailsUrl, largeImage: largeImage, smallImage: smallImage,
                    largeText: largeText, smallText: smallText, buttons: buttons,
                    startTime: startTime, endTime: endTime, type: type,
                    statusDisplayType: statusDisplayType, streamUrl: streamUrl,
                    applicationId: applicationId, status: status, since: since
                )
            }
        } else {
            try await buildActivity(
                name: name, state: state, stateUrl: stateUrl, details: details,
                detailsUrl: detailsUrl, largeImage: largeImage, smallImage: smallImage,
                largeText: largeText, smallText: smallText, buttons: buttons,
                startTime: startTime, endTime: endTime, type: type,
                statusDisplayType: statusDisplayType, streamUrl: streamUrl,
                applicationId: applicationId, status: status, since: since
            )
        }
    }

    enum OTType {
        case playing, streaming, listening, watching, competing
        var value: Int {
            switch self {
            case .playing: return 0
            case .streaming: return 1
            case .listening: return 2
            case .watching: return 3
            case .competing: return 5
            }
        }
    }

    enum OTStatusDisplayType {
        case name, state, details
        var value: Int {
            switch self {
            case .name: return 0
            case .state: return 1
            case .details: return 2
            }
        }
    }

    /// companion object getUserInfo(token): Result<UserInfo>
    static func getUserInfo(token: String) async -> Result<OTUserInfo, Error> {
        do {
            var request = URLRequest(url: URL(string: "https://discord.com/api/v9/users/@me")!)
            request.setValue(token, forHTTPHeaderField: "Authorization")
            let (data, _) = try await URLSession.shared.data(for: request)
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
            guard let username = json["username"] as? String else {
                throw NSError(domain: "KizzyRPC", code: -2,
                              userInfo: [NSLocalizedDescriptionKey: "username missing"])
            }
            let name = (json["global_name"] as? String) ?? username
            return .success(OTUserInfo(username: username, name: name))
        } catch {
            return .failure(error)
        }
    }
}
