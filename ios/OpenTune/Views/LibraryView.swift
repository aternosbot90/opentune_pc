import SwiftUI

struct LibraryView: View {
    let palette: OpenTunePalette
    let onOpenSettings: () -> Void

    @ObservedObject private var player = AudioPlayerManager.shared
    @State private var selectedSegment = 0
    @State private var newPlaylistName = ""
    @State private var showNewPlaylistAlert = false
    @State private var selectedPlaylist: UserPlaylist?

    private let segments = ["Liked", "Downloads", "Playlists", "History"]

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Library")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(palette.textPrimary)
                Spacer()
                Button {
                    showNewPlaylistAlert = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(palette.textPrimary)
                        .frame(width: 36, height: 36)
                        .frostedCard(palette, cornerRadius: 18)
                }
                .buttonStyle(.plain)

                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 17))
                        .foregroundColor(palette.textPrimary)
                        .frame(width: 36, height: 36)
                        .frostedCard(palette, cornerRadius: 18)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)

            Picker("Library", selection: $selectedSegment) {
                ForEach(0..<segments.count, id: \.self) { idx in
                    Text(segments[idx]).tag(idx)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)

            ScrollView {
                LazyVStack(spacing: 4) {
                    switch selectedSegment {
                    case 0:
                        songList(player.likedSongs, emptyTitle: "No liked songs yet", emptyIcon: "heart")
                    case 1:
                        songList(player.downloadedSongs, emptyTitle: "No offline downloads yet", emptyIcon: "arrow.down.circle")
                    case 2:
                        if player.playlists.isEmpty {
                            emptyState(title: "No playlists yet", icon: "music.note.list")
                        } else {
                            ForEach(player.playlists) { pl in
                                HStack(spacing: 12) {
                                    Button {
                                        selectedPlaylist = pl
                                    } label: {
                                        HStack(spacing: 12) {
                                            RoundedRectangle(cornerRadius: 12)
                                                .fill(palette.primaryAccent.opacity(0.2))
                                                .frame(width: 52, height: 52)
                                                .overlay(
                                                    Image(systemName: "music.note.list")
                                                        .foregroundColor(palette.primaryAccent)
                                                )
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(pl.name)
                                                    .font(.system(size: 16, weight: .semibold))
                                                    .foregroundColor(palette.textPrimary)
                                                Text("\(pl.songs.count) songs")
                                                    .font(.system(size: 13))
                                                    .foregroundColor(palette.textSecondary)
                                            }
                                            Spacer()
                                        }
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        player.deletePlaylist(id: pl.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 15))
                                            .foregroundColor(palette.textSecondary)
                                            .padding(8)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .contextMenu {
                                    Button {
                                        if let first = pl.songs.randomElement() {
                                            player.shuffleEnabled = true
                                            Task { await player.play(song: first, queue: pl.songs) }
                                        }
                                    } label: {
                                        Label("Shuffle Play", systemImage: "shuffle")
                                    }
                                    Button {
                                        player.downloadPlaylist(pl.songs)
                                    } label: {
                                        Label("Download Playlist", systemImage: "arrow.down.circle")
                                    }
                                    Button(role: .destructive) {
                                        player.deletePlaylist(id: pl.id)
                                    } label: {
                                        Label("Delete Playlist", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    default:
                        songList(player.historySongs, emptyTitle: "No listening history yet", emptyIcon: "clock")
                    }
                }
                .padding(.bottom, 140)
            }
        }
        .background(palette.background.ignoresSafeArea())
        .alert("New Playlist", isPresented: $showNewPlaylistAlert) {
            TextField("Playlist name", text: $newPlaylistName)
            Button("Create") {
                player.createPlaylist(name: newPlaylistName)
                newPlaylistName = ""
            }
            Button("Cancel", role: .cancel) { newPlaylistName = "" }
        }
        .sheet(item: $selectedPlaylist) { pl in
            DetailCollectionView(
                title: pl.name,
                subtitle: "\(pl.songs.count) songs",
                artworkURL: pl.songs.first?.highResThumbnailURL,
                initialSongs: pl.songs,
                searchQueryFallback: nil,
                palette: palette,
                playlistId: pl.id
            )
        }
    }

    @ViewBuilder
    private func songList(_ list: [SongItem], emptyTitle: String, emptyIcon: String) -> some View {
        if list.isEmpty {
            emptyState(title: emptyTitle, icon: emptyIcon)
        } else {
            ForEach(list) { song in
                SongRowView(song: song, palette: palette, isCurrent: player.currentSong?.id == song.id) {
                    Task { await player.play(song: song, queue: list) }
                }
            }
        }
    }

    private func emptyState(title: String, icon: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 36))
                .foregroundColor(palette.textSecondary.opacity(0.6))
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(palette.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
    }
}
