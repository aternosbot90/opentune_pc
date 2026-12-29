import SwiftUI

struct YearInMusicView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared

    private var totalPlays: Int { player.playCounts.values.reduce(0, +) }
    private var topSong: SongItem? {
        let bestId = player.playCounts.max { $0.value < $1.value }?.key
        return player.historySongs.first(where: { $0.id == bestId }) ?? player.historySongs.first
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [palette.primaryAccent.opacity(0.45), palette.background, Color.black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 26))
                            .foregroundColor(.white.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)

                Spacer()

                Text("2026")
                    .font(.system(size: 64, weight: .black, design: .rounded))
                    .foregroundColor(.white)

                Text("Your Year in Music")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.white.opacity(0.9))

                VStack(spacing: 12) {
                    Text("\(totalPlays) Total Plays")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(palette.primaryAccent)
                    Text("\(player.likedSongs.count) Liked • \(player.downloadedSongs.count) Offline")
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.75))
                }
                .padding(20)
                .frostedCard(palette, cornerRadius: 20)

                if let topSong {
                    VStack(spacing: 10) {
                        Text("TOP TRACK")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.5)
                            .foregroundColor(.white.opacity(0.7))
                        SongArtworkView(url: topSong.highResThumbnailURL, cornerRadius: 18)
                            .frame(width: 150, height: 150)
                        Text(topSong.title)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(topSong.artist)
                            .font(.system(size: 14))
                            .foregroundColor(.white.opacity(0.75))
                    }
                    .padding(.horizontal, 24)
                }

                Spacer()
            }
        }
    }
}
