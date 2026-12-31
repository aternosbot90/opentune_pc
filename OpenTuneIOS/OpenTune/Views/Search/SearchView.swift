import SwiftUI
import SwiftData

// Mirrors ui/screens/OnlineSearchScreen.kt + OnlineSearchResult.kt + LocalSearchScreen.kt.

struct SearchView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SearchHistoryEntity.timestamp, order: .reverse)
    private var history: [SearchHistoryEntity]
    @State private var query = ""
    @State private var suggestions: [String] = []
    @State private var sections: [HomeSection] = []
    @State private var filter: SearchFilter = .all
    @State private var searching = false
    @State private var error: String?
    @State private var suggestionTask: Task<Void, Never>?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        List {
            if query.isEmpty {
                if !history.isEmpty {
                    Section("Recent searches") {
                        ForEach(history.prefix(15)) { entry in
                            Button {
                                query = entry.query
                                Task { await search() }
                            } label: {
                                // Long queries wrap to 2 lines instead of
                                // truncating on SE / large Dynamic Type.
                                Label {
                                    Text(entry.query).lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                } icon: {
                                    Image(systemName: "clock.arrow.circlepath")
                                }
                                .frame(minHeight: 44)
                            }
                        }
                        .onDelete { offsets in
                            for i in offsets { context.delete(Array(history.prefix(15))[i]) }
                            try? context.save()
                        }
                    }
                }
                Section {
                    NavigationLink { ExploreView() } label: { Label("Explore", systemImage: "safari") }
                    NavigationLink { ChartsView() } label: { Label("Charts", systemImage: "chart.bar") }
                    NavigationLink { NewReleasesView() } label: { Label("New releases", systemImage: "sparkles") }
                    NavigationLink { MoodAndGenresView() } label: { Label("Moods & genres", systemImage: "theatermasks") }
                }
            } else if !suggestions.isEmpty && sections.isEmpty {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button {
                        query = suggestion
                        Task { await search() }
                    } label: {
                        Label {
                            Text(suggestion).lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "magnifyingglass")
                        }
                        .frame(minHeight: 44)
                    }
                }
            }
            if searching {
                HStack { Spacer(); ProgressView(); Spacer() }
                    .frame(minHeight: 44)
            }
            if let error {
                EmptyPlaceholder(icon: "wifi.slash", title: "Search failed", message: error)
            }
            ForEach(sections) { section in
                Section(section.title) {
                    ForEach(section.items) { ItemDestination(item: $0) }
                }
            }
        }
        .otBackground()
        .scrollDismissesKeyboard(.immediately)
        .contentMargins(.bottom, 24, for: .scrollContent)
        .navigationTitle("Search")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Songs, albums, artists…"
        )
        .onSubmit(of: .search) {
            dismissKeyboard()
            Task { await search() }
        }
        .onDisappear { dismissKeyboard() }
        .onChange(of: query) { _, newValue in
            suggestionTask?.cancel()
            if newValue.isEmpty { suggestions = []; sections = []; return }
            suggestionTask = Task {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                suggestions = (try? await InnerTube.shared.searchSuggestions(query: newValue)) ?? []
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(SearchFilter.allCases) { f in
                        Button {
                            filter = f
                            if !query.isEmpty { Task { await search() } }
                        } label: {
                            Label(f.rawValue, systemImage: filter == f ? "checkmark" : "")
                        }
                    }
                } label: {
                    // Icon-only at large Dynamic Type so the filter label
                    // cannot crowd out the nav title on a 375pt screen.
                    if dynamicTypeSize >= .xxLarge {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .accessibilityLabel("Search filter: \(filter.rawValue)")
                    } else {
                        Label(filter.rawValue, systemImage: "line.3.horizontal.decrease.circle")
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
            }
        }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil, from: nil, for: nil
        )
    }

    private func search() async {
        dismissKeyboard()
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        searching = true; error = nil; suggestions = []
        if !Prefs.bool(PrefKey.pauseSearchHistory) {
            let existing = history.first { $0.query == q }
            if let existing { existing.timestamp = .now }
            else { context.insert(SearchHistoryEntity(query: q)) }
            try? context.save()
        }
        do { sections = try await InnerTube.shared.search(query: q, filter: filter) }
        catch { self.error = error.localizedDescription }
        searching = false
    }
}
