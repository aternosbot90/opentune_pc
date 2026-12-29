import SwiftUI

struct TogetherView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared

    @State private var roomCode = String(Int.random(in: 100000...999999))
    @State private var joinCode = ""
    @State private var isConnected = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Host Listening Room") {
                    HStack {
                        Text("Room Code")
                        Spacer()
                        Text(roomCode)
                            .font(.system(.title3, design: .monospaced).bold())
                            .foregroundColor(palette.primaryAccent)
                    }
                    ShareLink(item: "Join my OpenTune Music Together room: \(roomCode)") {
                        Label("Invite Friends", systemImage: "person.2.fill")
                    }
                }

                Section("Join Room") {
                    TextField("Enter 6-digit room code", text: $joinCode)
                        .keyboardType(.numberPad)
                    Button(isConnected ? "Connected to \(joinCode)" : "Join Room") {
                        if !joinCode.isEmpty {
                            isConnected = true
                        }
                    }
                }

                if let song = player.currentSong {
                    Section("Currently Synced Track") {
                        Text("\(song.title) — \(song.artist)")
                    }
                }
            }
            .navigationTitle("Music Together")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
