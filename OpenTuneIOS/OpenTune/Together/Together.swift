import Foundation
import Combine
import Network

// Mirrors together/*.kt (Music Together: host/guest synced listening).
// Link format and message JSON follow TogetherLink.kt / TogetherMessages.kt.
// Full host server uses NWListener; guest uses NWConnection (TCP, newline JSON).

struct TogetherLink: Equatable {
    var host: String
    var port: Int
    var roomCode: String

    var urlString: String { "opentune://together?host=\(host)&port=\(port)&code=\(roomCode)" }

    static func parse(_ string: String) -> TogetherLink? {
        guard let comps = URLComponents(string: string),
              comps.scheme == "opentune", comps.host == "together" else { return nil }
        let items = Dictionary(uniqueKeysWithValues: (comps.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        guard let host = items["host"], !host.isEmpty else { return nil }
        return TogetherLink(host: host,
                            port: Int(items["port"] ?? "") ?? Prefs.int(PrefKey.togetherDefaultPort, 3939),
                            roomCode: items["code"] ?? "")
    }
}

struct TogetherMessage: Codable {
    var type: String            // hello | state | play | pause | seek | queue | addTrack | ping
    var displayName: String?
    var songId: String?
    var title: String?
    var artist: String?
    var positionMs: Int64?
    var isPlaying: Bool?
    var queue: [String]?
    var sentAtMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
}

@MainActor
final class TogetherSession: ObservableObject {
    @Published var isHosting = false
    @Published var isConnected = false
    @Published var peers: [String] = []
    @Published var roomCode = ""
    @Published var statusText = "Not connected"

    private var listener: NWListener?
    private var connections: [NWConnection] = []

    func host() {
        roomCode = String((0..<6).map { _ in "ABCDEFGHJKMNPQRSTUVWXYZ23456789".randomElement()! })
        let port = NWEndpoint.Port(rawValue: UInt16(Prefs.int(PrefKey.togetherDefaultPort, 3939))) ?? 3939
        do {
            listener = try NWListener(using: .tcp, on: port)
        } catch {
            statusText = "Could not start host: \(error.localizedDescription)"
            return
        }
        listener?.newConnectionHandler = { [weak self] conn in
            Task { @MainActor in
                self?.connections.append(conn)
                self?.receive(on: conn)
                conn.start(queue: .main)
            }
        }
        listener?.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                if case .ready = state {
                    self?.isHosting = true
                    self?.statusText = "Hosting — share the invite link"
                }
            }
        }
        listener?.start(queue: .main)
    }

    func join(link: TogetherLink) {
        let conn = NWConnection(
            host: NWEndpoint.Host(link.host),
            port: NWEndpoint.Port(rawValue: UInt16(link.port)) ?? 3939,
            using: .tcp)
        connections = [conn]
        roomCode = link.roomCode
        conn.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                switch state {
                case .ready:
                    self?.isConnected = true
                    self?.statusText = "Connected to host"
                    self?.send(TogetherMessage(
                        type: "hello",
                        displayName: Prefs.string(PrefKey.togetherDisplayName, "Guest")))
                case .failed(let e):
                    self?.statusText = "Connection failed: \(e.localizedDescription)"
                default: break
                }
            }
        }
        receive(on: conn)
        conn.start(queue: .main)
    }

    func stop() {
        listener?.cancel(); listener = nil
        connections.forEach { $0.cancel() }; connections = []
        isHosting = false; isConnected = false; peers = []
        statusText = "Not connected"
    }

    func broadcastState() {
        let player = PlayerEngine.shared
        send(TogetherMessage(
            type: "state",
            songId: player.currentSong?.id,
            title: player.currentSong?.title,
            artist: player.currentSong?.artistNames,
            positionMs: Int64(player.currentTime * 1000),
            isPlaying: player.isPlaying,
            queue: player.queue.map(\.id)))
    }

    private func send(_ message: TogetherMessage) {
        guard let data = try? JSONEncoder().encode(message) else { return }
        var framed = data; framed.append(0x0A)
        for conn in connections { conn.send(content: framed, completion: .idempotent) }
    }

    private func receive(on conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, _ in
            Task { @MainActor in
                guard let self else { return }
                if let data {
                    for line in data.split(separator: 0x0A) {
                        if let msg = try? JSONDecoder().decode(TogetherMessage.self, from: Data(line)) {
                            await self.handle(msg)
                        }
                    }
                }
                if !isComplete { self.receive(on: conn) }
            }
        }
    }

    private func handle(_ msg: TogetherMessage) async {
        switch msg.type {
        case "hello":
            if let name = msg.displayName, !peers.contains(name) { peers.append(name) }
            if isHosting { broadcastState() }
        case "state", "play":
            // Guest follows host (TogetherGuestPlaybackPlanner equivalent, simplified:
            // same song + position within 2s, else reload).
            guard !isHosting, let songId = msg.songId else { return }
            let player = PlayerEngine.shared
            if player.currentSong?.id != songId {
                let song = SongItem(id: songId, title: msg.title ?? songId,
                                    artists: [ArtistRef(id: nil, name: msg.artist ?? "")])
                await player.play(songs: [song])
            }
            if let pos = msg.positionMs {
                let target = Double(pos) / 1000
                if abs(player.currentTime - target) > 2 { player.seek(to: target) }
            }
            if msg.isPlaying == true { player.play() } else { player.pause() }
        case "pause":
            if !isHosting { PlayerEngine.shared.pause() }
        default:
            break
        }
    }
}
