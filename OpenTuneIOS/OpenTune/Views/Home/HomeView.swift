import SwiftUI

// Mirrors ui/screens/HomeScreen.kt + ExploreScreen.kt + ChartsScreen.kt +
// NewReleaseScreen.kt + MoodAndGenresScreen.kt (same browse endpoints).

struct SectionsView: View {
    var title: String
    var load: () async throws -> [HomeSection]
    @State private var sections: [HomeSection] = []
    @State private var error: String?
    @State private var loading = true
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                if loading && sections.isEmpty {
                    ProgressView().frame(maxWidth: .infinity)
                        .padding(.top, verticalSizeClass == .compact ? 32 : 80)
                } else if let error, sections.isEmpty {
                    EmptyPlaceholder(icon: "wifi.slash", title: "Couldn't load", message: error)
                    Button("Retry") { Task { await reload() } }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .tint(OTTheme.accent)
                        .frame(maxWidth: .infinity)
                } else {
                    ForEach(sections) { SectionCarousel(section: $0) }
                }
            }
            // Root safeAreaInset already reserves mini-player + toolbar.
            .padding(.top, 16).padding(.bottom, 8)
        }
        .navigationTitle(title)
        .task { if sections.isEmpty { await reload() } }
        .refreshable { await reload() }
    }

    private func reload() async {
        loading = true
        do { sections = try await load(); error = nil }
        catch { self.error = error.localizedDescription }
        loading = false
    }
}

struct HomeView: View {
    var body: some View {
        SectionsView(title: "OpenTune") { try await InnerTube.shared.home() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { AiAssistantView() } label: {
                        Image(systemName: "sparkles")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { SettingsView() } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
    }
}

struct ExploreView: View {
    var body: some View {
        SectionsView(title: "Explore") { try await InnerTube.shared.explore() }
    }
}

struct ChartsView: View {
    var body: some View {
        SectionsView(title: "Charts") { try await InnerTube.shared.charts() }
    }
}

struct NewReleasesView: View {
    var body: some View {
        SectionsView(title: "New releases") { try await InnerTube.shared.newReleases() }
    }
}

struct MoodAndGenresView: View {
    var body: some View {
        SectionsView(title: "Moods & genres") { try await InnerTube.shared.moodAndGenres() }
    }
}
