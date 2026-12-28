import SwiftUI

struct MoodCategory: Identifiable {
    let id = UUID()
    let title: String
    let query: String
    let color: Color
    let icon: String
}

struct MoodAndGenresView: View {
    let palette: OpenTunePalette

    @ObservedObject private var player = AudioPlayerManager.shared
    @State private var selectedMood: MoodCategory?
    @State private var songs: [SongItem] = []
    @State private var isLoading = false

    private let moods: [MoodCategory] = [
        MoodCategory(title: "Party", query: "party dance club hits", color: Color(hex: 0xEF4444), icon: "sparkles"),
        MoodCategory(title: "Chill", query: "chill lofi relax", color: Color(hex: 0x3B82F6), icon: "cloud.moon.fill"),
        MoodCategory(title: "Workout", query: "workout gym motivation", color: Color(hex: 0xF97316), icon: "bolt.fill"),
        MoodCategory(title: "Focus", query: "deep focus instrumental", color: Color(hex: 0x10B981), icon: "brain.head.profile"),
        MoodCategory(title: "Romance", query: "romantic love songs", color: Color(hex: 0xEC4899), icon: "heart.fill"),
        MoodCategory(title: "Sad", query: "sad emotional acoustic", color: Color(hex: 0x6366F1), icon: "drop.fill"),
        MoodCategory(title: "Commute", query: "road trip driving hits", color: Color(hex: 0x14B8A6), icon: "car.fill"),
        MoodCategory(title: "Sleep", query: "sleep ambient calm", color: Color(hex: 0x8B5CF6), icon: "moon.stars.fill")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Explore Moods & Genres")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(palette.textPrimary)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(moods) { mood in
                        Button {
                            selectedMood = mood
                            Task { await loadMood(mood) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 6) {
                                    Image(systemName: mood.icon)
                                        .font(.system(size: 20, weight: .bold))
                                        .foregroundColor(.white)
                                    Text(mood.title)
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(.white)
                                }
                                Spacer()
                            }
                            .padding(16)
                            .frame(height: 88)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [mood.color, mood.color.opacity(0.65)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)

                if let selectedMood {
                    Text("\(selectedMood.title) Picks")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(palette.textPrimary)
                        .padding(.horizontal, 16)
                        .padding(.top, 6)

                    if isLoading {
                        ProgressView()
                            .tint(palette.primaryAccent)
                            .frame(maxWidth: .infinity)
                            .padding(24)
                    } else {
                        LazyVStack(spacing: 4) {
                            ForEach(songs) { song in
                                SongRowView(song: song, palette: palette, isCurrent: player.currentSong?.id == song.id) {
                                    Task { await player.play(song: song, queue: songs) }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 140)
        }
        .background(palette.background.ignoresSafeArea())
    }

    private func loadMood(_ mood: MoodCategory) async {
        isLoading = true
        songs = (try? await OpenTuneAPI.shared.search(query: mood.query, type: .song)) ?? []
        isLoading = false
    }
}
