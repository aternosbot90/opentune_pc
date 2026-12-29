import SwiftUI

struct HomeView: View {
    let palette: OpenTunePalette
    let style: UiDesignStyle
    let onOpenSettings: () -> Void

    @ObservedObject private var player = AudioPlayerManager.shared
    @ObservedObject private var settings = SettingsStore.shared
    @State private var sections: [HomeSection] = []
    @State private var isLoading = false
    @State private var selectedChip = "All"

    @State private var showAi = false
    @State private var showStats = false
    @State private var showCharts = false
    @State private var showCarMode = false

    private let chips = ["All", "Podcasts", "Sleep", "Sad", "Party", "Relax", "Feel good", "Commute", "Workout", "Focus", "Energize"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerBar
                if settings.showHomeChips {
                    chipBar
                }

                if isLoading && sections.isEmpty {
                    ForEach(0..<3, id: \.self) { _ in shimmerSection }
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
        .sheet(isPresented: $showAi) { AiAssistantView(palette: palette) }
        .sheet(isPresented: $showStats) { StatsView(palette: palette) }
        .sheet(isPresented: $showCharts) { ChartsView(palette: palette) }
        .fullScreenCover(isPresented: $showCarMode) { CarModeView(palette: palette) }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(palette.primaryAccent.opacity(0.18))
                    .frame(width: 34, height: 34)
                Image(systemName: "music.note")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(palette.primaryAccent)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("OpenTune")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(palette.textPrimary)
                if style == .studio || style == .bitchord {
                    Text(style == .studio ? "Studio Edition" : "BitChord Mode")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(palette.primaryAccent)
                }
            }

            Spacer()

            headerIconButton("sparkles") { showAi = true }
            headerIconButton("chart.bar.fill") { showStats = true }
            headerIconButton("flame.fill") { showCharts = true }
            headerIconButton("car.fill") { showCarMode = true }
            headerIconButton("gearshape.fill", action: onOpenSettings)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private func headerIconButton(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15))
                .foregroundColor(palette.textPrimary)
                .frame(width: 34, height: 34)
                .frostedCard(palette, cornerRadius: 17)
        }
        .buttonStyle(.plain)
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
                            .background(Capsule().fill(active ? palette.primaryAccent : palette.surfaceElevated))
                            .overlay(Capsule().stroke(palette.border, lineWidth: active ? 0 : 1))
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
                SongArtworkView(url: song.highResThumbnailURL, cornerRadius: palette.cornerRadius)
                    .frame(width: 152, height: 152)
                    .overlay(
                        RoundedRectangle(cornerRadius: palette.cornerRadius, style: .continuous)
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
        sections = await OpenTuneAPI.shared.fetchHomeSections(gl: settings.contentCountry, hl: settings.contentLang)
        isLoading = false
    }

    private func loadMood(_ chip: String) async {
        if chip == "All" {
            await loadHome()
            return
        }
        isLoading = true
        let results = (try? await OpenTuneAPI.shared.search(query: "\(chip) music hits", type: .song, gl: settings.contentCountry, hl: settings.contentLang)) ?? []
        if !results.isEmpty {
            sections = [HomeSection(title: "\(chip) Mix", items: results)]
        }
        isLoading = false
    }
}
