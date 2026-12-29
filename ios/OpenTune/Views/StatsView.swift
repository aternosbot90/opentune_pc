import SwiftUI

struct StatsView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared
    @State private var showYearInMusic = false

    private var totalPlays: Int {
        player.playCounts.values.reduce(0, +)
    }

    private var topArtists: [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for song in player.historySongs {
            let c = player.playCounts[song.id] ?? 1
            counts[song.artist, default: 0] += c
        }
        return counts.sorted { $0.value > $1.value }.prefix(6).map { ($0.key, $0.value) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        statCard(title: "Total Plays", value: "\(totalPlays)", icon: "play.circle.fill")
                        statCard(title: "Liked Songs", value: "\(player.likedSongs.count)", icon: "heart.fill")
                        statCard(title: "Downloads", value: "\(player.downloadedSongs.count)", icon: "arrow.down.circle.fill")
                        statCard(title: "Playlists", value: "\(player.playlists.count)", icon: "music.note.list")
                    }
                    .padding(.horizontal, 16)

                    if !topArtists.isEmpty {
                        Text("Top Artists")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(palette.textPrimary)
                            .padding(.horizontal, 16)

                        VStack(spacing: 8) {
                            ForEach(Array(topArtists.enumerated()), id: \.offset) { idx, item in
                                HStack {
                                    Text("#\(idx + 1)")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(palette.primaryAccent)
                                        .frame(width: 28)
                                    Text(item.name)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(palette.textPrimary)
                                    Spacer()
                                    Text("\(item.count) plays")
                                        .font(.system(size: 13))
                                        .foregroundColor(palette.textSecondary)
                                }
                                .padding(12)
                                .frostedCard(palette, cornerRadius: 12)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if !player.historySongs.isEmpty {
                        Text("Recently Played")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(palette.textPrimary)
                            .padding(.horizontal, 16)

                        LazyVStack(spacing: 4) {
                            ForEach(player.historySongs.prefix(20)) { song in
                                SongRowView(song: song, palette: palette, isCurrent: player.currentSong?.id == song.id) {
                                    Task { await player.play(song: song, queue: player.historySongs) }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Stats & Insights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("2026 Wrapped") { showYearInMusic = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .fullScreenCover(isPresented: $showYearInMusic) {
                YearInMusicView(palette: palette)
            }
        }
    }

    private func statCard(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(palette.primaryAccent)
            Text(value)
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(palette.textPrimary)
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(palette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .frostedCard(palette, cornerRadius: 16)
    }
}
