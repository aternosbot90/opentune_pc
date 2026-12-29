import SwiftUI

struct QueueView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack(spacing: 14) {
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

                    Button {
                        player.downloadPlaylist(player.queue)
                    } label: {
                        Image(systemName: "arrow.down.circle")
                            .font(.system(size: 16))
                            .foregroundColor(palette.primaryAccent)
                    }
                    .buttonStyle(.plain)

                    Button {
                        player.clearQueue()
                    } label: {
                        Text("Clear")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.red)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                List {
                    ForEach(Array(player.queue.enumerated()), id: \.element.id) { idx, song in
                        let isCurrent = idx == player.currentIndex
                        SongRowView(song: song, palette: palette, isCurrent: isCurrent) {
                            Task { await player.play(song: song, queue: player.queue) }
                        }
                        .listRowBackground(isCurrent ? palette.primaryAccent.opacity(0.14) : Color.clear)
                        .listRowInsets(EdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6))
                    }
                    .onDelete(perform: player.removeFromQueue)
                    .onMove(perform: player.moveInQueue)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
