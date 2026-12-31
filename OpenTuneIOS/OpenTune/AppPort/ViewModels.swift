// ViewModels.swift
// LINE-BY-LINE port of OpenTune Android viewmodels/ (30 Kotlin files,
// 5,227 lines) -> iOS Swift. OT-prefixed @MainActor ObservableObjects;
// @Published state keeps Kotlin StateFlow/mutableState names & semantics;
// loading/pagination/sort/filter logic, constants and error strings exact.
// Uses OTYouTube / OTDatabaseDao / InnerTube / OTPage* types from earlier
// batches. iOS-impossible parts captioned inline (PoToken WebView/BotGuard
// generation, ExoDownloadService intents, Media3 SimpleCache, Android
// SQLite song.db restore, DataStore .preferences_pb, exitProcess restart).
//
// Kotlin files ported:
//   viewmodels/AboutViewModel.kt (128 lines)
//   viewmodels/AccountViewModel.kt (61 lines)
//   viewmodels/AlbumViewModel.kt (141 lines)
//   viewmodels/ArtistAlbumsViewModel.kt (31 lines)
//   viewmodels/ArtistItemsViewModel.kt (91 lines)
//   viewmodels/ArtistViewModel.kt (95 lines)
//   viewmodels/AutoPlaylistViewModel.kt (131 lines)
//   viewmodels/BackupRestoreViewModel.kt (930 lines)
//   viewmodels/BrowseViewModel.kt (52 lines)
//   viewmodels/CachePlaylistViewModel.kt (77 lines)
//   viewmodels/ChartsViewModel.kt (67 lines)
//   viewmodels/DownloadQueueViewModel.kt (120 lines)
//   viewmodels/ExploreViewModel.kt (84 lines)
//   viewmodels/FilebinUploader.kt (164 lines)
//   viewmodels/HistoryViewModel.kt (109 lines)
//   viewmodels/HomeViewModel.kt (570 lines)
//   viewmodels/LibraryViewModels.kt (539 lines)
//   viewmodels/LocalPlaylistViewModel.kt (558 lines)
//   viewmodels/LocalSearchViewModel.kt (103 lines)
//   viewmodels/LyricsMenuViewModel.kt (111 lines)
//   viewmodels/MoodAndGenresViewModel.kt (38 lines)
//   viewmodels/NewReleaseViewModel.kt (113 lines)
//   viewmodels/OnlinePlaylistViewModel.kt (178 lines)
//   viewmodels/OnlineSearchSuggestionViewModel.kt (107 lines)
//   viewmodels/OnlineSearchViewModel.kt (149 lines)
//   viewmodels/PoTokenViewModel.kt (55 lines)
//   viewmodels/StatsViewModel.kt (183 lines)
//   viewmodels/TopPlaylistViewModel.kt (44 lines)
//   viewmodels/YearInMusicViewModel.kt (146 lines)
//   viewmodels/YouTubeBrowseViewModel.kt (52 lines)

import Foundation
import Combine
import SwiftUI
import SwiftData

// MARK: - viewmodels/AboutViewModel.kt (128 lines)
// Kotlin ViewModel + MutableStateFlow -> @MainActor ObservableObject +
// @Published (same field names/semantics). viewModelScope.launch -> Task.
// HttpURLConnection (connect/read timeout 5000ms, User-Agent
// "OpenTune-Android") -> URLSession with the same timeouts/header.
// org.json.JSONArray optString/optInt -> JSONSerialization with the same
// default values. Shared helpers for this file part are OTVM1/otVM1
// prefixed so the three parallel parts cannot collide when assembled.

/// utils/Utils.kt reportException(throwable) { throwable.printStackTrace() }
private func otVM1ReportException(_ error: Error) {
    print(error)
    OTGlobalLog.append(level: OTAndroidLogLevel.error, tag: nil,
                       message: "\(error)")
}

/// Kotlin Throwable.message equivalent for the error strings the
/// viewmodels surface (e.g. AlbumViewModel's NOT_FOUND check).
private func otVM1ErrorMessage(_ error: Error) -> String {
    if let localized = error as? LocalizedError,
       let description = localized.errorDescription, !description.isEmpty {
        return description
    }
    return (error as NSError).localizedDescription
}

/// Kotlin List<YTItem>.distinctBy { it.id } (order-preserving, first wins).
private func otVM1DistinctById(_ items: [OTPageItem]) -> [OTPageItem] {
    var seen = Set<String>()
    return items.filter { seen.insert($0.id).inserted }
}

// data class Contributor(avatarUrl, name, role, profileUrl)
struct OTContributor: Equatable, Identifiable {
    var avatarUrl: String
    var name: String
    var role: String
    var profileUrl: String
    var id: String { profileUrl }
}

@MainActor
final class OTAboutViewModel: ObservableObject {
    // private val _contributors / val contributors: StateFlow<List<Contributor>>
    @Published private(set) var contributors: [OTContributor] = []
    @Published private(set) var isLoading: Bool = true
    @Published private(set) var error: String? = nil

    init() {
        fetchContributorsFromGitHub()
    }

    func fetchContributorsFromGitHub() {
        // viewModelScope.launch { ... withContext(Dispatchers.IO) { ... } }
        Task { [weak self] in
            guard let self else { return }
            isLoading = true
            error = nil

            let result: [OTContributor]
            do {
                var request = URLRequest(
                    url: URL(string: "https://api.github.com/repos/Arturo254/OpenTune/contributors")!)
                request.httpMethod = "GET"
                request.setValue("OpenTune-Android", forHTTPHeaderField: "User-Agent")
                // connection.connectTimeout = 5000; connection.readTimeout = 5000
                request.timeoutInterval = 5
                let (data, response) = try await URLSession.shared.data(for: request)
                let responseCode = (response as? HTTPURLResponse)?.statusCode ?? -1
                if responseCode == 200 { // HttpURLConnection.HTTP_OK
                    result = parseContributors(String(decoding: data, as: UTF8.self))
                } else {
                    error = "Error: \(responseCode)"
                    result = getFallbackContributors()
                }
            } catch {
                self.error = otVM1ErrorMessage(error)
                result = getFallbackContributors()
            }

            contributors = result
            isLoading = false
        }
    }

    private func parseContributors(_ jsonResponse: String) -> [OTContributor] {
        var contributorsList: [OTContributor] = []
        do {
            guard let jsonArray = try JSONSerialization.jsonObject(
                    with: Data(jsonResponse.utf8)) as? [[String: Any]] else {
                return getFallbackContributors()
            }
            for contributor in jsonArray {
                contributorsList.append(
                    OTContributor(
                        avatarUrl: contributor["avatar_url"] as? String ?? "",
                        name: contributor["login"] as? String ?? "",
                        role: "\((contributor["contributions"] as? NSNumber)?.intValue ?? 0) contributions",
                        profileUrl: contributor["html_url"] as? String ?? ""))
            }
        } catch {
            return getFallbackContributors()
        }
        return contributorsList
    }

    private func getFallbackContributors() -> [OTContributor] {
        [
            OTContributor(
                avatarUrl: "https://avatars.githubusercontent.com/u/87346871?v=4",
                name: "Arturo254",
                role: "Original Creator & App Owner",
                profileUrl: "https://github.com/Arturo254"),
            OTContributor(
                avatarUrl: "https://avatars.githubusercontent.com/u/104271815?v=4",
                name: "Erorr40",
                role: "Maintainer & Updates",
                profileUrl: "https://github.com/Erorr40"),
            OTContributor(
                avatarUrl: "https://avatars.githubusercontent.com/u/205341163?v=4",
                name: "ϟ Xamax-code",
                role: "Code Refactor",
                profileUrl: "https://github.com/xamax-code"),
            OTContributor(
                avatarUrl: "https://avatars.githubusercontent.com/u/147309938?v=4",
                name: "「★」 RightSideUpCak3",
                role: "Feature Developer",
                profileUrl: "https://github.com/RightSideUpCak3"),
        ]
    }
}

// MARK: - viewmodels/AccountViewModel.kt (61 lines)
// YouTube.library(...).completed() -> OTYouTube.library +
// OTInnerTubeUtils.completeLibraryPage over libraryContinuation (the
// innertube utils/Utils.kt completed() guards: max 50 requests, stop on
// repeated continuation, stop after 2 consecutive empty pages), exactly
// as AppPort/Utils.swift's completedLibrary does for SyncUtils.
// filterIsInstance<PlaylistItem>() etc. -> OTPageItem case matching.

enum OTAccountContentType: String, CaseIterable {
    case playlists = "PLAYLISTS"
    case albums = "ALBUMS"
    case artists = "ARTISTS"
}

@MainActor
final class OTAccountViewModel: ObservableObject {
    @Published private(set) var playlists: [OTPagePlaylistItem]? = nil
    @Published private(set) var albums: [OTPageAlbumItem]? = nil
    @Published private(set) var artists: [OTPageArtistItem]? = nil

    // Selected content type for chips
    @Published private(set) var selectedContentType: OTAccountContentType = .playlists

    init() {
        // viewModelScope.launch { three sequential library loads }
        Task { [weak self] in
            guard let self else { return }
            switch await Self.libraryCompleted(browseId: "FEmusic_liked_playlists") {
            case .success(let items):
                playlists = items.compactMap { item in
                    if case .playlist(let playlist) = item { return playlist }
                    return nil
                }.filter { $0.id != "SE" }
            case .failure(let error):
                otVM1ReportException(error)
            }
            switch await Self.libraryCompleted(browseId: "FEmusic_liked_albums") {
            case .success(let items):
                albums = items.compactMap { item in
                    if case .album(let album) = item { return album }
                    return nil
                }
            case .failure(let error):
                otVM1ReportException(error)
            }
            switch await Self.libraryCompleted(browseId: "FEmusic_library_corpus_artists") {
            case .success(let items):
                artists = items.compactMap { item in
                    if case .artist(let artist) = item { return artist }
                    return nil
                }
            case .failure(let error):
                otVM1ReportException(error)
            }
        }
    }

    func setSelectedContentType(_ contentType: OTAccountContentType) {
        selectedContentType = contentType
    }

    /// Result<LibraryPage>.completed() (innertube/utils/Utils.kt).
    private static func libraryCompleted(
        browseId: String
    ) async -> Result<[OTPageItem], Error> {
        switch await OTYouTube.library(browseId: browseId) {
        case .failure(let error):
            return .failure(error)
        case .success(let page):
            let items = await OTInnerTubeUtils.completeLibraryPage(
                items: page.items,
                continuation: page.continuation
            ) { continuation in
                switch await OTYouTube.libraryContinuation(continuation: continuation) {
                case .success(let next):
                    return (items: next.items, continuation: next.continuation)
                case .failure:
                    return nil
                }
            }
            return .success(items)
        }
    }
}

// MARK: - viewmodels/AlbumViewModel.kt (141 lines)
// SavedStateHandle["albumId"] -> init parameter. Room Flow
// database.albumWithSongs(albumId).stateIn(Eagerly, null) -> @Published
// snapshot refreshed from OTDatabaseDao (SwiftData has no Flow; the
// snapshot is re-read after every fetch/transaction, and refresh() is
// exposed for the screen's onAppear). combine(albumWithSongs, _fetchState)
// -> recomputeUiState() with the exact same when-branches and Timber log
// line (Timber -> OTGlobalLog). YouTube.album -> OTYouTube.album
// (OTAlbumPage); database insert(albumPage)/update(album, albumPage,
// artists) take the legacy AlbumPage model, so the OTAlbumPage is bridged
// to AlbumPage/AlbumItem/SongItem field-for-field, and playlistId (which
// the legacy AlbumItem cannot carry) is written back onto the entity,
// matching DatabaseDao.insert(albumPage) on Android.

enum OTAlbumUiState: Equatable {
    case loading // AlbumUiState.Loading
    case content // AlbumUiState.Content
    case empty // AlbumUiState.Empty
    case error(isNotFound: Bool) // AlbumUiState.Error(isNotFound)
}

@MainActor
final class OTAlbumViewModel: ObservableObject {
    // private sealed interface FetchState { Pending / Success / Failed }
    private enum FetchState {
        case pending
        case success
        case failed(isNotFound: Bool)

        var description: String {
            switch self {
            case .pending: return "Pending"
            case .success: return "Success"
            case .failed(let isNotFound): return "Failed(isNotFound=\(isNotFound))"
            }
        }
    }

    let albumId: String
    @Published private(set) var playlistId: String = ""
    @Published private(set) var albumWithSongs: OTAlbumWithSongs? = nil
    @Published var otherVersions: [OTPageAlbumItem] = []

    private var fetchState: FetchState = .pending // _fetchState
    @Published private(set) var uiState: OTAlbumUiState = .loading

    private let database: OTDatabaseDao

    init(database: OTDatabaseDao, albumId: String) {
        self.database = database
        self.albumId = albumId
        albumWithSongs = database.albumWithSongs(albumId: albumId)
        recomputeUiState()
        // Timber.d("AlbumViewModel: init for albumId=$albumId")
        OTGlobalLog.append(level: OTAndroidLogLevel.debug, tag: nil,
                           message: "AlbumViewModel: init for albumId=\(albumId)")
        retry()
    }

    /// Re-read the Room-Flow equivalent snapshot (albumWithSongs).
    func refresh() {
        albumWithSongs = database.albumWithSongs(albumId: albumId)
        recomputeUiState()
    }

    // combine(albumWithSongs, _fetchState) { data, fetch -> ... }
    private func recomputeUiState() {
        let data = albumWithSongs
        let fetch = fetchState
        let songsCount = data?.songs.count ?? -1
        let albumExists = data != nil
        let hasSongs = !(data?.songs.isEmpty ?? true)
        let result: OTAlbumUiState
        if hasSongs {
            result = .content
        } else if case .pending = fetch {
            result = .loading
        } else if case .success = fetch {
            result = hasSongs ? .content : .empty
        } else if case .failed(let isNotFound) = fetch {
            result = hasSongs ? .content : .error(isNotFound: isNotFound)
        } else {
            result = .loading
        }
        OTGlobalLog.append(
            level: OTAndroidLogLevel.debug, tag: nil,
            message: "AlbumViewModel: uiState update | albumId=\(albumId) | "
                + "albumExists=\(albumExists) | songsCount=\(songsCount) | "
                + "fetch=\(fetch.description) | => result=\(result)")
        uiState = result
    }

    func retry() {
        // viewModelScope.launch { ... }
        Task { [weak self] in
            guard let self else { return }
            OTGlobalLog.append(level: OTAndroidLogLevel.debug, tag: nil,
                               message: "AlbumViewModel: retry() called for albumId=\(albumId)")
            fetchState = .pending
            recomputeUiState()
            let album = database.album(id: albumId) // database.album(albumId).first()
            OTGlobalLog.append(
                level: OTAndroidLogLevel.debug, tag: nil,
                message: "AlbumViewModel: local album exists=\(album != nil) for albumId=\(albumId)")

            switch await OTYouTube.album(browseId: albumId) {
            case .success(let albumPage):
                OTGlobalLog.append(
                    level: OTAndroidLogLevel.debug, tag: nil,
                    message: "AlbumViewModel: YouTube fetch SUCCESS for albumId=\(albumId) | "
                        + "title='\(albumPage.album.title)' | "
                        + "songsFetched=\(albumPage.songs.count) | "
                        + "otherVersions=\(albumPage.otherVersions.count)")
                playlistId = albumPage.album.playlistId
                otherVersions = albumPage.otherVersions

                let legacyPage = Self.legacyAlbumPage(albumPage)
                await database.withTransaction { dao in
                    if album == nil {
                        OTGlobalLog.append(
                            level: OTAndroidLogLevel.debug, tag: nil,
                            message: "AlbumViewModel: inserting NEW album into DB: \(albumId)")
                        dao.insert(albumPage: legacyPage)
                    } else {
                        OTGlobalLog.append(
                            level: OTAndroidLogLevel.debug, tag: nil,
                            message: "AlbumViewModel: UPDATING existing album in DB: \(albumId)")
                        dao.update(album: album!.album, albumPage: legacyPage,
                                   artists: album!.artists)
                    }
                    // AlbumEntity.playlistId = albumPage.album.playlistId
                    // (DatabaseDao.insert/update; legacy AlbumItem has no
                    // playlistId field, so it is restored here).
                    if let entity = dao.album(id: albumId)?.album {
                        entity.playlistId = albumPage.album.playlistId
                        dao.save()
                    }
                }

                let dbAlbumAfter = database.albumWithSongs(albumId: albumId)
                OTGlobalLog.append(
                    level: OTAndroidLogLevel.debug, tag: nil,
                    message: "AlbumViewModel: DB after transaction | albumId=\(albumId) | "
                        + "songsInDB=\(dbAlbumAfter.map { String($0.songs.count) } ?? "null")")
                albumWithSongs = dbAlbumAfter
                fetchState = .success
                recomputeUiState()
            case .failure(let error):
                // Timber.e(error, "AlbumViewModel: YouTube fetch FAILED ...")
                OTGlobalLog.append(
                    level: OTAndroidLogLevel.error, tag: nil,
                    message: "AlbumViewModel: YouTube fetch FAILED for albumId=\(albumId) | "
                        + "message=\(otVM1ErrorMessage(error))\n\(error)")
                otVM1ReportException(error)
                let isNotFound = otVM1ErrorMessage(error).contains("NOT_FOUND")
                if isNotFound {
                    database.query { dao in
                        if let entity = album?.album { dao.delete(entity) }
                    }
                    albumWithSongs = database.albumWithSongs(albumId: albumId)
                }
                fetchState = .failed(isNotFound: isNotFound)
                recomputeUiState()
            }
        }
    }

    /// OTAlbumPage (innertube pages replica) -> AlbumPage (legacy model
    /// OTDatabaseDao.insert/update(albumPage:) were written against).
    private static func legacyAlbumPage(_ page: OTAlbumPage) -> AlbumPage {
        AlbumPage(
            album: AlbumItem(
                id: page.album.browseId,
                title: page.album.title,
                artists: (page.album.artists ?? []).map {
                    ArtistRef(id: $0.id, name: $0.name)
                },
                year: page.album.year,
                thumbnailURL: URL(string: page.album.thumbnail),
                explicit: page.album.explicit),
            songs: page.songs.map { song in
                SongItem(
                    id: song.id,
                    title: song.title,
                    artists: song.artists.map { ArtistRef(id: $0.id, name: $0.name) },
                    album: song.album.map { ArtistRef(id: $0.id, name: $0.name) },
                    duration: song.duration,
                    thumbnailURL: URL(string: song.thumbnail),
                    explicit: song.explicit)
            },
            description: nil)
    }
}

// MARK: - viewmodels/ArtistAlbumsViewModel.kt (31 lines)
// SavedStateHandle["artistId"] -> init parameter. Room Flows
// database.artist(artistId) / artistAlbumsPreview(artistId)
// .stateIn(Lazily, ...) -> @Published snapshots read on init and on
// refresh() (SwiftData has no Flow; same query, same defaults).

@MainActor
final class OTArtistAlbumsViewModel: ObservableObject {
    private let artistId: String
    @Published private(set) var artist: OTDBArtist? = nil
    @Published private(set) var albums: [OTDBAlbum] = []

    private let database: OTDatabaseDao

    init(database: OTDatabaseDao, artistId: String) {
        self.database = database
        self.artistId = artistId
        refresh()
    }

    func refresh() {
        artist = database.artist(id: artistId)
        albums = database.artistAlbumsPreview(artistId: artistId)
    }
}

// MARK: - viewmodels/ArtistItemsViewModel.kt (91 lines)
// SavedStateHandle browseId/params -> init parameters. Context/DataStore
// get(HideExplicitKey/HideVideoKey, false) -> OTPreferenceKeys (same key
// names/defaults). YouTube.artistItems(BrowseEndpoint) ->
// OTYouTube.artistItems(endpoint: OTPageBrowseEndpoint);
// artistItemsContinuation(continuation) likewise. ItemsPage is kept as
// OTItemsPageState because the existing OTItemsPage is typed to the
// legacy YTItem, while the network layer returns OTPageItem (which also
// carries the endpoint/musicVideoType filterVideo needs).

struct OTItemsPageState {
    var items: [OTPageItem]
    var continuation: String?
}

@MainActor
final class OTArtistItemsViewModel: ObservableObject {
    private let browseId: String
    private let params: String?

    @Published private(set) var title: String = ""
    @Published private(set) var itemsPage: OTItemsPageState? = nil

    init(browseId: String, params: String? = nil) {
        self.browseId = browseId
        self.params = params
        // init { viewModelScope.launch { YouTube.artistItems(...) } }
        Task { [weak self] in
            guard let self else { return }
            switch await OTYouTube.artistItems(
                endpoint: OTPageBrowseEndpoint(browseId: browseId, params: params,
                                               pageType: nil)) {
            case .success(let artistItemsPage):
                title = artistItemsPage.title
                itemsPage = OTItemsPageState(
                    items: otVM1DistinctById(artistItemsPage.items)
                        .filterExplicit(enabled: OTPreferenceKeys.HideExplicitKey.get(false))
                        .filterVideo(enabled: OTPreferenceKeys.HideVideoKey.get(false)),
                    continuation: artistItemsPage.continuation)
            case .failure(let error):
                otVM1ReportException(error)
            }
        }
    }

    func loadMore() {
        // viewModelScope.launch { val oldItemsPage = itemsPage.value ?: return@launch ... }
        Task { [weak self] in
            guard let self, let oldItemsPage = itemsPage,
                  let continuation = oldItemsPage.continuation else { return }
            switch await OTYouTube.artistItemsContinuation(continuation: continuation) {
            case .success(let artistItemsContinuationPage):
                // itemsPage.update { ItemsPage(...) }
                itemsPage = OTItemsPageState(
                    items: otVM1DistinctById(oldItemsPage.items
                                             + artistItemsContinuationPage.items)
                        .filterExplicit(enabled: OTPreferenceKeys.HideExplicitKey.get(false))
                        .filterVideo(enabled: OTPreferenceKeys.HideVideoKey.get(false)),
                    continuation: artistItemsContinuationPage.continuation)
            case .failure(let error):
                otVM1ReportException(error)
            }
        }
    }
}

// MARK: - viewmodels/ArtistViewModel.kt (95 lines)
// SavedStateHandle["artistId"] -> init parameter. Compose
// mutableStateOf<ArtistPage?> -> @Published OTArtistPage?. DataStore
// HideExplicitKey flow (map/distinctUntilChanged/flatMapLatest/collect)
// -> UserDefaults.didChangeNotification + last-value distinct check,
// re-running the same queries/fetch on change. Room Flows
// artist/artistSongsByCreateDateAsc/artistAlbumsPreview -> OTDatabaseDao
// snapshots (refreshLibrary()). YouTube.artist -> OTYouTube.artist;
// section.copy(items = items.filterExplicit(hideExplicit)) likewise.

@MainActor
final class OTArtistViewModel: ObservableObject {
    let artistId: String
    @Published private(set) var artistPage: OTArtistPage? = nil
    @Published private(set) var libraryArtist: OTDBArtist? = nil
    @Published private(set) var librarySongs: [OTDBSong] = []
    @Published private(set) var libraryAlbums: [OTDBAlbum] = []

    private let database: OTDatabaseDao
    private var lastHideExplicit: Bool
    private var prefObserver: NSObjectProtocol?

    init(database: OTDatabaseDao, artistId: String) {
        self.database = database
        self.artistId = artistId
        self.lastHideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
        refreshLibrary()
        // Load artist page and reload when hide explicit setting changes:
        // dataStore.data.map { it[HideExplicitKey] ?: false }
        //     .distinctUntilChanged().collect { fetchArtistsFromYTM() }
        // The flow emits the current value immediately, hence the
        // initial fetchArtistsFromYTM() below.
        prefObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
                guard hideExplicit != lastHideExplicit else { return }
                lastHideExplicit = hideExplicit
                refreshLibrary()
                fetchArtistsFromYTM()
            }
        }
        fetchArtistsFromYTM()
    }

    deinit {
        if let prefObserver {
            NotificationCenter.default.removeObserver(prefObserver)
        }
    }

    /// database.artist / artistSongsByCreateDateAsc / artistAlbumsPreview
    /// with the HideExplicitKey filter applied (flatMapLatest branches).
    func refreshLibrary() {
        let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
        libraryArtist = database.artist(id: artistId)
        // database.artistSongsByCreateDateAsc(artistId).map { it.filterExplicit(hideExplicit) } // show all
        librarySongs = database.artistSongsByCreateDateAsc(artistId: artistId)
            .filterExplicit(enabled: hideExplicit)
        libraryAlbums = database.artistAlbumsPreview(artistId: artistId)
            .filterExplicitAlbums(enabled: hideExplicit)
    }

    func fetchArtistsFromYTM() {
        // viewModelScope.launch { ... }
        Task { [weak self] in
            guard let self else { return }
            let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
            switch await OTYouTube.artist(browseId: artistId) {
            case .success(let page):
                let filteredSections = page.sections.map { section in
                    var copy = section
                    copy.items = section.items.filterExplicit(enabled: hideExplicit)
                    return copy
                }
                var filteredPage = page
                filteredPage.sections = filteredSections
                artistPage = filteredPage
            case .failure(let error):
                otVM1ReportException(error)
            }
        }
    }
}

// MARK: - viewmodels/AutoPlaylistViewModel.kt (131 lines)
// SavedStateHandle["playlist"] ("liked" / "downloaded") -> init
// parameter. DataStore flow (sort type/descending/hideExplicit/hideVideo,
// distinctUntilChanged, flatMapLatest) -> UserDefaults change observation
// with the same tuple-distinct check, recomputing likedSongs from
// OTDatabaseDao snapshots. DownloadUtil.downloads StateFlow ->
// OTDownloadUtil.downloadsSubject (Download.STATE_COMPLETED ->
// OTDownloadState.completed, updateTimeMs kept). SyncUtils ->
// OTUtilSyncManager (AppPort/Utils.swift SyncUtils.kt port); when not
// injected one is created over the same database, as Hilt would supply
// the singleton. extensions reversed(descending) / toEnum /
// filterExplicit keep their exact semantics.

@MainActor
final class OTAutoPlaylistViewModel: ObservableObject {
    let playlist: String

    @Published private(set) var isRefreshing: Bool = false // _isRefreshing
    @Published private(set) var likedSongs: [OTDBSong] = []

    private let database: OTDatabaseDao
    private let downloadUtil: OTDownloadUtil?
    private let syncUtils: OTUtilSyncManager

    private var lastPrefs: (sortType: OTAutoPlaylistSongSortType, descending: Bool,
                            hideExplicit: Bool, hideVideo: Bool)?
    private var prefObserver: NSObjectProtocol?
    private var downloadsCancellable: AnyCancellable?

    init(database: OTDatabaseDao,
         downloadUtil: OTDownloadUtil? = nil,
         syncUtils: OTUtilSyncManager? = nil,
         playlist: String) {
        self.database = database
        self.downloadUtil = downloadUtil
        self.syncUtils = syncUtils ?? OTUtilSyncManager(database: database)
        self.playlist = playlist
        refreshLikedSongs()
        // context.dataStore.data.map { Triple(...) }.distinctUntilChanged()
        prefObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshLikedSongsIfPrefsChanged()
            }
        }
        // combine(database.allSongs(), downloadUtil.downloads) for the
        // "downloaded" branch: recompute whenever downloads change.
        downloadsCancellable = downloadUtil?.downloadsSubject
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, playlist == "downloaded" else { return }
                    refreshLikedSongs()
                }
            }
    }

    deinit {
        if let prefObserver {
            NotificationCenter.default.removeObserver(prefObserver)
        }
    }

    // private fun AutoPlaylistSongSortType.toSongSortType(): SongSortType
    private func toSongSortType(
        _ sortType: OTAutoPlaylistSongSortType
    ) -> OTDBSongSortType {
        switch sortType {
        case .createDate: return .createDate
        case .name: return .name
        case .artist: return .artist
        case .playTime: return .playTime
        }
    }

    private func currentPrefs() -> (sortType: OTAutoPlaylistSongSortType,
                                    descending: Bool,
                                    hideExplicit: Bool, hideVideo: Bool) {
        // Triple(it[AutoPlaylistSongSortTypeKey].toEnum(CREATE_DATE) to
        //        (it[AutoPlaylistSongSortDescendingKey] ?: true),
        //        it[HideExplicitKey] ?: false, it[HideVideoKey] ?: false)
        (sortType: OTPreferenceKeys.AutoPlaylistSongSortTypeKey.get("")
            .toEnum(OTAutoPlaylistSongSortType.createDate),
         descending: OTPreferenceKeys.AutoPlaylistSongSortDescendingKey.get(true),
         hideExplicit: OTPreferenceKeys.HideExplicitKey.get(false),
         hideVideo: OTPreferenceKeys.HideVideoKey.get(false))
    }

    private func refreshLikedSongsIfPrefsChanged() {
        let prefs = currentPrefs()
        if let lastPrefs,
           lastPrefs.sortType == prefs.sortType,
           lastPrefs.descending == prefs.descending,
           lastPrefs.hideExplicit == prefs.hideExplicit,
           lastPrefs.hideVideo == prefs.hideVideo {
            return // distinctUntilChanged
        }
        refreshLikedSongs()
    }

    /// The flatMapLatest body: recompute likedSongs for the current
    /// playlist/preferences/downloads (Room/download Flows are snapshots
    /// on iOS, so this is also the screen's onAppear refresh).
    func refreshLikedSongs() {
        let prefs = currentPrefs()
        lastPrefs = prefs
        let songSortType = toSongSortType(prefs.sortType)
        switch playlist {
        case "liked":
            likedSongs = database.likedSongs(sortType: songSortType,
                                             descending: prefs.descending,
                                             filterVideo: prefs.hideVideo)
                .filterExplicit(enabled: prefs.hideExplicit)
        case "downloaded":
            let downloads = downloadUtil?.downloads ?? [:]
            let filteredSongs = database.allSongs().filter {
                downloads[$0.id]?.state == .completed // Download.STATE_COMPLETED
            }
            let sorted: [OTDBSong]
            switch songSortType {
            case .createDate:
                sorted = filteredSongs.sorted {
                    (downloads[$0.id]?.updateTimeMs ?? 0)
                        < (downloads[$1.id]?.updateTimeMs ?? 0)
                }
            case .name:
                sorted = filteredSongs.sorted { $0.song.title < $1.song.title }
            case .artist:
                sorted = filteredSongs.sorted { song, other in
                    song.artists.map(\.name).joined(separator: "")
                        < other.artists.map(\.name).joined(separator: "")
                }
            case .playTime:
                sorted = filteredSongs.sorted {
                    $0.song.totalPlayTime < $1.song.totalPlayTime
                }
            }
            // .reversed(descending).filterExplicit(hideExplicit)
            likedSongs = (prefs.descending ? Array(sorted.reversed()) : sorted)
                .filterExplicit(enabled: prefs.hideExplicit)
        default:
            likedSongs = [] // MutableStateFlow(emptyList())
        }
    }

    func refresh() {
        if isRefreshing { return }
        // viewModelScope.launch(Dispatchers.IO) { ... }
        Task { [weak self] in
            guard let self else { return }
            isRefreshing = true
            // try { when (playlist) { "liked" -> syncUtils.syncLikedSongs()
            //                         else -> Void } }
            // catch (e: Exception) { reportException(e) }
            // finally { _isRefreshing.value = false }
            // OTUtilSyncManager.syncLikedSongs() reports its own failures
            // internally (same guards/log lines as SyncUtils.kt).
            if playlist == "liked" {
                await syncUtils.syncLikedSongs()
            }
            isRefreshing = false
            // The Room Flow would re-emit after the sync writes; the
            // snapshot equivalent is an explicit recompute.
            refreshLikedSongs()
        }
    }

    func syncLikedSongs() {
        refresh()
    }
}

// MARK: - viewmodels/BackupRestoreViewModel.kt (930 lines)
// Adaptations (captioned at each site): Android Context/Uri/Toast ->
// security-scoped file URLs from the Files picker + @Published
// toastMessage; DataStore -> UserDefaults via OTPreferenceKeys names;
// Room database file (song.db + -wal/-shm/-journal) and
// exoplayer_internal.db -> a JSON snapshot of every SwiftData entity
// stored under the same "song.db" zip entry name (SwiftData's store
// cannot be safely copied/replaced while the container is open, and iOS
// apps cannot exitProcess/restart like the Android restore does);
// settings.xml keeps the exact Android XML format both ways; the zip
// container itself is written/read by the small stored-entry ZIP
// writer + ZIP reader below (Foundation has no ZIP API), and the reader
// also inflates DEFLATED entries, so Android-created backups can be
// opened (their SQLite song.db entry is detected and reported, since a
// Room database cannot be imported into SwiftData). OkHttp multipart ->
// URLSession upload task with the same Filebin endpoint/timeouts.

struct OTBackupRestoreProgressUi: Equatable {
    var title: String
    var step: String
    var percent: Int
    var indeterminate: Bool
}

// Clave para DataStore: booleanPreferencesKey("cloud_backup_enabled")
private let OTVM1CloudBackupEnabledKey = OTBoolPref("cloud_backup_enabled")

/// internal fun readCsvRecords(reader: Reader): Sequence<List<String>>
/// Same state machine (quoted fields, "" escapes, \n / \r\n / \r record
/// separators, blank records skipped); Reader -> String, Sequence -> Array.
func OTReadCsvRecords(_ content: String) -> [[String]] {
    let chars = Array(content)
    var index = 0
    var pushback: Character? = nil

    func read() -> Character? {
        if let pushed = pushback {
            pushback = nil
            return pushed
        }
        guard index < chars.count else { return nil }
        defer { index += 1 }
        return chars[index]
    }
    func unread(_ ch: Character) { pushback = ch } // PushbackReader(1)

    var records: [[String]] = []
    var record: [String] = []
    var field = ""
    var inQuotes = false

    func endField() {
        record.append(field)
        field = ""
    }
    func endRecord() {
        endField()
        let anyContent = record.contains {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if anyContent {
            records.append(record)
        }
        record = []
    }

    while true {
        guard let ch = read() else {
            if !field.isEmpty || !record.isEmpty {
                endRecord()
            }
            break
        }
        switch ch {
        case "\"":
            if inQuotes {
                let next = read()
                if next == "\"" {
                    field.append("\"")
                } else {
                    inQuotes = false
                    if let next { unread(next) }
                }
            } else {
                if field.isEmpty {
                    inQuotes = true
                } else {
                    field.append("\"")
                }
            }
        case ",":
            if inQuotes {
                field.append(",")
            } else {
                endField()
            }
        case "\n":
            if inQuotes {
                field.append("\n")
            } else {
                endRecord()
            }
        case "\r":
            if inQuotes {
                field.append("\r")
            } else {
                let next = read()
                if let next, next != "\n" { unread(next) }
                endRecord()
            }
        default:
            field.append(ch)
        }
    }
    return records
}

// MARK: BackupRestore zip container (java.util.zip equivalent)
// ZipOutputStream with STORED entries (Android defaults to DEFLATED;
// stored keeps this dependency-free and Android reads it identically).
// The reader parses the central directory and extracts STORED or
// DEFLATED entries via the pure-Swift inflate below. ZIP64 (>4 GB
// entries) is not supported and is reported as an error.

private struct OTVM1IllegalStateError: LocalizedError {
    var message: String
    var errorDescription: String? { message }
}

private enum OTVM1CRC32 {
    private static let table: [UInt32] = (0..<256).map { i in
        var crc = UInt32(i)
        for _ in 0..<8 {
            crc = (crc & 1) != 0 ? 0xEDB88320 ^ (crc >> 1) : crc >> 1
        }
        return crc
    }
    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }
    static func update(_ crc: UInt32, _ data: Data) -> UInt32 {
        var value = crc ^ 0xFFFFFFFF
        for byte in data {
            value = table[Int((value ^ UInt32(byte)) & 0xFF)] ^ (value >> 8)
        }
        return value ^ 0xFFFFFFFF
    }
}

private func otVM1AppendLE16(_ value: UInt16, to data: inout Data) {
    data.append(UInt8(value & 0xFF))
    data.append(UInt8((value >> 8) & 0xFF))
}
private func otVM1AppendLE32(_ value: UInt32, to data: inout Data) {
    data.append(UInt8(value & 0xFF))
    data.append(UInt8((value >> 8) & 0xFF))
    data.append(UInt8((value >> 16) & 0xFF))
    data.append(UInt8((value >> 24) & 0xFF))
}
private func otVM1ReadLE16(_ bytes: [UInt8], _ offset: Int) -> Int {
    Int(bytes[offset]) | (Int(bytes[offset + 1]) << 8)
}
private func otVM1ReadLE32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
    UInt32(bytes[offset]) | (UInt32(bytes[offset + 1]) << 8)
        | (UInt32(bytes[offset + 2]) << 16) | (UInt32(bytes[offset + 3]) << 24)
}

/// ZipOutputStream equivalent (STORED entries, data descriptors for
/// streamed files so progress can be reported while copying, exactly
/// like the Android buffer loop).
private final class OTVM1ZipWriter {
    private struct CentralEntry {
        var name: String
        var crc: UInt32
        var size: UInt32
        var localHeaderOffset: UInt32
    }
    private let handle: FileHandle
    private var offset: UInt64 = 0
    private var entries: [CentralEntry] = []

    init(url: URL) throws {
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: 0)
    }

    private func write(_ data: Data) throws {
        try handle.write(contentsOf: data)
        offset += UInt64(data.count)
    }

    private func localHeader(name: String, flags: UInt16,
                             crc: UInt32, size: UInt32) -> Data {
        var header = Data()
        otVM1AppendLE32(0x04034B50, to: &header) // local file header
        otVM1AppendLE16(20, to: &header) // version needed
        otVM1AppendLE16(flags, to: &header)
        otVM1AppendLE16(0, to: &header) // method STORED
        otVM1AppendLE16(0, to: &header) // mod time
        otVM1AppendLE16(0x21, to: &header) // mod date (1980-01-01)
        otVM1AppendLE32(crc, to: &header)
        otVM1AppendLE32(size, to: &header) // compressed size
        otVM1AppendLE32(size, to: &header) // uncompressed size
        otVM1AppendLE16(UInt16(name.utf8.count), to: &header)
        otVM1AppendLE16(0, to: &header) // extra length
        header.append(Data(name.utf8))
        return header
    }

    /// putNextEntry(ZipEntry(name)); write(bytes); closeEntry()
    func addEntry(name: String, data: Data) throws {
        guard data.count <= Int(UInt32.max) else {
            throw OTVM1IllegalStateError(message: "Entry too large: \(name)")
        }
        let crc = OTVM1CRC32.checksum(data)
        let size = UInt32(data.count)
        entries.append(CentralEntry(name: name, crc: crc, size: size,
                                    localHeaderOffset: UInt32(offset)))
        try write(localHeader(name: name, flags: 0x0800, crc: crc, size: size))
        try write(data)
    }

    /// putNextEntry + FileInputStream copy loop with byte progress.
    func addFileEntry(name: String, fileURL: URL,
                      onProgress: (Double) -> Void) throws {
        let fileSize = (try? FileManager.default
            .attributesOfItem(atPath: fileURL.path)[.size] as? NSNumber)?
            .int64Value ?? 0
        guard fileSize <= Int64(UInt32.max) else {
            throw OTVM1IllegalStateError(message: "Entry too large: \(name)")
        }
        let localOffset = UInt32(offset)
        // Flag bit 3: crc/sizes follow in a data descriptor.
        try write(localHeader(name: name, flags: 0x0808, crc: 0, size: 0))
        let input = try FileHandle(forReadingFrom: fileURL)
        defer { try? input.close() }
        var crc: UInt32 = 0
        var copied: Int64 = 0
        while let chunk = try input.read(upToCount: 8192), !chunk.isEmpty {
            try write(chunk)
            crc = OTVM1CRC32.update(crc, chunk)
            copied += Int64(chunk.count)
            onProgress(fileSize > 0 ? Double(copied) / Double(fileSize) : 1)
        }
        var descriptor = Data()
        otVM1AppendLE32(0x08074B50, to: &descriptor)
        otVM1AppendLE32(crc, to: &descriptor)
        otVM1AppendLE32(UInt32(copied), to: &descriptor)
        otVM1AppendLE32(UInt32(copied), to: &descriptor)
        try write(descriptor)
        entries.append(CentralEntry(name: name, crc: crc,
                                    size: UInt32(copied),
                                    localHeaderOffset: localOffset))
    }

    /// ZipOutputStream.close(): central directory + end record.
    func finish() throws {
        let centralStart = offset
        for entry in entries {
            var central = Data()
            otVM1AppendLE32(0x02014B50, to: &central) // central directory
            otVM1AppendLE16(20, to: &central) // version made by
            otVM1AppendLE16(20, to: &central) // version needed
            otVM1AppendLE16(0x0800, to: &central) // UTF-8 names
            otVM1AppendLE16(0, to: &central) // STORED
            otVM1AppendLE16(0, to: &central)
            otVM1AppendLE16(0x21, to: &central)
            otVM1AppendLE32(entry.crc, to: &central)
            otVM1AppendLE32(entry.size, to: &central)
            otVM1AppendLE32(entry.size, to: &central)
            otVM1AppendLE16(UInt16(entry.name.utf8.count), to: &central)
            otVM1AppendLE16(0, to: &central) // extra
            otVM1AppendLE16(0, to: &central) // comment
            otVM1AppendLE16(0, to: &central) // disk number
            otVM1AppendLE16(0, to: &central) // internal attrs
            otVM1AppendLE32(0, to: &central) // external attrs
            otVM1AppendLE32(entry.localHeaderOffset, to: &central)
            central.append(Data(entry.name.utf8))
            try write(central)
        }
        var end = Data()
        otVM1AppendLE32(0x06054B50, to: &end) // end of central directory
        otVM1AppendLE16(0, to: &end)
        otVM1AppendLE16(0, to: &end)
        otVM1AppendLE16(UInt16(entries.count), to: &end)
        otVM1AppendLE16(UInt16(entries.count), to: &end)
        otVM1AppendLE32(UInt32(offset - centralStart), to: &end)
        otVM1AppendLE32(UInt32(centralStart), to: &end)
        otVM1AppendLE16(0, to: &end) // comment length
        try write(end)
        try handle.close()
    }
}

private struct OTVM1ZipEntry {
    var name: String
    var method: Int
    var crc: UInt32
    var compressedSize: Int
    var uncompressedSize: Int
    var localHeaderOffset: Int
}

/// ZipInputStream equivalent over the central directory (Android opens
/// the stream twice: once to list/verify, once to extract; the same
/// entry order is preserved here).
private enum OTVM1ZipReader {
    static func entries(in data: Data) throws -> [OTVM1ZipEntry] {
        let bytes = [UInt8](data)
        guard bytes.count >= 22 else {
            throw OTVM1IllegalStateError(message: "Backup missing database")
        }
        // Find end-of-central-directory record (scan from the end).
        var eocd: Int? = nil
        let scanStart = max(0, bytes.count - 22 - 65_535)
        var i = bytes.count - 22
        while i >= scanStart {
            if otVM1ReadLE32(bytes, i) == 0x06054B50 { eocd = i; break }
            i -= 1
        }
        guard let eocd else {
            throw OTVM1IllegalStateError(message: "Backup missing database")
        }
        let count = otVM1ReadLE16(bytes, eocd + 10)
        var pos = Int(otVM1ReadLE32(bytes, eocd + 16))
        var result: [OTVM1ZipEntry] = []
        for _ in 0..<count {
            guard pos + 46 <= bytes.count,
                  otVM1ReadLE32(bytes, pos) == 0x02014B50 else { break }
            let method = otVM1ReadLE16(bytes, pos + 10)
            let crc = otVM1ReadLE32(bytes, pos + 16)
            let compressed = otVM1ReadLE32(bytes, pos + 20)
            let uncompressed = otVM1ReadLE32(bytes, pos + 24)
            let nameLength = otVM1ReadLE16(bytes, pos + 28)
            let extraLength = otVM1ReadLE16(bytes, pos + 30)
            let commentLength = otVM1ReadLE16(bytes, pos + 32)
            let localOffset = otVM1ReadLE32(bytes, pos + 42)
            guard compressed != 0xFFFFFFFF, uncompressed != 0xFFFFFFFF,
                  localOffset != 0xFFFFFFFF else {
                throw OTVM1IllegalStateError(
                    message: "ZIP64 backups are not supported on iOS")
            }
            let nameStart = pos + 46
            let name = String(decoding: bytes[nameStart..<(nameStart + nameLength)],
                              as: UTF8.self)
            result.append(OTVM1ZipEntry(
                name: name, method: method, crc: crc,
                compressedSize: Int(compressed),
                uncompressedSize: Int(uncompressed),
                localHeaderOffset: Int(localOffset)))
            pos = nameStart + nameLength + extraLength + commentLength
        }
        return result
    }

    static func extract(_ entry: OTVM1ZipEntry, from data: Data) throws -> Data {
        let bytes = [UInt8](data)
        let pos = entry.localHeaderOffset
        guard pos + 30 <= bytes.count,
              otVM1ReadLE32(bytes, pos) == 0x04034B50 else {
            throw OTVM1IllegalStateError(message: "Corrupt backup entry: \(entry.name)")
        }
        let nameLength = otVM1ReadLE16(bytes, pos + 26)
        let extraLength = otVM1ReadLE16(bytes, pos + 28)
        let start = pos + 30 + nameLength + extraLength
        let end = start + entry.compressedSize
        guard end <= bytes.count else {
            throw OTVM1IllegalStateError(message: "Corrupt backup entry: \(entry.name)")
        }
        let compressed = Array(bytes[start..<end])
        let output: [UInt8]
        switch entry.method {
        case 0: // STORED
            output = compressed
        case 8: // DEFLATED
            guard let inflated = OTVM1Inflate.inflate(
                    compressed, expectedSize: entry.uncompressedSize) else {
                throw OTVM1IllegalStateError(
                    message: "Corrupt backup entry: \(entry.name)")
            }
            output = inflated
        default:
            throw OTVM1IllegalStateError(
                message: "Unsupported zip compression method \(entry.method) for \(entry.name)")
        }
        let result = Data(output)
        // ZipInputStream verifies the CRC when the entry is fully read.
        guard OTVM1CRC32.checksum(result) == entry.crc else {
            throw OTVM1IllegalStateError(message: "CRC mismatch for entry \(entry.name)")
        }
        return result
    }
}

/// RFC 1951 inflate (java.util.zip Inflater equivalent), needed to read
/// DEFLATED entries from Android-created backups without a compression
/// framework. Stored / fixed-Huffman / dynamic-Huffman blocks.
private enum OTVM1Inflate {
    private struct BitReader {
        let data: [UInt8]
        var pos = 0
        var bit = 0
        mutating func bits(_ count: Int) -> Int? {
            var value = 0
            for i in 0..<count {
                guard pos < data.count else { return nil }
                value |= Int((data[pos] >> UInt8(bit)) & 1) << i
                bit += 1
                if bit == 8 { bit = 0; pos += 1 }
            }
            return value
        }
        mutating func alignToByte() {
            if bit != 0 { bit = 0; pos += 1 }
        }
    }

    private struct Huffman {
        var counts: [Int] // per code length 1...15
        var symbols: [Int]
        init(lengths: [Int]) {
            counts = [Int](repeating: 0, count: 16)
            for length in lengths { counts[length] += 1 }
            counts[0] = 0
            var offsets = [Int](repeating: 0, count: 16)
            for i in 1..<16 { offsets[i] = offsets[i - 1] + counts[i - 1] }
            symbols = [Int](repeating: 0,
                            count: lengths.filter { $0 != 0 }.count)
            for (symbol, length) in lengths.enumerated() where length != 0 {
                symbols[offsets[length]] = symbol
                offsets[length] += 1
            }
        }
        func decode(_ reader: inout BitReader) -> Int? {
            var code = 0
            var first = 0
            var index = 0
            for length in 1...15 {
                guard let bit = reader.bits(1) else { return nil }
                code |= bit
                let count = counts[length]
                if code - first < count {
                    return symbols[index + (code - first)]
                }
                index += count
                first = (first + count) << 1
                code <<= 1
            }
            return nil
        }
    }

    private static let lengthBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15,
        17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195,
        227, 258]
    private static let lengthExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1,
        2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    private static let distBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49,
        65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097,
        6145, 8193, 12289, 16385, 24577]
    private static let distExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5,
        5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
    private static let codeLengthOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5,
        11, 4, 12, 3, 13, 2, 14, 1, 15]

    static func inflate(_ data: [UInt8], expectedSize: Int) -> [UInt8]? {
        var reader = BitReader(data: data)
        var output: [UInt8] = []
        output.reserveCapacity(min(expectedSize, 1 << 24))
        while true {
            guard let bfinal = reader.bits(1), let btype = reader.bits(2)
            else { return nil }
            switch btype {
            case 0: // stored
                reader.alignToByte()
                guard reader.pos + 4 <= data.count else { return nil }
                let length = otVM1ReadLE16(data, reader.pos)
                reader.pos += 4 // LEN + NLEN
                guard reader.pos + length <= data.count else { return nil }
                output.append(contentsOf: data[reader.pos..<(reader.pos + length)])
                reader.pos += length
            case 1, 2: // fixed / dynamic Huffman
                let litLengths: [Int]
                let distLengths: [Int]
                if btype == 1 {
                    litLengths = [Int](repeating: 8, count: 144)
                        + [Int](repeating: 9, count: 112)
                        + [Int](repeating: 7, count: 24)
                        + [Int](repeating: 8, count: 8)
                    distLengths = [Int](repeating: 5, count: 32)
                } else {
                    guard let hlitBits = reader.bits(5),
                          let hdistBits = reader.bits(5),
                          let hclenBits = reader.bits(4) else { return nil }
                    let hlit = hlitBits + 257
                    let hdist = hdistBits + 1
                    let hclen = hclenBits + 4
                    var codeLengths = [Int](repeating: 0, count: 19)
                    for i in 0..<hclen {
                        guard let value = reader.bits(3) else { return nil }
                        codeLengths[codeLengthOrder[i]] = value
                    }
                    let codeHuffman = Huffman(lengths: codeLengths)
                    var lengths: [Int] = []
                    while lengths.count < hlit + hdist {
                        guard let symbol = codeHuffman.decode(&reader)
                        else { return nil }
                        switch symbol {
                        case 0..<16:
                            lengths.append(symbol)
                        case 16:
                            guard let previous = lengths.last,
                                  let extra = reader.bits(2) else { return nil }
                            lengths.append(contentsOf:
                                [Int](repeating: previous, count: 3 + extra))
                        case 17:
                            guard let extra = reader.bits(3) else { return nil }
                            lengths.append(contentsOf:
                                [Int](repeating: 0, count: 3 + extra))
                        case 18:
                            guard let extra = reader.bits(7) else { return nil }
                            lengths.append(contentsOf:
                                [Int](repeating: 0, count: 11 + extra))
                        default:
                            return nil
                        }
                    }
                    guard lengths.count >= hlit + hdist else { return nil }
                    litLengths = Array(lengths[..<hlit])
                    distLengths = Array(lengths[hlit..<(hlit + hdist)])
                }
                let litHuffman = Huffman(lengths: litLengths)
                let distHuffman = Huffman(lengths: distLengths)
                while true {
                    guard let symbol = litHuffman.decode(&reader) else { return nil }
                    if symbol < 256 {
                        output.append(UInt8(symbol))
                    } else if symbol == 256 {
                        break
                    } else {
                        let lengthIndex = symbol - 257
                        guard lengthIndex < lengthBase.count,
                              let lengthExtraBits = reader.bits(lengthExtra[lengthIndex]),
                              let distSymbol = distHuffman.decode(&reader),
                              distSymbol < distBase.count,
                              let distExtraBits = reader.bits(distExtra[distSymbol])
                        else { return nil }
                        let length = lengthBase[lengthIndex] + lengthExtraBits
                        let distance = distBase[distSymbol] + distExtraBits
                        guard distance <= output.count else { return nil }
                        var start = output.count - distance
                        for _ in 0..<length {
                            output.append(output[start])
                            start += 1
                        }
                    }
                    if output.count > expectedSize { return nil }
                }
            default:
                return nil
            }
            if output.count > expectedSize { return nil }
            if bfinal == 1 { break }
        }
        return output.count == expectedSize ? output : nil
    }
}

// MARK: BackupRestore database snapshot (song.db entry)
// Android copies the Room SQLite files (song.db, -wal, -shm, -journal,
// exoplayer_internal.db*). SwiftData's store cannot be copied/replaced
// under the open container, so the iOS backup stores a JSON snapshot of
// every entity (OTMusicDatabase.entityNames) under the same "song.db"
// entry name; restore replaces the store contents from the snapshot.
// Dates are epoch seconds (Converters.kt LocalDateTime <-> millis UTC
// equivalent precision is kept to the second, as in the entities).

private struct OTVM1DatabaseSnapshot: Codable {
    struct Song: Codable {
        var id: String; var title: String; var duration: Int
        var thumbnailUrl: String?; var albumId: String?; var albumName: String?
        var explicit: Bool; var year: Int?; var date: Double?
        var dateModified: Double?; var liked: Bool; var likedDate: Double?
        var totalPlayTime: Int64; var inLibrary: Double?
        var dateDownload: Double?; var isLocal: Bool; var localPath: String?
    }
    struct Artist: Codable {
        var id: String; var name: String; var thumbnailUrl: String?
        var channelId: String?; var lastUpdateTime: Double
        var bookmarkedAt: Double?; var isLocal: Bool
    }
    struct Album: Codable {
        var id: String; var playlistId: String?; var title: String
        var year: Int?; var thumbnailUrl: String?; var themeColor: Int?
        var songCount: Int; var duration: Int; var explicit: Bool
        var lastUpdateTime: Double; var bookmarkedAt: Double?
        var likedDate: Double?; var inLibrary: Double?; var isLocal: Bool
    }
    struct Playlist: Codable {
        var id: String; var name: String; var browseId: String?
        var createdAt: Double?; var lastUpdateTime: Double?
        var isEditable: Bool; var bookmarkedAt: Double?
        var remoteSongCount: Int?; var playEndpointParams: String?
        var thumbnailUrl: String?; var shuffleEndpointParams: String?
        var radioEndpointParams: String?; var customOrder: Int?
        var isLocal: Bool; var isAutoSync: Bool
    }
    struct SongArtistMap: Codable { var songId: String; var artistId: String; var position: Int }
    struct SongAlbumMap: Codable { var songId: String; var albumId: String; var index: Int }
    struct AlbumArtistMap: Codable { var albumId: String; var artistId: String; var order: Int }
    struct PlaylistSongMap: Codable {
        var rowId: Int; var playlistId: String; var songId: String
        var position: Int; var setVideoId: String?
    }
    struct RelatedSongMap: Codable { var rowId: Int64; var songId: String; var relatedSongId: String }
    struct Event: Codable { var rowId: Int64; var songId: String; var timestamp: Double; var playTime: Int64 }
    struct Format: Codable {
        var id: String; var itag: Int; var mimeType: String; var codecs: String
        var bitrate: Int; var sampleRate: Int?; var contentLength: Int64
        var loudnessDb: Double?; var perceptualLoudnessDb: Double?
        var playbackUrl: String?
    }
    struct Lyrics: Codable { var id: String; var lyrics: String }
    struct PlayCount: Codable { var song: String; var year: Int; var month: Int; var count: Int }
    struct SearchHistory: Codable { var rowId: Int64; var query: String }
    struct SetVideoId: Codable { var videoId: String; var setVideoId: String? }
    struct Tag: Codable { var id: String; var name: String; var color: String; var createdAt: Double }
    struct PlaylistTagMap: Codable { var playlistId: String; var tagId: String; var createdAt: Double }

    var songs: [Song] = []
    var artists: [Artist] = []
    var albums: [Album] = []
    var playlists: [Playlist] = []
    var songArtistMaps: [SongArtistMap] = []
    var songAlbumMaps: [SongAlbumMap] = []
    var albumArtistMaps: [AlbumArtistMap] = []
    var playlistSongMaps: [PlaylistSongMap] = []
    var relatedSongMaps: [RelatedSongMap] = []
    var events: [Event] = []
    var formats: [Format] = []
    var lyrics: [Lyrics] = []
    var playCounts: [PlayCount] = []
    var searchHistory: [SearchHistory] = []
    var setVideoIds: [SetVideoId] = []
    var tags: [Tag] = []
    var playlistTagMaps: [PlaylistTagMap] = []
}

private func otVM1Epoch(_ date: Date?) -> Double? {
    date?.timeIntervalSince1970
}
private func otVM1Date(_ epoch: Double?) -> Date? {
    epoch.map { Date(timeIntervalSince1970: $0) }
}

// MARK: BackupRestore settings.xml (writeSettingsToXml /
// restoreSettingsFromXml): exact Android element/attribute format
// <OpenTuneBackup><Settings><boolean name=".." value=".."/>...
// <string-set name=".."><item>..</item></string-set></Settings>...

private func otVM1XmlEscapeAttribute(_ value: String) -> String {
    value.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
        .replacingOccurrences(of: "\"", with: "&quot;")
        .replacingOccurrences(of: "'", with: "&apos;")
}

private final class OTVM1SettingsXMLParser: NSObject, XMLParserDelegate {
    var booleans: [String: Bool] = [:]
    var ints: [String: Int] = [:]
    var longs: [String: Int64] = [:]
    var floats: [String: Float] = [:]
    var strings: [String: String] = [:]
    var stringSets: [String: Set<String>] = [:]

    private var currentStringSetKey: String? = nil
    private var currentStringSetValues: Set<String> = []
    private var currentItemText: String? = nil

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String]) {
        if elementName == "item", currentStringSetKey != nil {
            currentItemText = "" // parser.nextText()
            return
        }
        guard let keyName = attributeDict["name"] else { return }
        switch elementName {
        case "boolean":
            if let value = attributeDict["value"] {
                // String.toBoolean(): only "true" (any case) is true
                booleans[keyName] = value.lowercased() == "true"
            }
        case "int":
            if let value = attributeDict["value"], let int = Int(value) {
                ints[keyName] = int
            }
        case "long":
            if let value = attributeDict["value"], let long = Int64(value) {
                longs[keyName] = long
            }
        case "float":
            if let value = attributeDict["value"], let float = Float(value) {
                floats[keyName] = float
            }
        case "string":
            if let value = attributeDict["value"] {
                strings[keyName] = value
            }
        case "string-set":
            currentStringSetKey = keyName
            currentStringSetValues = []
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if currentItemText != nil {
            currentItemText! += string
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "item", let text = currentItemText {
            currentStringSetValues.insert(text)
            currentItemText = nil
        } else if elementName == "string-set", let key = currentStringSetKey {
            stringSets[key] = currentStringSetValues
            currentStringSetKey = nil
            currentStringSetValues = []
        }
    }
}

// data class CloudUploadState (viewmodels/FilebinUploader.kt, used by
// BackupRestoreViewModel.cloudUploadState)
struct OTCloudUploadState: Equatable {
    var isEnabled: Bool = false
    var isUploading: Bool = false
    var lastUploadUrl: String? = nil
    var lastError: String? = nil
    var uploadProgress: Int = 0
}

@MainActor
final class OTBackupRestoreViewModel: ObservableObject {
    // companion object constants
    static let SETTINGS_FILENAME = "settings.preferences_pb"
    static let SETTINGS_XML_FILENAME = "settings.xml"
    private static let DEFAULT_BUFFER_SIZE = 8192
    // InternalDatabase.DB_NAME / MusicService.PERSISTENT_QUEUE_FILE
    static let DB_NAME = "song.db"
    static let PERSISTENT_QUEUE_FILE = "persistent_queue.data"

    let database: OTDatabaseDao

    @Published private(set) var backupRestoreProgress: OTBackupRestoreProgressUi? = nil
    @Published private(set) var cloudUploadState = OTCloudUploadState()
    /// Toast.makeText equivalent: the screen presents this message
    /// (Toast.LENGTH_SHORT/LONG -> toastIsLong) and clears it.
    @Published var toastMessage: String? = nil
    @Published private(set) var toastIsLong: Bool = false
    /// Android restore ends with startActivity(MainActivity) +
    /// exitProcess(0); iOS cannot restart itself, so the screen is told
    /// a restart is needed to pick up the restored state.
    @Published private(set) var needsRestartAfterRestore: Bool = false

    init(database: OTDatabaseDao) {
        self.database = database
    }

    private func emitProgress(title: String, step: String,
                              percent: Int, indeterminate: Bool) {
        backupRestoreProgress = OTBackupRestoreProgressUi(
            title: title, step: step,
            percent: min(max(percent, 0), 100),
            indeterminate: indeterminate)
    }

    private func showToast(_ message: String, long: Bool) {
        toastMessage = message
        toastIsLong = long
    }

    // Context.filesDir / filesDir.resolve("download"): iOS downloads
    // live in Documents/Downloads (OTDownloadUtil), backed up under the
    // same "download/" entry prefix as Android.
    private var filesDirectory: URL {
        FileManager.default.urls(for: .documentDirectory,
                                 in: .userDomainMask)[0]
    }
    private var downloadDirectory: URL {
        filesDirectory.appendingPathComponent("Downloads", isDirectory: true)
    }
    private var cacheDirectory: URL { // Context.cacheDir
        FileManager.default.urls(for: .cachesDirectory,
                                 in: .userDomainMask)[0]
    }

    /// backup(context, uri): uri is a Files-picker / share-sheet URL.
    func backup(to url: URL) {
        // viewModelScope.launch(Dispatchers.IO) { ... }
        Task { [weak self] in
            await self?.performBackup(to: url)
        }
    }

    private func performBackup(to url: URL) async {
        let title = "Backup in progress" // R.string.backup_in_progress
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            // Android: dbFile + -wal/-shm/-journal + exoplayer_internal.db*
            // filtered by exists(); iOS: the single JSON snapshot entry.
            let dbEntryNames = [Self.DB_NAME]
            let downloadDir = downloadDirectory
            var downloadFiles: [URL] = []
            if let enumerator = FileManager.default.enumerator(
                at: downloadDir, includingPropertiesForKeys: [.isRegularFileKey]) {
                for case let file as URL in enumerator {
                    if (try? file.resourceValues(forKeys: [.isRegularFileKey]))?
                        .isRegularFile == true {
                        downloadFiles.append(file)
                    }
                }
            }
            downloadFiles.sort { $0.path < $1.path }

            let totalUnits = 2 + dbEntryNames.count + downloadFiles.count
            let unitSpan = 100.0 / Double(max(totalUnits, 1))
            var completedUnits = 0
            var lastPercent = -1
            var lastStep = ""

            func emit(step: String, unitFraction: Double = 0,
                      indeterminate: Bool = false) {
                let percent = Int(((Double(completedUnits)
                    + min(max(unitFraction, 0), 1)) * unitSpan).rounded())
                let clamped = min(max(percent, 0), 100)
                if clamped != lastPercent || step != lastStep {
                    lastPercent = clamped
                    lastStep = step
                    emitProgress(title: title, step: step, percent: clamped,
                                 indeterminate: indeterminate)
                }
            }

            let zip = try OTVM1ZipWriter(url: url)
            // R.string.backup_step_export_settings
            emit(step: "Backing up settings", indeterminate: true)
            try zip.addEntry(name: Self.SETTINGS_XML_FILENAME,
                             data: writeSettingsToXml())
            completedUnits += 1

            // R.string.backup_step_checkpoint_database
            emit(step: "Preparing database", indeterminate: true)
            await database.awaitIdle()
            database.checkpoint()
            completedUnits += 1

            // Copying %1$s (R.string.backup_step_copying_file)
            emit(step: "Copying \(Self.DB_NAME)", unitFraction: 0,
                 indeterminate: false)
            try zip.addEntry(name: Self.DB_NAME,
                             data: try makeDatabaseSnapshotData())
            completedUnits += 1
            await Task.yield()

            for file in downloadFiles {
                let relative = file.path.hasPrefix(downloadDir.path + "/")
                    ? String(file.path.dropFirst(downloadDir.path.count + 1))
                    : file.lastPathComponent
                let entryName = "download/" + relative
                emit(step: "Copying \(file.lastPathComponent)",
                     unitFraction: 0, indeterminate: false)
                try zip.addFileEntry(name: entryName, fileURL: file) { fraction in
                    emit(step: "Copying \(file.lastPathComponent)",
                         unitFraction: fraction, indeterminate: false)
                }
                completedUnits += 1
                await Task.yield()
            }
            try zip.finish()

            // Toast R.string.backup_create_success, LENGTH_SHORT
            showToast("Backup created successfully", long: false)

            // Subir a la nube automáticamente si está habilitado
            let isCloudEnabled = OTVM1CloudBackupEnabledKey.get(false)
            if isCloudEnabled {
                await uploadBackupToCloudAfterCreation(backupURL: url)
            }
        } catch {
            otVM1ReportException(error)
            let message = otVM1ErrorMessage(error)
            // exception.message ?: R.string.backup_create_failed
            showToast(message.isEmpty ? "Couldn't create backup" : message,
                      long: true)
        }
        backupRestoreProgress = nil // finally
    }

    /// restore(context, uri)
    func restore(from url: URL) {
        // viewModelScope.launch(Dispatchers.IO) { ... }
        Task { [weak self] in
            await self?.performRestore(from: url)
        }
    }

    private func performRestore(from url: URL) async {
        let title = "Restore in progress" // R.string.restore_in_progress
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            emitProgress(title: title,
                         step: "Verifying backup", // R.string.restore_step_verifying
                         percent: 0, indeterminate: true)

            // Android streams the zip twice (list, then extract); the
            // central-directory reader keeps the same entry order.
            let backupData = try Data(contentsOf: url)
            let entries = try OTVM1ZipReader.entries(in: backupData)
            let entryNames = entries.map(\.name)
            let hasDb = entryNames.contains(Self.DB_NAME)
            if !hasDb {
                throw OTVM1IllegalStateError(message: "Backup missing database")
            }
            // An Android backup's song.db is a Room SQLite file, which
            // cannot be imported into SwiftData; detect it before
            // mutating anything (settings/downloads included).
            var databaseEntryData: Data? = nil
            if let dbEntry = entries.first(where: { $0.name == Self.DB_NAME }) {
                let data = try OTVM1ZipReader.extract(dbEntry, from: backupData)
                if data.starts(with: Data("SQLite format 3\0".utf8)) {
                    throw OTVM1IllegalStateError(
                        message: "Android SQLite database (song.db) cannot be restored on iOS")
                }
                databaseEntryData = data
            }

            let restoreEntries = entryNames.filter { name in
                name == Self.SETTINGS_XML_FILENAME
                    || name == Self.SETTINGS_FILENAME
                    || name == Self.DB_NAME
                    || name == "\(Self.DB_NAME)-wal"
                    || name == "\(Self.DB_NAME)-shm"
                    || name == "\(Self.DB_NAME)-journal"
                    || name == "exoplayer_internal.db"
                    || name.hasPrefix("exoplayer_internal.db-")
                    || name.hasPrefix("download/")
            }

            let totalUnits = 1 + 1 + restoreEntries.count
            let unitSpan = 100.0 / Double(max(totalUnits, 1))
            var completedUnits = 0

            func emit(step: String, indeterminate: Bool) {
                let percent = Int((Double(completedUnits) * unitSpan).rounded())
                emitProgress(title: title, step: step,
                             percent: min(max(percent, 0), 100),
                             indeterminate: indeterminate)
            }

            completedUnits += 1
            // R.string.restore_step_stopping_playback; Android stops
            // MusicService, then awaitIdle/checkpoint/close (runCatching).
            // iOS has no playback service to stop here.
            emit(step: "Stopping playback", indeterminate: true)
            await database.awaitIdle()
            database.checkpoint()
            database.close()
            completedUnits += 1

            for entry in entries {
                let name = entry.name
                if !restoreEntries.contains(name) { continue }
                if name.hasPrefix("download/") {
                    let subPath = String(name.dropFirst("download/".count))
                    let destFile = downloadDirectory
                        .appendingPathComponent(subPath)
                    // Keep restored files inside the downloads directory.
                    guard destFile.standardizedFileURL.path
                        .hasPrefix(downloadDirectory.standardizedFileURL.path + "/")
                    else {
                        completedUnits += 1
                        continue
                    }
                    try FileManager.default.createDirectory(
                        at: destFile.deletingLastPathComponent(),
                        withIntermediateDirectories: true)
                    try OTVM1ZipReader.extract(entry, from: backupData)
                        .write(to: destFile)
                } else {
                    switch name {
                    case Self.SETTINGS_XML_FILENAME:
                        // R.string.restore_step_restoring_settings
                        emit(step: "Restoring settings", indeterminate: true)
                        restoreSettingsFromXml(
                            try OTVM1ZipReader.extract(entry, from: backupData))
                    case Self.SETTINGS_FILENAME:
                        emit(step: "Restoring settings", indeterminate: true)
                        // Android writes the DataStore proto file back to
                        // files/datastore/; iOS has no DataStore reader,
                        // so the file is kept at the same relative path
                        // for parity (settings.xml is authoritative).
                        let settingsDir = filesDirectory
                            .appendingPathComponent("datastore", isDirectory: true)
                        try FileManager.default.createDirectory(
                            at: settingsDir, withIntermediateDirectories: true)
                        try OTVM1ZipReader.extract(entry, from: backupData)
                            .write(to: settingsDir
                                .appendingPathComponent(Self.SETTINGS_FILENAME))
                    case Self.DB_NAME:
                        // R.string.restore_step_restoring_file
                        emit(step: "Restoring \(name)", indeterminate: true)
                        if let databaseEntryData {
                            try restoreDatabaseSnapshot(databaseEntryData)
                        }
                    default:
                        // song.db-wal/-shm/-journal, exoplayer_internal.db*:
                        // Android copies them next to the database; the iOS
                        // snapshot is a single entry, so there is nothing
                        // to restore for these names.
                        emit(step: "Restoring \(name)", indeterminate: true)
                    }
                }
                completedUnits += 1
                await Task.yield()
            }

            emitProgress(title: title,
                         step: "Restarting app", // R.string.restore_step_restarting
                         percent: 100, indeterminate: true)

            // Toast R.string.restore_success, LENGTH_SHORT
            showToast("Backup restored successfully", long: false)

            try? FileManager.default.removeItem(
                at: filesDirectory.appendingPathComponent(Self.PERSISTENT_QUEUE_FILE))

            backupRestoreProgress = nil
            // Android: startActivity(MainActivity); exitProcess(0).
            // iOS cannot restart itself; the screen prompts the user.
            needsRestartAfterRestore = true
        } catch {
            otVM1ReportException(error)
            let message = otVM1ErrorMessage(error)
            // e.message ?: R.string.restore_failed
            showToast(message.isEmpty ? "Failed to restore backup" : message,
                      long: true)
        }
        backupRestoreProgress = nil // finally
    }

    // MARK: Database snapshot encode/decode (song.db entry content)

    private func makeDatabaseSnapshotData() throws -> Data {
        let dao = database
        var snapshot = OTVM1DatabaseSnapshot()
        snapshot.songs = dao.all(OTSongEntity.self).map {
            .init(id: $0.id, title: $0.title, duration: $0.duration,
                  thumbnailUrl: $0.thumbnailUrl, albumId: $0.albumId,
                  albumName: $0.albumName, explicit: $0.explicit,
                  year: $0.year, date: otVM1Epoch($0.date),
                  dateModified: otVM1Epoch($0.dateModified),
                  liked: $0.liked, likedDate: otVM1Epoch($0.likedDate),
                  totalPlayTime: $0.totalPlayTime,
                  inLibrary: otVM1Epoch($0.inLibrary),
                  dateDownload: otVM1Epoch($0.dateDownload),
                  isLocal: $0.isLocal, localPath: $0.localPath)
        }
        snapshot.artists = dao.all(OTArtistEntity.self).map {
            .init(id: $0.id, name: $0.name, thumbnailUrl: $0.thumbnailUrl,
                  channelId: $0.channelId,
                  lastUpdateTime: $0.lastUpdateTime.timeIntervalSince1970,
                  bookmarkedAt: otVM1Epoch($0.bookmarkedAt),
                  isLocal: $0.isLocal)
        }
        snapshot.albums = dao.all(OTAlbumEntity.self).map {
            .init(id: $0.id, playlistId: $0.playlistId, title: $0.title,
                  year: $0.year, thumbnailUrl: $0.thumbnailUrl,
                  themeColor: $0.themeColor, songCount: $0.songCount,
                  duration: $0.duration, explicit: $0.explicit,
                  lastUpdateTime: $0.lastUpdateTime.timeIntervalSince1970,
                  bookmarkedAt: otVM1Epoch($0.bookmarkedAt),
                  likedDate: otVM1Epoch($0.likedDate),
                  inLibrary: otVM1Epoch($0.inLibrary), isLocal: $0.isLocal)
        }
        snapshot.playlists = dao.all(OTPlaylistEntity.self).map {
            .init(id: $0.id, name: $0.name, browseId: $0.browseId,
                  createdAt: otVM1Epoch($0.createdAt),
                  lastUpdateTime: otVM1Epoch($0.lastUpdateTime),
                  isEditable: $0.isEditable,
                  bookmarkedAt: otVM1Epoch($0.bookmarkedAt),
                  remoteSongCount: $0.remoteSongCount,
                  playEndpointParams: $0.playEndpointParams,
                  thumbnailUrl: $0.thumbnailUrl,
                  shuffleEndpointParams: $0.shuffleEndpointParams,
                  radioEndpointParams: $0.radioEndpointParams,
                  customOrder: $0.customOrder, isLocal: $0.isLocal,
                  isAutoSync: $0.isAutoSync)
        }
        snapshot.songArtistMaps = dao.all(OTSongArtistMap.self).map {
            .init(songId: $0.songId, artistId: $0.artistId, position: $0.position)
        }
        snapshot.songAlbumMaps = dao.all(OTSongAlbumMap.self).map {
            .init(songId: $0.songId, albumId: $0.albumId, index: $0.index)
        }
        snapshot.albumArtistMaps = dao.all(OTAlbumArtistMap.self).map {
            .init(albumId: $0.albumId, artistId: $0.artistId, order: $0.order)
        }
        snapshot.playlistSongMaps = dao.all(OTPlaylistSongMap.self).map {
            .init(rowId: $0.rowId, playlistId: $0.playlistId,
                  songId: $0.songId, position: $0.position,
                  setVideoId: $0.setVideoId)
        }
        snapshot.relatedSongMaps = dao.all(OTRelatedSongMap.self).map {
            .init(rowId: $0.rowId, songId: $0.songId,
                  relatedSongId: $0.relatedSongId)
        }
        snapshot.events = dao.all(OTEvent.self).map {
            .init(rowId: $0.rowId, songId: $0.songId,
                  timestamp: $0.timestamp.timeIntervalSince1970,
                  playTime: $0.playTime)
        }
        snapshot.formats = dao.all(OTFormatEntity.self).map {
            .init(id: $0.id, itag: $0.itag, mimeType: $0.mimeType,
                  codecs: $0.codecs, bitrate: $0.bitrate,
                  sampleRate: $0.sampleRate, contentLength: $0.contentLength,
                  loudnessDb: $0.loudnessDb,
                  perceptualLoudnessDb: $0.perceptualLoudnessDb,
                  playbackUrl: $0.playbackUrl)
        }
        snapshot.lyrics = dao.all(OTLyricsEntity.self).map {
            .init(id: $0.id, lyrics: $0.lyrics)
        }
        snapshot.playCounts = dao.all(OTPlayCountEntity.self).map {
            .init(song: $0.song, year: $0.year, month: $0.month, count: $0.count)
        }
        snapshot.searchHistory = dao.all(OTSearchHistory.self).map {
            .init(rowId: $0.rowId, query: $0.query)
        }
        snapshot.setVideoIds = dao.all(OTSetVideoIdEntity.self).map {
            .init(videoId: $0.videoId, setVideoId: $0.setVideoId)
        }
        snapshot.tags = dao.all(OTTagEntity.self).map {
            .init(id: $0.id, name: $0.name, color: $0.color,
                  createdAt: $0.createdAt.timeIntervalSince1970)
        }
        snapshot.playlistTagMaps = dao.all(OTPlaylistTagMap.self).map {
            .init(playlistId: $0.playlistId, tagId: $0.tagId,
                  createdAt: $0.createdAt.timeIntervalSince1970)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(snapshot)
    }

    private func restoreDatabaseSnapshot(_ data: Data) throws {
        let snapshot = try JSONDecoder().decode(OTVM1DatabaseSnapshot.self,
                                                from: data)
        let dao = database
        let context = dao.context
        // Android replaces the database file wholesale; the snapshot
        // equivalent deletes every existing row, then inserts the
        // snapshot rows (unique-id duplicates keep the first, matching
        // Room's REPLACE-free primary-key behavior on a fresh file).
        dao.all(OTSongEntity.self).forEach { context.delete($0) }
        dao.all(OTArtistEntity.self).forEach { context.delete($0) }
        dao.all(OTAlbumEntity.self).forEach { context.delete($0) }
        dao.all(OTPlaylistEntity.self).forEach { context.delete($0) }
        dao.all(OTSongArtistMap.self).forEach { context.delete($0) }
        dao.all(OTSongAlbumMap.self).forEach { context.delete($0) }
        dao.all(OTAlbumArtistMap.self).forEach { context.delete($0) }
        dao.all(OTPlaylistSongMap.self).forEach { context.delete($0) }
        dao.all(OTRelatedSongMap.self).forEach { context.delete($0) }
        dao.all(OTEvent.self).forEach { context.delete($0) }
        dao.all(OTFormatEntity.self).forEach { context.delete($0) }
        dao.all(OTLyricsEntity.self).forEach { context.delete($0) }
        dao.all(OTPlayCountEntity.self).forEach { context.delete($0) }
        dao.all(OTSearchHistory.self).forEach { context.delete($0) }
        dao.all(OTSetVideoIdEntity.self).forEach { context.delete($0) }
        dao.all(OTTagEntity.self).forEach { context.delete($0) }
        dao.all(OTPlaylistTagMap.self).forEach { context.delete($0) }

        var seen = Set<String>()
        for song in snapshot.songs where seen.insert("song:\(song.id)").inserted {
            context.insert(OTSongEntity(
                id: song.id, title: song.title, duration: song.duration,
                thumbnailUrl: song.thumbnailUrl, albumId: song.albumId,
                albumName: song.albumName, explicit: song.explicit,
                year: song.year, date: otVM1Date(song.date),
                dateModified: otVM1Date(song.dateModified),
                liked: song.liked, likedDate: otVM1Date(song.likedDate),
                totalPlayTime: song.totalPlayTime,
                inLibrary: otVM1Date(song.inLibrary),
                dateDownload: otVM1Date(song.dateDownload),
                isLocal: song.isLocal, localPath: song.localPath))
        }
        for artist in snapshot.artists where seen.insert("artist:\(artist.id)").inserted {
            context.insert(OTArtistEntity(
                id: artist.id, name: artist.name,
                thumbnailUrl: artist.thumbnailUrl, channelId: artist.channelId,
                lastUpdateTime: Date(timeIntervalSince1970: artist.lastUpdateTime),
                bookmarkedAt: otVM1Date(artist.bookmarkedAt),
                isLocal: artist.isLocal))
        }
        for album in snapshot.albums where seen.insert("album:\(album.id)").inserted {
            context.insert(OTAlbumEntity(
                id: album.id, playlistId: album.playlistId, title: album.title,
                year: album.year, thumbnailUrl: album.thumbnailUrl,
                themeColor: album.themeColor, songCount: album.songCount,
                duration: album.duration, explicit: album.explicit,
                lastUpdateTime: Date(timeIntervalSince1970: album.lastUpdateTime),
                bookmarkedAt: otVM1Date(album.bookmarkedAt),
                likedDate: otVM1Date(album.likedDate),
                inLibrary: otVM1Date(album.inLibrary), isLocal: album.isLocal))
        }
        for playlist in snapshot.playlists
        where seen.insert("playlist:\(playlist.id)").inserted {
            context.insert(OTPlaylistEntity(
                id: playlist.id, name: playlist.name, browseId: playlist.browseId,
                createdAt: otVM1Date(playlist.createdAt),
                lastUpdateTime: otVM1Date(playlist.lastUpdateTime),
                isEditable: playlist.isEditable,
                bookmarkedAt: otVM1Date(playlist.bookmarkedAt),
                remoteSongCount: playlist.remoteSongCount,
                playEndpointParams: playlist.playEndpointParams,
                thumbnailUrl: playlist.thumbnailUrl,
                shuffleEndpointParams: playlist.shuffleEndpointParams,
                radioEndpointParams: playlist.radioEndpointParams,
                customOrder: playlist.customOrder, isLocal: playlist.isLocal,
                isAutoSync: playlist.isAutoSync))
        }
        for map in snapshot.songArtistMaps {
            context.insert(OTSongArtistMap(songId: map.songId,
                                           artistId: map.artistId,
                                           position: map.position))
        }
        for map in snapshot.songAlbumMaps {
            context.insert(OTSongAlbumMap(songId: map.songId,
                                          albumId: map.albumId, index: map.index))
        }
        for map in snapshot.albumArtistMaps {
            context.insert(OTAlbumArtistMap(albumId: map.albumId,
                                            artistId: map.artistId,
                                            order: map.order))
        }
        for map in snapshot.playlistSongMaps {
            context.insert(OTPlaylistSongMap(rowId: map.rowId,
                                             playlistId: map.playlistId,
                                             songId: map.songId,
                                             position: map.position,
                                             setVideoId: map.setVideoId))
        }
        for map in snapshot.relatedSongMaps {
            context.insert(OTRelatedSongMap(rowId: map.rowId, songId: map.songId,
                                            relatedSongId: map.relatedSongId))
        }
        for event in snapshot.events {
            context.insert(OTEvent(
                rowId: event.rowId, songId: event.songId,
                timestamp: Date(timeIntervalSince1970: event.timestamp),
                playTime: event.playTime))
        }
        for format in snapshot.formats where seen.insert("format:\(format.id)").inserted {
            context.insert(OTFormatEntity(
                id: format.id, itag: format.itag, mimeType: format.mimeType,
                codecs: format.codecs, bitrate: format.bitrate,
                sampleRate: format.sampleRate,
                contentLength: format.contentLength,
                loudnessDb: format.loudnessDb,
                perceptualLoudnessDb: format.perceptualLoudnessDb,
                playbackUrl: format.playbackUrl))
        }
        for lyrics in snapshot.lyrics where seen.insert("lyrics:\(lyrics.id)").inserted {
            context.insert(OTLyricsEntity(id: lyrics.id, lyrics: lyrics.lyrics))
        }
        for playCount in snapshot.playCounts {
            context.insert(OTPlayCountEntity(song: playCount.song,
                                             year: playCount.year,
                                             month: playCount.month,
                                             count: playCount.count))
        }
        for history in snapshot.searchHistory
        where seen.insert("search:\(history.query)").inserted {
            context.insert(OTSearchHistory(rowId: history.rowId,
                                           query: history.query))
        }
        for setVideoId in snapshot.setVideoIds
        where seen.insert("setVideoId:\(setVideoId.videoId)").inserted {
            context.insert(OTSetVideoIdEntity(videoId: setVideoId.videoId,
                                              setVideoId: setVideoId.setVideoId))
        }
        for tag in snapshot.tags where seen.insert("tag:\(tag.id)").inserted {
            context.insert(OTTagEntity(
                id: tag.id, name: tag.name, color: tag.color,
                createdAt: Date(timeIntervalSince1970: tag.createdAt)))
        }
        for map in snapshot.playlistTagMaps {
            context.insert(OTPlaylistTagMap(
                playlistId: map.playlistId, tagId: map.tagId,
                createdAt: Date(timeIntervalSince1970: map.createdAt)))
        }
        dao.save()
    }

    // private suspend fun writeSettingsToXml(context, outputStream)
    // DataStore preferences -> UserDefaults (same key names via
    // OTPreferenceKeys); system-owned defaults keys are skipped, as
    // DataStore only ever contains the app's own preferences.
    private func writeSettingsToXml() -> Data {
        let prefs = UserDefaults.standard.dictionaryRepresentation()
        var xml = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
        xml += "<OpenTuneBackup><Settings>"
        for (key, value) in prefs.sorted(by: { $0.key < $1.key }) {
            if key.hasPrefix("Apple") || key.hasPrefix("NS")
                || key.hasPrefix("com.apple") || key.hasPrefix("INNext")
                || key.hasPrefix("PK") || key.hasPrefix("WebKit")
                || key.hasPrefix("AK") || key.hasPrefix("_")
                || key == "opentune_cancelled_downloads.ids" {
                continue
            }
            let name = otVM1XmlEscapeAttribute(key)
            if let number = value as? NSNumber,
               CFGetTypeID(number) == CFBooleanGetTypeID() {
                let bool = number.boolValue
                xml += "<boolean name=\"\(name)\" value=\"\(bool)\"/>"
            } else if let string = value as? String {
                xml += "<string name=\"\(name)\" "
                    + "value=\"\(otVM1XmlEscapeAttribute(string))\"/>"
            } else if let strings = value as? [String] {
                xml += "<string-set name=\"\(name)\">"
                for item in strings {
                    xml += "<item>\(otVM1XmlEscapeAttribute(item))</item>"
                }
                xml += "</string-set>"
            } else if let number = value as? NSNumber {
                let type = String(cString: number.objCType)
                if type == "f" || type == "d" {
                    xml += "<float name=\"\(name)\" value=\"\(number.floatValue)\"/>"
                } else if number.int64Value >= Int64(Int32.min)
                            && number.int64Value <= Int64(Int32.max) {
                    // DataStore Int keys must round-trip as <int> (a
                    // <long> would fail Android's typed read); values
                    // outside Int32 range are the Long keys.
                    xml += "<int name=\"\(name)\" value=\"\(number.intValue)\"/>"
                } else {
                    xml += "<long name=\"\(name)\" value=\"\(number.int64Value)\"/>"
                }
            }
            // Other types: tagName == null on Android, skipped.
        }
        xml += "</Settings></OpenTuneBackup>"
        return Data(xml.utf8)
    }

    // private suspend fun restoreSettingsFromXml(context, inputStream)
    private func restoreSettingsFromXml(_ data: Data) {
        let content = String(decoding: data, as: UTF8.self)
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return
        }
        let delegate = OTVM1SettingsXMLParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()

        if delegate.booleans.isEmpty && delegate.ints.isEmpty
            && delegate.longs.isEmpty && delegate.floats.isEmpty
            && delegate.strings.isEmpty && delegate.stringSets.isEmpty {
            return
        }

        // context.dataStore.edit { prefs -> ... }
        let defaults = UserDefaults.standard
        for (key, value) in delegate.booleans { defaults.set(value, forKey: key) }
        for (key, value) in delegate.ints { defaults.set(value, forKey: key) }
        for (key, value) in delegate.longs {
            defaults.set(NSNumber(value: value), forKey: key)
        }
        for (key, value) in delegate.floats { defaults.set(value, forKey: key) }
        for (key, value) in delegate.strings { defaults.set(value, forKey: key) }
        for (key, value) in delegate.stringSets {
            defaults.set(Array(value), forKey: key)
        }
    }

    private func normalizeCsvHeaderCell(_ value: String) -> String {
        var result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        while result.hasPrefix("\u{FEFF}") { result.removeFirst() }
        return result.lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
    }

    /// suspend fun importPlaylistFromCsv(context, uri): ArrayList<Song>
    /// Song(song = SongEntity(id = "", title), artists = [...]) ->
    /// OTDBSong with the same empty-id entities (not inserted).
    func importPlaylistFromCsv(url: URL) async -> [OTDBSong] {
        // withContext(Dispatchers.IO) { ... } (file read + parse; the
        // empty-id entities are created on the main actor)
        let songs = parsePlaylistCsv(url: url)
        if songs.isEmpty {
            showToast(
                "No songs found. Invalid file, or perhaps no song matches were found.",
                long: false)
        }
        return songs
    }

    private func parsePlaylistCsv(url: URL) -> [OTDBSong] {
        var out: [OTDBSong] = []
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            let records = OTReadCsvRecords(content)
            guard let firstRecord = records.first else { return out }
            let normalizedHeader = firstRecord.map { normalizeCsvHeaderCell($0) }

            let titleIndex = normalizedHeader.firstIndex {
                $0 == "title" || $0 == "tracktitle" || $0 == "songtitle"
            } ?? -1
            let artistIndex = normalizedHeader.firstIndex {
                $0 == "artist" || $0 == "artists" || $0 == "artistname"
            } ?? -1

            let hasHeader = titleIndex >= 0 && artistIndex >= 0
            let resolvedTitleIndex = hasHeader ? titleIndex : 0
            let resolvedArtistIndex = hasHeader ? artistIndex : 1

            func addFromRecord(_ record: [String]) {
                let titleRaw = record.indices.contains(resolvedTitleIndex)
                    ? record[resolvedTitleIndex] : ""
                let artistRaw = record.indices.contains(resolvedArtistIndex)
                    ? record[resolvedArtistIndex] : ""

                var title = titleRaw.trimmingCharacters(in: .whitespacesAndNewlines)
                while title.hasPrefix("\u{FEFF}") { title.removeFirst() }
                if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return
                }

                let artistStr = artistRaw.trimmingCharacters(
                    in: .whitespacesAndNewlines)
                let artists = artistStr
                    .split(whereSeparator: { $0 == ";" || $0 == "|" })
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .map { OTArtistEntity(id: "", name: $0) }

                out.append(OTDBSong(
                    song: OTSongEntity(id: "", title: title),
                    artists: artists.isEmpty
                        ? [OTArtistEntity(id: "", name: "")] : artists))
            }

            if !hasHeader {
                addFromRecord(firstRecord)
            }
            for record in records.dropFirst() {
                addFromRecord(record)
            }
        } catch {
            // runCatching { ... }.onFailure { reportException(it) }
            otVM1ReportException(error)
        }
        return out
    }

    /// suspend fun loadM3UOnline(context, uri): ArrayList<Song>
    func loadM3UOnline(url: URL) async -> [OTDBSong] {
        // withContext(Dispatchers.IO) { ... }
        let songs = parseM3U(url: url)
        if songs.isEmpty {
            showToast(
                "No songs found. Invalid file, or perhaps no song matches were found.",
                long: false)
        }
        return songs
    }

    private func parseM3U(url: URL) -> [OTDBSong] {
        var out: [OTDBSong] = []
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            // bufferedReader().readLines(): \n, \r\n and \r separators,
            // no trailing empty line.
            let lines = content
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
                .components(separatedBy: "\n")
            if lines.first?.hasPrefix("#EXTM3U") == true {
                for rawLine in lines where rawLine.hasPrefix("#EXTINF:") {
                    // Kotlin substringAfter/substringBefore return the
                    // whole string when the delimiter is absent.
                    func after(_ string: String, _ delimiter: String) -> String {
                        guard let range = string.range(of: delimiter) else {
                            return string
                        }
                        return String(string[range.upperBound...])
                    }
                    func before(_ string: String, _ delimiter: String) -> String {
                        guard let range = string.range(of: delimiter) else {
                            return string
                        }
                        return String(string[..<range.lowerBound])
                    }
                    let artists = before(after(after(rawLine, "#EXTINF:"), ","),
                                         " - ")
                        .components(separatedBy: ";")
                    let title = after(after(after(rawLine, "#EXTINF:"), ","),
                                      " - ")
                    out.append(OTDBSong(
                        song: OTSongEntity(id: "", title: title),
                        artists: artists.map { OTArtistEntity(id: "", name: $0) }))
                }
            }
        } catch {
            otVM1ReportException(error)
        }
        return out
    }

    // ──────────────────────────────────────────────────────────────────────
    // Cloud Backup Functions
    // ──────────────────────────────────────────────────────────────────────

    func setCloudBackupEnabled(_ enabled: Bool) {
        // viewModelScope.launch { dataStore.edit { ... }; state update }
        Task { [weak self] in
            OTVM1CloudBackupEnabledKey.set(enabled)
            self?.cloudUploadState.isEnabled = enabled
        }
    }

    func loadCloudBackupEnabled() async -> Bool {
        OTVM1CloudBackupEnabledKey.get(false)
    }

    func uploadExistingBackupToCloud(backupURL: URL) {
        // viewModelScope.launch(Dispatchers.IO) { ... }
        Task { [weak self] in
            guard let self else { return }
            cloudUploadState.isUploading = true
            cloudUploadState.lastError = nil
            cloudUploadState.uploadProgress = 0

            do {
                // Crear archivo temporal desde el URI
                let millis = Int64(Date().timeIntervalSince1970 * 1000)
                let tempFile = cacheDirectory.appendingPathComponent(
                    "temp_backup_for_upload_\(millis).backup")
                let scoped = backupURL.startAccessingSecurityScopedResource()
                defer { if scoped { backupURL.stopAccessingSecurityScopedResource() } }
                guard FileManager.default.fileExists(atPath: backupURL.path) else {
                    throw OTVM1IllegalStateError(message: "Failed to open backup file")
                }
                try Self.copyFile(from: backupURL, to: tempFile)

                // Subir a Filebin
                let result = await uploadBackupToCloud(file: tempFile) { [weak self] progress in
                    Task { @MainActor [weak self] in
                        self?.cloudUploadState.uploadProgress = progress
                    }
                }

                switch result {
                case .success(let url):
                    cloudUploadState.isUploading = false
                    cloudUploadState.lastUploadUrl = url
                    cloudUploadState.lastError = nil
                    cloudUploadState.uploadProgress = 100
                    // R.string.cloud_upload_success, LENGTH_LONG
                    showToast("File uploaded: \(url)", long: true)
                case .failure(let error):
                    cloudUploadState.isUploading = false
                    cloudUploadState.lastError = otVM1ErrorMessage(error)
                    cloudUploadState.uploadProgress = 0
                    // R.string.cloud_upload_failed, LENGTH_LONG
                    showToast("Upload error: \(otVM1ErrorMessage(error))",
                              long: true)
                }

                // Limpiar archivo temporal
                try? FileManager.default.removeItem(at: tempFile)
            } catch {
                otVM1ReportException(error)
                cloudUploadState.isUploading = false
                cloudUploadState.lastError = otVM1ErrorMessage(error)
                cloudUploadState.uploadProgress = 0
                // R.string.cloud_upload_error, LENGTH_LONG
                showToast("Upload error", long: true)
            }
        }
    }

    private func uploadBackupToCloudAfterCreation(backupURL: URL) async {
        do {
            // Pequeña pausa para asegurar que el archivo esté
            // completamente escrito: delay(500)
            try await Task.sleep(nanoseconds: 500_000_000)

            // Crear archivo temporal
            let millis = Int64(Date().timeIntervalSince1970 * 1000)
            let tempFile = cacheDirectory.appendingPathComponent(
                "temp_backup_upload_\(millis).backup")
            let scoped = backupURL.startAccessingSecurityScopedResource()
            defer { if scoped { backupURL.stopAccessingSecurityScopedResource() } }
            guard FileManager.default.fileExists(atPath: backupURL.path) else {
                return
            }
            try Self.copyFile(from: backupURL, to: tempFile)

            let result = await uploadBackupToCloud(file: tempFile) { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.cloudUploadState.uploadProgress = progress
                }
            }

            switch result {
            case .success(let url):
                cloudUploadState.lastUploadUrl = url
                cloudUploadState.lastError = nil
            case .failure(let error):
                cloudUploadState.lastError = otVM1ErrorMessage(error)
            }

            try? FileManager.default.removeItem(at: tempFile)
        } catch {
            otVM1ReportException(error)
            cloudUploadState.lastError = otVM1ErrorMessage(error)
        }
    }

    /// OkHttp multipart POST to Filebin -> URLSession upload task.
    /// Timeouts: connect 30s / write 60s / read 60s -> request timeout
    /// 60s (URLSession has no separate connect/write timeouts). Progress
    /// is reported from didSendBodyData (multipart overhead included,
    /// capped at 100; OkHttp reported file bytes only).
    private func uploadBackupToCloud(
        file: URL,
        onProgress: @escaping (Int) -> Void = { _ in }
    ) async -> Result<String, Error> {
        // withContext(Dispatchers.IO) { ... }
        do {
            // Crear un bin name único basado en timestamp
            let binName = "opentune_backup_\(Int64(Date().timeIntervalSince1970 * 1000))"
            let fileName = file.lastPathComponent
            let fileSize = (try? FileManager.default
                .attributesOfItem(atPath: file.path)[.size] as? NSNumber)?
                .int64Value ?? 0

            // MultipartBody.FORM addFormDataPart("file", fileName, body)
            // with media type application/octet-stream, streamed to a
            // temp file so large backups are not loaded into memory.
            let boundary = "----OpenTuneBoundary\(UUID().uuidString)"
            let bodyFile = cacheDirectory.appendingPathComponent(
                "temp_multipart_\(UUID().uuidString).tmp")
            defer { try? FileManager.default.removeItem(at: bodyFile) }
            FileManager.default.createFile(atPath: bodyFile.path, contents: nil)
            let bodyHandle = try FileHandle(forWritingTo: bodyFile)
            try bodyHandle.write(contentsOf: Data(
                "--\(boundary)\r\n".utf8))
            try bodyHandle.write(contentsOf: Data(
                "Content-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\n".utf8))
            try bodyHandle.write(contentsOf: Data(
                "Content-Type: application/octet-stream\r\n\r\n".utf8))
            let input = try FileHandle(forReadingFrom: file)
            while let chunk = try input.read(upToCount: Self.DEFAULT_BUFFER_SIZE),
                  !chunk.isEmpty {
                try bodyHandle.write(contentsOf: chunk)
            }
            try input.close()
            try bodyHandle.write(contentsOf: Data(
                "\r\n--\(boundary)--\r\n".utf8))
            try bodyHandle.close()

            var request = URLRequest(
                url: URL(string: "https://filebin.net/\(binName)/\(fileName)")!)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("multipart/form-data; boundary=\(boundary)",
                             forHTTPHeaderField: "Content-Type")
            request.timeoutInterval = 60

            let delegate = OTVM1UploadDelegate(fileSize: fileSize,
                                               onProgress: onProgress)
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 60
            config.timeoutIntervalForResource = 120
            let session = URLSession(configuration: config, delegate: delegate,
                                     delegateQueue: nil)
            defer { session.finishTasksAndInvalidate() }

            let (data, response) = try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<(Data, URLResponse), Error>) in
                delegate.continuation = continuation
                session.uploadTask(with: request, fromFile: bodyFile).resume()
            }

            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            if !(200..<300).contains(statusCode) { // !response.isSuccessful
                return .failure(OTVM1IllegalStateError(
                    message: "Filebin error: \(statusCode) - "
                        + HTTPURLResponse.localizedString(forStatusCode: statusCode)))
            }

            if !data.isEmpty {
                // Intentar parsear la respuesta JSON
                if let json = try? JSONSerialization.jsonObject(with: data)
                        as? [String: Any],
                   let url = json["url"] as? String, !url.isEmpty {
                    return .success(url)
                }
                // Si no es JSON, construir URL manualmente
                return .success("https://filebin.net/\(binName)/\(fileName)")
            }
            return .failure(OTVM1IllegalStateError(
                message: "Empty response from Filebin"))
        } catch {
            otVM1ReportException(error)
            return .failure(error)
        }
    }

    private static func copyFile(from source: URL, to destination: URL) throws {
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        while let chunk = try input.read(upToCount: DEFAULT_BUFFER_SIZE),
              !chunk.isEmpty {
            try output.write(contentsOf: chunk)
        }
    }
}

/// URLSession delegate forwarding upload progress + completion for
/// uploadBackupToCloud (OkHttp RequestBody.writeTo progress equivalent).
private final class OTVM1UploadDelegate: NSObject, URLSessionDataDelegate {
    private let fileSize: Int64
    private let onProgress: (Int) -> Void
    var continuation: CheckedContinuation<(Data, URLResponse), Error>?
    private var receivedData = Data()
    private var response: URLResponse?

    init(fileSize: Int64, onProgress: @escaping (Int) -> Void) {
        self.fileSize = fileSize
        self.onProgress = onProgress
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64,
                    totalBytesExpectedToSend: Int64) {
        if fileSize > 0 {
            let progress = Int(totalBytesSent * 100 / fileSize)
            onProgress(min(progress, 100))
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        self.response = response
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive data: Data) {
        receivedData.append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        if let error {
            continuation?.resume(throwing: error)
        } else if let response = response ?? task.response {
            continuation?.resume(returning: (receivedData, response))
        } else {
            continuation?.resume(throwing: OTVM1IllegalStateError(
                message: "Empty response from Filebin"))
        }
        continuation = nil
    }
}

// MARK: - viewmodels/BrowseViewModel.kt (52 lines)
// SavedStateHandle["browseId"] (nullable) -> init parameter.
// YouTube.browse(browseId, null) -> OTYouTube.browse(browseId:params:);
// BrowseResult.items (sections) flattened with flatMap { it.items }
// exactly as Android. (The Kotlin file imports completed() but never
// calls it; likewise not called here.)

@MainActor
final class OTBrowseViewModel: ObservableObject {
    private let browseId: String?

    @Published private(set) var items: [OTPageItem]? = []
    @Published private(set) var title: String? = ""

    init(browseId: String? = nil) {
        self.browseId = browseId
        // init { viewModelScope.launch { browseId?.let { ... } } }
        Task { [weak self] in
            guard let self, let browseId else { return }
            switch await OTYouTube.browse(browseId: browseId, params: nil) {
            case .success(let result):
                // Store the title
                title = result.title
                // Flatten the nested structure to get all YTItems
                let allItems = result.items.flatMap { $0.items }
                items = allItems
            case .failure(let error):
                otVM1ReportException(error)
            }
        }
    }
}

// MARK: - viewmodels/CachePlaylistViewModel.kt (77 lines)
// Android injects the Media3 @PlayerCache and @DownloadCache SimpleCache
// instances; iOS/AVPlayer has no equivalent shared cache, so the cache
// surface the viewmodel uses (keys, isCached(id, 0, contentLength),
// removeResource(id)) is injected as closures. Defaults scan the iOS
// layout: player-cache files under Caches/OpenTunePlayerCache (named by
// song id, optionally with an extension) and downloads under
// Documents/Downloads/<songId>.m4a (OTDownloadUtil); isCached checks
// the cached file holds at least contentLength bytes, mirroring
// Cache.isCached(key, position, length). The 5-second polling loop,
// pure-cache set subtraction, complete-song filter and HideExplicitKey
// filter are otherwise line-for-line.

@MainActor
final class OTCachePlaylistViewModel: ObservableObject {
    @Published private(set) var cachedSongs: [OTDBSong] = [] // _cachedSongs

    private let database: OTDatabaseDao
    private let playerCacheKeys: () -> Set<String>
    private let downloadCacheKeys: () -> Set<String>
    private let isCached: (String, Int64, Int64) -> Bool
    private let removeFromPlayerCache: (String) -> Void
    private var pollingTask: Task<Void, Never>?

    init(database: OTDatabaseDao,
         playerCacheKeys: @escaping () -> Set<String> = OTCachePlaylistViewModel.defaultPlayerCacheKeys,
         downloadCacheKeys: @escaping () -> Set<String> = OTCachePlaylistViewModel.defaultDownloadCacheKeys,
         isCached: @escaping (String, Int64, Int64) -> Bool = OTCachePlaylistViewModel.defaultIsCached,
         removeFromPlayerCache: @escaping (String) -> Void = OTCachePlaylistViewModel.defaultRemoveFromPlayerCache) {
        self.database = database
        self.playerCacheKeys = playerCacheKeys
        self.downloadCacheKeys = downloadCacheKeys
        self.isCached = isCached
        self.removeFromPlayerCache = removeFromPlayerCache
        // init { viewModelScope.launch(Dispatchers.IO) { while (true) { ... delay(5000) } } }
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await refreshCachedSongs()
                try? await Task.sleep(nanoseconds: 5_000_000_000) // delay(5000)
            }
        }
    }

    deinit {
        pollingTask?.cancel()
    }

    /// One polling iteration (also callable directly by the screen).
    func refreshCachedSongs() async {
        let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
        let cachedIds = playerCacheKeys()
        let downloadedIds = downloadCacheKeys()
        let pureCacheIds = cachedIds.subtracting(downloadedIds)

        let songs: [OTDBSong]
        if !pureCacheIds.isEmpty {
            songs = await database.getSongsByIds(songIds: Array(pureCacheIds))
        } else {
            songs = []
        }

        let completeSongs = songs.filter { song in
            guard let contentLength = song.format?.contentLength else {
                return false
            }
            return isCached(song.song.id, 0, contentLength)
        }

        if !completeSongs.isEmpty {
            // Do not set dateDownload for pure cache songs, they are not
            // permanently downloaded
        }

        cachedSongs = completeSongs.filterExplicit(enabled: hideExplicit)
    }

    func removeSongFromCache(songId: String) {
        removeFromPlayerCache(songId) // playerCache.removeResource(songId)
    }

    // MARK: Default iOS cache layout (Media3 SimpleCache replacement)

    private static var playerCacheDirectory: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OpenTunePlayerCache", isDirectory: true)
    }
    private static var downloadsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
    }

    private static func cacheKey(for file: URL) -> String {
        // Files are named "<songId>" or "<songId>.<ext>"; song ids never
        // contain a dot, so the key is the name up to the first dot.
        let name = file.lastPathComponent
        return name.split(separator: ".", maxSplits: 1).first
            .map(String.init) ?? name
    }

    static func defaultPlayerCacheKeys() -> Set<String> {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: playerCacheDirectory, includingPropertiesForKeys: nil)) ?? []
        return Set(files.map(cacheKey(for:)))
    }

    static func defaultDownloadCacheKeys() -> Set<String> {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: downloadsDirectory, includingPropertiesForKeys: nil)) ?? []
        return Set(files.map(cacheKey(for:)))
    }

    static func defaultIsCached(songId: String, position: Int64,
                                        length: Int64) -> Bool {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: playerCacheDirectory, includingPropertiesForKeys: [.fileSizeKey]))
            ?? []
        guard let file = files.first(where: { cacheKey(for: $0) == songId }),
              let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?
                .fileSize else {
            return false
        }
        // Cache.isCached(key, position, length): the range
        // [position, position + length) is fully cached.
        return Int64(size) >= position + length
    }

    static func defaultRemoveFromPlayerCache(songId: String) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: playerCacheDirectory, includingPropertiesForKeys: nil)) ?? []
        for file in files where cacheKey(for: file) == songId {
            try? FileManager.default.removeItem(at: file)
        }
    }
}

// MARK: - viewmodels/ChartsViewModel.kt (67 lines)
// Hilt @Inject constructor() -> plain init. MutableStateFlow -> @Published.
// YouTube.getChartsPage -> OTYouTube.getChartsPage (Result-returning).

@MainActor
final class OTChartsViewModel: ObservableObject {
    @Published private(set) var chartsPage: OTChartsPage? = nil
    @Published private(set) var isLoading = false
    @Published private(set) var error: String? = nil

    init() {}

    func loadCharts() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            isLoading = true
            error = nil

            switch await OTYouTube.getChartsPage() {
            case .success(let page):
                chartsPage = page
            case .failure(let e):
                error = "Failed to load charts: \(e.localizedDescription)"
            }

            isLoading = false
        }
    }

    func loadMore() {
        Task { @MainActor [weak self] in
            guard let self, let continuation = chartsPage?.continuation else { return }
            isLoading = true
            switch await OTYouTube.getChartsPage(continuation: continuation) {
            case .success(let newPage):
                if var current = chartsPage {
                    current.sections = current.sections + newPage.sections
                    current.continuation = newPage.continuation
                    chartsPage = current
                }
            case .failure(let e):
                error = "Failed to load more: \(e.localizedDescription)"
            }
            isLoading = false
        }
    }
}

// MARK: - viewmodels/DownloadQueueViewModel.kt (120 lines)
// Media3 Download/DownloadManager/ExoDownloadService -> OTDownload /
// OTDownloadUtil (PlaybackExtras.swift, background URLSession).
// iOS-impossible: starting ExoDownloadService via Intent /
// DownloadService.sendRemoveDownload — the background URLSession in
// OTDownloadUtil already survives suspension, so pause/resume/remove act
// on it directly. combine(downloads, allSongs) -> recompute on
// OTDownloadUtil.$downloads + reload() for DB changes (DAO is snapshot).

struct OTDownloadItem {
    var download: OTDownload
    var song: OTDBSong?
    var title: String
}

@MainActor
final class OTDownloadQueueViewModel: ObservableObject {
    private let downloadUtil: OTDownloadUtil
    private let database: OTDatabaseDao
    private var cancellables: Set<AnyCancellable> = []

    @Published private(set) var downloads: [OTDownloadItem] = []
    @Published private(set) var downloadsPaused: Bool

    init(downloadUtil: OTDownloadUtil, database: OTDatabaseDao) {
        self.downloadUtil = downloadUtil
        self.database = database
        self.downloadsPaused = downloadUtil.downloadsPaused
        reload()
        // downloadUtil.downloads flow + DownloadManager.Listener
        // onDownloadsPausedChanged (downloadsPaused is not @Published in
        // OTDownloadUtil, but pause/resume publish `downloads`).
        downloadUtil.$downloads
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.reload() }
            }
            .store(in: &cancellables)
    }

    /// combine(downloadUtil.downloads, database.allSongs()) body.
    func reload() {
        downloadsPaused = downloadUtil.downloadsPaused
        let songMap = Dictionary(
            database.allSongs().map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        downloads = downloadUtil.downloads.values
            .filter { $0.state != .completed } // Download.STATE_COMPLETED
            .map { download in
                OTDownloadItem(
                    download: download,
                    song: songMap[download.request.id],
                    // Util.fromUtf8Bytes(request.data); OTDownloadRequest.data
                    // is non-optional Data, empty == Kotlin null data.
                    title: !download.request.data.isEmpty
                        ? download.request.title
                        : (songMap[download.request.id]?.song.title
                            ?? download.request.id))
            }
            .sorted { $0.download.startTimeMs < $1.download.startTimeMs }
    }

    func pauseAll() {
        downloadUtil.pauseDownloads()
        // ExoDownloadService PAUSE_DOWNLOADS intent: no iOS equivalent.
        downloadsPaused = downloadUtil.downloadsPaused
        reload()
    }

    func resumeAll() {
        downloadUtil.resumeDownloads()
        // ExoDownloadService RESUME_DOWNLOADS intent: no iOS equivalent.
        downloadsPaused = downloadUtil.downloadsPaused
        reload()
    }

    func removeDownload(id: String) {
        downloadUtil.markCancelled(songIds: [id])
        downloadUtil.removeDownload(songId: id)
        // DownloadService.sendRemoveDownload: no iOS equivalent.
        reload()
    }

    func removeAll() {
        // downloadUtil.downloads + downloadManager.currentDownloads are the
        // same map in OTDownloadUtil; distinct() kept for parity.
        let nonCompletedIds = Array(Set(
            downloadUtil.downloads.values
                .filter { $0.state != .completed }.map { $0.request.id }
            + downloadUtil.downloads.values
                .filter { $0.state != .completed }.map { $0.request.id }))
        downloadUtil.markCancelled(songIds: nonCompletedIds)
        for id in nonCompletedIds {
            downloadUtil.removeDownload(songId: id)
            // DownloadService.sendRemoveDownload: no iOS equivalent.
        }
        reload()
    }
}

// MARK: - viewmodels/ExploreViewModel.kt (84 lines)
// Context/dataStore -> OTPreferenceKeys; database.allArtistsByPlayTime()
// Flow.first() -> OTDatabaseDao snapshot. filterExplicit/filterVideo on
// List<AlbumItem>: no [OTPageAlbumItem] extension exists in the project,
// inlined with the same semantics (filterVideo only drops SongItems in
// Kotlin, so albums pass through unchanged).

@MainActor
final class OTExploreViewModel: ObservableObject {
    let database: OTDatabaseDao
    @Published var explorePage: OTExplorePage? = nil

    init(database: OTDatabaseDao) {
        self.database = database
        Task { @MainActor [weak self] in await self?.load() }
    }

    private func load() async {
        switch await OTYouTube.explore() {
        case .success(let page):
            var artists: [Int: String] = [:]
            var favouriteArtists: [Int: String] = [:]
            var favIndex = 0
            for (artistsIndex, artist) in database.allArtistsByPlayTime().enumerated() {
                artists[artistsIndex] = artist.id
                if artist.artist.bookmarkedAt != nil {
                    favouriteArtists[favIndex] = artist.id
                    favIndex += 1
                }
            }
            let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
            let hideVideo = OTPreferenceKeys.HideVideoKey.get(false)
            var copy = page
            copy.newReleaseAlbums = page.newReleaseAlbums
                .sorted { lhs, rhs in
                    otVM2ExploreAlbumKey(lhs, artists, favouriteArtists)
                        < otVM2ExploreAlbumKey(rhs, artists, favouriteArtists)
                }
                .filter { !hideExplicit || !$0.explicit }
                // .filterVideo(hideVideo): AlbumItems are never videos.
            _ = hideVideo
            explorePage = copy
        case .failure(let error):
            OTUtils.reportException(error)
        }
    }
}

/// Explore/Home new-release sort key: first artist's favourite-artist index
/// if bookmarked, else all-artists index; Int.MAX_VALUE when unranked.
/// (firstNotNullOfOrNull over the album's artist ids, exact Kotlin logic.)
private func otVM2ExploreAlbumKey(
    _ album: OTPageAlbumItem,
    _ artists: [Int: String],
    _ favouriteArtists: [Int: String]
) -> Int {
    let artistIds = (album.artists ?? []).compactMap { $0.id }
    for artistId in artistIds {
        let key: Int?
        if favouriteArtists.values.contains(artistId) {
            key = favouriteArtists.first { $0.value == artistId }?.key
        } else {
            key = artists.first { $0.value == artistId }?.key
        }
        if let key { return key }
    }
    return Int.max
}

// MARK: - viewmodels/FilebinUploader.kt (164 lines)
// OkHttp multipart POST -> URLSession upload task with delegate progress.
// Timeouts: connect 30s / write 60s / read 60s -> timeoutIntervalForRequest
// 60s (URLSession has no separate connect/write/read timeouts; captioned).
// BackupRestoreViewModel.uploadBackupToCloud extension: the receiver type
// is owned by another part of ViewModels.swift, so it is ported as the
// free function otUploadBackupToCloud below (same body); parent can wrap
// it in an extension on OTBackupRestoreViewModel when assembling.

// OTCloudUploadState is defined once in the BackupRestoreViewModel section above
// (same fields/defaults as FilebinUploader.kt's data class).

// Servicio de Filebin (sin autenticación)
final class OTFilebinService {
    private static let FILEBIN_API_URL = "https://filebin.net"

    private let delegate = OTVM2FilebinUploadDelegate()
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60 // read/write timeout (see header)
        return URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }()

    init() {}

    /// Sube un archivo a Filebin y retorna la URL pública
    /// - Parameter file: Archivo a subir
    /// - Parameter onProgress: Callback para actualizar el progreso (0-100)
    /// - Returns: Result con la URL del archivo o el error
    func uploadFile(
        file: URL,
        onProgress: @escaping (Int) -> Void = { _ in }
    ) async -> Result<String, Error> {
        do {
            // Crear un bin name único basado en timestamp y nombre de app
            let binName = "opentune_backup_\(Int64(Date().timeIntervalSince1970 * 1000))"
            let fileName = file.lastPathComponent
            let fileData = try Data(contentsOf: file)

            // Construir la request multipart (application/octet-stream part)
            let boundary = "Boundary-\(UUID().uuidString)"
            var body = Data()
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data(
                "Content-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\n".utf8))
            body.append(Data("Content-Type: application/octet-stream\r\n\r\n".utf8))
            body.append(fileData)
            body.append(Data("\r\n--\(boundary)--\r\n".utf8))

            guard let url = URL(string: "\(Self.FILEBIN_API_URL)/\(binName)/\(fileName)")
            else {
                return .failure(NSError(
                    domain: "Filebin", code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Invalid Filebin URL"]))
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue(
                "multipart/form-data; boundary=\(boundary)",
                forHTTPHeaderField: "Content-Type")

            // Progress from URLSessionTaskDelegate.didSendBodyData:
            // totalBytesSent * 100 / totalBytesExpectedToSend, the same
            // 0-100 integer the Kotlin counting RequestBody reports.
            delegate.onProgress = { sent, expected in
                if expected > 0 {
                    onProgress(Int(sent * 100 / expected))
                }
            }
            let (data, response) = try await session.upload(for: request, from: body)
            delegate.onProgress = nil

            let http = response as? HTTPURLResponse
            let code = http?.statusCode ?? -1
            guard (200..<300).contains(code) else {
                return .failure(NSError(
                    domain: "Filebin", code: code,
                    userInfo: [NSLocalizedDescriptionKey:
                        "Filebin error: \(code) - \(HTTPURLResponse.localizedString(forStatusCode: code))"]))
            }

            if data.isEmpty {
                return .failure(NSError(
                    domain: "Filebin", code: -2,
                    userInfo: [NSLocalizedDescriptionKey: "Empty response from Filebin"]))
            }
            // Parsear la respuesta JSON para obtener la URL
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let uploadedUrl = (json?["url"] as? String) ?? ""
            if !uploadedUrl.isEmpty {
                return .success(uploadedUrl)
            }
            // Si no viene URL en la respuesta, construirla manualmente
            return .success("\(Self.FILEBIN_API_URL)/\(binName)/\(fileName)")
        } catch {
            OTUtils.reportException(error)
            return .failure(error)
        }
    }

    /// Verifica si Filebin está disponible
    func isAvailable() async -> Bool {
        guard let url = URL(string: Self.FILEBIN_API_URL) else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        do {
            let (_, response) = try await session.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            return (200..<300).contains(code)
        } catch {
            return false
        }
    }
}

private final class OTVM2FilebinUploadDelegate: NSObject, URLSessionTaskDelegate {
    var onProgress: ((Int64, Int64) -> Void)?
    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        onProgress?(totalBytesSent, totalBytesExpectedToSend)
    }
}

// Extensión del ViewModel para manejar la subida a la nube
// (suspend fun BackupRestoreViewModel.uploadBackupToCloud — see header note;
// Context param dropped, it was unused in Kotlin too.)
func otUploadBackupToCloud(
    backupFile: URL,
    onProgress: @escaping (Int) -> Void = { _ in }
) async -> Result<String, Error> {
    let filebinService = OTFilebinService()
    return await filebinService.uploadFile(file: backupFile, onProgress: onProgress)
}

// Clave para DataStore
let OTCloudBackupEnabledKey = OTBoolPref("cloud_backup_enabled")

// MARK: - viewmodels/HistoryViewModel.kt (109 lines)
// database.events() Flow -> snapshot grouped in reload(); remote
// YouTube.musicHistory() -> OTYouTube.musicHistory(). LocalDate/DayOfWeek
// -> Calendar (gregorian, Monday-first week like java.time).

enum OTDateAgo: Hashable {
    case today
    case yesterday
    case thisWeek
    case lastWeek
    case other(Date) // first day of the month, start of day
}

@MainActor
final class OTHistoryViewModel: ObservableObject {
    let database: OTDatabaseDao
    @Published var historySource: OTHistorySource = .local
    @Published var historyPage: OTHistoryPage? = nil
    /// SortedMap<DateAgo, List<EventWithSong>> as ordered pairs (Swift
    /// Dictionary has no order); eventsMap mirrors it as a Dictionary.
    @Published private(set) var events: [(key: OTDateAgo, value: [OTEventWithSong])] = []
    var eventsMap: [OTDateAgo: [OTEventWithSong]] {
        Dictionary(events.map { ($0.key, $0.value) }, uniquingKeysWith: { first, _ in first })
    }

    private let today: Date
    private let thisMonday: Date
    private let lastMonday: Date
    private let calendar = Calendar(identifier: .gregorian)

    init(database: OTDatabaseDao) {
        self.database = database
        let cal = Calendar(identifier: .gregorian)
        let today = cal.startOfDay(for: Date())
        // today.with(DayOfWeek.MONDAY): Monday of the current Mon-Sun week.
        let daysSinceMonday = (cal.component(.weekday, from: today) + 5) % 7
        let thisMonday = cal.date(byAdding: .day, value: -daysSinceMonday, to: today) ?? today
        self.today = today
        self.thisMonday = thisMonday
        self.lastMonday = cal.date(byAdding: .day, value: -7, to: thisMonday) ?? thisMonday
        reload()
        fetchRemoteHistory()
    }

    /// database.events().map { groupBy DateAgo, toSortedMap, distinctBy song }
    func reload() {
        var grouped: [OTDateAgo: [OTEventWithSong]] = [:]
        var order: [OTDateAgo] = []
        for event in database.events() {
            let date = calendar.startOfDay(for: event.event.timestamp)
            let daysAgo = calendar.dateComponents([.day], from: date, to: today).day ?? 0
            let key: OTDateAgo
            if daysAgo == 0 {
                key = .today
            } else if daysAgo == 1 {
                key = .yesterday
            } else if date >= thisMonday {
                key = .thisWeek
            } else if date >= lastMonday {
                key = .lastWeek
            } else {
                let first = calendar.date(
                    from: calendar.dateComponents([.year, .month], from: date)) ?? date
                key = .other(first)
            }
            if grouped[key] == nil { order.append(key) }
            grouped[key, default: []].append(event)
        }
        func sortKey(_ dateAgo: OTDateAgo) -> Int64 {
            switch dateAgo {
            case .today: return 0
            case .yesterday: return 1
            case .thisWeek: return 2
            case .lastWeek: return 3
            case .other(let date):
                return Int64(calendar.dateComponents([.day], from: date, to: today).day ?? 0)
            }
        }
        events = order
            .sorted { sortKey($0) < sortKey($1) }
            .map { key in
                var seen = Set<String>()
                let distinct = (grouped[key] ?? []).filter { seen.insert($0.song.id).inserted }
                return (key: key, value: distinct)
            }
    }

    func fetchRemoteHistory() {
        Task { @MainActor [weak self] in
            switch await OTYouTube.musicHistory() {
            case .success(let page):
                self?.historyPage = page
            case .failure(let error):
                OTUtils.reportException(error)
            }
        }
    }
}

// MARK: - viewmodels/LocalSearchViewModel.kt (103 lines)
// combine(query.debounce(150), filter).flatMapLatest -> $query debounce
// 150ms + $filter, recomputing the snapshot search on each emission.
// LocalItem -> any OTLocalItem (OTDBSong/OTDBAlbum/OTDBArtist/OTPlaylist).

enum OTLocalFilter: String, CaseIterable {
    case all = "ALL"
    case song = "SONG"
    case album = "ALBUM"
    case artist = "ARTIST"
    case playlist = "PLAYLIST"
}

struct OTLocalSearchResult {
    var query: String
    var filter: OTLocalFilter
    var map: [OTLocalFilter: [any OTLocalItem]]
}

@MainActor
final class OTLocalSearchViewModel: ObservableObject {
    static let PREVIEW_SIZE = 3

    private let database: OTDatabaseDao
    @Published var query: String = ""
    @Published var filter: OTLocalFilter = .all
    @Published private(set) var result: OTLocalSearchResult
    private var cancellables: Set<AnyCancellable> = []

    init(database: OTDatabaseDao) {
        self.database = database
        self.result = OTLocalSearchResult(query: "", filter: .all, map: [:])
        Publishers.CombineLatest(
            $query.debounce(for: .milliseconds(150), scheduler: RunLoop.main),
            $filter
        )
        .sink { [weak self] query, filter in
            Task { @MainActor [weak self] in
                self?.search(query: query, filter: filter)
            }
        }
        .store(in: &cancellables)
    }

    private func search(query: String, filter: OTLocalFilter) {
        if query.isEmpty {
            result = OTLocalSearchResult(query: "", filter: filter, map: [:])
            return
        }
        let list: [any OTLocalItem]
        switch filter {
        case .all:
            list = database.searchSongs(query: query, previewSize: Self.PREVIEW_SIZE)
                    .map { $0 as any OTLocalItem }
                + database.searchAlbums(query: query, previewSize: Self.PREVIEW_SIZE)
                    .map { $0 as any OTLocalItem }
                + database.searchArtists(query: query, previewSize: Self.PREVIEW_SIZE)
                    .map { $0 as any OTLocalItem }
                + database.searchPlaylists(query: query, previewSize: Self.PREVIEW_SIZE)
                    .map { $0 as any OTLocalItem }
        case .song:
            list = database.searchSongs(query: query)
        case .album:
            list = database.searchAlbums(query: query)
        case .artist:
            list = database.searchArtists(query: query)
        case .playlist:
            list = database.searchPlaylists(query: query)
        }
        var map: [OTLocalFilter: [any OTLocalItem]] = [:]
        for item in list {
            let key: OTLocalFilter
            switch item {
            case is OTDBSong: key = .song
            case is OTDBAlbum: key = .album
            case is OTDBArtist: key = .artist
            case is OTPlaylist: key = .playlist
            default: continue
            }
            map[key, default: []].append(item)
        }
        result = OTLocalSearchResult(query: query, filter: filter, map: map)
    }
}

// MARK: - viewmodels/LyricsMenuViewModel.kt (111 lines)
// LyricsHelper -> OTLyricsHelper, LyricsResult -> OTLyricsResult,
// MediaMetadata -> OTDBMediaMetadata, LyricsEntity -> OTLyricsEntity,
// NetworkConnectivityObserver -> OTUtilNetworkConnectivityObserver
// (networkStatus AsyncStream, isCurrentlyConnected()).

@MainActor
final class OTLyricsMenuViewModel: ObservableObject {
    private let lyricsHelper: OTLyricsHelper
    let database: OTDatabaseDao
    private let networkConnectivity: OTUtilNetworkConnectivityObserver

    private var job: Task<Void, Never>? = nil
    @Published var results: [OTLyricsResult] = []
    @Published var isLoading = false
    @Published private(set) var isNetworkAvailable = false

    init(
        lyricsHelper: OTLyricsHelper = OTLyricsHelper(),
        database: OTDatabaseDao,
        networkConnectivity: OTUtilNetworkConnectivityObserver =
            OTUtilNetworkConnectivityObserver()
    ) {
        self.lyricsHelper = lyricsHelper
        self.database = database
        self.networkConnectivity = networkConnectivity
        Task { @MainActor [weak self] in
            guard let self else { return }
            for await isConnected in networkConnectivity.networkStatus {
                isNetworkAvailable = isConnected
            }
        }
        // Set initial state using synchronous check
        isNetworkAvailable = networkConnectivity.isCurrentlyConnected()
    }

    func search(
        mediaId: String,
        title: String,
        artist: String,
        duration: Int
    ) {
        isLoading = true
        results = []
        job?.cancel()
        job = Task { @MainActor [weak self] in
            guard let self else { return }
            await lyricsHelper.getAllLyrics(
                mediaId: mediaId, songTitle: title, songArtists: artist,
                songAlbum: nil, duration: duration
            ) { [weak self] result in
                Task { @MainActor [weak self] in
                    self?.results.append(result) // results.update { it + result }
                }
            }
            isLoading = false
        }
    }

    func cancelSearch() {
        job?.cancel()
        job = nil
    }

    func refetchLyrics(
        mediaMetadata: OTDBMediaMetadata,
        lyricsEntity: OTLyricsEntity?
    ) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let lyrics = await lyricsHelper.getLyrics(mediaMetadata)
            database.query { dao in
                if let lyricsEntity { dao.delete(lyricsEntity) }
                dao.upsert(OTLyricsEntity(id: mediaMetadata.id, lyrics: lyrics))
            }
        }
    }

    func updateLyrics(
        mediaMetadata: OTDBMediaMetadata,
        lyrics: String
    ) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            database.query { dao in
                dao.upsert(OTLyricsEntity(id: mediaMetadata.id, lyrics: lyrics))
            }
        }
    }
}

// MARK: - viewmodels/HomeViewModel.kt (570 lines)
// Context/dataStore -> OTPreferenceKeys + UserDefaults.didChangeNotification
// (distinctUntilChanged via last-seen values). SyncUtils ->
// OTUtilSyncManager, DownloadUtil -> OTDownloadUtil, YouTube -> OTYouTube,
// HomePage/ExplorePage/PlaylistItem -> OTHomePage/OTExplorePage/
// OTPagePlaylistItem, Song/Album/Artist/Playlist -> OTDBSong/OTDBAlbum/
// OTDBArtist/OTPlaylist, LocalItem -> any OTLocalItem, ItemMetadata ->
// OTItemMetadata, SimilarRecommendation -> OTSimilarRecommendation (items
// [YTItem], converted from OTPageItem). Flow combine/stateIn -> recompute
// derived @Published values whenever an input changes (DAO is snapshot).
// Timber -> debugPrint with the same message strings.

@MainActor
final class OTHomeViewModel: ObservableObject {
    let database: OTDatabaseDao
    let syncUtils: OTUtilSyncManager
    let downloadUtil: OTDownloadUtil

    @Published var isRefreshing = false
    @Published var isLoading = false
    private var isInitialLoadComplete = false

    // quickPicksEnum: dataStore QuickPicksKey.toEnum(QUICK_PICKS), read at
    // use time (distinctUntilChanged flow equivalent for a snapshot pref).
    private var quickPicksEnum: OTQuickPicks {
        OTQuickPicks(rawValue: OTPreferenceKeys.QuickPicksKey.get("QUICK_PICKS"))
            ?? .quickPicks
    }

    @Published var quickPicks: [OTDBSong]? = nil
    @Published var speedDialSongs: [OTDBSong] = []
    @Published var forgottenFavorites: [OTDBSong]? = nil
    @Published var keepListening: [any OTLocalItem]? = nil
    @Published var similarRecommendations: [OTSimilarRecommendation]? = nil
    @Published var accountPlaylists: [OTPagePlaylistItem]? = nil
    @Published var homePage: OTHomePage? = nil
    @Published var explorePage: OTExplorePage? = nil
    @Published var selectedChip: OTHomePage.Chip? = nil
    private var previousHomePage: OTHomePage? = nil

    @Published var recentActivity: [OTPageItem]? = nil
    @Published var recentPlaylistsDb: [OTPlaylist]? = nil

    struct HomeHeroPlaylist {
        var id: String
        var title: String
        var thumbnails: [String]
        var route: String
    }

    @Published private(set) var homeHeroPlaylists: [HomeHeroPlaylist] = []
    @Published private(set) var allLocalItems: [any OTLocalItem] = []
    @Published private(set) var allYtItems: [OTPageItem] = []
    private var libraryMetadata: [String: OTItemMetadata] = [:]
    @Published private(set) var allItemsMetadata: [String: OTItemMetadata] = [:]

    // Account display info
    @Published var accountName = "Guest"
    @Published var accountImageUrl: String? = nil

    // Track last processed cookie to avoid unnecessary updates
    private var lastProcessedCookie: String? = nil
    // Track if we're currently processing account data
    private var isProcessingAccountData = false
    private var wasLoggedIn = false

    private var lastSpeedDialIds: String? = nil
    private var prefObserver: NSObjectProtocol? = nil
    private var cancellables: Set<AnyCancellable> = []

    init(
        database: OTDatabaseDao,
        syncUtils: OTUtilSyncManager? = nil,
        downloadUtil: OTDownloadUtil
    ) {
        self.database = database
        self.syncUtils = syncUtils ?? OTUtilSyncManager(database: database)
        self.downloadUtil = downloadUtil

        // allItemsMetadata combine(libraryMetadata, downloadUtil.downloads)
        downloadUtil.$downloads
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.recomputeDerived() }
            }
            .store(in: &cancellables)

        Task { @MainActor [weak self] in await self?.load() }

        // dataStore SpeedDialSongIdsKey + InnerTubeCookieKey collectors
        // (distinctUntilChanged via last-seen values).
        lastSpeedDialIds = OTPreferenceKeys.SpeedDialSongIdsKey.get("")
        prefObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let speedDial = OTPreferenceKeys.SpeedDialSongIdsKey.get("")
                if speedDial != lastSpeedDialIds {
                    lastSpeedDialIds = speedDial
                    await loadSpeedDialSongs()
                }
                let cookie = UserDefaults.standard.string(
                    forKey: OTPreferenceKeys.InnerTubeCookieKey.name)
                if cookie != lastProcessedCookie {
                    await processCookieChange(cookie)
                }
            }
        }
        // Initial cookie emission (DataStore flow emits current value).
        Task { @MainActor [weak self] in
            guard let self else { return }
            let cookie = UserDefaults.standard.string(
                forKey: OTPreferenceKeys.InnerTubeCookieKey.name)
            if cookie != lastProcessedCookie {
                await processCookieChange(cookie)
            }
        }

        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000) // delay(3000)
            await self?.syncUtils.cleanupDuplicatePlaylists()
        }
    }

    deinit {
        if let prefObserver {
            NotificationCenter.default.removeObserver(prefObserver)
        }
    }

    // -- combine(...) derived flows -------------------------------------------

    /// Recomputes homeHeroPlaylists / allLocalItems / allYtItems /
    /// libraryMetadata / allItemsMetadata from current inputs + DB snapshot.
    func recomputeDerived() {
        // homeHeroPlaylists = combine(playlists(CREATE_DATE, desc),
        // likedSongs(CREATE_DATE, desc), accountPlaylists)
        var result: [HomeHeroPlaylist] = []
        var seenIds = Set<String>()
        for pl in database.playlists(sortType: .createDate, descending: true) {
            let thumbs = Array(
                pl.thumbnails.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                    .reduce(into: [String]()) { acc, thumb in
                        if !acc.contains(thumb) { acc.append(thumb) }
                    }
                    .prefix(4))
            if !thumbs.isEmpty || pl.songCount > 0 {
                let route: String
                if let browseId = pl.playlist.browseId {
                    route = "online_playlist/\(browseId)"
                } else {
                    route = "local_playlist/\(pl.id)"
                }
                seenIds.insert(pl.playlist.browseId ?? pl.id)
                result.append(HomeHeroPlaylist(
                    id: pl.id, title: pl.playlist.name,
                    thumbnails: thumbs, route: route))
            }
        }
        let likedSongs = database.likedSongs(sortType: .createDate, descending: true)
        if !likedSongs.isEmpty {
            let likedThumbs = Array(
                likedSongs.compactMap { $0.thumbnailUrl }
                    .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                    .reduce(into: [String]()) { acc, thumb in
                        if !acc.contains(thumb) { acc.append(thumb) }
                    }
                    .prefix(4))
            result.append(HomeHeroPlaylist(
                id: "liked", title: "Liked Songs",
                thumbnails: likedThumbs, route: "auto_playlist/liked"))
        }
        for item in accountPlaylists ?? [] where !seenIds.contains(item.id) {
            let thumbs = [item.thumbnail].compactMap { $0 }
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            if !thumbs.isEmpty {
                seenIds.insert(item.id)
                result.append(HomeHeroPlaylist(
                    id: item.id, title: item.title, thumbnails: thumbs,
                    route: "online_playlist/\(item.id)"))
            }
        }
        homeHeroPlaylists = Array(result.prefix(12))

        // allLocalItems = combine(quickPicks, forgottenFavorites, keepListening)
        allLocalItems = ((quickPicks ?? []).map { $0 as any OTLocalItem }
            + (forgottenFavorites ?? []).map { $0 as any OTLocalItem }
            + (keepListening ?? []))
            .filter { $0 is OTDBSong || $0 is OTDBAlbum }

        // allYtItems = combine(similarRecommendations, homePage); similar
        // items are [YTItem] in OTSimilarRecommendation, converted back to
        // OTPageItem for this heterogeneous YT list.
        allYtItems = (similarRecommendations ?? [])
            .flatMap { $0.items.map(otVM2PageItem) }
            + (homePage?.sections.flatMap { $0.items } ?? [])

        // libraryMetadata = combine(allSongs, allArtistsByPlayTime,
        // playlists(CREATE_DATE, desc))
        var metadataMap: [String: OTItemMetadata] = [:]
        for song in database.allSongs() {
            metadataMap[song.id] = OTItemMetadata(
                isLiked: song.song.liked,
                isInLibrary: song.song.inLibrary != nil)
        }
        for artist in database.allArtistsByPlayTime()
        where artist.artist.bookmarkedAt != nil {
            metadataMap[artist.id] = OTItemMetadata(isLiked: true)
        }
        for playlist in database.playlists(sortType: .createDate, descending: true)
        where playlist.playlist.bookmarkedAt != nil {
            metadataMap[playlist.id] = OTItemMetadata(isLiked: true)
        }
        libraryMetadata = metadataMap

        // allItemsMetadata = combine(libraryMetadata, downloadUtil.downloads)
        let downloads = downloadUtil.downloads
        if downloads.isEmpty {
            allItemsMetadata = libraryMetadata
        } else {
            var map = libraryMetadata
            for (id, download) in downloads {
                var current = map[id] ?? OTItemMetadata()
                current.downloadState = download.state.rawValue
                map[id] = current
            }
            allItemsMetadata = map
        }
    }

    private func filterHomeChips(_ chips: [OTHomePage.Chip]?) -> [OTHomePage.Chip]? {
        chips?.filter { $0.title.range(of: "podcasts", options: .caseInsensitive) == nil }
    }

    private func getQuickPicks() async {
        switch quickPicksEnum {
        case .quickPicks:
            quickPicks = Array(database.quickPicks().shuffled().prefix(20))
        case .lastListen:
            await songLoad()
        }
        recomputeDerived()
    }

    private func loadSpeedDialSongs() async {
        let speedDialIds = Array(
            OTPreferenceKeys.SpeedDialSongIdsKey.get("")
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .reduce(into: [String]()) { acc, id in
                    if !acc.contains(id) { acc.append(id) }
                }
                .prefix(24))
        if speedDialIds.isEmpty {
            speedDialSongs = []
            return
        }
        let songsById = Dictionary(
            (await database.getSongsByIds(songIds: speedDialIds)).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        speedDialSongs = speedDialIds.compactMap { songsById[$0] }
    }

    private func load() async {
        if isLoading { return }
        isLoading = true

        // supervisorScope { launch { ... } x6 }
        let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
        let hideVideo = OTPreferenceKeys.HideVideoKey.get(false)
        let fromTimeStamp = Int64(Date().timeIntervalSince1970 * 1000) - 86400000 * 7 * 2

        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor [weak self] in await self?.getQuickPicks() }
            group.addTask { @MainActor [weak self] in await self?.loadSpeedDialSongs() }
            group.addTask { @MainActor [weak self] in
                guard let self else { return }
                forgottenFavorites = Array(
                    database.forgottenFavorites().shuffled().prefix(20))
                recomputeDerived()
            }
            group.addTask { @MainActor [weak self] in
                guard let self else { return }
                let keepListeningSongs = Array(
                    database.mostPlayedSongs(
                        fromTimeStamp: fromTimeStamp, limit: 15, offset: 5)
                        .shuffled().prefix(10))
                let keepListeningAlbums = Array(
                    database.mostPlayedAlbums(
                        fromTimeStamp: fromTimeStamp, limit: 8, offset: 2)
                        .filter { $0.album.thumbnailUrl != nil }
                        .shuffled().prefix(5))
                let keepListeningArtists = Array(
                    database.mostPlayedArtists(fromTimeStamp: fromTimeStamp)
                        .filter {
                            $0.artist.isYouTubeArtist && $0.artist.thumbnailUrl != nil
                        }
                        .shuffled().prefix(5))
                keepListening = (keepListeningSongs.map { $0 as any OTLocalItem }
                    + keepListeningAlbums.map { $0 as any OTLocalItem }
                    + keepListeningArtists.map { $0 as any OTLocalItem })
                    .shuffled()
                recomputeDerived()
            }
            group.addTask { @MainActor [weak self] in
                guard let self else { return }
                switch await OTYouTube.home() {
                case .success(let page):
                    var copy = page
                    copy.chips = filterHomeChips(page.chips)
                    copy.sections = page.sections.map { section in
                        var section = section
                        section.items = section.items
                            .filterExplicit(enabled: hideExplicit)
                            .filterVideo(enabled: hideVideo)
                        return section
                    }
                    homePage = copy
                    recomputeDerived()
                case .failure(let error):
                    OTUtils.reportException(error)
                }
            }
            group.addTask { @MainActor [weak self] in
                guard let self else { return }
                switch await OTYouTube.explore() {
                case .success(let page):
                    var artists: [Int: String] = [:]
                    var favouriteArtists: [Int: String] = [:]
                    var favIndex = 0
                    for (artistsIndex, artist)
                        in database.allArtistsByPlayTime().enumerated() {
                        artists[artistsIndex] = artist.id
                        if artist.artist.bookmarkedAt != nil {
                            favouriteArtists[favIndex] = artist.id
                            favIndex += 1
                        }
                    }
                    var copy = page
                    copy.newReleaseAlbums = page.newReleaseAlbums
                        .sorted {
                            otVM2ExploreAlbumKey($0, artists, favouriteArtists)
                                < otVM2ExploreAlbumKey($1, artists, favouriteArtists)
                        }
                        .filter { !hideExplicit || !$0.explicit }
                    explorePage = copy
                case .failure(let error):
                    OTUtils.reportException(error)
                }
            }
        }

        Task { @MainActor [weak self] in
            await self?.loadSimilarRecommendations()
        }

        isInitialLoadComplete = true
        isLoading = false
    }

    private func loadSimilarRecommendations() async {
        let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
        let hideVideo = OTPreferenceKeys.HideVideoKey.get(false)
        let fromTimeStamp = Int64(Date().timeIntervalSince1970 * 1000) - 86400000 * 7 * 2

        var artistRecommendations: [OTSimilarRecommendation] = []
        let artistSeeds = Array(
            database.mostPlayedArtists(fromTimeStamp: fromTimeStamp, limit: 10)
                .filter { $0.artist.isYouTubeArtist }
                .shuffled().prefix(3))
        for artist in artistSeeds {
            var items: [OTPageItem] = []
            if case .success(let page) = await OTYouTube.artist(browseId: artist.id) {
                if page.sections.indices.contains(page.sections.count - 2) {
                    items += page.sections[page.sections.count - 2].items
                }
                items += page.sections.last?.items ?? []
            }
            let filtered = items
                .filterExplicit(enabled: hideExplicit)
                .filterVideo(enabled: hideVideo)
                .shuffled()
            if filtered.isEmpty { continue }
            artistRecommendations.append(OTSimilarRecommendation(
                title: artist, items: filtered.map(otVM2YTItem)))
        }

        var songRecommendations: [OTSimilarRecommendation] = []
        let songSeeds = Array(
            database.mostPlayedSongs(fromTimeStamp: fromTimeStamp, limit: 10)
                .filter { $0.album != nil }
                .shuffled().prefix(2))
        for song in songSeeds {
            guard let endpoint = try? await OTYouTube.next(
                    endpoint: OTPageWatchEndpoint(videoId: song.id)).get()
                    .relatedEndpoint
            else { continue }
            guard let page = try? await OTYouTube.related(endpoint: endpoint).get()
            else { continue }
            let items = (Array(page.songs.shuffled().prefix(8))
                    .map { OTPageItem.song($0) }
                + Array(page.albums.shuffled().prefix(4))
                    .map { OTPageItem.album($0) }
                + Array(page.artists.shuffled().prefix(4))
                    .map { OTPageItem.artist($0) }
                + Array(page.playlists.shuffled().prefix(4))
                    .map { OTPageItem.playlist($0) })
                .filterExplicit(enabled: hideExplicit)
                .filterVideo(enabled: hideVideo)
                .shuffled()
            if items.isEmpty { continue }
            songRecommendations.append(OTSimilarRecommendation(
                title: song, items: items.map(otVM2YTItem)))
        }

        similarRecommendations = (artistRecommendations + songRecommendations).shuffled()
        recomputeDerived()
    }

    private func songLoad() async {
        if let song = database.events().first?.song {
            if database.hasRelatedSongs(songId: song.id) {
                quickPicks = Array(
                    database.getRelatedSongs(songId: song.id).shuffled().prefix(20))
            }
        }
    }

    private var isLoadingMoreRaw = false
    func loadMoreYouTubeItems(continuation: String?) {
        if continuation == nil || isLoadingMoreRaw { return }
        let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
        let hideVideo = OTPreferenceKeys.HideVideoKey.get(false)

        Task { @MainActor [weak self] in
            guard let self, let continuation else { return }
            isLoadingMoreRaw = true
            guard let nextSections = try? await OTYouTube.home(
                continuation: continuation).get()
            else {
                isLoadingMoreRaw = false
                return
            }
            var copy = nextSections
            copy.chips = homePage?.chips
            copy.sections = ((homePage?.sections ?? []) + nextSections.sections)
                .map { section in
                    var section = section
                    section.items = section.items
                        .filterExplicit(enabled: hideExplicit)
                        .filterVideo(enabled: hideVideo)
                    return section
                }
            homePage = copy
            recomputeDerived()
            isLoadingMoreRaw = false
        }
    }

    func toggleChip(chip: OTHomePage.Chip?) {
        // chip == selectedChip: OTHomePage.Chip is not Equatable in the
        // project; compare all three stored fields (data-class equality).
        let isSameChip = chip != nil && selectedChip != nil
            && chip?.title == selectedChip?.title
            && chip?.endpoint?.browseId == selectedChip?.endpoint?.browseId
            && chip?.endpoint?.params == selectedChip?.endpoint?.params
            && chip?.deselectEndPoint?.browseId
                == selectedChip?.deselectEndPoint?.browseId
            && chip?.deselectEndPoint?.params
                == selectedChip?.deselectEndPoint?.params
        if chip == nil || (isSameChip && previousHomePage != nil) {
            homePage = previousHomePage
            previousHomePage = nil
            selectedChip = nil
            recomputeDerived()
            return
        }

        if selectedChip == nil {
            previousHomePage = homePage
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
            let hideVideo = OTPreferenceKeys.HideVideoKey.get(false)
            guard let nextSections = try? await OTYouTube.home(
                params: chip?.endpoint?.params).get()
            else { return }

            var copy = nextSections
            copy.chips = homePage?.chips
            copy.sections = nextSections.sections.map { section in
                var section = section
                section.items = section.items
                    .filterExplicit(enabled: hideExplicit)
                    .filterVideo(enabled: hideVideo)
                return section
            }
            homePage = copy
            selectedChip = chip
            recomputeDerived()
        }
    }

    func refresh() {
        if isRefreshing { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            isRefreshing = true
            await load()
            isRefreshing = false
        }
    }

    func refreshAccountData() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if isProcessingAccountData { return }

            isProcessingAccountData = true
            defer { self.isProcessingAccountData = false }
            let cookie = OTPreferenceKeys.InnerTubeCookieKey.get("")
            if !cookie.isEmpty {
                OTYouTube.cookie = cookie
                await fetchAccountInfo()
                Task { @MainActor [weak self] in
                    await self?.fetchAccountPlaylists(
                        failureMessage: "Failed to fetch playlists")
                }
            } else {
                accountName = "Guest"
                accountImageUrl = nil
                accountPlaylists = nil
                recomputeDerived()
            }
        }
    }

    private func fetchAccountInfo() async {
        switch await OTYouTube.accountInfo() {
        case .success(let info):
            accountName = info.name
            accountImageUrl = info.thumbnailUrl
        case .failure(let error):
            debugPrint("Failed to fetch account info: \(error)") // Timber.w
        }
    }

    /// YouTube.library("FEmusic_liked_playlists").completed()
    private func fetchAccountPlaylists(failureMessage: String) async {
        switch await OTYouTube.library(browseId: "FEmusic_liked_playlists") {
        case .success(let page):
            let items = await OTInnerTubeUtils.completeLibraryPage(
                items: page.items, continuation: page.continuation
            ) { continuation in
                switch await OTYouTube.libraryContinuation(
                    continuation: continuation) {
                case .success(let next):
                    return (items: next.items, continuation: next.continuation)
                case .failure:
                    return nil
                }
            }
            accountPlaylists = items.compactMap { item -> OTPagePlaylistItem? in
                if case .playlist(let playlist) = item, playlist.id != "SE" {
                    return playlist
                }
                return nil
            }
            recomputeDerived()
        case .failure(let error):
            debugPrint("\(failureMessage): \(error)") // Timber.w
        }
    }

    /// InnerTubeCookieKey collector body from init.
    private func processCookieChange(_ cookie: String?) async {
        if isProcessingAccountData { return }

        lastProcessedCookie = cookie
        isProcessingAccountData = true
        defer { self.isProcessingAccountData = false }

        do {
            let isLoggedIn = cookie.map {
                OTParseCookieString($0)["SAPISID"] != nil
            } ?? false
            let loginTransition = isLoggedIn && !wasLoggedIn
            wasLoggedIn = isLoggedIn

            if isLoggedIn, let cookie, !cookie.isEmpty {
                OTYouTube.cookie = cookie

                if loginTransition {
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        if OTPreferenceKeys.YtmSyncKey.get(true) {
                            await syncUtils.performFullSync()
                        }
                    }
                }

                try? await Task.sleep(nanoseconds: 100_000_000) // delay(100)

                await fetchAccountInfo()

                Task { @MainActor [weak self] in
                    await self?.fetchAccountPlaylists(
                        failureMessage: "Failed to fetch account playlists")
                }
            } else {
                accountName = "Guest"
                accountImageUrl = nil
                accountPlaylists = nil
                recomputeDerived()
            }
        }
    }
}

/// OTPageItem -> YTItem (OTSimilarRecommendation/OTPlaylistSuggestion store
/// the Models.swift YTItem; raw ids preserved inside each case).
private func otVM2YTItem(_ item: OTPageItem) -> YTItem {
    switch item {
    case .song(let song):
        return .song(SongItem(
            id: song.id, title: song.title,
            artists: song.artists.map { ArtistRef(id: $0.id, name: $0.name) },
            album: song.album.map { ArtistRef(id: $0.id, name: $0.name) },
            duration: song.duration,
            thumbnailURL: URL(string: song.thumbnail),
            explicit: song.explicit))
    case .album(let album):
        return .album(AlbumItem(
            id: album.browseId, title: album.title,
            artists: (album.artists ?? []).map {
                ArtistRef(id: $0.id, name: $0.name)
            },
            year: album.year,
            thumbnailURL: URL(string: album.thumbnail),
            explicit: album.explicit))
    case .playlist(let playlist):
        return .playlist(PlaylistItem(
            id: playlist.id, title: playlist.title,
            author: playlist.author.map { ArtistRef(id: $0.id, name: $0.name) },
            songCountText: playlist.songCountText,
            thumbnailURL: playlist.thumbnail.flatMap { URL(string: $0) },
            isEditable: playlist.isEditable))
    case .artist(let artist):
        return .artist(ArtistItem(
            id: artist.id, name: artist.title,
            thumbnailURL: artist.thumbnail.flatMap { URL(string: $0) },
            subscriberCountText: artist.subscriberCountText))
    }
}

/// YTItem -> OTPageItem (inverse of otVM2YTItem; fields YTItem does not
/// carry — endpoint/setVideoId/chart data — come back nil/false).
private func otVM2PageItem(_ item: YTItem) -> OTPageItem {
    switch item {
    case .song(let song):
        return .song(OTPageSongItem(
            id: song.id, title: song.title,
            artists: song.artists.map { OTPageArtist(name: $0.name, id: $0.id) },
            album: song.album.map { OTPageAlbum(name: $0.name, id: $0.id ?? "") },
            duration: song.duration,
            thumbnail: song.thumbnailURL?.absoluteString ?? "",
            explicit: song.explicit))
    case .album(let album):
        return .album(OTPageAlbumItem(
            browseId: album.id, playlistId: album.id, title: album.title,
            artists: album.artists.map { OTPageArtist(name: $0.name, id: $0.id) },
            year: album.year,
            thumbnail: album.thumbnailURL?.absoluteString ?? "",
            explicit: album.explicit))
    case .playlist(let playlist):
        return .playlist(OTPagePlaylistItem(
            id: playlist.id, title: playlist.title,
            author: playlist.author.map {
                OTPageArtist(name: $0.name, id: $0.id)
            },
            songCountText: playlist.songCountText,
            thumbnail: playlist.thumbnailURL?.absoluteString,
            playEndpoint: nil, shuffleEndpoint: nil, radioEndpoint: nil,
            isEditable: playlist.isEditable))
    case .artist(let artist):
        return .artist(OTPageArtistItem(
            id: artist.id, title: artist.name,
            thumbnail: artist.thumbnailURL?.absoluteString,
            shuffleEndpoint: nil, radioEndpoint: nil,
            subscriberCountText: artist.subscriberCountText))
    }
}

/// Raw (unprefixed) id inside a YTItem; YTItem.id itself is "s-"/"a-"/…
private func otVM2RawId(_ item: YTItem) -> String {
    switch item {
    case .song(let song): return song.id
    case .album(let album): return album.id
    case .artist(let artist): return artist.id
    case .playlist(let playlist): return playlist.id
    }
}

// MARK: - viewmodels/LibraryViewModels.kt (539 lines)
// dataStore filter/sort flows -> OTPreferenceKeys read in reload() +
// UserDefaults.didChangeNotification; database Flows -> OTDatabaseDao
// snapshots (reload() also public for DB-change refresh). SyncUtils ->
// OTUtilSyncManager, DownloadUtil -> OTDownloadUtil. Collator PRIMARY ->
// localizedStandardCompare (closest Foundation equivalent). DAO
// update(artist:artistPage:)/update(album:albumPage:artists:) take the
// Models.swift ArtistPage/AlbumPage, converted from OTArtistPage/
// OTAlbumPage below.

private func otVM2ObserveDefaults(
    _ handler: @escaping @MainActor () -> Void
) -> NSObjectProtocol {
    NotificationCenter.default.addObserver(
        forName: UserDefaults.didChangeNotification, object: nil, queue: .main
    ) { _ in
        Task { @MainActor in handler() }
    }
}

private func otVM2ArtistPage(_ page: OTArtistPage) -> ArtistPage {
    ArtistPage(
        artist: ArtistItem(
            id: page.artist.id, name: page.artist.title,
            thumbnailURL: page.artist.thumbnail.flatMap { URL(string: $0) },
            subscriberCountText: page.artist.subscriberCountText),
        sections: [],
        description: page.description)
}

private func otVM2AlbumPage(_ page: OTAlbumPage) -> AlbumPage {
    AlbumPage(
        album: AlbumItem(
            id: page.album.browseId, title: page.album.title,
            artists: (page.album.artists ?? []).map {
                ArtistRef(id: $0.id, name: $0.name)
            },
            year: page.album.year,
            thumbnailURL: URL(string: page.album.thumbnail),
            explicit: page.album.explicit),
        songs: page.songs.map { song in
            SongItem(
                id: song.id, title: song.title,
                artists: song.artists.map { ArtistRef(id: $0.id, name: $0.name) },
                album: song.album.map { ArtistRef(id: $0.id, name: $0.name) },
                duration: song.duration,
                thumbnailURL: URL(string: song.thumbnail),
                explicit: song.explicit)
        },
        description: nil)
}

// ──────────────────────────────────────────────────────────────────────────────
// LibrarySongsViewModel (sin cambios)
// ──────────────────────────────────────────────────────────────────────────────

@MainActor
final class OTLibrarySongsViewModel: ObservableObject {
    private let database: OTDatabaseDao
    private let downloadUtil: OTDownloadUtil
    private let syncUtils: OTUtilSyncManager
    private var prefObserver: NSObjectProtocol? = nil
    private var cancellables: Set<AnyCancellable> = []

    @Published private(set) var isRefreshing = false
    @Published private(set) var allSongs: [OTDBSong] = []

    init(
        database: OTDatabaseDao,
        downloadUtil: OTDownloadUtil,
        syncUtils: OTUtilSyncManager? = nil
    ) {
        self.database = database
        self.downloadUtil = downloadUtil
        self.syncUtils = syncUtils ?? OTUtilSyncManager(database: database)
        reload()
        prefObserver = otVM2ObserveDefaults { [weak self] in self?.reload() }
        downloadUtil.$downloads
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.reload() }
            }
            .store(in: &cancellables)
    }

    deinit {
        if let prefObserver { NotificationCenter.default.removeObserver(prefObserver) }
    }

    func reload() {
        let filter = OTSongFilter(
            rawValue: OTPreferenceKeys.SongFilterKey.get("LIKED")) ?? .liked
        let sortType = OTDBSongSortType(
            rawValue: OTPreferenceKeys.SongSortTypeKey.get("CREATE_DATE"))
            ?? .createDate
        let descending = OTPreferenceKeys.SongSortDescendingKey.get(true)
        let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
        let hideVideo = OTPreferenceKeys.HideVideoKey.get(false)

        switch filter {
        case .library:
            allSongs = database.songs(
                sortType: sortType, descending: descending, filterVideo: hideVideo)
                .filterExplicit(enabled: hideExplicit)
        case .liked:
            allSongs = database.likedSongs(
                sortType: sortType, descending: descending, filterVideo: hideVideo)
                .filterExplicit(enabled: hideExplicit)
        case .downloaded:
            let downloads = downloadUtil.downloads
            let filteredSongs = database.allSongs().filter {
                downloads[$0.id]?.state == .completed
            }
            let sorted: [OTDBSong]
            switch sortType {
            case .createDate:
                sorted = filteredSongs.sorted {
                    (downloads[$0.id]?.updateTimeMs ?? 0)
                        < (downloads[$1.id]?.updateTimeMs ?? 0)
                }
            case .name:
                sorted = filteredSongs.sorted { $0.song.title < $1.song.title }
            case .artist:
                // Collator PRIMARY over joined artist names.
                sorted = filteredSongs.sorted {
                    $0.artists.map(\.name).joined()
                        .localizedStandardCompare(
                            $1.artists.map(\.name).joined()) == .orderedAscending
                }
            case .playTime:
                sorted = filteredSongs.sorted {
                    $0.song.totalPlayTime < $1.song.totalPlayTime
                }
            }
            allSongs = sorted.otReversed(descending)
                .filterExplicit(enabled: hideExplicit)
        }
    }

    func refresh(filter: OTSongFilter) {
        if isRefreshing { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            isRefreshing = true
            switch filter {
            case .liked: await syncUtils.syncLikedSongs()
            case .library: await syncUtils.syncLibrarySongs()
            case .downloaded: break // Unit
            }
            isRefreshing = false
            reload()
        }
    }

    func syncLikedSongs() {
        refresh(filter: .liked)
    }

    func syncLibrarySongs() {
        refresh(filter: .library)
    }
}

@MainActor
final class OTLibraryArtistsViewModel: ObservableObject {
    private let database: OTDatabaseDao
    private let syncUtils: OTUtilSyncManager
    private var prefObserver: NSObjectProtocol? = nil
    private var fetchedArtistIds = Set<String>()

    @Published private(set) var isRefreshing = false
    @Published private(set) var allArtists: [OTDBArtist] = []

    init(database: OTDatabaseDao, syncUtils: OTUtilSyncManager? = nil) {
        self.database = database
        self.syncUtils = syncUtils ?? OTUtilSyncManager(database: database)
        reload()
        prefObserver = otVM2ObserveDefaults { [weak self] in self?.reload() }
    }

    deinit {
        if let prefObserver { NotificationCenter.default.removeObserver(prefObserver) }
    }

    func reload() {
        let filter = OTArtistFilter(
            rawValue: OTPreferenceKeys.ArtistFilterKey.get("LIKED")) ?? .liked
        let sortType = OTDBArtistSortType(
            rawValue: OTPreferenceKeys.ArtistSortTypeKey.get("CREATE_DATE"))
            ?? .createDate
        let descending = OTPreferenceKeys.ArtistSortDescendingKey.get(true)
        switch filter {
        case .library:
            allArtists = database.artists(sortType: sortType, descending: descending)
        case .liked:
            allArtists = database.artistsBookmarked(
                sortType: sortType, descending: descending)
        }
        fetchStaleArtists()
    }

    /// init collect: refresh artists with no thumbnail or >10 days stale,
    /// each id fetched at most once (fetchedArtistIds).
    private func fetchStaleArtists() {
        let stale = allArtists.map(\.artist).filter { artist in
            (artist.thumbnailUrl == nil
                || Date().timeIntervalSince(artist.lastUpdateTime)
                    > 10 * 24 * 60 * 60)
                && !fetchedArtistIds.contains(artist.id)
        }
        for artist in stale {
            fetchedArtistIds.insert(artist.id)
            Task { @MainActor [weak self] in
                guard let self else { return }
                if case .success(let artistPage) =
                    await OTYouTube.artist(browseId: artist.id) {
                    database.query { dao in
                        dao.update(
                            artist: artist,
                            artistPage: otVM2ArtistPage(artistPage))
                    }
                    reload()
                }
            }
        }
    }

    func refresh(filter: OTArtistFilter) {
        if filter != .liked { return }
        if isRefreshing { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            isRefreshing = true
            await syncUtils.syncArtistsSubscriptions()
            isRefreshing = false
            reload()
        }
    }

    func sync() {
        refresh(filter: .liked)
    }
}

@MainActor
final class OTLibraryAlbumsViewModel: ObservableObject {
    private let database: OTDatabaseDao
    private let downloadUtil: OTDownloadUtil
    private let syncUtils: OTUtilSyncManager
    private var prefObserver: NSObjectProtocol? = nil
    private var cancellables: Set<AnyCancellable> = []
    private var fetchedAlbumIds = Set<String>()

    @Published private(set) var isRefreshing = false
    @Published private(set) var allAlbums: [OTDBAlbum] = []

    init(
        database: OTDatabaseDao,
        downloadUtil: OTDownloadUtil,
        syncUtils: OTUtilSyncManager? = nil
    ) {
        self.database = database
        self.downloadUtil = downloadUtil
        self.syncUtils = syncUtils ?? OTUtilSyncManager(database: database)
        reload()
        prefObserver = otVM2ObserveDefaults { [weak self] in self?.reload() }
        downloadUtil.$downloads
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.reload() }
            }
            .store(in: &cancellables)
    }

    deinit {
        if let prefObserver { NotificationCenter.default.removeObserver(prefObserver) }
    }

    func reload() {
        let filter = OTAlbumFilter(
            rawValue: OTPreferenceKeys.AlbumFilterKey.get("LIKED")) ?? .liked
        let sortType = OTDBAlbumSortType(
            rawValue: OTPreferenceKeys.AlbumSortTypeKey.get("CREATE_DATE"))
            ?? .createDate
        let descending = OTPreferenceKeys.AlbumSortDescendingKey.get(true)
        let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
        let downloads = downloadUtil.downloads

        switch filter {
        case .downloaded:
            let downloadedAlbumIds = Array(Set(
                database.allSongs()
                    .filter { downloads[$0.id]?.state == .completed }
                    .compactMap { $0.song.albumId }))
            allAlbums = database.albumsByIds(
                ids: downloadedAlbumIds, sortType: sortType, descending: descending)
                .filterExplicitAlbums(enabled: hideExplicit)
        case .downloadedFull:
            var downloadedCountByAlbum: [String: Int] = [:]
            for song in database.allSongs()
            where downloads[song.id]?.state == .completed {
                if let albumId = song.song.albumId {
                    downloadedCountByAlbum[albumId, default: 0] += 1
                }
            }
            allAlbums = database.albumsByIds(
                ids: Array(downloadedCountByAlbum.keys),
                sortType: sortType, descending: descending)
                .filter { album in
                    let totalSongsInAlbum = album.album.songCount
                    let downloadedSongsCount =
                        downloadedCountByAlbum[album.album.id] ?? 0
                    return totalSongsInAlbum > 0
                        && downloadedSongsCount >= totalSongsInAlbum
                }
                .filterExplicitAlbums(enabled: hideExplicit)
        case .library:
            allAlbums = database.albums(sortType: sortType, descending: descending)
                .filterExplicitAlbums(enabled: hideExplicit)
        case .liked:
            allAlbums = database.albumsLiked(sortType: sortType, descending: descending)
                .filterExplicitAlbums(enabled: hideExplicit)
        }
        fetchEmptyAlbums()
    }

    /// init collect: fetch albums with songCount == 0 once each; delete on
    /// NOT_FOUND.
    private func fetchEmptyAlbums() {
        let empty = allAlbums.filter {
            $0.album.songCount == 0 && !fetchedAlbumIds.contains($0.album.id)
        }
        for album in empty {
            fetchedAlbumIds.insert(album.album.id)
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch await OTYouTube.album(browseId: album.id) {
                case .success(let albumPage):
                    database.query { dao in
                        dao.update(
                            album: album.album,
                            albumPage: otVM2AlbumPage(albumPage),
                            artists: album.artists)
                    }
                    reload()
                case .failure(let error):
                    OTUtils.reportException(error)
                    if error.localizedDescription.contains("NOT_FOUND") {
                        database.query { dao in dao.delete(album.album) }
                        reload()
                    }
                }
            }
        }
    }

    func refresh(filter: OTAlbumFilter) {
        if filter != .liked { return }
        if isRefreshing { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            isRefreshing = true
            await syncUtils.syncLikedAlbums()
            isRefreshing = false
            reload()
        }
    }

    func sync() {
        refresh(filter: .liked)
    }
}

@MainActor
final class OTLibraryPlaylistsViewModel: ObservableObject {
    private let database: OTDatabaseDao
    private let syncUtils: OTUtilSyncManager
    private var prefObserver: NSObjectProtocol? = nil

    @Published private(set) var allPlaylists: [OTPlaylist] = []
    @Published private(set) var isRefreshing = false
    @Published private(set) var topValue: String = "50"

    init(database: OTDatabaseDao, syncUtils: OTUtilSyncManager? = nil) {
        self.database = database
        self.syncUtils = syncUtils ?? OTUtilSyncManager(database: database)
        reload()
        prefObserver = otVM2ObserveDefaults { [weak self] in self?.reload() }
    }

    deinit {
        if let prefObserver { NotificationCenter.default.removeObserver(prefObserver) }
    }

    func reload() {
        let sortType = OTDBPlaylistSortType(
            rawValue: OTPreferenceKeys.PlaylistSortTypeKey.get("CUSTOM")) ?? .custom
        let descending = OTPreferenceKeys.PlaylistSortDescendingKey.get(true)
        allPlaylists = database.playlists(sortType: sortType, descending: descending)
        topValue = OTPreferenceKeys.TopSize.get("50")
    }

    func sync() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            isRefreshing = true
            await syncUtils.syncSavedPlaylists()
            await syncUtils.syncAutoSyncPlaylists()
            isRefreshing = false
            reload()
        }
    }
}

@MainActor
final class OTArtistSongsViewModel: ObservableObject {
    private let database: OTDatabaseDao
    private let artistId: String
    private var prefObserver: NSObjectProtocol? = nil

    @Published private(set) var artist: OTDBArtist? = nil
    @Published private(set) var songs: [OTDBSong] = []

    init(artistId: String, database: OTDatabaseDao) {
        self.artistId = artistId
        self.database = database
        reload()
        prefObserver = otVM2ObserveDefaults { [weak self] in self?.reload() }
    }

    deinit {
        if let prefObserver { NotificationCenter.default.removeObserver(prefObserver) }
    }

    func reload() {
        artist = database.artist(id: artistId)
        let sortType = OTArtistSongSortType(
            rawValue: OTPreferenceKeys.ArtistSongSortTypeKey.get("CREATE_DATE"))
            ?? .createDate
        let descending = OTPreferenceKeys.ArtistSongSortDescendingKey.get(true)
        let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
        songs = database.artistSongs(
            artistId: artistId, sortType: sortType, descending: descending)
            .filterExplicit(enabled: hideExplicit)
    }
}

@MainActor
final class OTLibraryMixViewModel: ObservableObject {
    private let database: OTDatabaseDao
    private let syncUtils: OTUtilSyncManager
    private var prefObserver: NSObjectProtocol? = nil
    // Kotlin collect loops have no fetched-set here; these guard the
    // snapshot reload() from refetching the same id repeatedly.
    private var fetchedAlbumIds = Set<String>()
    private var fetchedArtistIds = Set<String>()

    // ── Estado de refresco ──────────────────────────────────────────────────
    @Published private(set) var isRefreshing = false
    // ── Top Value (para "My Top N") ─────────────────────────────────────────
    @Published private(set) var topValue: String = "50"
    // ── Canción más reproducida ─────────────────────────────────────────────
    @Published private(set) var mostPlayedSong: OTDBSong? = nil
    // ── Artistas (bookmarked) ──────────────────────────────────────────────
    @Published var artists: [OTDBArtist] = []
    // ── Álbumes (bookmarked) ────────────────────────────────────────────────
    @Published var albums: [OTDBAlbum] = []
    // ── Playlists ────────────────────────────────────────────────────────────
    @Published var playlists: [OTPlaylist] = []

    init(database: OTDatabaseDao, syncUtils: OTUtilSyncManager? = nil) {
        self.database = database
        self.syncUtils = syncUtils ?? OTUtilSyncManager(database: database)
        reload()
        prefObserver = otVM2ObserveDefaults { [weak self] in self?.reload() }
    }

    deinit {
        if let prefObserver { NotificationCenter.default.removeObserver(prefObserver) }
    }

    func reload() {
        topValue = OTPreferenceKeys.TopSize.get("50")
        let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
        let song = database.mostPlayedSong()
        mostPlayedSong = (hideExplicit && song?.song.explicit == true) ? nil : song
        artists = database.artistsBookmarked(sortType: .createDate, descending: true)
        albums = database.albumsLiked(sortType: .createDate, descending: true)
            .filterExplicitAlbums(enabled: hideExplicit)
        let sortType = OTDBPlaylistSortType(
            rawValue: OTPreferenceKeys.PlaylistSortTypeKey.get("CUSTOM")) ?? .custom
        let descending = OTPreferenceKeys.PlaylistSortDescendingKey.get(true)
        playlists = database.playlists(sortType: sortType, descending: descending)
        fetchEmptyAlbums()
        fetchStaleArtists()
    }

    // ── Sincronización completa ─────────────────────────────────────────────
    func syncAllLibrary() {
        if isRefreshing { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            isRefreshing = true
            await syncUtils.performFullSync()
            isRefreshing = false
            reload()
        }
    }

    // ── Inicialización: actualizar metadatos de álbumes y artistas ─────────
    private func fetchEmptyAlbums() {
        for album in albums where album.album.songCount == 0
            && !fetchedAlbumIds.contains(album.album.id) {
            fetchedAlbumIds.insert(album.album.id)
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch await OTYouTube.album(browseId: album.id) {
                case .success(let albumPage):
                    database.query { dao in
                        dao.update(
                            album: album.album,
                            albumPage: otVM2AlbumPage(albumPage),
                            artists: album.artists)
                    }
                    reload()
                case .failure(let error):
                    OTUtils.reportException(error)
                    if error.localizedDescription.contains("NOT_FOUND") {
                        database.query { dao in dao.delete(album.album) }
                        reload()
                    }
                }
            }
        }
    }

    private func fetchStaleArtists() {
        for artist in artists.map(\.artist) where
            (artist.thumbnailUrl == nil
                || Date().timeIntervalSince(artist.lastUpdateTime)
                    > 10 * 24 * 60 * 60)
            && !fetchedArtistIds.contains(artist.id) {
            fetchedArtistIds.insert(artist.id)
            Task { @MainActor [weak self] in
                guard let self else { return }
                if case .success(let artistPage) =
                    await OTYouTube.artist(browseId: artist.id) {
                    database.query { dao in
                        dao.update(
                            artist: artist,
                            artistPage: otVM2ArtistPage(artistPage))
                    }
                    reload()
                }
            }
        }
    }
}

@MainActor
final class OTLibraryViewModel: ObservableObject {
    @Published var filter: OTLibraryFilter = .library

    init() {}
}

// MARK: - viewmodels/LocalPlaylistViewModel.kt (558 lines)
// SavedStateHandle playlistId -> init param. database.playlist/
// playlistSongs Flows + dataStore sort prefs -> snapshot reload() +
// UserDefaults.didChangeNotification. PlaylistSong -> OTPlaylistSong
// (map.id -> map.rowId, SwiftData has no autogenerated id), Playlist ->
// OTPlaylist, SongItem -> OTPageSongItem, YTItem -> OTPageItem for search
// results / YTItem inside OTPlaylistSuggestion (converted), SearchResult
// -> OTSearchResult, PlaylistSuggestion(Query/Page) -> OTPlaylist-
// Suggestion(Query/Page), PlaylistSuggestionQueryBuilder ->
// OTUtilPlaylistSuggestionQueryBuilder, SyncUtils -> OTUtilSyncManager.
// Mutex/Semaphore(4) -> small actors below. Collator PRIMARY ->
// localizedStandardCompare.

private actor OTVM2AsyncMutex {
    private var locked = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func lock() async {
        if !locked {
            locked = true
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    func unlock() {
        if waiters.isEmpty {
            locked = false
        } else {
            waiters.removeFirst().resume()
        }
    }

    func withLock(_ body: @MainActor () async -> Void) async {
        await lock()
        await body()
        unlock()
    }
}

private actor OTVM2AsyncSemaphore {
    private var permits: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(permits: Int) { self.permits = permits }

    func acquire() async {
        if permits > 0 {
            permits -= 1
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        if waiters.isEmpty {
            permits += 1
        } else {
            waiters.removeFirst().resume()
        }
    }
}

@MainActor
final class OTLocalPlaylistViewModel: ObservableObject {
    let playlistId: String
    private let database: OTDatabaseDao
    private let syncUtils: OTUtilSyncManager
    private var prefObserver: NSObjectProtocol? = nil

    @Published private(set) var playlist: OTPlaylist? = nil
    @Published private(set) var playlistSongs: [OTPlaylistSong] = []

    @Published private(set) var viewCounts: [String: Int] = [:]
    private var viewCountsInFlight = Set<String>()
    private let viewCountsSemaphore = OTVM2AsyncSemaphore(permits: 4)

    // Playlist Suggestions State
    private var playlistSuggestionsRaw: OTPlaylistSuggestion? = nil
    /// combine(playlistSuggestionsRaw, playlistSongs): drop songs already in
    /// the playlist, take(10).
    @Published private(set) var playlistSuggestions: OTPlaylistSuggestion? = nil

    @Published private(set) var isLoadingSuggestions = false

    private var suggestionQueries: [OTPlaylistSuggestionQuery] = []
    private var currentSuggestionQueryIndex = 0
    private var suggestionsCacheTimestamp: Int64 = 0
    private var suggestedSongIds = Set<String>()

    // Mutex to prevent concurrent suggestion loading
    private let suggestionLoadMutex = OTVM2AsyncMutex()

    // Cache for current suggestion page
    private var currentSuggestionPage: OTPlaylistSuggestionPage? = nil

    @Published private(set) var isRefreshing = false

    private var consecutiveEmptyLoads = 0
    private var lastAutoRefreshSignature: String? = nil
    private var didNormalizePositions = false

    init(
        playlistId: String,
        database: OTDatabaseDao,
        syncUtils: OTUtilSyncManager? = nil
    ) {
        self.playlistId = playlistId
        self.database = database
        self.syncUtils = syncUtils ?? OTUtilSyncManager(database: database)
        reload()
        prefObserver = otVM2ObserveDefaults { [weak self] in self?.reload() }
    }

    deinit {
        if let prefObserver { NotificationCenter.default.removeObserver(prefObserver) }
    }

    /// playlist + playlistSongs snapshot; also drives the init collectors:
    /// position normalization (once), view-count prefetch, suggestion
    /// auto-load.
    func reload() {
        playlist = database.playlist(playlistId: playlistId)

        let sortType = OTPlaylistSongSortType(
            rawValue: OTPreferenceKeys.PlaylistSongSortTypeKey.get("CUSTOM"))
            ?? .custom
        let sortDescending =
            OTPreferenceKeys.PlaylistSongSortDescendingKey.get(true)
        let songs = database.playlistSongs(playlistId: playlistId)
        let sorted: [OTPlaylistSong]
        switch sortType {
        case .custom:
            sorted = songs
        case .createDate:
            sorted = songs.sorted { $0.map.rowId < $1.map.rowId }
        case .name:
            sorted = songs.sorted { $0.song.song.title < $1.song.song.title }
        case .artist:
            let byArtist = songs.sorted {
                $0.song.artists.map(\.name).joined()
                    .localizedStandardCompare(
                        $1.song.artists.map(\.name).joined()) == .orderedAscending
            }
            // .groupBy { it.song.album?.title } (insertion-ordered) then
            // each album group sorted by joined artist names.
            var groupOrder: [String?] = []
            var groups: [String?: [OTPlaylistSong]] = [:]
            for song in byArtist {
                let key = song.song.album?.title
                if groups[key] == nil { groupOrder.append(key) }
                groups[key, default: []].append(song)
            }
            sorted = groupOrder.flatMap { key in
                (groups[key] ?? []).sorted {
                    $0.song.artists.map(\.name).joined()
                        < $1.song.artists.map(\.name).joined()
                }
            }
        case .playTime:
            sorted = songs.sorted {
                $0.song.song.totalPlayTime < $1.song.song.totalPlayTime
            }
        }
        playlistSongs = sorted.otReversed(
            sortDescending && sortType != .custom)

        if !didNormalizePositions {
            didNormalizePositions = true
            let byPosition = playlistSongs.sorted {
                ($0.map.position, $0.map.rowId) < ($1.map.position, $1.map.rowId)
            }
            database.transaction { dao in
                for (index, playlistSong) in byPosition.enumerated()
                where playlistSong.map.position != index {
                    playlistSong.map.position = index
                    dao.update(playlistSong.map)
                }
            }
        }

        prefetchViewCounts(
            playlistSongs
                .filter { !$0.song.song.isLocal }
                .map { $0.song.id })

        recomputePlaylistSuggestions()

        // Auto-load suggestions when playlist or songs change
        if playlist != nil {
            loadPlaylistSuggestions()
        }
    }

    private func recomputePlaylistSuggestions() {
        guard var suggestions = playlistSuggestionsRaw else {
            playlistSuggestions = nil
            return
        }
        let songIds = Set(playlistSongs.map { $0.song.id })
        suggestions.items = Array(
            suggestions.items
                .filter { !songIds.contains(otVM2RawId($0)) }
                .prefix(10))
        playlistSuggestions = suggestions
        checkAutoRefreshSuggestions()
    }

    /// Auto-refresh suggestions when they become empty (max 3 consecutive).
    private func checkAutoRefreshSuggestions() {
        guard let suggestions = playlistSuggestions else { return }
        let signature =
            "\(suggestions.items.map(otVM2RawId).joined(separator: ","))|\(suggestions.hasMore)"
        if signature == lastAutoRefreshSignature { return }
        lastAutoRefreshSignature = signature
        if suggestions.items.isEmpty && suggestions.hasMore
            && !isLoadingSuggestions {
            if consecutiveEmptyLoads < 3 {
                consecutiveEmptyLoads += 1
                loadMoreSuggestions()
            }
        } else if !suggestions.items.isEmpty {
            consecutiveEmptyLoads = 0
        }
    }

    private func prefetchViewCounts(_ videoIds: [String]) {
        var seen = Set<String>()
        let uniqueIds = videoIds.filter {
            !$0.trimmingCharacters(in: .whitespaces).isEmpty
                && seen.insert($0).inserted
        }
        if uniqueIds.isEmpty { return }

        // viewCountsMutex guard: skip ids already counted or in flight.
        let toFetch = uniqueIds.filter {
            viewCounts[$0] == nil && !viewCountsInFlight.contains($0)
        }
        if toFetch.isEmpty { return }
        viewCountsInFlight.formUnion(toFetch)
        let semaphore = viewCountsSemaphore
        Task { @MainActor [weak self] in
            await withTaskGroup(of: (String, Int?).self) { group in
                for videoId in toFetch {
                    group.addTask {
                        await semaphore.acquire()
                        let count = try? await OTYouTube.getMediaInfo(
                            videoId: videoId).get().viewCount
                        await semaphore.release()
                        return (videoId, count ?? nil)
                    }
                }
                for await (videoId, count) in group {
                    guard let self else { continue }
                    if let count, count >= 0 {
                        viewCounts[videoId] = count
                    }
                    viewCountsInFlight.remove(videoId)
                }
            }
        }
    }

    func refresh() {
        if isRefreshing { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            isRefreshing = true
            if let p = playlist, let browseId = p.playlist.browseId {
                await syncUtils.syncPlaylistNow(
                    browseId: browseId, playlistId: playlistId)
            }
            isRefreshing = false
            reload()
        }
    }

    // Playlist Suggestions Functions

    func loadPlaylistSuggestions(forceReset: Bool = false) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await suggestionLoadMutex.withLock { @MainActor [weak self] in
                guard let self else { return }
                let currentSongs = playlistSongs
                guard let currentPlaylist = playlist else { return }

                let shouldRefresh = forceReset
                    || OTUtilPlaylistSuggestionQueryBuilder
                        .shouldRefreshSuggestions(
                            lastTimestamp: suggestionsCacheTimestamp)

                if !shouldRefresh && playlistSuggestionsRaw != nil {
                    return // Use cached suggestions
                }

                isLoadingSuggestions = true
                defer { self.isLoadingSuggestions = false }

                // Clear state for refresh
                playlistSuggestionsRaw = nil
                recomputePlaylistSuggestions()
                currentSuggestionQueryIndex = 0
                // Keep previously suggested IDs to avoid showing them again
                // on refresh but ensure songs already in playlist are
                // always included in the filter
                suggestedSongIds.formUnion(currentSongs.map { $0.song.id })
                suggestionsCacheTimestamp = 0
                currentSuggestionPage = nil

                // Build suggestion queries
                let queries = OTUtilPlaylistSuggestionQueryBuilder
                    .buildSuggestionQueries(
                        playlistName: currentPlaylist.playlist.name,
                        playlistSongs: currentSongs)
                suggestionQueries = queries
                suggestionsCacheTimestamp =
                    Int64(Date().timeIntervalSince1970 * 1000)

                if queries.isEmpty {
                    playlistSuggestionsRaw = OTPlaylistSuggestion(
                        items: [], continuation: nil, currentQueryIndex: 0,
                        totalQueries: 0, query: "", hasMore: false)
                    recomputePlaylistSuggestions()
                    return
                }

                // Load first page of suggestions
                await loadNextSuggestionPage()
            }
        }
    }

    func loadMoreSuggestions() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await suggestionLoadMutex.withLock { @MainActor [weak self] in
                guard let self else { return }
                if isLoadingSuggestions { return }

                guard let currentSuggestions = playlistSuggestionsRaw else {
                    return
                }
                let queries = suggestionQueries

                defer { self.isLoadingSuggestions = false }
                // If we have a continuation, load more from current query
                if let continuation = currentSuggestionPage?.continuation {
                    isLoadingSuggestions = true
                    await loadMoreFromContinuation(continuation)
                    return
                }

                // Otherwise, move to next query
                let nextIndex = currentSuggestionQueryIndex + 1
                if nextIndex < queries.count {
                    isLoadingSuggestions = true
                    currentSuggestionQueryIndex = nextIndex
                    await loadNextSuggestionPage()
                } else {
                    // No more queries and no continuation
                    var copy = currentSuggestions
                    copy.hasMore = false
                    playlistSuggestionsRaw = copy
                    recomputePlaylistSuggestions()
                }
            }
        }
    }

    func resetAndLoadPlaylistSuggestions() {
        loadPlaylistSuggestions(forceReset: true)
    }

    /// Mark a suggested song as added to prevent it from appearing again
    func markSuggestionAsAdded(songId: String) {
        suggestedSongIds.insert(songId)

        // Also remove from current suggestions list
        if var currentSuggestions = playlistSuggestionsRaw {
            currentSuggestions.items = currentSuggestions.items.filter {
                otVM2RawId($0) != songId
            }
            playlistSuggestionsRaw = currentSuggestions
            recomputePlaylistSuggestions()
        }
    }

    func addSongToPlaylist(song: OTPageSongItem, browseId: String?) async -> Bool {
        if let browseId {
            // Add to YouTube playlist
            _ = await OTYouTube.addToPlaylist(
                playlistId: browseId, videoId: song.id)
        }

        let added = await database.withTransaction { @MainActor dao -> Bool in
            // Ensure playlist exists in local database (it should, but
            // just in case)
            if dao.playlist(playlistId: playlistId) == nil {
                // If not found, we can't add to it. This might happen if
                // it's a special playlist that hasn't been created yet.
                if playlistId == OTPlaylistEntity.LIKED_PLAYLIST_ID {
                    dao.insert(OTPlaylistEntity(
                        id: playlistId,
                        name: "Liked songs", // R.string.liked_songs
                        isEditable: false,
                        bookmarkedAt: Date()))
                } else {
                    return false
                }
            }

            // First, ensure the song and its artists are in the database
            // (SongItem.toMediaMetadata, thumbnail resized 544x544)
            dao.insert(mediaMetadata: OTDBMediaMetadata(
                id: song.id, title: song.title,
                artists: song.artists.map {
                    OTDBMediaMetadata.Artist(
                        id: $0.id, name: $0.name, thumbnailUrl: nil)
                },
                duration: song.duration ?? OTDBMediaMetadata.UNKNOWN_DURATION,
                thumbnailUrl: OTResizeThumbnail(song.thumbnail, 544, 544),
                album: song.album.map {
                    OTDBMediaMetadata.Album(id: $0.id, title: $0.name)
                },
                setVideoId: song.setVideoId,
                explicit: song.explicit))

            // Add to local playlist
            let maxPosition = dao.maxPlaylistSongPosition(playlistId: playlistId)
            let position = (maxPosition ?? -1) + 1
            dao.insert(OTPlaylistSongMap(
                playlistId: playlistId, songId: song.id,
                position: position, setVideoId: nil))
            return true
        }

        if !added {
            return false
        }

        // Update suggested song IDs to avoid duplicates
        suggestedSongIds.insert(song.id)
        reload()
        return true
    }

    private func loadNextSuggestionPage() async {
        let queries = suggestionQueries
        let currentIndex = currentSuggestionQueryIndex

        if currentIndex >= queries.count { return }

        let currentQuery = queries[currentIndex]

        guard let result = try? await OTYouTube.search(
            query: currentQuery.query,
            filter: OTYouTube.SearchFilter.FILTER_SONG).get()
        else { return }

        let filteredItems = Array(
            filterSuggestionItems(result.items).shuffled().prefix(10))

        // If we got no new items after filtering, try to load more if
        // available
        if filteredItems.isEmpty
            && (result.continuation != nil || currentIndex < queries.count - 1) {
            if let continuationValue = result.continuation {
                await loadMoreFromContinuation(continuationValue)
            } else {
                currentSuggestionQueryIndex = currentIndex + 1
                await loadNextSuggestionPage()
            }
            return
        }

        currentSuggestionPage = OTPlaylistSuggestionPage(
            items: filteredItems.map(otVM2YTItem),
            continuation: result.continuation)

        // Update suggested song IDs to avoid duplicates
        suggestedSongIds.formUnion(filteredItems.map { $0.id })

        // Update suggestions state
        let newSuggestions = (playlistSuggestionsRaw?.items ?? [])
            + filteredItems.map(otVM2YTItem)

        playlistSuggestionsRaw = OTPlaylistSuggestion(
            items: newSuggestions,
            continuation: result.continuation,
            currentQueryIndex: currentIndex,
            totalQueries: queries.count,
            query: currentQuery.query,
            hasMore: result.continuation != nil
                || currentIndex < queries.count - 1)
        recomputePlaylistSuggestions()
    }

    private func loadMoreFromContinuation(_ continuation: String) async {
        guard let result = try? await OTYouTube.searchContinuation(
            continuation: continuation).get()
        else { return }

        let filteredItems = Array(
            filterSuggestionItems(result.items).shuffled().prefix(10))

        // If we got no new items after filtering, try to move to next
        // query if available
        if filteredItems.isEmpty {
            let queries = suggestionQueries
            let currentIndex = currentSuggestionQueryIndex

            if let continuationValue = result.continuation {
                await loadMoreFromContinuation(continuationValue)
            } else if currentIndex < queries.count - 1 {
                currentSuggestionQueryIndex = currentIndex + 1
                await loadNextSuggestionPage()
            } else if var currentSuggestions = playlistSuggestionsRaw {
                // No more items and no more queries
                currentSuggestions.hasMore = false
                playlistSuggestionsRaw = currentSuggestions
                recomputePlaylistSuggestions()
            }
            return
        }

        currentSuggestionPage = OTPlaylistSuggestionPage(
            items: filteredItems.map(otVM2YTItem),
            continuation: result.continuation)

        // Update suggested song IDs to avoid duplicates
        suggestedSongIds.formUnion(filteredItems.map { $0.id })

        // Update suggestions state
        if var currentSuggestions = playlistSuggestionsRaw {
            currentSuggestions.items += filteredItems.map(otVM2YTItem)
            currentSuggestions.continuation = result.continuation
            currentSuggestions.hasMore = result.continuation != nil
                || currentSuggestions.currentQueryIndex
                    < suggestionQueries.count - 1
            playlistSuggestionsRaw = currentSuggestions
        } else {
            playlistSuggestionsRaw = OTPlaylistSuggestion(
                items: filteredItems.map(otVM2YTItem),
                continuation: result.continuation,
                currentQueryIndex: currentSuggestionQueryIndex,
                totalQueries: suggestionQueries.count,
                query: suggestionQueries.indices
                    .contains(currentSuggestionQueryIndex)
                    ? suggestionQueries[currentSuggestionQueryIndex].query : "",
                hasMore: result.continuation != nil
                    || currentSuggestionQueryIndex
                        < suggestionQueries.count - 1)
        }
        recomputePlaylistSuggestions()
    }

    private func filterSuggestionItems(_ items: [OTPageItem]) -> [OTPageItem] {
        let hideExplicit = OTPreferenceKeys.HideExplicitKey.get(false)
        let hideVideos = OTPreferenceKeys.HideVideoKey.get(false)

        var filteredItems = items.filter { item in
            !suggestedSongIds.contains(item.id)
        }

        if hideExplicit {
            filteredItems = filteredItems.filterExplicit()
        }

        if hideVideos {
            filteredItems = filteredItems.filterVideo()
        }
        return filteredItems
    }
}

// MARK: - viewmodels/MoodAndGenresViewModel.kt (38 lines)
// Kotlin: @HiltViewModel ViewModel + viewModelScope.launch +
// MutableStateFlow<List<MoodAndGenres.Item>?> -> @MainActor ObservableObject +
// Task + @Published (nil until loaded, exactly like the StateFlow initial null).

@MainActor
final class OTMoodAndGenresViewModel: ObservableObject {
    @Published private(set) var moodAndGenres: [OTMoodAndGenres.Item]? = nil

    init() {
        Task {
            switch await OTYouTube.explore() {
            case .success(let page):
                moodAndGenres = page.moodAndGenres
            case .failure(let error):
                OTUtils.reportException(error)
            }
        }
    }
}

// MARK: - viewmodels/NewReleaseViewModel.kt (113 lines)
// Kotlin: Context (DataStore prefs) + MusicDatabase injected ->
// OTPreferenceKeys (UserDefaults) + OTDatabaseDao. Dispatchers.IO launch ->
// Task; the DAO is @MainActor (SwiftData ModelContext), so the artist fetch
// hops to the main actor while the network call stays off it.

/// Kotlin: sealed interface NewReleaseUiState
/// (Loading / Success(albums) / Empty / Error(throwable)).
enum OTNewReleaseUiState {
    case loading
    case success([OTPageAlbumItem])
    case empty
    case error(Error?)
}

@MainActor
final class OTNewReleaseViewModel: ObservableObject {
    private let database: OTDatabaseDao

    @Published private(set) var newReleaseAlbums: [OTPageAlbumItem] = []
    @Published private(set) var uiState: OTNewReleaseUiState = .loading

    // Derived flows — sin tocar la lógica existente
    // Kotlin: _newReleaseAlbums.map { it.filter { releaseType == ... } }
    // -> computed properties over the same @Published list (same values,
    // re-derived on every change exactly like the mapped flows).
    var albums: [OTPageAlbumItem] {
        newReleaseAlbums.filter { $0.releaseType == .album }
    }
    var singles: [OTPageAlbumItem] {
        newReleaseAlbums.filter { $0.releaseType == .single }
    }
    var eps: [OTPageAlbumItem] {
        newReleaseAlbums.filter { $0.releaseType == .ep }
    }

    init(database: OTDatabaseDao) {
        self.database = database
        load()
    }

    func retry() {
        load()
    }

    private func load() {
        Task {
            uiState = .loading
            do {
                let albums = try await OTYouTube.newReleaseAlbums().get()
                var artists: [Int: String] = [:]
                var favouriteArtists: [Int: String] = [:]
                // Kotlin: database.allArtistsByPlayTime().first()
                // -> synchronous DAO snapshot (Flow -> [OTDBArtist]).
                let list = database.allArtistsByPlayTime()
                var favIndex = 0
                for (artistsIndex, artist) in list.enumerated() {
                    artists[artistsIndex] = artist.id
                    if artist.artist.bookmarkedAt != nil {
                        favouriteArtists[favIndex] = artist.id
                        favIndex += 1
                    }
                }
                let filtered = albums
                    .sorted { lhs, rhs in
                        firstArtistKey(lhs, artists: artists,
                                       favouriteArtists: favouriteArtists)
                            < firstArtistKey(rhs, artists: artists,
                                             favouriteArtists: favouriteArtists)
                    }
                    .otVm3FilterExplicit(
                        enabled: OTPreferenceKeys.HideExplicitKey.get(false))
                    .otVm3FilterVideo(
                        enabled: OTPreferenceKeys.HideVideoKey.get(false))
                newReleaseAlbums = filtered
                uiState = filtered.isEmpty ? .empty : .success(filtered)
            } catch {
                OTUtils.reportException(error)
                uiState = .error(error)
            }
        }
    }

    /// Kotlin sortedBy key: first artist id that resolves to a favourite
    /// index (preferred) or an all-artists index, else Int.MAX_VALUE.
    /// (Swift sorted(by:) is stable, like Kotlin sortedBy.)
    private func firstArtistKey(_ album: OTPageAlbumItem,
                                artists: [Int: String],
                                favouriteArtists: [Int: String]) -> Int {
        let artistIds = (album.artists ?? []).compactMap { $0.id }
        for artistId in artistIds {
            let key: Int?
            if favouriteArtists.values.contains(artistId) {
                key = favouriteArtists.first { $0.value == artistId }?.key
            } else {
                key = artists.first { $0.value == artistId }?.key
            }
            if let key { return key }
        }
        return Int.max
    }
}

// YTItem.kt filterExplicit/filterVideo for [AlbumItem]: there is no
// [OTPageAlbumItem] overload in Pages.swift (only [OTPageItem]), so the
// same two rules are applied here — explicit albums drop when enabled;
// filterVideo only ever drops SongItems (OMV/UGC), albums pass through.
private extension Array where Element == OTPageAlbumItem {
    func otVm3FilterExplicit(enabled: Bool) -> [OTPageAlbumItem] {
        enabled ? filter { !$0.explicit } : self
    }
    func otVm3FilterVideo(enabled: Bool) -> [OTPageAlbumItem] {
        self
    }
}

// MARK: - viewmodels/OnlinePlaylistViewModel.kt (178 lines)
// Kotlin: SavedStateHandle["playlistId"] -> init parameter; MusicDatabase
// Flow playlistByBrowseId -> DAO snapshot refreshed on load (SwiftData has
// no Flow; call refreshDbPlaylist() after bookmark changes).
// YouTube.playlist(...).completed() -> OTYouTube.playlist + the
// completePlaylistPage paging helper (InnerTubeCore.swift, same guards:
// max 50 requests, repeated-continuation stop, 2 empty pages stop), which
// returns all songs with songsContinuation/continuation nilled, as Kotlin.
// Mutex -> @MainActor isolation; Semaphore(4) -> ViewCountsSemaphore below.

@MainActor
final class OTOnlinePlaylistViewModel: ObservableObject {
    private let playlistId: String
    private let database: OTDatabaseDao

    @Published private(set) var playlist: OTPagePlaylistItem? = nil
    @Published private(set) var playlistSongs: [OTPageSongItem] = []
    @Published private(set) var isLoading = true
    @Published private(set) var isRefreshing = false
    @Published private(set) var error: String? = nil
    @Published private(set) var isLoadingMore = false
    @Published private(set) var dbPlaylist: OTPlaylist? = nil
    @Published private(set) var viewCounts: [String: Int] = [:]

    private var viewCountsInFlight: Set<String> = []
    private let viewCountsSemaphore = ViewCountsSemaphore(permits: 4)

    private(set) var continuation: String? = nil

    init(playlistId: String, database: OTDatabaseDao) {
        self.playlistId = playlistId
        self.database = database
        // Kotlin: dbPlaylist = database.playlistByBrowseId(playlistId)
        //     .stateIn(viewModelScope, SharingStarted.Lazily, null)
        dbPlaylist = database.playlistByBrowseId(browseId: playlistId)
        load(initial: true)
    }

    /// Re-read the local playlist row (the Kotlin Flow emits on DB change;
    /// the SwiftData DAO is a snapshot, so callers refresh explicitly).
    func refreshDbPlaylist() {
        dbPlaylist = database.playlistByBrowseId(browseId: playlistId)
    }

    func refresh() {
        load(initial: false)
    }

    func loadMoreSongs() {
        if isLoadingMore { return } // Prevent multiple concurrent requests

        guard let continuation else { return }
        Task {
            isLoadingMore = true
            switch await OTYouTube.playlistContinuation(
                continuation: continuation) {
            case .success(let playlistContinuationPage):
                var currentSongs = playlistSongs
                currentSongs.append(contentsOf: playlistContinuationPage.songs)
                playlistSongs = currentSongs.otVm3DistinctById()
                self.continuation = playlistContinuationPage.continuation
                prefetchViewCounts(
                    playlistContinuationPage.songs.map { $0.id })
                isLoadingMore = false
            case .failure(let throwable):
                isLoadingMore = false
                OTUtils.reportException(throwable)
            }
        }
    }

    func retry() {
        load(initial: true)
    }

    private func load(initial: Bool) {
        if initial {
            if isLoading && playlist != nil { return }
        } else {
            if isRefreshing || isLoading { return }
        }

        Task {
            if initial {
                isLoading = true
            } else {
                isRefreshing = true
            }

            error = nil

            switch await completedPlaylist() {
            case .success(let playlistPage):
                playlist = playlistPage.playlist
                playlistSongs = playlistPage.songs.otVm3DistinctById()
                continuation = playlistPage.songsContinuation
                prefetchViewCounts(playlistPage.songs.map { $0.id })
                refreshDbPlaylist()
            case .failure(let throwable):
                error = (throwable as? OTYouTube.OTYouTubeError)?.message
                    ?? throwable.localizedDescription
                if error?.isEmpty == true { error = "Failed to load playlist" }
                OTUtils.reportException(throwable)
            }

            if initial {
                isLoading = false
            } else {
                isRefreshing = false
            }
        }
    }

    /// Kotlin: YouTube.playlist(playlistId).completed()
    /// (innertube/utils/Utils.kt Result<PlaylistPage>.completed()).
    private func completedPlaylist() async -> Result<OTPlaylistPage, Error> {
        switch await OTYouTube.playlist(playlistId: playlistId) {
        case .failure(let error):
            return .failure(error)
        case .success(var page):
            page.songs = await OTInnerTubeUtils.completePlaylistPage(
                songs: page.songs,
                songsContinuation: page.songsContinuation,
                continuation: page.continuation
            ) { continuation in
                guard case .success(let next) = await OTYouTube
                    .playlistContinuation(continuation: continuation)
                else { return nil }
                return (songs: next.songs, continuation: next.continuation)
            }
            page.songsContinuation = nil
            page.continuation = nil
            return .success(page)
        }
    }

    private func prefetchViewCounts(_ videoIds: [String]) {
        // Kotlin: videoIds.distinct().filter { it.isNotBlank() }
        var seen: Set<String> = []
        let uniqueIds = videoIds.filter {
            seen.insert($0).inserted
                && !$0.trimmingCharacters(in: .whitespaces).isEmpty
        }
        if uniqueIds.isEmpty { return }

        Task {
            await withTaskGroup(of: Void.self) { group in
                for videoId in uniqueIds {
                    group.addTask { @MainActor [weak self] in
                        guard let self else { return }
                        // Kotlin: viewCountsMutex.withLock { ... }
                        // @MainActor isolation gives the same atomicity.
                        let shouldFetch: Bool
                        if viewCounts[videoId] != nil
                            || viewCountsInFlight.contains(videoId) {
                            shouldFetch = false
                        } else {
                            viewCountsInFlight.insert(videoId)
                            shouldFetch = true
                        }

                        if !shouldFetch { return }

                        // Kotlin: viewCountsSemaphore.withPermit { ... }
                        await viewCountsSemaphore.withPermit {
                            if case .success(let info) = await OTYouTube
                                .getMediaInfo(videoId: videoId),
                               let count = info.viewCount, count >= 0 {
                                self.viewCounts[videoId] = count
                            }
                        }
                        viewCountsInFlight.remove(videoId)
                    }
                }
            }
        }
    }

    /// Kotlin: kotlinx.coroutines.sync.Semaphore(permits = 4) withPermit.
    @MainActor
    private final class ViewCountsSemaphore {
        private var permits: Int
        private var waiters: [CheckedContinuation<Void, Never>] = []

        init(permits: Int) { self.permits = permits }

        func withPermit(_ block: () async -> Void) async {
            if permits > 0 {
                permits -= 1
            } else {
                await withCheckedContinuation { waiters.append($0) }
            }
            await block()
            if waiters.isEmpty {
                permits += 1
            } else {
                waiters.removeFirst().resume()
            }
        }
    }
}

// Kotlin: List<T>.distinctBy { it.id } (first occurrence wins).
private extension Array where Element == OTPageSongItem {
    func otVm3DistinctById() -> [OTPageSongItem] {
        var seen: Set<String> = []
        return filter { seen.insert($0.id).inserted }
    }
}
private extension Array where Element == OTPageItem {
    func otVm3DistinctById() -> [OTPageItem] {
        var seen: Set<String> = []
        return filter { seen.insert($0.id).inserted }
    }
}

// MARK: - viewmodels/OnlineSearchSuggestionViewModel.kt (107 lines)
// Kotlin: two flatMapLatest collectors over `query` (history from DB,
// suggestions from network) -> query didSet cancelling/restarting the
// matching Task (flatMapLatest semantics: stale results never land).
// database.searchHistory() Flow -> DAO snapshot per query change
// (refreshHistory() re-reads after history is written elsewhere).

/// Kotlin: data class SearchSuggestionViewState(history, suggestions, items).
struct OTSearchSuggestionViewState {
    var history: [OTSearchHistory] = []
    var suggestions: [String] = []
    var items: [OTPageItem] = []
}

@MainActor
final class OTOnlineSearchSuggestionViewModel: ObservableObject {
    private let database: OTDatabaseDao

    @Published var query: String = "" {
        didSet {
            if query != oldValue { queryChanged() }
        }
    }
    @Published private(set) var viewState = OTSearchSuggestionViewState()

    private var suggestionsTask: Task<Void, Never>? = nil

    init(database: OTDatabaseDao) {
        self.database = database
        queryChanged()
    }

    /// Re-run the history half for the current query (Kotlin's DB Flow
    /// re-emits automatically; the SwiftData DAO snapshot does not).
    func refreshHistory() {
        updateHistory(for: query)
    }

    private func queryChanged() {
        // History flow: updates immediately from DB
        updateHistory(for: query)
        // Suggestions flow: fetches from network independently
        fetchSuggestions(for: query)
    }

    private func updateHistory(for query: String) {
        let history: [OTSearchHistory]
        if query.isEmpty {
            history = database.searchHistory()
        } else {
            history = Array(database.searchHistory(query: query).prefix(3))
        }
        viewState.history = history
    }

    private func fetchSuggestions(for query: String) {
        suggestionsTask?.cancel()
        if query.isEmpty {
            applySuggestions(nil)
            return
        }
        suggestionsTask = Task {
            if Task.isCancelled { return }
            applySuggestions(nil) // clear stale suggestions immediately
            let result = try? await OTYouTube
                .searchSuggestions(query: query).get()
            if Task.isCancelled { return }
            applySuggestions(result)
        }
    }

    private func applySuggestions(
        _ result: OTYouTube.SearchSuggestionsResult?
    ) {
        let history = viewState.history
        viewState.suggestions = (result?.queries ?? [])
            .filter { s in !history.contains { $0.query == s } }
        viewState.items = (result?.recommendedItems ?? [])
            .filterExplicit(
                enabled: OTPreferenceKeys.HideExplicitKey.get(false))
            .filterVideo(enabled: OTPreferenceKeys.HideVideoKey.get(false))
    }
}

// MARK: - viewmodels/OnlineSearchViewModel.kt (149 lines)
// Kotlin: SavedStateHandle["query"] -> init parameter; filter StateFlow
// collected in init -> @Published filter with didSet running the same
// collector body (plus the initial null emission in init).
// mutableStateOf summaryPage / mutableStateMapOf viewStateMap ->
// @Published summaryPage / viewStateMap. models/ItemsPage.kt
// (items + continuation) -> nested ItemsPage over [OTPageItem]
// (OTItemsPage in ConstantsModelsDb.swift holds the older [YTItem]).

@MainActor
final class OTOnlineSearchViewModel: ObservableObject {
    struct ItemsPage {
        var items: [OTPageItem]
        var continuation: String?
    }

    let query: String
    @Published var filter: OTYouTube.SearchFilter? = nil {
        // StateFlow conflates equal values; didSet does not, hence the guard.
        didSet { if filter != oldValue { filterChanged(filter) } }
    }
    @Published private(set) var summaryPage: OTSearchSummaryPage? = nil
    @Published private(set) var viewStateMap: [String: ItemsPage] = [:]

    init(query: String) {
        self.query = query
        // Kotlin: filter.collect { ... } — StateFlow emits null immediately.
        filterChanged(nil)
    }

    private func resolveCorrectedQuery(baseQuery: String,
                                       queries: [String]) -> String {
        guard let topQuery = queries.first(where: {
            !$0.trimmingCharacters(in: .whitespaces).isEmpty
        }) else { return baseQuery }
        if topQuery.caseInsensitiveCompare(baseQuery) == .orderedSame {
            return baseQuery
        }
        let rawWords = baseQuery.lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .filter { !$0.isEmpty }
        let topWords = topQuery.lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .filter { !$0.isEmpty }
        let useCorrected = rawWords.count == topWords.count
            && rawWords.indices.allSatisfy { i in
                let w = rawWords[i]
                return w == topWords[i]
                    || (w.count >= 4 && topWords[i].hasPrefix(w.prefix(3)))
            }
        return useCorrected ? topQuery : baseQuery
    }

    private func filterChanged(_ filter: OTYouTube.SearchFilter?) {
        Task {
            if filter == nil {
                if summaryPage == nil {
                    let sug = try? await OTYouTube
                        .searchSuggestions(query: query).get()
                    let searchQuery = resolveCorrectedQuery(
                        baseQuery: query, queries: sug?.queries ?? [])
                    let sugItems = sug?.recommendedItems ?? []
                    switch await OTYouTube.searchSummary(query: searchQuery) {
                    case .success(let page):
                        let enrichedSummaries: [OTSearchSummary]
                        if !sugItems.isEmpty && !page.summaries.isEmpty {
                            let first = page.summaries[0]
                            let existingIds = Set(
                                page.summaries.flatMap { $0.items }
                                    .map { $0.id })
                            let missingSug = sugItems.filter {
                                !existingIds.contains($0.id)
                            }
                            if !missingSug.isEmpty {
                                enrichedSummaries = [OTSearchSummary(
                                    title: first.title,
                                    items: (missingSug + first.items)
                                        .otVm3DistinctById())]
                                    + Array(page.summaries.dropFirst())
                            } else {
                                enrichedSummaries = page.summaries
                            }
                        } else {
                            enrichedSummaries = page.summaries
                        }
                        summaryPage = OTSearchSummaryPage(
                            summaries: enrichedSummaries)
                            .filterExplicit(enabled: OTPreferenceKeys
                                .HideExplicitKey.get(false))
                            .filterVideo(enabled: OTPreferenceKeys
                                .HideVideoKey.get(false))
                    case .failure(let error):
                        OTUtils.reportException(error)
                    }
                }
            } else if let filter {
                if viewStateMap[filter.value] == nil {
                    let sug = try? await OTYouTube
                        .searchSuggestions(query: query).get()
                    let searchQuery = resolveCorrectedQuery(
                        baseQuery: query, queries: sug?.queries ?? [])
                    let sugItems = (sug?.recommendedItems ?? [])
                        .filter { item in
                            if filter == .FILTER_SONG
                                || filter == .FILTER_VIDEO {
                                if case .song = item { return true }
                                return false
                            } else if filter == .FILTER_ALBUM {
                                if case .album = item { return true }
                                return false
                            } else if filter == .FILTER_ARTIST {
                                if case .artist = item { return true }
                                return false
                            } else if filter == .FILTER_COMMUNITY_PLAYLIST
                                || filter == .FILTER_FEATURED_PLAYLIST {
                                if case .playlist = item { return true }
                                return false
                            } else {
                                return true
                            }
                        }
                    switch await OTYouTube.search(query: searchQuery,
                                                  filter: filter) {
                    case .success(let result):
                        viewStateMap[filter.value] = ItemsPage(
                            items: (sugItems + result.items)
                                .otVm3DistinctById()
                                .filterExplicit(enabled: OTPreferenceKeys
                                    .HideExplicitKey.get(false))
                                .filterVideo(enabled: OTPreferenceKeys
                                    .HideVideoKey.get(false)),
                            continuation: result.continuation)
                    case .failure(let error):
                        OTUtils.reportException(error)
                    }
                }
            }
        }
    }

    func loadMore() {
        let filter = filter?.value
        Task {
            guard let filter else { return }
            guard let viewState = viewStateMap[filter] else { return }
            if let continuation = viewState.continuation {
                guard let searchResult = try? await OTYouTube
                    .searchContinuation(continuation: continuation).get()
                else { return }
                viewStateMap[filter] = ItemsPage(
                    items: (viewState.items + searchResult.items)
                        .otVm3DistinctById()
                        .filterExplicit(enabled: OTPreferenceKeys
                            .HideExplicitKey.get(false))
                        .filterVideo(enabled: OTPreferenceKeys
                            .HideVideoKey.get(false)),
                    continuation: searchResult.continuation)
            }
        }
    }
}

// MARK: - viewmodels/PoTokenViewModel.kt (55 lines)
// iOS-impossible: Android generates PoTokens in a WebView running
// BotGuard (the caller extracts them and calls onTokensExtracted);
// WKWebView cannot run that attestation flow, so on iOS tokens are
// paste/store only — onTokensPasted below is the entry point, persisting
// to the same preference keys + OTYouTube auth state Android uses.

/// Kotlin: sealed interface PoTokenState
/// (Idle / Success(gvsToken, playerToken, visitorData) / Error(message)).
enum OTPoTokenState {
    case idle
    case success(gvsToken: String, playerToken: String, visitorData: String)
    case error(String)
}

@MainActor
final class OTPoTokenViewModel: ObservableObject {
    @Published private(set) var state: OTPoTokenState = .idle

    init() {}

    func onTokensExtracted(
        visitorData: String,
        poToken: String,
        playerToken: String
    ) {
        state = .success(
            gvsToken: poToken,
            playerToken: playerToken,
            visitorData: visitorData)
    }

    func onExtractionError(message: String) {
        state = .error(message)
    }

    func resetState() {
        state = .idle
    }

    /// iOS paste/store path (no WebView generation, see caption above):
    /// same state transition as onTokensExtracted, plus persistence to
    /// VisitorDataKey / PoTokenGvsKey / PoTokenPlayerKey and the live
    /// OTYouTube auth state.
    func onTokensPasted(
        visitorData: String,
        poToken: String,
        playerToken: String
    ) {
        OTPreferenceKeys.VisitorDataKey.set(visitorData)
        OTPreferenceKeys.PoTokenGvsKey.set(poToken)
        OTPreferenceKeys.PoTokenPlayerKey.set(playerToken)
        OTYouTube.visitorData = visitorData
        OTYouTube.poTokenGvs = poToken
        OTYouTube.poTokenPlayer = playerToken
        onTokensExtracted(
            visitorData: visitorData,
            poToken: poToken,
            playerToken: playerToken)
    }
}

// MARK: - viewmodels/StatsViewModel.kt (183 lines)
// Kotlin: combine(selectedOption, indexChips).flatMapLatest { database.… }
// .stateIn(Lazily, emptyList()) x4 + firstEvent StateFlow -> @Published
// snapshots recomputed by reload() whenever either input changes (didSet),
// same statToPeriod window math. DAO Flow -> synchronous snapshot, so
// reload() is also public for re-reading after new plays are recorded.
// limit = -1 (SQL "no limit") -> Int.max: the Swift DAO applies
// prefix(limit), which traps on a negative count; semantics identical.
// The two init collectors (stale-artist / empty-album refresh) run after
// every reload, exactly as they run on every Flow emission in Kotlin.

@MainActor
final class OTStatsViewModel: ObservableObject {
    let database: OTDatabaseDao

    @Published var selectedOption: OTOptionStats = .continuous {
        didSet { if selectedOption != oldValue { reload() } }
    }
    @Published var indexChips: Int = 0 {
        didSet { if indexChips != oldValue { reload() } }
    }

    @Published private(set) var mostPlayedSongsStats: [OTSongWithStats] = []
    @Published private(set) var mostPlayedSongs: [OTDBSong] = []
    @Published private(set) var mostPlayedArtists: [OTDBArtist] = []
    @Published private(set) var mostPlayedAlbums: [OTDBAlbum] = []
    @Published private(set) var firstEvent: OTEventWithSong? = nil

    init(database: OTDatabaseDao) {
        self.database = database
        reload()
    }

    func reload() {
        let selection = selectedOption
        let t = indexChips
        let fromTimeStamp = OTStatToPeriod(selection: selection, test: t)
        // Kotlin: if (selection == CONTINUOUS || t == 0) now-UTC-millis
        //         else statToPeriod(selection, t - 1)
        let toTimeStamp: Int64 = (selection == .continuous || t == 0)
            ? Int64(Date().timeIntervalSince1970 * 1000)
            : OTStatToPeriod(selection: selection, test: t - 1)

        mostPlayedSongsStats = database.mostPlayedSongsStats(
            fromTimeStamp: fromTimeStamp, limit: Int.max,
            toTimeStamp: toTimeStamp)
        mostPlayedSongs = database.mostPlayedSongs(
            fromTimeStamp: fromTimeStamp, limit: Int.max,
            toTimeStamp: toTimeStamp)
        mostPlayedArtists = database.mostPlayedArtists(
            fromTimeStamp: fromTimeStamp, limit: Int.max,
            toTimeStamp: toTimeStamp)
            .filter { $0.artist.isYouTubeArtist }
        mostPlayedAlbums = database.mostPlayedAlbums(
            fromTimeStamp: fromTimeStamp, limit: Int.max,
            toTimeStamp: toTimeStamp)
        firstEvent = database.firstEvent()

        refreshStaleArtists(mostPlayedArtists)
        refreshEmptyAlbums(mostPlayedAlbums)
    }

    // Kotlin init collector 1: artists with no thumbnail or not updated
    // in > 10 days are re-fetched and written back.
    private func refreshStaleArtists(_ artists: [OTDBArtist]) {
        Task {
            for artist in artists.map({ $0.artist }).filter({
                $0.thumbnailUrl == nil
                    || Date().timeIntervalSince($0.lastUpdateTime)
                        > 10 * 24 * 60 * 60 // Duration.ofDays(10)
            }) {
                if case .success(let artistPage) = await OTYouTube
                    .artist(browseId: artist.id) {
                    database.query { db in
                        db.update(artist: artist,
                                  artistPage: artistPage.otVm3LegacyPage())
                    }
                }
            }
        }
    }

    // Kotlin init collector 2: albums with songCount == 0 are re-fetched;
    // a NOT_FOUND failure deletes the local album row.
    private func refreshEmptyAlbums(_ albums: [OTDBAlbum]) {
        Task {
            for album in albums.filter({ $0.album.songCount == 0 }) {
                switch await OTYouTube.album(browseId: album.id) {
                case .success(let albumPage):
                    database.query { db in
                        db.update(album: album.album,
                                  albumPage: albumPage.otVm3LegacyPage(),
                                  artists: album.artists)
                    }
                case .failure(let error):
                    OTUtils.reportException(error)
                    if error.localizedDescription.contains("NOT_FOUND") {
                        database.query { db in db.delete(album.album) }
                    }
                }
            }
        }
    }
}

// The DAO update(artist:artistPage:) / update(album:albumPage:artists:)
// overloads take the older ArtistPage/AlbumPage types (Models.swift),
// while OTYouTube returns OTArtistPage/OTAlbumPage (Pages.swift) — same
// fields, bridged here exactly as AppPort/Utils.swift bridges insert.
private extension OTArtistPage {
    func otVm3LegacyPage() -> ArtistPage {
        ArtistPage(
            artist: ArtistItem(
                id: artist.id,
                name: artist.title,
                thumbnailURL: artist.thumbnail.flatMap(URL.init(string:)),
                subscriberCountText: artist.subscriberCountText),
            sections: [],
            description: description)
    }
}
private extension OTAlbumPage {
    func otVm3LegacyPage() -> AlbumPage {
        AlbumPage(
            album: AlbumItem(
                id: album.id,
                title: album.title,
                artists: (album.artists ?? []).map {
                    ArtistRef(id: $0.id, name: $0.name)
                },
                year: album.year,
                thumbnailURL: URL(string: album.thumbnail),
                explicit: album.explicit),
            songs: songs.map { song in
                SongItem(
                    id: song.id,
                    title: song.title,
                    artists: song.artists.map {
                        ArtistRef(id: $0.id, name: $0.name)
                    },
                    album: song.album.map {
                        ArtistRef(id: $0.id, name: $0.name)
                    },
                    duration: song.duration,
                    thumbnailURL: URL(string: song.thumbnail),
                    explicit: song.explicit)
            },
            description: nil)
    }
}

// MARK: - viewmodels/TopPlaylistViewModel.kt (44 lines)
// Kotlin: SavedStateHandle["top"] -> init parameter (kept as the same
// String, parsed with toInt() at query time); topPeriod.flatMapLatest {
// database.mostPlayedSongs(period.toTimeMillis(), top.toInt()) }
// .stateIn(Lazily, emptyList()) -> @Published snapshot recomputed on
// topPeriod change (didSet) and on reload().

@MainActor
final class OTTopPlaylistViewModel: ObservableObject {
    private let database: OTDatabaseDao
    let top: String

    @Published var topPeriod: OTMyTopFilter = .allTime {
        didSet { if topPeriod != oldValue { reload() } }
    }
    @Published private(set) var topSongs: [OTDBSong] = []

    init(top: String, database: OTDatabaseDao) {
        self.top = top
        self.database = database
        reload()
    }

    func reload() {
        // Kotlin: top.toInt() (throws on a non-numeric route arg);
        // Swift falls back to 0 = empty list instead of crashing.
        topSongs = database.mostPlayedSongs(
            fromTimeStamp: topPeriod.toTimeMillis(),
            limit: Int(top) ?? 0)
    }
}

// MARK: - viewmodels/YearInMusicViewModel.kt (146 lines)
// Kotlin: selectedYear.flatMapLatest { database.…(year window, limit 5) }
// .stateIn(Lazily, …) x4, firstEvent/availableYears/totalListeningTime/
// totalSongsPlayed derived StateFlows -> @Published snapshots recomputed
// on selectedYear change (didSet); availableYears and the two totals are
// computed from the same inputs the Kotlin maps read, so they can never
// disagree with the published lists. Year window is UTC, as in Kotlin
// (LocalDateTime.of(year,1,1).toInstant(ZoneOffset.UTC)).

@MainActor
final class OTYearInMusicViewModel: ObservableObject {
    let database: OTDatabaseDao

    @Published var selectedYear: Int = Calendar(identifier: .gregorian)
        .component(.year, from: Date()) {
        didSet { if selectedYear != oldValue { reload() } }
    }

    @Published private(set) var firstEvent: OTEventWithSong? = nil
    @Published private(set) var topSongsStats: [OTSongWithStats] = []
    @Published private(set) var topSongs: [OTDBSong] = []
    @Published private(set) var topArtists: [OTDBArtist] = []
    @Published private(set) var topAlbums: [OTDBAlbum] = []

    // Kotlin: firstEvent.map { (currentYear downTo startYear).toList() }
    var availableYears: [Int] {
        let currentYear = Calendar(identifier: .gregorian)
            .component(.year, from: Date())
        let startYear = firstEvent.map {
            Calendar(identifier: .gregorian)
                .component(.year, from: $0.event.timestamp)
        } ?? currentYear
        return Array(stride(from: currentYear, through: startYear, by: -1))
    }

    // Kotlin: topSongsStats.map { it.sumOf { stat -> stat.timeListened ?: 0 } }
    var totalListeningTime: Int64 {
        topSongsStats.reduce(0) { $0 + ($1.timeListened ?? 0) }
    }

    // Kotlin: topSongsStats.map { it.sumOf { it.songCountListened.toLong() } }
    var totalSongsPlayed: Int64 {
        topSongsStats.reduce(0) { $0 + Int64($1.songCountListened) }
    }

    init(database: OTDatabaseDao) {
        self.database = database
        reload()
    }

    private func getYearStartTimestamp(_ year: Int) -> Int64 {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        var comps = DateComponents()
        comps.year = year; comps.month = 1; comps.day = 1
        comps.hour = 0; comps.minute = 0; comps.second = 0
        let date = cal.date(from: comps) ?? Date()
        return Int64(date.timeIntervalSince1970 * 1000)
    }

    private func getYearEndTimestamp(_ year: Int) -> Int64 {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        var comps = DateComponents()
        comps.year = year; comps.month = 12; comps.day = 31
        comps.hour = 23; comps.minute = 59; comps.second = 59
        let date = cal.date(from: comps) ?? Date()
        return Int64(date.timeIntervalSince1970 * 1000)
    }

    func reload() {
        let year = selectedYear
        firstEvent = database.firstEvent()
        topSongsStats = database.mostPlayedSongsStats(
            fromTimeStamp: getYearStartTimestamp(year),
            limit: 5,
            toTimeStamp: getYearEndTimestamp(year))
        topSongs = database.mostPlayedSongs(
            fromTimeStamp: getYearStartTimestamp(year),
            limit: 5,
            toTimeStamp: getYearEndTimestamp(year))
        topArtists = database.mostPlayedArtists(
            fromTimeStamp: getYearStartTimestamp(year),
            limit: 5,
            toTimeStamp: getYearEndTimestamp(year))
            .filter { $0.artist.isYouTubeArtist }
        topAlbums = database.mostPlayedAlbums(
            fromTimeStamp: getYearStartTimestamp(year),
            limit: 5,
            toTimeStamp: getYearEndTimestamp(year))

        refreshStaleArtists(topArtists)
        refreshEmptyAlbums(topAlbums)
    }

    // Kotlin init collector 1: same stale-artist refresh as StatsViewModel.
    private func refreshStaleArtists(_ artists: [OTDBArtist]) {
        Task {
            for artist in artists.map({ $0.artist }).filter({
                $0.thumbnailUrl == nil
                    || Date().timeIntervalSince($0.lastUpdateTime)
                        > 10 * 24 * 60 * 60 // Duration.ofDays(10)
            }) {
                if case .success(let artistPage) = await OTYouTube
                    .artist(browseId: artist.id) {
                    database.query { db in
                        db.update(artist: artist,
                                  artistPage: artistPage.otVm3LegacyPage())
                    }
                }
            }
        }
    }

    // Kotlin init collector 2: same empty-album refresh as StatsViewModel.
    private func refreshEmptyAlbums(_ albums: [OTDBAlbum]) {
        Task {
            for album in albums.filter({ $0.album.songCount == 0 }) {
                switch await OTYouTube.album(browseId: album.id) {
                case .success(let albumPage):
                    database.query { db in
                        db.update(album: album.album,
                                  albumPage: albumPage.otVm3LegacyPage(),
                                  artists: album.artists)
                    }
                case .failure(let error):
                    OTUtils.reportException(error)
                    if error.localizedDescription.contains("NOT_FOUND") {
                        database.query { db in db.delete(album.album) }
                    }
                }
            }
        }
    }
}

// MARK: - viewmodels/YouTubeBrowseViewModel.kt (52 lines)
// Kotlin: SavedStateHandle["browseId"]!! / ["params"] -> init parameters;
// Context DataStore HideExplicit/HideVideo -> OTPreferenceKeys, read at
// response time exactly as in Kotlin (hideVideo first, then both filters
// applied explicit-then-video).

@MainActor
final class OTYouTubeBrowseViewModel: ObservableObject {
    private let browseId: String
    private let params: String?

    @Published private(set) var result: OTBrowseResult? = nil

    init(browseId: String, params: String? = nil) {
        self.browseId = browseId
        self.params = params
        Task {
            switch await OTYouTube.browse(browseId: browseId, params: params) {
            case .success(let browseResult):
                let hideVideo = OTPreferenceKeys.HideVideoKey.get(false)
                result = browseResult
                    .filterExplicit(enabled: OTPreferenceKeys
                        .HideExplicitKey.get(false))
                    .filterVideo(enabled: hideVideo)
            case .failure(let error):
                OTUtils.reportException(error)
            }
        }
    }
}
