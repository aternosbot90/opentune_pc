import SwiftUI

struct AiAssistantView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared
    @ObservedObject private var settings = SettingsStore.shared

    @State private var prompt = ""
    @State private var messages: [AiChatMessage] = [
        AiChatMessage(isUser: false, text: "Ask OpenTune AI to build a mix, play a vibe, or explain the current song.", songs: [])
    ]
    @State private var isThinking = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(messages) { msg in
                            VStack(alignment: msg.isUser ? .trailing : .leading, spacing: 8) {
                                Text(msg.text)
                                    .font(.system(size: 14))
                                    .foregroundColor(msg.isUser ? .white : palette.textPrimary)
                                    .padding(12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(msg.isUser ? palette.primaryAccent : palette.surfaceElevated)
                                    )
                                    .frame(maxWidth: .infinity, alignment: msg.isUser ? .trailing : .leading)

                                ForEach(msg.songs) { song in
                                    SongRowView(song: song, palette: palette, isCurrent: player.currentSong?.id == song.id) {
                                        Task { await player.play(song: song, queue: msg.songs) }
                                    }
                                    .frostedCard(palette, cornerRadius: 12)
                                }
                            }
                        }
                        if isThinking {
                            ProgressView("Building mix...")
                                .tint(palette.primaryAccent)
                                .padding()
                        }
                    }
                    .padding(16)
                }

                HStack(spacing: 10) {
                    TextField("e.g. Late night Punjabi drive mix...", text: $prompt)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frostedCard(palette, cornerRadius: 20)
                        .submitLabel(.send)
                        .onSubmit { Task { await sendPrompt() } }

                    Button {
                        Task { await sendPrompt() }
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 34))
                            .foregroundColor(palette.primaryAccent)
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("OpenTune AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func sendPrompt() async {
        let q = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        prompt = ""
        messages.append(AiChatMessage(isUser: true, text: q, songs: []))
        isThinking = true
        let tracks = (try? await OpenTuneAPI.shared.search(query: q, type: .song, gl: settings.contentCountry, hl: settings.contentLang)) ?? []
        isThinking = false
        let reply = tracks.isEmpty
            ? "Could not find tracks for \"\(q)\". Try another vibe."
            : "Here is a \(tracks.count)-track mix for \"\(q)\":"
        messages.append(AiChatMessage(isUser: false, text: reply, songs: Array(tracks.prefix(8))))
    }
}
