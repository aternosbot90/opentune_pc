import SwiftUI

struct ChartsView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared
    @ObservedObject private var settings = SettingsStore.shared

    @State private var sections: [HomeSection] = []
    @State private var isLoading = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if isLoading {
                        ProgressView("Loading Charts & New Releases...")
                            .tint(palette.primaryAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    } else {
                        ForEach(sections) { section in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(section.title)
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundColor(palette.textPrimary)
                                    .padding(.horizontal, 16)

                                LazyVStack(spacing: 4) {
                                    ForEach(section.items) { song in
                                        SongRowView(song: song, palette: palette, isCurrent: player.currentSong?.id == song.id) {
                                            Task { await player.play(song: song, queue: section.items) }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Charts & Releases")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                if sections.isEmpty {
                    isLoading = true
                    sections = await OpenTuneAPI.shared.fetchCharts(gl: settings.contentCountry, hl: settings.contentLang)
                    isLoading = false
                }
            }
        }
    }
}
