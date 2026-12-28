import SwiftUI

struct QueueView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack {
                    Text("\(player.queue.count) songs in queue")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(palette.textSecondary)
                    Spacer()
                    Button {
                        player.shuffleEnabled.toggle()
                    } label: {
                        Label("Shuffle", systemImage: "shuffle")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(player.shuffleEnabled ? palette.primaryAccent : palette.textPrimary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(player.queue.enumerated()), id: \.element.id) { idx, song in
                            let isCurrent = idx == player.currentIndex
                            SongRowView(song: song, palette: palette, isCurrent: isCurrent) {
                                Task { await player.play(song: song, queue: player.queue) }
                            }
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(isCurrent ? palette.primaryAccent.opacity(0.14) : Color.clear)
                            )
                            .padding(.horizontal, 8)
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
