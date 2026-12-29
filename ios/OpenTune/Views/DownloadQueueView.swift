import SwiftUI

struct DownloadQueueView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if !player.downloadingIds.isEmpty {
                        Text("Downloading (\(player.downloadingIds.count))")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(palette.primaryAccent)
                            .padding(.horizontal, 16)
                    }

                    if player.downloadedSongs.isEmpty && player.downloadingIds.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "arrow.down.circle")
                                .font(.system(size: 38))
                                .foregroundColor(palette.textSecondary.opacity(0.6))
                            Text("No offline downloads yet")
                                .foregroundColor(palette.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 80)
                    } else {
                        ForEach(player.downloadedSongs) { song in
                            SongRowView(song: song, palette: palette, isCurrent: player.currentSong?.id == song.id) {
                                Task { await player.play(song: song, queue: player.downloadedSongs) }
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Download Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
