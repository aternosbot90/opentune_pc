import SwiftUI

struct DetailCollectionView: View {
    let title: String
    let subtitle: String
    let artworkURL: URL?
    let initialSongs: [SongItem]
    let searchQueryFallback: String?
    let palette: OpenTunePalette
    var playlistId: String? = nil

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared
    @ObservedObject private var settings = SettingsStore.shared

    @State private var songs: [SongItem] = []
    @State private var isLoading = false

    private var displayedSongs: [SongItem] {
        if let playlistId, let pl = player.playlists.first(where: { $0.id == playlistId }) {
            return pl.songs
        }
        return songs
    }

    private var isAlreadySavedPlaylist: Bool {
        player.playlists.contains { $0.name.caseInsensitiveCompare(title) == .orderedSame }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    SongArtworkView(url: artworkURL, cornerRadius: 20)
                        .frame(width: 190, height: 190)
                        .shadow(color: Color.black.opacity(0.35), radius: 18, y: 8)
                        .padding(.top, 12)

                    VStack(spacing: 4) {
                        Text(title)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(palette.textPrimary)
                            .multilineTextAlignment(.center)
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 14))
                                .foregroundColor(palette.textSecondary)
                        }
                    }
                    .padding(.horizontal, 20)

                    HStack(spacing: 10) {
                        Button {
                            if let first = displayedSongs.first {
                                Task { await player.play(song: first, queue: displayedSongs) }
                            }
                        } label: {
                            Label("Play", systemImage: "play.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Capsule().fill(palette.primaryAccent))
                        }
                        .buttonStyle(.plain)

                        Button {
                            if let random = displayedSongs.randomElement() {
                                player.shuffleEnabled = true
                                Task { await player.play(song: random, queue: displayedSongs) }
                            }
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(palette.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .frostedCard(palette, cornerRadius: 24)
                        }
                        .buttonStyle(.plain)

                        Button {
                            player.downloadPlaylist(displayedSongs)
                        } label: {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 18))
                                .foregroundColor(palette.primaryAccent)
                                .frame(width: 44, height: 44)
                                .frostedCard(palette, cornerRadius: 22)
                        }
                        .buttonStyle(.plain)

                        if let playlistId {
                            Button {
                                player.deletePlaylist(id: playlistId)
                                dismiss()
                            } label: {
                                Image(systemName: "trash.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundColor(.red)
                                    .frame(width: 44, height: 44)
                                    .frostedCard(palette, cornerRadius: 22)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                player.createPlaylist(name: title, songs: displayedSongs)
                            } label: {
                                Image(systemName: isAlreadySavedPlaylist ? "checkmark.circle.fill" : "plus.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundColor(isAlreadySavedPlaylist ? palette.primaryAccent : palette.textPrimary)
                                    .frame(width: 44, height: 44)
                                    .frostedCard(palette, cornerRadius: 22)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)

                    if isLoading {
                        ProgressView("Loading tracks...")
                            .tint(palette.primaryAccent)
                            .padding(24)
                    } else {
                        LazyVStack(spacing: 4) {
                            ForEach(displayedSongs) { song in
                                HStack(spacing: 4) {
                                    SongRowView(song: song, palette: palette, isCurrent: player.currentSong?.id == song.id) {
                                        Task { await player.play(song: song, queue: displayedSongs) }
                                    }
                                    if let playlistId {
                                        Button {
                                            player.removeSong(song, fromPlaylist: playlistId)
                                        } label: {
                                            Image(systemName: "minus.circle")
                                                .font(.system(size: 16))
                                                .foregroundColor(palette.textSecondary)
                                                .padding(.trailing, 14)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 40)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                if !initialSongs.isEmpty {
                    songs = initialSongs
                } else if let q = searchQueryFallback, !q.isEmpty {
                    isLoading = true
                    songs = (try? await OpenTuneAPI.shared.search(query: q, type: .song, gl: settings.contentCountry, hl: settings.contentLang)) ?? []
                    isLoading = false
                }
            }
        }
    }
}
