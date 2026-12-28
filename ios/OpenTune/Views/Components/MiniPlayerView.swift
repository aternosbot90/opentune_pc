import SwiftUI

struct MiniPlayerView: View {
    let palette: OpenTunePalette
    let onExpand: () -> Void

    @ObservedObject private var player = AudioPlayerManager.shared

    var body: some View {
        if let song = player.currentSong {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    SongArtworkView(url: song.highResThumbnailURL, cornerRadius: 10)
                        .frame(width: 44, height: 44)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(palette.textPrimary)
                            .lineLimit(1)
                        Text(song.artist)
                            .font(.system(size: 12))
                            .foregroundColor(palette.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    if player.isLoading {
                        ProgressView()
                            .tint(palette.primaryAccent)
                            .padding(.horizontal, 8)
                    } else {
                        Button {
                            player.togglePlayPause()
                        } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(palette.textPrimary)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        Task { await player.next() }
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(palette.textPrimary)
                            .frame(width: 34, height: 36)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                GeometryReader { geo in
                    let progress = player.duration > 0 ? min(1, max(0, player.currentTime / player.duration)) : 0
                    ZStack(alignment: .leading) {
                        Rectangle().fill(palette.border)
                        Rectangle()
                            .fill(palette.primaryAccent)
                            .frame(width: geo.size.width * progress)
                    }
                }
                .frame(height: 2.5)
            }
            .frostedCard(palette, cornerRadius: 16)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color.black.opacity(0.28), radius: 12, y: 4)
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
            .onTapGesture(perform: onExpand)
        }
    }
}
