import Foundation

// LINE-BY-LINE port of innertube/YouTube.kt (1,650 lines, Batch 3A).
// Kotlin `object YouTube` -> `enum OTYouTube` (all-static namespace, same
// singleton semantics). Kotlin `suspend fun f(): Result<T> = runCatching {}`
// -> `static func f() async -> Result<T, Error>` via `runCatching` helper.
// Typed Kotlin response models -> raw JSON navigation (typealias JSON) with
// the same field paths, feeding the OTPage* parsers in Pages.swift, exactly
// as Kotlin feeds pages/*.kt. Item/page return types are the OTPage* replicas.
// iOS-impossible / adapted (captioned at each site):
//  - StateFlow -> lock-guarded value + subscriber callbacks (no Combine here).
//  - OkHttp Proxy/Dns/DnsOverHttps -> OTProxyConfig / dnsDescription string;
//    URLSession cannot inject custom DNS or a rotating proxy selector
//    per-request (proxy is applied at session creation in OTInnerTubeCore).
//  - PoToken WebView/BotGuard generation does not exist on iOS; tokens are
//    stored/resolved exactly as Kotlin, generation is out of scope.
//  - IP-rotation proxy fetching specifics live in OTRotatingProxyClient;
//    selector rotation is approximated (session recreated on change).

enum OTYouTube {
    // YouTube.kt:96-99
    private static let BROWSE_ID_EXPLORE = "FEmusic_explore"
    private static let BROWSE_ID_NEW_RELEASE_ALBUMS = "FEmusic_new_releases_albums"
    private static let BROWSE_ID_MOODS_AND_GENRES = "FEmusic_moods_and_genres"

    // YouTube.kt:101  private val innerTube = InnerTube()
    static let innerTube = OTInnerTubeCore()

    // MARK: - Auth state (YouTube.kt:102-182)

    private static let lock = NSLock()
    private static var _authState = OTPlaybackAuthState.EMPTY
    private static var authSubscribers: [(OTPlaybackAuthState) -> Void] = []
    private static var _ipRotationActiveCount = 0
    private static var ipSubscribers: [(Int) -> Void] = []

    /// Kotlin: val authStateFlow: StateFlow<PlaybackAuthState>
    /// iOS: subscribe; callback fires immediately with current value
    /// (StateFlow replay=1 semantics) and on every change.
    static func authStateFlow(_ onChange: @escaping (OTPlaybackAuthState) -> Void) {
        lock.lock(); authSubscribers.append(onChange); let v = _authState; lock.unlock()
        onChange(v)
    }

    static var authState: OTPlaybackAuthState {
        get { lock.lock(); defer { lock.unlock() }; return _authState }
        set {
            let normalized = newValue.normalized()
            lock.lock(); _authState = normalized
            let subs = authSubscribers; lock.unlock()
            innerTube.applyAuthState(normalized)
            subs.forEach { $0(normalized) }
        }
    }

    static var locale: OTYouTubeLocale {
        get { innerTube.locale }
        set { innerTube.locale = newValue }
    }
    static var visitorData: String? {
        get { authState.visitorData }
        set { var s = authState; s.visitorData = newValue; authState = s }
    }
    static var dataSyncId: String? {
        get { authState.dataSyncId }
        set { var s = authState; s.dataSyncId = newValue; authState = s }
    }
    static var cookie: String? {
        get { authState.cookie }
        set { var s = authState; s.cookie = newValue; authState = s }
    }
    static var poToken: String? {
        get { authState.poToken }
        set { var s = authState; s.poToken = newValue; authState = s }
    }
    static var webClientPoTokenEnabled: Bool {
        get { authState.webClientPoTokenEnabled }
        set { var s = authState; s.webClientPoTokenEnabled = newValue; authState = s }
    }
    static var poTokenGvs: String? {
        get { authState.poTokenGvs }
        set { var s = authState; s.poTokenGvs = newValue; authState = s }
    }
    static var poTokenPlayer: String? {
        get { authState.poTokenPlayer }
        set { var s = authState; s.poTokenPlayer = newValue; authState = s }
    }
    // Kotlin: Proxy? -> OTProxyConfig? (host/port; URLSession proxy dict)
    static var proxy: OTProxyConfig? {
        get { innerTube.proxy }
        set { innerTube.proxy = newValue }
    }
    static var proxyUsername: String? {
        get { innerTube.proxyUsername }
        set { innerTube.proxyUsername = newValue }
    }
    static var proxyPassword: String? {
        get { innerTube.proxyPassword }
        set { innerTube.proxyPassword = newValue }
    }
    // Kotlin: var dns: Dns — iOS: description string only, URLSession has
    // no custom-DNS injection point.
    static var dns: String {
        get { innerTube.dnsDescription }
        set { innerTube.dnsDescription = newValue }
    }
    static var streamBypassProxy: Bool = false
    static var streamProxy: OTProxyConfig? {
        streamBypassProxy ? nil : proxy
    }
    static var useLoginForBrowse: Bool {
        get { innerTube.useLoginForBrowse }
        set { innerTube.useLoginForBrowse = newValue }
    }

    // MARK: - IP rotation (YouTube.kt:183-210)
    // iOS note: rotating proxy *fetching* is ported in OTRotatingProxyClient,
    // but URLSession binds the proxy at session creation, so rotation only
    // takes effect when OTInnerTubeCore recreates its session (on selector
    // assignment). Per-request rotation like OkHttp ProxySelector is not
    // available on iOS.

    static let rotatingProxyClient = OTRotatingProxyClient()

    static func ipRotationActiveCountFlow(_ onChange: @escaping (Int) -> Void) {
        lock.lock(); ipSubscribers.append(onChange); let v = _ipRotationActiveCount; lock.unlock()
        onChange(v)
    }
    static var ipRotationActiveCount: Int {
        get { lock.lock(); defer { lock.unlock() }; return _ipRotationActiveCount }
        set {
            lock.lock(); _ipRotationActiveCount = newValue
            let subs = ipSubscribers; lock.unlock()
            subs.forEach { $0(newValue) }
        }
    }

    static func enableIpRotation() async {
        await rotatingProxyClient.fetchAndLoad()
        innerTube.proxySelector = rotatingProxyClient.proxySelector()
        ipRotationActiveCount = rotatingProxyClient.activeCount()
    }

    static func refreshIpRotation() async {
        if rotatingProxyClient.activeCount() <= 1 {
            await rotatingProxyClient.fetchAndLoad()
        } else {
            rotatingProxyClient.rotate()
        }
        innerTube.proxySelector = rotatingProxyClient.proxySelector()
        ipRotationActiveCount = rotatingProxyClient.activeCount()
    }

    static func disableIpRotation() {
        innerTube.proxySelector = nil
        ipRotationActiveCount = 0
    }

    static func currentPlaybackAuthState() -> OTPlaybackAuthState { authState }

    /// Kotlin builds OkHttp DnsOverHttps. iOS-impossible: no custom DNS in
    /// URLSession. Returns the description to store in `dns`; resolution
    /// itself stays system DNS.
    static func createDnsOverHttps(url: String) -> String {
        "DOH:\(url)"
    }

    private static func resolvePlayerPoToken(
        client: OTYouTubeClient,
        explicitPoToken: String?,
        authState: OTPlaybackAuthState
    ) -> String? {
        authState.resolvePlayerPoToken(client: client, explicitPoToken: explicitPoToken)
    }

    static func hasLoginCookie() -> Bool { authState.hasLoginCookie }

    static func hasPlaybackLoginContext() -> Bool { authState.hasPlaybackLoginContext }

    static func resolveGvsPoToken(
        authState: OTPlaybackAuthState = OTYouTube.currentPlaybackAuthState()
    ) -> String? {
        authState.resolveGvsPoToken()
    }

    static func appendGvsPoToken(
        url: String,
        client: OTYouTubeClient? = nil,
        authState: OTPlaybackAuthState = OTYouTube.currentPlaybackAuthState()
    ) -> String {
        guard let token = authState.resolveGvsPoToken(client: client) else { return url }
        if url.contains("pot=") { return url }
        let separator = url.contains("?") ? "&" : "?"
        return "\(url)\(separator)pot=\(token)"
    }

    // MARK: - runCatching / JSON helpers (Kotlin Result + .body<T>())

    struct OTYouTubeError: LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    static func runCatching<T>(_ block: () async throws -> T) async -> Result<T, Error> {
        do { return .success(try await block()) }
        catch { return .failure(error) }
    }

    /// .body<T>() equivalent for raw-JSON page parsing.
    private static func json(_ data: Data) throws -> JSON {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? JSON else {
            throw OTYouTubeError(message: "Invalid JSON response")
        }
        return obj
    }
    private static func d(_ node: Any?, _ key: String) -> JSON? {
        OTPageJSON.dict(OTPageJSON.dict(node)?[key])
    }
    private static func a(_ node: Any?, _ key: String) -> [Any] {
        OTPageJSON.arr(OTPageJSON.dict(node)?[key])
    }
    /// contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer
    /// .content.sectionListRenderer  (repeated path in YouTube.kt)
    private static func sectionListRenderer(_ response: JSON) -> JSON? {
        let tabs = a(d(d(response, "contents"), "singleColumnBrowseResultsRenderer"), "tabs")
        let tab = OTPageJSON.dict(tabs.first)
        return d(d(d(tab, "tabRenderer"), "content"), "sectionListRenderer")
    }
    private static func sectionContents(_ response: JSON) -> [JSON] {
        a(sectionListRenderer(response), "contents").compactMap { OTPageJSON.dict($0) }
    }
    private static func distinctById(_ items: [OTPageItem]) -> [OTPageItem] {
        var seen = Set<String>(); var out: [OTPageItem] = []
        for item in items where seen.insert(item.id).inserted { out.append(item) }
        return out
    }
    private static func distinctAlbumsById(_ items: [OTPageAlbumItem]) -> [OTPageAlbumItem] {
        var seen = Set<String>(); var out: [OTPageAlbumItem] = []
        for item in items where seen.insert(item.id).inserted { out.append(item) }
        return out
    }
    /// models/Continuation.kt getContinuation()
    private static func continuationToken(_ continuations: Any?) -> String? {
        OTPageJSON.continuationsToken(continuations)
    }

    // MARK: - Search (YouTube.kt:257-422)

    struct SearchSuggestionsResult {
        var queries: [String]
        var recommendedItems: [OTPageItem]
    }

    static func searchSuggestions(query: String) async -> Result<SearchSuggestionsResult, Error> {
        await runCatching {
            let response = try json(try await innerTube.getSearchSuggestions(
                client: .WEB_REMIX, input: query))
            let contents = a(response, "contents")
            func sectionContents(_ index: Int) -> [JSON] {
                guard contents.indices.contains(index) else { return [] }
                let section = d(OTPageJSON.dict(contents[index]),
                                "searchSuggestionsSectionRenderer")
                return a(section, "contents").compactMap { OTPageJSON.dict($0) }
            }
            return SearchSuggestionsResult(
                queries: sectionContents(0).compactMap { content in
                    guard let suggestion = d(d(content, "searchSuggestionRenderer"), "suggestion")
                    else { return nil }
                    return a(suggestion, "runs")
                        .compactMap { OTPageJSON.str(OTPageJSON.dict($0)?["text"]) }
                        .joined()
                },
                recommendedItems: sectionContents(1).compactMap { content in
                    d(content, "musicResponsiveListItemRenderer").flatMap {
                        OTSearchSuggestionPage.fromMusicResponsiveListItemRenderer($0)
                    }
                })
        }
    }

    static func searchSummary(query: String) async -> Result<OTSearchSummaryPage, Error> {
        await runCatching {
            let response = try json(try await innerTube.search(
                client: .WEB_REMIX, query: query))
            let contents = searchContents(response)
            var topItems: [OTPageItem] = []
            var summaries: [OTSearchSummary] = []

            for content in contents {
                if let renderer = d(content, "musicCardShelfRenderer") {
                    if let top = OTSearchSummaryPage.fromMusicCardShelfRenderer(renderer) {
                        topItems.append(top)
                    }
                    topItems += a(renderer, "contents")
                        .compactMap { d(OTPageJSON.dict($0), "musicResponsiveListItemRenderer") }
                        .compactMap { OTSearchSummaryPage.fromMusicResponsiveListItemRenderer($0) }
                    continue
                }
                if let sectionContents = d(content, "itemSectionRenderer") {
                    let items = a(sectionContents, "contents")
                        .compactMap { OTPageJSON.dict($0) }
                    topItems += items
                        .compactMap { d($0, "musicResponsiveListItemRenderer") }
                        .compactMap { OTSearchSummaryPage.fromMusicResponsiveListItemRenderer($0) }
                    summaries += items
                        .compactMap { d($0, "musicShelfRenderer") }
                        .compactMap { toSearchSummary($0) }
                    continue
                }
                if let shelf = d(content, "musicShelfRenderer"),
                   let summary = toSearchSummary(shelf) {
                    summaries.append(summary)
                }
            }

            var result: [OTSearchSummary] = []
            let distinctTop = distinctById(topItems)
            if !distinctTop.isEmpty {
                result.append(OTSearchSummary(title: "Top results", items: distinctTop))
            }
            result += summaries
            return OTSearchSummaryPage(summaries: result)
        }
    }

    /// contents.tabbedSearchResultsRenderer.tabs[0].tabRenderer.content
    /// .sectionListRenderer.contents
    private static func searchContents(_ response: JSON) -> [JSON] {
        let tabs = a(d(d(response, "contents"), "tabbedSearchResultsRenderer"), "tabs")
        let tab = OTPageJSON.dict(tabs.first)
        let sectionList = d(d(d(tab, "tabRenderer"), "content"), "sectionListRenderer")
        return a(sectionList, "contents").compactMap { OTPageJSON.dict($0) }
    }

    static func search(query: String,
                       filter: SearchFilter) async -> Result<OTSearchResult, Error> {
        await runCatching {
            let response = try json(try await innerTube.search(
                client: .WEB_REMIX, query: query, params: filter.value))
            let contents = searchContents(response)
            var shelves: [JSON] = []
            for content in contents {
                if let shelf = d(content, "musicShelfRenderer") { shelves.append(shelf) }
                if let itemSection = d(content, "itemSectionRenderer") {
                    shelves += a(itemSection, "contents")
                        .compactMap { d(OTPageJSON.dict($0), "musicShelfRenderer") }
                }
            }
            let inlineItems: [JSON] = contents.flatMap { content -> [JSON] in
                guard let itemSection = d(content, "itemSectionRenderer") else { return [] }
                return a(itemSection, "contents")
                    .compactMap { d(OTPageJSON.dict($0), "musicResponsiveListItemRenderer") }
            }
            // Kotlin: shelves.flatMap { it.contents?.getItems() }
            //   .plus(inlineItems).mapNotNull { SearchPage.toYTItem(it) }
            // getItems() returns the shelf's list-item renderers.
            let shelfItems: [JSON] = shelves.flatMap { shelf in
                OTPageJSON.shelfItems(shelf["contents"])
            }
            let items = distinctById(
                (shelfItems + inlineItems).compactMap { OTSearchPage.toYTItem(renderer: $0) })
            let continuation = shelves.lazy.compactMap { shelf -> String? in
                continuationToken(shelf["continuations"])
                    ?? OTPageJSON.shelfContinuation(shelf["contents"])
            }.first
            return OTSearchResult(items: items, continuation: continuation)
        }
    }

    static func searchContinuation(
        continuation: String
    ) async -> Result<OTSearchResult, Error> {
        await runCatching {
            let response = try json(try await innerTube.search(
                client: .WEB_REMIX, continuation: continuation))
            let continuationPage = d(d(response, "continuationContents"),
                                     "musicShelfContinuation")
            let contents = a(continuationPage, "contents")
                .compactMap { OTPageJSON.dict($0) }
            let items = contents
                .compactMap { d($0, "musicResponsiveListItemRenderer") }
                .compactMap { OTSearchPage.toYTItem(renderer: $0) }
            let nextContinuation: String?
            if items.isEmpty {
                nextContinuation = nil
            } else {
                nextContinuation = continuationToken(continuationPage?["continuations"])
                    ?? contents.first { $0["continuationItemRenderer"] != nil }
                        .flatMap { d($0, "continuationItemRenderer") }
                        .flatMap { d($0, "continuationEndpoint") }
                        .flatMap { d($0, "continuationCommand") }
                        .flatMap { OTPageJSON.str($0["token"]) }
            }
            return OTSearchResult(items: items, continuation: nextContinuation)
        }
    }

    // MusicShelfRenderer.toSearchSummary()
    private static func toSearchSummary(_ shelf: JSON) -> OTSearchSummary? {
        let items = distinctById(
            OTPageJSON.shelfItems(shelf["contents"])
                .compactMap { OTSearchSummaryPage.fromMusicResponsiveListItemRenderer($0) })
        if items.isEmpty { return nil }
        let joined = OTPageJSON.joinedRunsText(shelf["title"])
        let title = (joined?.trimmingCharacters(in: .whitespaces).isEmpty == false)
            ? joined! : "Other"
        return OTSearchSummary(title: title, items: items)
    }

    // MARK: - Album (YouTube.kt:424-599)

    static func album(browseId: String,
                      withSongs: Bool = true) async -> Result<OTAlbumPage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: browseId))
            guard let playlistId = OTAlbumPage.getPlaylistId(response: response) else {
                throw OTYouTubeError(message: "Missing album playlist id for \(browseId)")
            }
            guard let albumTitle = OTAlbumPage.getTitle(response: response) else {
                throw OTYouTubeError(message: "Missing album title for \(browseId)")
            }
            let albumArtists = OTAlbumPage.getArtists(response: response)
            let albumYear = OTAlbumPage.getYear(response: response)
            guard let albumThumbnail = OTAlbumPage.getThumbnail(response: response) else {
                throw OTYouTubeError(message: "Missing album thumbnail url for \(browseId)")
            }
            let albumItem = OTPageAlbumItem(
                browseId: browseId,
                playlistId: playlistId,
                title: albumTitle,
                artists: albumArtists.isEmpty ? nil : albumArtists,
                year: albumYear,
                thumbnail: albumThumbnail,
                explicit: false) // TODO: Extract explicit badge (Kotlin TODO)
            let inlineSongs = withSongs
                ? OTAlbumPage.getSongs(response: response, album: albumItem) : []
            let songs: [OTPageSongItem]
            if withSongs {
                do {
                    let fetched = try await albumSongs(
                        playlistId: playlistId, album: albumItem).get()
                    songs = (fetched.isEmpty && !inlineSongs.isEmpty) ? inlineSongs : fetched
                } catch {
                    if inlineSongs.isEmpty { throw error }
                    songs = inlineSongs
                }
            } else {
                songs = []
            }
            let secondary = d(d(d(response, "contents"),
                                "twoColumnBrowseResultsRenderer"), "secondaryContents")
            let otherVersions = distinctAlbumsById(
                a(d(secondary, "sectionListRenderer"), "contents")
                    .compactMap { d(OTPageJSON.dict($0), "musicCarouselShelfRenderer") }
                    .flatMap { a($0, "contents") }
                    .compactMap { d(OTPageJSON.dict($0), "musicTwoRowItemRenderer") }
                    .compactMap { OTNewReleaseAlbumPage.fromMusicTwoRowItemRenderer($0) })
            return OTAlbumPage(album: albumItem, songs: songs,
                               otherVersions: otherVersions)
        }
    }

    static func albumSongs(
        playlistId: String,
        album: OTPageAlbumItem? = nil
    ) async -> Result<[OTPageSongItem], Error> {
        await runCatching {
            var response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: "VL\(playlistId)"))
            var songs: [String: OTPageSongItem] = [:]
            var order: [String] = []

            func appendSongs(candidates: [JSON],
                             parsedSongs: [OTPageSongItem],
                             source: String) throws -> Bool {
                if !candidates.isEmpty && parsedSongs.isEmpty {
                    throw OTYouTubeError(
                        message: "Unable to parse album songs from \(source) for playlist \(playlistId)")
                }
                let previousSize = songs.count
                for song in parsedSongs where songs[song.id] == nil {
                    songs[song.id] = song
                    order.append(song.id)
                }
                return songs.count > previousSize
            }

            _ = try appendSongs(
                candidates: OTAlbumPage.getSongRenderers(response: response),
                parsedSongs: OTAlbumPage.getSongs(response: response, album: album),
                source: "initial response")

            var continuation = OTAlbumPage.getSongContinuation(response: response)
            var seenContinuations = Set<String>()
            var requestCount = 0
            let maxRequests = 50 // Prevent excessive API calls
            var consecutiveEmptyResponses = 0

            while let token = continuation, requestCount < maxRequests {
                if seenContinuations.contains(token) { break }
                seenContinuations.insert(token)
                requestCount += 1
                response = try json(try await innerTube.browse(
                    client: .WEB_REMIX, continuation: token))
                let newCandidates = OTAlbumPage.getContinuationSongRenderers(response: response)
                let newSongs = OTAlbumPage.getContinuationSongs(response: response, album: album)
                let hasNewSongs: Bool
                if !newCandidates.isEmpty || !newSongs.isEmpty {
                    hasNewSongs = try appendSongs(
                        candidates: newCandidates, parsedSongs: newSongs,
                        source: "continuation response")
                } else {
                    hasNewSongs = false
                }
                if !hasNewSongs {
                    consecutiveEmptyResponses += 1
                    if consecutiveEmptyResponses >= 2 { break }
                } else {
                    consecutiveEmptyResponses = 0
                }
                continuation = OTAlbumPage.getNextSongContinuation(response: response)
            }
            return order.compactMap { songs[$0] }
        }
    }

    static func albumDescription(
        browseId: String
    ) async -> Result<String?, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: browseId))
            return OTAlbumPage.getDescription(response: response)
        }
    }

    // MARK: - Artist (YouTube.kt:601-724)

    static func artist(browseId: String) async -> Result<OTArtistPage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: browseId))
            let header = d(response, "header")
            let immersiveHeader = d(header, "musicImmersiveHeaderRenderer")
            let subscribeButtonRenderer = d(d(immersiveHeader, "subscriptionButton"),
                                            "subscribeButtonRenderer")
            let firstShelfItem = sectionContents(response).first
                .flatMap { d($0, "musicShelfRenderer") }
                .flatMap { a($0, "contents").first }
                .flatMap { OTPageJSON.dict($0) }
                .flatMap { d($0, "musicResponsiveListItemRenderer") }
            let artist = OTPageArtistItem(
                id: browseId,
                title: OTPageJSON.firstRunText(immersiveHeader?["title"])
                    ?? OTPageJSON.firstRunText(
                        d(header, "musicVisualHeaderRenderer")?["title"])
                    ?? OTPageJSON.firstRunText(
                        d(header, "musicHeaderRenderer")?["title"]) ?? "",
                thumbnail: OTPageJSON.thumbnailUrl(
                        d(immersiveHeader, "thumbnail"))
                    ?? OTPageJSON.thumbnailUrl(
                        d(d(header, "musicVisualHeaderRenderer"),
                          "foregroundThumbnail"))
                    ?? OTPageJSON.thumbnailUrl(
                        d(d(header, "musicDetailHeaderRenderer"), "thumbnail")),
                channelId: OTPageJSON.str(subscribeButtonRenderer?["channelId"]),
                playEndpoint: firstShelfItem
                    .flatMap { d($0, "overlay") }
                    .flatMap { d($0, "musicItemThumbnailOverlayRenderer") }
                    .flatMap { d($0, "content") }
                    .flatMap { d($0, "musicPlayButtonRenderer") }
                    .flatMap { OTPageJSON.watchEndpoint(
                        d($0, "playNavigationEndpoint")) },
                shuffleEndpoint: d(immersiveHeader, "playButton")
                    .flatMap { d($0, "buttonRenderer") }
                    .flatMap { OTPageJSON.watchEndpoint(
                        d($0, "navigationEndpoint")) }
                    ?? firstShelfItem.flatMap {
                        OTPageJSON.anyWatchEndpoint(d($0, "navigationEndpoint"))
                    },
                radioEndpoint: d(immersiveHeader, "startRadioButton")
                    .flatMap { d($0, "buttonRenderer") }
                    .flatMap { OTPageJSON.watchEndpoint(
                        d($0, "navigationEndpoint")) },
                subscriberCountText: OTPageJSON.firstRunText(
                        subscribeButtonRenderer?["subscriberCountText"])
                    ?? OTPageJSON.firstRunText(
                        subscribeButtonRenderer?["subscriberCountWithSubscribeText"]),
                monthlyListenerCountText: OTPageJSON.firstRunText(
                    immersiveHeader?["monthlyListenerCount"]))
            return OTArtistPage(
                artist: artist,
                sections: sectionContents(response)
                    .compactMap { OTArtistPage.fromSectionListRendererContent($0) },
                description: OTPageJSON.firstRunText(immersiveHeader?["description"]))
        }
    }

    static func artistItems(
        endpoint: OTPageBrowseEndpoint
    ) async -> Result<OTArtistItemsPage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: endpoint.browseId,
                params: endpoint.params))
            let contents = artistItemsSectionContents(response)
            if let gridRenderer = contents.lazy.compactMap({ findGridRenderer($0) }).first {
                return OTArtistItemsPage(
                    title: OTPageJSON.firstRunText(
                        d(d(gridRenderer, "header"), "gridHeaderRenderer")?["title"]) ?? "",
                    items: a(gridRenderer, "items")
                        .compactMap { d(OTPageJSON.dict($0), "musicTwoRowItemRenderer") }
                        .compactMap { OTArtistItemsPage.fromMusicTwoRowItemRenderer($0) },
                    continuation: continuationToken(gridRenderer["continuations"]))
            }
            let playlistShelf = contents.lazy
                .compactMap { findMusicPlaylistShelfRenderer($0) }.first
            let musicShelf = contents.lazy
                .compactMap { findMusicShelfRenderer($0) }.first
            let shelfContents = playlistShelf?["contents"] ?? musicShelf?["contents"]
            let items = OTPageJSON.shelfItems(shelfContents)
                .compactMap { OTArtistItemsPage.fromMusicResponsiveListItemRenderer($0) }
                .map { OTPageItem.song($0) }
            return OTArtistItemsPage(
                title: OTPageJSON.firstRunText(
                        d(d(response, "header"), "musicHeaderRenderer")?["title"])
                    ?? OTPageJSON.firstRunText(musicShelf?["title"]) ?? "",
                items: items,
                continuation: OTPageJSON.shelfContinuation(shelfContents)
                    ?? continuationToken(playlistShelf?["continuations"])
                    ?? continuationToken(musicShelf?["continuations"]))
        }
    }

    private static func artistItemsSectionContents(_ response: JSON) -> [JSON] {
        sectionContents(response)
    }
    private static func findGridRenderer(_ content: JSON) -> JSON? {
        if let grid = d(content, "gridRenderer") { return grid }
        guard let itemSection = d(content, "itemSectionRenderer") else { return nil }
        return a(itemSection, "contents").lazy
            .compactMap { d(OTPageJSON.dict($0), "gridRenderer") }.first
    }
    private static func findMusicPlaylistShelfRenderer(_ content: JSON) -> JSON? {
        d(content, "musicPlaylistShelfRenderer")
    }
    private static func findMusicShelfRenderer(_ content: JSON) -> JSON? {
        if let shelf = d(content, "musicShelfRenderer") { return shelf }
        guard let itemSection = d(content, "itemSectionRenderer") else { return nil }
        return a(itemSection, "contents").lazy
            .compactMap { d(OTPageJSON.dict($0), "musicShelfRenderer") }.first
    }

    static func artistItemsContinuation(
        continuation: String
    ) async -> Result<OTArtistItemsContinuationPage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, continuation: continuation))
            let continuationContents = d(response, "continuationContents")
            if let gridContinuation = d(continuationContents, "gridContinuation") {
                let items = a(gridContinuation, "items")
                    .compactMap { d(OTPageJSON.dict($0), "musicTwoRowItemRenderer") }
                    .compactMap { OTArtistItemsPage.fromMusicTwoRowItemRenderer($0) }
                return OTArtistItemsContinuationPage(
                    items: items,
                    continuation: items.isEmpty ? nil
                        : continuationToken(gridContinuation["continuations"]))
            }
            if let shelfContinuation = d(continuationContents,
                                         "musicPlaylistShelfContinuation") {
                let items = OTPageJSON.shelfItems(shelfContinuation["contents"])
                    .compactMap { OTArtistItemsPage.fromMusicResponsiveListItemRenderer($0) }
                    .map { OTPageItem.song($0) }
                return OTArtistItemsContinuationPage(
                    items: items,
                    continuation: items.isEmpty ? nil
                        : continuationToken(shelfContinuation["continuations"]))
            }
            let continuationItems = a(response, "onResponseReceivedActions").first
                .flatMap { OTPageJSON.dict($0) }
                .flatMap { d($0, "appendContinuationItemsAction") }
                .map { $0["continuationItems"] }
            let items = OTPageJSON.shelfItems(continuationItems)
                .compactMap { OTArtistItemsPage.fromMusicResponsiveListItemRenderer($0) }
                .map { OTPageItem.song($0) }
            return OTArtistItemsContinuationPage(
                items: items,
                continuation: items.isEmpty ? nil
                    : OTPageJSON.shelfContinuation(continuationItems))
        }
    }

    // MARK: - Playlist (YouTube.kt:726-796)

    static func playlist(playlistId: String) async -> Result<OTPlaylistPage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: "VL\(playlistId)", setLogin: true))
            let twoColumn = d(d(response, "contents"),
                              "twoColumnBrowseResultsRenderer")
            let firstColumnContents = a(
                d(d(OTPageJSON.dict(a(twoColumn, "tabs").first), "tabRenderer"),
                  "content"),
                "sectionListRenderer")
            let allFirstColumnContents = a(firstColumnContents, "contents")
                .compactMap { OTPageJSON.dict($0) }
            let base = allFirstColumnContents.first
            let editableHeader = base.flatMap {
                d($0, "musicEditablePlaylistDetailHeaderRenderer")
            }
            let header = base.flatMap { d($0, "musicResponsiveHeaderRenderer") }
                ?? editableHeader.flatMap { d($0, "header") }
                    .flatMap { d($0, "musicResponsiveHeaderRenderer") }
            guard let header else {
                throw OTYouTubeError(message: "PLAYLIST_PRIVATE")
            }
            guard let title = OTPageJSON.firstRunText(header["title"]) else {
                throw OTYouTubeError(message: "PLAYLIST_PRIVATE")
            }
            let thumbnails = a(d(d(header, "thumbnail"),
                                 "musicThumbnailRenderer"), "thumbnail")
            let thumbnailList = OTPageJSON.arr(
                OTPageJSON.dict(d(d(header, "thumbnail"),
                                  "musicThumbnailRenderer")?["thumbnail"])?["thumbnails"])
            _ = thumbnails
            guard let thumbnail = thumbnailList.last
                .flatMap({ OTPageJSON.dict($0) })
                .flatMap({ OTPageJSON.str($0["url"]) }) else {
                throw OTYouTubeError(message: "PLAYLIST_PRIVATE")
            }
            let editable = editableHeader != nil
            let headerButtons = a(header, "buttons").compactMap { OTPageJSON.dict($0) }
            let headerMenuItems = headerButtons
                .first { $0["menuRenderer"] != nil }
                .map { a(d($0, "menuRenderer"), "items")
                    .compactMap { OTPageJSON.dict($0) } } ?? []
            let description = editableHeader
                .flatMap { d($0, "header") }
                .flatMap { d($0, "musicDetailHeaderRenderer") }
                .flatMap { OTPageJSON.joinedRunsText($0["description"]) }
                ?? allFirstColumnContents.lazy.compactMap { content -> String? in
                    d(content, "musicDescriptionShelfRenderer")
                        .flatMap { OTPageJSON.joinedRunsText($0["description"]) }
                }.first
            let authorRun = OTPageJSON.runs(header["straplineTextOne"]).first
            let secondary = d(twoColumn, "secondaryContents")
            let shelf = a(d(secondary, "sectionListRenderer"), "contents").first
                .flatMap { OTPageJSON.dict($0) }
                .flatMap { d($0, "musicPlaylistShelfRenderer") }
            return OTPlaylistPage(
                playlist: OTPagePlaylistItem(
                    id: playlistId,
                    title: title,
                    author: authorRun.map {
                        OTPageArtist(
                            name: OTPageJSON.str($0["text"]) ?? "",
                            id: OTPageJSON.browseId(ofRun: $0))
                    },
                    songCountText: OTPageJSON.firstRunText(header["secondSubtitle"]),
                    thumbnail: thumbnail,
                    playEndpoint: headerButtons.first
                        .flatMap { d($0, "musicPlayButtonRenderer") }
                        .flatMap { OTPageJSON.anyWatchEndpoint(
                            d($0, "playNavigationEndpoint")) },
                    shuffleEndpoint: headerMenuItems.first
                        .flatMap { d($0, "menuNavigationItemRenderer") }
                        .flatMap { OTPageJSON.anyWatchEndpoint(
                            d($0, "navigationEndpoint")) },
                    radioEndpoint: headerMenuItems.first { item in
                        d(item, "menuNavigationItemRenderer")
                            .flatMap { d($0, "icon") }
                            .flatMap { OTPageJSON.str($0["iconType"]) } == "MIX"
                    }
                    .flatMap { d($0, "menuNavigationItemRenderer") }
                    .flatMap { OTPageJSON.anyWatchEndpoint(
                        d($0, "navigationEndpoint")) },
                    isEditable: editable,
                    description: description),
                songs: OTPageJSON.shelfItems(shelf?["contents"])
                    .compactMap { OTPlaylistPage.fromMusicResponsiveListItemRenderer($0) },
                songsContinuation: shelf.flatMap {
                    OTPageJSON.shelfContinuation($0["contents"])
                        ?? continuationToken($0["continuations"])
                },
                continuation: continuationToken(
                    d(secondary, "sectionListRenderer")?["continuations"]))
        }
    }

    static func playlistContinuation(
        continuation: String
    ) async -> Result<OTPlaylistContinuationPage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: "", continuation: continuation,
                setLogin: true))
            return otPlaylistContinuationPageFromResponse(response)
        }
    }

    // MARK: - Home / Explore / New releases / Moods (YouTube.kt:798-925)

    static func home(continuation: String? = nil,
                     params: String? = nil) async -> Result<OTHomePage, Error> {
        await runCatching {
            if let continuation {
                return try await homeContinuation(continuation).get()
            }
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: "FEmusic_home", params: params,
                setLogin: true))
            let sectionList = sectionListRenderer(response)
            let continuation = continuationToken(sectionList?["continuations"])
            let sections = a(sectionList, "contents")
                .compactMap { d(OTPageJSON.dict($0), "musicCarouselShelfRenderer") }
                .compactMap { OTHomePage.Section.fromMusicCarouselShelfRenderer($0) }
            let chips = a(d(d(sectionList, "header"), "chipCloudRenderer"), "chips")
                .compactMap { OTPageJSON.dict($0) }
                .compactMap { OTHomePage.Chip.fromChipCloudChipRenderer($0) }
            return OTHomePage(chips: chips, sections: sections,
                              continuation: continuation)
        }
    }

    private static func homeContinuation(
        _ continuation: String
    ) async -> Result<OTHomePage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, continuation: continuation))
            let sectionListContinuation = d(d(response, "continuationContents"),
                                            "sectionListContinuation")
            let sections = a(sectionListContinuation, "contents")
                .compactMap { d(OTPageJSON.dict($0), "musicCarouselShelfRenderer") }
                .compactMap { OTHomePage.Section.fromMusicCarouselShelfRenderer($0) }
            return OTHomePage(
                chips: nil,
                sections: sections,
                continuation: sections.isEmpty ? nil
                    : continuationToken(sectionListContinuation?["continuations"]))
        }
    }

    static func explore() async -> Result<OTExplorePage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: BROWSE_ID_EXPLORE))
            func shelf(moreContentBrowseId: String) -> JSON? {
                sectionContents(response).first { content in
                    guard let renderer = d(content, "musicCarouselShelfRenderer")
                    else { return false }
                    let endpoint = d(d(d(renderer, "header"),
                                       "musicCarouselShelfBasicHeaderRenderer"),
                                     "moreContentButton")
                        .flatMap { d($0, "buttonRenderer") }
                        .flatMap { d($0, "navigationEndpoint") }
                        .flatMap { d($0, "browseEndpoint") }
                    return OTPageJSON.str(endpoint?["browseId"]) == moreContentBrowseId
                }.flatMap { d($0, "musicCarouselShelfRenderer") }
            }
            return OTExplorePage(
                newReleaseAlbums: a(shelf(moreContentBrowseId: BROWSE_ID_NEW_RELEASE_ALBUMS),
                                    "contents")
                    .compactMap { d(OTPageJSON.dict($0), "musicTwoRowItemRenderer") }
                    .compactMap { OTNewReleaseAlbumPage.fromMusicTwoRowItemRenderer($0) },
                moodAndGenres: a(shelf(moreContentBrowseId: BROWSE_ID_MOODS_AND_GENRES),
                                 "contents")
                    .compactMap { d(OTPageJSON.dict($0), "musicNavigationButtonRenderer") }
                    .compactMap { OTMoodAndGenres.fromMusicNavigationButtonRenderer($0) })
        }
    }

    static func newReleaseAlbums() async -> Result<[OTPageAlbumItem], Error> {
        await runCatching {
            do {
                let directAlbums = try await newReleaseAlbumsFromBrowsePage()
                if !directAlbums.isEmpty { return directAlbums }
            } catch {
                if !isBrowsePageUnavailable(error) { throw error }
            }
            return try await explore().get().newReleaseAlbums
        }
    }

    private static func newReleaseAlbumsFromBrowsePage() async throws -> [OTPageAlbumItem] {
        let response = try json(try await innerTube.browse(
            client: .WEB_REMIX, browseId: BROWSE_ID_NEW_RELEASE_ALBUMS))
        return newReleaseAlbumItems(response)
    }

    private static func newReleaseAlbumItems(_ response: JSON) -> [OTPageAlbumItem] {
        let contents: [JSON]
        let singleColumn = sectionContents(response)
        if !singleColumn.isEmpty {
            contents = singleColumn
        } else if let sectionList = d(d(response, "contents"), "sectionListRenderer") {
            contents = a(sectionList, "contents").compactMap { OTPageJSON.dict($0) }
        } else {
            let continuation = d(d(response, "continuationContents"),
                                 "sectionListContinuation")
            contents = a(continuation, "contents").compactMap { OTPageJSON.dict($0) }
        }
        var renderers: [JSON] = []
        for content in contents {
            renderers += a(d(content, "gridRenderer"), "items")
                .compactMap { d(OTPageJSON.dict($0), "musicTwoRowItemRenderer") }
            renderers += a(d(content, "musicCarouselShelfRenderer"), "contents")
                .compactMap { d(OTPageJSON.dict($0), "musicTwoRowItemRenderer") }
            renderers += a(d(content, "itemSectionRenderer"), "contents")
                .compactMap { d(OTPageJSON.dict($0), "gridRenderer") }
                .flatMap { a($0, "items") }
                .compactMap { d(OTPageJSON.dict($0), "musicTwoRowItemRenderer") }
        }
        return renderers.compactMap {
            OTNewReleaseAlbumPage.fromMusicTwoRowItemRenderer($0)
        }
    }

    private static func isBrowsePageUnavailable(_ error: Error) -> Bool {
        guard let httpError = error as? OTInnerTubeHTTPError else { return false }
        return httpError.statusCode == 404 || httpError.statusCode == 400
    }

    static func moodAndGenres() async -> Result<[OTMoodAndGenres], Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: BROWSE_ID_MOODS_AND_GENRES))
            return sectionContents(response)
                .compactMap { OTMoodAndGenres.fromSectionListRendererContent($0) }
        }
    }

    static func browse(browseId: String,
                       params: String?) async -> Result<OTBrowseResult, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: browseId, params: params))
            let browseItems: [OTBrowseResult.Item] = sectionContents(response)
                .compactMap { content in
                    if let grid = d(content, "gridRenderer") {
                        return OTBrowseResult.Item(
                            title: OTPageJSON.firstRunText(
                                d(d(grid, "header"), "gridHeaderRenderer")?["title"]),
                            items: a(grid, "items")
                                .compactMap { d(OTPageJSON.dict($0),
                                                "musicTwoRowItemRenderer") }
                                .compactMap {
                                    OTRelatedPage.fromMusicTwoRowItemRenderer($0)
                                })
                    }
                    if let shelf = d(content, "musicCarouselShelfRenderer") {
                        return OTBrowseResult.Item(
                            title: OTPageJSON.firstRunText(
                                d(d(shelf, "header"),
                                  "musicCarouselShelfBasicHeaderRenderer")?["title"]),
                            items: a(shelf, "contents")
                                .compactMap { d(OTPageJSON.dict($0),
                                                "musicTwoRowItemRenderer") }
                                .compactMap {
                                    OTRelatedPage.fromMusicTwoRowItemRenderer($0)
                                })
                    }
                    return nil
                }
            let header = d(response, "header")
            let thumbnail = OTPageJSON.thumbnailUrl(
                    d(d(header, "musicImmersiveHeaderRenderer"), "thumbnail"))
                ?? OTPageJSON.thumbnailUrl(
                    d(d(header, "musicVisualHeaderRenderer"), "foregroundThumbnail"))
                ?? OTPageJSON.thumbnailUrl(
                    d(d(header, "musicDetailHeaderRenderer"), "thumbnail"))
                ?? OTPageJSON.thumbnailUrl(
                    d(d(d(header, "musicEditablePlaylistDetailHeaderRenderer"),
                        "header"), "musicDetailHeaderRenderer")
                        .flatMap { d($0, "thumbnail") })
                ?? OTPageJSON.thumbnailUrl(
                    d(d(d(header, "musicEditablePlaylistDetailHeaderRenderer"),
                        "header"), "musicResponsiveHeaderRenderer")
                        .flatMap { d($0, "thumbnail") })
                ?? lastThumbnailUrl(d(header, "musicHeaderRenderer")?["thumbnail"])
                ?? lastThumbnailUrl(
                    d(header, "musicHeaderRenderer")?["straplineThumbnail"])
                ?? browseItems.lazy.flatMap { $0.items }.compactMap { $0.thumbnail }.first
            return OTBrowseResult(
                title: OTPageJSON.firstRunText(
                    d(header, "musicHeaderRenderer")?["title"]),
                thumbnail: thumbnail,
                items: browseItems)
        }
    }

    private static func lastThumbnailUrl(_ thumbnails: Any?) -> String? {
        OTPageJSON.arr(OTPageJSON.dict(thumbnails)?["thumbnails"]).last
            .flatMap { OTPageJSON.dict($0) }
            .flatMap { OTPageJSON.str($0["url"]) }
    }

    // MARK: - Library (YouTube.kt:968-1095)

    static func library(browseId: String,
                        tabIndex: Int = 0) async -> Result<OTLibraryPage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: browseId, setLogin: true))
            let tabs = a(d(d(response, "contents"),
                           "singleColumnBrowseResultsRenderer"), "tabs")
            let contents: JSON?
            if tabs.indices.contains(tabIndex) {
                let tab = OTPageJSON.dict(tabs[tabIndex])
                contents = a(d(d(d(tab, "tabRenderer"), "content"),
                               "sectionListRenderer"), "contents").first
                    .flatMap { OTPageJSON.dict($0) }
            } else {
                contents = nil
            }
            if let grid = contents.flatMap({ d($0, "gridRenderer") }) {
                return OTLibraryPage(
                    items: a(grid, "items")
                        .compactMap { d(OTPageJSON.dict($0), "musicTwoRowItemRenderer") }
                        .compactMap { OTLibraryPage.fromMusicTwoRowItemRenderer($0) },
                    continuation: continuationToken(grid["continuations"]))
            }
            if let shelf = contents.flatMap({ d($0, "musicShelfRenderer") }),
               shelf["contents"] != nil {
                return OTLibraryPage(
                    items: a(shelf, "contents")
                        .compactMap { d(OTPageJSON.dict($0),
                                        "musicResponsiveListItemRenderer") }
                        .compactMap {
                            OTLibraryPage.fromMusicResponsiveListItemRenderer($0)
                        },
                    continuation: continuationToken(shelf["continuations"]))
            }
            return OTLibraryPage(items: [], continuation: nil)
        }
    }

    static func libraryContinuation(
        continuation: String
    ) async -> Result<OTLibraryContinuationPage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, continuation: continuation, setLogin: true))
            let contents = d(response, "continuationContents")
            if let grid = d(contents, "gridContinuation") {
                let items = a(grid, "items")
                    .compactMap { d(OTPageJSON.dict($0), "musicTwoRowItemRenderer") }
                    .compactMap { OTLibraryPage.fromMusicTwoRowItemRenderer($0) }
                return OTLibraryContinuationPage(
                    items: items,
                    continuation: items.isEmpty ? nil
                        : continuationToken(grid["continuations"]))
            }
            if let shelf = d(contents, "musicShelfContinuation"),
               shelf["contents"] != nil {
                let items = a(shelf, "contents")
                    .compactMap { d(OTPageJSON.dict($0),
                                    "musicResponsiveListItemRenderer") }
                    .compactMap {
                        OTLibraryPage.fromMusicResponsiveListItemRenderer($0)
                    }
                return OTLibraryContinuationPage(
                    items: items,
                    continuation: items.isEmpty ? nil
                        : continuationToken(shelf["continuations"]))
            }
            return OTLibraryContinuationPage(items: [], continuation: nil)
        }
    }

    static func libraryRecentActivity() async -> Result<OTLibraryPage, Error> {
        await runCatching {
            let continuation = LibraryFilter.FILTER_RECENT_ACTIVITY.value
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, continuation: continuation, setLogin: true))
            let gridItems = a(d(d(response, "continuationContents"),
                                "sectionListContinuation"), "contents").first
                .flatMap { OTPageJSON.dict($0) }
                .flatMap { d($0, "gridRenderer") }
                .map { a($0, "items") }
            guard let gridItems else {
                return OTLibraryPage(items: [], continuation: nil)
            }
            var items = gridItems
                .compactMap { d(OTPageJSON.dict($0), "musicTwoRowItemRenderer") }
                .compactMap { OTLibraryPage.fromMusicTwoRowItemRenderer($0) }
            // Fetch artist page for a proper playEndpoint, keep old thumbnail
            // (square format) — Kotlin comment at YouTube.kt:1077-1085.
            for index in items.indices {
                if case .artist(let item) = items[index],
                   let fetched = try? await artist(browseId: item.id).get().artist {
                    var copy = fetched
                    copy.thumbnail = item.thumbnail
                    items[index] = .artist(copy)
                }
            }
            return OTLibraryPage(items: items, continuation: nil)
        }
    }

    // MARK: - Charts (YouTube.kt:1097-1263)

    static func getChartsPage(
        continuation: String? = nil
    ) async -> Result<OTChartsPage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: "FEmusic_charts",
                params: "ggMGCgQIgAQ%3D", continuation: continuation))
            var sections: [OTChartsPage.ChartSection] = []
            for content in sectionContents(response) {
                if let renderer = d(content, "musicCarouselShelfRenderer") {
                    guard let title = OTPageJSON.firstRunText(
                        d(d(renderer, "header"),
                          "musicCarouselShelfBasicHeaderRenderer")?["title"])
                    else { continue }
                    let items = a(renderer, "contents")
                        .compactMap { OTPageJSON.dict($0) }
                        .compactMap { item -> OTPageItem? in
                            if let list = d(item, "musicResponsiveListItemRenderer") {
                                return convertToChartItem(list)
                            }
                            if let twoRow = d(item, "musicTwoRowItemRenderer") {
                                return convertMusicTwoRowItem(twoRow)
                            }
                            return nil
                        }
                    if !items.isEmpty {
                        sections.append(OTChartsPage.ChartSection(
                            title: title, items: items,
                            chartType: determineChartType(title: title)))
                    }
                }
                if let renderer = d(content, "gridRenderer") {
                    guard let title = OTPageJSON.firstRunText(
                        d(d(renderer, "header"), "gridHeaderRenderer")?["title"])
                    else { continue }
                    let items = a(renderer, "items")
                        .compactMap { d(OTPageJSON.dict($0), "musicTwoRowItemRenderer") }
                        .compactMap { convertMusicTwoRowItem($0) }
                    if !items.isEmpty {
                        sections.append(OTChartsPage.ChartSection(
                            title: title, items: items, chartType: .newReleases))
                    }
                }
            }
            return OTChartsPage(
                sections: sections,
                continuation: continuationToken(
                    d(d(response, "continuationContents"),
                      "sectionListContinuation")?["continuations"]))
        }
    }

    private static func determineChartType(title: String) -> OTChartsPage.ChartType {
        if title.range(of: "Trending", options: .caseInsensitive) != nil {
            return .trending
        }
        if title.range(of: "Top", options: .caseInsensitive) != nil {
            return .top
        }
        return .genre
    }

    private static func convertToChartItem(_ renderer: JSON) -> OTPageItem? {
        let flexColumns = OTPageJSON.flexColumns(renderer)
        guard flexColumns.count >= 3,
              let videoId = OTPageJSON.str(
                d(renderer, "playlistItemData")?["videoId"]) else { return nil }
        guard let firstRuns = OTPageJSON.flexColumnRuns(renderer, 0),
              let secondRuns = OTPageJSON.flexColumnRuns(renderer, 1),
              let titleRun = firstRuns.first,
              let title = OTPageJSON.str(titleRun["text"]),
              !title.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        let artists = secondRuns.compactMap { run -> OTPageArtist? in
            guard let name = OTPageJSON.str(run["text"]),
                  !name.trimmingCharacters(in: .whitespaces).isEmpty
            else { return nil }
            return OTPageArtist(name: name, id: OTPageJSON.browseId(ofRun: run))
        }
        let thirdRuns = OTPageJSON.flexColumnRuns(renderer, 2)
        guard let thumbnail = OTPageJSON.listThumbnailUrl(renderer) else { return nil }
        return .song(OTPageSongItem(
            id: videoId,
            title: title,
            artists: artists,
            chartPosition: thirdRuns?.first
                .flatMap { OTPageJSON.str($0["text"]) }
                .flatMap { Int($0) },
            chartChange: (thirdRuns?.indices.contains(1) == true)
                ? OTPageJSON.str(thirdRuns![1]["text"]) : nil,
            thumbnail: thumbnail,
            explicit: OTPageJSON.listExplicit(renderer)))
    }

    private static func convertMusicTwoRowItem(_ renderer: JSON) -> OTPageItem? {
        if OTPageJSON.twoRowIsSong(renderer) {
            guard renderer["subtitle"] != nil else { return nil }
            let subtitleRuns = OTPageJSON.runs(renderer["subtitle"])
            guard let videoId = OTPageJSON.watchEndpoint(
                    d(renderer, "navigationEndpoint"))?.videoId,
                  let title = OTPageJSON.firstRunText(renderer["title"]),
                  let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer)
            else { return nil }
            return .song(OTPageSongItem(
                id: videoId,
                title: title,
                artists: subtitleRuns.compactMap { run in
                    OTPageJSON.browseId(ofRun: run).map {
                        OTPageArtist(name: OTPageJSON.str(run["text"]) ?? "", id: $0)
                    }
                },
                thumbnail: thumbnail,
                explicit: OTPageJSON.twoRowExplicit(renderer)))
        }
        if OTPageJSON.twoRowIsAlbum(renderer) {
            guard let browseId = OTPageJSON.browseEndpoint(
                    d(renderer, "navigationEndpoint"))?.browseId,
                  let playlistId = OTPageJSON.watchEndpoint(
                    OTPageJSON.overlayEndpoint(renderer))?.playlistId,
                  let title = OTPageJSON.firstRunText(renderer["title"]),
                  let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer)
            else { return nil }
            return .album(OTPageAlbumItem(
                browseId: browseId,
                playlistId: playlistId,
                title: title,
                artists: Array(OTPageJSON.oddElements(
                    OTPageJSON.runs(renderer["subtitle"])).dropFirst())
                    .compactMap { run in
                        OTPageJSON.browseId(ofRun: run).map {
                            OTPageArtist(name: OTPageJSON.str(run["text"]) ?? "",
                                         id: $0)
                        }
                    },
                year: OTPageJSON.lastRunText(renderer["subtitle"])
                    .flatMap { Int($0) },
                thumbnail: thumbnail,
                explicit: OTPageJSON.twoRowExplicit(renderer)))
        }
        return nil
    }

    // MARK: - History / like / subscribe (YouTube.kt:1265-1310)

    static func musicHistory() async -> Result<OTHistoryPage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: "FEmusic_history", setLogin: true))
            return OTHistoryPage(
                sections: sectionContents(response)
                    .compactMap { d($0, "musicShelfRenderer") }
                    .map { OTHistoryPage.fromMusicShelfRenderer($0) })
        }
    }

    static func likeVideo(videoId: String,
                          like: Bool) async -> Result<Data, Error> {
        await runCatching {
            if like {
                return try await innerTube.likeVideo(client: .WEB_REMIX, videoId: videoId)
            } else {
                return try await innerTube.unlikeVideo(client: .WEB_REMIX, videoId: videoId)
            }
        }
    }

    static func likePlaylist(playlistId: String,
                             like: Bool) async -> Result<Data, Error> {
        await runCatching {
            if like {
                return try await innerTube.likePlaylist(
                    client: .WEB_REMIX, playlistId: playlistId)
            } else {
                return try await innerTube.unlikePlaylist(
                    client: .WEB_REMIX, playlistId: playlistId)
            }
        }
    }

    static func subscribeChannel(channelId: String,
                                 subscribe: Bool) async -> Result<Data, Error> {
        await runCatching {
            if subscribe {
                return try await innerTube.subscribeChannel(
                    client: .WEB_REMIX, channelId: channelId)
            } else {
                return try await innerTube.unsubscribeChannel(
                    client: .WEB_REMIX, channelId: channelId)
            }
        }
    }

    static func getChannelId(browseId: String) async -> String {
        if let page = try? await artist(browseId: browseId).get() {
            return page.artist.channelId ?? ""
        }
        return ""
    }

    // MARK: - Playlist edits (YouTube.kt:1311-1368)

    static func addToPlaylist(playlistId: String,
                              videoId: String) async -> Result<String?, Error> {
        await runCatching {
            let data = try await innerTube.addToPlaylist(
                client: .WEB_REMIX, playlistId: playlistId, videoId: videoId)
            let response = try JSONDecoder().decode(
                OTAddItemYouTubePlaylistResponse.self, from: data)
            return response.playlistEditResults.first?
                .playlistEditVideoAddedResultData.setVideoId
        }
    }

    static func addPlaylistToPlaylist(
        playlistId: String,
        addPlaylistId: String
    ) async -> Result<Data, Error> {
        await runCatching {
            try await innerTube.addPlaylistToPlaylist(
                client: .WEB_REMIX, playlistId: playlistId,
                addPlaylistId: addPlaylistId)
        }
    }

    static func playlistEntrySetVideoIds(
        playlistId: String,
        videoId: String
    ) async -> Result<[String], Error> {
        await runCatching {
            var setVideoIds: [String] = []
            func collectSetVideoIds(_ songs: [OTPageSongItem]) {
                setVideoIds += songs
                    .filter { $0.id == videoId }
                    .compactMap { $0.setVideoId }
            }
            let playlistPage = try await playlist(playlistId: playlistId).get()
            collectSetVideoIds(playlistPage.songs)
            var continuation = [playlistPage.songsContinuation,
                                playlistPage.continuation]
                .compactMap { $0 }
                .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            while let token = continuation {
                let continuationPage = try await playlistContinuation(
                    continuation: token).get()
                collectSetVideoIds(continuationPage.songs)
                continuation = continuationPage.continuation.flatMap {
                    $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0
                }
            }
            var seen = Set<String>()
            return setVideoIds.filter { seen.insert($0).inserted }
        }
    }

    static func removeFromPlaylist(playlistId: String, videoId: String,
                                   setVideoId: String) async -> Result<Data, Error> {
        await runCatching {
            try await innerTube.removeFromPlaylist(
                client: .WEB_REMIX, playlistId: playlistId, videoId: videoId,
                setVideoId: setVideoId)
        }
    }

    static func moveSongPlaylist(playlistId: String, setVideoId: String,
                                 successorSetVideoId: String?) async -> Result<Data, Error> {
        await runCatching {
            try await innerTube.moveSongPlaylist(
                client: .WEB_REMIX, playlistId: playlistId,
                setVideoId: setVideoId, successorSetVideoId: successorSetVideoId)
        }
    }

    static func createPlaylist(title: String) async -> Result<String, Error> {
        await runCatching {
            let data = try await innerTube.createPlaylist(
                client: .WEB_REMIX, title: title)
            return try JSONDecoder().decode(
                OTCreatePlaylistResponse.self, from: data).playlistId
        }
    }

    static func renamePlaylist(playlistId: String,
                               name: String) async -> Result<Data, Error> {
        await runCatching {
            try await innerTube.renamePlaylist(
                client: .WEB_REMIX, playlistId: playlistId, name: name)
        }
    }

    static func deletePlaylist(playlistId: String) async -> Result<Data, Error> {
        await runCatching {
            try await innerTube.deletePlaylist(
                client: .WEB_REMIX, playlistId: playlistId)
        }
    }

    // MARK: - Player / registerPlayback / next (YouTube.kt:1370-1473)

    static func player(
        videoId: String,
        playlistId: String? = nil,
        client: OTYouTubeClient,
        signatureTimestamp: Int? = nil,
        poToken: String? = nil,
        setLogin: Bool = true,
        authState: OTPlaybackAuthState = OTYouTube.currentPlaybackAuthState()
    ) async -> Result<OTPlayerResponse, Error> {
        await runCatching {
            let resolvedPoToken = resolvePlayerPoToken(
                client: client, explicitPoToken: poToken, authState: authState)
            let data = try await innerTube.player(
                client: client, videoId: videoId, playlistId: playlistId,
                signatureTimestamp: signatureTimestamp, poToken: resolvedPoToken,
                setLogin: setLogin, authState: authState)
            return try JSONDecoder().decode(OTPlayerResponse.self, from: data)
        }
    }

    static func registerPlayback(
        playlistId: String? = nil,
        playbackTracking: String,
        authState: OTPlaybackAuthState = OTYouTube.currentPlaybackAuthState()
    ) async -> Result<Data, Error> {
        await runCatching {
            let alphabet = Array(
                "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
            let cpn = String((0..<16).map { _ in
                alphabet[Int.random(in: 0..<64)]
            })
            let playbackUrl = playbackTracking.replacingOccurrences(
                of: "https://s.youtube.com", with: "https://music.youtube.com")
            return try await innerTube.registerPlayback(
                url: playbackUrl, cpn: cpn, playlistId: playlistId,
                poToken: resolveGvsPoToken(authState: authState),
                authState: authState)
        }
    }

    static func next(
        endpoint: OTPageWatchEndpoint,
        continuation: String? = nil,
        followAutomixPreview: Bool = true
    ) async -> Result<OTNextResult, Error> {
        await runCatching {
            let response = try json(try await innerTube.next(
                client: .WEB_REMIX, videoId: endpoint.videoId,
                playlistId: endpoint.playlistId,
                playlistSetVideoId: endpoint.playlistSetVideoId,
                index: endpoint.index, params: endpoint.params,
                continuation: continuation))
            let tabs = nextTabs(response)
            let queueRenderer = tabs.first
                .flatMap { d($0, "tabRenderer") }
                .flatMap { d($0, "content") }
                .flatMap { d($0, "musicQueueRenderer") }
            let playlistPanelRenderer = d(d(response, "continuationContents"),
                                          "playlistPanelContinuation")
                ?? queueRenderer.flatMap { d($0, "content") }
                    .flatMap { d($0, "playlistPanelRenderer") }
            guard let playlistPanelRenderer else {
                throw OTYouTubeError(message: "Playlist panel renderer not found")
            }
            let title = OTPageJSON.firstRunText(
                d(d(queueRenderer, "header"), "musicQueueHeaderRenderer")?["subtitle"])
            let contents = a(playlistPanelRenderer, "contents")
                .compactMap { OTPageJSON.dict($0) }
            var songs: [OTPageSongItem] = []
            var currentIndex: Int? = nil
            for content in contents {
                guard let renderer = d(content, "playlistPanelVideoRenderer"),
                      let song = OTNextPage.fromPlaylistPanelVideoRenderer(renderer)
                else { continue }
                if (renderer["selected"] as? Bool) == true {
                    currentIndex = songs.count
                }
                songs.append(song)
            }
            func tabEndpoint(_ index: Int) -> OTPageBrowseEndpoint? {
                guard tabs.indices.contains(index) else { return nil }
                return d(tabs[index], "tabRenderer")
                    .flatMap { OTPageJSON.browseEndpoint(d($0, "endpoint")) }
            }
            if followAutomixPreview {
                // Keep automix opt-in so ordered playlist queues can page
                // through their own continuation first. (Kotlin comment)
                let automixEndpoint = contents.last
                    .flatMap { d($0, "automixPreviewVideoRenderer") }
                    .flatMap { d($0, "content") }
                    .flatMap { d($0, "automixPlaylistVideoRenderer") }
                    .flatMap { d($0, "navigationEndpoint") }
                    .flatMap { OTPageJSON.watchEndpoint($0) }
                if let automixEndpoint {
                    let result = try await next(endpoint: automixEndpoint).get()
                    return OTNextResult(
                        title: title,
                        items: songs + result.items,
                        currentIndex: currentIndex,
                        lyricsEndpoint: tabEndpoint(1),
                        relatedEndpoint: tabEndpoint(2),
                        continuation: result.continuation,
                        endpoint: automixEndpoint)
                }
            }
            return OTNextResult(
                title: title,
                items: songs,
                currentIndex: currentIndex,
                lyricsEndpoint: tabEndpoint(1),
                relatedEndpoint: tabEndpoint(2),
                continuation: continuationToken(
                    playlistPanelRenderer["continuations"]),
                endpoint: endpoint)
        }
    }

    private static func nextTabs(_ response: JSON) -> [JSON] {
        let renderer = d(d(response, "contents"),
                         "singleColumnMusicWatchNextResultsRenderer")
        let tabbed = d(d(renderer, "tabbedRenderer"),
                       "watchNextTabbedResultsRenderer")
        return a(tabbed, "tabs").compactMap { OTPageJSON.dict($0) }
    }

    // MARK: - Lyrics / related / queue / transcript (YouTube.kt:1475-1528)

    static func lyrics(
        endpoint: OTPageBrowseEndpoint
    ) async -> Result<String?, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: endpoint.browseId,
                params: endpoint.params))
            let shelf = a(d(d(response, "contents"), "sectionListRenderer"),
                          "contents").first
                .flatMap { OTPageJSON.dict($0) }
                .flatMap { d($0, "musicDescriptionShelfRenderer") }
            return OTPageJSON.firstRunText(shelf?["description"])
        }
    }

    static func related(
        endpoint: OTPageBrowseEndpoint
    ) async -> Result<OTRelatedPage, Error> {
        await runCatching {
            let response = try json(try await innerTube.browse(
                client: .WEB_REMIX, browseId: endpoint.browseId))
            var songs: [OTPageSongItem] = []
            var albums: [OTPageAlbumItem] = []
            var artists: [OTPageArtistItem] = []
            var playlists: [OTPagePlaylistItem] = []
            let sections = a(d(d(response, "contents"), "sectionListRenderer"),
                             "contents").compactMap { OTPageJSON.dict($0) }
            for sectionContent in sections {
                let contents = a(d(sectionContent, "musicCarouselShelfRenderer"),
                                 "contents").compactMap { OTPageJSON.dict($0) }
                for content in contents {
                    let listRenderer = d(content, "musicResponsiveListItemRenderer")
                    let item = listRenderer
                        .flatMap { OTRelatedPage.fromMusicResponsiveListItemRenderer($0) }
                        .map { OTPageItem.song($0) }
                        ?? d(content, "musicTwoRowItemRenderer")
                            .flatMap { OTRelatedPage.fromMusicTwoRowItemRenderer($0) }
                    switch item {
                    case .song(let song):
                        let musicVideoType = listRenderer
                            .flatMap { d($0, "overlay") }
                            .flatMap { d($0, "musicItemThumbnailOverlayRenderer") }
                            .flatMap { d($0, "content") }
                            .flatMap { d($0, "musicPlayButtonRenderer") }
                            .flatMap { d($0, "playNavigationEndpoint") }
                            .flatMap { d($0, "watchEndpoint") }
                            .flatMap { d($0, "watchEndpointMusicSupportedConfigs") }
                            .flatMap { d($0, "watchEndpointMusicConfig") }
                            .flatMap { OTPageJSON.str($0["musicVideoType"]) }
                        if musicVideoType == "MUSIC_VIDEO_TYPE_ATV" {
                            songs.append(song)
                        }
                    case .album(let album): albums.append(album)
                    case .artist(let artist): artists.append(artist)
                    case .playlist(let playlist): playlists.append(playlist)
                    case nil: break
                    }
                }
            }
            return OTRelatedPage(songs: songs, albums: albums,
                                 artists: artists, playlists: playlists)
        }
    }

    static func queue(videoIds: [String]? = nil,
                      playlistId: String? = nil) async -> Result<[OTPageSongItem], Error> {
        await runCatching {
            if let videoIds {
                assert(videoIds.count <= MAX_GET_QUEUE_SIZE) // Max video limit
            }
            let response = try json(try await innerTube.getQueue(
                client: .WEB_REMIX, videoIds: videoIds, playlistId: playlistId))
            return a(response, "queueDatas")
                .compactMap { OTPageJSON.dict($0) }
                .compactMap { d(d($0, "content"), "playlistPanelVideoRenderer") }
                .compactMap { OTNextPage.fromPlaylistPanelVideoRenderer($0) }
        }
    }

    static func transcript(videoId: String) async -> Result<String, Error> {
        await runCatching {
            let data = try await innerTube.getTranscript(
                client: .WEB, videoId: videoId)
            let response = try JSONDecoder().decode(
                OTGetTranscriptResponse.self, from: data)
            guard let cueGroups = response.actions?.first?
                .updateEngagementPanelAction.content.transcriptRenderer.body
                .transcriptBodyRenderer.cueGroups else { return "" }
            return cueGroups.map { group in
                let cue = group.transcriptCueGroupRenderer.cues[0]
                    .transcriptCueRenderer
                let time = cue.startOffsetMs
                let text = cue.cue.simpleText
                    .trimmingCharacters(in: CharacterSet(charactersIn: "♪"))
                    .trimmingCharacters(in: CharacterSet(charactersIn: " "))
                return String(format: "[%02d:%02d.%03d]%@",
                              Int(time / 60000), Int((time / 1000) % 60),
                              Int(time % 1000), text)
            }.joined(separator: "\n")
        }
    }

    // MARK: - Visitor data / account / media info (YouTube.kt:1530-1553)

    static func visitorData() async -> Result<String, Error> {
        await runCatching {
            let data = try await innerTube.getSwJsData()
            let text = String(data: data, encoding: .utf8) ?? ""
            let jsonText = String(text.dropFirst(5))
            let parsed = try JSONSerialization.jsonObject(
                with: Data(jsonText.utf8))
            let outer = (parsed as? [Any]) ?? []
            let second = outer.indices.contains(0)
                ? (outer[0] as? [Any]) ?? [] : []
            let third = second.indices.contains(2)
                ? (second[2] as? [Any]) ?? [] : []
            guard let candidate = third.compactMap({ $0 as? String }).first(where: {
                $0.range(of: "^Cg[t|s]", options: .regularExpression) != nil
            }) else {
                throw OTYouTubeError(message: "visitorData not found in sw.js_data")
            }
            return candidate
        }
    }

    static func accountInfo() async -> Result<OTAccountInfo, Error> {
        await runCatching {
            let data = try await innerTube.accountMenu(client: .WEB_REMIX)
            let response = try JSONDecoder().decode(
                OTAccountMenuResponse.self, from: data)
            let accountInfo = response.actions.first?
                .openPopupAction.popup.multiPageMenuRenderer?
                .header?.activeAccountHeaderRenderer
                .toAccountInfo()
            guard let accountInfo else {
                throw OTYouTubeError(
                    message: "Failed to get account info - user may not be logged in")
            }
            return accountInfo
        }
    }

    static func getMediaInfo(videoId: String) async -> Result<OTMediaInfo, Error> {
        await runCatching {
            try await innerTube.getMediaInfo(videoId: videoId)
        }
    }

    // MARK: - Filters / constants (YouTube.kt:1555-1580)

    struct SearchFilter: Equatable {
        var value: String
        static let FILTER_SONG = SearchFilter(
            value: "EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D")
        static let FILTER_VIDEO = SearchFilter(
            value: "EgWKAQIQAWoKEAkQChAFEAMQBA%3D%3D")
        static let FILTER_ALBUM = SearchFilter(
            value: "EgWKAQIYAWoKEAkQChAFEAMQBA%3D%3D")
        static let FILTER_ARTIST = SearchFilter(
            value: "EgWKAQIgAWoKEAkQChAFEAMQBA%3D%3D")
        static let FILTER_FEATURED_PLAYLIST = SearchFilter(
            value: "EgeKAQQoADgBagwQDhAKEAMQBRAJEAQ%3D")
        static let FILTER_COMMUNITY_PLAYLIST = SearchFilter(
            value: "EgeKAQQoAEABagoQAxAEEAoQCRAF")
    }

    struct LibraryFilter: Equatable {
        var value: String
        static let FILTER_RECENT_ACTIVITY = LibraryFilter(
            value: "4qmFsgIrEhdGRW11c2ljX2xpYnJhcnlfbGFuZGluZxoQZ2dNR0tnUUlCaEFCb0FZQg%3D%3D")
        static let FILTER_RECENTLY_PLAYED = LibraryFilter(
            value: "4qmFsgIrEhdGRW11c2ljX2xpYnJhcnlfbGFuZGluZxoQZ2dNR0tnUUlCUkFCb0FZQg%3D%3D")
        static let FILTER_PLAYLISTS_ALPHABETICAL = LibraryFilter(
            value: "4qmFsgIrEhdGRW11c2ljX2xpa2VkX3BsYXlsaXN0cxoQZ2dNR0tnUUlBUkFBb0FZQg%3D%3D")
        static let FILTER_PLAYLISTS_RECENTLY_SAVED = LibraryFilter(
            value: "4qmFsgIrEhdGRW11c2ljX2xpa2VkX3BsYXlsaXN0cxoQZ2dNR0tnUUlBQkFCb0FZQg%3D%3D")
    }

    static let MAX_GET_QUEUE_SIZE = 1000
}

// MARK: - playlistContinuationPageFromResponse (YouTube.kt:1582-1650)

private struct OTPlaylistContinuationCandidate {
    var contents: [JSON]
    var continuation: String?
    var songs: [OTPageSongItem] = []
}

func otPlaylistContinuationPageFromResponse(
    _ response: JSON
) -> OTPlaylistContinuationPage {
    func d(_ node: Any?, _ key: String) -> JSON? {
        OTPageJSON.dict(OTPageJSON.dict(node)?[key])
    }
    func a(_ node: Any?, _ key: String) -> [Any] {
        OTPageJSON.arr(OTPageJSON.dict(node)?[key])
    }
    let appendedContents = a(response, "onResponseReceivedActions").first
        .flatMap { OTPageJSON.dict($0) }
        .flatMap { d($0, "appendContinuationItemsAction") }
        .map { a($0, "continuationItems").compactMap { OTPageJSON.dict($0) } }
        ?? []
    let continuationContents = d(response, "continuationContents")
    let sectionListContinuation = d(continuationContents,
                                    "sectionListContinuation")
    var firstContents: [JSON] = []
    for sectionContent in a(sectionListContinuation, "contents") {
        if let shelf = d(OTPageJSON.dict(sectionContent),
                         "musicPlaylistShelfRenderer") {
            firstContents += a(shelf, "contents")
                .compactMap { OTPageJSON.dict($0) }
        }
    }
    firstContents += appendedContents

    let candidates: [OTPlaylistContinuationCandidate] = [
        OTPlaylistContinuationCandidate(
            contents: firstContents,
            continuation: OTPageJSON.continuationsToken(
                    sectionListContinuation?["continuations"])
                ?? OTPageJSON.shelfContinuation(appendedContents)),
        OTPlaylistContinuationCandidate(
            contents: a(d(continuationContents, "musicPlaylistShelfContinuation"),
                        "contents").compactMap { OTPageJSON.dict($0) },
            continuation: OTPageJSON.continuationsToken(
                d(continuationContents, "musicPlaylistShelfContinuation")?["continuations"])),
        OTPlaylistContinuationCandidate(
            contents: a(d(continuationContents, "musicShelfContinuation"),
                        "contents").compactMap { OTPageJSON.dict($0) },
            continuation: OTPageJSON.continuationsToken(
                d(continuationContents, "musicShelfContinuation")?["continuations"])),
        OTPlaylistContinuationCandidate(
            contents: appendedContents,
            continuation: OTPageJSON.shelfContinuation(appendedContents)),
    ].map { candidate in
        var candidate = candidate
        candidate.songs = candidate.contents
            .compactMap { d($0, "musicResponsiveListItemRenderer") }
            .compactMap { OTPlaylistPage.fromMusicResponsiveListItemRenderer($0) }
        return candidate
    }

    let selectedCandidate = candidates.first { !$0.songs.isEmpty }
        ?? candidates.first { !$0.contents.isEmpty }

    return OTPlaylistContinuationPage(
        songs: selectedCandidate?.songs ?? [],
        continuation: selectedCandidate?.continuation.flatMap {
            $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0
        })
}
