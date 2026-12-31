// AiTogetherSpotify.swift — Batch 4C line-by-line port (OTApp-prefixed to
// avoid collisions with earlier feature-level ports in IntegrationsFull.swift).
//
// Android sources ported (android-src/.../com/arturo254/opentune/):
//   ai/GlobalWakeWordController.kt        1468 lines
//   ai/OpenTuneAiService.kt                884 lines
//   ai/OfflineSpeechModelManager.kt        176 lines
//   ai/MiniIntentClassifier.kt             130 lines
//   ai/MicDeviceManager.kt                 105 lines
//   together/TogetherOnlineHost.kt         409 lines
//   together/TogetherClient.kt             398 lines
//   together/TogetherServer.kt             398 lines
//   together/TogetherMessages.kt           217 lines
//   together/TogetherOnlineApi.kt          192 lines
//   together/TogetherOnlineEndpoint.kt     180 lines
//   together/TogetherLink.kt               134 lines
//   together/TogetherModels.kt             103 lines
//   together/TogetherSync.kt                68 lines
//   together/TogetherClock.kt               58 lines
//   together/TogetherGuestPlaybackPlanner.kt 48 lines
//   together/TogetherJson.kt                21 lines
//   spotify/SpotifyLibraryRepository.kt    345 lines
//   spotify/SpotifyDownloadManager.kt      211 lines
//   spotify/SpotifyPlaylistQueue.kt        145 lines
//   spotify/SpotifyAccountViewModel.kt     143 lines
//   spotify/SpotifyPlaylistViewModel.kt    124 lines
//   spotify/SpotifyPlaybackResolver.kt     107 lines
//   spotify/SpotifyLibraryViewModel.kt      47 lines
//   TOTAL                                 6111 Kotlin lines
//
// iOS limits (captioned at each site): always-on background wake word is
// forbidden on iOS (foreground tap/continuous-while-open only, Speech
// framework instead of Vosk/Android SpeechRecognizer); Vosk model zips
// cannot be unzipped with Foundation alone and are not used — Apple Speech
// on-device recognition replaces them; system volume cannot be set
// programmatically (MPVolumeView slider only); Bluetooth SCO forcing has no
// iOS equivalent; LAN Together server uses NWListener+NWProtocolWebSocket
// instead of Ktor CIO; Toast -> onToast callback; ExoPlayer DownloadService
// -> DownloadManager (URLSession).

import Foundation
import Combine
import Network
import Speech
import AVFoundation
import MediaPlayer

// MARK: - together/TogetherJson.kt (21)

enum OTAppTogetherJson {
    // Json { ignoreUnknownKeys; explicitNulls=false; encodeDefaults=true;
    //        classDiscriminator="type" }
    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }
    static func decoder() -> JSONDecoder { JSONDecoder() }
    static func encode<T: Encodable>(_ value: T) -> String {
        guard let data = try? encoder().encode(value) else { return "{}" }
        return String(data: data, encoding: .utf8) ?? "{}"
    }
    // Concrete overload so call sites can use leading-dot message cases
    // (encode(.serverError(...))); T cannot be inferred from a leading dot.
    static func encode(_ message: OTAppTogetherMessage) -> String {
        guard let data = try? encoder().encode(message) else { return "{}" }
        return String(data: data, encoding: .utf8) ?? "{}"
    }
    static func decodeMessage(_ text: String) -> OTAppTogetherMessage? {
        try? decoder().decode(OTAppTogetherMessage.self, from: Data(text.utf8))
    }
}

// MARK: - together/TogetherModels.kt (103)

struct OTAppTogetherTrack: Codable, Hashable {
    var id: String
    var title: String
    var artists: [String] = []
    var durationSec: Int = -1
    var thumbnailUrl: String? = nil
    enum CodingKeys: String, CodingKey { case id, title, artists, durationSec, thumbnailUrl }
    init(id: String, title: String, artists: [String] = [], durationSec: Int = -1,
         thumbnailUrl: String? = nil) {
        self.id = id; self.title = title; self.artists = artists
        self.durationSec = durationSec; self.thumbnailUrl = thumbnailUrl
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        artists = try c.decodeIfPresent([String].self, forKey: .artists) ?? []
        durationSec = try c.decodeIfPresent(Int.self, forKey: .durationSec) ?? -1
        thumbnailUrl = try c.decodeIfPresent(String.self, forKey: .thumbnailUrl)
    }
}

struct OTAppTogetherParticipant: Codable, Hashable {
    var id: String
    var name: String
    var isHost: Bool = false
    var isPending: Bool = false
    var isConnected: Bool = true
    enum CodingKeys: String, CodingKey { case id, name, isHost, isPending, isConnected }
    init(id: String, name: String, isHost: Bool = false, isPending: Bool = false,
         isConnected: Bool = true) {
        self.id = id; self.name = name; self.isHost = isHost
        self.isPending = isPending; self.isConnected = isConnected
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        isHost = try c.decodeIfPresent(Bool.self, forKey: .isHost) ?? false
        isPending = try c.decodeIfPresent(Bool.self, forKey: .isPending) ?? false
        isConnected = try c.decodeIfPresent(Bool.self, forKey: .isConnected) ?? true
    }
}

struct OTAppTogetherRoomSettings: Codable, Hashable {
    var allowGuestsToAddTracks: Bool = true
    var allowGuestsToControlPlayback: Bool = false
    var requireHostApprovalToJoin: Bool = false
    enum CodingKeys: String, CodingKey {
        case allowGuestsToAddTracks, allowGuestsToControlPlayback, requireHostApprovalToJoin
    }
    init(allowGuestsToAddTracks: Bool = true, allowGuestsToControlPlayback: Bool = false,
         requireHostApprovalToJoin: Bool = false) {
        self.allowGuestsToAddTracks = allowGuestsToAddTracks
        self.allowGuestsToControlPlayback = allowGuestsToControlPlayback
        self.requireHostApprovalToJoin = requireHostApprovalToJoin
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        allowGuestsToAddTracks = try c.decodeIfPresent(Bool.self, forKey: .allowGuestsToAddTracks) ?? true
        allowGuestsToControlPlayback = try c.decodeIfPresent(Bool.self, forKey: .allowGuestsToControlPlayback) ?? false
        requireHostApprovalToJoin = try c.decodeIfPresent(Bool.self, forKey: .requireHostApprovalToJoin) ?? false
    }
}

struct OTAppTogetherRoomState: Codable, Hashable {
    var sessionId: String
    var hostId: String
    var participants: [OTAppTogetherParticipant] = []
    var settings: OTAppTogetherRoomSettings = OTAppTogetherRoomSettings()
    var queue: [OTAppTogetherTrack] = []
    var queueHash: String = ""
    var currentIndex: Int = 0
    var isPlaying: Bool = false
    var positionMs: Int64 = 0
    var repeatMode: Int = 0
    var shuffleEnabled: Bool = false
    var sentAtElapsedRealtimeMs: Int64 = 0
    enum CodingKeys: String, CodingKey {
        case sessionId, hostId, participants, settings, queue, queueHash, currentIndex
        case isPlaying, positionMs, repeatMode, shuffleEnabled, sentAtElapsedRealtimeMs
    }
    init(sessionId: String, hostId: String, participants: [OTAppTogetherParticipant] = [],
         settings: OTAppTogetherRoomSettings = OTAppTogetherRoomSettings(),
         queue: [OTAppTogetherTrack] = [], queueHash: String = "", currentIndex: Int = 0,
         isPlaying: Bool = false, positionMs: Int64 = 0, repeatMode: Int = 0,
         shuffleEnabled: Bool = false, sentAtElapsedRealtimeMs: Int64 = 0) {
        self.sessionId = sessionId; self.hostId = hostId; self.participants = participants
        self.settings = settings; self.queue = queue; self.queueHash = queueHash
        self.currentIndex = currentIndex; self.isPlaying = isPlaying
        self.positionMs = positionMs; self.repeatMode = repeatMode
        self.shuffleEnabled = shuffleEnabled
        self.sentAtElapsedRealtimeMs = sentAtElapsedRealtimeMs
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = try c.decode(String.self, forKey: .sessionId)
        hostId = try c.decode(String.self, forKey: .hostId)
        participants = try c.decodeIfPresent([OTAppTogetherParticipant].self, forKey: .participants) ?? []
        settings = try c.decodeIfPresent(OTAppTogetherRoomSettings.self, forKey: .settings) ?? OTAppTogetherRoomSettings()
        queue = try c.decodeIfPresent([OTAppTogetherTrack].self, forKey: .queue) ?? []
        queueHash = try c.decodeIfPresent(String.self, forKey: .queueHash) ?? ""
        currentIndex = try c.decodeIfPresent(Int.self, forKey: .currentIndex) ?? 0
        isPlaying = try c.decodeIfPresent(Bool.self, forKey: .isPlaying) ?? false
        positionMs = try c.decodeIfPresent(Int64.self, forKey: .positionMs) ?? 0
        repeatMode = try c.decodeIfPresent(Int.self, forKey: .repeatMode) ?? 0
        shuffleEnabled = try c.decodeIfPresent(Bool.self, forKey: .shuffleEnabled) ?? false
        sentAtElapsedRealtimeMs = try c.decodeIfPresent(Int64.self, forKey: .sentAtElapsedRealtimeMs) ?? 0
    }
}

enum OTAppTogetherRole: Hashable { case host, guest }

enum OTAppTogetherSessionState: Hashable {
    case idle
    case hosting(sessionId: String, joinLink: String, localAddressHint: String?,
                 port: Int, settings: OTAppTogetherRoomSettings,
                 roomState: OTAppTogetherRoomState?)
    case hostingOnline(sessionId: String, code: String,
                       settings: OTAppTogetherRoomSettings,
                       roomState: OTAppTogetherRoomState?)
    case joining(joinLink: String)
    case joiningOnline(code: String)
    case joined(role: OTAppTogetherRole, sessionId: String, selfParticipantId: String,
                roomState: OTAppTogetherRoomState)
    case error(message: String, recoverable: Bool = true)
}

// MARK: - together/TogetherMessages.kt (217)

let OTAppTogetherProtocolVersion: Int = 1

enum OTAppServerRole: String, Codable { case host = "HOST", guest = "GUEST" }
enum OTAppAddTrackMode: String, Codable { case playNext = "PLAY_NEXT", addToQueue = "ADD_TO_QUEUE" }

enum OTAppControlAction: Codable, Hashable {
    case play
    case pause
    case seekTo(positionMs: Int64)
    case skipNext
    case skipPrevious
    case seekToIndex(index: Int, positionMs: Int64 = 0)
    case seekToTrack(trackId: String, positionMs: Int64 = 0)
    case setRepeatMode(repeatMode: Int)
    case setShuffleEnabled(shuffleEnabled: Bool)

    private enum CodingKeys: String, CodingKey {
        case type, positionMs, index, trackId, repeatMode, shuffleEnabled
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .type) {
        case "play": self = .play
        case "pause": self = .pause
        case "seek_to": self = .seekTo(positionMs: try c.decode(Int64.self, forKey: .positionMs))
        case "skip_next": self = .skipNext
        case "skip_previous": self = .skipPrevious
        case "seek_to_index":
            self = .seekToIndex(index: try c.decode(Int.self, forKey: .index),
                                positionMs: try c.decodeIfPresent(Int64.self, forKey: .positionMs) ?? 0)
        case "seek_to_track":
            self = .seekToTrack(trackId: try c.decode(String.self, forKey: .trackId),
                                positionMs: try c.decodeIfPresent(Int64.self, forKey: .positionMs) ?? 0)
        case "set_repeat_mode":
            self = .setRepeatMode(repeatMode: try c.decode(Int.self, forKey: .repeatMode))
        case "set_shuffle_enabled":
            self = .setShuffleEnabled(shuffleEnabled: try c.decode(Bool.self, forKey: .shuffleEnabled))
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c,
                                                   debugDescription: "Unknown ControlAction")
        }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .play: try c.encode("play", forKey: .type)
        case .pause: try c.encode("pause", forKey: .type)
        case .seekTo(let p):
            try c.encode("seek_to", forKey: .type); try c.encode(p, forKey: .positionMs)
        case .skipNext: try c.encode("skip_next", forKey: .type)
        case .skipPrevious: try c.encode("skip_previous", forKey: .type)
        case .seekToIndex(let i, let p):
            try c.encode("seek_to_index", forKey: .type)
            try c.encode(i, forKey: .index); try c.encode(p, forKey: .positionMs)
        case .seekToTrack(let t, let p):
            try c.encode("seek_to_track", forKey: .type)
            try c.encode(t, forKey: .trackId); try c.encode(p, forKey: .positionMs)
        case .setRepeatMode(let r):
            try c.encode("set_repeat_mode", forKey: .type); try c.encode(r, forKey: .repeatMode)
        case .setShuffleEnabled(let s):
            try c.encode("set_shuffle_enabled", forKey: .type); try c.encode(s, forKey: .shuffleEnabled)
        }
    }
}

struct OTAppClientHello: Codable, Hashable {
    var protocolVersion: Int; var sessionId: String; var sessionKey: String
    var clientId: String; var displayName: String
}
struct OTAppServerWelcome: Codable, Hashable {
    var protocolVersion: Int; var sessionId: String; var participantId: String
    var role: OTAppServerRole; var isPending: Bool; var settings: OTAppTogetherRoomSettings
}
struct OTAppServerError: Codable, Hashable {
    var sessionId: String?; var message: String; var code: String? = nil
}
struct OTAppRoomStateMessage: Codable, Hashable { var state: OTAppTogetherRoomState }
struct OTAppControlRequest: Codable, Hashable {
    var sessionId: String; var participantId: String; var action: OTAppControlAction
}
struct OTAppAddTrackRequest: Codable, Hashable {
    var sessionId: String; var participantId: String
    var track: OTAppTogetherTrack; var mode: OTAppAddTrackMode
}
struct OTAppJoinDecision: Codable, Hashable {
    var sessionId: String; var participantId: String; var approved: Bool
}
struct OTAppJoinRequest: Codable, Hashable {
    var sessionId: String; var participant: OTAppTogetherParticipant
}
struct OTAppParticipantJoined: Codable, Hashable {
    var sessionId: String; var participant: OTAppTogetherParticipant
}
struct OTAppParticipantLeft: Codable, Hashable {
    var sessionId: String; var participantId: String; var reason: String? = nil
}
struct OTAppHeartbeatPing: Codable, Hashable {
    var sessionId: String; var pingId: Int64; var clientElapsedRealtimeMs: Int64
}
struct OTAppHeartbeatPong: Codable, Hashable {
    var sessionId: String; var pingId: Int64
    var clientElapsedRealtimeMs: Int64; var serverElapsedRealtimeMs: Int64
}
struct OTAppClientLeave: Codable, Hashable { var sessionId: String; var participantId: String }
struct OTAppKickParticipant: Codable, Hashable {
    var sessionId: String; var participantId: String; var reason: String? = nil
}
struct OTAppBanParticipant: Codable, Hashable {
    var sessionId: String; var participantId: String; var reason: String? = nil
}

/// Sealed TogetherMessage, classDiscriminator "type", exact @SerialName values.
enum OTAppTogetherMessage: Codable, Hashable {
    case clientHello(OTAppClientHello)
    case serverWelcome(OTAppServerWelcome)
    case serverError(OTAppServerError)
    case roomState(OTAppRoomStateMessage)
    case controlRequest(OTAppControlRequest)
    case addTrackRequest(OTAppAddTrackRequest)
    case joinDecision(OTAppJoinDecision)
    case joinRequest(OTAppJoinRequest)
    case participantJoined(OTAppParticipantJoined)
    case participantLeft(OTAppParticipantLeft)
    case heartbeatPing(OTAppHeartbeatPing)
    case heartbeatPong(OTAppHeartbeatPong)
    case clientLeave(OTAppClientLeave)
    case kick(OTAppKickParticipant)
    case ban(OTAppBanParticipant)

    private enum TypeKey: String, CodingKey { case type }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: TypeKey.self)
        switch try c.decode(String.self, forKey: .type) {
        case "client_hello": self = .clientHello(try OTAppClientHello(from: decoder))
        case "server_welcome": self = .serverWelcome(try OTAppServerWelcome(from: decoder))
        case "server_error": self = .serverError(try OTAppServerError(from: decoder))
        case "room_state": self = .roomState(try OTAppRoomStateMessage(from: decoder))
        case "control_request": self = .controlRequest(try OTAppControlRequest(from: decoder))
        case "add_track_request": self = .addTrackRequest(try OTAppAddTrackRequest(from: decoder))
        case "join_decision": self = .joinDecision(try OTAppJoinDecision(from: decoder))
        case "join_request": self = .joinRequest(try OTAppJoinRequest(from: decoder))
        case "participant_joined": self = .participantJoined(try OTAppParticipantJoined(from: decoder))
        case "participant_left": self = .participantLeft(try OTAppParticipantLeft(from: decoder))
        case "heartbeat_ping": self = .heartbeatPing(try OTAppHeartbeatPing(from: decoder))
        case "heartbeat_pong": self = .heartbeatPong(try OTAppHeartbeatPong(from: decoder))
        case "client_leave": self = .clientLeave(try OTAppClientLeave(from: decoder))
        case "kick": self = .kick(try OTAppKickParticipant(from: decoder))
        case "ban": self = .ban(try OTAppBanParticipant(from: decoder))
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c,
                                                   debugDescription: "Unknown TogetherMessage")
        }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: TypeKey.self)
        switch self {
        case .clientHello(let v): try c.encode("client_hello", forKey: .type); try v.encode(to: encoder)
        case .serverWelcome(let v): try c.encode("server_welcome", forKey: .type); try v.encode(to: encoder)
        case .serverError(let v): try c.encode("server_error", forKey: .type); try v.encode(to: encoder)
        case .roomState(let v): try c.encode("room_state", forKey: .type); try v.encode(to: encoder)
        case .controlRequest(let v): try c.encode("control_request", forKey: .type); try v.encode(to: encoder)
        case .addTrackRequest(let v): try c.encode("add_track_request", forKey: .type); try v.encode(to: encoder)
        case .joinDecision(let v): try c.encode("join_decision", forKey: .type); try v.encode(to: encoder)
        case .joinRequest(let v): try c.encode("join_request", forKey: .type); try v.encode(to: encoder)
        case .participantJoined(let v): try c.encode("participant_joined", forKey: .type); try v.encode(to: encoder)
        case .participantLeft(let v): try c.encode("participant_left", forKey: .type); try v.encode(to: encoder)
        case .heartbeatPing(let v): try c.encode("heartbeat_ping", forKey: .type); try v.encode(to: encoder)
        case .heartbeatPong(let v): try c.encode("heartbeat_pong", forKey: .type); try v.encode(to: encoder)
        case .clientLeave(let v): try c.encode("client_leave", forKey: .type); try v.encode(to: encoder)
        case .kick(let v): try c.encode("kick", forKey: .type); try v.encode(to: encoder)
        case .ban(let v): try c.encode("ban", forKey: .type); try v.encode(to: encoder)
        }
    }
}

// MARK: - together/TogetherClock.kt (58)

struct OTAppTogetherClockSnapshot: Hashable {
    var estimatedOffsetMs: Int64 = 0
    var estimatedRttMs: Int64 = 0
    var hasSample: Bool = false
    /// A time on the server's clock, on this phone's.
    func toLocal(_ serverElapsedMs: Int64) -> Int64 { serverElapsedMs - estimatedOffsetMs }
}

final class OTAppTogetherClock {
    private var offsetMs: Double = 0.0
    private var rttMs: Double = 0.0
    private var samples = 0

    @discardableResult
    func onPong(sentAtElapsedMs: Int64, receivedAtElapsedMs: Int64,
                serverElapsedMs: Int64) -> OTAppTogetherClockSnapshot {
        let rtt = max(receivedAtElapsedMs - sentAtElapsedMs, 0)
        let mid = sentAtElapsedMs + rtt / 2
        let newOffset = Double(serverElapsedMs - mid)
        let rttAlpha = 0.15
        let offsetAlpha = abs(newOffset) > 1500.0 ? 0.6 : 0.2
        rttMs = samples == 0 ? Double(rtt) : rttMs + (Double(rtt) - rttMs) * rttAlpha
        offsetMs = samples == 0 ? newOffset : offsetMs + (newOffset - offsetMs) * offsetAlpha
        samples += 1
        return snapshot()
    }

    func snapshot() -> OTAppTogetherClockSnapshot {
        OTAppTogetherClockSnapshot(estimatedOffsetMs: Int64(offsetMs),
                                   estimatedRttMs: Int64(rttMs),
                                   hasSample: samples > 0)
    }
}

// MARK: - together/TogetherSync.kt (68)

enum OTAppTogetherSync {
    private static let maxPlausibleAgeMs: Int64 = 8_000
    static let lanSeekThresholdMs: Int64 = 350
    static let onlineSeekThresholdMs: Int64 = 700
    static let pausedSeekThresholdMs: Int64 = 200
    static let seekCooldownMs: Int64 = 2_500
    static let maxSeekLeadMs: Int64 = 1_500

    static func ageOfStateMs(sentAtServerMs: Int64, nowLocalMs: Int64,
                             clock: OTAppTogetherClockSnapshot?, online: Bool) -> Int64 {
        let oneWay = (clock?.estimatedRttMs ?? 0) / 2
        guard let clock, clock.hasSample, sentAtServerMs > 0 else {
            return online ? 250 : oneWay
        }
        let age = nowLocalMs - clock.toLocal(sentAtServerMs)
        if age < -500 || age > maxPlausibleAgeMs { return online ? 250 + oneWay : oneWay }
        return max(age, 0) + (online ? oneWay : 0)
    }

    static func targetPositionMs(positionMs: Int64, isPlaying: Bool, ageMs: Int64) -> Int64 {
        isPlaying ? max(positionMs + ageMs, 0) : max(positionMs, 0)
    }

    static func seekThresholdMs(isPlaying: Bool, online: Bool) -> Int64 {
        if !isPlaying { return pausedSeekThresholdMs }
        return online ? onlineSeekThresholdMs : lanSeekThresholdMs
    }

    static func nextSeekLeadMs(currentLeadMs: Int64, residualBehindMs: Int64) -> Int64 {
        min(max(currentLeadMs + residualBehindMs * 6 / 10, 0), maxSeekLeadMs)
    }
}

// MARK: - together/TogetherGuestPlaybackPlanner.kt (48)

enum OTAppTogetherGuestOp: Hashable {
    case control(OTAppControlAction)
    case addTrack(track: OTAppTogetherTrack, mode: OTAppAddTrackMode)
}

enum OTAppTogetherGuestPlaybackPlanner {
    static func planPlayTrackNow(roomState: OTAppTogetherRoomState,
                                 track: OTAppTogetherTrack, positionMs: Int64,
                                 playWhenReady: Bool) -> [OTAppTogetherGuestOp] {
        if !roomState.settings.allowGuestsToControlPlayback { return [] }
        let trackId = track.id.trimmingCharacters(in: .whitespaces)
        if trackId.isEmpty { return [] }
        let shouldRequestPlay = playWhenReady && !roomState.isPlaying
        let safePos = max(positionMs, 0)
        let existsInHostQueue = roomState.queue.contains { $0.id == trackId }
        if existsInHostQueue {
            var ops: [OTAppTogetherGuestOp] = [
                .control(.seekToTrack(trackId: trackId, positionMs: safePos))
            ]
            if shouldRequestPlay { ops.append(.control(.play)) }
            return ops
        } else if roomState.settings.allowGuestsToAddTracks {
            var t = track; t.id = trackId
            var ops: [OTAppTogetherGuestOp] = [
                .addTrack(track: t, mode: .playNext),
                .control(.seekToTrack(trackId: trackId, positionMs: 0)),
            ]
            if shouldRequestPlay { ops.append(.control(.play)) }
            return ops
        } else {
            return []
        }
    }
}

// MARK: - together/TogetherLink.kt (134)

struct OTAppTogetherJoinInfo: Hashable {
    var host: String
    var port: Int
    var sessionId: String
    var sessionKey: String
    var altHosts: [String] = []

    func toWebSocketUrl() -> String { "ws://\(host):\(port)/together" }
    func candidateUrls() -> [String] {
        var seen = Set<String>()
        return ([host] + altHosts).filter { seen.insert($0).inserted }
            .map { "ws://\($0):\(port)/together" }
    }
    func toDeepLink() -> String {
        var pairs: [(String, String)] = [
            ("host", host), ("port", String(port)), ("sid", sessionId), ("key", sessionKey),
        ]
        if !altHosts.isEmpty { pairs.append(("alt", altHosts.joined(separator: ","))) }
        let q = pairs.map { "\(Self.urlEncode($0.0))=\(Self.urlEncode($0.1))" }
            .joined(separator: "&")
        // Lowercase scheme, as Android (manifest says `exhale`).
        return "exhale://together?\(q)"
    }
    static func urlEncode(_ s: String) -> String {
        // java.net.URLEncoder: space -> +, [A-Za-z0-9.-*_] kept.
        var out = ""
        for scalar in s.unicodeScalars {
            let ch = Character(scalar)
            if ch.isLetter || ch.isNumber || ".-*_".contains(ch) {
                out.append(ch)
            } else if ch == " " {
                out.append("+")
            } else {
                for byte in String(ch).utf8 { out += String(format: "%%%02X", byte) }
            }
        }
        return out
    }
    static func urlDecode(_ s: String) -> String {
        s.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? s
    }
}

enum OTAppTogetherLink {
    static func encode(_ joinInfo: OTAppTogetherJoinInfo) -> String { joinInfo.toDeepLink() }

    static func decode(_ raw: String) -> OTAppTogetherJoinInfo? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if let uri = URLComponents(string: trimmed) {
            if let v = decodeDeepLink(uri) { return v }
            if let v = decodeWsUrl(uri) { return v }
        }
        return decodeCompact(trimmed)
    }

    private static func decodeDeepLink(_ uri: URLComponents) -> OTAppTogetherJoinInfo? {
        guard uri.scheme?.lowercased() == "exhale" else { return nil }
        guard uri.host?.lowercased() == "together" else { return nil }
        let params = parseQuery(uri.percentEncodedQuery)
        let host = (params["host"] ?? "").trimmingCharacters(in: .whitespaces)
        let port = params["port"].flatMap { Int($0) }
        let sid = (params["sid"] ?? "").trimmingCharacters(in: .whitespaces)
        let key = (params["key"] ?? "").trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty, let port, !sid.isEmpty, !key.isEmpty,
              (1...65535).contains(port) else { return nil }
        let alt = (params["alt"] ?? "").split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0 != host }
        return OTAppTogetherJoinInfo(host: host, port: port, sessionId: sid,
                                     sessionKey: key, altHosts: alt)
    }

    private static func decodeWsUrl(_ uri: URLComponents) -> OTAppTogetherJoinInfo? {
        guard let scheme = uri.scheme?.lowercased(),
              ["ws", "wss", "http", "https"].contains(scheme) else { return nil }
        let host = (uri.host ?? "").trimmingCharacters(in: .whitespaces)
        let port = uri.port ?? ((scheme == "wss" || scheme == "https") ? 443 : 80)
        let params = parseQuery(uri.percentEncodedQuery)
        let sid = (params["sid"] ?? "").trimmingCharacters(in: .whitespaces)
        let key = (params["key"] ?? "").trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty, !sid.isEmpty, !key.isEmpty,
              (1...65535).contains(port) else { return nil }
        return OTAppTogetherJoinInfo(host: host, port: port, sessionId: sid, sessionKey: key)
    }

    private static func decodeCompact(_ raw: String) -> OTAppTogetherJoinInfo? {
        let cleaned = raw.replacingOccurrences(of: "\\s+", with: "",
                                               options: .regularExpression)
        let parts = cleaned.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        let host = parts[0].trimmingCharacters(in: .whitespaces)
        guard let port = Int(parts[1]) else { return nil }
        let sid = parts[2].trimmingCharacters(in: .whitespaces)
        let key = parts[3].trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty, !sid.isEmpty, !key.isEmpty,
              (1...65535).contains(port) else { return nil }
        return OTAppTogetherJoinInfo(host: host, port: port, sessionId: sid, sessionKey: key)
    }

    private static func parseQuery(_ rawQuery: String?) -> [String: String] {
        guard let rawQuery, !rawQuery.isEmpty else { return [:] }
        var out: [String: String] = [:]
        for pair in rawQuery.split(separator: "&") {
            guard let idx = pair.firstIndex(of: "="), idx != pair.startIndex else { continue }
            let k = OTAppTogetherJoinInfo.urlDecode(String(pair[..<idx]))
            let v = OTAppTogetherJoinInfo.urlDecode(String(pair[pair.index(after: idx)...]))
            out[k] = v
        }
        return out
    }
}

// MARK: - together/TogetherOnlineEndpoint.kt (180)

enum OTAppTogetherOnlineEndpoint {
    private static let endpointSourceUrl =
        "https://raw.githubusercontent.com/ozyern/Exhale/refs/heads/master/ExhaleServer.txt"
    private static let cacheTtlMs: Int64 = 6 * 60 * 60 * 1000
    // PreferenceKeys: TogetherRelayUrlKey / TogetherOnlineEndpointCacheKey /
    // TogetherOnlineEndpointLastCheckedAtKey (DataStore -> UserDefaults).
    static let relayUrlKey = "together_relay_url"
    static let cacheKey = "together_online_endpoint_cache"
    static let lastCheckedAtKey = "together_online_endpoint_last_checked_at"

    static func baseUrlOrNull(defaults: UserDefaults = .standard) async -> String? {
        if let chosen = normalizedRelayUrlOrNull(defaults.string(forKey: relayUrlKey)) {
            return chosen
        }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let cached = (defaults.string(forKey: cacheKey) ?? "")
            .trimmingCharacters(in: .whitespaces)
        let lastCheckedAt = Int64(defaults.integer(forKey: lastCheckedAtKey))
        if !cached.isEmpty && now - lastCheckedAt < cacheTtlMs { return cached }
        if let fetched = await fetchEndpointFromSourceOrNull() {
            defaults.set(fetched, forKey: cacheKey)
            defaults.set(Int(now), forKey: lastCheckedAtKey)
            return fetched
        }
        defaults.set(Int(now), forKey: lastCheckedAtKey)
        return cached.isEmpty ? nil : cached
    }

    static func normalizedRelayUrlOrNull(_ raw: String?) -> String? {
        var text = (raw ?? "").trimmingCharacters(in: .whitespaces)
        while text.hasSuffix("/") { text.removeLast() }
        if text.isEmpty { return nil }
        if !text.contains("://") { text = "https://\(text)" }
        guard let uri = URLComponents(string: text),
              let scheme = uri.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = uri.host, !host.isEmpty else { return nil }
        return text
    }

    private static func fetchEndpointFromSourceOrNull() async -> String? {
        var req = URLRequest(url: URL(string: endpointSourceUrl)!)
        req.timeoutInterval = 12
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let text = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty,
              let candidate = text.split(separator: "\n")
                .map({ $0.trimmingCharacters(in: .whitespaces) })
                .first(where: { !$0.isEmpty }),
              let uri = URLComponents(string: candidate),
              let scheme = uri.scheme?.trimmingCharacters(in: .whitespaces).lowercased(),
              scheme == "http" || scheme == "https",
              let host = uri.host?.trimmingCharacters(in: .whitespaces), !host.isEmpty
        else { return nil }
        var out = candidate
        while out.hasSuffix("/") { out.removeLast() }
        return out
    }

    static func onlineWebSocketUrlOrNull(rawWsUrl: String, baseUrl: String) -> String? {
        guard let derived = deriveWebSocketUrlFromBaseUrl(baseUrl) else { return nil }
        guard let normalized = normalizeWebSocketUrl(rawWsUrl, baseUrl: baseUrl) else {
            return derived
        }
        guard let host = URLComponents(string: normalized)?.host?
            .trimmingCharacters(in: .whitespaces).lowercased() else { return derived }
        if host == "localhost" || host == "127.0.0.1" || host == "0.0.0.0" { return derived }
        let baseHost = URLComponents(string: baseUrl.trimmingCharacters(in: .whitespaces))?
            .host?.trimmingCharacters(in: .whitespaces).lowercased()
        if let baseHost, isIpv4Address(baseHost), !isIpv4Address(host) { return derived }
        return normalized
    }

    private static func isIpv4Address(_ host: String) -> Bool {
        let parts = host.split(separator: ".")
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { part in
            guard let n = Int(part) else { return false }
            return (0...255).contains(n) && String(part) == String(n)
        }
    }

    private static func deriveWebSocketUrlFromBaseUrl(_ baseUrl: String) -> String? {
        guard let uri = URLComponents(string: baseUrl.trimmingCharacters(in: .whitespaces)),
              let host = uri.host?.trimmingCharacters(in: .whitespaces), !host.isEmpty
        else { return nil }
        let scheme = uri.scheme?.trimmingCharacters(in: .whitespaces).lowercased()
        let wsScheme = scheme == "https" ? "wss" : "ws"
        var portPart = ""
        if let port = uri.port, port != 80, port != 443 { portPart = ":\(port)" }
        var path = uri.path.trimmingCharacters(in: .whitespaces)
        while path.hasSuffix("/") { path.removeLast() }
        let normalizedPath = path.hasSuffix("/v1") ? path : "\(path)/v1"
        return "\(wsScheme)://\(host)\(portPart)\(normalizedPath)/together/ws"
    }

    private static func normalizeWebSocketUrl(_ raw: String, baseUrl: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return nil }
        if trimmed.hasPrefix("ws://") || trimmed.hasPrefix("wss://") { return trimmed }
        if trimmed.hasPrefix("http://") { return "ws://" + String(trimmed.dropFirst(7)) }
        if trimmed.hasPrefix("https://") { return "wss://" + String(trimmed.dropFirst(8)) }
        if trimmed.hasPrefix("/") {
            guard let baseUri = URLComponents(string: baseUrl.trimmingCharacters(in: .whitespaces)),
                  let host = baseUri.host?.trimmingCharacters(in: .whitespaces), !host.isEmpty
            else { return nil }
            let scheme = baseUri.scheme?.trimmingCharacters(in: .whitespaces).lowercased()
            let wsScheme = scheme == "https" ? "wss" : "ws"
            var portPart = ""
            if let port = baseUri.port, port != 80, port != 443 { portPart = ":\(port)" }
            var basePath = baseUri.path.trimmingCharacters(in: .whitespaces)
            while basePath.hasSuffix("/") { basePath.removeLast() }
            return "\(wsScheme)://\(host)\(portPart)\(basePath)\(trimmed)"
        }
        let baseScheme = URLComponents(string: baseUrl.trimmingCharacters(in: .whitespaces))?
            .scheme?.trimmingCharacters(in: .whitespaces).lowercased()
        let wsScheme = baseScheme == "https" ? "wss" : "ws"
        return "\(wsScheme)://\(trimmed)"
    }
}

// MARK: - together/TogetherOnlineApi.kt (192)

struct OTAppTogetherOnlineCreateSessionRequest: Codable {
    var hostDisplayName: String
    var settings: OTAppTogetherRoomSettings
}
struct OTAppTogetherOnlineCreateSessionResponse: Codable {
    var sessionId: String; var code: String; var hostKey: String
    var guestKey: String; var wsUrl: String; var settings: OTAppTogetherRoomSettings
}
struct OTAppTogetherOnlineResolveRequest: Codable { var code: String }
struct OTAppTogetherOnlineResolveResponse: Codable {
    var sessionId: String; var guestKey: String; var wsUrl: String
    var settings: OTAppTogetherRoomSettings
}

struct OTAppTogetherOnlineApiException: LocalizedError {
    var message: String
    var statusCode: Int? = nil
    var errorDescription: String? { message }
}

final class OTAppTogetherOnlineApi {
    private let v1BaseUrl: String
    private let bearerToken: String?

    init(baseUrl: String, bearerToken: String? = nil) {
        var trimmed = baseUrl
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        self.v1BaseUrl = trimmed.hasSuffix("/v1") ? trimmed : "\(trimmed)/v1"
        self.bearerToken = bearerToken
    }

    private func withRetry<T>(maxAttempts: Int = 2, initialDelayMs: Int64 = 800,
                              _ block: () async throws -> T) async throws -> T {
        var lastError: Error?
        for attempt in 1...maxAttempts {
            do { return try await block() } catch {
                lastError = error
                if attempt < maxAttempts && isRetryable(error) {
                    try? await Task.sleep(nanoseconds: UInt64(initialDelayMs * Int64(attempt)) * 1_000_000)
                } else {
                    throw error
                }
            }
        }
        throw lastError!
    }

    private func isRetryable(_ error: Error) -> Bool {
        guard let urlError = error as? URLError else { return false }
        return [.timedOut, .cannotConnectToHost, .networkConnectionLost,
                .notConnectedToInternet, .dnsLookupFailed].contains(urlError.code)
    }

    private struct ErrorResponse: Codable {
        var ok: Bool? = nil; var error: String? = nil; var code: String? = nil
    }

    private func errorMessageFromResponse(status: Int, rawBody: String) -> String {
        let parsed = try? JSONDecoder().decode(ErrorResponse.self, from: Data(rawBody.utf8))
        if let specific = parsed?.error?.trimmingCharacters(in: .whitespaces),
           !specific.isEmpty { return specific }
        switch status {
        case 400: return "Bad request"
        case 401: return "Unauthorized"
        case 403: return "Forbidden"
        case 404: return "Session not found"
        case 429: return "Too many requests, please try again later"
        case 502, 503, 504:
            return "The Together server isn't responding right now (\(status)). Try again in a little while, or use a relay of your own from Together settings."
        case 500...599: return "Server error (\(status))"
        default: return "Unexpected response (\(status))"
        }
    }

    private func normalizedBearerTokenOrNull() -> String? {
        guard let t = bearerToken?.trimmingCharacters(in: .whitespaces), !t.isEmpty
        else { return nil }
        return t
    }

    private func post<T: Decodable>(path: String, body: Data) async throws -> T {
        var req = URLRequest(url: URL(string: "\(v1BaseUrl)\(path)")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = normalizedBearerTokenOrNull() {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = body
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if !(200...299).contains(status) {
            throw OTAppTogetherOnlineApiException(
                message: errorMessageFromResponse(
                    status: status, rawBody: String(data: data, encoding: .utf8) ?? ""),
                statusCode: status)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func createSession(hostDisplayName: String,
                       settings: OTAppTogetherRoomSettings)
        async throws -> OTAppTogetherOnlineCreateSessionResponse {
        try await withRetry {
            let payload = try JSONEncoder().encode(
                OTAppTogetherOnlineCreateSessionRequest(
                    hostDisplayName: hostDisplayName, settings: settings))
            return try await self.post(path: "/together/sessions", body: payload)
        }
    }

    func resolveCode(code: String) async throws -> OTAppTogetherOnlineResolveResponse {
        try await withRetry {
            let payload = try JSONEncoder().encode(
                OTAppTogetherOnlineResolveRequest(
                    code: code.trimmingCharacters(in: .whitespaces)))
            return try await self.post(path: "/together/sessions/resolve", body: payload)
        }
    }
}

// MARK: - together/TogetherClient.kt (398)

enum OTAppTogetherClientEvent {
    case welcome(OTAppServerWelcome)
    case roomState(OTAppTogetherRoomState)
    case joinDecision(OTAppJoinDecision)
    case serverIssue(message: String, code: String? = nil)
    case error(message: String, retryable: Bool = false)
    case heartbeatPong(pong: OTAppHeartbeatPong, receivedAtElapsedRealtimeMs: Int64)
    case disconnected(closedOnPurpose: Bool = false)
}

enum OTAppTogetherClientState: Hashable {
    case idle
    case connecting(OTAppTogetherJoinInfo)
    case connected(OTAppTogetherJoinInfo)
    case connectingRemote(wsUrl: String, sessionId: String)
    case connectedRemote(wsUrl: String, sessionId: String)
}

/// SystemClock.elapsedRealtime() equivalent (ms since boot).
func OTAppElapsedRealtimeMs() -> Int64 {
    Int64(ProcessInfo.processInfo.systemUptime * 1000)
}

@MainActor
final class OTAppTogetherClient: ObservableObject {
    @Published private(set) var state: OTAppTogetherClientState = .idle
    var onEvent: ((OTAppTogetherClientEvent) -> Void)?

    private var socket: URLSessionWebSocketTask?
    private var loopTask: Task<Void, Never>?
    private var selfParticipantId: String?
    private let clientId: String
    private let normalizedBearerToken: String?
    private let lan: Bool

    init(clientId: String = UUID().uuidString, bearerToken: String? = nil,
         lan: Bool = false) {
        let trimmed = clientId.trimmingCharacters(in: .whitespaces)
        self.clientId = String((trimmed.isEmpty ? UUID().uuidString : trimmed).prefix(64))
        let token = bearerToken?.trimmingCharacters(in: .whitespaces)
        self.normalizedBearerToken = (token?.isEmpty == false) ? token : nil
        self.lan = lan
        // socketFactory (Wi-Fi-bound sockets): no iOS equivalent; NWPathMonitor
        // interface pinning is not exposed for URLSessionWebSocketTask.
    }

    func connect(joinInfo: OTAppTogetherJoinInfo, displayName: String) {
        Task {
            await disconnect()
            state = .connecting(joinInfo)
            var seen = Set<String>()
            let urls = joinInfo.candidateUrls().flatMap { url -> [String] in
                lan ? [url] : [url, Self.alternateWebSocketSchemeOrNull(url)].compactMap { $0 }
            }.filter { seen.insert($0).inserted }
            var lastError: Error?
            for candidate in urls {
                do {
                    try await openSocket(urlString: candidate)
                    try await sendMessage(.clientHello(OTAppClientHello(
                        protocolVersion: OTAppTogetherProtocolVersion,
                        sessionId: joinInfo.sessionId, sessionKey: joinInfo.sessionKey,
                        clientId: clientId,
                        displayName: displayName.trimmingCharacters(in: .whitespaces))))
                    state = .connected(joinInfo)
                    await runLoop(sessionId: joinInfo.sessionId)
                    return
                } catch { lastError = error }
            }
            onEvent?(.error(message: connectionFailureMessage(lastError), retryable: true))
            state = .idle
        }
    }

    func connect(wsUrl: String, sessionId: String, sessionKey: String, displayName: String) {
        Task {
            await disconnect()
            state = .connectingRemote(wsUrl: wsUrl, sessionId: sessionId)
            let trimmed = wsUrl.trimmingCharacters(in: .whitespaces)
            var seen = Set<String>()
            let urls = [trimmed, Self.alternateWebSocketSchemeOrNull(trimmed)]
                .compactMap { $0 }.filter { seen.insert($0).inserted }
            var lastError: Error?
            for candidate in urls {
                do {
                    try await openSocket(urlString: candidate)
                    let name = displayName.trimmingCharacters(in: .whitespaces)
                    try await sendMessage(.clientHello(OTAppClientHello(
                        protocolVersion: OTAppTogetherProtocolVersion,
                        sessionId: sessionId, sessionKey: sessionKey, clientId: clientId,
                        displayName: name.isEmpty ? "Guest" : name)))
                    state = .connectedRemote(wsUrl: candidate, sessionId: sessionId)
                    await runLoop(sessionId: sessionId)
                    return
                } catch { lastError = error }
            }
            onEvent?(.error(message: connectionFailureMessage(lastError), retryable: true))
            state = .idle
        }
    }

    private func openSocket(urlString: String) async throws {
        guard let url = URL(string: urlString) else {
            throw OTAppTogetherOnlineApiException(message: "Invalid server websocket URL")
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = lan ? 6 : 15
        if let token = normalizedBearerToken {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let task = URLSession.shared.webSocketTask(with: req)
        socket = task
        task.resume()
        // Ktor webSocket{} throws on handshake failure; URLSession surfaces it
        // on first send/receive, so probe with a ping.
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            task.sendPing { error in
                if let error { cont.resume(throwing: error) } else { cont.resume() }
            }
        }
    }

    private func sendMessage(_ message: OTAppTogetherMessage) async throws {
        guard let socket else { return }
        try await socket.send(.string(OTAppTogetherJson.encode(message)))
    }

    static func alternateWebSocketSchemeOrNull(_ url: String) -> String? {
        let trimmed = url.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("ws://") { return "wss://" + String(trimmed.dropFirst(5)) }
        if trimmed.hasPrefix("wss://") { return "ws://" + String(trimmed.dropFirst(6)) }
        return nil
    }

    private func connectionFailureMessage(_ error: Error?) -> String {
        let raw = (error as? LocalizedError)?.errorDescription?
            .trimmingCharacters(in: .whitespaces) ?? ""
        var reason: String?
        if let urlError = error as? URLError {
            switch urlError.code {
            case .dnsLookupFailed, .cannotFindHost: reason = "Server not found"
            case .cannotConnectToHost: reason = "Connection refused"
            case .timedOut: reason = "Connection timed out"
            case .secureConnectionFailed, .serverCertificateUntrusted:
                reason = "Secure connection failed"
            case .badURL:
                if raw.lowercased().contains("ws") && raw.lowercased().contains("scheme") {
                    reason = "Invalid server websocket URL"
                }
            default: break
            }
            if lan && [.cannotConnectToHost, .timedOut, .networkConnectionLost,
                       .notConnectedToInternet].contains(urlError.code) {
                return "Couldn't reach the host's phone. Check both are on the same Wi-Fi or hotspot, "
                    + "and that the Wi-Fi doesn't keep devices apart (guest or public networks often do)."
            }
        }
        let detail = reason ?? (raw.isEmpty ? nil : raw)
        return detail == nil ? "Connection failed" : "Connection failed: \(detail!)"
    }

    func disconnect() async {
        loopTask?.cancel()
        loopTask = nil
        socket?.cancel(with: .normalClosure, reason: Data("Disconnect".utf8))
        socket = nil
        selfParticipantId = nil
        state = .idle
    }

    func requestControl(sessionId: String, action: OTAppControlAction) {
        guard let pid = selfParticipantId else { return }
        Task { try? await sendMessage(.controlRequest(
            OTAppControlRequest(sessionId: sessionId, participantId: pid, action: action))) }
    }

    func requestAddTrack(sessionId: String, track: OTAppTogetherTrack,
                         mode: OTAppAddTrackMode) {
        guard let pid = selfParticipantId else { return }
        Task { try? await sendMessage(.addTrackRequest(
            OTAppAddTrackRequest(sessionId: sessionId, participantId: pid,
                                 track: track, mode: mode))) }
    }

    func sendHeartbeat(sessionId: String, pingId: Int64, clientElapsedRealtimeMs: Int64) {
        Task { try? await sendMessage(.heartbeatPing(
            OTAppHeartbeatPing(sessionId: sessionId, pingId: pingId,
                               clientElapsedRealtimeMs: clientElapsedRealtimeMs))) }
    }

    private func runLoop(sessionId: String) async {
        var closedOnPurpose = false
        guard let socket else { return }
        loop: while true {
            let frame: URLSessionWebSocketTask.Message
            do {
                frame = try await socket.receive()
            } catch {
                closedOnPurpose = socket.closeCode == .normalClosure
                break loop
            }
            guard case .string(let text) = frame,
                  let message = OTAppTogetherJson.decodeMessage(text) else { continue }
            switch message {
            case .serverWelcome(let m):
                if m.sessionId == sessionId {
                    selfParticipantId = m.participantId
                    onEvent?(.welcome(m))
                }
            case .roomState(let m):
                if m.state.sessionId == sessionId { onEvent?(.roomState(m.state)) }
            case .joinDecision(let m):
                if m.sessionId == sessionId && m.participantId == selfParticipantId {
                    onEvent?(.joinDecision(m))
                }
            case .kick(let m):
                if m.sessionId == sessionId && m.participantId == selfParticipantId {
                    let detail = (m.reason ?? "").trimmingCharacters(in: .whitespaces)
                    onEvent?(.error(message: detail.isEmpty ? "Kicked" : detail))
                    break loop
                }
            case .ban(let m):
                if m.sessionId == sessionId && m.participantId == selfParticipantId {
                    let detail = (m.reason ?? "").trimmingCharacters(in: .whitespaces)
                    onEvent?(.error(message: detail.isEmpty ? "Banned" : detail))
                    break loop
                }
            case .heartbeatPong(let m):
                if m.sessionId == sessionId {
                    onEvent?(.heartbeatPong(
                        pong: m, receivedAtElapsedRealtimeMs: OTAppElapsedRealtimeMs()))
                }
            case .serverError(let m):
                onEvent?(.serverIssue(message: m.message, code: m.code))
            default:
                break
            }
        }
        onEvent?(.disconnected(closedOnPurpose: closedOnPurpose))
        state = .idle
    }
}

// MARK: - together/TogetherServer.kt (398)

enum OTAppTogetherServerEvent {
    case joinRequested(OTAppTogetherParticipant)
    case participantJoined(OTAppTogetherParticipant)
    case participantLeft(participantId: String, reason: String?)
    case controlRequested(OTAppControlRequest)
    case addTrackRequested(OTAppAddTrackRequest)
    case error(message: String, fatal: Bool = true)
    case reconnecting
}

/// LAN host server. Ktor CIO webSocket("/together") -> NWListener with
/// NWProtocolWebSocket (iOS has no embedded HTTP server in Foundation).
@MainActor
final class OTAppTogetherServer: ObservableObject {
    let sessionId: String
    private let sessionKey: String
    private let hostDisplayName: String
    private var settings: OTAppTogetherRoomSettings
    private var listener: NWListener?
    private var lastParticipants: [OTAppTogetherParticipant] = []

    private final class Client {
        let participantId: String
        let clientId: String
        let name: String
        let connection: NWConnection
        var pending: Bool
        init(participantId: String, clientId: String, name: String,
             connection: NWConnection, pending: Bool) {
            self.participantId = participantId; self.clientId = clientId
            self.name = name; self.connection = connection; self.pending = pending
        }
    }
    private var clients: [String: Client] = [:]
    private var banned: Set<String> = []
    var onEvent: ((OTAppTogetherServerEvent) -> Void)?

    init(sessionId: String, sessionKey: String, hostDisplayName: String,
         initialSettings: OTAppTogetherRoomSettings) {
        self.sessionId = sessionId
        self.sessionKey = sessionKey
        self.hostDisplayName = hostDisplayName
        self.settings = initialSettings
    }

    func currentParticipants() -> [OTAppTogetherParticipant] { lastParticipants }
    func currentSettings() -> OTAppTogetherRoomSettings { settings }

    func start(port: Int) {
        if listener != nil { return }
        let params = NWParameters.tcp
        let wsOptions = NWProtocolWebSocket.Options()
        wsOptions.autoReplyPing = true
        params.defaultProtocolStack.applicationProtocols.insert(wsOptions, at: 0)
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(port)),
              let listener = try? NWListener(using: params, on: nwPort) else {
            onEvent?(.error(message: "Could not start Together server on port \(port)"))
            return
        }
        self.listener = listener
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in self?.handleClient(connection) }
        }
        listener.start(queue: .main)
    }

    func stop() {
        let eng = listener
        listener = nil
        for client in clients.values {
            Self.wsClose(client.connection, reason: "Session ended")
        }
        clients.removeAll()
        eng?.cancel()
    }

    func updateSettings(_ newSettings: OTAppTogetherRoomSettings) {
        settings = newSettings
    }

    func removeParticipant(participantId: String, reason: String?, ban: Bool) {
        guard let client = clients[participantId] else { return }
        if ban { banned.insert(client.clientId) }
        let notice: OTAppTogetherMessage = ban
            ? .ban(OTAppBanParticipant(sessionId: sessionId,
                                       participantId: participantId, reason: reason))
            : .kick(OTAppKickParticipant(sessionId: sessionId,
                                         participantId: participantId, reason: reason))
        Self.wsSend(client.connection, text: OTAppTogetherJson.encode(notice))
        Self.wsClose(client.connection, reason: ban ? "Banned" : "Removed")
    }

    func approveParticipant(participantId: String, approved: Bool) {
        guard let client = clients[participantId], client.pending else { return }
        if !approved {
            Self.wsSend(client.connection, text: OTAppTogetherJson.encode(
                .joinDecision(OTAppJoinDecision(sessionId: sessionId,
                                                participantId: participantId,
                                                approved: false))))
            Self.wsClose(client.connection, reason: "Not approved")
            return
        }
        client.pending = false
        Self.wsSend(client.connection, text: OTAppTogetherJson.encode(
            .joinDecision(OTAppJoinDecision(sessionId: sessionId,
                                            participantId: participantId,
                                            approved: true))))
        onEvent?(.participantJoined(OTAppTogetherParticipant(
            id: participantId, name: client.name, isHost: false,
            isPending: false, isConnected: true)))
    }

    func broadcastRoomState(_ state: OTAppTogetherRoomState) {
        let host = OTAppTogetherParticipant(
            id: state.hostId, name: hostDisplayName, isHost: true,
            isPending: false, isConnected: true)
        let participantList = [host] + clients.values
            .sorted { $0.name.lowercased() < $1.name.lowercased() }
            .map { OTAppTogetherParticipant(id: $0.participantId, name: $0.name,
                                            isHost: false, isPending: $0.pending,
                                            isConnected: true) }
        lastParticipants = participantList
        var baseState = state
        baseState.participants = participantList
        baseState.settings = settings
        for client in clients.values {
            var safeState = baseState
            if client.pending {
                safeState.participants = baseState.participants.filter {
                    $0.isHost || $0.id == client.participantId
                }
                safeState.queue = []
                safeState.queueHash = ""
                safeState.currentIndex = 0
                safeState.isPlaying = false
                safeState.positionMs = 0
            }
            Self.wsSend(client.connection, text: OTAppTogetherJson.encode(
                .roomState(OTAppRoomStateMessage(state: safeState))))
        }
    }

    static func wsSend(_ connection: NWConnection, text: String) {
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "text", metadata: [metadata])
        connection.send(content: Data(text.utf8), contentContext: context,
                        isComplete: true, completion: .contentProcessed { _ in })
    }

    static func wsClose(_ connection: NWConnection, reason: String) {
        let metadata = NWProtocolWebSocket.Metadata(opcode: .close)
        let context = NWConnection.ContentContext(identifier: "close", metadata: [metadata])
        connection.send(content: Data(reason.utf8), contentContext: context,
                        isComplete: true, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func handleClient(_ connection: NWConnection) {
        connection.start(queue: .main)
        receiveNext(connection, participantId: nil)
    }

    private func receiveNext(_ connection: NWConnection, participantId: String?) {
        connection.receiveMessage { [weak self] data, context, _, error in
            Task { @MainActor in
                guard let self else { return }
                let opcode = (context?.protocolMetadata(
                    definition: NWProtocolWebSocket.definition)
                    as? NWProtocolWebSocket.Metadata)?.opcode
                if error != nil || opcode == .close {
                    if let participantId {
                        self.clients.removeValue(forKey: participantId)
                        self.onEvent?(.participantLeft(participantId: participantId,
                                                       reason: "Disconnected"))
                    }
                    connection.cancel()
                    return
                }
                guard let data, opcode == .text || opcode == nil,
                      let text = String(data: data, encoding: .utf8) else {
                    self.receiveNext(connection, participantId: participantId)
                    return
                }
                if let participantId {
                    self.handleGuestMessage(text, connection: connection,
                                            participantId: participantId)
                    self.receiveNext(connection, participantId: participantId)
                } else if let newId = self.handleHello(text, connection: connection) {
                    self.receiveNext(connection, participantId: newId)
                }
            }
        }
    }

    /// Returns participantId on success; closes the socket like Kotlin on failure.
    private func handleHello(_ text: String, connection: NWConnection) -> String? {
        guard case .clientHello(let hello)? = OTAppTogetherJson.decodeMessage(text) else {
            Self.wsClose(connection, reason: "Handshake required")
            return nil
        }
        if hello.protocolVersion != OTAppTogetherProtocolVersion {
            Self.wsSend(connection, text: OTAppTogetherJson.encode(.serverError(
                OTAppServerError(sessionId: hello.sessionId,
                                 message: "Unsupported protocol version"))))
            Self.wsClose(connection, reason: "Unsupported protocol")
            return nil
        }
        if hello.sessionId != sessionId || hello.sessionKey != sessionKey {
            Self.wsSend(connection, text: OTAppTogetherJson.encode(.serverError(
                OTAppServerError(sessionId: hello.sessionId, message: "Invalid session"))))
            Self.wsClose(connection, reason: "Invalid session")
            return nil
        }
        if banned.contains(hello.clientId) {
            Self.wsSend(connection, text: OTAppTogetherJson.encode(.serverError(
                OTAppServerError(sessionId: hello.sessionId,
                                 message: "You were removed from this session",
                                 code: "banned"))))
            Self.wsClose(connection, reason: "Banned")
            return nil
        }
        let participantId = UUID().uuidString
        let isPending = settings.requireHostApprovalToJoin
        let name = hello.displayName.trimmingCharacters(in: .whitespaces)
        let client = Client(participantId: participantId, clientId: hello.clientId,
                            name: name.isEmpty ? "Guest" : name,
                            connection: connection, pending: isPending)
        clients[participantId] = client
        Self.wsSend(connection, text: OTAppTogetherJson.encode(.serverWelcome(
            OTAppServerWelcome(protocolVersion: OTAppTogetherProtocolVersion,
                               sessionId: sessionId, participantId: participantId,
                               role: .guest, isPending: isPending, settings: settings))))
        let participant = OTAppTogetherParticipant(
            id: participantId, name: client.name, isHost: false,
            isPending: isPending, isConnected: true)
        onEvent?(isPending ? .joinRequested(participant) : .participantJoined(participant))
        return participantId
    }

    private func handleGuestMessage(_ text: String, connection: NWConnection,
                                    participantId: String) {
        guard let client = clients[participantId] else { return }
        guard let message = OTAppTogetherJson.decodeMessage(text) else {
            onEvent?(.error(message: "Failed to decode message", fatal: false))
            return
        }
        switch message {
        case .heartbeatPing(let m):
            Self.wsSend(connection, text: OTAppTogetherJson.encode(.heartbeatPong(
                OTAppHeartbeatPong(sessionId: sessionId, pingId: m.pingId,
                                   clientElapsedRealtimeMs: m.clientElapsedRealtimeMs,
                                   serverElapsedRealtimeMs: OTAppElapsedRealtimeMs()))))
        case .controlRequest(let m):
            if !client.pending { onEvent?(.controlRequested(m)) }
        case .addTrackRequest(let m):
            if !client.pending { onEvent?(.addTrackRequested(m)) }
        case .clientLeave(let m):
            if m.participantId == participantId {
                Self.wsClose(connection, reason: "Left")
            }
        default:
            break
        }
    }
}

// MARK: - together/TogetherOnlineHost.kt (409)

enum OTAppTogetherOnlineHostState: Hashable {
    case idle
    case connecting
    case connected(wsUrl: String, sessionId: String, hostParticipantId: String)
}

@MainActor
final class OTAppTogetherOnlineHost: ObservableObject {
    let sessionId: String
    private let sessionKey: String
    private let hostId: String
    private let hostDisplayName: String
    private var settings: OTAppTogetherRoomSettings
    private let clientId: String
    private let normalizedBearerToken: String?
    private var socket: URLSessionWebSocketTask?
    private var hostParticipantId: String?

    private final class Guest {
        let participantId: String; let clientId: String; let name: String
        var pending: Bool
        init(participantId: String, clientId: String, name: String, pending: Bool) {
            self.participantId = participantId; self.clientId = clientId
            self.name = name; self.pending = pending
        }
    }
    private var guests: [String: Guest] = [:]
    private var guestOrder: [String] = []
    private var lastParticipants: [OTAppTogetherParticipant] = []
    var onEvent: ((OTAppTogetherServerEvent) -> Void)?
    private(set) var lastConnectError: String?

    init(sessionId: String, sessionKey: String, hostId: String,
         hostDisplayName: String, initialSettings: OTAppTogetherRoomSettings,
         clientId: String = UUID().uuidString, bearerToken: String? = nil) {
        self.sessionId = sessionId
        self.sessionKey = sessionKey
        self.hostId = hostId
        self.hostDisplayName = hostDisplayName
        self.settings = initialSettings
        let trimmed = clientId.trimmingCharacters(in: .whitespaces)
        self.clientId = String((trimmed.isEmpty ? UUID().uuidString : trimmed).prefix(64))
        let token = bearerToken?.trimmingCharacters(in: .whitespaces)
        self.normalizedBearerToken = (token?.isEmpty == false) ? token : nil
    }

    func connect(wsUrl: String) async -> Bool {
        await disconnect()
        hostParticipantId = nil
        guests.removeAll(); guestOrder.removeAll()
        lastParticipants = []
        let trimmed = wsUrl.trimmingCharacters(in: .whitespaces)
        var seen = Set<String>()
        let urls = [trimmed, OTAppTogetherClient.alternateWebSocketSchemeOrNull(trimmed)]
            .compactMap { $0 }.filter { seen.insert($0).inserted }
        var lastError: Error?
        for candidate in urls {
            do {
                guard let url = URL(string: candidate) else {
                    throw OTAppTogetherOnlineApiException(
                        message: "Invalid server websocket URL")
                }
                var req = URLRequest(url: url)
                req.timeoutInterval = 15
                if let token = normalizedBearerToken {
                    req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                }
                let task = URLSession.shared.webSocketTask(with: req)
                socket = task
                task.resume()
                try await withCheckedThrowingContinuation {
                    (cont: CheckedContinuation<Void, Error>) in
                    task.sendPing { error in
                        if let error { cont.resume(throwing: error) } else { cont.resume() }
                    }
                }
                try await sendMessage(.clientHello(OTAppClientHello(
                    protocolVersion: OTAppTogetherProtocolVersion,
                    sessionId: sessionId, sessionKey: sessionKey, clientId: clientId,
                    displayName: hostDisplayName.trimmingCharacters(in: .whitespaces))))
                lastConnectError = nil
                await runLoop()
                return true
            } catch {
                if error is CancellationError { return false }
                lastError = error
            }
        }
        lastConnectError = connectionFailureMessage(lastError)
        return false
    }

    private func connectionFailureMessage(_ error: Error?) -> String {
        let raw = (error as? LocalizedError)?.errorDescription?
            .trimmingCharacters(in: .whitespaces) ?? ""
        var reason: String?
        if let urlError = error as? URLError {
            switch urlError.code {
            case .dnsLookupFailed, .cannotFindHost: reason = "Server not found"
            case .cannotConnectToHost: reason = "Connection refused"
            case .timedOut: reason = "Connection timed out"
            case .secureConnectionFailed, .serverCertificateUntrusted:
                reason = "Secure connection failed"
            case .badURL:
                if raw.lowercased().contains("ws") && raw.lowercased().contains("scheme") {
                    reason = "Invalid server websocket URL"
                }
            default: break
            }
        }
        let detail = reason ?? (raw.isEmpty ? nil : raw)
        return detail == nil ? "Connection failed" : "Connection failed: \(detail!)"
    }

    func disconnect() async {
        socket?.cancel(with: .normalClosure, reason: Data("Disconnect".utf8))
        socket = nil
        hostParticipantId = nil
        guests.removeAll(); guestOrder.removeAll()
        lastParticipants = []
    }

    func currentParticipants() -> [OTAppTogetherParticipant] { lastParticipants }
    func currentSettings() -> OTAppTogetherRoomSettings { settings }
    func updateSettings(_ newSettings: OTAppTogetherRoomSettings) { settings = newSettings }

    private func sendMessage(_ message: OTAppTogetherMessage) async throws {
        guard let socket else { return }
        try await socket.send(.string(OTAppTogetherJson.encode(message)))
    }
    private func sendQuiet(_ message: OTAppTogetherMessage) {
        Task { try? await sendMessage(message) }
    }

    func approveParticipant(participantId: String, approved: Bool) async {
        guard let guest = guests[participantId], guest.pending else { return }
        if !approved {
            sendQuiet(.joinDecision(OTAppJoinDecision(
                sessionId: sessionId, participantId: participantId, approved: false)))
            guests.removeValue(forKey: participantId)
            guestOrder.removeAll { $0 == participantId }
            rebuildParticipantsSnapshot()
            return
        }
        guest.pending = false
        sendQuiet(.joinDecision(OTAppJoinDecision(
            sessionId: sessionId, participantId: participantId, approved: true)))
        onEvent?(.participantJoined(OTAppTogetherParticipant(
            id: participantId, name: guest.name, isHost: false,
            isPending: false, isConnected: true)))
        rebuildParticipantsSnapshot()
    }

    func kickParticipant(participantId: String, reason: String?) async {
        guard guests[participantId] != nil else { return }
        sendQuiet(.kick(OTAppKickParticipant(sessionId: sessionId,
                                             participantId: participantId, reason: reason)))
        guests.removeValue(forKey: participantId)
        guestOrder.removeAll { $0 == participantId }
        rebuildParticipantsSnapshot()
    }

    func banParticipant(participantId: String, reason: String?) async {
        guard guests[participantId] != nil else { return }
        sendQuiet(.ban(OTAppBanParticipant(sessionId: sessionId,
                                           participantId: participantId, reason: reason)))
        guests.removeValue(forKey: participantId)
        guestOrder.removeAll { $0 == participantId }
        rebuildParticipantsSnapshot()
    }

    func broadcastRoomState(_ state: OTAppTogetherRoomState) async {
        rebuildParticipantsSnapshot()
        var roomState = state
        roomState.hostId = hostId
        roomState.settings = settings
        roomState.participants = lastParticipants
        sendQuiet(.roomState(OTAppRoomStateMessage(state: roomState)))
    }

    private func rebuildParticipantsSnapshot() {
        let host = OTAppTogetherParticipant(id: hostId, name: hostDisplayName,
                                            isHost: true, isPending: false,
                                            isConnected: true)
        let guestList = guestOrder.compactMap { guests[$0] }
            .sorted { $0.name.lowercased() < $1.name.lowercased() }
            .map { OTAppTogetherParticipant(id: $0.participantId, name: $0.name,
                                            isHost: false, isPending: $0.pending,
                                            isConnected: true) }
        lastParticipants = [host] + guestList
    }

    private func upsertGuest(_ guest: Guest) {
        if guests[guest.participantId] == nil { guestOrder.append(guest.participantId) }
        guests[guest.participantId] = guest
    }

    private func runLoop() async {
        guard let socket else { return }
        loop: while true {
            let frame: URLSessionWebSocketTask.Message
            do { frame = try await socket.receive() } catch { break loop }
            guard case .string(let text) = frame else { continue }
            guard let message = OTAppTogetherJson.decodeMessage(text) else {
                onEvent?(.error(message: "Failed to decode message", fatal: false))
                continue
            }
            switch message {
            case .serverWelcome(let m):
                if m.sessionId == sessionId {
                    hostParticipantId = m.participantId
                    settings = m.settings
                }
            case .joinRequest(let m):
                if m.sessionId == sessionId {
                    var participant = m.participant
                    participant.isHost = false
                    participant.isConnected = true
                    participant.isPending = true
                    upsertGuest(Guest(participantId: participant.id, clientId: "",
                                      name: participant.name, pending: true))
                    rebuildParticipantsSnapshot()
                    onEvent?(.joinRequested(participant))
                }
            case .participantJoined(let m):
                if m.sessionId == sessionId {
                    var participant = m.participant
                    participant.isHost = false
                    participant.isConnected = true
                    participant.isPending = false
                    upsertGuest(Guest(participantId: participant.id, clientId: "",
                                      name: participant.name, pending: false))
                    rebuildParticipantsSnapshot()
                    onEvent?(.participantJoined(participant))
                }
            case .participantLeft(let m):
                if m.sessionId == sessionId {
                    guests.removeValue(forKey: m.participantId)
                    guestOrder.removeAll { $0 == m.participantId }
                    rebuildParticipantsSnapshot()
                    onEvent?(.participantLeft(participantId: m.participantId,
                                               reason: m.reason))
                }
            case .controlRequest(let m):
                if m.sessionId == sessionId { onEvent?(.controlRequested(m)) }
            case .addTrackRequest(let m):
                if m.sessionId == sessionId { onEvent?(.addTrackRequested(m)) }
            case .serverError(let m):
                onEvent?(.error(message: m.message))
            default:
                break
            }
        }
        hostParticipantId = nil
        guests.removeAll(); guestOrder.removeAll()
        lastParticipants = []
        socket.cancel(with: .normalClosure, reason: Data("Disconnected".utf8))
    }
}

// MARK: - spotify/SpotifyLibraryRepository.kt (345)

struct OTAppSpotifyAccountSession: Hashable {
    var isAuthenticated: Bool = false
    var accountName: String = ""
    var accountAvatarUrl: String? = nil
}

@MainActor
final class OTAppSpotifyLibraryRepository: ObservableObject {
    static let shared = OTAppSpotifyLibraryRepository()
    @Published private(set) var playlists: [OTSpotifyPlaylist] = []
    @Published private(set) var isRefreshing: Bool = false
    @Published private(set) var errorMessage: String?

    private let defaults: UserDefaults
    private static let tokenExpiryGraceMs: Int64 = 60_000
    // PreferenceKeys.kt exact key strings.
    private enum Key {
        static let spDc = "spotify_sp_dc"
        static let spKey = "spotify_sp_key"
        static let accessToken = "spotify_access_token"
        static let accessTokenExpiresAt = "spotify_access_token_expires_at"
        static let accountName = "spotify_account_name"
        static let accountAvatarUrl = "spotify_account_avatar_url"
        static let playlistsCache = "spotify_library_playlists_cache"
    }

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func restoreCachedPlaylists() async {
        if !playlists.isEmpty { return }
        let cached = defaults.string(forKey: Key.playlistsCache) ?? ""
        if cached.isEmpty { return }
        do {
            playlists = try JSONDecoder().decode(
                [OTSpotifyPlaylist].self, from: Data(cached.utf8))
        } catch {
            defaults.removeObject(forKey: Key.playlistsCache)
        }
    }

    func restoreSession() async -> OTAppSpotifyAccountSession {
        let token = defaults.string(forKey: Key.accessToken) ?? ""
        let expiresAt = Int64(defaults.integer(forKey: Key.accessTokenExpiresAt))
        let accountName = defaults.string(forKey: Key.accountName) ?? ""
        let avatarUrl = defaults.string(forKey: Key.accountAvatarUrl)
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        if !token.isEmpty && expiresAt > nowMs + Self.tokenExpiryGraceMs {
            OTSpotify.accessToken = token
            return OTAppSpotifyAccountSession(isAuthenticated: true,
                                              accountName: accountName,
                                              accountAvatarUrl: avatarUrl)
        }
        let spDc = defaults.string(forKey: Key.spDc) ?? ""
        if spDc.isEmpty { return OTAppSpotifyAccountSession() }
        do {
            try await refreshAccessToken(spDc: spDc,
                                         spKey: defaults.string(forKey: Key.spKey) ?? "")
            return OTAppSpotifyAccountSession(
                isAuthenticated: true,
                accountName: defaults.string(forKey: Key.accountName) ?? "",
                accountAvatarUrl: defaults.string(forKey: Key.accountAvatarUrl))
        } catch {
            return OTAppSpotifyAccountSession()
        }
    }

    func connectWithCookies(spDc: String, spKey: String) async throws
        -> OTAppSpotifyAccountSession {
        defaults.set(spDc, forKey: Key.spDc)
        defaults.removeObject(forKey: Key.playlistsCache)
        if !spKey.isEmpty {
            defaults.set(spKey, forKey: Key.spKey)
        } else {
            defaults.removeObject(forKey: Key.spKey)
        }
        playlists = []
        errorMessage = nil
        try await refreshAccessToken(spDc: spDc, spKey: spKey)
        return OTAppSpotifyAccountSession(
            isAuthenticated: true,
            accountName: defaults.string(forKey: Key.accountName) ?? "",
            accountAvatarUrl: defaults.string(forKey: Key.accountAvatarUrl))
    }

    func logout() async {
        for key in [Key.spDc, Key.spKey, Key.accessToken, Key.accessTokenExpiresAt,
                    Key.accountName, Key.accountAvatarUrl, Key.playlistsCache] {
            defaults.removeObject(forKey: key)
        }
        playlists = []
        errorMessage = nil
        OTSpotify.accessToken = nil
        // clearWebAuthSession(context): no iOS WebView cookie jar to clear here;
        // WKWebsiteDataStore removal belongs to the login screen.
    }

    @discardableResult
    func refreshPlaylists() async -> [OTSpotifyPlaylist] {
        isRefreshing = true
        errorMessage = nil
        defer { isRefreshing = false }
        do {
            try await ensureAuthenticated()
            await refreshProfile()
            let loaded = try await fetchAllPlaylists()
            playlists = loaded
            if let data = try? JSONEncoder().encode(loaded) {
                defaults.set(String(data: data, encoding: .utf8), forKey: Key.playlistsCache)
            }
            return loaded
        } catch {
            errorMessage = error.localizedDescription
            return playlists
        }
    }

    func playlist(_ playlistId: String) async throws -> OTSpotifyPlaylist {
        try await ensureAuthenticated()
        return try await spotifyCallWithTokenRetry {
            try await OTSpotify.playlist(playlistId: playlistId).get()
        }
    }

    func playlistTracks(_ playlistId: String) async throws -> [OTSpotifyTrack] {
        try await ensureAuthenticated()
        var tracks: [OTSpotifyTrack] = []
        var offset = 0
        let limit = 50
        while true {
            let page = try await spotifyCallWithTokenRetry {
                try await OTSpotify.playlistTracks(
                    playlistId: playlistId, limit: limit, offset: offset).get()
            }
            if page.items.isEmpty { break }
            tracks += page.items.compactMap { item in
                guard let track = item.track, !track.isLocal else { return nil }
                return track
            }
            offset += page.items.count
            if offset >= page.total || page.items.count < limit { break }
        }
        return tracks
    }

    private func ensureAuthenticated() async throws {
        let token = defaults.string(forKey: Key.accessToken) ?? ""
        let expiresAt = Int64(defaults.integer(forKey: Key.accessTokenExpiresAt))
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        if !token.isEmpty && expiresAt > nowMs + Self.tokenExpiryGraceMs {
            OTSpotify.accessToken = token
            return
        }
        let spDc = defaults.string(forKey: Key.spDc) ?? ""
        if spDc.isEmpty {
            throw OTAppTogetherOnlineApiException(message: "Spotify is not connected")
        }
        try await refreshAccessToken(spDc: spDc,
                                     spKey: defaults.string(forKey: Key.spKey) ?? "")
    }

    private func refreshAccessToken(spDc: String, spKey: String) async throws {
        let token = try await OTSpotifyAuth.fetchAccessToken(spDc: spDc, spKey: spKey).get()
        OTSpotify.accessToken = token.accessToken
        defaults.set(token.accessToken, forKey: Key.accessToken)
        defaults.set(Int(token.accessTokenExpirationTimestampMs),
                     forKey: Key.accessTokenExpiresAt)
        await refreshProfile()
    }

    private func refreshProfile() async {
        if case .success(let user) = await OTSpotify.me() {
            defaults.set(user.displayName ?? "", forKey: Key.accountName)
            if let url = user.images.first?.url {
                defaults.set(url, forKey: Key.accountAvatarUrl)
            } else {
                defaults.removeObject(forKey: Key.accountAvatarUrl)
            }
        }
    }

    private func fetchAllPlaylists() async throws -> [OTSpotifyPlaylist] {
        var playlists: [OTSpotifyPlaylist] = []
        var offset = 0
        let limit = 50
        while true {
            let page = try await spotifyCallWithTokenRetry {
                try await OTSpotify.myPlaylists(limit: limit, offset: offset).get()
            }
            if page.items.isEmpty { break }
            for playlist in page.items {
                if playlist.tracks?.total != nil {
                    playlists.append(playlist)
                } else if let count = await playlistTrackCount(playlist.id) {
                    var copy = playlist
                    copy.tracks = OTSpotifyPlaylistTracksRef(total: count)
                    playlists.append(copy)
                } else {
                    playlists.append(playlist)
                }
            }
            offset += page.items.count
            if offset >= page.total || page.items.count < limit { break }
        }
        return playlists
    }

    private func playlistTrackCount(_ playlistId: String) async -> Int? {
        do {
            return try await spotifyCallWithTokenRetry {
                try await OTSpotify.playlistTracks(
                    playlistId: playlistId, limit: 1, offset: 0).get()
            }.total
        } catch {
            return nil
        }
    }

    private func spotifyCallWithTokenRetry<T>(_ block: () async throws -> T) async throws -> T {
        do {
            return try await block()
        } catch {
            guard (error as? OTSpotify.SpotifyException)?.statusCode == 401 else {
                throw error
            }
            let spDc = defaults.string(forKey: Key.spDc) ?? ""
            if spDc.isEmpty { throw error }
            try await refreshAccessToken(
                spDc: spDc, spKey: defaults.string(forKey: Key.spKey) ?? "")
            return try await block()
        }
    }
}

// MARK: - spotify/SpotifyPlaybackResolver.kt (107)

/// MediaMetadata equivalent fields used by the resolver (models/MediaMetadata.kt).
struct OTAppMediaMetadata: Hashable {
    var id: String
    var title: String
    var artists: [ArtistRef]
    var album: ArtistRef?
    var duration: Int
    var thumbnailUrl: String?
    var explicit: Bool
    var spotifyTrackId: String?
    func toSongItem() -> SongItem {
        SongItem(id: id, title: title, artists: artists, album: album,
                 duration: duration > 0 ? duration : nil,
                 thumbnailURL: thumbnailUrl.flatMap(URL.init(string:)),
                 explicit: explicit)
    }
}

enum OTAppSpotifyPlaybackResolver {
    private static let minMatchThreshold = 0.35
    private static let cacheMaxSize = 512
    private static let lock = NSLock()
    private static var cache: [String: OTAppMediaMetadata] = [:]
    private static var cacheOrder: [String] = []   // access-order LRU

    private static func cacheGet(_ id: String) -> OTAppMediaMetadata? {
        lock.lock(); defer { lock.unlock() }
        guard let value = cache[id] else { return nil }
        cacheOrder.removeAll { $0 == id }
        cacheOrder.append(id)
        return value
    }
    private static func cachePut(_ id: String, _ value: OTAppMediaMetadata) {
        lock.lock(); defer { lock.unlock() }
        cache[id] = value
        cacheOrder.removeAll { $0 == id }
        cacheOrder.append(id)
        while cache.count > cacheMaxSize, let eldest = cacheOrder.first {
            cacheOrder.removeFirst()
            cache.removeValue(forKey: eldest)
        }
    }

    static func resolveToSongItem(_ track: OTSpotifyTrack) async -> SongItem? {
        await resolveToMetadata(track)?.toSongItem()
    }

    static func resolveToMetadata(_ track: OTSpotifyTrack) async -> OTAppMediaMetadata? {
        if let cached = cacheGet(track.id) { return cached }

        let query = OTSpotifyMapper.buildSearchQuery(track)
        var candidates: [SongItem] = []
        if let sections = try? await InnerTube.shared.search(query: query, filter: .songs) {
            var seen = Set<String>()
            candidates = sections.flatMap(\.items).compactMap { item -> SongItem? in
                guard case .song(let song) = item, seen.insert(song.id).inserted
                else { return nil }
                return song
            }
        }
        if candidates.isEmpty {
            // Kotlin falls back to searchSummary; iOS InnerTube has no summary
            // surface, so retry unfiltered search (same candidate pool intent).
            if let sections = try? await InnerTube.shared.search(query: query, filter: .all) {
                var seen = Set<String>()
                candidates = sections.flatMap(\.items).compactMap { item -> SongItem? in
                    guard case .song(let song) = item, seen.insert(song.id).inserted
                    else { return nil }
                    return song
                }
            }
        }
        if candidates.isEmpty { return nil }

        let precomputed = OTSpotifyMapper.precompute(
            title: track.name,
            artist: track.artists.map(\.name).joined(separator: " "),
            durationMs: track.durationMs)
        var best: SongItem?
        var bestScore = -Double.infinity
        for candidate in candidates {
            let score = OTSpotifyMapper.matchScorePrecomputed(
                precomputed, candidateTitle: candidate.title,
                candidateArtist: candidate.artists.map(\.name).joined(separator: " "),
                candidateDurationSec: candidate.duration)
            if score > bestScore { bestScore = score; best = candidate }
        }
        guard let best, bestScore >= minMatchThreshold else { return nil }

        let metadata = OTAppMediaMetadata(
            id: best.id, title: best.title, artists: best.artists,
            album: track.album.map { ArtistRef(id: $0.id, name: $0.name) } ?? best.album,
            duration: track.durationMs > 0 ? track.durationMs / 1000 : (best.duration ?? -1),
            thumbnailUrl: OTSpotifyMapper.getTrackThumbnail(track)
                ?? best.thumbnailURL?.absoluteString,
            explicit: track.explicit || best.explicit,
            spotifyTrackId: track.id.isEmpty ? nil : track.id)
        cachePut(track.id, metadata)
        return metadata
    }
}

// MARK: - spotify/SpotifyPlaylistQueue.kt (145)

final class OTAppSpotifyPlaylistQueue {
    private let playlistId: String
    private let title: String?
    private let initialTracks: [OTSpotifyTrack]
    private let startIndex: Int
    let preloadItem: OTAppMediaMetadata?
    private var allTracks: [OTSpotifyTrack] = []
    private var resolveOffset = 0
    private var apiFetchOffset = 0
    private var apiTotal = 0
    private var apiHasMore = true

    private static let spotifyPageSize = 50
    private static let resolveBatchSize = 20

    struct Status {
        var title: String?
        var items: [SongItem]
        var mediaItemIndex: Int
    }

    init(playlistId: String, title: String? = nil,
         initialTracks: [OTSpotifyTrack] = [], startIndex: Int = 0,
         preloadItem: OTAppMediaMetadata? = nil) {
        self.playlistId = playlistId
        self.title = title
        self.initialTracks = initialTracks
        self.startIndex = startIndex
        self.preloadItem = preloadItem
    }

    func getInitialStatus() async throws -> Status {
        if !initialTracks.isEmpty {
            allTracks += initialTracks
            apiTotal = initialTracks.count
            apiFetchOffset = apiTotal
            apiHasMore = false
        } else {
            try await fetchNextApiPage()
        }
        while startIndex >= allTracks.count && apiHasMore {
            try await fetchNextApiPage()
        }
        if allTracks.isEmpty {
            return Status(title: title, items: [], mediaItemIndex: 0)
        }
        let targetIndex = min(max(startIndex, 0), allTracks.count - 1)
        let batchStart = targetIndex > 0 ? targetIndex : 0
        let batchEnd = min(allTracks.count, batchStart + Self.resolveBatchSize)
        var resolvedEntries = await resolveTrackEntries(
            Array(allTracks[batchStart..<batchEnd]))
        var resolvedItems = resolvedEntries.map(\.1)
        resolveOffset = batchEnd
        if resolvedItems.isEmpty && batchEnd < allTracks.count {
            resolvedEntries = await resolveTrackEntries(
                Array(allTracks[batchEnd..<allTracks.count]))
            resolvedItems = resolvedEntries.map(\.1)
            resolveOffset = allTracks.count
        }
        if resolvedItems.isEmpty {
            return Status(title: title, items: [], mediaItemIndex: 0)
        }
        return Status(title: title, items: resolvedItems, mediaItemIndex: 0)
    }

    func hasNextPage() -> Bool { resolveOffset < allTracks.count || apiHasMore }

    func nextPage() async throws -> [SongItem] {
        if resolveOffset >= allTracks.count && apiHasMore {
            try await fetchNextApiPage()
        }
        if resolveOffset >= allTracks.count { return [] }
        let end = min(resolveOffset + Self.resolveBatchSize, allTracks.count)
        let batch = Array(allTracks[resolveOffset..<end])
        resolveOffset = end
        return await resolveTracks(batch)
    }

    private func resolveTracks(_ tracks: [OTSpotifyTrack]) async -> [SongItem] {
        await resolveTrackEntries(tracks).map(\.1)
    }

    private func resolveTrackEntries(_ tracks: [OTSpotifyTrack]) async -> [(Int, SongItem)] {
        var out: [(Int, SongItem)] = []
        var chunkIndex = 0
        while chunkIndex * Self.resolveBatchSize < tracks.count {
            let start = chunkIndex * Self.resolveBatchSize
            let chunk = Array(tracks[start..<min(start + Self.resolveBatchSize, tracks.count)])
            let resolvedChunk: [(Int, SongItem)] = await withTaskGroup(
                of: (Int, SongItem)?.self
            ) { group in
                for (index, track) in chunk.enumerated() {
                    group.addTask {
                        guard let item = await OTAppSpotifyPlaybackResolver
                            .resolveToSongItem(track) else { return nil }
                        return (start + index, item)
                    }
                }
                var collected: [(Int, SongItem)] = []
                for await entry in group { if let entry { collected.append(entry) } }
                return collected.sorted { $0.0 < $1.0 }
            }
            out += resolvedChunk
            chunkIndex += 1
        }
        return out
    }

    private func fetchNextApiPage() async throws {
        if !apiHasMore { return }
        let result = try await OTSpotify.playlistTracks(
            playlistId: playlistId, limit: Self.spotifyPageSize,
            offset: apiFetchOffset).get()
        apiTotal = result.total
        let fetched = result.items.compactMap { item -> OTSpotifyTrack? in
            guard let track = item.track, !track.isLocal else { return nil }
            return track
        }
        allTracks += fetched
        apiFetchOffset += result.items.count
        apiHasMore = apiFetchOffset < apiTotal
    }
}

// MARK: - spotify/SpotifyDownloadManager.kt (211)

struct OTAppPlaylistDownloadProgress: Hashable {
    var playlistId: String
    var isDownloading: Bool = false
    var totalCount: Int = 0
    var processedCount: Int = 0
    var successCount: Int = 0
    var failedCount: Int = 0
}

@MainActor
final class OTAppSpotifyDownloadManager: ObservableObject {
    static let shared = OTAppSpotifyDownloadManager()
    @Published private(set) var downloadStates: [String: OTAppPlaylistDownloadProgress] = [:]
    private var downloadTasks: [String: Task<Void, Never>] = [:]
    /// Toast equivalent (Android Toast.makeText).
    var onToast: ((String) -> Void)?
    /// database.transaction { insert(metadata) } + syncOfflineAssets hook.
    var onInsertMetadata: ((OTAppMediaMetadata) -> Void)?

    func isPlaylistDownloading(_ playlistId: String) -> Bool {
        downloadStates[playlistId]?.isDownloading == true
    }
    func getProgress(_ playlistId: String) -> OTAppPlaylistDownloadProgress? {
        downloadStates[playlistId]
    }

    func downloadAllTracks(playlistId: String, tracks: [OTSpotifyTrack]) {
        if tracks.isEmpty || isPlaylistDownloading(playlistId) { return }
        downloadTasks[playlistId]?.cancel()
        let task = Task { [weak self] in
            guard let self else { return }
            self.downloadStates[playlistId] = OTAppPlaylistDownloadProgress(
                playlistId: playlistId, isDownloading: true, totalCount: tracks.count)
            self.onToast?("Downloading")
            // Kotlin: Semaphore(4) around resolve, sequential forEach otherwise.
            var successCount = 0
            var failedCount = 0
            var processedCount = 0
            for track in tracks {
                if Task.isCancelled { break }
                if let metadata = await OTAppSpotifyPlaybackResolver
                    .resolveToMetadata(track) {
                    self.onInsertMetadata?(metadata)
                    await DownloadManager.shared.download(metadata.toSongItem())
                    successCount += 1
                } else {
                    failedCount += 1
                }
                processedCount += 1
                if var cur = self.downloadStates[playlistId] {
                    cur.processedCount = processedCount
                    cur.successCount = successCount
                    cur.failedCount = failedCount
                    self.downloadStates[playlistId] = cur
                }
            }
            if var cur = self.downloadStates[playlistId] {
                cur.isDownloading = false
                cur.processedCount = processedCount
                cur.successCount = successCount
                cur.failedCount = failedCount
                self.downloadStates[playlistId] = cur
            }
            self.onToast?("Downloaded \(successCount) songs"
                          + (failedCount > 0 ? " (\(failedCount) failed)" : ""))
        }
        downloadTasks[playlistId] = task
    }

    func cancelDownloads(_ playlistId: String) {
        downloadTasks[playlistId]?.cancel()
        downloadTasks.removeValue(forKey: playlistId)
        if var cur = downloadStates[playlistId] {
            cur.isDownloading = false
            downloadStates[playlistId] = cur
        }
    }

    func downloadSingleTrack(_ track: OTSpotifyTrack,
                             onComplete: ((OTAppMediaMetadata?) -> Void)? = nil) {
        Task { [weak self] in
            let metadata = await OTAppSpotifyPlaybackResolver.resolveToMetadata(track)
            if let metadata {
                self?.onInsertMetadata?(metadata)
                await DownloadManager.shared.download(metadata.toSongItem())
            }
            onComplete?(metadata)
        }
    }
}

// MARK: - spotify/SpotifyLibraryViewModel.kt (47)

@MainActor
final class OTAppSpotifyLibraryViewModel: ObservableObject {
    private let repository: OTAppSpotifyLibraryRepository
    private var cancellables: Set<AnyCancellable> = []
    @Published private(set) var playlists: [OTSpotifyPlaylist] = []
    @Published private(set) var isRefreshing: Bool = false
    @Published private(set) var errorMessage: String?

    init(repository: OTAppSpotifyLibraryRepository = .shared) {
        self.repository = repository
        repository.$playlists.assign(to: &$playlists)
        repository.$isRefreshing.assign(to: &$isRefreshing)
        repository.$errorMessage.assign(to: &$errorMessage)
        Task { await repository.restoreCachedPlaylists() }
    }

    func refreshPlaylists() {
        Task { await repository.refreshPlaylists() }
    }
}

// MARK: - spotify/SpotifyPlaylistViewModel.kt (124)

struct OTAppSpotifyPlaylistUiState {
    var playlist: OTSpotifyPlaylist? = nil
    var tracks: [OTSpotifyTrack] = []
    var isLoading: Bool = false
    var isDownloading: Bool = false
    var downloadedCount: Int = 0
    var totalDownloadCount: Int = 0
    var errorMessage: String? = nil
}

@MainActor
final class OTAppSpotifyPlaylistViewModel: ObservableObject {
    let playlistId: String
    private let repository: OTAppSpotifyLibraryRepository
    private let downloadManager: OTAppSpotifyDownloadManager
    @Published private(set) var uiState = OTAppSpotifyPlaylistUiState(isLoading: true)
    private var cancellables: Set<AnyCancellable> = []

    init(playlistId: String,
         repository: OTAppSpotifyLibraryRepository = .shared,
         downloadManager: OTAppSpotifyDownloadManager = .shared) {
        self.playlistId = playlistId
        self.repository = repository
        self.downloadManager = downloadManager
        reload()
        downloadManager.$downloadStates
            .sink { [weak self] states in
                guard let self, let progress = states[self.playlistId] else { return }
                self.uiState.isDownloading = progress.isDownloading
                self.uiState.downloadedCount = progress.processedCount
                self.uiState.totalDownloadCount = progress.totalCount
            }
            .store(in: &cancellables)
    }

    func reload() {
        if playlistId.isEmpty {
            uiState = OTAppSpotifyPlaylistUiState(errorMessage: "Missing Spotify playlist")
            return
        }
        Task { [weak self] in
            guard let self else { return }
            self.uiState = OTAppSpotifyPlaylistUiState(isLoading: true)
            do {
                let playlist = try await self.repository.playlist(self.playlistId)
                let tracks = try await self.repository.playlistTracks(self.playlistId)
                self.uiState = OTAppSpotifyPlaylistUiState(
                    playlist: playlist, tracks: tracks, isLoading: false)
            } catch {
                self.uiState.isLoading = false
                self.uiState.errorMessage = error.localizedDescription
            }
        }
    }

    func downloadAllTracks() {
        let currentTracks = uiState.tracks
        if currentTracks.isEmpty { return }
        downloadManager.downloadAllTracks(playlistId: playlistId, tracks: currentTracks)
    }

    func downloadSingleTrack(_ track: OTSpotifyTrack,
                             onComplete: ((OTAppMediaMetadata?) -> Void)? = nil) {
        downloadManager.downloadSingleTrack(track, onComplete: onComplete)
    }

    func cancelDownloads() {
        downloadManager.cancelDownloads(playlistId)
    }
}

// MARK: - spotify/SpotifyAccountViewModel.kt (143)

struct OTAppSpotifyAccountUiState {
    var isAuthenticated: Bool = false
    var accountName: String = ""
    var accountAvatarUrl: String? = nil
    var playlistCount: Int = 0
    var isLoading: Bool = false
    var errorMessage: String? = nil
}

@MainActor
final class OTAppSpotifyAccountViewModel: ObservableObject {
    private let repository: OTAppSpotifyLibraryRepository
    @Published private(set) var uiState = OTAppSpotifyAccountUiState(isLoading: true)

    init(repository: OTAppSpotifyLibraryRepository = .shared) {
        self.repository = repository
        restoreSession()
    }

    func restoreSession() {
        Task { [weak self] in
            guard let self else { return }
            let session = await self.repository.restoreSession()
            self.uiState.isAuthenticated = session.isAuthenticated
            self.uiState.accountName = session.accountName
            self.uiState.accountAvatarUrl = session.accountAvatarUrl
            self.uiState.isLoading = false
            if session.isAuthenticated { self.reloadPlaylists() }
        }
    }

    func connectWithCookies(spDc: String, spKey: String) {
        if spDc.isEmpty { return }
        Task { [weak self] in
            guard let self else { return }
            self.uiState.isLoading = true
            self.uiState.errorMessage = nil
            do {
                let session = try await self.repository.connectWithCookies(
                    spDc: spDc, spKey: spKey)
                self.uiState.isAuthenticated = true
                self.uiState.accountName = session.accountName
                self.uiState.accountAvatarUrl = session.accountAvatarUrl
                self.uiState.isLoading = false
                self.reloadPlaylists()
            } catch {
                self.uiState.isLoading = false
                self.uiState.errorMessage = error.localizedDescription
            }
        }
    }

    func reloadPlaylists() {
        if uiState.isLoading { return }
        Task { [weak self] in
            guard let self else { return }
            self.uiState.isLoading = true
            self.uiState.errorMessage = nil
            let playlists = await self.repository.refreshPlaylists()
            self.uiState.isLoading = false
            self.uiState.playlistCount = playlists.count
            self.uiState.errorMessage = self.repository.errorMessage
        }
    }

    func logout() {
        if uiState.isLoading { return }
        Task { [weak self] in
            guard let self else { return }
            self.uiState.isLoading = true
            self.uiState.errorMessage = nil
            await self.repository.logout()
            self.uiState = OTAppSpotifyAccountUiState()
        }
    }

    func dismissError() {
        uiState.errorMessage = nil
    }
}

// MARK: - ai/MicDeviceManager.kt (105)

struct OTAppMicInputOption: Hashable, Identifiable {
    var id: Int   // -1 for Auto / Default (iOS: hash of port uid, see below)
    var label: String
    var typeLabel: String
    var isBluetooth: Bool = false
    var portUID: String? = nil
}

@MainActor
final class OTAppMicDeviceManager: ObservableObject {
    static let shared = OTAppMicDeviceManager()
    @Published private(set) var availableMics: [OTAppMicInputOption] = []
    @Published private(set) var activeMicLabel: String = "Auto (Default)"

    @discardableResult
    func refreshMics(preferredId: Int = -1) -> [OTAppMicInputOption] {
        let session = AVAudioSession.sharedInstance()
        let inputs = session.availableInputs ?? []
        var options = [OTAppMicInputOption(id: -1, label: "Auto (System Default)",
                                           typeLabel: "Auto")]
        var seenLabels = Set<String>()
        for dev in inputs {
            let typeName: String
            let isBt: Bool
            switch dev.portType {
            case .builtInMic: typeName = "Phone Mic"; isBt = false
            case .bluetoothHFP: typeName = "Bluetooth Mic"; isBt = true
            case .bluetoothLE: typeName = "BLE Earbuds"; isBt = true
            case .headsetMic: typeName = "Wired Headset Mic"; isBt = false
            case .usbAudio: typeName = "USB Mic"; isBt = false
            default: continue
            }
            let rawName = dev.portName.trimmingCharacters(in: .whitespaces)
            let label = (!rawName.isEmpty
                         && rawName.lowercased() != UIDeviceModelName.lowercased())
                ? "\(typeName) (\(rawName))" : typeName
            if seenLabels.insert(label).inserted {
                options.append(OTAppMicInputOption(
                    id: abs(dev.uid.hashValue % 1_000_000), label: label,
                    typeLabel: typeName, isBluetooth: isBt, portUID: dev.uid))
            }
        }
        availableMics = options
        let chosen = options.first { $0.id == preferredId }
        if let chosen, chosen.id != -1 {
            activeMicLabel = chosen.label
        } else if let bt = options.first(where: { $0.isBluetooth }) {
            activeMicLabel = bt.label
        } else {
            activeMicLabel = options.first(where: { $0.id != -1 })?.label ?? "Phone Mic"
        }
        return options
    }

    private var UIDeviceModelName: String {
        // Build.MODEL equivalent; iOS exposes no marketing name without a table.
        ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "iPhone"
    }

    func applyPreferredMic(preferredId: Int) {
        let session = AVAudioSession.sharedInstance()
        let options = refreshMics(preferredId: preferredId)
        // Android setCommunicationDevice / Bluetooth SCO forcing has no iOS
        // equivalent; setPreferredInput is the closest supported control.
        if preferredId == -1 {
            try? session.setPreferredInput(nil)
        } else if let target = options.first(where: { $0.id == preferredId }),
                  let uid = target.portUID,
                  let port = (session.availableInputs ?? []).first(where: { $0.uid == uid }) {
            try? session.setPreferredInput(port)
        }
        refreshMics(preferredId: preferredId)
    }

    func releaseBluetoothScoIfUnused() {
        try? AVAudioSession.sharedInstance().setPreferredInput(nil)
    }
}

// MARK: - ai/MiniIntentClassifier.kt (130)

struct OTAppMiniPrediction {
    var intent: String
    var score: Double
    var action: OTAppAiAction?
    var reply: String
}

enum OTAppMiniIntentClassifier {
    private static let lock = NSLock()
    private static var cachedPack: [String: Any]?

    private static func loadPack() -> [String: Any]? {
        lock.lock(); defer { lock.unlock() }
        if let cachedPack { return cachedPack }
        let docs = FileManager.default.urls(for: .documentDirectory,
                                            in: .userDomainMask)[0]
        let localFile = docs.appendingPathComponent("opentune-mini-v2.json")
        var raw: String?
        if let attrs = try? FileManager.default.attributesOfItem(atPath: localFile.path),
           let size = attrs[.size] as? Int, size > 1024 {
            raw = try? String(contentsOf: localFile, encoding: .utf8)
        } else if let url = Bundle.main.url(forResource: "opentune-mini-v2",
                                            withExtension: "json") {
            raw = try? String(contentsOf: url, encoding: .utf8)
        }
        guard let raw,
              let parsed = try? JSONSerialization.jsonObject(with: Data(raw.utf8))
                as? [String: Any],
              parsed["idf"] != nil, parsed["centroids"] != nil else { return nil }
        cachedPack = parsed
        return cachedPack
    }

    static func invalidate() {
        lock.lock(); cachedPack = nil; lock.unlock()
    }

    static func tokenize(_ text: String) -> [String] {
        let clean = text.lowercased()
            .replacingOccurrences(of: "[^a-z0-9\\u0900-\\u097F\\s]", with: " ",
                                  options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        if clean.isEmpty { return [] }
        let words = clean.split(separator: " ").map(String.init).filter { !$0.isEmpty }
        var grams: [String] = []
        grams.reserveCapacity(words.count * 3)
        grams.append(contentsOf: words)
        if words.count > 1 {
            for i in 0..<(words.count - 1) { grams.append("\(words[i])_\(words[i + 1])") }
        }
        let joined = Array(words.joined(separator: " "))
        if joined.count >= 3 {
            for i in 0...(joined.count - 3) {
                grams.append("c:" + String(joined[i..<(i + 3)]))
            }
        }
        return grams
    }

    static func predict(_ text: String) -> OTAppMiniPrediction? {
        guard let pack = loadPack(),
              let idfObj = pack["idf"] as? [String: Any],
              let centroidsObj = pack["centroids"] as? [String: Any] else { return nil }
        let tokens = tokenize(text)
        if tokens.isEmpty { return nil }
        var tf: [String: Int] = [:]
        for tok in tokens { tf[tok, default: 0] += 1 }
        var qVec: [String: Double] = [:]
        var qSq = 0.0
        for (tok, cnt) in tf {
            if let idf = (idfObj[tok] as? NSNumber)?.doubleValue {
                let w = (1.0 + log(Double(cnt))) * idf
                qVec[tok] = w
                qSq += w * w
            }
        }
        let qNorm = sqrt(qSq) > 0 ? sqrt(qSq) : 1.0
        var bestIntent: String?
        var bestScore = -1.0
        for (intent, centroid) in centroidsObj {
            guard let cVec = centroid as? [String: Any] else { continue }
            var dot = 0.0
            for (k, v) in qVec {
                if let cv = (cVec[k] as? NSNumber)?.doubleValue { dot += v * cv }
            }
            let score = dot / qNorm
            if score > bestScore { bestScore = score; bestIntent = intent }
        }
        guard let bestIntent, bestScore >= 0.22 else { return nil }
        let meta = (pack["intentMeta"] as? [String: Any])?[bestIntent] as? [String: Any]
        var action: OTAppAiAction?
        if let actObj = meta?["action"] as? [String: Any] {
            let type = ((actObj["type"] as? String) ?? "")
                .trimmingCharacters(in: .whitespaces)
            if !type.isEmpty {
                action = OTAppAiAction(type: type,
                                       query: actObj["query"] as? String ?? "",
                                       name: actObj["name"] as? String ?? "",
                                       view: actObj["view"] as? String ?? "")
            }
        }
        return OTAppMiniPrediction(intent: bestIntent, score: bestScore, action: action,
                                   reply: meta?["reply"] as? String ?? "")
    }
}

// MARK: - ai/OfflineSpeechModelManager.kt (176)

struct OTAppOfflineSpeechPack: Hashable, Identifiable {
    var id: String
    var label: String
    var subtitle: String
    var url: String
    var approxSizeMb: Int
}

struct OTAppSpeechDownloadState: Hashable {
    var packId: String? = nil
    var progress: Int = 0   // 0..100
    var status: String = ""
    var error: String? = nil
}

/// iOS note: Vosk packs are Android native models; Apple Speech does on-device
/// recognition per-locale instead. Pack list/download bookkeeping is ported
/// faithfully, but the downloaded zip is not extracted/used (Foundation has
/// no unzip) and recognition uses SFSpeechRecognizer with
/// requiresOnDeviceRecognition where supported.
@MainActor
final class OTAppOfflineSpeechModelManager: ObservableObject {
    static let shared = OTAppOfflineSpeechModelManager()
    static let packs: [OTAppOfflineSpeechPack] = [
        OTAppOfflineSpeechPack(
            id: "en-in", label: "Hinglish / English (India)",
            subtitle: "Best for English + Hinglish songs & commands",
            url: "https://alphacephei.com/vosk/models/vosk-model-small-en-in-0.4.zip",
            approxSizeMb: 36),
        OTAppOfflineSpeechPack(
            id: "en", label: "English (US)",
            subtitle: "Fast lightweight offline English recognition",
            url: "https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip",
            approxSizeMb: 40),
        OTAppOfflineSpeechPack(
            id: "hi", label: "Hindi (हिन्दी)",
            subtitle: "Native Hindi speech recognition offline",
            url: "https://alphacephei.com/vosk/models/vosk-model-small-hi-0.22.zip",
            approxSizeMb: 42),
    ]
    @Published private(set) var downloadState = OTAppSpeechDownloadState()
    @Published private(set) var installedIds: Set<String> = []

    private func modelsRoot() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("vosk-models", isDirectory: true)
    }
    func modelDir(packId: String) -> URL {
        modelsRoot().appendingPathComponent(packId, isDirectory: true)
    }

    @discardableResult
    func refreshInstalled() -> Set<String> {
        let set = Set(Self.packs.filter { isInstalled($0.id) }.map(\.id))
        installedIds = set
        return set
    }

    func isInstalled(_ packId: String) -> Bool {
        let dir = modelDir(packId: packId)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: dir.path, isDirectory: &isDir),
              isDir.boolValue else { return false }
        return ["am", "conf", "graph"].contains {
            FileManager.default.fileExists(
                atPath: dir.appendingPathComponent($0).path)
        }
    }

    func getBestInstalledPackId(preferred: String) -> String? {
        let installed = refreshInstalled()
        if installed.isEmpty { return nil }
        if preferred != "auto" && installed.contains(preferred) { return preferred }
        return ["en-in", "en", "hi"].first { installed.contains($0) }
    }

    func deletePack(_ packId: String) {
        try? FileManager.default.removeItem(at: modelDir(packId: packId))
        refreshInstalled()
    }

    func downloadPack(_ pack: OTAppOfflineSpeechPack) async -> Result<Void, Error> {
        do {
            let root = modelsRoot()
            try FileManager.default.createDirectory(at: root,
                                                    withIntermediateDirectories: true)
            let zipFile = root.appendingPathComponent("\(pack.id).zip")
            let tmpExtract = root.appendingPathComponent("\(pack.id)_tmp", isDirectory: true)
            downloadState = OTAppSpeechDownloadState(packId: pack.id, progress: 0,
                                                     status: "Connecting...")
            try? FileManager.default.removeItem(at: tmpExtract)
            try? FileManager.default.removeItem(at: zipFile)
            var req = URLRequest(url: URL(string: pack.url)!)
            req.timeoutInterval = 30
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200...299).contains(code) else {
                throw OTAppTogetherOnlineApiException(
                    message: "Download failed (HTTP \(code))", statusCode: code)
            }
            downloadState = OTAppSpeechDownloadState(
                packId: pack.id, progress: 85,
                status: "Downloading \(data.count / (1024 * 1024)) MB...")
            try data.write(to: zipFile)
            downloadState = OTAppSpeechDownloadState(
                packId: pack.id, progress: 88, status: "Extracting offline model...")
            // Zip extraction + single-nested-folder unwrap (Kotlin) has no
            // Foundation equivalent and Vosk models cannot run on iOS; the
            // zip is kept and the pack is NOT marked installed.
            refreshInstalled()
            downloadState = OTAppSpeechDownloadState(
                packId: nil, progress: 100,
                status: "\(pack.label): Apple Speech on-device recognition is used on iOS instead of Vosk.")
            return .success(())
        } catch {
            downloadState = OTAppSpeechDownloadState(
                packId: nil, progress: 0, status: "",
                error: error.localizedDescription)
            return .failure(error)
        }
    }
}

// MARK: - ai/OpenTuneAiService.kt (884)

struct OTAppAiProviderMeta: Hashable, Identifiable {
    var id: String
    var name: String
    var subtitle: String
    var endpoint: String
    var defaultModel: String
    var requiresKey: Bool
    var keyHint: String
    var models: [String] = []
}

struct OTAppAiModelOption: Hashable, Identifiable {
    var id: String
    var name: String
    var subtitle: String = ""
}

struct OTAppAiConfig {
    var provider: String = "opentune_mini"
    var model: String = "opentune-mini-v1"
    var apiKey: String = ""
    var customEndpoint: String = ""
    var translateLanguage: String = "English"
    var voiceReplies: Bool = true
    var wakePhrase: String = "hey opentune"
    var wakeWordEnabled: Bool = true
    var speechLanguage: String = "auto"
    var preferredMicId: Int = -1
    var wakeAliases: [String] = []
}

struct OTAppAiTrackSuggestion: Hashable {
    var title: String
    var artist: String
    var query: String
}

struct OTAppAiAction: Hashable {
    var type: String = ""
    var query: String = ""
    var name: String = ""
    var view: String = ""
    var tracks: [OTAppAiTrackSuggestion] = []
}

struct OTAppAiChatMessage: Hashable, Identifiable {
    var id = UUID()
    var role: String          // "user" | "assistant"
    var content: String
    var action: OTAppAiAction? = nil
    var error: Bool = false
}

struct OTAppAiPlaylistResult {
    var reply: String
    var name: String
    var tracks: [OTAppAiTrackSuggestion]
}
struct OTAppAiLyricsResult {
    var text: String
}
struct OTAppAiDjResult {
    var reply: String
    var tracks: [OTAppAiTrackSuggestion]
}

/// Song search seam for the mini curated/live paths (Android: YouTube.search).
protocol OTAppAiSongSearching {
    func searchSongs(_ query: String) async -> [SongItem]
}
struct OTAppInnerTubeSongSearch: OTAppAiSongSearching {
    func searchSongs(_ query: String) async -> [SongItem] {
        guard let sections = try? await InnerTube.shared.search(
            query: query, filter: .songs) else { return [] }
        return sections.flatMap(\.items).compactMap {
            if case .song(let song) = $0 { return song }
            return nil
        }
    }
}

enum OTAppOpenTuneAiService {
    static let providers: [OTAppAiProviderMeta] = [
        OTAppAiProviderMeta(id: "opentune_mini", name: "OpenTune Mini",
                            subtitle: "Built-in offline assistant (no key, no internet)",
                            endpoint: "local://opentune-mini",
                            defaultModel: "opentune-mini-v1", requiresKey: false,
                            keyHint: "", models: ["opentune-mini-v1"]),
        OTAppAiProviderMeta(id: "pollinations", name: "Pollinations Free",
                            subtitle: "Free cloud AI, no API key needed",
                            endpoint: "https://text.pollinations.ai/openai",
                            defaultModel: "openai-fast", requiresKey: false,
                            keyHint: "", models: ["openai-fast"]),
        OTAppAiProviderMeta(id: "groq", name: "Groq",
                            subtitle: "Fast Llama / Gemma inference",
                            endpoint: "https://api.groq.com/openai/v1/chat/completions",
                            defaultModel: "llama-3.3-70b-versatile", requiresKey: true,
                            keyHint: "gsk_...",
                            models: ["llama-3.3-70b-versatile", "llama-3.1-8b-instant",
                                     "gemma2-9b-it"]),
        OTAppAiProviderMeta(id: "gemini", name: "Google Gemini",
                            subtitle: "Gemini Flash family via AI Studio",
                            endpoint: "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions",
                            defaultModel: "gemini-3.1-flash-lite-preview",
                            requiresKey: true, keyHint: "AIza...",
                            models: ["gemini-3.1-flash-lite-preview",
                                     "gemini-3.5-flash-lite", "gemini-4-hydrogen"]),
        OTAppAiProviderMeta(id: "openrouter", name: "OpenRouter",
                            subtitle: "Free community models (Llama, Gemini, Mistral)",
                            endpoint: "https://openrouter.ai/api/v1/chat/completions",
                            defaultModel: "meta-llama/llama-3.3-70b-instruct:free",
                            requiresKey: true, keyHint: "sk-or-...",
                            models: ["meta-llama/llama-3.3-70b-instruct:free",
                                     "google/gemini-2.0-flash-exp:free",
                                     "mistralai/mistral-7b-instruct:free"]),
        OTAppAiProviderMeta(id: "custom", name: "Custom endpoint",
                            subtitle: "Any OpenAI-compatible chat completions URL",
                            endpoint: "", defaultModel: "", requiresKey: false,
                            keyHint: "optional", models: []),
    ]

    private static let prefsName = "opentune_ai_prefs"
    private static var defaults: UserDefaults {
        UserDefaults(suiteName: prefsName) ?? .standard
    }

    static func provider(id: String) -> OTAppAiProviderMeta {
        providers.first { $0.id == id } ?? providers[0]
    }

    static func loadConfig() -> OTAppAiConfig {
        let p = defaults
        let providerId = p.string(forKey: "provider") ?? "opentune_mini"
        let meta = provider(id: providerId)
        var model = (p.string(forKey: "model") ?? meta.defaultModel)
            .trimmingCharacters(in: .whitespaces)
        if meta.id == "pollinations"
            && (model.isEmpty || model == "openai" || model == "mistral") {
            model = "openai-fast"
        }
        if meta.id == "gemini"
            && (model.isEmpty || model == "gemini-2.0-flash" || model == "gemini-2.5-flash"
                || model == "gemini-1.5-flash" || model == "gemini-2.0-flash-exp") {
            model = "gemini-3.1-flash-lite-preview"
        }
        if model.isEmpty { model = meta.defaultModel }
        let aliases = (p.string(forKey: "wake_aliases") ?? "")
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { $0.count >= 3 }
        let phraseRaw = (p.string(forKey: "wake_phrase") ?? "hey opentune")
            .trimmingCharacters(in: .whitespaces).lowercased()
        return OTAppAiConfig(
            provider: meta.id, model: model,
            apiKey: (p.string(forKey: "api_key") ?? "").trimmingCharacters(in: .whitespaces),
            customEndpoint: (p.string(forKey: "custom_endpoint") ?? "")
                .trimmingCharacters(in: .whitespaces),
            translateLanguage: p.string(forKey: "translate_language") ?? "English",
            voiceReplies: p.object(forKey: "voice_replies") as? Bool ?? true,
            wakePhrase: phraseRaw.isEmpty ? "hey opentune" : phraseRaw,
            wakeWordEnabled: p.object(forKey: "wake_word_enabled") as? Bool ?? true,
            speechLanguage: p.string(forKey: "speech_language") ?? "auto",
            preferredMicId: p.object(forKey: "preferred_mic_id") as? Int ?? -1,
            wakeAliases: aliases)
    }

    static func saveConfig(_ cfg: OTAppAiConfig) {
        let p = defaults
        p.set(cfg.provider, forKey: "provider")
        p.set(cfg.model, forKey: "model")
        p.set(cfg.apiKey, forKey: "api_key")
        p.set(cfg.customEndpoint, forKey: "custom_endpoint")
        p.set(cfg.translateLanguage, forKey: "translate_language")
        p.set(cfg.voiceReplies, forKey: "voice_replies")
        p.set(cfg.wakePhrase, forKey: "wake_phrase")
        p.set(cfg.wakeWordEnabled, forKey: "wake_word_enabled")
        p.set(cfg.speechLanguage, forKey: "speech_language")
        p.set(cfg.preferredMicId, forKey: "preferred_mic_id")
        p.set(cfg.wakeAliases.joined(separator: "\n"), forKey: "wake_aliases")
    }

    static func endpointFor(_ cfg: OTAppAiConfig) -> String {
        if cfg.provider == "custom" {
            return cfg.customEndpoint.trimmingCharacters(in: .whitespaces)
        }
        return provider(id: cfg.provider).endpoint
    }

    // MARK: JSON helpers

    static func extractJson(_ text: String) -> [String: Any]? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("```") {
            t = t.replacingOccurrences(of: "```json", with: "")
                .replacingOccurrences(of: "```", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let parsed = try? JSONSerialization.jsonObject(with: Data(t.utf8))
            as? [String: Any] {
            return parsed
        }
        guard let start = t.firstIndex(of: "{"), let end = t.lastIndex(of: "}"),
              start < end else { return nil }
        let slice = String(t[start...end])
        return try? JSONSerialization.jsonObject(with: Data(slice.utf8))
            as? [String: Any]
    }

    private static func parseTracks(_ arr: [Any]?) -> [OTAppAiTrackSuggestion] {
        guard let arr else { return [] }
        return arr.compactMap { el -> OTAppAiTrackSuggestion? in
            guard let obj = el as? [String: Any] else { return nil }
            let title = ((obj["title"] as? String) ?? "")
                .trimmingCharacters(in: .whitespaces)
            let artist = ((obj["artist"] as? String) ?? "")
                .trimmingCharacters(in: .whitespaces)
            if title.isEmpty { return nil }
            return OTAppAiTrackSuggestion(title: title, artist: artist,
                                          query: "\(title) \(artist)"
                                            .trimmingCharacters(in: .whitespaces))
        }
    }

    private static func httpGet(_ url: String,
                                headers: [String: String] = [:]) async throws -> String {
        var req = URLRequest(url: URL(string: url)!)
        req.timeoutInterval = 30
        req.setValue("OpenTune", forHTTPHeaderField: "User-Agent")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let text = String(data: data, encoding: .utf8) ?? ""
        guard (200...299).contains(code) else {
            throw OTAppTogetherOnlineApiException(
                message: "HTTP \(code): \(String(text.prefix(300)))", statusCode: code)
        }
        return text
    }

    private static func postChat(endpoint: String, apiKey: String, body: String)
        async throws -> String {
        var req = URLRequest(url: URL(string: endpoint)!)
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        if endpoint.contains("openrouter.ai") {
            req.setValue("https://github.com/aternosbot90/opentune_pc",
                         forHTTPHeaderField: "HTTP-Referer")
            req.setValue("OpenTune Android", forHTTPHeaderField: "X-Title")
        }
        req.httpBody = Data(body.utf8)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let text = String(data: data, encoding: .utf8) ?? ""
        guard (200...299).contains(code) else {
            throw OTAppTogetherOnlineApiException(
                message: "HTTP \(code): \(String(text.prefix(500)))", statusCode: code)
        }
        let obj = (try? JSONSerialization.jsonObject(with: Data(text.utf8)))
            as? [String: Any]
        let choices = obj?["choices"] as? [[String: Any]]
        let message = choices?.first?["message"] as? [String: Any]
        guard let content = message?["content"] as? String else {
            throw OTAppTogetherOnlineApiException(
                message: "Empty AI response: \(String(text.prefix(300)))")
        }
        return content
    }

    private static func modelsUrl(for endpoint: String) -> String {
        endpoint.hasSuffix("/chat/completions")
            ? String(endpoint.dropLast("/chat/completions".count)) + "/models"
            : endpoint
    }

    static func listModels(cfg: OTAppAiConfig) async throws -> [OTAppAiModelOption] {
        let meta = provider(id: cfg.provider)
        switch cfg.provider {
        case "opentune_mini":
            return [OTAppAiModelOption(
                id: "opentune-mini-v1", name: "OpenTune Mini v1",
                subtitle: "Built-in offline intent model (no key)")]
        case "pollinations":
            let raw = try await httpGet("https://text.pollinations.ai/models")
            let arr = (try? JSONSerialization.jsonObject(with: Data(raw.utf8)))
                as? [Any] ?? []
            let options: [OTAppAiModelOption] = arr.compactMap { el in
                if let s = el as? String {
                    return OTAppAiModelOption(id: s, name: s, subtitle: "Free")
                }
                guard let obj = el as? [String: Any],
                      let name = obj["name"] as? String else { return nil }
                let desc = obj["description"] as? String ?? ""
                return OTAppAiModelOption(
                    id: name, name: name,
                    subtitle: desc.isEmpty ? "Free" : desc)
            }
            return options.isEmpty
                ? meta.models.map { OTAppAiModelOption(id: $0, name: $0, subtitle: "Free") }
                : options
        case "gemini":
            if cfg.apiKey.isEmpty {
                throw OTAppTogetherOnlineApiException(
                    message: "Add your Gemini API key first")
            }
            let raw = try await httpGet(
                "https://generativelanguage.googleapis.com/v1beta/models?key=\(cfg.apiKey)")
            let obj = (try? JSONSerialization.jsonObject(with: Data(raw.utf8)))
                as? [String: Any]
            let models = obj?["models"] as? [[String: Any]] ?? []
            let options: [OTAppAiModelOption] = models.compactMap { m in
                let name = m["name"] as? String ?? ""
                let id = name.hasPrefix("models/")
                    ? String(name.dropFirst("models/".count)) : name
                let methods = m["supportedGenerationMethods"] as? [String] ?? []
                if !methods.contains("generateContent") { return nil }
                let lower = id.lowercased()
                if ["embedding", "imagen", "veo", "tts", "aqa"]
                    .contains(where: { lower.contains($0) }) { return nil }
                return OTAppAiModelOption(
                    id: id, name: m["displayName"] as? String ?? id,
                    subtitle: m["description"] as? String ?? "")
            }.sorted { $0.id < $1.id }
            return options.isEmpty
                ? meta.models.map { OTAppAiModelOption(id: $0, name: $0) } : options
        case "groq", "openrouter":
            if cfg.apiKey.isEmpty {
                throw OTAppTogetherOnlineApiException(
                    message: "Add your \(meta.name) API key first")
            }
            let raw = try await httpGet(modelsUrl(for: meta.endpoint),
                                        headers: ["Authorization": "Bearer \(cfg.apiKey)"])
            let obj = (try? JSONSerialization.jsonObject(with: Data(raw.utf8)))
                as? [String: Any]
            let data = obj?["data"] as? [[String: Any]] ?? []
            var options: [OTAppAiModelOption] = data.compactMap { m in
                guard let id = m["id"] as? String else { return nil }
                return OTAppAiModelOption(id: id, name: m["name"] as? String ?? id)
            }
            if cfg.provider == "openrouter" {
                let free = options.filter { $0.id.contains(":free") }
                options = free.isEmpty ? Array(options.prefix(50)) : free
            }
            return options.isEmpty
                ? meta.models.map { OTAppAiModelOption(id: $0, name: $0) }
                : options.sorted { $0.id < $1.id }
        default:   // custom
            let endpoint = endpointFor(cfg)
            if endpoint.isEmpty {
                throw OTAppTogetherOnlineApiException(
                    message: "Add a custom endpoint first")
            }
            let headers = cfg.apiKey.isEmpty
                ? [:] : ["Authorization": "Bearer \(cfg.apiKey)"]
            let raw = try await httpGet(modelsUrl(for: endpoint), headers: headers)
            let obj = (try? JSONSerialization.jsonObject(with: Data(raw.utf8)))
                as? [String: Any]
            let data = obj?["data"] as? [[String: Any]] ?? []
            let options: [OTAppAiModelOption] = data.compactMap { m in
                guard let id = m["id"] as? String else { return nil }
                return OTAppAiModelOption(id: id, name: m["name"] as? String ?? id)
            }
            if options.isEmpty {
                throw OTAppTogetherOnlineApiException(
                    message: "No models returned by endpoint")
            }
            return options.sorted { $0.id < $1.id }
        }
    }

    private struct Attempt {
        var providerId: String
        var model: String
        var endpoint: String
        var apiKey: String
    }

    private static func makeBody(model: String, system: String,
                                 history: [(String, String)], user: String,
                                 temperature: Double, maxTokens: Int) -> String {
        var messages: [[String: String]] = [["role": "system", "content": system]]
        for (role, content) in history {
            messages.append(["role": role, "content": content])
        }
        messages.append(["role": "user", "content": user])
        let obj: [String: Any] = ["model": model, "messages": messages,
                                  "temperature": temperature, "max_tokens": maxTokens]
        let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    static func callAi(cfg: OTAppAiConfig, system: String,
                       history: [(String, String)] = [], user: String,
                       temperature: Double = 0.7, maxTokens: Int = 1200,
                       search: OTAppAiSongSearching = OTAppInnerTubeSongSearch())
        async throws -> String {
        var attempts: [Attempt] = []
        if cfg.provider == "custom" && !endpointFor(cfg).isEmpty {
            attempts.append(Attempt(providerId: "custom", model: cfg.model,
                                    endpoint: endpointFor(cfg), apiKey: cfg.apiKey))
        }
        let primary = provider(id: cfg.provider)
        if cfg.provider != "custom" && (!primary.requiresKey || !cfg.apiKey.isEmpty) {
            attempts.append(Attempt(providerId: primary.id, model: cfg.model,
                                    endpoint: primary.endpoint, apiKey: cfg.apiKey))
        }
        if cfg.provider == "gemini" {
            for alt in ["gemini-3.1-flash-lite-preview", "gemini-3.5-flash-lite",
                        "gemini-4-hydrogen"] where alt != cfg.model {
                attempts.append(Attempt(providerId: "gemini", model: alt,
                                        endpoint: primary.endpoint, apiKey: cfg.apiKey))
            }
        }
        var lastError: Error?
        for attempt in attempts {
            do {
                if attempt.providerId == "opentune_mini" {
                    return try await miniRespond(system: system, user: user,
                                                 search: search)
                }
                let body = makeBody(model: attempt.model, system: system,
                                    history: history, user: user,
                                    temperature: temperature, maxTokens: maxTokens)
                return try await postChat(endpoint: attempt.endpoint,
                                          apiKey: attempt.apiKey, body: body)
            } catch {
                lastError = error
                let msg = error.localizedDescription.lowercased()
                if attempt.providerId == "gemini"
                    && (msg.contains("404") || msg.contains("no longer available")) {
                    if let discovered = try? await listModels(cfg: cfg),
                       let first = discovered.first {
                        let body = makeBody(model: first.id, system: system,
                                            history: history, user: user,
                                            temperature: temperature,
                                            maxTokens: maxTokens)
                        if let result = try? await postChat(
                            endpoint: attempt.endpoint, apiKey: attempt.apiKey,
                            body: body) {
                            return result
                        }
                    }
                }
                if attempt.providerId == "pollinations" {
                    if msg.contains("503") {
                        let delay = parseRetryDelay(msg)
                        try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000)
                        let body = makeBody(model: attempt.model, system: system,
                                            history: history, user: user,
                                            temperature: temperature,
                                            maxTokens: maxTokens)
                        if let result = try? await postChat(
                            endpoint: attempt.endpoint, apiKey: attempt.apiKey,
                            body: body) {
                            return result
                        }
                    }
                    if msg.contains("free limit") || msg.contains("402")
                        || msg.contains("429") {
                        throw OTAppTogetherOnlineApiException(
                            message: "Pollinations free limit hit — add a free Groq/Gemini key in Settings → AI")
                    }
                }
            }
        }
        if cfg.provider != "pollinations" && cfg.provider != "opentune_mini" {
            // Kotlin: val poll = PROVIDERS.first() — that is OpenTune Mini,
            // not Pollinations (upstream bug). Ported as intended Pollinations
            // fallback; deviation flagged in the batch report.
            let poll = provider(id: "pollinations")
            do {
                let body = makeBody(model: poll.defaultModel, system: system,
                                    history: history, user: user,
                                    temperature: temperature, maxTokens: maxTokens)
                return try await postChat(endpoint: poll.endpoint, apiKey: "", body: body)
            } catch {
                lastError = error
            }
        }
        throw lastError ?? OTAppTogetherOnlineApiException(message: "AI request failed")
    }

    private static func parseRetryDelay(_ message: String) -> Int {
        let regex = try? NSRegularExpression(pattern: #"retry\D*(\d+)"#)
        let ns = message as NSString
        if let match = regex?.firstMatch(
            in: message, range: NSRange(location: 0, length: ns.length)),
           let secs = Int(ns.substring(with: match.range(at: 1))) {
            return min(max(secs, 2), 12)
        }
        return 5
    }

    private static func miniRespond(system: String, user: String,
                                    search: OTAppAiSongSearching) async throws -> String {
        let sysLower = system.lowercased()
        if sysLower.contains("reply with exactly: ok") {
            return #"{"reply":"OK","action":null}"#
        }
        let isPlaylistTask = sysLower.contains("playlist curator")
            || sysLower.contains("ai dj")
            || sysLower.contains("return only json")
        if isPlaylistTask {
            let count: Int = {
                let regex = try? NSRegularExpression(pattern: #"exactly\s+(\d+)"#)
                let ns = user as NSString
                if let match = regex?.firstMatch(
                    in: user, range: NSRange(location: 0, length: ns.length)),
                   let n = Int(ns.substring(with: match.range(at: 1))) { return n }
                return 10
            }()
            let topic = extractTopic(user)
            let songs = await search.searchSongs(topic)
            var tracks: [OTAppAiTrackSuggestion] = songs.prefix(count).map {
                OTAppAiTrackSuggestion(
                    title: $0.title,
                    artist: $0.artists.map(\.name).joined(separator: ", "),
                    query: $0.title)
            }
            if tracks.isEmpty {
                tracks = [
                    OTAppAiTrackSuggestion(title: "Chaleya", artist: "Arijit Singh",
                                           query: "Chaleya Arijit Singh"),
                    OTAppAiTrackSuggestion(title: "295", artist: "Sidhu Moose Wala",
                                           query: "295 Sidhu Moose Wala"),
                    OTAppAiTrackSuggestion(title: "Blinding Lights",
                                           artist: "The Weeknd",
                                           query: "Blinding Lights The Weeknd"),
                    OTAppAiTrackSuggestion(title: "Brown Rang",
                                           artist: "Yo Yo Honey Singh",
                                           query: "Brown Rang Yo Yo Honey Singh"),
                ]
            }
            let obj: [String: Any] = [
                "reply": "Here is a \(topic) mix for you.",
                "name": "\(topic.capitalized) Mix",
                "tracks": tracks.map { ["title": $0.title, "artist": $0.artist] },
            ]
            let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
            return String(data: data, encoding: .utf8) ?? "{}"
        }
        if let prediction = OTAppMiniIntentClassifier.predict(user),
           !["play_song", "song_search", "web_search"].contains(prediction.intent) {
            var obj: [String: Any] = ["reply": prediction.reply]
            if let action = prediction.action {
                obj["action"] = ["type": action.type, "query": action.query,
                                 "name": action.name, "view": action.view]
            } else {
                obj["action"] = NSNull()
            }
            let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
            return String(data: data, encoding: .utf8) ?? "{}"
        }
        if let query = extractMusicIntentQuery(user) {
            let lower = user.lowercased()
            let wantsPlaylist = lower.contains("playlist") || lower.contains("mix")
                || lower.contains("queue") || lower.contains("songs")
            if wantsPlaylist {
                let songs = await search.searchSongs(query)
                let tracks: [[String: String]] = songs.prefix(10).map {
                    ["title": $0.title,
                     "artist": $0.artists.map(\.name).joined(separator: ", ")]
                }
                let obj: [String: Any] = [
                    "reply": "Playing \(query) mix.",
                    "action": ["type": "play_playlist", "name": "\(query) Mix",
                               "tracks": tracks],
                ]
                let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
                return String(data: data, encoding: .utf8) ?? "{}"
            }
            let obj: [String: Any] = [
                "reply": "Playing \(query).",
                "action": ["type": "play_song", "query": query],
            ]
            let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
            return String(data: data, encoding: .utf8) ?? "{}"
        }
        if let web = try? await webSearch(user) {
            let obj: [String: Any] = ["reply": web, "action": NSNull()]
            let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
            return String(data: data, encoding: .utf8) ?? "{}"
        }
        if let prediction = OTAppMiniIntentClassifier.predict(user),
           !prediction.reply.isEmpty {
            let obj: [String: Any] = ["reply": prediction.reply, "action": NSNull()]
            let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
            return String(data: data, encoding: .utf8) ?? "{}"
        }
        return #"{"reply":"I am OpenTune Mini, your offline assistant. Try: play arijit singh, make a punjabi playlist, next song, shuffle on, or ask me the weather. For full chat, add a free Groq or Gemini key in Settings → AI.","action":null}"#
    }

    private static func extractTopic(_ user: String) -> String {
        var topic = user
        for pattern in [#"(?i)playlist\s+for\s+(.+)"#, #"(?i)about\s+(.+)"#,
                        #"(?i)based\s+on\s+(.+)"#, #"(?i)theme[:\s]+(.+)"#] {
            let regex = try? NSRegularExpression(pattern: pattern)
            let ns = topic as NSString
            if let match = regex?.firstMatch(
                in: topic, range: NSRange(location: 0, length: ns.length)) {
                topic = ns.substring(with: match.range(at: 1))
                break
            }
        }
        topic = topic.replacingOccurrences(
            of: #"(?i)\b(please|make|create|a|an|the|playlist|songs?|music|mix|queue|exactly|\d+|tracks?)\b"#,
            with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return topic.isEmpty ? "trending hindi" : topic
    }

    static func testConnection(cfg: OTAppAiConfig) async throws -> String {
        let raw = try await callAi(
            cfg: cfg,
            system: "You are a connection test. Reply with exactly: OK",
            user: "ping", temperature: 0.0, maxTokens: 20)
        let parsed = extractJson(raw)
        let reply = (parsed?["reply"] as? String) ?? raw
        return reply.trimmingCharacters(in: .whitespaces).isEmpty ? "Connected" : reply
    }

    private static func parseAction(_ obj: [String: Any]?) -> OTAppAiAction? {
        guard let obj else { return nil }
        let type = ((obj["type"] as? String) ?? "").trimmingCharacters(in: .whitespaces)
        if type.isEmpty { return nil }
        return OTAppAiAction(
            type: type,
            query: obj["query"] as? String ?? "",
            name: obj["name"] as? String ?? "",
            view: obj["view"] as? String ?? "",
            tracks: parseTracks(obj["tracks"] as? [Any]))
    }

    static func chat(cfg: OTAppAiConfig, history: [OTAppAiChatMessage],
                     userText: String) async throws -> OTAppAiChatMessage {
        let system = """
        You are OpenTune AI, a friendly music assistant inside the OpenTune music app.
        You can control playback by returning an action. Respond ONLY with valid JSON:
        {"reply":"short friendly reply","action":null}
        or {"reply":"...","action":{"type":"play_song","query":"song title artist"}}
        or {"reply":"...","action":{"type":"play_playlist","name":"Playlist name","tracks":[{"title":"...","artist":"..."}]}}
        or {"reply":"...","action":{"type":"search","query":"..."}}
        or {"reply":"...","action":{"type":"navigate","view":"home|library|search|settings"}}
        Rules: keep reply under 60 words. For play requests use play_song. For mood/genre/artist mixes use play_playlist with 8-12 real tracks. Never invent fake song titles. If unsure, action null.
        """
        let hist: [(String, String)] = history.suffix(10).map {
            ($0.role, String($0.content.prefix(1500)))
        }
        let raw = try await callAi(cfg: cfg, system: system, history: hist,
                                   user: userText)
        if let obj = extractJson(raw) {
            let reply = ((obj["reply"] as? String) ?? raw)
                .trimmingCharacters(in: .whitespaces)
            var action = parseAction(obj["action"] as? [String: Any])
            if var act = action, act.tracks.count > 12 {
                act.tracks = Array(act.tracks.prefix(12))
                action = act
            }
            return OTAppAiChatMessage(role: "assistant",
                                      content: reply.isEmpty ? "Done." : reply,
                                      action: action)
        }
        return OTAppAiChatMessage(role: "assistant",
                                  content: raw.trimmingCharacters(in: .whitespaces))
    }

    static func generatePlaylist(cfg: OTAppAiConfig, prompt: String, count: Int)
        async throws -> OTAppAiPlaylistResult {
        let n = min(max(count, 5), 25)
        let system = """
        You are an expert playlist curator. Return ONLY valid JSON:
        {"reply":"one line intro","name":"Playlist name","tracks":[{"title":"...","artist":"..."}]}
        Exactly \(n) real, well-known tracks that fit the request. No duplicates.
        """
        let raw = try await callAi(cfg: cfg, system: system,
                                   user: "Make a playlist for: \(prompt)")
        guard let obj = extractJson(raw) else {
            throw OTAppTogetherOnlineApiException(message: "AI returned invalid playlist")
        }
        let tracks = parseTracks(obj["tracks"] as? [Any])
        if tracks.isEmpty {
            throw OTAppTogetherOnlineApiException(message: "AI returned no tracks")
        }
        return OTAppAiPlaylistResult(
            reply: obj["reply"] as? String ?? "Here is your playlist.",
            name: obj["name"] as? String ?? "AI Playlist",
            tracks: tracks)
    }

    static func analyzeLyrics(cfg: OTAppAiConfig, title: String, artist: String,
                              lyrics: String, mode: String)
        async throws -> OTAppAiLyricsResult {
        let task: String
        switch mode {
        case "translate":
            task = "Translate these lyrics into \(cfg.translateLanguage), line by line, keeping the line breaks."
        case "explain":
            task = "Explain the meaning and story of these lyrics in simple words."
        default:
            task = "First translate these lyrics into \(cfg.translateLanguage) line by line, then explain their meaning."
        }
        let raw = try await callAi(
            cfg: cfg,
            system: "You are a lyrics expert. \(task) Reply with plain text only, no JSON.",
            user: "Song: \(title) by \(artist)\n\n\(String(lyrics.prefix(5500)))",
            temperature: 0.4, maxTokens: 2000)
        let obj = extractJson(raw)
        return OTAppAiLyricsResult(text: (obj?["reply"] as? String) ?? raw)
    }

    static func aiDjQueue(cfg: OTAppAiConfig, seedTitle: String, seedArtist: String,
                          recentTitles: [String], count: Int)
        async throws -> OTAppAiDjResult {
        let n = min(max(count, 3), 12)
        let system = """
        You are an AI DJ. Return ONLY valid JSON:
        {"reply":"one line","tracks":[{"title":"...","artist":"..."}]}
        Exactly \(n) real tracks that flow well after the seed song. Avoid the recent list.
        """
        let raw = try await callAi(
            cfg: cfg, system: system,
            user: "Seed: \(seedTitle) by \(seedArtist). Recent: \(recentTitles.joined(separator: ", "))")
        guard let obj = extractJson(raw) else {
            throw OTAppTogetherOnlineApiException(message: "AI DJ returned invalid data")
        }
        return OTAppAiDjResult(reply: obj["reply"] as? String ?? "AI DJ queue ready.",
                               tracks: parseTracks(obj["tracks"] as? [Any]))
    }

    // MARK: Mini model file

    static func miniModelFile() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("opentune-mini-v2.json")
    }

    static func isMiniModelInstalled() -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(
            atPath: miniModelFile().path),
              let size = attrs[.size] as? Int else { return false }
        return size > 1024
    }

    static func installMiniModelFromAssets() -> Bool {
        if isMiniModelInstalled() { return true }
        guard let url = Bundle.main.url(forResource: "opentune-mini-v2",
                                        withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return false }
        do {
            try data.write(to: miniModelFile())
            OTAppMiniIntentClassifier.invalidate()
            return isMiniModelInstalled()
        } catch { return false }
    }

    static func downloadMiniModel() async throws -> Int {
        let urls = [
            "https://opentunepc-web.vercel.app/models/opentune-mini-v2.json",
            "https://raw.githubusercontent.com/aternosbot90/opentune_pc/main/web/public/models/opentune-mini-v2.json",
        ]
        var lastError: Error?
        for url in urls {
            do {
                let text = try await httpGet(url)
                let obj = (try? JSONSerialization.jsonObject(with: Data(text.utf8)))
                    as? [String: Any]
                guard obj?["idf"] != nil, obj?["centroids"] != nil else {
                    throw OTAppTogetherOnlineApiException(message: "Invalid model file")
                }
                try Data(text.utf8).write(to: miniModelFile())
                OTAppMiniIntentClassifier.invalidate()
                return max(1, text.utf8.count / 1024)
            } catch {
                lastError = error
            }
        }
        throw lastError ?? OTAppTogetherOnlineApiException(message: "Model download failed")
    }

    static func deleteMiniModel() {
        try? FileManager.default.removeItem(at: miniModelFile())
        OTAppMiniIntentClassifier.invalidate()
    }

    // MARK: Web search

    static func webSearch(_ query: String) async throws -> String {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.lowercased().contains("weather") || q.lowercased().contains("mausam") {
            let city = q.replacingOccurrences(
                of: #"(?i)\b(weather|mausam|in|at|today|ka|ki|kaisa|hai|what|is|the)\b"#,
                with: " ", options: .regularExpression)
                .replacingOccurrences(of: "\\s+", with: " ",
                                      options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            let place = city.isEmpty ? "Delhi" : city
            let encoded = place.addingPercentEncoding(
                withAllowedCharacters: .urlPathAllowed) ?? place
            let text = try await httpGet("https://wttr.in/\(encoded)?format=3")
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let encoded = q.addingPercentEncoding(
            withAllowedCharacters: .urlQueryAllowed) ?? q
        if let raw = try? await httpGet(
            "https://api.duckduckgo.com/?q=\(encoded)&format=json&no_html=1&skip_disambig=1"),
           let obj = (try? JSONSerialization.jsonObject(with: Data(raw.utf8)))
            as? [String: Any] {
            let answer = (obj["Answer"] as? String) ?? ""
            let abstract = (obj["AbstractText"] as? String) ?? ""
            let heading = (obj["Heading"] as? String) ?? ""
            if !answer.isEmpty { return String(answer.prefix(400)) }
            if !abstract.isEmpty {
                return (heading.isEmpty ? "" : "\(heading): ")
                    + String(abstract.prefix(500))
            }
        }
        let wiki = try await httpGet(
            "https://en.wikipedia.org/w/api.php?action=query&list=search&srsearch=\(encoded)&format=json&srlimit=3")
        let obj = (try? JSONSerialization.jsonObject(with: Data(wiki.utf8)))
            as? [String: Any]
        let search = (obj?["query"] as? [String: Any])?["search"] as? [[String: Any]]
        guard let first = search?.first else {
            throw OTAppTogetherOnlineApiException(message: "No results found")
        }
        let title = first["title"] as? String ?? ""
        let snippet = (first["snippet"] as? String ?? "")
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        return "\(title): \(String(snippet.prefix(400)))"
    }

    static func resolveCorrectedQuery(_ query: String) async -> String {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return trimmed }
        if let suggestions = try? await InnerTube.shared.searchSuggestions(query: trimmed),
           let first = suggestions.first,
           first.lowercased() != trimmed.lowercased() {
            return first
        }
        return trimmed
    }

    static func extractMusicIntentQuery(_ text: String) -> String? {
        let lower = text.lowercased().trimmingCharacters(in: .whitespaces)
        let patterns = [
            #"^(?:please\s+)?(?:play|chalao|bajao|sunao|lagao|start)\s+(.+)$"#,
            #"^(.+?)\s+(?:play\s+karo|chalao|bajao|sunao|lagao|play\s+kar\s+do)$"#,
            #"^(?:i\s+want\s+to\s+listen\s+to|listen\s+to|suno|sunna\s+hai)\s+(.+)$"#,
            #"^(?:search|find|dhundo)\s+(.+?)(?:\s+song)?$"#,
        ]
        for pattern in patterns {
            let regex = try? NSRegularExpression(pattern: pattern)
            let ns = lower as NSString
            guard let match = regex?.firstMatch(
                in: lower, range: NSRange(location: 0, length: ns.length)),
                  match.numberOfRanges > 1 else { continue }
            var query = ns.substring(with: match.range(at: 1))
                .trimmingCharacters(in: .whitespaces)
            for suffix in [" song", " gaana", " gana", " please", " karo", " kar do"] {
                if query.hasSuffix(suffix) {
                    query = String(query.dropLast(suffix.count))
                        .trimmingCharacters(in: .whitespaces)
                }
            }
            if query.count >= 2 { return query }
        }
        return nil
    }
}

// MARK: - ai/GlobalWakeWordController.kt (1468)
//
// iOS LIMIT (captioned per task): Android runs an always-on background
// wake-word service (Vosk offline / cloud SpeechRecognizer) with a floating
// overlay over other apps. iOS forbids background microphone listening and
// overlays, so this port runs the same state machine in the FOREGROUND while
// the app is open, using Apple Speech (SFSpeechRecognizer) in place of Vosk,
// and the overlay is an in-app view driven by the published state below.

struct OTAppLibraryPlaylistRef {
    var name: String
    var songs: [SongItem]
}

@MainActor
final class OTAppGlobalWakeWordController: NSObject, ObservableObject {
    static let shared = OTAppGlobalWakeWordController()

    @Published private(set) var isEnabled: Bool = false
    @Published private(set) var statusText: String = "Wake word off"
    @Published private(set) var isOverlayVisible: Bool = false
    @Published private(set) var liveTranscript: String = ""
    @Published private(set) var overlayPhase: String = "listening"  // listening|thinking|reply
    @Published private(set) var rmsLevel: Float = 0
    @Published private(set) var activeEngine: String = "cloud"

    // Bind seams (Android: bind(playerConnection, database, navigate)).
    var onNavigate: ((String) -> Void)?
    var likedSongsProvider: (() async -> [SongItem])?
    var playlistsProvider: (() async -> [OTAppLibraryPlaylistRef])?
    var downloadedSongsProvider: (() async -> [SongItem])?
    /// Duck/restore playback volume (Android ducks to 22%).
    var onDuckVolume: (() -> Void)?
    var onRestoreVolume: (() -> Void)?
    /// System volume 0..1 (iOS cannot set it programmatically; hook MPVolumeView).
    var onSetSystemVolume: ((Float) -> Void)?
    var onOpenMusicVideo: (() -> Void)?

    private var wakeAliases: [String] = []
    private var running = false
    private var capturingCommand = false
    private var commandBuffer = ""
    private var lastPartial = ""
    private var keepListeningUntil: Int64 = 0
    private var hideWork: Task<Void, Never>?
    private var restartWork: Task<Void, Never>?
    private var ducked = false
    private var enrollCapture: ((String?) -> Void)?

    private let audioEngine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let synthesizer = AVSpeechSynthesizer()
    private let pathMonitor = NWPathMonitor()
    private var isOnline = true

    private override init() {
        super.init()
        synthesizer.delegate = self
        pathMonitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in self?.isOnline = path.status == .satisfied }
        }
        pathMonitor.start(queue: DispatchQueue(label: "opentune.wakeword.path"))
    }

    // MARK: Lifecycle

    func refreshWakeAliases() {
        wakeAliases = OTAppOpenTuneAiService.loadConfig().wakeAliases
    }

    func toggleWakeWord() {
        let cfg = OTAppOpenTuneAiService.loadConfig()
        var updated = cfg
        updated.wakeWordEnabled = !cfg.wakeWordEnabled
        OTAppOpenTuneAiService.saveConfig(updated)
        if updated.wakeWordEnabled {
            start()
        } else {
            stop()
        }
    }

    func start() {
        refreshWakeAliases()
        let cfg = OTAppOpenTuneAiService.loadConfig()
        if !cfg.wakeWordEnabled {
            isEnabled = false
            statusText = "Wake word off"
            return
        }
        isEnabled = true
        running = true
        statusText = "Listening for \"\(cfg.wakePhrase)\" (foreground)"
        startRecognition()
    }

    func stop() {
        running = false
        capturingCommand = false
        stopRecognition()
        restoreDuck()
        hideOverlay()
        isEnabled = false
        statusText = "Wake word off"
    }

    func dismissOverlay() {
        capturingCommand = false
        commandBuffer = ""
        keepListeningUntil = 0
        restoreDuck()
        hideOverlay()
        if running { restartRecognition(afterMs: 300) }
    }

    private func hideOverlay() {
        isOverlayVisible = false
        liveTranscript = ""
        overlayPhase = "listening"
        rmsLevel = 0
    }

    private func scheduleHide(afterMs: Int64) {
        hideWork?.cancel()
        hideWork = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(afterMs) * 1_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self else { return }
                if OTAppElapsedRealtimeMs() < self.keepListeningUntil { return }
                self.capturingCommand = false
                self.restoreDuck()
                self.hideOverlay()
                if self.running { self.restartRecognition(afterMs: 300) }
            }
        }
    }

    // MARK: Speech recognition (foreground)

    private func speechLocale() -> Locale {
        let lang = OTAppOpenTuneAiService.loadConfig().speechLanguage.lowercased()
        switch lang {
        case "hi": return Locale(identifier: "hi-IN")
        case "en": return Locale(identifier: "en-US")
        case "en-in", "auto": return Locale(identifier: "en-IN")
        default: return Locale.current
        }
    }

    private func startRecognition() {
        stopRecognition()
        let cfg = OTAppOpenTuneAiService.loadConfig()
        OTAppMicDeviceManager.shared.applyPreferredMic(preferredId: cfg.preferredMicId)
        let offline = OTAppOfflineSpeechModelManager.shared
            .getBestInstalledPackId(preferred: cfg.speechLanguage) != nil
        activeEngine = offline ? "offline" : "cloud"
        let session = AVAudioSession.sharedInstance()
        do {
            // .allowBluetooth (HFP) — the .allowBluetoothHFP spelling only
            // exists in the iOS 26 SDK; this name compiles on every SDK.
            try session.setCategory(.playAndRecord, mode: .default,
                                    options: [.duckOthers, .defaultToSpeaker,
                                              .allowBluetooth])
            try session.setActive(true)
        } catch {
            statusText = "Mic unavailable"
            return
        }
        recognizer = SFSpeechRecognizer(locale: speechLocale())
        guard let recognizer, recognizer.isAvailable else {
            statusText = "Speech recognition unavailable"
            restartRecognition(afterMs: 2000)
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = offline
        }
        recognitionRequest = request
        let input = audioEngine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            request.append(buffer)
            guard let self else { return }
            if let channel = buffer.floatChannelData?[0] {
                var sum: Float = 0
                let frames = Int(buffer.frameLength)
                for i in 0..<frames { sum += channel[i] * channel[i] }
                let rms = frames > 0 ? sqrt(sum / Float(frames)) : 0
                Task { @MainActor in self.rmsLevel = min(1, rms * 4) }
            }
        }
        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            statusText = "Mic unavailable"
            restartRecognition(afterMs: 2000)
            return
        }
        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            Task { @MainActor in
                if let result {
                    let text = result.bestTranscription.formattedString
                    if result.isFinal {
                        self.onFinalResult(text)
                    } else {
                        self.onPartialResult(text)
                    }
                } else if error != nil {
                    if self.running { self.restartRecognition(afterMs: 600) }
                }
            }
        }
    }

    private func stopRecognition() {
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        if audioEngine.isRunning { audioEngine.stop() }
        audioEngine.inputNode.removeTap(onBus: 0)
    }

    private func restartRecognition(afterMs: Int64) {
        restartWork?.cancel()
        restartWork = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(afterMs) * 1_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.running else { return }
                self.startRecognition()
            }
        }
    }

    private func onPartialResult(_ text: String) {
        let lower = text.lowercased().trimmingCharacters(in: .whitespaces)
        lastPartial = lower
        if capturingCommand {
            commandBuffer = lower
            liveTranscript = lower
            return
        }
        if let remainder = matchWakePhrase(lower) {
            onWakeDetected(remainder: remainder)
        }
    }

    private func onFinalResult(_ text: String) {
        let lower = text.lowercased().trimmingCharacters(in: .whitespaces)
        if let enrollCapture {
            self.enrollCapture = nil
            enrollCapture(lower.isEmpty ? nil : lower)
            if running { restartRecognition(afterMs: 400) }
            return
        }
        if capturingCommand {
            let command = lower.isEmpty ? commandBuffer : lower
            capturingCommand = false
            commandBuffer = ""
            if command.isEmpty {
                speakAndKeepListening("Yes? Tell me what to play.")
            } else {
                Task { await handleSpokenCommand(command) }
            }
            if running { restartRecognition(afterMs: 400) }
            return
        }
        if let remainder = matchWakePhrase(lower) {
            onWakeDetected(remainder: remainder)
            if !remainder.isEmpty {
                capturingCommand = false
                Task { await handleSpokenCommand(remainder) }
            }
        }
        if running { restartRecognition(afterMs: 400) }
    }

    private func onWakeDetected(remainder: String) {
        duckVolume()
        isOverlayVisible = true
        overlayPhase = "listening"
        liveTranscript = remainder
        capturingCommand = remainder.isEmpty
        commandBuffer = remainder
        statusText = "Listening…"
        if remainder.isEmpty {
            scheduleHide(afterMs: 8000)
        }
    }

    private func duckVolume() {
        if ducked { return }
        ducked = true
        onDuckVolume?()
    }
    private func restoreDuck() {
        if !ducked { return }
        ducked = false
        onRestoreVolume?()
    }

    // MARK: Wake phrase matching

    static func wakeCandidates(cfg: OTAppAiConfig) -> [String] {
        var list: [String] = []
        let phrase = cfg.wakePhrase.lowercased()
        list.append(phrase)
        list.append(phrase.replacingOccurrences(of: "opentune", with: "open tune"))
        list += [
            "hey opentune", "hey open tune", "hey opentoon", "hey open toon",
            "hey opentunes", "hey open tunes", "hey open to", "hey open two",
            "hey open tube", "hey open soon", "hey open june", "hey open room",
            "hey open moon", "hey open you", "hey up on tune",
            "open tune", "opentune", "open toon", "open tube",
            "hi opentune", "hi open tune",
            "ok opentune", "okay opentune", "ok open tune", "okay open tune",
            "a opentune", "a open tune", "hey tune",
            "हे ओपनट्यून", "हे ओपन ट्यून", "ओके ओपनट्यून", "हाय ओपनट्यून",
        ]
        list += cfg.wakeAliases
        var seen = Set<String>()
        return list.filter { !$0.isEmpty && seen.insert($0).inserted }
            .sorted { $0.count > $1.count }
    }

    /// Returns the remainder after the wake phrase, or nil if no match.
    func matchWakePhrase(_ lower: String) -> String? {
        let cfg = OTAppOpenTuneAiService.loadConfig()
        for candidate in Self.wakeCandidates(cfg: cfg) {
            if lower == candidate { return "" }
            if lower.hasPrefix(candidate + " ") {
                return String(lower.dropFirst(candidate.count + 1))
                    .trimmingCharacters(in: .whitespaces)
            }
            if lower.hasPrefix(candidate + ",") {
                return String(lower.dropFirst(candidate.count + 1))
                    .trimmingCharacters(in: .whitespaces)
            }
        }
        // Phonetic fallback: hey/hi/ok/okay/a + open + t/j/s word.
        let pattern = #"^(hey|hi|ok|okay|a)\s+open\s+(t\w*|j\w*|s\w*)(\s+(.*))?$"#
        let regex = try? NSRegularExpression(pattern: pattern)
        let ns = lower as NSString
        if let match = regex?.firstMatch(
            in: lower, range: NSRange(location: 0, length: ns.length)) {
            if match.numberOfRanges > 4, match.range(at: 4).location != NSNotFound {
                return ns.substring(with: match.range(at: 4))
                    .trimmingCharacters(in: .whitespaces)
            }
            return ""
        }
        return nil
    }

    // MARK: TTS + overlay reply

    func speakAndKeepListening(_ text: String) {
        let cfg = OTAppOpenTuneAiService.loadConfig()
        isOverlayVisible = true
        overlayPhase = "reply"
        liveTranscript = text
        if text.trimmingCharacters(in: .whitespaces).isEmpty {
            scheduleHide(afterMs: 1800)
            return
        }
        keepListeningUntil = OTAppElapsedRealtimeMs() + 20_000
        scheduleHide(afterMs: 21_000)
        if cfg.voiceReplies {
            let spoken = String(text.prefix(260))
            let utterance = AVSpeechUtterance(string: spoken)
            utterance.voice = AVSpeechSynthesisVoice(language: speechLocale().identifier)
            synthesizer.stopSpeaking(at: .immediate)
            synthesizer.speak(utterance)
        } else {
            scheduleHide(afterMs: 2400)
        }
    }

    func showThinking(_ transcript: String) {
        isOverlayVisible = true
        overlayPhase = "thinking"
        liveTranscript = transcript
    }

    // MARK: Enroll wake sample

    func enrollWakeSample(durationMs: Int64 = 3500) async -> Result<String, Error> {
        let micGranted = await withCheckedContinuation { cont in
            AVAudioSession.sharedInstance().requestRecordPermission { cont.resume(returning: $0) }
        }
        guard micGranted else {
            return .failure(OTAppTogetherOnlineApiException(
                message: "Microphone permission denied"))
        }
        let wasRunning = running
        if wasRunning { stopRecognition() }
        return await withCheckedContinuation { cont in
            var finished = false
            enrollCapture = { heard in
                if finished { return }
                finished = true
                if let heard, !heard.isEmpty {
                    cont.resume(returning: .success(heard))
                } else {
                    cont.resume(returning: .failure(
                        OTAppTogetherOnlineApiException(message: "Did not hear anything")))
                }
            }
            running = true
            startRecognition()
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(durationMs) * 1_000_000)
                await MainActor.run {
                    guard let self else { return }
                    if let capture = self.enrollCapture {
                        self.enrollCapture = nil
                        capture(self.lastPartial.isEmpty ? nil : self.lastPartial)
                    }
                    if !wasRunning { self.running = false; self.stopRecognition() }
                }
            }
        }
    }

    // MARK: Command handling

    func handleSpokenCommand(_ raw: String) async {
        var command = raw.lowercased().trimmingCharacters(in: .whitespaces)
        for filler in ["please ", "kripya ", "zara ", "jara "] {
            if command.hasPrefix(filler) {
                command = String(command.dropFirst(filler.count))
            }
        }
        if ["close", "bye", "band karo", "chup", "stop listening",
            "go away", "dismiss"].contains(command) {
            dismissOverlay()
            return
        }
        showThinking(command)
        if let reply = matchNaturalControlCommand(command) {
            speakAndKeepListening(reply)
            return
        }
        if let volumeReply = matchVolumePercent(command) {
            speakAndKeepListening(volumeReply)
            return
        }
        if let play = parsePlayCommand(command) {
            let reply = await playDirect(query: play.query,
                                         wantsPlaylist: play.wantsPlaylist,
                                         preferLibrary: play.preferLibrary,
                                         wantsNext: play.wantsNext,
                                         wantsShuffle: play.wantsShuffle)
            speakAndKeepListening(reply)
            return
        }
        if command.hasPrefix("search ") || command.hasPrefix("dhundo ") {
            let query = String(command.dropFirst(command.hasPrefix("search ") ? 7 : 7))
                .trimmingCharacters(in: .whitespaces)
            onNavigate?("search")
            speakAndKeepListening("Searching for \(query).")
            return
        }
        if command.hasPrefix("what is ") || command.hasPrefix("who is ")
            || command.contains("weather") || command.contains("mausam") {
            if let answer = try? await OTAppOpenTuneAiService.webSearch(command) {
                speakAndKeepListening(answer)
                return
            }
        }
        let cfg = OTAppOpenTuneAiService.loadConfig()
        if !isOnline {
            if let prediction = OTAppMiniIntentClassifier.predict(command),
               !prediction.reply.isEmpty {
                if let action = prediction.action {
                    await executeAiAction(action)
                }
                speakAndKeepListening(prediction.reply)
                return
            }
            speakAndKeepListening(
                "You are offline. Try: play a downloaded song, next, pause, shuffle on.")
            return
        }
        do {
            let reply = try await OTAppOpenTuneAiService.chat(
                cfg: cfg, history: [], userText: command)
            if let action = reply.action {
                await executeAiAction(action)
            }
            speakAndKeepListening(reply.content)
        } catch {
            if let prediction = OTAppMiniIntentClassifier.predict(command),
               !prediction.reply.isEmpty {
                speakAndKeepListening(prediction.reply)
            } else {
                speakAndKeepListening("Sorry, I could not do that. Try again.")
            }
        }
    }

    private func executeAiAction(_ action: OTAppAiAction) async {
        switch action.type {
        case "play_song":
            _ = await playDirect(query: action.query, wantsPlaylist: false,
                                 preferLibrary: false, wantsNext: false,
                                 wantsShuffle: false)
        case "play_playlist":
            if !action.tracks.isEmpty {
                var songs: [SongItem] = []
                for track in action.tracks.prefix(12) {
                    let results = await OTAppInnerTubeSongSearch()
                        .searchSongs(track.query)
                    if let first = results.first { songs.append(first) }
                }
                if !songs.isEmpty {
                    await PlayerEngine.shared.play(songs: songs, startIndex: 0, shuffle: false)
                }
            } else {
                _ = await playDirect(query: action.name, wantsPlaylist: true,
                                     preferLibrary: false, wantsNext: false,
                                     wantsShuffle: false)
            }
        case "navigate":
            onNavigate?(action.view)
        case "search":
            onNavigate?("search")
        default:
            break
        }
    }

    private func matchVolumePercent(_ command: String) -> String? {
        let pattern = #"volume\s+(?:to\s+)?(\d{1,3})\s*(?:%|percent)?"#
        let regex = try? NSRegularExpression(pattern: pattern)
        let ns = command as NSString
        guard let match = regex?.firstMatch(
            in: command, range: NSRange(location: 0, length: ns.length)),
              let pct = Int(ns.substring(with: match.range(at: 1))) else { return nil }
        let clamped = min(max(pct, 0), 100)
        onSetSystemVolume?(Float(clamped) / 100)
        return "Volume \(clamped) percent."
    }

    // MARK: Natural control commands

    func matchNaturalControlCommand(_ c: String) -> String? {
        let player = PlayerEngine.shared
        func has(_ words: [String]) -> Bool { words.contains(c) }
        if has(["hi", "hello", "hey", "namaste", "hola"]) {
            return "Hello! Tell me what to play."
        }
        if c.contains("how are you") || c.contains("kaise ho") {
            return "I am great and ready to play music. What should I play?"
        }
        if c.contains("what can you do") || c == "help" || c.contains("features") {
            return "I can play songs and playlists, control playback, change volume and speed, shuffle, repeat, navigate, and answer questions. Try: play arijit singh."
        }
        if c.contains("auto fix") || c.contains("fix playback") {
            return "Playback check done. If a song fails, I will skip to the next one."
        }
        if has(["unmute", "full volume", "volume full", "awaz full karo"]) {
            onSetSystemVolume?(1)
            return "Full volume."
        }
        if c.contains("speed") {
            let numberPattern = #"(\d+(?:\.\d+)?)\s*x?"#
            let regex = try? NSRegularExpression(pattern: numberPattern)
            let ns = c as NSString
            if let match = regex?.firstMatch(
                in: c, range: NSRange(location: 0, length: ns.length)),
               let value = Double(ns.substring(with: match.range(at: 1))),
               c.contains("set") || c.contains("to") {
                let rate = min(max(value, 0.5), 2.0)
                player.setRate(Float(rate))
                return "Speed \(rate)x."
            }
            if c.contains("normal") || c.contains("reset") {
                player.setRate(1)
                return "Speed reset to normal."
            }
            if c.contains("faster") || c.contains("fast") || c.contains("badhao") {
                let rate = min(Double(player.playbackRate) + 0.15, 2.0)
                player.setRate(Float(rate))
                return "Speed \(rate)x."
            }
            if c.contains("slower") || c.contains("slow") || c.contains("kam karo") {
                let rate = max(Double(player.playbackRate) - 0.15, 0.5)
                player.setRate(Float(rate))
                return "Speed \(rate)x."
            }
        }
        if c.contains("go home") || c == "home" || c.contains("home kholo") {
            onNavigate?("home"); return "Opening home."
        }
        if c.contains("library") || c.contains("my songs") {
            onNavigate?("library"); return "Opening your library."
        }
        if c.contains("open search") || c == "search" {
            onNavigate?("search"); return "Opening search."
        }
        if c.contains("settings") {
            onNavigate?("settings"); return "Opening settings."
        }
        if has(["pause", "stop", "ruko", "rok do", "band karo gana", "पॉज़", "रुको"]) {
            player.pause(); return "Paused."
        }
        if has(["resume", "play", "continue", "chalao", "shuru karo", "चलाओ"]) {
            player.play(); return "Playing."
        }
        if has(["next", "next song", "skip", "agla", "agla gana", "अगला"]) {
            Task { await player.next(auto: false) }; return "Next song."
        }
        if has(["previous", "previous song", "back", "pichla", "pichla gana", "पिछला"]) {
            Task { await player.previous() }; return "Previous song."
        }
        if c.contains("restart") || c.contains("from start")
            || c.contains("shuru se") {
            player.seek(to: 0); return "Restarting."
        }
        if c.contains("shuffle off") || c.contains("shuffle band") {
            player.shuffleEnabled = false
            return "Shuffle off."
        }
        if c.contains("shuffle") {
            player.shuffleEnabled = true
            return "Shuffle on."
        }
        if c.contains("repeat off") || c.contains("repeat band") {
            player.repeatMode = .off; return "Repeat off."
        }
        if c.contains("repeat one") || c.contains("repeat this") {
            player.repeatMode = .one; return "Repeating this song."
        }
        if c.contains("repeat") {
            player.repeatMode = .all; return "Repeating all."
        }
        if has(["mute", "awaz band", "chup karo"]) {
            onSetSystemVolume?(0); return "Muted."
        }
        if c.contains("volume up") || c.contains("awaz badhao")
            || c.contains("louder") {
            onSetSystemVolume?(min(1, currentSystemVolume() + 0.15))
            return "Volume up."
        }
        if c.contains("volume down") || c.contains("awaz kam")
            || c.contains("quieter") {
            onSetSystemVolume?(max(0, currentSystemVolume() - 0.15))
            return "Volume down."
        }
        if c.contains("music video") || c.contains("video kholo") {
            onOpenMusicVideo?(); return "Opening music video."
        }
        if c.contains("what is playing") || c.contains("what's playing")
            || c.contains("kaun sa gana") || c.contains("which song") {
            if let song = player.currentSong {
                let artist = song.artists.map(\.name).joined(separator: ", ")
                return artist.isEmpty ? "Now playing \(song.title)."
                    : "Now playing \(song.title) by \(artist)."
            }
            return "Nothing is playing."
        }
        if c.contains("what is next") || c.contains("what's next")
            || c.contains("agla kya") {
            let queue = player.queue
            let idx = player.currentIndex + 1
            if idx >= 0 && idx < queue.count {
                return "Next is \(queue[idx].title)."
            }
            return "Nothing queued next."
        }
        if let seconds = parseSeekSeconds(c, forward: true) {
            player.seek(to: player.currentTime + seconds)
            return "Forward \(Int(seconds)) seconds."
        }
        if let seconds = parseSeekSeconds(c, forward: false) {
            player.seek(to: max(0, player.currentTime - seconds))
            return "Back \(Int(seconds)) seconds."
        }
        return nil
    }

    private func currentSystemVolume() -> Float {
        AVAudioSession.sharedInstance().outputVolume
    }

    private func parseSeekSeconds(_ c: String, forward: Bool) -> TimeInterval? {
        let words = forward ? ["forward", "aage"] : ["backward", "back", "peeche"]
        guard words.contains(where: { c.contains($0) }) else { return nil }
        let regex = try? NSRegularExpression(pattern: #"(\d+)"#)
        let ns = c as NSString
        guard let match = regex?.firstMatch(
            in: c, range: NSRange(location: 0, length: ns.length)),
              let value = Double(ns.substring(with: match.range(at: 1)))
        else { return 10 }
        return min(max(value, 1), 300)
    }

    // MARK: Play command parsing

    struct PlayCommand {
        var query: String
        var wantsPlaylist: Bool
        var preferLibrary: Bool
        var wantsNext: Bool
        var wantsShuffle: Bool
    }

    func parsePlayCommand(_ command: String) -> PlayCommand? {
        guard command.hasPrefix("play ") else { return nil }
        var rest = String(command.dropFirst(5)).trimmingCharacters(in: .whitespaces)
        let controls = ["next song", "previous song", "pause", "resume", "shuffle",
                        "repeat", "volume", "music video"]
        if controls.contains(where: { rest == $0 || rest.hasPrefix($0 + " ") })
            && !rest.contains("playlist") {
            return nil
        }
        let preferLibrary = rest.contains("my ") || rest.contains("our ")
            || rest.contains("liked")
        let wantsPlaylist = rest.contains("playlist") || rest.contains("mix")
            || rest.contains("album")
        let wantsNext = rest.contains("next") || rest.contains("queue")
        let wantsShuffle = rest.contains("shuffle")
        for token in ["my ", "our ", "the ", "playlist", "mix", "album",
                      "next", "queue", "shuffle", "please", "songs", "song"] {
            rest = rest.replacingOccurrences(of: token, with: " ")
        }
        let query = rest.replacingOccurrences(of: "\\s+", with: " ",
                                              options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        if query.isEmpty && !preferLibrary { return nil }
        return PlayCommand(query: query, wantsPlaylist: wantsPlaylist,
                           preferLibrary: preferLibrary, wantsNext: wantsNext,
                           wantsShuffle: wantsShuffle)
    }

    static func normalizeMatch(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "[^a-z0-9\\s]", with: " ",
                                  options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    // MARK: playDirect

    func playDirect(query rawQuery: String, wantsPlaylist: Bool,
                    preferLibrary: Bool, wantsNext: Bool,
                    wantsShuffle: Bool) async -> String {
        var query = rawQuery.trimmingCharacters(in: .whitespaces)
        let player = PlayerEngine.shared

        // 1. Library / liked first.
        if preferLibrary || wantsPlaylist || query.contains("liked") {
            if query.contains("liked") || query.isEmpty {
                let liked = await likedSongsProvider?() ?? []
                if !liked.isEmpty {
                    if wantsNext {
                        liked.forEach { player.addToQueue($0) }
                        return "Queued your liked songs."
                    }
                    await player.play(songs: liked, startIndex: 0, shuffle: wantsShuffle)
                    return "Playing your liked songs."
                }
            }
            let playlists = await playlistsProvider?() ?? []
            var best: OTAppLibraryPlaylistRef?
            var bestScore = 0
            let normalizedQuery = Self.normalizeMatch(query)
            for playlist in playlists {
                let name = Self.normalizeMatch(playlist.name)
                let score: Int
                if name == normalizedQuery {
                    score = 100
                } else if name.contains(normalizedQuery) && !normalizedQuery.isEmpty {
                    score = 80
                } else {
                    let queryTokens = Set(normalizedQuery.split(separator: " ").map(String.init))
                    let nameTokens = Set(name.split(separator: " ").map(String.init))
                    let overlap = queryTokens.intersection(nameTokens).count
                    score = queryTokens.isEmpty ? 0
                        : Int(Double(overlap) / Double(queryTokens.count) * 60)
                }
                if score > bestScore { bestScore = score; best = playlist }
            }
            if let best, bestScore >= 45, !best.songs.isEmpty {
                if wantsNext {
                    best.songs.forEach { player.addToQueue($0) }
                    return "Queued \(best.name)."
                }
                await player.play(songs: best.songs, startIndex: 0, shuffle: wantsShuffle)
                return "Playing \(best.name)."
            }
        }

        if query.isEmpty {
            return "Tell me a song or playlist name."
        }

        // 2. Spelling correction via suggestions.
        query = await OTAppOpenTuneAiService.resolveCorrectedQuery(query)

        // 3. Playlist search.
        if wantsPlaylist {
            if let sections = try? await InnerTube.shared.search(
                query: query, filter: .playlists) {
                for item in sections.flatMap(\.items) {
                    if case .playlist(let playlist) = item,
                       let page = try? await InnerTube.shared.playlist(
                        browseId: playlist.id),
                       !page.songs.isEmpty {
                        if wantsNext {
                            page.songs.forEach { player.addToQueue($0) }
                            return "Queued \(playlist.title)."
                        }
                        await player.play(songs: page.songs, startIndex: 0,
                                    shuffle: wantsShuffle)
                        return "Playing \(playlist.title)."
                    }
                }
            }
            // 4. Album / movie / collection search.
            if let sections = try? await InnerTube.shared.search(
                query: query, filter: .albums) {
                for item in sections.flatMap(\.items) {
                    if case .album(let album) = item,
                       let page = try? await InnerTube.shared.album(
                        browseId: album.id),
                       !page.songs.isEmpty {
                        await player.play(songs: page.songs, startIndex: 0,
                                    shuffle: wantsShuffle)
                        return "Playing \(album.title)."
                    }
                }
            }
        }

        // 5. Downloaded / offline songs.
        let downloaded = await downloadedSongsProvider?() ?? []
        if !downloaded.isEmpty {
            let normalizedQuery = Self.normalizeMatch(query)
            var best: SongItem?
            var bestScore = 0
            for song in downloaded {
                let title = Self.normalizeMatch(song.title)
                let score: Int
                if title == normalizedQuery {
                    score = 100
                } else if title.hasPrefix(normalizedQuery) {
                    score = 92
                } else if title.contains(normalizedQuery) {
                    score = 84
                } else {
                    let queryTokens = normalizedQuery.split(separator: " ").map(String.init)
                    let hits = queryTokens.filter { title.contains($0) }.count
                    score = queryTokens.isEmpty ? 0
                        : Int(Double(hits) / Double(queryTokens.count) * 76)
                }
                if score > bestScore { bestScore = score; best = song }
            }
            let threshold = isOnline ? 76 : 48
            if let best, bestScore >= threshold {
                if wantsNext {
                    player.playNext(best)
                    return "Playing next: \(best.title)."
                }
                await player.play(songs: [best], startIndex: 0, shuffle: false)
                return "Playing \(best.title)."
            }
            if !isOnline {
                return "That song is not downloaded. You are offline."
            }
        } else if !isOnline {
            return "You are offline and no downloads match."
        }

        // 6. Direct song search.
        let songs = await OTAppInnerTubeSongSearch().searchSongs(query)
        if songs.isEmpty {
            return "I could not find \(query)."
        }
        if wantsPlaylist || songs.count > 1 && wantsShuffle {
            let queue = Array(songs.prefix(15))
            if wantsNext {
                queue.forEach { player.addToQueue($0) }
                return "Queued \(query) mix."
            }
            await player.play(songs: queue, startIndex: 0, shuffle: wantsShuffle)
            return "Playing \(query) mix."
        }
        let first = songs[0]
        if wantsNext {
            player.playNext(first)
            return "Playing next: \(first.title)."
        }
        await player.playRadio(from: first)
        return "Playing \(first.title)."
    }
}

extension OTAppGlobalWakeWordController: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if self.isOverlayVisible && self.overlayPhase == "reply" {
                self.scheduleHide(afterMs: 2400)
            }
        }
    }
}
