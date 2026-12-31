import SwiftUI
import SwiftData

// Mirrors App.kt + MainActivity.kt navigation (Screens.MainScreens:
// Home, Search, MoodAndGenres, Library) with the floating mini player.

@main
struct OpenTuneApp: App {
    @StateObject private var player = PlayerEngine.shared
    @AppStorage(PrefKey.darkMode) private var darkMode = "AUTO"
    @AppStorage(PrefKey.pureBlack) private var pureBlack = false
    @AppStorage(PrefKey.customThemeColor) private var customThemeColor = ""
    @AppStorage(PrefKey.onboardingCompleted) private var onboardingCompleted = false
    @AppStorage(PrefKey.defaultOpenTab) private var defaultTab = "home"
    @State private var selectedTab = "home"
    private let container = Database.makeContainer()

    var body: some Scene {
        WindowGroup {
            Group {
                if onboardingCompleted {
                    rootView
                } else {
                    OnboardingFullView()
                }
            }
            .dynamicTypeSize(.xSmall ... .xxxLarge)
            .preferredColorScheme(darkMode == "ON" ? .dark : darkMode == "OFF" ? .light : nil)
            .onAppear {
                OTDiscordPresenceManager.shared.startIfEnabled()
                player.modelContext = container.mainContext
                player.restoreQueue()
                selectedTab = defaultTab
            }
            .onOpenURL { url in
                handleDeepLink(url)
            }
        }
        .modelContainer(container)
    }

    // Edge-to-edge like Android: content scrolls under the floating
    // mini player (64pt) + floating glass navigation toolbar (72pt).
    private var rootView: some View {
        let accent = OTTheme.accentColor(for: customThemeColor)
        return ZStack(alignment: .bottom) {
            (darkMode == "OFF" ? Color(.systemBackground) : (pureBlack ? Color.black : OTTheme.background)).ignoresSafeArea()
            tabContent("home") { HomeFullView() }
            tabContent("search") { SearchView() }
            tabContent("mood_and_genres") { MoodAndGenresFullView() }
            tabContent("library") { LibraryFullView() }

            VStack(spacing: OTTheme.miniPlayerBottomSpacing) {
                MiniPlayerView()
                    .padding(.horizontal, OTTheme.floatingToolbarHorizontalPadding)
                FloatingNavigationToolbar(selectedTab: $selectedTab)
            }
        }
        .tint(accent)
        .foregroundStyle(darkMode == "OFF" ? Color.primary : Color.white)
        .font(.poppins(15))
        .onChange(of: selectedTab) { _, _ in
            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder),
                to: nil, from: nil, for: nil
            )
        }
    }

    @ViewBuilder
    private func tabContent<Content: View>(_ route: String,
                                           @ViewBuilder content: () -> Content) -> some View {
        NavigationStack { content().otBackground() }
            .opacity(selectedTab == route ? 1 : 0)
            .allowsHitTesting(selectedTab == route)
            .accessibilityHidden(selectedTab != route)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear
                    .frame(height: player.currentSong == nil ? 96 : 176)
                    .allowsHitTesting(false)
            }
    }

    /// AndroidManifest intent filters: opentune://together, YouTube links.
    private func handleDeepLink(_ url: URL) {
        if url.scheme == "opentune", url.host == "together" {
            selectedTab = "library"
            return
        }
        // youtube.com/watch?v=ID / youtu.be/ID / music.youtube.com/watch?v=ID
        var videoId: String?
        if url.host == "youtu.be" {
            videoId = url.pathComponents.dropFirst().first
        } else if let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems {
            videoId = items.first { $0.name == "v" }?.value
        }
        if let videoId, !videoId.isEmpty {
            Task {
                let song = SongItem(id: videoId, title: videoId, artists: [])
                await player.playRadio(from: song)
            }
        }
    }
}
