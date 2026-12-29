import SwiftUI

struct MusicRecognitionView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared
    @ObservedObject private var settings = SettingsStore.shared

    @State private var isScanning = false
    @State private var detectedSong: SongItem?
    @State private var queryFallback = ""
    @State private var showVoice = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()

                Button {
                    showVoice = true
                } label: {
                    ZStack {
                        Circle()
                            .fill(palette.primaryAccent.opacity(isScanning ? 0.28 : 0.14))
                            .frame(width: 150, height: 150)
                        Circle()
                            .fill(palette.primaryAccent)
                            .frame(width: 102, height: 102)
                        Image(systemName: "shazam.logo.fill")
                            .font(.system(size: 42))
                            .foregroundColor(.white)
                    }
                }
                .buttonStyle(.plain)

                Text("Tap to Recognize Song or Hum Lyrics")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(palette.textPrimary)

                HStack(spacing: 10) {
                    TextField("Or type heard lyrics...", text: $queryFallback)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frostedCard(palette, cornerRadius: 14)
                        .submitLabel(.search)
                        .onSubmit { Task { await matchLyrics() } }

                    Button("Find") {
                        Task { await matchLyrics() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.primaryAccent)
                }
                .padding(.horizontal, 24)

                if let detectedSong {
                    SongRowView(song: detectedSong, palette: palette, isCurrent: player.currentSong?.id == detectedSong.id) {
                        Task { await player.play(song: detectedSong) }
                    }
                    .frostedCard(palette, cornerRadius: 14)
                    .padding(.horizontal, 20)
                }

                Spacer()
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Music Recognition")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showVoice) {
                VoiceOverlayView(palette: palette)
            }
        }
    }

    private func matchLyrics() async {
        let q = queryFallback.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isScanning = true
        let hits = (try? await OpenTuneAPI.shared.search(query: q, type: .song, gl: settings.contentCountry, hl: settings.contentLang)) ?? []
        detectedSong = hits.first
        isScanning = false
    }
}
