import SwiftUI

struct AlwaysOnDisplayView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 24) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white.opacity(0.5))
                            .padding(12)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(context.date, style: .time)
                        .font(.system(size: 64, weight: .thin, design: .rounded))
                        .foregroundColor(.white.opacity(0.88))
                }

                if let song = player.currentSong {
                    VStack(spacing: 6) {
                        Text(song.title)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(palette.primaryAccent)
                            .lineLimit(1)
                        Text(song.artist)
                            .font(.system(size: 15))
                            .foregroundColor(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 32)

                    HStack(spacing: 36) {
                        Button { Task { await player.previous() } } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 22))
                                .foregroundColor(.white.opacity(0.7))
                        }
                        .buttonStyle(.plain)

                        Button { player.togglePlayPause() } label: {
                            Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 54))
                                .foregroundColor(.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)

                        Button { Task { await player.next() } } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 22))
                                .foregroundColor(.white.opacity(0.7))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()
            }
        }
    }
}
