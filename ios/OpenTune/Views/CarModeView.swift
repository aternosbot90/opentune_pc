import SwiftUI
import AVKit

struct CarModeView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared

    @State private var searchQuery = ""
    @State private var searchResults: [SongItem] = []
    @State private var showSearch = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 16) {
                HStack {
                    Button { dismiss() } label: {
                        Label("Exit Car", systemImage: "xmark.circle.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        Task { await player.toggleVideoMode() }
                    } label: {
                        Label(player.isVideoMode ? "Video" : "Song", systemImage: player.isVideoMode ? "video.fill" : "music.note")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(palette.primaryAccent))
                    }
                    .buttonStyle(.plain)

                    Button {
                        showSearch.toggle()
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)

                if showSearch {
                    HStack {
                        TextField("Search in Car Mode...", text: $searchQuery)
                            .textFieldStyle(.roundedBorder)
                            .submitLabel(.search)
                            .onSubmit {
                                Task {
                                    searchResults = (try? await OpenTuneAPI.shared.search(query: searchQuery, type: .song)) ?? []
                                }
                            }
                    }
                    .padding(.horizontal, 20)

                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(searchResults) { song in
                                SongRowView(song: song, palette: palette, isCurrent: player.currentSong?.id == song.id) {
                                    Task {
                                        await player.play(song: song, queue: searchResults)
                                        showSearch = false
                                    }
                                }
                            }
                        }
                    }
                } else if let song = player.currentSong {
                    if player.isVideoMode {
                        VideoPlayer(player: player.player)
                            .frame(maxHeight: 240)
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                            .padding(.horizontal, 20)
                    } else {
                        SongArtworkView(url: song.highResThumbnailURL, cornerRadius: 24)
                            .frame(width: 210, height: 210)
                    }

                    VStack(spacing: 4) {
                        Text(song.title)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(song.artist)
                            .font(.system(size: 17))
                            .foregroundColor(.white.opacity(0.7))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 20)

                    if player.showAiOverlay, let exp = player.aiExplanation {
                        Text(exp)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.12)))
                            .padding(.horizontal, 20)
                    }

                    Spacer()

                    HStack(spacing: 28) {
                        Button { Task { await player.previous() } } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 36))
                                .foregroundColor(.white)
                                .frame(width: 72, height: 72)
                                .background(Circle().fill(Color.white.opacity(0.14)))
                        }
                        .buttonStyle(.plain)

                        Button { player.togglePlayPause() } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 40, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 96, height: 96)
                                .background(Circle().fill(palette.primaryAccent))
                        }
                        .buttonStyle(.plain)

                        Button { Task { await player.next() } } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 36))
                                .foregroundColor(.white)
                                .frame(width: 72, height: 72)
                                .background(Circle().fill(Color.white.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        player.triggerAiExplain()
                    } label: {
                        Label("AI Explain", systemImage: "sparkles")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 20)
                } else {
                    Spacer()
                    Text("Play any song to use Car Mode")
                        .foregroundColor(.white.opacity(0.7))
                    Spacer()
                }
            }
            .padding(.top, 12)
        }
    }
}
