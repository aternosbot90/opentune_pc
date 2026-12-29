import SwiftUI

enum MainTab: Int, CaseIterable {
    case home, search, explore, library

    var title: String {
        switch self {
        case .home: return "Home"
        case .search: return "Search"
        case .explore: return "Explore"
        case .library: return "Library"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .search: return "magnifyingglass"
        case .explore: return "sparkles.rectangle.stack.fill"
        case .library: return "books.vertical.fill"
        }
    }
}

struct ContentView: View {
    @Environment(\.colorScheme) private var systemScheme
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var player = AudioPlayerManager.shared

    @State private var selectedTab: MainTab = .home
    @State private var showNowPlaying = false
    @State private var showSettings = false

    private var palette: OpenTunePalette {
        ThemeResolver.palette(
            style: settings.designStyle,
            mode: settings.themeMode,
            systemScheme: systemScheme,
            dynamicColor: player.dynamicAccentColor,
            useDynamicTheme: settings.dynamicTheme,
            customSeedHex: settings.customSeedHex,
            cornerRadius: settings.cornerRadius,
            disableBlur: settings.disableBlur
        )
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .home:
                    HomeView(palette: palette, style: settings.designStyle) {
                        showSettings = true
                    }
                case .search:
                    SearchView(palette: palette)
                case .explore:
                    MoodAndGenresView(palette: palette)
                case .library:
                    LibraryView(palette: palette) {
                        showSettings = true
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 8) {
                if player.currentSong != nil {
                    MiniPlayerView(palette: palette) {
                        showNowPlaying = true
                    }
                }

                HStack(spacing: 0) {
                    ForEach(MainTab.allCases, id: \.rawValue) { tab in
                        let active = selectedTab == tab
                        Button {
                            selectedTab = tab
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 19, weight: active ? .bold : .medium))
                                Text(tab.title)
                                    .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                            }
                            .foregroundColor(active ? palette.primaryAccent : palette.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(active ? palette.primaryAccent.opacity(0.16) : Color.clear)
                                    .padding(.horizontal, 4)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 2)
                .padding(.bottom, 4)
                .frostedCard(palette, cornerRadius: 24)
                .padding(.horizontal, 12)
            }
            .padding(.bottom, 6)
        }
        .preferredColorScheme(colorSchemeOverride)
        .fullScreenCover(isPresented: $showNowPlaying) {
            NowPlayingView(palette: palette)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(palette: palette)
        }
    }

    private var colorSchemeOverride: ColorScheme? {
        switch settings.themeMode {
        case .dark, .amoled: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}
