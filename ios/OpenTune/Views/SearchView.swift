import SwiftUI

struct SearchView: View {
    let palette: OpenTunePalette

    @ObservedObject private var player = AudioPlayerManager.shared
    @ObservedObject private var settings = SettingsStore.shared
    @State private var query: String = ""
    @State private var filter: SearchFilterType = .song
    @State private var results: [SongItem] = []
    @State private var suggestions: [String] = []
    @State private var suggestTask: Task<Void, Never>?
    @State private var isSearching = false
    @State private var selectedCollection: SongItem?
    @State private var showVoice = false
    @AppStorage("recentSearches_v1") private var recentRaw: String = ""

    private var recentSearches: [String] {
        recentRaw.split(separator: "|").map(String.init)
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(palette.textSecondary)
                TextField("Search songs, artists, albums...", text: $query)
                    .foregroundColor(palette.textPrimary)
                    .submitLabel(.search)
                    .onChange(of: query) { newVal in
                        suggestTask?.cancel()
                        let trimmed = newVal.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty {
                            suggestions = []
                            return
                        }
                        suggestTask = Task {
                            try? await Task.sleep(nanoseconds: 250_000_000)
                            if Task.isCancelled { return }
                            suggestions = await OpenTuneAPI.shared.fetchSearchSuggestions(query: trimmed, gl: settings.contentCountry, hl: settings.contentLang)
                        }
                    }
                    .onSubmit {
                        suggestions = []
                        Task { await performSearch() }
                    }
                if !query.isEmpty {
                    Button {
                        query = ""
                        results = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(palette.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    showVoice = true
                } label: {
                    Image(systemName: "mic.fill")
                        .foregroundColor(palette.primaryAccent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frostedCard(palette, cornerRadius: 14)
            .padding(.horizontal, 16)
            .padding(.top, 10)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(SearchFilterType.allCases) { item in
                        let active = filter == item
                        Button {
                            filter = item
                            if !query.isEmpty {
                                Task { await performSearch() }
                            }
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(active ? .white : palette.textPrimary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(active ? palette.primaryAccent : palette.surfaceElevated))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }

            if isSearching {
                Spacer()
                ProgressView("Searching YouTube Music...")
                    .tint(palette.primaryAccent)
                    .foregroundColor(palette.textSecondary)
                Spacer()
            } else if !suggestions.isEmpty && results.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(suggestions, id: \.self) { sug in
                            Button {
                                query = sug
                                suggestions = []
                                Task { await performSearch() }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "magnifyingglass")
                                        .font(.system(size: 14))
                                        .foregroundColor(palette.textSecondary)
                                    Text(sug)
                                        .font(.system(size: 15))
                                        .foregroundColor(palette.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Image(systemName: "arrow.up.left")
                                        .font(.system(size: 12))
                                        .foregroundColor(palette.textSecondary)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 140)
                }
            } else if results.isEmpty && query.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !recentSearches.isEmpty {
                            Text("Recent Searches")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(palette.textPrimary)
                                .padding(.horizontal, 16)
                                .padding(.top, 6)

                            ForEach(recentSearches, id: \.self) { term in
                                Button {
                                    query = term
                                    Task { await performSearch() }
                                } label: {
                                    HStack {
                                        Image(systemName: "clock.arrow.circlepath")
                                            .foregroundColor(palette.textSecondary)
                                        Text(term)
                                            .foregroundColor(palette.textPrimary)
                                        Spacer()
                                        Image(systemName: "arrow.up.left")
                                            .font(.system(size: 12))
                                            .foregroundColor(palette.textSecondary)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                }
                                .buttonStyle(.plain)
                            }
                        } else {
                            VStack(spacing: 10) {
                                Image(systemName: "waveform.and.magnifyingglass")
                                    .font(.system(size: 40))
                                    .foregroundColor(palette.primaryAccent.opacity(0.8))
                                Text("Search OpenTune")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(palette.textPrimary)
                                Text("Find any song, video, artist, or playlist")
                                    .font(.system(size: 13))
                                    .foregroundColor(palette.textSecondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 80)
                        }
                    }
                    .padding(.bottom, 140)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(results) { song in
                            SongRowView(
                                song: song,
                                palette: palette,
                                isCurrent: player.currentSong?.id == song.id
                            ) {
                                if filter == .album || filter == .artist || filter == .playlist {
                                    selectedCollection = song
                                } else {
                                    Task { await player.play(song: song, queue: results) }
                                }
                            }
                        }
                    }
                    .padding(.bottom, 140)
                }
            }
        }
        .background(palette.background.ignoresSafeArea())
        .sheet(item: $selectedCollection) { item in
            DetailCollectionView(
                title: item.title,
                subtitle: item.artist,
                artworkURL: item.highResThumbnailURL,
                initialSongs: [],
                searchQueryFallback: "\(item.title) \(item.artist)",
                palette: palette
            )
        }
        .sheet(isPresented: $showVoice) {
            VoiceOverlayView(palette: palette)
        }
    }

    private func performSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        suggestions = []
        isSearching = true
        saveRecent(trimmed)
        results = (try? await OpenTuneAPI.shared.search(query: trimmed, type: filter, gl: settings.contentCountry, hl: settings.contentLang)) ?? []
        isSearching = false
    }

    private func saveRecent(_ term: String) {
        var list = recentSearches.filter { $0.caseInsensitiveCompare(term) != .orderedSame }
        list.insert(term, at: 0)
        if list.count > 10 { list = Array(list.prefix(10)) }
        recentRaw = list.joined(separator: "|")
    }
}
