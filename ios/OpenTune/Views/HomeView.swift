import SwiftUI

struct HomeView: View {
    let palette: OpenTunePalette
    let style: UiDesignStyle
    let onOpenSettings: () -> Void

    @ObservedObject private var player = AudioPlayerManager.shared
    @State private var sections: [HomeSection] = []
    @State private var isLoading = false
    @State private var selectedChip = "All"

    private let chips = ["All", "Podcasts", "Sleep", "Sad", "Party", "Relax", "Feel good", "Commute", "Workout", "Focus", "Energize"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerBar
                chipBar

                if isLoading && sections.isEmpty {
                    ForEach(0..<3, id: \.self) { _ in
                        shimmerSection
                    }
                } else {
                    ForEach(sections) { section in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(section.title)
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(palette.textPrimary)
                                .padding(.horizontal, 16)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 14) {
                                    ForEach(section.items) { song in
                                        songCard(song)
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 140)
        }
        .background(palette.background.ignoresSafeArea())
        .task {
            if sections.isEmpty {
                await loadHome()
            }
        }
        .refreshable {
            await loadHome()
        }
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(palette.primaryAccent.opacity(0.18))
                    .frame(width: 36, height: 36)
                Image(systemName: "music.note")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(palette.primaryAccent)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("OpenTune")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(palette.textPrimary)
                if style == .studio || style == .bitchord {
                    Text(style == .studio ? "Studio Edition" : "BitChord Mode")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(palette.primaryAccent)
                }
            }

            Spacer()

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18))
                    .foregroundColor(palette.textPrimary)
                    .frame(width: 38, height: 38)
                    .frostedCard(palette, cornerRadius: 19)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private var chipBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chips, id: \.self) { chip in
                    let active = selectedChip == chip
                    Button {
                        selectedChip = chip
                        Task { await loadMood(chip) }
                    } label: {
                        Text(chip)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(active ? .white : palette.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(active ? palette.primaryAccent : palette.surfaceElevated)
                            )
                            .overlay(
                                Capsule()
                                    .stroke(palette.border, lineWidth: active ? 0 : 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func songCard(_ song: SongItem) -> some View {
        Button {
            Task { await player.play(song: song, queue: sections.first(where: { $0.items.contains(song) })?.items) }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                SongArtworkView(url: song.highResThumbnailURL, cornerRadius: style == .hairline ? 8 : 16)
                    .frame(width: 152, height: 152)
                    .overlay(
                        RoundedRectangle(cornerRadius: style == .hairline ? 8 : 16, style: .continuous)
                            .stroke(player.currentSong?.id == song.id ? palette.primaryAccent : palette.border, lineWidth: player.currentSong?.id == song.id ? 2 : 1)
                    )

                Text(song.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(palette.textPrimary)
                    .lineLimit(1)
                    .frame(width: 152, alignment: .leading)

                Text(song.artist)
                    .font(.system(size: 12))
                    .foregroundColor(palette.textSecondary)
                    .lineLimit(1)
                    .frame(width: 152, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
    }

    private var shimmerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            RoundedRectangle(cornerRadius: 6)
                .fill(palette.surfaceElevated)
                .frame(width: 140, height: 20)
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(0..<4, id: \.self) { _ in
                        VStack(alignment: .leading, spacing: 8) {
                            RoundedRectangle(cornerRadius: 16)
                                .fill(palette.surfaceElevated)
                                .frame(width: 152, height: 152)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(palette.surfaceElevated)
                                .frame(width: 120, height: 14)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func loadHome() async {
        isLoading = true
        sections = await OpenTuneAPI.shared.fetchHomeSections()
        isLoading = false
    }

    private func loadMood(_ chip: String) async {
        if chip == "All" {
            await loadHome()
            return
        }
        isLoading = true
        let results = (try? await OpenTuneAPI.shared.search(query: "\(chip) music hits", type: .song)) ?? []
        if !results.isEmpty {
            sections = [HomeSection(title: "\(chip) Mix", items: results)]
        }
        isLoading = false
    }
}
