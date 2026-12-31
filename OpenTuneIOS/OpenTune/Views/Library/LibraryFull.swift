import SwiftUI
import SwiftData

// Line-by-line feature port of the Android library/detail/account/stats screens.
// Kotlin -> Swift mapping:
//   ui/screens/library/LibraryScreen.kt            -> LibraryFullView (filter chips)
//   ui/screens/library/LibrarySongsScreen.kt       -> LibrarySongsFullView
//   ui/screens/library/LibraryAlbumsScreen.kt      -> LibraryAlbumsFullView
//   ui/screens/library/LibraryArtistsScreen.kt     -> LibraryArtistsFullView
//   ui/screens/library/LibraryPlaylistsScreen.kt   -> LibraryPlaylistsFullView
//   ui/screens/library/LibraryMixScreen.kt         -> LibraryMixFullView
//   ui/screens/library/LibrarySpotifyPlaylistsScreen.kt -> SpotifyPlaylistsView
//   ui/screens/library/LocalSongsScreen.kt         -> covered by LocalSongsView + songs filter chip
//   ui/screens/playlist/LocalPlaylistScreen.kt     -> LocalPlaylistView (existing) + playlist sort below
//   ui/screens/playlist/OnlinePlaylistScreen.kt    -> PlaylistView (existing) + AccountView library shelves
//   ui/screens/playlist/AutoPlaylistScreen.kt      -> AutoPlaylistView (liked/downloaded/most played/top)
//   ui/screens/AlbumScreen.kt (other versions etc) -> AlbumExtraSectionsView
//   ui/screens/artist/ArtistScreen.kt              -> ArtistExtraSectionsView
//   ui/screens/artist/ArtistAlbumsScreen.kt        -> ArtistExtraSectionsView sections
//   ui/screens/artist/ArtistItemsScreen.kt         -> ArtistItemsFullView
//   ui/screens/artist/ArtistSongsScreen.kt         -> ArtistExtraSectionsView "Songs" section
//   ui/screens/AccountScreen.kt                    -> AccountView
//   ui/screens/LoginScreen.kt                      -> AccountView cookie login (WebView -> paste, see note)
//   ui/screens/StatsScreen.kt + StatsViewModel.kt  -> StatsPeriodView
//   ui/screens/YearInMusicScreen.kt + YearInMusicViewModel.kt -> YearInMusicView
//   ui/screens/HistoryScreen.kt                    -> HistoryFullView (grouped by day + online history)
//   ui/screens/DownloadQueueScreen.kt              -> DownloadQueueView (existing)
//   ui/screens/search/LocalSearchScreen.kt         -> LocalSearchFullView
//   ui/component/SortHeader.kt                     -> OTSortHeader
//   ui/component/ChipsRow.kt                       -> OTFilterChips
//   constants/PreferenceKeys.kt sort enums         -> OTSongSortType etc. below
//   viewmodels/LibraryViewModels.kt                -> @Query + in-memory sort (same orderings)
//
// Look: edge-to-edge dark, OTTheme tokens (#050507 bg, #ED5564 accent, Poppins),
// same as Theme.kt. iOS-impossible bits are noted at each site.

 // MARK: - Sort types (constants/PreferenceKeys.kt)

enum OTSongSortType: String, CaseIterable, Identifiable {
    case createDate = "CREATE_DATE", name = "NAME", artist = "ARTIST", playTime = "PLAY_TIME"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .createDate: return "Create date"
        case .name: return "Name"
        case .artist: return "Artist"
        case .playTime: return "Play time"
        }
    }
}

enum OTAlbumSortType: String, CaseIterable, Identifiable {
    case createDate = "CREATE_DATE", name = "NAME", artist = "ARTIST", year = "YEAR"
    case songCount = "SONG_COUNT", length = "LENGTH", playTime = "PLAY_TIME"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .createDate: return "Create date"
        case .name: return "Name"
        case .artist: return "Artist"
        case .year: return "Year"
        case .songCount: return "Song count"
        case .length: return "Length"
        case .playTime: return "Play time"
        }
    }
}

enum OTArtistSortType: String, CaseIterable, Identifiable {
    case createDate = "CREATE_DATE", name = "NAME", songCount = "SONG_COUNT", playTime = "PLAY_TIME"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .createDate: return "Create date"
        case .name: return "Name"
        case .songCount: return "Song count"
        case .playTime: return "Play time"
        }
    }
}

enum OTPlaylistSortType: String, CaseIterable, Identifiable {
    case createDate = "CREATE_DATE", name = "NAME", songCount = "SONG_COUNT"
    case lastUpdated = "LAST_UPDATED", custom = "CUSTOM"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .createDate: return "Create date"
        case .name: return "Name"
        case .songCount: return "Song count"
        case .lastUpdated: return "Last updated"
        case .custom: return "Custom"
        }
    }
}

// MARK: - SortHeader.kt + ChipsRow.kt

/// ui/component/SortHeader.kt: sort-type menu + ascending/descending toggle
/// (+ grid/list toggle button Android shows next to it in library screens).
struct OTSortHeader: View {
    var options: [(id: String, label: String)]
    @Binding var selectedId: String
    @Binding var descending: Bool
    var isGrid: Binding<Bool>?

    var body: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(options, id: \.id) { option in
                    Button {
                        selectedId = option.id
                    } label: {
                        Label(option.label,
                              systemImage: selectedId == option.id ? "checkmark" : "")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(options.first { $0.id == selectedId }?.label ?? "Sort")
                        .font(.poppins(13, weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(OTTheme.surfaceContainerHigh)
                .clipShape(Capsule())
                .otMinTapTarget()
            }
            Button {
                descending.toggle()
            } label: {
                Image(systemName: descending ? "arrow.down" : "arrow.up")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OTTheme.accent)
                    .frame(width: 32, height: 32)
                    .background(OTTheme.surfaceContainerHigh)
                    .clipShape(Circle())
                    .otMinTapTarget()
            }
            Spacer(minLength: 0)
            if let isGrid {
                Button {
                    isGrid.wrappedValue.toggle()
                } label: {
                    Image(systemName: isGrid.wrappedValue ? "list.bullet" : "square.grid.2x2")
                        .font(.system(size: 15))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .frame(width: 32, height: 32)
                        .otMinTapTarget()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
    }
}

/// ui/component/ChipsRow.kt: horizontally scrolling filter chips,
/// selected chip = accent container, same as Android LibraryFilter chips.
struct OTFilterChips: View {
    var options: [(id: String, label: String)]
    @Binding var selectedId: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options, id: \.id) { option in
                    let selected = selectedId == option.id
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { selectedId = option.id }
                    } label: {
                        Text(option.label)
                            .font(.poppins(13, weight: .medium))
                            .foregroundStyle(selected ? .white : OTTheme.onSurfaceVariant)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(selected ? OTTheme.accent : OTTheme.surfaceContainerHigh)
                            .clipShape(Capsule())
                            .otMinTapTarget()
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
        }
    }
}

/// Multi-select top bar (Android selection mode in library/playlist screens:
/// count + play / queue / like / download / add-to-playlist / delete actions).
struct OTSelectionBar: View {
    var count: Int
    var onClose: () -> Void
    var onPlay: () -> Void
    var onQueue: () -> Void
    var onLike: () -> Void
    var onDownload: () -> Void
    var onCreatePlaylist: () -> Void
    var onRemove: () -> Void

    var body: some View {
        // 7 actions x 44pt + count: spacing/padding sized to fit 375pt SE.
        HStack(spacing: 0) {
            Button(action: onClose) { Image(systemName: "xmark").otMinTapTarget() }
            Text("\(count)").font(.poppins(16, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(minWidth: 24)
            Spacer(minLength: 0)
            Button(action: onPlay) { Image(systemName: "play.fill").otMinTapTarget() }
            Button(action: onQueue) { Image(systemName: "text.append").otMinTapTarget() }
            Button(action: onLike) { Image(systemName: "heart").otMinTapTarget() }
            Button(action: onDownload) {
                Image(systemName: "arrow.down.circle").otMinTapTarget()
            }
            Button(action: onCreatePlaylist) {
                Image(systemName: "music.note.list").otMinTapTarget()
            }
            Button(role: .destructive, action: onRemove) {
                Image(systemName: "trash").otMinTapTarget()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(OTTheme.surfaceContainerHigh)
    }
}

private struct OTSelectBadge: View {
    var selected: Bool
    var body: some View {
        ZStack {
            Circle()
                .fill(selected ? OTTheme.accent : Color.black.opacity(0.45))
                .frame(width: 24, height: 24)
            if selected {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
            }
        }
        .overlay(Circle().stroke(.white.opacity(0.7), lineWidth: 1))
    }
}

// MARK: - LibraryScreen.kt (full)

struct LibraryFullView: View {
    @State private var filterId = "songs"
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private let filters: [(id: String, label: String)] = [
        ("songs", "Songs"), ("albums", "Albums"), ("artists", "Artists"),
        ("playlists", "Playlists"), ("mix", "Mix"), ("spotify", "Spotify"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            OTFilterChips(options: filters, selectedId: $filterId)
            // Landscape-compact: chips + sub-screen headers already fill the
            // height above the mini-player inset; auto playlists remain
            // reachable in portrait / via Account.
            if verticalSizeClass != .compact {
                autoPlaylistRow
            }
            switch filterId {
            case "albums": LibraryAlbumsFullView()
            case "artists": LibraryArtistsFullView()
            case "playlists": LibraryPlaylistsFullView()
            case "mix": LibraryMixFullView()
            case "spotify": SpotifyPlaylistsView()
            default: LibrarySongsFullView()
            }
        }
        .otBackground()
        .navigationTitle("Library")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    NavigationLink { LocalSearchFullView() } label: {
                        Label("Search library", systemImage: "magnifyingglass")
                    }
                    NavigationLink { HistoryFullView() } label: {
                        Label("History", systemImage: "clock")
                    }
                    NavigationLink { StatsPeriodView() } label: {
                        Label("Stats", systemImage: "chart.bar")
                    }
                    NavigationLink { YearInMusicView() } label: {
                        Label("Year in Music", systemImage: "calendar")
                    }
                    NavigationLink { AccountView() } label: {
                        Label("Account", systemImage: "person.crop.circle")
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
    }

    /// Auto playlists row (AutoPlaylistScreen entry points on Android).
    private var autoPlaylistRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(AutoPlaylistKind.allCases) { kind in
                    NavigationLink { AutoPlaylistView(kind: kind) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: kind.icon).foregroundStyle(OTTheme.accent)
                            Text(kind.title)
                                .font(.poppins(13, weight: .medium)).foregroundStyle(.white)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(OTTheme.surfaceContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 2)
        }
    }
}

// MARK: - LibrarySongsScreen.kt

struct LibrarySongsFullView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SongEntity.title) private var allSongs: [SongEntity]
    @AppStorage("librarySongSortType") private var sortId = OTSongSortType.createDate.rawValue
    @AppStorage("librarySongSortDescending") private var descending = true
    @AppStorage("librarySongsGrid") private var isGrid = false
    @State private var chipId = "all"          // all / liked / downloaded / local
    @State private var selection: Set<String> = []
    @State private var selecting = false
    @State private var message: String?

    private var visible: [SongEntity] {
        var songs = allSongs.filter { $0.inLibrary != nil }
        switch chipId {
        case "liked": songs = songs.filter(\.liked)
        case "downloaded": songs = songs.filter { $0.isDownloaded || DownloadManager.shared.downloadedIds.contains($0.id) }
        case "local": songs = songs.filter { $0.localPath != nil }
        default: break
        }
        let sort = OTSongSortType(rawValue: sortId) ?? .createDate
        songs.sort { a, b in
            switch sort {
            case .name: return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            case .artist:
                let an = LibraryStore.artists(forSong: a.id, context: context).first?.name ?? ""
                let bn = LibraryStore.artists(forSong: b.id, context: context).first?.name ?? ""
                return an.localizedCaseInsensitiveCompare(bn) == .orderedAscending
            case .playTime: return a.totalPlayTime < b.totalPlayTime
            case .createDate: return (a.inLibrary ?? .distantPast) < (b.inLibrary ?? .distantPast)
            }
        }
        return descending ? Array(songs.reversed()) : songs
    }

    private func items(_ entities: [SongEntity]) -> [SongItem] {
        entities.map { $0.toSongItem(artists: LibraryStore.artists(forSong: $0.id, context: context)) }
    }

    var body: some View {
        VStack(spacing: 0) {
            OTFilterChips(options: [("all", "All"), ("liked", "Liked"),
                                    ("downloaded", "Downloaded"), ("local", "Local")],
                          selectedId: $chipId)
            OTSortHeader(options: OTSongSortType.allCases.map { ($0.id, $0.label) },
                         selectedId: $sortId, descending: $descending,
                         isGrid: $isGrid)
            if selecting {
                OTSelectionBar(
                    count: selection.count,
                    onClose: { selecting = false; selection = [] },
                    onPlay: { playSelected() },
                    onQueue: { items(selectedEntities).forEach { PlayerEngine.shared.addToQueue($0) } },
                    onLike: { selectedEntities.forEach { $0.liked = true; $0.likedDate = .now }; save() },
                    onDownload: { downloadSelected() },
                    onCreatePlaylist: { createPlaylistFromSelection() },
                    onRemove: { selectedEntities.forEach { $0.inLibrary = nil }; save(); selection = [] })
            }
            if let message {
                Text(message).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16).padding(.vertical, 4)
            }
            ScrollView {
                if visible.isEmpty {
                    EmptyPlaceholder(title: "No songs yet",
                                     message: "Like a song or add it to your library and it will show up here.")
                } else if isGrid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 200), spacing: 14)],
                              spacing: 18) {
                        ForEach(visible) { entity in gridCell(entity) }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 8)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(visible) { entity in listRow(entity) }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
        .otBackground()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(selecting ? "Done" : "Select") {
                    selecting.toggle()
                    if !selecting { selection = [] }
                }
            }
        }
    }

    private var selectedEntities: [SongEntity] { visible.filter { selection.contains($0.id) } }

    @ViewBuilder private func listRow(_ entity: SongEntity) -> some View {
        let song = entity.toSongItem(artists: LibraryStore.artists(forSong: entity.id, context: context))
        HStack(spacing: 8) {
            if selecting { OTSelectBadge(selected: selection.contains(entity.id)) }
            SongRow(song: song, showAlbum: true)
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture { tap(entity) }
        .onLongPressGesture { selecting = true; selection.insert(entity.id) }
    }

    @ViewBuilder private func gridCell(_ entity: SongEntity) -> some View {
        let song = entity.toSongItem(artists: LibraryStore.artists(forSong: entity.id, context: context))
        ZStack(alignment: .topTrailing) {
            OTGridItemFull(item: .song(song), width: nil)
            if selecting {
                OTSelectBadge(selected: selection.contains(entity.id)).padding(6)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { tap(entity) }
        .onLongPressGesture { selecting = true; selection.insert(entity.id) }
    }

    private func tap(_ entity: SongEntity) {
        if selecting {
            if selection.contains(entity.id) { selection.remove(entity.id) }
            else { selection.insert(entity.id) }
        } else {
            let all = items(visible)
            Task {
                await PlayerEngine.shared.play(
                    songs: all, startIndex: all.firstIndex { $0.id == entity.id } ?? 0)
            }
        }
    }

    private func playSelected() {
        let songs = items(selectedEntities)
        guard !songs.isEmpty else { return }
        Task { await PlayerEngine.shared.play(songs: songs) }
    }

    private func downloadSelected() {
        let songs = items(selectedEntities)
        Task { for song in songs { await DownloadManager.shared.download(song) } }
        message = "Downloading \(songs.count) songs"
    }

    private func createPlaylistFromSelection() {
        let playlist = PlaylistEntity(name: "Playlist \(Date().formatted(date: .abbreviated, time: .shortened))")
        context.insert(playlist)
        for (index, entity) in selectedEntities.enumerated() {
            context.insert(PlaylistSongMap(playlistId: playlist.id, songId: entity.id, position: index))
        }
        if let first = selectedEntities.first { playlist.thumbnailUrl = first.thumbnailUrl }
        save()
        message = "Created playlist with \(selection.count) songs"
        selecting = false; selection = []
    }

    private func save() { try? context.save() }
}

// MARK: - LibraryAlbumsScreen.kt

struct LibraryAlbumsFullView: View {
    @Query(sort: \AlbumEntity.title) private var albums: [AlbumEntity]
    @AppStorage("libraryAlbumSortType") private var sortId = OTAlbumSortType.createDate.rawValue
    @AppStorage("libraryAlbumSortDescending") private var descending = true
    @AppStorage("libraryAlbumsGrid") private var isGrid = true

    private var visible: [AlbumEntity] {
        let sort = OTAlbumSortType(rawValue: sortId) ?? .createDate
        let sorted = albums.sorted { a, b in
            switch sort {
            case .name: return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            case .year: return (a.year ?? 0) < (b.year ?? 0)
            case .songCount: return a.songCount < b.songCount
            case .length: return a.duration < b.duration
            case .artist, .playTime, .createDate:
                return (a.bookmarkedAt ?? a.lastUpdateTime) < (b.bookmarkedAt ?? b.lastUpdateTime)
            }
        }
        return descending ? Array(sorted.reversed()) : sorted
    }

    var body: some View {
        VStack(spacing: 0) {
            OTSortHeader(options: OTAlbumSortType.allCases.map { ($0.id, $0.label) },
                         selectedId: $sortId, descending: $descending, isGrid: $isGrid)
            ScrollView {
                if visible.isEmpty {
                    EmptyPlaceholder(icon: "opticaldisc", title: "No albums yet",
                                     message: "Bookmark an album and it will show up here.")
                } else if isGrid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 200), spacing: 14)], spacing: 18) {
                        ForEach(visible) { album in
                            NavigationLink { AlbumView(browseId: album.id, title: album.title) } label: {
                                OTGridItemFull(item: .album(AlbumItem(
                                    id: album.id, title: album.title, artists: [],
                                    year: album.year,
                                    thumbnailURL: album.thumbnailUrl.flatMap(URL.init(string:)),
                                    explicit: album.explicit)), width: nil)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 8)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(visible) { album in
                            NavigationLink { AlbumView(browseId: album.id, title: album.title) } label: {
                                HStack(spacing: 12) {
                                    ArtworkView(url: album.thumbnailUrl.flatMap(URL.init(string:)),
                                                size: OTTheme.listThumbnailSize,
                                                cornerRadius: OTTheme.thumbnailCornerRadius)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(album.title).font(.poppins(15)).foregroundStyle(.white)
                                            .lineLimit(1).minimumScaleFactor(0.9)
                                        Text([album.year.map(String.init),
                                              album.songCount > 0 ? "\(album.songCount) songs" : nil]
                                                .compactMap { $0 }.joined(separator: " • "))
                                            .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                                            .lineLimit(1).minimumScaleFactor(0.85)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .layoutPriority(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 16).padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
        .otBackground()
    }
}

// MARK: - LibraryArtistsScreen.kt

struct LibraryArtistsFullView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ArtistEntity.name) private var artists: [ArtistEntity]
    @Query private var songArtistMaps: [SongArtistMap]
    @AppStorage("libraryArtistSortType") private var sortId = OTArtistSortType.createDate.rawValue
    @AppStorage("libraryArtistSortDescending") private var descending = true
    @AppStorage("libraryArtistsGrid") private var isGrid = true
    @State private var chipId = "all"          // all / followed

    private func songCount(_ artist: ArtistEntity) -> Int {
        songArtistMaps.filter { $0.artistId == artist.id }.count
    }

    private var visible: [ArtistEntity] {
        var list = chipId == "followed" ? artists.filter { $0.bookmarkedAt != nil } : artists
        let sort = OTArtistSortType(rawValue: sortId) ?? .createDate
        list.sort { a, b in
            switch sort {
            case .name: return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            case .songCount: return songCount(a) < songCount(b)
            case .playTime, .createDate:
                return (a.bookmarkedAt ?? a.lastUpdateTime) < (b.bookmarkedAt ?? b.lastUpdateTime)
            }
        }
        return descending ? Array(list.reversed()) : list
    }

    var body: some View {
        VStack(spacing: 0) {
            OTFilterChips(options: [("all", "All"), ("followed", "Followed")],
                          selectedId: $chipId)
            OTSortHeader(options: OTArtistSortType.allCases.map { ($0.id, $0.label) },
                         selectedId: $sortId, descending: $descending, isGrid: $isGrid)
            ScrollView {
                if visible.isEmpty {
                    EmptyPlaceholder(icon: "person", title: "No artists yet")
                } else if isGrid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 200), spacing: 14)], spacing: 18) {
                        ForEach(visible) { artist in
                            NavigationLink { ArtistView(browseId: artist.id, name: artist.name) } label: {
                                OTGridItemFull(item: .artist(ArtistItem(
                                    id: artist.id, name: artist.name,
                                    thumbnailURL: artist.thumbnailUrl.flatMap(URL.init(string:)))),
                                               width: nil)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 8)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(visible) { artist in
                            NavigationLink { ArtistView(browseId: artist.id, name: artist.name) } label: {
                                HStack(spacing: 12) {
                                    ArtworkView(url: artist.thumbnailUrl.flatMap(URL.init(string:)),
                                                size: OTTheme.listThumbnailSize, cornerRadius: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(artist.name).font(.poppins(15)).foregroundStyle(.white)
                                            .lineLimit(1).minimumScaleFactor(0.9)
                                        let count = songCount(artist)
                                        if count > 0 {
                                            Text("\(count) songs").font(.poppins(13))
                                                .foregroundStyle(OTTheme.onSurfaceVariant)
                                                .lineLimit(1)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .layoutPriority(1)
                                    Spacer(minLength: 0)
                                    if artist.bookmarkedAt != nil {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(OTTheme.accent)
                                    }
                                }
                                .padding(.horizontal, 16).padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
        .otBackground()
    }
}

// MARK: - LibraryPlaylistsScreen.kt

struct LibraryPlaylistsFullView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PlaylistEntity.name) private var playlists: [PlaylistEntity]
    @Query private var maps: [PlaylistSongMap]
    @AppStorage("libraryPlaylistSortType") private var sortId = OTPlaylistSortType.createDate.rawValue
    @AppStorage("libraryPlaylistSortDescending") private var descending = true
    @AppStorage("libraryPlaylistsGrid") private var isGrid = false
    @State private var chipId = "all"          // all / local / online
    @State private var newName = ""
    @State private var showCreate = false

    private func songCount(_ playlist: PlaylistEntity) -> Int {
        playlist.remoteSongCount ?? maps.filter { $0.playlistId == playlist.id }.count
    }

    private var visible: [PlaylistEntity] {
        var list = playlists
        switch chipId {
        case "local": list = list.filter(\.isEditable)
        case "online": list = list.filter { !$0.isEditable }
        default: break
        }
        let sort = OTPlaylistSortType(rawValue: sortId) ?? .createDate
        list.sort { a, b in
            switch sort {
            case .name: return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            case .songCount: return songCount(a) < songCount(b)
            case .lastUpdated, .createDate, .custom:
                return (a.lastUpdateTime ?? a.bookmarkedAt ?? .distantPast)
                    < (b.lastUpdateTime ?? b.bookmarkedAt ?? .distantPast)
            }
        }
        return descending ? Array(list.reversed()) : list
    }

    var body: some View {
        VStack(spacing: 0) {
            OTFilterChips(options: [("all", "All"), ("local", "Local"), ("online", "YouTube Music")],
                          selectedId: $chipId)
            OTSortHeader(options: OTPlaylistSortType.allCases.map { ($0.id, $0.label) },
                         selectedId: $sortId, descending: $descending, isGrid: $isGrid)
            ScrollView {
                LazyVStack(spacing: 0) {
                    Button { showCreate = true } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: OTTheme.thumbnailCornerRadius)
                                    .fill(OTTheme.surfaceContainerHigh)
                                    .frame(width: OTTheme.listThumbnailSize,
                                           height: OTTheme.listThumbnailSize)
                                Image(systemName: "plus").foregroundStyle(OTTheme.accent)
                            }
                            Text("Create playlist").font(.poppins(15)).foregroundStyle(.white)
                                .lineLimit(1).minimumScaleFactor(0.85)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 56)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if isGrid {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 200), spacing: 14)], spacing: 18) {
                            ForEach(visible) { playlist in
                                playlistLink(playlist) {
                                    OTGridItemFull(item: .playlist(PlaylistItem(
                                        id: playlist.id, title: playlist.name,
                                        songCountText: "\(songCount(playlist)) songs",
                                        thumbnailURL: playlist.thumbnailUrl.flatMap(URL.init(string:)),
                                        isEditable: playlist.isEditable)), width: nil)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    } else {
                        ForEach(visible) { playlist in
                            playlistLink(playlist) {
                                HStack(spacing: 12) {
                                    ArtworkView(url: playlist.thumbnailUrl.flatMap(URL.init(string:)),
                                                size: OTTheme.listThumbnailSize,
                                                cornerRadius: OTTheme.thumbnailCornerRadius)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name).font(.poppins(15))
                                            .foregroundStyle(.white).lineLimit(1)
                                            .minimumScaleFactor(0.9)
                                        Text("\(songCount(playlist)) songs\(playlist.isEditable ? "" : " • YouTube Music")")
                                            .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                                            .lineLimit(1).minimumScaleFactor(0.85)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .layoutPriority(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 16).padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                        }
                    }
                }
                .padding(.bottom, 8)
            }
        }
        .otBackground()
        .alert("New playlist", isPresented: $showCreate) {
            TextField("Name", text: $newName)
            Button("Create") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                context.insert(PlaylistEntity(name: name))
                try? context.save()
                newName = ""
            }
            Button("Cancel", role: .cancel) { newName = "" }
        }
    }

    @ViewBuilder
    private func playlistLink<Label: View>(_ playlist: PlaylistEntity,
                                           @ViewBuilder label: () -> Label) -> some View {
        if playlist.isEditable {
            NavigationLink { LocalPlaylistView(playlist: playlist) } label: { label() }
                .buttonStyle(.plain)
        } else {
            NavigationLink {
                PlaylistView(browseId: playlist.browseId ?? playlist.id, title: playlist.name)
            } label: { label() }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - LibraryMixScreen.kt

struct LibraryMixFullView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \EventEntity.timestamp, order: .reverse) private var events: [EventEntity]
    @Query(sort: \SongEntity.totalPlayTime, order: .reverse) private var songsByPlayTime: [SongEntity]
    @Query(sort: \TagEntity.name) private var tags: [TagEntity]

    private var recentlyPlayed: [SongItem] {
        var seen = Set<String>()
        var result: [SongItem] = []
        for event in events where seen.insert(event.songId).inserted {
            if let song = songItem(event.songId) { result.append(song) }
            if result.count >= 20 { break }
        }
        return result
    }

    private var mostPlayed: [SongItem] {
        songsByPlayTime.filter { $0.totalPlayTime > 0 }.prefix(20).map {
            $0.toSongItem(artists: LibraryStore.artists(forSong: $0.id, context: context))
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                if !recentlyPlayed.isEmpty {
                    mixSection(title: "Recently played", songs: recentlyPlayed)
                }
                if !mostPlayed.isEmpty {
                    mixSection(title: "Most played", songs: mostPlayed)
                }
                if recentlyPlayed.isEmpty && mostPlayed.isEmpty {
                    EmptyPlaceholder(title: "Nothing here yet",
                                     message: "Play some songs and your mix will appear here.")
                }
                if !tags.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Tags").font(.poppins(18, weight: .semibold))
                            .foregroundStyle(.white).padding(.horizontal, 16)
                        OTFilterChips(options: tags.map { ($0.id, $0.name) },
                                      selectedId: .constant(tags.first?.id ?? ""))
                    }
                }
            }
            .padding(.top, 12).padding(.bottom, 8)
        }
        .otBackground()
    }

    private func mixSection(title: String, songs: [SongItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.poppins(18, weight: .semibold)).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                Button {
                    Task { await PlayerEngine.shared.play(songs: songs, shuffle: true) }
                } label: {
                    Label("Shuffle", systemImage: "shuffle")
                        .font(.poppins(13, weight: .medium)).foregroundStyle(OTTheme.accent)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(songs) { song in
                        Button {
                            Task {
                                await PlayerEngine.shared.play(
                                    songs: songs,
                                    startIndex: songs.firstIndex { $0.id == song.id } ?? 0)
                            }
                        } label: { OTGridItemFull(item: .song(song), width: nil) }
                        .buttonStyle(.plain)
                        .containerRelativeFrame(.horizontal) { length, _ in
                            min(160, max(128, length * 0.38))
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func songItem(_ id: String) -> SongItem? {
        let entity = (try? context.fetch(FetchDescriptor<SongEntity>(
            predicate: #Predicate { $0.id == id })))?.first
        return entity?.toSongItem(artists: LibraryStore.artists(forSong: id, context: context))
    }
}

// MARK: - AutoPlaylistScreen.kt + AutoPlaylistViewModel.kt

enum AutoPlaylistKind: String, CaseIterable, Identifiable {
    case liked, downloaded, mostPlayed, top
    var id: String { rawValue }
    var title: String {
        switch self {
        case .liked: return "Liked songs"
        case .downloaded: return "Downloaded"
        case .mostPlayed: return "Most played"
        case .top: return "Top 50"
        }
    }
    var icon: String {
        switch self {
        case .liked: return "heart.fill"
        case .downloaded: return "arrow.down.circle.fill"
        case .mostPlayed: return "chart.bar.fill"
        case .top: return "trophy.fill"
        }
    }
}

struct AutoPlaylistView: View {
    var kind: AutoPlaylistKind
    @Environment(\.modelContext) private var context
    @Query(sort: \SongEntity.title) private var allSongs: [SongEntity]
    @AppStorage("autoPlaylistSongSortType") private var sortId = OTSongSortType.createDate.rawValue
    @AppStorage("autoPlaylistSongSortDescending") private var descending = true
    @State private var selection: Set<String> = []
    @State private var selecting = false
    @State private var syncing = false
    @State private var message: String?
    @ObservedObject private var downloads = DownloadManager.shared

    private var entities: [SongEntity] {
        var list: [SongEntity]
        switch kind {
        case .liked: list = allSongs.filter(\.liked)
        case .downloaded:
            list = allSongs.filter { $0.isDownloaded || downloads.downloadedIds.contains($0.id) }
        case .mostPlayed:
            list = allSongs.filter { $0.totalPlayTime > 0 }
                .sorted { $0.totalPlayTime > $1.totalPlayTime }
            return list
        case .top:
            // TopPlaylistViewModel: most played, capped at 50.
            return Array(allSongs.filter { $0.totalPlayTime > 0 }
                .sorted { $0.totalPlayTime > $1.totalPlayTime }.prefix(50))
        }
        let sort = OTSongSortType(rawValue: sortId) ?? .createDate
        list.sort { a, b in
            switch sort {
            case .name: return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            case .artist:
                let an = LibraryStore.artists(forSong: a.id, context: context).first?.name ?? ""
                let bn = LibraryStore.artists(forSong: b.id, context: context).first?.name ?? ""
                return an.localizedCaseInsensitiveCompare(bn) == .orderedAscending
            case .playTime: return a.totalPlayTime < b.totalPlayTime
            case .createDate:
                return (a.likedDate ?? a.inLibrary ?? .distantPast)
                    < (b.likedDate ?? b.inLibrary ?? .distantPast)
            }
        }
        return descending ? Array(list.reversed()) : list
    }

    private var songs: [SongItem] {
        entities.map { $0.toSongItem(artists: LibraryStore.artists(forSong: $0.id, context: context)) }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if kind == .liked || kind == .downloaded {
                OTSortHeader(options: OTSongSortType.allCases.map { ($0.id, $0.label) },
                             selectedId: $sortId, descending: $descending, isGrid: nil)
            }
            if selecting {
                OTSelectionBar(
                    count: selection.count,
                    onClose: { selecting = false; selection = [] },
                    onPlay: {
                        let selected = songs.filter { selection.contains($0.id) }
                        if !selected.isEmpty { Task { await PlayerEngine.shared.play(songs: selected) } }
                    },
                    onQueue: { songs.filter { selection.contains($0.id) }
                        .forEach { PlayerEngine.shared.addToQueue($0) } },
                    onLike: {
                        entities.filter { selection.contains($0.id) }
                            .forEach { $0.liked = true; $0.likedDate = .now }
                        try? context.save()
                    },
                    onDownload: {
                        let selected = songs.filter { selection.contains($0.id) }
                        Task { for song in selected { await DownloadManager.shared.download(song) } }
                    },
                    onCreatePlaylist: { createPlaylistFromSelection() },
                    onRemove: { removeSelected() })
            }
            if let message {
                Text(message).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16).padding(.vertical, 4)
            }
            ScrollView {
                if songs.isEmpty {
                    EmptyPlaceholder(icon: kind.icon, title: "No songs yet",
                                     message: emptyMessage)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                            HStack(spacing: 8) {
                                if selecting { OTSelectBadge(selected: selection.contains(song.id)) }
                                if kind == .top || kind == .mostPlayed {
                                    Text("\(index + 1)")
                                        .font(.poppins(15, weight: .semibold))
                                        .foregroundStyle(OTTheme.accent)
                                        .lineLimit(1).minimumScaleFactor(0.7)
                                        .frame(minWidth: 28)
                                }
                                SongRow(song: song, showAlbum: true)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 6)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if selecting {
                                    if selection.contains(song.id) { selection.remove(song.id) }
                                    else { selection.insert(song.id) }
                                } else {
                                    Task { await PlayerEngine.shared.play(songs: songs, startIndex: index) }
                                }
                            }
                            .onLongPressGesture { selecting = true; selection.insert(song.id) }
                        }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
        .otBackground()
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(selecting ? "Done" : "Select") {
                    selecting.toggle()
                    if !selecting { selection = [] }
                }
            }
            if kind == .liked {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await syncLikedFromYouTube() }
                    } label: {
                        if syncing { ProgressView() }
                        else { Image(systemName: "arrow.triangle.2.circlepath") }
                    }
                    .disabled(syncing)
                }
            }
        }
        .onAppear { downloads.refresh() }
    }

    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var header: some View {
        // 180 portrait; landscape-compact gets a short horizontal header
        // (header sits outside the ScrollView, above the root inset).
        let compact = verticalSizeClass == .compact
        let artworkSize: CGFloat = compact ? 72 : 180
        return Group {
            if compact {
                HStack(spacing: 16) {
                    headerArtwork(size: artworkSize)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(songs.count) songs").font(.poppins(13))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                        playButtons
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
            } else {
                VStack(spacing: 12) {
                    headerArtwork(size: artworkSize)
                    Text("\(songs.count) songs").font(.poppins(13))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    playButtons
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, compact ? 8 : 16)
    }

    private func headerArtwork(size: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(LinearGradient(colors: [OTTheme.accent, OTTheme.accent.opacity(0.55)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size, height: size)
            Image(systemName: kind.icon)
                .font(.system(size: size * 0.36)).foregroundStyle(.white)
        }
    }

    private var playButtons: some View {
        HStack(spacing: 16) {
            Button {
                Task { await PlayerEngine.shared.play(songs: songs) }
            } label: { Label("Play", systemImage: "play.fill") }
                .buttonStyle(.borderedProminent).controlSize(.large).tint(OTTheme.accent)
                .disabled(songs.isEmpty)
            Button {
                Task { await PlayerEngine.shared.play(songs: songs, shuffle: true) }
            } label: { Label("Shuffle", systemImage: "shuffle") }
                .buttonStyle(.bordered).controlSize(.large)
                .disabled(songs.isEmpty)
        }
    }

    private var emptyMessage: String {
        switch kind {
        case .liked: return "Songs you like will show up here."
        case .downloaded: return "Downloaded songs will show up here."
        case .mostPlayed, .top: return "Play some songs and your top tracks will appear here."
        }
    }

    /// AutoPlaylistViewModel.syncLikedSongs: pull LM liked songs into the DB.
    private func syncLikedFromYouTube() async {
        syncing = true
        defer { syncing = false }
        do {
            let page = try await InnerTube.shared.likedSongs()
            for song in page.songs {
                let entity = LibraryStore.upsert(song: song, context: context, inLibrary: true)
                entity.liked = true
                if entity.likedDate == nil { entity.likedDate = .now }
            }
            try? context.save()
            message = "Synced \(page.songs.count) liked songs"
        } catch {
            message = "Sync failed — sign in from Account first"
        }
    }

    private func createPlaylistFromSelection() {
        let playlist = PlaylistEntity(name: "\(kind.title) \(Date().formatted(date: .abbreviated, time: .shortened))")
        context.insert(playlist)
        for (index, entity) in entities.filter({ selection.contains($0.id) }).enumerated() {
            context.insert(PlaylistSongMap(playlistId: playlist.id, songId: entity.id, position: index))
        }
        try? context.save()
        message = "Created playlist with \(selection.count) songs"
        selecting = false; selection = []
    }

    private func removeSelected() {
        for entity in entities where selection.contains(entity.id) {
            switch kind {
            case .liked: entity.liked = false; entity.likedDate = nil
            case .downloaded: downloads.delete(entity.id); entity.isDownloaded = false
            case .mostPlayed, .top: entity.totalPlayTime = 0
            }
        }
        try? context.save()
        selection = []
    }
}

// MARK: - StatsScreen.kt + StatsViewModel.kt

struct StatsPeriodView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \EventEntity.timestamp, order: .reverse) private var events: [EventEntity]
    @Query(sort: \SongEntity.title) private var allSongs: [SongEntity]
    @State private var periodId = StatPeriod.month.rawValue
    @State private var tabId = "songs"         // songs / artists / albums

    private var periodEvents: [EventEntity] {
        guard let days = StatPeriod(rawValue: periodId)?.days else { return events }
        let cutoff = Date().addingTimeInterval(-TimeInterval(days * 86400))
        return events.filter { $0.timestamp >= cutoff }
    }

    private var playTimeBySong: [(song: SongEntity, ms: Int64, plays: Int)] {
        var totals: [String: (ms: Int64, plays: Int)] = [:]
        for event in periodEvents {
            var entry = totals[event.songId] ?? (0, 0)
            entry.ms += event.playTime; entry.plays += 1
            totals[event.songId] = entry
        }
        return totals.compactMap { id, value in
            allSongs.first { $0.id == id }.map { (song: $0, ms: value.ms, plays: value.plays) }
        }.sorted { $0.ms > $1.ms }
    }

    var body: some View {
        VStack(spacing: 0) {
            OTFilterChips(options: StatPeriod.allCases.map { ($0.id, $0.rawValue) },
                          selectedId: $periodId)
            OTFilterChips(options: [("songs", "Songs"), ("artists", "Artists"), ("albums", "Albums")],
                          selectedId: $tabId)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    summaryCard
                    switch tabId {
                    case "artists": artistRows
                    case "albums": albumRows
                    default: songRows
                    }
                    if periodEvents.isEmpty {
                        EmptyPlaceholder(icon: "chart.bar", title: "No listening data",
                                         message: "Play some songs in this period first.")
                    }
                }
                .padding(.bottom, 8)
            }
        }
        .otBackground()
        .navigationTitle("Stats")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var summaryCard: some View {
        let totalMs = periodEvents.reduce(Int64(0)) { $0 + $1.playTime }
        return HStack(spacing: 12) {
            statBox(value: "\(periodEvents.count)", label: "Plays")
            statBox(value: "\(totalMs / 60000) min", label: "Listening time")
            statBox(value: "\(Set(periodEvents.map(\.songId)).count)", label: "Songs")
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    private func statBox(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.poppins(18, weight: .bold)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                .multilineTextAlignment(.center).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6).padding(.vertical, 14)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private var songRows: some View {
        ForEach(Array(playTimeBySong.prefix(50).enumerated()), id: \.element.song.id) { index, entry in
            let song = entry.song.toSongItem(
                artists: LibraryStore.artists(forSong: entry.song.id, context: context))
            HStack(spacing: 8) {
                Text("\(index + 1)").font(.poppins(15, weight: .semibold))
                    .foregroundStyle(OTTheme.accent).lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 28)
                SongRow(song: song, showAlbum: true)
                Text("\(entry.ms / 60000)m").font(.poppins(12))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .contentShape(Rectangle())
            .onTapGesture { Task { await PlayerEngine.shared.playRadio(from: song) } }
        }
    }

    @ViewBuilder private var artistRows: some View {
        let ranked = rankedArtists
        ForEach(Array(ranked.prefix(50).enumerated()), id: \.element.artist.id) { index, entry in
            NavigationLink {
                ArtistView(browseId: entry.artist.id, name: entry.artist.name)
            } label: {
                HStack(spacing: 12) {
                    Text("\(index + 1)").font(.poppins(15, weight: .semibold))
                        .foregroundStyle(OTTheme.accent).lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 28)
                    ArtworkView(url: entry.artist.thumbnailUrl.flatMap(URL.init(string:)),
                                size: OTTheme.listThumbnailSize, cornerRadius: 24)
                    Text(entry.artist.name).font(.poppins(15)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.9).frame(maxWidth: .infinity, alignment: .leading).layoutPriority(1)
                    Spacer()
                    Text("\(entry.ms / 60000)m").font(.poppins(12))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var rankedArtists: [(artist: ArtistEntity, ms: Int64)] {
        var totals: [String: Int64] = [:]
        for entry in playTimeBySong {
            for artist in LibraryStore.artists(forSong: entry.song.id, context: context) {
                if let id = artist.id { totals[id, default: 0] += entry.ms }
            }
        }
        return totals.compactMap { id, ms in
            let artist = (try? context.fetch(FetchDescriptor<ArtistEntity>(
                predicate: #Predicate { $0.id == id })))?.first
            return artist.map { (artist: $0, ms: ms) }
        }.sorted { $0.ms > $1.ms }
    }

    @ViewBuilder private var albumRows: some View {
        let ranked = rankedAlbums
        ForEach(Array(ranked.prefix(50).enumerated()), id: \.element.albumId) { index, entry in
            NavigationLink {
                AlbumView(browseId: entry.albumId, title: entry.title)
            } label: {
                HStack(spacing: 12) {
                    Text("\(index + 1)").font(.poppins(15, weight: .semibold))
                        .foregroundStyle(OTTheme.accent).lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 28)
                    ArtworkView(url: entry.thumbnail, size: OTTheme.listThumbnailSize,
                                cornerRadius: OTTheme.thumbnailCornerRadius)
                    Text(entry.title).font(.poppins(15)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.9).frame(maxWidth: .infinity, alignment: .leading).layoutPriority(1)
                    Spacer()
                    Text("\(entry.ms / 60000)m").font(.poppins(12))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var rankedAlbums: [(albumId: String, title: String, thumbnail: URL?, ms: Int64)] {
        var totals: [String: (title: String, thumbnail: URL?, ms: Int64)] = [:]
        for entry in playTimeBySong {
            guard let albumId = entry.song.albumId else { continue }
            var current = totals[albumId] ?? (entry.song.albumName ?? "Album",
                                              entry.song.thumbnailUrl.flatMap(URL.init(string:)), 0)
            current.ms += entry.ms
            totals[albumId] = current
        }
        return totals.map { (albumId: $0.key, title: $0.value.title,
                             thumbnail: $0.value.thumbnail, ms: $0.value.ms) }
            .sorted { $0.ms > $1.ms }
    }
}

// MARK: - YearInMusicScreen.kt + YearInMusicViewModel.kt

struct YearInMusicView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \EventEntity.timestamp) private var events: [EventEntity]
    @Query(sort: \SongEntity.title) private var allSongs: [SongEntity]
    @State private var selectedYear = Calendar.current.component(.year, from: .now)

    private var availableYears: [Int] {
        let current = Calendar.current.component(.year, from: .now)
        guard let first = events.first else { return [current] }
        let start = Calendar.current.component(.year, from: first.timestamp)
        return Array((start...current).reversed())
    }

    private var yearEvents: [EventEntity] {
        events.filter { Calendar.current.component(.year, from: $0.timestamp) == selectedYear }
    }

    private var topSongs: [(song: SongEntity, ms: Int64, plays: Int)] {
        var totals: [String: (ms: Int64, plays: Int)] = [:]
        for event in yearEvents {
            var entry = totals[event.songId] ?? (0, 0)
            entry.ms += event.playTime; entry.plays += 1
            totals[event.songId] = entry
        }
        return totals.compactMap { id, value in
            allSongs.first { $0.id == id }.map { (song: $0, ms: value.ms, plays: value.plays) }
        }.sorted { $0.ms > $1.ms }
    }

    private var monthlyMinutes: [Int] {
        var months = Array(repeating: Int64(0), count: 12)
        for event in yearEvents {
            let month = Calendar.current.component(.month, from: event.timestamp) - 1
            if months.indices.contains(month) { months[month] += event.playTime }
        }
        return months.map { Int($0 / 60000) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                OTFilterChips(options: availableYears.map { (String($0), String($0)) },
                              selectedId: Binding(
                                get: { String(selectedYear) },
                                set: { selectedYear = Int($0) ?? selectedYear }))
                heroCard
                if yearEvents.isEmpty {
                    EmptyPlaceholder(icon: "calendar", title: "No listening data for \(selectedYear)",
                                     message: "Your year in music will appear here once you play songs.")
                } else {
                    monthlyChart
                    topSongsSection
                    topArtistsSection
                }
            }
            .padding(.top, 12).padding(.bottom, 8)
        }
        .otBackground()
        .navigationTitle("Year in Music")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: shareText) { Image(systemName: "square.and.arrow.up") }
            }
        }
    }

    private var heroCard: some View {
        let totalMs = yearEvents.reduce(Int64(0)) { $0 + $1.playTime }
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(selectedYear)").font(.poppins(40, weight: .bold)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text("Your Year in Music").font(.poppins(18, weight: .semibold))
                .foregroundStyle(OTTheme.accent)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 12) {
                heroStat(value: "\(totalMs / 60000)", label: "minutes listened")
                heroStat(value: "\(yearEvents.count)", label: "plays")
                heroStat(value: "\(Set(yearEvents.map(\.songId)).count)",
                         label: "different songs")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(LinearGradient(colors: [OTTheme.accent.opacity(0.85), OTTheme.surfaceContainer],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, 16)
    }

    private func heroStat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.poppins(22, weight: .bold)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var monthlyChart: some View {
        let values = monthlyMinutes
        let maxValue = max(values.max() ?? 1, 1)
        let labels = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
        return VStack(alignment: .leading, spacing: 12) {
            Text("Minutes by month").font(.poppins(18, weight: .semibold))
                .foregroundStyle(.white).padding(.horizontal, 16)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(OTTheme.accent)
                            .frame(height: max(4, CGFloat(value) / CGFloat(maxValue) * 110))
                        Text(labels[index]).font(.poppins(11))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
    }

    private var topSongsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Top songs").font(.poppins(18, weight: .semibold))
                .foregroundStyle(.white).padding(.horizontal, 16)
            ForEach(Array(topSongs.prefix(10).enumerated()), id: \.element.song.id) { index, entry in
                let song = entry.song.toSongItem(
                    artists: LibraryStore.artists(forSong: entry.song.id, context: context))
                HStack(spacing: 8) {
                    Text("\(index + 1)").font(.poppins(16, weight: .bold))
                        .foregroundStyle(OTTheme.accent).lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 28)
                    SongRow(song: song, showAlbum: true)
                    Text("\(entry.plays) plays").font(.poppins(12))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
                .padding(.horizontal, 16).padding(.vertical, 6)
                .contentShape(Rectangle())
                .onTapGesture { Task { await PlayerEngine.shared.playRadio(from: song) } }
            }
        }
    }

    private var topArtistsSection: some View {
        var totals: [String: (name: String, thumbnail: URL?, ms: Int64)] = [:]
        for entry in topSongs {
            for artist in LibraryStore.artists(forSong: entry.song.id, context: context) {
                guard let id = artist.id else { continue }
                var current = totals[id] ?? (artist.name, nil, 0)
                current.ms += entry.ms
                totals[id] = current
            }
        }
        let ranked = totals.sorted { $0.value.ms > $1.value.ms }.prefix(10)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Top artists").font(.poppins(18, weight: .semibold))
                .foregroundStyle(.white).padding(.horizontal, 16)
            ForEach(Array(ranked.enumerated()), id: \.element.key) { index, entry in
                NavigationLink {
                    ArtistView(browseId: entry.key, name: entry.value.name)
                } label: {
                    HStack(spacing: 12) {
                        Text("\(index + 1)").font(.poppins(16, weight: .bold))
                            .foregroundStyle(OTTheme.accent).lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 28)
                        Text(entry.value.name).font(.poppins(15)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.9).frame(maxWidth: .infinity, alignment: .leading).layoutPriority(1)
                        Spacer()
                        Text("\(entry.value.ms / 60000)m").font(.poppins(12))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var shareText: String {
        let totalMs = yearEvents.reduce(Int64(0)) { $0 + $1.playTime }
        let top = topSongs.first?.song.title ?? "-"
        return "My \(selectedYear) in Music on OpenTune: \(totalMs / 60000) minutes, "
            + "\(yearEvents.count) plays. Top song: \(top)"
    }
}

// MARK: - LibrarySpotifyPlaylistsScreen.kt + SpotifyPlaylistScreen.kt

struct SpotifyPlaylistsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("spotifyAccessToken") private var accessToken = ""
    @State private var tracks: [SpotifyTrack] = []
    @State private var playlistIdInput = ""
    @State private var loading = false
    @State private var error: String?
    @State private var message: String?
    @State private var resolvingId: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if accessToken.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Connect Spotify").font(.poppins(18, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Paste a Spotify Web API access token to import your saved tracks and playlists. Android logs in via SpotifyAuth OAuth; on iOS the token is stored locally and only sent to api.spotify.com.")
                            .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                        SecureField("Access token", text: $accessToken)
                            .textFieldStyle(.roundedBorder)
                    }
                    .padding(16)
                } else {
                    HStack(spacing: 10) {
                        Button {
                            Task { await loadSaved() }
                        } label: {
                            Label("Saved tracks", systemImage: "heart")
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                            .tint(OTTheme.accent)
                        Button(role: .destructive) {
                            accessToken = ""; tracks = []
                        } label: { Text("Disconnect").lineLimit(1).minimumScaleFactor(0.8) }
                            .buttonStyle(.bordered).controlSize(.large)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)

                    HStack(spacing: 10) {
                        TextField("Spotify playlist ID or link", text: $playlistIdInput)
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .layoutPriority(1)
                        Button("Import") { Task { await loadPlaylist() } }
                            .buttonStyle(.bordered).controlSize(.large)
                            .disabled(playlistIdInput.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 10)
                }

                if loading { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 24) }
                if let error {
                    EmptyPlaceholder(icon: "wifi.slash", title: "Spotify error", message: error)
                }
                if let message {
                    Text(message).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                        .padding(.horizontal, 16).padding(.vertical, 6)
                }
                if !tracks.isEmpty {
                    HStack(spacing: 12) {
                        Button {
                            Task { await playAll() }
                        } label: {
                            Label("Play all", systemImage: "play.fill")
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                            .tint(OTTheme.accent)
                        Button {
                            Task { await importToLibrary() }
                        } label: {
                            Label("Import to library", systemImage: "square.and.arrow.down")
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                            .buttonStyle(.bordered).controlSize(.large)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                }
                ForEach(tracks) { track in
                    HStack(spacing: 12) {
                        ArtworkView(url: track.imageURL, size: OTTheme.listThumbnailSize,
                                    cornerRadius: OTTheme.thumbnailCornerRadius)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.name).font(.poppins(15)).foregroundStyle(.white)
                                .lineLimit(1).minimumScaleFactor(0.9)
                            Text(track.artists.joined(separator: ", "))
                                .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                                .lineLimit(1).minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(1)
                        Spacer(minLength: 0)
                        if resolvingId == track.id { ProgressView() }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .contentShape(Rectangle())
                    .onTapGesture { Task { await play(track) } }
                }
            }
            .padding(.bottom, 8)
        }
        .otBackground()
        .navigationTitle("Spotify")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func loadSaved() async {
        loading = true; error = nil
        do { tracks = try await SpotifyAPI.savedTracks() }
        catch { self.error = error.localizedDescription }
        loading = false
    }

    private func loadPlaylist() async {
        var id = playlistIdInput.trimmingCharacters(in: .whitespaces)
        if let range = id.range(of: "playlist/") {
            id = String(id[range.upperBound...])
            id = String(id.prefix { $0 != "?" && $0 != "/" })
        }
        loading = true; error = nil
        do { tracks = try await SpotifyAPI.playlistTracks(id: id) }
        catch { self.error = error.localizedDescription }
        loading = false
    }

    /// SpotifyPlaybackResolver.kt: resolve to YouTube, then play.
    private func play(_ track: SpotifyTrack) async {
        resolvingId = track.id
        defer { resolvingId = nil }
        if let song = await SpotifyAPI.resolveToYouTube(track) {
            await PlayerEngine.shared.playRadio(from: song)
        } else {
            message = "Couldn't find \"\(track.name)\" on YouTube Music"
        }
    }

    private func playAll() async {
        var songs: [SongItem] = []
        for track in tracks.prefix(25) {
            if let song = await SpotifyAPI.resolveToYouTube(track) { songs.append(song) }
        }
        if !songs.isEmpty { await PlayerEngine.shared.play(songs: songs) }
        message = "Resolved \(songs.count) of \(min(tracks.count, 25)) tracks"
    }

    private func importToLibrary() async {
        let playlist = PlaylistEntity(name: "Spotify import \(Date().formatted(date: .abbreviated, time: .shortened))")
        context.insert(playlist)
        var position = 0
        for track in tracks {
            guard let song = await SpotifyAPI.resolveToYouTube(track) else { continue }
            _ = LibraryStore.upsert(song: song, context: context, inLibrary: true)
            context.insert(PlaylistSongMap(playlistId: playlist.id, songId: song.id, position: position))
            position += 1
        }
        if let first = tracks.first { playlist.thumbnailUrl = first.imageURL?.absoluteString }
        try? context.save()
        message = "Imported \(position) songs into \"\(playlist.name)\""
    }
}

// MARK: - AccountScreen.kt + LoginScreen.kt

struct AccountView: View {
    @AppStorage(PrefKey.innertubeCookie) private var cookie = ""
    @AppStorage(PrefKey.accountName) private var storedName = ""
    @AppStorage(PrefKey.accountEmail) private var storedEmail = ""
    @State private var account: AccountInfo?
    @State private var loading = false
    @State private var error: String?
    @State private var librarySections: [HomeSection] = []

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                profileHeader
                if cookie.isEmpty {
                    loginForm
                } else {
                    libraryLinks
                    ForEach(librarySections) { SectionCarousel(section: $0) }
                    Button(role: .destructive) {
                        cookie = ""; storedName = ""; storedEmail = ""
                        account = nil; librarySections = []
                    } label: {
                        Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .padding(.horizontal, 16)
                }
                if let error {
                    Text(error).font(.poppins(13)).foregroundStyle(.red)
                        .padding(.horizontal, 16)
                }
            }
            .padding(.top, 16).padding(.bottom, 8)
        }
        .otBackground()
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
        .task { if !cookie.isEmpty { await refresh() } }
        .refreshable { if !cookie.isEmpty { await refresh() } }
    }

    private var profileHeader: some View {
        HStack(spacing: 16) {
            ArtworkView(url: account?.thumbnailURL, size: 72, cornerRadius: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(account?.name ?? (storedName.isEmpty ? "Guest" : storedName))
                    .font(.poppins(20, weight: .bold)).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                if let handle = account?.channelHandle {
                    Text(handle).font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                if let email = account?.email ?? (storedEmail.isEmpty ? nil : storedEmail) {
                    Text(email).font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                if cookie.isEmpty {
                    Text("Not signed in").font(.poppins(13)).foregroundStyle(OTTheme.accent)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            Spacer(minLength: 0)
            if loading { ProgressView() }
        }
        .padding(.horizontal, 16)
    }

    /// LoginScreen.kt uses a WebView on accounts.google.com and extracts the
    /// cookie. iOS equivalent here: paste the Cookie header (same storage key).
    private var loginForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sign in to YouTube Music").font(.poppins(18, weight: .semibold))
                .foregroundStyle(.white)
            Text("OpenTune works without an account. Signing in syncs your library, liked songs and playlists. Paste the Cookie header from music.youtube.com — it is stored locally and only sent to music.youtube.com.")
                .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
            SecureField("Paste cookie header", text: $cookie)
                .textFieldStyle(.roundedBorder)
            Button {
                Task { await refresh() }
            } label: {
                Label("Sign in", systemImage: "person.crop.circle.badge.checkmark")
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
                .buttonStyle(.borderedProminent).controlSize(.large).tint(OTTheme.accent)
                .disabled(cookie.trimmingCharacters(in: .whitespaces).isEmpty)
            Link("Open YouTube Music", destination: URL(string: "https://music.youtube.com")!)
                .font(.poppins(13))
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .padding(16)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }

    private var libraryLinks: some View {
        VStack(spacing: 0) {
            accountRow(icon: "heart.fill", title: "Liked songs") {
                AutoPlaylistView(kind: .liked)
            }
            accountRow(icon: "clock.fill", title: "History") { HistoryFullView() }
            accountRow(icon: "chart.bar.fill", title: "Stats") { StatsPeriodView() }
            accountRow(icon: "calendar", title: "Year in Music") { YearInMusicView() }
            accountRow(icon: "arrow.down.circle.fill", title: "Downloads") { DownloadQueueView() }
        }
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }

    private func accountRow<Destination: View>(
        icon: String, title: String,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink { destination() } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).foregroundStyle(OTTheme.accent).frame(width: 24)
                Text(title).font(.poppins(15)).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption)
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
            .frame(minHeight: 56)
            .padding(.horizontal, 16).padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func refresh() async {
        loading = true; error = nil
        do {
            let info = try await InnerTube.shared.accountInfo()
            account = info
            storedName = info.name
            storedEmail = info.email ?? ""
        } catch {
            self.error = "Couldn't load account — cookie may be expired"
        }
        // AccountViewModel library shelves (playlists / albums / artists).
        var sections: [HomeSection] = []
        if let page = try? await InnerTube.shared.libraryPlaylists(), !page.items.isEmpty {
            sections.append(HomeSection(title: "Your playlists", items: page.items))
        }
        if let page = try? await InnerTube.shared.libraryAlbums(), !page.items.isEmpty {
            sections.append(HomeSection(title: "Your albums", items: page.items))
        }
        if let page = try? await InnerTube.shared.libraryArtists(), !page.items.isEmpty {
            sections.append(HomeSection(title: "Your artists", items: page.items))
        }
        librarySections = sections
        loading = false
    }
}

// MARK: - AlbumScreen.kt / ArtistScreen.kt extra sections

/// AlbumScreen "Other versions" + related shelves, and ArtistScreen
/// Singles / Appears on / Fans also like shelves — whatever InnerTube
/// returns in the browse response beyond the main track list.
struct AlbumExtraSectionsView: View {
    var browseId: String
    @State private var sections: [HomeSection] = []
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(sections) { SectionCarousel(section: $0) }
            if loaded && sections.isEmpty {
                EmptyPlaceholder(title: "No extra sections",
                                 message: "YouTube Music returned no other versions or related shelves for this album.")
            }
        }
        .task {
            if let json = try? await InnerTube.shared.browse(browseId: browseId) {
                sections = InnerTube.shared.parseSections(json).filter { section in
                    // Drop the main track shelf (all songs); keep versions/related.
                    !section.items.allSatisfy { if case .song = $0 { return true }; return false }
                }
            }
            loaded = true
        }
    }
}

struct ArtistExtraSectionsView: View {
    var browseId: String
    @State private var sections: [HomeSection] = []
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(sections) { section in
                VStack(alignment: .leading, spacing: 8) {
                    SectionCarousel(section: section)
                    if section.items.count > 10 {
                        NavigationLink {
                            ArtistItemsFullView(title: section.title, items: section.items)
                        } label: {
                            Text("See all").font(.poppins(13, weight: .medium))
                                .foregroundStyle(OTTheme.accent)
                                .frame(minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            if loaded && sections.isEmpty {
                EmptyPlaceholder(icon: "person", title: "No sections",
                                 message: "YouTube Music returned no shelves for this artist.")
            }
        }
        .task {
            if let page = try? await InnerTube.shared.artist(browseId: browseId) {
                sections = page.sections
            }
            loaded = true
        }
    }
}

/// ArtistItemsScreen.kt: full grid of one artist shelf, with grid/list toggle.
struct ArtistItemsFullView: View {
    var title: String
    var items: [YTItem]
    @State private var isGrid = true
    @State private var sortId = "default"
    @State private var descending = false

    private var visible: [YTItem] {
        var list = items
        if sortId == "name" {
            list.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
        return descending ? Array(list.reversed()) : list
    }

    var body: some View {
        VStack(spacing: 0) {
            OTSortHeader(options: [("default", "Default"), ("name", "Name")],
                         selectedId: $sortId, descending: $descending, isGrid: $isGrid)
            ScrollView {
                if isGrid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 200), spacing: 14)], spacing: 18) {
                        ForEach(visible) { item in itemLink(item) { OTGridItemFull(item: item, width: nil) } }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 8)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(visible) { ItemDestination(item: $0).padding(.horizontal, 16).padding(.vertical, 6) }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
        .otBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func itemLink<Label: View>(_ item: YTItem,
                                       @ViewBuilder label: () -> Label) -> some View {
        switch item {
        case .song(let song):
            Button { Task { await PlayerEngine.shared.playRadio(from: song) } } label: { label() }
                .buttonStyle(.plain)
        case .album(let album):
            NavigationLink { AlbumView(browseId: album.id, title: album.title) } label: { label() }
                .buttonStyle(.plain)
        case .artist(let artist):
            NavigationLink { ArtistView(browseId: artist.id, name: artist.name) } label: { label() }
                .buttonStyle(.plain)
        case .playlist(let playlist):
            NavigationLink { PlaylistView(browseId: playlist.id, title: playlist.title) } label: { label() }
                .buttonStyle(.plain)
        }
    }
}

// MARK: - LocalSearchScreen.kt

struct LocalSearchFullView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SongEntity.title) private var songs: [SongEntity]
    @Query(sort: \AlbumEntity.title) private var albums: [AlbumEntity]
    @Query(sort: \ArtistEntity.name) private var artists: [ArtistEntity]
    @Query(sort: \PlaylistEntity.name) private var playlists: [PlaylistEntity]
    @State private var query = ""
    @State private var chipId = "all"

    private func matches(_ text: String) -> Bool {
        query.isEmpty || text.localizedCaseInsensitiveContains(query)
    }

    var body: some View {
        VStack(spacing: 0) {
            OTFilterChips(options: [("all", "All"), ("songs", "Songs"), ("albums", "Albums"),
                                    ("artists", "Artists"), ("playlists", "Playlists")],
                          selectedId: $chipId)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if chipId == "all" || chipId == "songs" {
                        let found = songs.filter { $0.inLibrary != nil && matches($0.title) }
                        if !found.isEmpty {
                            sectionTitle("Songs")
                            ForEach(found) { entity in
                                let song = entity.toSongItem(
                                    artists: LibraryStore.artists(forSong: entity.id, context: context))
                                SongRow(song: song, showAlbum: true)
                                    .padding(.horizontal, 16).padding(.vertical, 6)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        Task { await PlayerEngine.shared.playRadio(from: song) }
                                    }
                            }
                        }
                    }
                    if chipId == "all" || chipId == "albums" {
                        let found = albums.filter { matches($0.title) }
                        if !found.isEmpty {
                            sectionTitle("Albums")
                            ForEach(found) { album in
                                NavigationLink {
                                    AlbumView(browseId: album.id, title: album.title)
                                } label: {
                                    simpleRow(title: album.title,
                                              subtitle: album.year.map(String.init) ?? "Album",
                                              thumbnail: album.thumbnailUrl.flatMap(URL.init(string:)),
                                              round: false)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if chipId == "all" || chipId == "artists" {
                        let found = artists.filter { matches($0.name) }
                        if !found.isEmpty {
                            sectionTitle("Artists")
                            ForEach(found) { artist in
                                NavigationLink {
                                    ArtistView(browseId: artist.id, name: artist.name)
                                } label: {
                                    simpleRow(title: artist.name, subtitle: "Artist",
                                              thumbnail: artist.thumbnailUrl.flatMap(URL.init(string:)),
                                              round: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if chipId == "all" || chipId == "playlists" {
                        let found = playlists.filter { matches($0.name) }
                        if !found.isEmpty {
                            sectionTitle("Playlists")
                            ForEach(found) { playlist in
                                NavigationLink {
                                    if playlist.isEditable {
                                        LocalPlaylistView(playlist: playlist)
                                    } else {
                                        PlaylistView(browseId: playlist.browseId ?? playlist.id,
                                                     title: playlist.name)
                                    }
                                } label: {
                                    simpleRow(title: playlist.name, subtitle: "Playlist",
                                              thumbnail: playlist.thumbnailUrl.flatMap(URL.init(string:)),
                                              round: false)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if !query.isEmpty && songs.allSatisfy({ !matches($0.title) })
                        && albums.allSatisfy({ !matches($0.title) })
                        && artists.allSatisfy({ !matches($0.name) })
                        && playlists.allSatisfy({ !matches($0.name) }) {
                        EmptyPlaceholder(icon: "magnifyingglass", title: "No results",
                                         message: "Nothing in your library matches \"\(query)\".")
                    }
                }
                .padding(.bottom, 8)
            }
        }
        .otBackground()
        .navigationTitle("Search library")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Songs, albums, artists, playlists")
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 6)
    }

    private func simpleRow(title: String, subtitle: String, thumbnail: URL?, round: Bool) -> some View {
        HStack(spacing: 12) {
            ArtworkView(url: thumbnail, size: OTTheme.listThumbnailSize,
                        cornerRadius: round ? 24 : OTTheme.thumbnailCornerRadius)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.poppins(15)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.9)
                Text(subtitle).font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                    .lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 56)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

// MARK: - HistoryScreen.kt

struct HistoryFullView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \EventEntity.timestamp, order: .reverse) private var events: [EventEntity]
    @State private var chipId = "local"        // local / online
    @State private var onlineSections: [HomeSection] = []
    @State private var onlineError: String?

    private var grouped: [(day: String, events: [EventEntity])] {
        let calendar = Calendar.current
        var groups: [(day: String, events: [EventEntity])] = []
        for event in events {
            let label: String
            if calendar.isDateInToday(event.timestamp) { label = "Today" }
            else if calendar.isDateInYesterday(event.timestamp) { label = "Yesterday" }
            else {
                label = event.timestamp.formatted(date: .abbreviated, time: .omitted)
            }
            if groups.last?.day == label {
                groups[groups.count - 1].events.append(event)
            } else {
                groups.append((label, [event]))
            }
        }
        return groups
    }

    var body: some View {
        VStack(spacing: 0) {
            OTFilterChips(options: [("local", "On this device"), ("online", "YouTube Music")],
                          selectedId: $chipId)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if chipId == "local" {
                        if events.isEmpty {
                            EmptyPlaceholder(icon: "clock", title: "No history yet")
                        }
                        ForEach(grouped, id: \.day) { group in
                            Text(group.day).font(.poppins(16, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 6)
                            ForEach(group.events) { event in
                                if let song = songItem(event.songId) {
                                    SongRow(song: song, showAlbum: true)
                                        .padding(.horizontal, 16).padding(.vertical, 6)
                                        .contentShape(Rectangle())
                                        .onTapGesture {
                                            Task { await PlayerEngine.shared.playRadio(from: song) }
                                        }
                                }
                            }
                        }
                    } else {
                        if let onlineError {
                            EmptyPlaceholder(icon: "wifi.slash", title: "Couldn't load history",
                                             message: onlineError)
                        } else if onlineSections.isEmpty {
                            ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                        } else {
                            ForEach(onlineSections) { section in
                                Text(section.title).font(.poppins(16, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                    .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 6)
                                ForEach(section.items) {
                                    ItemDestination(item: $0)
                                        .padding(.horizontal, 16).padding(.vertical, 6)
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 8)
            }
        }
        .otBackground()
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if chipId == "local" && !events.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear") {
                        events.forEach { context.delete($0) }
                        try? context.save()
                    }
                }
            }
        }
        .task(id: chipId) {
            guard chipId == "online", onlineSections.isEmpty else { return }
            do {
                onlineSections = try await InnerTube.shared.musicHistory()
                if onlineSections.isEmpty {
                    onlineError = "No history returned — sign in from Account first"
                }
            } catch {
                onlineError = "Couldn't load history — sign in from Account first"
            }
        }
    }

    private func songItem(_ id: String) -> SongItem? {
        let entity = (try? context.fetch(FetchDescriptor<SongEntity>(
            predicate: #Predicate { $0.id == id })))?.first
        return entity?.toSongItem(artists: LibraryStore.artists(forSong: id, context: context))
    }
}
