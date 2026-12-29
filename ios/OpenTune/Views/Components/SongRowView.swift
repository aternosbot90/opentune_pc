import SwiftUI

struct SongArtworkView: View {
    let url: URL?
    let cornerRadius: CGFloat

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .scaledToFill()
            case .failure, .empty:
                ZStack {
                    Color.white.opacity(0.08)
                    Image(systemName: "music.note")
                        .foregroundColor(.secondary)
                }
            @unknown default:
                Color.white.opacity(0.08)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct SongRowView: View {
    let song: SongItem
    let palette: OpenTunePalette
    let isCurrent: Bool
    let onTap: () -> Void

    @ObservedObject private var player = AudioPlayerManager.shared

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onTap) {
                HStack(spacing: 12) {
                    SongArtworkView(url: song.highResThumbnailURL, cornerRadius: 10)
                        .frame(width: 52, height: 52)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(isCurrent ? palette.primaryAccent : Color.clear, lineWidth: 1.5)
                        )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(song.title)
                            .font(.system(size: 15, weight: isCurrent ? .semibold : .medium))
                            .foregroundColor(isCurrent ? palette.primaryAccent : palette.textPrimary)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            Text(song.artist)
                                .font(.system(size: 13))
                                .foregroundColor(palette.textSecondary)
                                .lineLimit(1)
                            if song.duration > 0 || !(song.durationText ?? "").isEmpty {
                                Text("• \(song.displayDuration)")
                                    .font(.system(size: 12))
                                    .foregroundColor(palette.textSecondary.opacity(0.8))
                            }
                        }
                    }

                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if player.downloadingIds.contains(song.id) {
                ProgressView()
                    .scaleEffect(0.8)
                    .tint(palette.primaryAccent)
            } else if player.isDownloaded(song) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 15))
                    .foregroundColor(palette.primaryAccent)
            }

            Button {
                player.toggleLike(song)
            } label: {
                Image(systemName: player.isLiked(song) ? "heart.fill" : "heart")
                    .font(.system(size: 15))
                    .foregroundColor(player.isLiked(song) ? palette.primaryAccent : palette.textSecondary)
                    .padding(4)
            }
            .buttonStyle(.plain)

            Menu {
                rowMenuItems
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(palette.textSecondary)
                    .frame(width: 28, height: 32)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .contextMenu {
            rowMenuItems
        }
    }

    @ViewBuilder
    private var rowMenuItems: some View {
        Button {
            player.playNext(song)
        } label: {
            Label("Play Next", systemImage: "text.insert")
        }
        Button {
            player.addToQueue(song)
        } label: {
            Label("Add to Queue", systemImage: "text.append")
        }
        if !player.playlists.isEmpty {
            Menu("Add to Playlist") {
                ForEach(player.playlists) { pl in
                    Button(pl.name) {
                        player.addSong(song, toPlaylist: pl.id)
                    }
                }
            }
        }
        Button {
            Task { await player.downloadSong(song) }
        } label: {
            Label(player.isDownloaded(song) ? "Downloaded" : "Download Offline", systemImage: "arrow.down.circle")
        }
        Button {
            player.toggleLike(song)
        } label: {
            Label(player.isLiked(song) ? "Remove Like" : "Like Song", systemImage: "heart")
        }
        if let shareUrl = URL(string: "https://music.youtube.com/watch?v=\(song.id)") {
            ShareLink(item: shareUrl) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
    }
}
