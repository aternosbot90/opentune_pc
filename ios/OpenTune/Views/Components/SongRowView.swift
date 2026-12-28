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

                if player.downloadingIds.contains(song.id) {
                    ProgressView()
                        .scaleEffect(0.8)
                        .tint(palette.primaryAccent)
                } else if player.isDownloaded(song) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(palette.primaryAccent)
                }

                Button {
                    player.toggleLike(song)
                } label: {
                    Image(systemName: player.isLiked(song) ? "heart.fill" : "heart")
                        .font(.system(size: 16))
                        .foregroundColor(player.isLiked(song) ? palette.primaryAccent : palette.textSecondary)
                        .padding(6)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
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
        }
    }
}
