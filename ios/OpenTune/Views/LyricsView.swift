import SwiftUI

struct LyricsView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss

    @ObservedObject private var player = AudioPlayerManager.shared
    @ObservedObject private var settings = SettingsStore.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Toggle("Hinglish", isOn: $settings.hinglishLyrics)
                        .toggleStyle(.button)
                        .tint(palette.primaryAccent)

                    Menu {
                        ForEach(LyricsProviderOption.allCases) { prov in
                            Button(prov.rawValue) {
                                settings.lyricsProvider = prov
                                if let song = player.currentSong {
                                    Task {
                                        player.isLoadingLyrics = true
                                        player.lyrics = await OpenTuneAPI.shared.fetchLyrics(for: song, provider: prov)
                                        player.isLoadingLyrics = false
                                    }
                                }
                            }
                        }
                    } label: {
                        Label(settings.lyricsProvider.rawValue, systemImage: "music.quarternote.3")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frostedCard(palette, cornerRadius: 12)
                    }

                    Spacer()

                    Picker("Font", selection: Binding(
                        get: { settings.lyricsFont },
                        set: { settings.lyricsFont = $0 }
                    )) {
                        ForEach(LyricsFontStyle.allCases) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 190)
                }
                .padding(.horizontal, 16)

                if player.isLoadingLyrics {
                    Spacer()
                    ProgressView("Fetching lyrics...")
                        .tint(palette.primaryAccent)
                    Spacer()
                } else if let result = player.lyrics, !result.lines.isEmpty {
                    let currentMs = Int(player.currentTime * 1000) + Int(settings.lyricsOffsetMs)
                    let activeIndex = result.isSynced
                        ? (result.lines.lastIndex(where: { $0.timeMs <= currentMs }) ?? 0)
                        : -1

                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 16) {
                                ForEach(Array(result.lines.enumerated()), id: \.element.id) { idx, line in
                                    let isActive = idx == activeIndex
                                    let display = settings.hinglishLyrics
                                        ? OpenTuneAPI.shared.toHinglish(line.text)
                                        : line.text

                                    Text(display)
                                        .font(fontForStyle(settings.lyricsFont, active: isActive))
                                        .foregroundColor(isActive || !result.isSynced ? palette.textPrimary : palette.textSecondary.opacity(0.65))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id(line.id)
                                        .onTapGesture {
                                            if result.isSynced && line.timeMs > 0 {
                                                player.seek(to: Double(line.timeMs) / 1000.0)
                                            }
                                        }
                                }
                            }
                            .padding(20)
                        }
                        .onChange(of: activeIndex) { newIdx in
                            if newIdx >= 0 && newIdx < result.lines.count {
                                withAnimation(.easeInOut(duration: 0.25)) {
                                    proxy.scrollTo(result.lines[newIdx].id, anchor: .center)
                                }
                            }
                        }
                    }

                    Text("Provider: \(result.provider)")
                        .font(.system(size: 11))
                        .foregroundColor(palette.textSecondary)
                        .padding(.bottom, 8)
                } else {
                    Spacer()
                    Text("No lyrics available for this song.")
                        .foregroundColor(palette.textSecondary)
                    Spacer()
                }
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Lyrics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func fontForStyle(_ style: LyricsFontStyle, active: Bool) -> Font {
        let base = CGFloat(settings.lyricsFontSize)
        let size: CGFloat = active ? base + 3 : base
        let weight: Font.Weight = active ? .bold : .semibold
        switch style {
        case .system: return .system(size: size, weight: weight, design: .default)
        case .rounded: return .system(size: size, weight: weight, design: .rounded)
        case .serif: return .system(size: size, weight: weight, design: .serif)
        case .mono: return .system(size: max(12, size - 2), weight: weight, design: .monospaced)
        }
    }
}
