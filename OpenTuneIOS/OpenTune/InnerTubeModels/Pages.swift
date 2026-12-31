import Foundation

// LINE-BY-LINE port of innertube/pages/*.kt (Batch 1C).
// Kotlin files covered (23 files, 2,316 lines):
//   AlbumPage.kt (327), ArtistItemsContinuationPage.kt (14),
//   ArtistItemsPage.kt (113), ArtistPage.kt (178), BrowseResult.kt (56),
//   ChartsPage.kt (24), ExplorePage.kt (14), HistoryPage.kt (65),
//   HomePage.kt (172), LibraryAlbumsPage.kt (49),
//   LibraryContinuationPage.kt (14), LibraryPage.kt (156),
//   MoodAndGenres.kt (53), NewPipe.kt (134), NewReleaseAlbumPage.kt (57),
//   NextPage.kt (74), PageHelper.kt (30), PlaylistContinuationPage.kt (14),
//   PlaylistPage.kt (52), RelatedPage.kt (163), SearchPage.kt (209),
//   SearchSuggestionPage.kt (152), SearchSummaryPage.kt (196)
// Parsing operates on raw JSON dictionaries (typealias JSON from
// Networking/InnerTube.swift) with the same field paths and the same
// null/return conditions as the Kotlin typed-model code. Item types are
// local OTPage* replicas of models/YTItem.kt so this file is self-contained.
// Helper semantics copied from models/Runs.kt, models/YTItem.kt,
// models/MusicResponsiveListItemRenderer.kt, MusicTwoRowItemRenderer.kt,
// Endpoint.kt, Continuation.kt, MusicShelfRenderer.kt, ThumbnailRenderer.kt
// and utils/Utils.kt parseTime.

// MARK: - Item types (models/YTItem.kt replicas)

struct OTPageArtist: Equatable {
    var name: String
    var id: String?
}

struct OTPageAlbum: Equatable {
    var name: String
    var id: String
}

enum OTPageAlbumReleaseType: Equatable {
    case album, single, ep
    // AlbumReleaseType.fromLabel
    static func fromLabel(_ label: String?) -> OTPageAlbumReleaseType {
        switch label?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "single", "singles": return .single
        case "ep", "eps": return .ep
        default: return .album
        }
    }
}

struct OTPageWatchEndpoint: Equatable {
    var videoId: String?
    var playlistId: String?
    var playlistSetVideoId: String?
    var params: String?
    var index: Int?
    var musicVideoType: String?
}

struct OTPageBrowseEndpoint: Equatable {
    var browseId: String
    var params: String?
    var pageType: String?
    var isArtistEndpoint: Bool { pageType == "MUSIC_PAGE_TYPE_ARTIST" }
    var isAlbumEndpoint: Bool {
        pageType == "MUSIC_PAGE_TYPE_ALBUM" || pageType == "MUSIC_PAGE_TYPE_AUDIOBOOK"
    }
    var isPlaylistEndpoint: Bool { pageType == "MUSIC_PAGE_TYPE_PLAYLIST" }
}

struct OTPageSongItem: Equatable {
    var id: String
    var title: String
    var artists: [OTPageArtist]
    var album: OTPageAlbum? = nil
    var duration: Int? = nil
    var chartPosition: Int? = nil
    var chartChange: String? = nil
    var thumbnail: String
    var explicit: Bool = false
    var endpoint: OTPageWatchEndpoint? = nil
    var setVideoId: String? = nil
    var shareLink: String { "https://music.youtube.com/watch?v=\(id)" }
}

struct OTPageAlbumItem: Equatable {
    var browseId: String
    var playlistId: String
    var id: String { browseId }
    var title: String
    var artists: [OTPageArtist]?
    var year: Int? = nil
    var thumbnail: String
    var explicit: Bool = false
    var releaseType: OTPageAlbumReleaseType = .album
    var shareLink: String { "https://music.youtube.com/playlist?list=\(playlistId)" }
}

struct OTPagePlaylistItem: Equatable {
    var id: String
    var title: String
    var author: OTPageArtist?
    var songCountText: String?
    var thumbnail: String?
    var playEndpoint: OTPageWatchEndpoint?
    var shuffleEndpoint: OTPageWatchEndpoint?
    var radioEndpoint: OTPageWatchEndpoint?
    var isEditable: Bool = false
    var description: String? = nil
    var explicit: Bool { false }
    var shareLink: String { "https://music.youtube.com/playlist?list=\(id)" }
}

struct OTPageArtistItem: Equatable {
    var id: String
    var title: String
    var thumbnail: String?
    var channelId: String? = nil
    var playEndpoint: OTPageWatchEndpoint? = nil
    var shuffleEndpoint: OTPageWatchEndpoint?
    var radioEndpoint: OTPageWatchEndpoint?
    var subscriberCountText: String? = nil
    var monthlyListenerCountText: String? = nil
    var explicit: Bool { false }
    var shareLink: String { "https://music.youtube.com/channel/\(id)" }
}

enum OTPageItem: Equatable {
    case song(OTPageSongItem)
    case album(OTPageAlbumItem)
    case playlist(OTPagePlaylistItem)
    case artist(OTPageArtistItem)

    var id: String {
        switch self {
        case .song(let s): return s.id
        case .album(let a): return a.id
        case .playlist(let p): return p.id
        case .artist(let a): return a.id
        }
    }
    var title: String {
        switch self {
        case .song(let s): return s.title
        case .album(let a): return a.title
        case .playlist(let p): return p.title
        case .artist(let a): return a.title
        }
    }
    var thumbnail: String? {
        switch self {
        case .song(let s): return s.thumbnail
        case .album(let a): return a.thumbnail
        case .playlist(let p): return p.thumbnail
        case .artist(let a): return a.thumbnail
        }
    }
    var explicit: Bool {
        switch self {
        case .song(let s): return s.explicit
        case .album(let a): return a.explicit
        case .playlist(let p): return p.explicit
        case .artist(let a): return a.explicit
        }
    }
    var shareLink: String {
        switch self {
        case .song(let s): return s.shareLink
        case .album(let a): return a.shareLink
        case .playlist(let p): return p.shareLink
        case .artist(let a): return a.shareLink
        }
    }
}

// YTItem.kt filterExplicit / filterVideo
extension Array where Element == OTPageItem {
    func filterExplicit(enabled: Bool = true) -> [OTPageItem] {
        enabled ? filter { !$0.explicit } : self
    }
    func filterVideo(enabled: Bool = true) -> [OTPageItem] {
        guard enabled else { return self }
        return filter { item in
            if case .song(let song) = item {
                let musicVideoType = song.endpoint?.musicVideoType
                let isMusicVideo = musicVideoType == "MUSIC_VIDEO_TYPE_OMV"
                    || musicVideoType == "MUSIC_VIDEO_TYPE_UGC"
                return !isMusicVideo
            }
            return true
        }
    }
}

// MARK: - JSON helpers (models/Runs.kt, utils/Utils.kt, renderer accessors)

enum OTPageJSON {
    static func dict(_ v: Any?) -> JSON? { v as? JSON }
    static func arr(_ v: Any?) -> [Any] { (v as? [Any]) ?? [] }
    static func str(_ v: Any?) -> String? { v as? String }
    static func int(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let n = v as? NSNumber { return n.intValue }
        return nil
    }
    static func at(_ array: [Any], _ index: Int) -> Any? {
        array.indices.contains(index) ? array[index] : nil
    }

    /// Runs.runs as dictionaries (Run = {text, navigationEndpoint})
    static func runs(_ node: Any?) -> [JSON] {
        arr(dict(node)?["runs"]).compactMap { dict($0) }
    }
    static func firstRunText(_ node: Any?) -> String? {
        runs(node).first.flatMap { str($0["text"]) }
    }
    static func lastRunText(_ node: Any?) -> String? {
        runs(node).last.flatMap { str($0["text"]) }
    }
    static func joinedRunsText(_ node: Any?) -> String? {
        let list = runs(node)
        guard !list.isEmpty else { return nil }
        return list.compactMap { str($0["text"]) }.joined()
    }

    // Runs.kt splitBySeparator / clean / oddElements
    static func splitBySeparator(_ runs: [JSON]) -> [[JSON]] {
        var res: [[JSON]] = []
        var tmp: [JSON] = []
        for run in runs {
            if str(run["text"]) == " • " {
                res.append(tmp)
                tmp = []
            } else {
                tmp.append(run)
            }
        }
        res.append(tmp)
        return res
    }

    static func clean(_ groups: [[JSON]]) -> [[JSON]] {
        let first = groups.first?.first
        if first?["navigationEndpoint"] != nil
            || (first.flatMap { str($0["text"]) }?.range(of: "[&,]", options: .regularExpression) != nil) {
            return groups
        }
        return Array(groups.dropFirst())
    }

    static func oddElements(_ runs: [JSON]) -> [JSON] {
        runs.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
    }

    // utils/Utils.kt String.parseTime
    static func parseTime(_ text: String) -> Int? {
        var normalized = ""
        for char in text {
            if let digit = char.wholeNumberValue, char.isNumber {
                normalized.append(String(digit))
            } else if ":.,：．﹕꞉∶٫".contains(char) {
                normalized.append(":")
            } else if char.isWhitespace || char.unicodeScalars.allSatisfy({ $0.properties.generalCategory == .format }) {
                continue
            } else {
                return nil
            }
        }
        let parts = normalized.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        if parts.contains(where: { $0.isEmpty || $0.count > 3 }) { return nil }
        if !(2...3).contains(parts.count) { return nil }
        if parts.dropFirst().contains(where: { !(1...2).contains($0.count) }) { return nil }
        var values: [Int] = []
        for part in parts {
            guard let value = Int(part) else { return nil }
            values.append(value)
        }
        if values.dropFirst().contains(where: { !(0...59).contains($0) }) { return nil }
        switch values.count {
        case 2: return values[0] * 60 + values[1]
        case 3: return values[0] * 3600 + values[1] * 60 + values[2]
        default: return nil
        }
    }

    // Endpoint extraction (NavigationEndpoint / Endpoint.kt)
    static func watchEndpoint(_ endpoint: JSON?) -> OTPageWatchEndpoint? {
        guard let endpoint else { return nil }
        let raw = dict(endpoint["watchEndpoint"]) ?? dict(endpoint["watchPlaylistEndpoint"])
        guard let raw else { return nil }
        let config = dict(dict(raw["watchEndpointMusicSupportedConfigs"])?["watchEndpointMusicConfig"])
        return OTPageWatchEndpoint(
            videoId: str(raw["videoId"]),
            playlistId: str(raw["playlistId"]),
            playlistSetVideoId: str(raw["playlistSetVideoId"]),
            params: str(raw["params"]),
            index: int(raw["index"]),
            musicVideoType: str(config?["musicVideoType"]))
    }

    /// NavigationEndpoint.anyWatchEndpoint (watchEndpoint ?: watchPlaylistEndpoint)
    static func anyWatchEndpoint(_ endpoint: JSON?) -> OTPageWatchEndpoint? {
        watchEndpoint(endpoint)
    }

    static func browseEndpoint(_ endpoint: JSON?) -> OTPageBrowseEndpoint? {
        guard let raw = dict(endpoint?["browseEndpoint"]),
              let browseId = str(raw["browseId"]) else { return nil }
        let config = dict(dict(raw["browseEndpointContextSupportedConfigs"])?["browseEndpointContextMusicConfig"])
        return OTPageBrowseEndpoint(browseId: browseId,
                                    params: str(raw["params"]),
                                    pageType: str(config?["pageType"]))
    }

    static func pageType(_ endpoint: JSON?) -> String? {
        browseEndpoint(endpoint)?.pageType
    }

    static func browseId(ofRun run: JSON) -> String? {
        browseEndpoint(dict(run["navigationEndpoint"]))?.browseId
    }

    // ThumbnailRenderer.getThumbnailUrl: thumbnails.lastOrNull()?.normalizedUrl
    static func thumbnailUrl(_ renderer: JSON?) -> String? {
        guard let renderer else { return nil }
        let music = dict(renderer["musicThumbnailRenderer"])
            ?? dict(renderer["croppedSquareThumbnailRenderer"])
        guard let thumbnails = dict(music?["thumbnail"])?["thumbnails"] else { return nil }
        guard let last = arr(thumbnails).last.flatMap({ dict($0) }),
              let url = str(last["url"]) else { return nil }
        return url.hasPrefix("//") ? "https:" + url : url
    }

    static func animatedBackupThumbnailUrl(_ renderer: JSON?) -> String? {
        guard let animated = dict(renderer?["musicAnimatedThumbnailRenderer"]),
              let backup = dict(animated["backupRenderer"]) else { return nil }
        // backupRenderer is itself a MusicThumbnailRenderer {thumbnail:{thumbnails}}
        guard let thumbnails = dict(backup["thumbnail"])?["thumbnails"],
              let last = arr(thumbnails).last.flatMap({ dict($0) }),
              let url = str(last["url"]) else { return nil }
        return url.hasPrefix("//") ? "https:" + url : url
    }

    static func isExplicitBadges(_ badges: Any?) -> Bool {
        arr(badges).contains { badge in
            let renderer = dict(dict(badge)?["musicInlineBadgeRenderer"])
            return str(dict(renderer?["icon"])?["iconType"]) == "MUSIC_EXPLICIT_BADGE"
        }
    }

    // MusicResponsiveListItemRenderer accessors
    static func flexColumns(_ renderer: JSON) -> [JSON] {
        arr(renderer["flexColumns"]).compactMap { dict($0) }
    }
    static func fixedColumns(_ renderer: JSON) -> [JSON] {
        arr(renderer["fixedColumns"]).compactMap { dict($0) }
    }
    /// FlexColumn.musicResponsiveListItemFlexColumnRenderer.text.runs
    static func columnRuns(_ column: JSON?) -> [JSON]? {
        guard let column else { return nil }
        let inner = dict(column["musicResponsiveListItemFlexColumnRenderer"])
            ?? dict(column["musicResponsiveListItemFixedColumnRenderer"])
        guard let text = inner?["text"] else { return nil }
        return runs(text)
    }
    static func flexColumnRuns(_ renderer: JSON, _ index: Int) -> [JSON]? {
        let cols = flexColumns(renderer)
        guard cols.indices.contains(index) else { return nil }
        return columnRuns(cols[index])
    }

    static func overlayEndpoint(_ renderer: JSON) -> JSON? {
        let overlay = dict(renderer["overlay"]) ?? dict(renderer["thumbnailOverlay"])
        let content = dict(dict(overlay?["musicItemThumbnailOverlayRenderer"])?["content"])
        let button = dict(content?["musicPlayButtonRenderer"])
        return dict(button?["playNavigationEndpoint"])
    }

    /// menu.menuRenderer.items.find { iconType == X }?.navigationEndpoint.watchPlaylistEndpoint
    static func menuWatchPlaylistEndpoint(_ renderer: JSON, iconType: String) -> OTPageWatchEndpoint? {
        for item in arr(dict(dict(renderer["menu"])?["menuRenderer"])?["items"]) {
            guard let nav = dict(dict(item)?["menuNavigationItemRenderer"]) else { continue }
            if str(dict(nav["icon"])?["iconType"]) == iconType {
                return watchEndpoint(dict(nav["navigationEndpoint"]))
            }
        }
        return nil
    }

    static func menuFirstWatchPlaylistId(_ renderer: JSON) -> String? {
        let items = arr(dict(dict(renderer["menu"])?["menuRenderer"])?["items"])
        guard let first = items.first.flatMap({ dict($0) }),
              let nav = dict(first["menuNavigationItemRenderer"]) else { return nil }
        return watchEndpoint(dict(nav["navigationEndpoint"]))?.playlistId
    }

    static func menuHasIcon(_ renderer: JSON, iconType: String) -> Bool {
        arr(dict(dict(renderer["menu"])?["menuRenderer"])?["items"]).contains {
            str(dict(dict(dict($0)?["menuNavigationItemRenderer"])?["icon"])?["iconType"]) == iconType
        }
    }

    // MusicResponsiveListItemRenderer isSong/isPlaylist/isAlbum/isArtist
    static func listIsSong(_ renderer: JSON) -> Bool {
        guard let endpoint = dict(renderer["navigationEndpoint"]) else { return true }
        return endpoint["watchEndpoint"] != nil || endpoint["watchPlaylistEndpoint"] != nil
    }
    static func listIsPlaylist(_ renderer: JSON) -> Bool {
        pageType(dict(renderer["navigationEndpoint"])) == "MUSIC_PAGE_TYPE_PLAYLIST"
    }
    static func listIsAlbum(_ renderer: JSON) -> Bool {
        let type = pageType(dict(renderer["navigationEndpoint"]))
        return type == "MUSIC_PAGE_TYPE_ALBUM" || type == "MUSIC_PAGE_TYPE_AUDIOBOOK"
    }
    static func listIsArtist(_ renderer: JSON) -> Bool {
        let type = pageType(dict(renderer["navigationEndpoint"]))
        return type == "MUSIC_PAGE_TYPE_ARTIST" || type == "MUSIC_PAGE_TYPE_LIBRARY_ARTIST"
    }

    // MusicTwoRowItemRenderer isSong/isPlaylist/isAlbum/isArtist
    static func twoRowIsSong(_ renderer: JSON) -> Bool {
        dict(renderer["navigationEndpoint"])?["watchEndpoint"] != nil
    }
    static func twoRowIsPlaylist(_ renderer: JSON) -> Bool {
        pageType(dict(renderer["navigationEndpoint"])) == "MUSIC_PAGE_TYPE_PLAYLIST"
    }
    static func twoRowIsAlbum(_ renderer: JSON) -> Bool {
        let type = pageType(dict(renderer["navigationEndpoint"]))
        return type == "MUSIC_PAGE_TYPE_ALBUM" || type == "MUSIC_PAGE_TYPE_AUDIOBOOK"
    }
    static func twoRowIsArtist(_ renderer: JSON) -> Bool {
        pageType(dict(renderer["navigationEndpoint"])) == "MUSIC_PAGE_TYPE_ARTIST"
    }

    static func twoRowThumbnailUrl(_ renderer: JSON) -> String? {
        thumbnailUrl(dict(renderer["thumbnailRenderer"]))
    }
    static func twoRowExplicit(_ renderer: JSON) -> Bool {
        isExplicitBadges(renderer["subtitleBadges"])
    }
    static func listExplicit(_ renderer: JSON) -> Bool {
        isExplicitBadges(renderer["badges"])
    }
    static func listThumbnailUrl(_ renderer: JSON) -> String? {
        thumbnailUrl(dict(renderer["thumbnail"]))
    }

    // Continuation.kt / MusicShelfRenderer.kt getItems / getContinuation
    static func shelfItems(_ contents: Any?) -> [JSON] {
        arr(contents).compactMap { dict(dict($0)?["musicResponsiveListItemRenderer"]) }
    }
    static func shelfContinuation(_ contents: Any?) -> String? {
        for content in arr(contents) {
            if let item = dict(dict(content)?["continuationItemRenderer"]) {
                return str(dict(dict(item["continuationEndpoint"])?["continuationCommand"])?["token"])
            }
        }
        return nil
    }
    static func continuationsToken(_ continuations: Any?) -> String? {
        guard let first = arr(continuations).first.flatMap({ dict($0) }) else { return nil }
        let data = dict(first["nextContinuationData"]) ?? dict(first["nextRadioContinuationData"])
        return str(data?["continuation"])
    }

    static func artists(fromRuns runs: [JSON]) -> [OTPageArtist] {
        runs.map { OTPageArtist(name: str($0["text"]) ?? "", id: browseId(ofRun: $0)) }
    }
}

// MARK: - PageHelper.kt

enum OTPageHelper {
    static func extractRuns(columns: [JSON], typeLike: String) -> [JSON] {
        var filteredRuns: [JSON] = []
        for column in columns {
            guard let runs = OTPageJSON.columnRuns(column) else { continue }
            for run in runs {
                let endpoint = OTPageJSON.dict(run["navigationEndpoint"])
                let watchConfig = OTPageJSON.dict(
                    OTPageJSON.dict(OTPageJSON.dict(endpoint?["watchEndpoint"])?["watchEndpointMusicSupportedConfigs"])?["watchEndpointMusicConfig"])
                let typeStr = OTPageJSON.str(watchConfig?["musicVideoType"])
                    ?? OTPageJSON.pageType(endpoint)
                guard let typeStr else { continue }
                if typeStr.contains(typeLike) {
                    filteredRuns.append(run)
                }
            }
        }
        return filteredRuns
    }
}

// MARK: - BrowseResult.kt

struct OTBrowseResult {
    struct Item {
        var title: String?
        var items: [OTPageItem]
    }
    var title: String?
    var thumbnail: String? = nil
    var items: [Item]

    func filterExplicit(enabled: Bool = true) -> OTBrowseResult {
        guard enabled else { return self }
        var copy = self
        copy.items = items.compactMap { item in
            let filtered = item.items.filterExplicit()
            return filtered.isEmpty ? nil : Item(title: item.title, items: filtered)
        }
        return copy
    }

    func filterVideo(enabled: Bool = true) -> OTBrowseResult {
        guard enabled else { return self }
        var copy = self
        copy.items = items.compactMap { item in
            let filtered = item.items.filterVideo()
            return filtered.isEmpty ? nil : Item(title: item.title, items: filtered)
        }
        return copy
    }
}

// MARK: - ChartsPage.kt

struct OTChartsPage {
    struct ChartSection {
        var title: String
        var items: [OTPageItem]
        var chartType: ChartType
    }
    enum ChartType {
        case trending, top, genre, newReleases
    }
    var sections: [ChartSection]
    var continuation: String?
}

// MARK: - ExplorePage.kt

struct OTExplorePage {
    var newReleaseAlbums: [OTPageAlbumItem]
    var moodAndGenres: [OTMoodAndGenres.Item]
}

// MARK: - MoodAndGenres.kt

struct OTMoodAndGenres {
    struct Item {
        var title: String
        var stripeColor: Int64
        var endpoint: OTPageBrowseEndpoint
    }
    var title: String
    var items: [Item]

    static func fromSectionListRendererContent(_ content: JSON) -> OTMoodAndGenres? {
        guard let grid = OTPageJSON.dict(content["gridRenderer"]) else { return nil }
        let header = OTPageJSON.dict(OTPageJSON.dict(grid["header"])?["gridHeaderRenderer"])
        guard let title = OTPageJSON.firstRunText(header?["title"]) else { return nil }
        let items = OTPageJSON.arr(grid["items"])
            .compactMap { OTPageJSON.dict(OTPageJSON.dict($0)?["musicNavigationButtonRenderer"]) }
            .compactMap { fromMusicNavigationButtonRenderer($0) }
        return OTMoodAndGenres(title: title, items: items)
    }

    static func fromMusicNavigationButtonRenderer(_ renderer: JSON) -> Item? {
        guard let title = OTPageJSON.firstRunText(renderer["buttonText"]) else { return nil }
        guard let stripe = OTPageJSON.dict(renderer["solid"])?["leftStripeColor"],
              let stripeColor = (stripe as? NSNumber)?.int64Value else { return nil }
        guard let endpoint = OTPageJSON.browseEndpoint(OTPageJSON.dict(renderer["clickCommand"]))
        else { return nil }
        return Item(title: title, stripeColor: stripeColor, endpoint: endpoint)
    }
}

// MARK: - NewReleaseAlbumPage.kt

enum OTNewReleaseAlbumPage {
    static func fromMusicTwoRowItemRenderer(_ renderer: JSON) -> OTPageAlbumItem? {
        guard renderer["subtitle"] != nil else { return nil }
        let subtitleRuns = OTPageJSON.runs(renderer["subtitle"])
        let subtitleGroups = OTPageJSON.splitBySeparator(subtitleRuns)
        guard let browseId = OTPageJSON.browseEndpoint(
            OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
        guard let playlistId = OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer))?.playlistId
        else { return nil }
        guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
        guard subtitleGroups.indices.contains(1) else { return nil }
        let artists = OTPageJSON.oddElements(subtitleGroups[1]).map {
            OTPageArtist(name: OTPageJSON.str($0["text"]) ?? "", id: OTPageJSON.browseId(ofRun: $0))
        }
        guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
        return OTPageAlbumItem(
            browseId: browseId,
            playlistId: playlistId,
            title: title,
            artists: artists,
            year: OTPageJSON.lastRunText(renderer["subtitle"]).flatMap(Int.init),
            thumbnail: thumbnail,
            explicit: OTPageJSON.twoRowExplicit(renderer),
            releaseType: OTPageAlbumReleaseType.fromLabel(
                subtitleGroups.first?.compactMap { OTPageJSON.str($0["text"]) }.joined()))
    }
}

// MARK: - PlaylistPage.kt

struct OTPlaylistPage {
    var playlist: OTPagePlaylistItem
    var songs: [OTPageSongItem]
    var songsContinuation: String?
    var continuation: String?

    static func fromMusicResponsiveListItemRenderer(_ renderer: JSON) -> OTPageSongItem? {
        let playlistItemData = OTPageJSON.dict(renderer["playlistItemData"])
        guard let videoId = OTPageJSON.str(playlistItemData?["videoId"]) else { return nil }
        guard let title = OTPageJSON.flexColumnRuns(renderer, 0)?.first
            .flatMap({ OTPageJSON.str($0["text"]) }) else { return nil }
        let artists = OTPageJSON.oddElements(OTPageJSON.flexColumnRuns(renderer, 1) ?? []).map {
            OTPageArtist(name: OTPageJSON.str($0["text"]) ?? "", id: OTPageJSON.browseId(ofRun: $0))
        }
        var album: OTPageAlbum? = nil
        if let run = OTPageJSON.flexColumnRuns(renderer, 2)?.first,
           let albumId = OTPageJSON.browseId(ofRun: run) {
            album = OTPageAlbum(name: OTPageJSON.str(run["text"]) ?? "", id: albumId)
        }
        let duration = OTPageJSON.fixedColumns(renderer).first
            .flatMap { OTPageJSON.columnRuns($0)?.first }
            .flatMap { OTPageJSON.str($0["text"]) }
            .flatMap(OTPageJSON.parseTime)
        guard let thumbnail = OTPageJSON.listThumbnailUrl(renderer) else { return nil }
        guard let setVideoId = OTPageJSON.str(playlistItemData?["playlistSetVideoId"]) else { return nil }
        return OTPageSongItem(
            id: videoId,
            title: title,
            artists: artists,
            album: album,
            duration: duration,
            thumbnail: thumbnail,
            explicit: OTPageJSON.listExplicit(renderer),
            endpoint: OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer)),
            setVideoId: setVideoId)
    }
}

// MARK: - HistoryPage.kt

struct OTHistoryPage {
    struct HistorySection {
        var title: String
        var songs: [OTPageSongItem]
    }
    var sections: [HistorySection]?

    static func fromMusicShelfRenderer(_ renderer: JSON) -> HistorySection {
        // Kotlin uses !! on title and contents; Swift falls back to empty.
        HistorySection(
            title: OTPageJSON.firstRunText(renderer["title"]) ?? "",
            songs: OTPageJSON.shelfItems(renderer["contents"])
                .compactMap { fromMusicResponsiveListItemRenderer($0) })
    }

    private static func fromMusicResponsiveListItemRenderer(_ renderer: JSON) -> OTPageSongItem? {
        guard let videoId = OTPageJSON.str(
            OTPageJSON.dict(renderer["playlistItemData"])?["videoId"]) else { return nil }
        guard let title = OTPageJSON.flexColumnRuns(renderer, 0)?.first
            .flatMap({ OTPageJSON.str($0["text"]) }) else { return nil }
        let artists = OTPageJSON.oddElements(OTPageJSON.flexColumnRuns(renderer, 1) ?? []).map {
            OTPageArtist(name: OTPageJSON.str($0["text"]) ?? "", id: OTPageJSON.browseId(ofRun: $0))
        }
        var album: OTPageAlbum? = nil
        if let run = OTPageJSON.flexColumnRuns(renderer, 3)?.first,
           let albumId = OTPageJSON.browseId(ofRun: run) {
            album = OTPageAlbum(name: OTPageJSON.str(run["text"]) ?? "", id: albumId)
        }
        let duration = OTPageJSON.fixedColumns(renderer).first
            .flatMap { OTPageJSON.columnRuns($0)?.first }
            .flatMap { OTPageJSON.str($0["text"]) }
            .flatMap(OTPageJSON.parseTime)
        guard let thumbnail = OTPageJSON.listThumbnailUrl(renderer) else { return nil }
        return OTPageSongItem(
            id: videoId,
            title: title,
            artists: artists,
            album: album,
            duration: duration,
            thumbnail: thumbnail,
            explicit: OTPageJSON.listExplicit(renderer),
            endpoint: OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer)))
    }
}

// MARK: - LibraryAlbumsPage.kt

struct OTLibraryAlbumsPage {
    var albums: [OTPageAlbumItem]
    var continuation: String?

    static func fromMusicTwoRowItemRenderer(_ renderer: JSON) -> OTPageAlbumItem? {
        guard let browseId = OTPageJSON.browseEndpoint(
            OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
        let playlistId = OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer))?.playlistId
            ?? OTPageJSON.menuFirstWatchPlaylistId(renderer)
            ?? "OLAK5uy_" + String(browseId.dropFirst(browseId.hasPrefix("MPREb_") ? 6 : 0))
        guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
        guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
        return OTPageAlbumItem(
            browseId: browseId,
            playlistId: playlistId,
            title: title,
            artists: nil,
            year: OTPageJSON.lastRunText(renderer["subtitle"]).flatMap(Int.init),
            thumbnail: thumbnail,
            explicit: OTPageJSON.twoRowExplicit(renderer))
    }
}

// MARK: - ArtistItemsContinuationPage.kt / LibraryContinuationPage.kt /
//         PlaylistContinuationPage.kt

struct OTArtistItemsContinuationPage {
    var items: [OTPageItem]
    var continuation: String?
}

struct OTLibraryContinuationPage {
    var items: [OTPageItem]
    var continuation: String?
}

struct OTPlaylistContinuationPage {
    var songs: [OTPageSongItem]
    var continuation: String?
}

// MARK: - AlbumPage.kt
// `response` is the raw BrowseResponse JSON dictionary.

struct OTAlbumPage {
    var album: OTPageAlbumItem
    var songs: [OTPageSongItem]
    var otherVersions: [OTPageAlbumItem]

    static func getPlaylistId(response: JSON) -> String? {
        if let url = OTPageJSON.str(
            OTPageJSON.dict(OTPageJSON.dict(response["microformat"])?["microformatDataRenderer"])?["urlCanonical"]) {
            let afterList = url.components(separatedBy: "list=").dropFirst().joined(separator: "list=")
            let candidate = afterList.components(separatedBy: "&").first ?? ""
            if !candidate.trimmingCharacters(in: .whitespaces).isEmpty {
                return candidate
            }
        }
        for button in OTPageJSON.arr(getHeader(response: response)?["buttons"]) {
            let renderer = OTPageJSON.dict(OTPageJSON.dict(button)?["musicPlayButtonRenderer"])
            if let playlistId = OTPageJSON.anyWatchEndpoint(
                OTPageJSON.dict(renderer?["playNavigationEndpoint"]))?.playlistId {
                return playlistId
            }
        }
        let detailHeader = OTPageJSON.dict(OTPageJSON.dict(response["header"])?["musicDetailHeaderRenderer"])
        let topButtons = OTPageJSON.arr(
            OTPageJSON.dict(OTPageJSON.dict(detailHeader?["menu"])?["menuRenderer"])?["topLevelButtons"])
        for button in topButtons {
            let renderer = OTPageJSON.dict(OTPageJSON.dict(button)?["buttonRenderer"])
            if let playlistId = OTPageJSON.anyWatchEndpoint(
                OTPageJSON.dict(renderer?["navigationEndpoint"]))?.playlistId {
                return playlistId
            }
        }
        return nil
    }

    static func getTitle(response: JSON) -> String? {
        let header = OTPageJSON.dict(response["header"])
        let title = getHeader(response: response)?["title"]
            ?? OTPageJSON.dict(header?["musicDetailHeaderRenderer"])?["title"]
            ?? OTPageJSON.dict(header?["musicHeaderRenderer"])?["title"]
        return OTPageJSON.firstRunText(title)
    }

    static func getYear(response: JSON) -> Int? {
        let header = OTPageJSON.dict(response["header"])
        let subtitle = getHeader(response: response)?["subtitle"]
            ?? OTPageJSON.dict(header?["musicDetailHeaderRenderer"])?["subtitle"]
            ?? OTPageJSON.dict(header?["musicHeaderRenderer"])?["subtitle"]
        return OTPageJSON.lastRunText(subtitle).flatMap(Int.init)
    }

    static func getThumbnail(response: JSON) -> String? {
        let header = OTPageJSON.dict(response["header"])
        let detail = OTPageJSON.dict(header?["musicDetailHeaderRenderer"])
        let visual = OTPageJSON.dict(header?["musicVisualHeaderRenderer"])
        return OTPageJSON.thumbnailUrl(OTPageJSON.dict(response["background"]))
            ?? OTPageJSON.thumbnailUrl(OTPageJSON.dict(getHeader(response: response)?["thumbnail"]))
            ?? OTPageJSON.thumbnailUrl(OTPageJSON.dict(detail?["thumbnail"]))
            ?? OTPageJSON.thumbnailUrl(OTPageJSON.dict(visual?["foregroundThumbnail"]))
            ?? OTPageJSON.thumbnailUrl(OTPageJSON.dict(visual?["thumbnail"]))
    }

    static func getDescription(response: JSON) -> String? {
        for section in getSectionContents(response: response) {
            let shelf = OTPageJSON.dict(section["musicDescriptionShelfRenderer"])
            if let text = OTPageJSON.joinedRunsText(shelf?["description"]),
               !text.trimmingCharacters(in: .whitespaces).isEmpty {
                return text
            }
        }
        return nil
    }

    static func getArtists(response: JSON) -> [OTPageArtist] {
        let header = OTPageJSON.dict(response["header"])
        if let runs = getHeader(response: response).map({ OTPageJSON.runs($0["straplineTextOne"]) }),
           getHeader(response: response)?["straplineTextOne"] != nil {
            return OTPageJSON.artists(fromRuns: OTPageJSON.oddElements(runs))
        }
        if let subtitle = OTPageJSON.dict(header?["musicDetailHeaderRenderer"])?["subtitle"] {
            let groups = OTPageJSON.splitBySeparator(OTPageJSON.runs(subtitle))
            if groups.indices.contains(1) {
                return OTPageJSON.artists(fromRuns: OTPageJSON.oddElements(groups[1]))
            }
        }
        if let strapline = OTPageJSON.dict(header?["musicHeaderRenderer"])?["straplineTextOne"] {
            return OTPageJSON.artists(fromRuns: OTPageJSON.oddElements(OTPageJSON.runs(strapline)))
        }
        return []
    }

    private static func getHeader(response: JSON) -> JSON? {
        for section in getSectionContents(response: response) {
            if let header = OTPageJSON.dict(section["musicResponsiveHeaderRenderer"]) {
                return header
            }
            let editable = OTPageJSON.dict(section["musicEditablePlaylistDetailHeaderRenderer"])
            if let header = OTPageJSON.dict(
                OTPageJSON.dict(editable?["header"])?["musicResponsiveHeaderRenderer"]) {
                return header
            }
        }
        return nil
    }

    static func getSongRenderers(response: JSON) -> [JSON] {
        for section in getSectionContents(response: response) {
            if let shelf = OTPageJSON.dict(section["musicShelfRenderer"]) {
                let items = OTPageJSON.shelfItems(shelf["contents"])
                if hasTrackCandidates(items) { return items }
            }
            if let shelf = OTPageJSON.dict(section["musicPlaylistShelfRenderer"]) {
                let items = OTPageJSON.shelfItems(shelf["contents"])
                if hasTrackCandidates(items) { return items }
            }
            let itemSection = OTPageJSON.dict(section["itemSectionRenderer"])
            for content in OTPageJSON.arr(itemSection?["contents"]) {
                if let shelf = OTPageJSON.dict(OTPageJSON.dict(content)?["musicShelfRenderer"]) {
                    let items = OTPageJSON.shelfItems(shelf["contents"])
                    if hasTrackCandidates(items) { return items }
                }
            }
        }
        return []
    }

    static func getSongs(response: JSON, album: OTPageAlbumItem? = nil) -> [OTPageSongItem] {
        getSongRenderers(response: response).compactMap { getSong(renderer: $0, album: album) }
    }

    static func getSongContinuation(response: JSON) -> String? {
        for section in getSectionContents(response: response) {
            for key in ["musicShelfRenderer", "musicPlaylistShelfRenderer"] {
                if let shelf = OTPageJSON.dict(section[key]),
                   hasTrackCandidates(OTPageJSON.shelfItems(shelf["contents"])) {
                    if let continuation = OTPageJSON.shelfContinuation(shelf["contents"]) {
                        return continuation
                    }
                    if let continuation = OTPageJSON.continuationsToken(shelf["continuations"]) {
                        return continuation
                    }
                }
            }
            let itemSection = OTPageJSON.dict(section["itemSectionRenderer"])
            for content in OTPageJSON.arr(itemSection?["contents"]) {
                if let shelf = OTPageJSON.dict(OTPageJSON.dict(content)?["musicShelfRenderer"]),
                   hasTrackCandidates(OTPageJSON.shelfItems(shelf["contents"])) {
                    if let continuation = OTPageJSON.shelfContinuation(shelf["contents"]) {
                        return continuation
                    }
                    if let continuation = OTPageJSON.continuationsToken(shelf["continuations"]) {
                        return continuation
                    }
                }
            }
        }
        return nil
    }

    static func getContinuationSongRenderers(response: JSON) -> [JSON] {
        var appended: [Any] = []
        for action in OTPageJSON.arr(response["onResponseReceivedActions"]) {
            let append = OTPageJSON.dict(OTPageJSON.dict(action)?["appendContinuationItemsAction"])
            appended.append(contentsOf: OTPageJSON.arr(append?["continuationItems"]))
        }
        let appendedItems = OTPageJSON.shelfItems(appended)
        if hasTrackCandidates(appendedItems) { return appendedItems }

        let continuationContents = OTPageJSON.dict(response["continuationContents"])
        for key in ["musicPlaylistShelfContinuation", "musicShelfContinuation"] {
            let shelf = OTPageJSON.dict(continuationContents?[key])
            let items = OTPageJSON.shelfItems(shelf?["contents"])
            if hasTrackCandidates(items) { return items }
        }
        return []
    }

    static func getContinuationSongs(response: JSON,
                                     album: OTPageAlbumItem? = nil) -> [OTPageSongItem] {
        getContinuationSongRenderers(response: response)
            .compactMap { getSong(renderer: $0, album: album) }
    }

    static func getNextSongContinuation(response: JSON) -> String? {
        var appended: [Any] = []
        for action in OTPageJSON.arr(response["onResponseReceivedActions"]) {
            let append = OTPageJSON.dict(OTPageJSON.dict(action)?["appendContinuationItemsAction"])
            appended.append(contentsOf: OTPageJSON.arr(append?["continuationItems"]))
        }
        if let continuation = OTPageJSON.shelfContinuation(appended) {
            return continuation
        }
        let continuationContents = OTPageJSON.dict(response["continuationContents"])
        for key in ["musicPlaylistShelfContinuation", "musicShelfContinuation"] {
            let shelf = OTPageJSON.dict(continuationContents?[key])
            if let continuation = OTPageJSON.shelfContinuation(shelf?["contents"]) {
                return continuation
            }
            if let continuation = OTPageJSON.continuationsToken(shelf?["continuations"]) {
                return continuation
            }
        }
        return nil
    }

    static func getSong(renderer: JSON, album: OTPageAlbumItem? = nil) -> OTPageSongItem? {
        let title = OTPageJSON.flexColumnRuns(renderer, 0)?.first
            .flatMap { OTPageJSON.str($0["text"]) }
            ?? OTPageHelper.extractRuns(columns: OTPageJSON.flexColumns(renderer),
                                        typeLike: "MUSIC_VIDEO").first
                .flatMap { OTPageJSON.str($0["text"]) }
        guard let title else { return nil }

        let duration = findDuration(renderer: renderer)
        let videoId = OTPageJSON.str(OTPageJSON.dict(renderer["playlistItemData"])?["videoId"])
            ?? OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer))?.videoId
            ?? OTPageJSON.watchEndpoint(OTPageJSON.dict(renderer["navigationEndpoint"]))?.videoId
        guard let videoId else { return nil }

        let thumbnail = OTPageJSON.listThumbnailUrl(renderer)
            ?? OTPageJSON.animatedBackupThumbnailUrl(OTPageJSON.dict(renderer["thumbnail"]))
            ?? album?.thumbnail
        guard let thumbnail else { return nil }

        let songAlbum: OTPageAlbum?
        if let album {
            songAlbum = OTPageAlbum(name: album.title, id: album.browseId)
        } else if let run = findAlbumRun(renderer: renderer),
                  let browseId = OTPageJSON.browseId(ofRun: run) {
            songAlbum = OTPageAlbum(name: OTPageJSON.str(run["text"]) ?? "", id: browseId)
        } else {
            songAlbum = nil
        }

        var artists = OTPageJSON.artists(fromRuns: OTPageHelper.extractRuns(
            columns: OTPageJSON.flexColumns(renderer), typeLike: "MUSIC_PAGE_TYPE_ARTIST"))
        if artists.isEmpty {
            artists = album?.artists ?? []
        }

        return OTPageSongItem(
            id: videoId,
            title: title,
            artists: artists,
            album: songAlbum,
            duration: duration,
            thumbnail: thumbnail,
            explicit: OTPageJSON.listExplicit(renderer),
            endpoint: OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer))
                ?? OTPageJSON.watchEndpoint(OTPageJSON.dict(renderer["navigationEndpoint"])))
    }

    private static func getSectionContents(response: JSON) -> [JSON] {
        var contents: [JSON] = []
        let root = OTPageJSON.dict(response["contents"])
        contents.append(contentsOf: OTPageJSON.arr(
            OTPageJSON.dict(root?["sectionListRenderer"])?["contents"]).compactMap { OTPageJSON.dict($0) })
        for key in ["singleColumnBrowseResultsRenderer", "twoColumnBrowseResultsRenderer"] {
            let tabs = OTPageJSON.arr(OTPageJSON.dict(root?[key])?["tabs"])
            let tab = OTPageJSON.dict(tabs.first.flatMap { OTPageJSON.dict($0)?["tabRenderer"] })
            let sectionList = OTPageJSON.dict(OTPageJSON.dict(tab?["content"])?["sectionListRenderer"])
            contents.append(contentsOf: OTPageJSON.arr(sectionList?["contents"])
                .compactMap { OTPageJSON.dict($0) })
        }
        let secondary = OTPageJSON.dict(
            OTPageJSON.dict(root?["twoColumnBrowseResultsRenderer"])?["secondaryContents"])
        contents.append(contentsOf: OTPageJSON.arr(
            OTPageJSON.dict(secondary?["sectionListRenderer"])?["contents"])
            .compactMap { OTPageJSON.dict($0) })
        return contents
    }

    private static func findDuration(renderer: JSON) -> Int? {
        for column in OTPageJSON.fixedColumns(renderer) {
            for run in OTPageJSON.columnRuns(column) ?? [] {
                if let parsed = OTPageJSON.str(run["text"]).flatMap(OTPageJSON.parseTime) {
                    return parsed
                }
            }
        }
        for column in OTPageJSON.flexColumns(renderer) {
            for run in OTPageJSON.columnRuns(column) ?? [] {
                if let parsed = OTPageJSON.str(run["text"]).flatMap(OTPageJSON.parseTime) {
                    return parsed
                }
            }
        }
        return nil
    }

    private static func findAlbumRun(renderer: JSON) -> JSON? {
        for column in OTPageJSON.flexColumns(renderer) {
            for run in OTPageJSON.columnRuns(column) ?? [] {
                if OTPageJSON.pageType(OTPageJSON.dict(run["navigationEndpoint"]))?
                    .contains("ALBUM") == true {
                    return run
                }
            }
        }
        return nil
    }

    private static func hasTrackCandidates(_ items: [JSON]) -> Bool {
        items.contains { isTrackCandidate($0) }
    }

    private static func isTrackCandidate(_ renderer: JSON) -> Bool {
        if OTPageJSON.str(OTPageJSON.dict(renderer["playlistItemData"])?["videoId"]) != nil {
            return true
        }
        if OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer))?.videoId != nil {
            return true
        }
        if OTPageJSON.watchEndpoint(OTPageJSON.dict(renderer["navigationEndpoint"]))?.videoId != nil {
            return true
        }
        return findDuration(renderer: renderer) != nil
    }
}

// MARK: - ArtistPage.kt

struct OTArtistSection {
    var title: String
    var items: [OTPageItem]
    var moreEndpoint: OTPageBrowseEndpoint?
}

struct OTArtistPage {
    var artist: OTPageArtistItem
    var sections: [OTArtistSection]
    var description: String?

    static func fromSectionListRendererContent(_ content: JSON) -> OTArtistSection? {
        if let shelf = OTPageJSON.dict(content["musicShelfRenderer"]) {
            return fromMusicShelfRenderer(shelf)
        }
        if let shelf = OTPageJSON.dict(content["musicCarouselShelfRenderer"]) {
            return fromMusicCarouselShelfRenderer(shelf)
        }
        return nil
    }

    private static func fromMusicShelfRenderer(_ renderer: JSON) -> OTArtistSection? {
        let items = OTPageJSON.shelfItems(renderer["contents"])
            .compactMap { fromMusicResponsiveListItemRenderer($0) }
            .map { OTPageItem.song($0) }
        guard !items.isEmpty else { return nil }
        let titleRun = OTPageJSON.runs(renderer["title"]).first
        return OTArtistSection(
            title: titleRun.flatMap { OTPageJSON.str($0["text"]) } ?? "",
            items: items,
            moreEndpoint: titleRun.flatMap {
                OTPageJSON.browseEndpoint(OTPageJSON.dict($0["navigationEndpoint"]))
            })
    }

    private static func fromMusicCarouselShelfRenderer(_ renderer: JSON) -> OTArtistSection? {
        let header = OTPageJSON.dict(
            OTPageJSON.dict(renderer["header"])?["musicCarouselShelfBasicHeaderRenderer"])
        guard let title = OTPageJSON.firstRunText(header?["title"]) else { return nil }
        let items = OTPageJSON.arr(renderer["contents"])
            .compactMap { OTPageJSON.dict(OTPageJSON.dict($0)?["musicTwoRowItemRenderer"]) }
            .compactMap { fromMusicTwoRowItemRenderer($0) }
        guard !items.isEmpty else { return nil }
        let moreButton = OTPageJSON.dict(
            OTPageJSON.dict(header?["moreContentButton"])?["buttonRenderer"])
        return OTArtistSection(
            title: title,
            items: items,
            moreEndpoint: OTPageJSON.browseEndpoint(
                OTPageJSON.dict(moreButton?["navigationEndpoint"])))
    }

    private static func fromMusicResponsiveListItemRenderer(_ renderer: JSON) -> OTPageSongItem? {
        guard let videoId = OTPageJSON.str(
            OTPageJSON.dict(renderer["playlistItemData"])?["videoId"]) else { return nil }
        guard let title = OTPageJSON.flexColumnRuns(renderer, 0)?.first
            .flatMap({ OTPageJSON.str($0["text"]) }) else { return nil }
        var artistRuns = OTPageHelper.extractRuns(
            columns: OTPageJSON.flexColumns(renderer), typeLike: "MUSIC_PAGE_TYPE_ARTIST")
        if artistRuns.isEmpty {
            guard let fallback = OTPageJSON.flexColumnRuns(renderer, 1) else { return nil }
            artistRuns = fallback
        }
        let artists = OTPageJSON.artists(fromRuns: OTPageJSON.oddElements(artistRuns))
        var albumRuns = OTPageHelper.extractRuns(
            columns: OTPageJSON.flexColumns(renderer), typeLike: "MUSIC_PAGE_TYPE_ALBUM")
        if albumRuns.isEmpty {
            albumRuns = OTPageJSON.flexColumnRuns(renderer, 3) ?? []
        }
        var album: OTPageAlbum? = nil
        if let run = albumRuns.first, let albumId = OTPageJSON.browseId(ofRun: run) {
            album = OTPageAlbum(name: OTPageJSON.str(run["text"]) ?? "", id: albumId)
        }
        guard let thumbnail = OTPageJSON.listThumbnailUrl(renderer) else { return nil }
        return OTPageSongItem(
            id: videoId,
            title: title,
            artists: artists,
            album: album,
            duration: nil,
            thumbnail: thumbnail,
            explicit: OTPageJSON.listExplicit(renderer),
            endpoint: OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer)))
    }

    private static func fromMusicTwoRowItemRenderer(_ renderer: JSON) -> OTPageItem? {
        if OTPageJSON.twoRowIsSong(renderer) {
            guard let videoId = OTPageJSON.watchEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.videoId else { return nil }
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            var artists: [OTPageArtist] = []
            if let run = OTPageJSON.runs(renderer["subtitle"]).first {
                artists = [OTPageArtist(name: OTPageJSON.str(run["text"]) ?? "",
                                        id: OTPageJSON.browseId(ofRun: run))]
            }
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            return .song(OTPageSongItem(
                id: videoId, title: title, artists: artists, album: nil, duration: nil,
                thumbnail: thumbnail, explicit: OTPageJSON.twoRowExplicit(renderer)))
        }
        if OTPageJSON.twoRowIsAlbum(renderer) {
            guard let browseId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let playlistId = OTPageJSON.anyWatchEndpoint(
                OTPageJSON.overlayEndpoint(renderer))?.playlistId else { return nil }
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            return .album(OTPageAlbumItem(
                browseId: browseId, playlistId: playlistId, title: title, artists: nil,
                year: OTPageJSON.lastRunText(renderer["subtitle"]).flatMap(Int.init),
                thumbnail: thumbnail, explicit: OTPageJSON.twoRowExplicit(renderer)))
        }
        if OTPageJSON.twoRowIsPlaylist(renderer) {
            guard let rawId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            guard let authorName = OTPageJSON.lastRunText(renderer["subtitle"]) else { return nil }
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            guard let playEndpoint = OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer))
            else { return nil }
            guard let shuffleEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                renderer, iconType: "MUSIC_SHUFFLE") else { return nil }
            guard let radioEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                renderer, iconType: "MIX") else { return nil }
            return .playlist(OTPagePlaylistItem(
                id: rawId.hasPrefix("VL") ? String(rawId.dropFirst(2)) : rawId,
                title: title,
                author: OTPageArtist(name: authorName, id: nil),
                songCountText: nil,
                thumbnail: thumbnail,
                playEndpoint: playEndpoint,
                shuffleEndpoint: shuffleEndpoint,
                radioEndpoint: radioEndpoint))
        }
        if OTPageJSON.twoRowIsArtist(renderer) {
            guard let browseId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let title = OTPageJSON.lastRunText(renderer["title"]) else { return nil }
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            var channelId: String? = nil
            for item in OTPageJSON.arr(OTPageJSON.dict(OTPageJSON.dict(renderer["menu"])?["menuRenderer"])?["items"]) {
                guard let toggle = OTPageJSON.dict(OTPageJSON.dict(item)?["toggleMenuServiceItemRenderer"])
                else { continue }
                if OTPageJSON.str(OTPageJSON.dict(toggle["defaultIcon"])?["iconType"]) == "SUBSCRIBE" {
                    let subscribe = OTPageJSON.dict(
                        OTPageJSON.dict(toggle["defaultServiceEndpoint"])?["subscribeEndpoint"])
                    channelId = OTPageJSON.arr(subscribe?["channelIds"]).first as? String
                }
            }
            guard let shuffleEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                renderer, iconType: "MUSIC_SHUFFLE") else { return nil }
            guard let radioEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                renderer, iconType: "MIX") else { return nil }
            return .artist(OTPageArtistItem(
                id: browseId, title: title, thumbnail: thumbnail, channelId: channelId,
                shuffleEndpoint: shuffleEndpoint, radioEndpoint: radioEndpoint))
        }
        return nil
    }
}

// MARK: - HomePage.kt

struct OTHomePage {
    struct Chip {
        var title: String
        var endpoint: OTPageBrowseEndpoint?
        var deselectEndPoint: OTPageBrowseEndpoint?

        static func fromChipCloudChipRenderer(_ renderer: JSON) -> Chip? {
            // renderer is SectionListRenderer.Header.ChipCloudRenderer.Chip
            guard let chip = OTPageJSON.dict(renderer["chipCloudChipRenderer"]) else { return nil }
            guard let title = OTPageJSON.firstRunText(chip["text"]) else { return nil }
            return Chip(
                title: title,
                endpoint: OTPageJSON.browseEndpoint(OTPageJSON.dict(chip["navigationEndpoint"])),
                deselectEndPoint: OTPageJSON.browseEndpoint(
                    OTPageJSON.dict(chip["onDeselectedCommand"])))
        }
    }

    struct Section {
        var title: String
        var label: String?
        var thumbnail: String?
        var endpoint: OTPageBrowseEndpoint?
        var items: [OTPageItem]

        static func fromMusicCarouselShelfRenderer(_ renderer: JSON) -> Section? {
            let header = OTPageJSON.dict(
                OTPageJSON.dict(renderer["header"])?["musicCarouselShelfBasicHeaderRenderer"])
            guard let title = OTPageJSON.firstRunText(header?["title"]) else { return nil }
            let items = OTPageJSON.arr(renderer["contents"])
                .compactMap { OTPageJSON.dict(OTPageJSON.dict($0)?["musicTwoRowItemRenderer"]) }
                .compactMap { fromMusicTwoRowItemRenderer($0) }
            guard !items.isEmpty else { return nil }
            let moreButton = OTPageJSON.dict(
                OTPageJSON.dict(header?["moreContentButton"])?["buttonRenderer"])
            return Section(
                title: title,
                label: OTPageJSON.firstRunText(header?["strapline"]),
                thumbnail: OTPageJSON.thumbnailUrl(OTPageJSON.dict(header?["thumbnail"])),
                endpoint: OTPageJSON.browseEndpoint(
                    OTPageJSON.dict(moreButton?["navigationEndpoint"])),
                items: items)
        }

        private static func fromMusicTwoRowItemRenderer(_ renderer: JSON) -> OTPageItem? {
            if OTPageJSON.twoRowIsSong(renderer) {
                guard renderer["subtitle"] != nil else { return nil }
                let subtitleRuns = OTPageJSON.runs(renderer["subtitle"])
                let artistRuns = subtitleRuns.filter {
                    OTPageJSON.browseId(ofRun: $0)?.hasPrefix("UC") == true
                }
                let albumRuns = subtitleRuns.filter {
                    !(OTPageJSON.browseId(ofRun: $0)?.hasPrefix("UC") == true)
                }
                var artists: [OTPageArtist] = []
                for run in artistRuns {
                    guard let id = OTPageJSON.browseId(ofRun: run) else { return nil }
                    artists.append(OTPageArtist(name: OTPageJSON.str(run["text"]) ?? "", id: id))
                }
                guard let videoId = OTPageJSON.watchEndpoint(
                    OTPageJSON.dict(renderer["navigationEndpoint"]))?.videoId else { return nil }
                guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
                var album: OTPageAlbum? = nil
                if let run = albumRuns.first(where: {
                    OTPageJSON.browseId(ofRun: $0)?.hasPrefix("MPREb_") == true
                }) {
                    guard let endpoint = OTPageJSON.browseEndpoint(
                        OTPageJSON.dict(run["navigationEndpoint"])) else { return nil }
                    album = OTPageAlbum(name: OTPageJSON.str(run["text"]) ?? "", id: endpoint.browseId)
                }
                guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
                return .song(OTPageSongItem(
                    id: videoId, title: title, artists: artists, album: album, duration: nil,
                    thumbnail: thumbnail, explicit: OTPageJSON.twoRowExplicit(renderer)))
            }
            if OTPageJSON.twoRowIsAlbum(renderer) {
                guard let browseId = OTPageJSON.browseEndpoint(
                    OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
                guard let playlistId = OTPageJSON.watchEndpoint(
                    OTPageJSON.overlayEndpoint(renderer))?.playlistId else { return nil }
                guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
                var artists: [OTPageArtist]? = nil
                if renderer["subtitle"] != nil {
                    artists = OTPageJSON.artists(fromRuns: Array(
                        OTPageJSON.oddElements(OTPageJSON.runs(renderer["subtitle"])).dropFirst()))
                }
                guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
                return .album(OTPageAlbumItem(
                    browseId: browseId, playlistId: playlistId, title: title,
                    artists: artists, year: nil, thumbnail: thumbnail,
                    explicit: OTPageJSON.twoRowExplicit(renderer)))
            }
            if OTPageJSON.twoRowIsPlaylist(renderer) {
                guard let rawId = OTPageJSON.browseEndpoint(
                    OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
                guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
                guard let authorName = OTPageJSON.lastRunText(renderer["subtitle"]) else { return nil }
                guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
                guard let playEndpoint = OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer))
                else { return nil }
                guard let shuffleEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                    renderer, iconType: "MUSIC_SHUFFLE") else { return nil }
                return .playlist(OTPagePlaylistItem(
                    id: rawId.hasPrefix("VL") ? String(rawId.dropFirst(2)) : rawId,
                    title: title,
                    author: OTPageArtist(name: authorName, id: nil),
                    songCountText: nil,
                    thumbnail: thumbnail,
                    playEndpoint: playEndpoint,
                    shuffleEndpoint: shuffleEndpoint,
                    radioEndpoint: OTPageJSON.menuWatchPlaylistEndpoint(renderer, iconType: "MIX")))
            }
            if OTPageJSON.twoRowIsArtist(renderer) {
                guard let browseId = OTPageJSON.browseEndpoint(
                    OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
                guard let title = OTPageJSON.lastRunText(renderer["title"]) else { return nil }
                guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
                guard let shuffleEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                    renderer, iconType: "MUSIC_SHUFFLE") else { return nil }
                guard let radioEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                    renderer, iconType: "MIX") else { return nil }
                return .artist(OTPageArtistItem(
                    id: browseId, title: title, thumbnail: thumbnail,
                    shuffleEndpoint: shuffleEndpoint, radioEndpoint: radioEndpoint))
            }
            return nil
        }
    }

    var chips: [Chip]?
    var sections: [Section]
    var continuation: String? = nil

    func filterExplicit(enabled: Bool = true) -> OTHomePage {
        guard enabled else { return self }
        var copy = self
        copy.sections = sections.map { section in
            var section = section
            section.items = section.items.filterExplicit()
            return section
        }
        return copy
    }
}

// MARK: - LibraryPage.kt

struct OTLibraryPage {
    var items: [OTPageItem]
    var continuation: String?

    static func fromMusicTwoRowItemRenderer(_ renderer: JSON) -> OTPageItem? {
        if OTPageJSON.twoRowIsAlbum(renderer) {
            guard let browseId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            let playlistId = OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer))?.playlistId
                ?? OTPageJSON.menuFirstWatchPlaylistId(renderer)
                ?? "OLAK5uy_" + String(browseId.dropFirst(browseId.hasPrefix("MPREb_") ? 6 : 0))
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            return .album(OTPageAlbumItem(
                browseId: browseId, playlistId: playlistId, title: title,
                artists: parseArtists(runs: renderer["subtitle"] == nil
                    ? nil : OTPageJSON.runs(renderer["subtitle"])),
                year: OTPageJSON.lastRunText(renderer["subtitle"]).flatMap(Int.init),
                thumbnail: thumbnail, explicit: OTPageJSON.twoRowExplicit(renderer)))
        }
        if OTPageJSON.twoRowIsPlaylist(renderer) {
            guard let rawId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            return .playlist(OTPagePlaylistItem(
                id: rawId.hasPrefix("VL") ? String(rawId.dropFirst(2)) : rawId,
                title: title,
                author: nil,
                songCountText: OTPageJSON.lastRunText(renderer["subtitle"]),
                thumbnail: thumbnail,
                playEndpoint: OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer)),
                shuffleEndpoint: OTPageJSON.menuWatchPlaylistEndpoint(
                    renderer, iconType: "MUSIC_SHUFFLE"),
                radioEndpoint: OTPageJSON.menuWatchPlaylistEndpoint(renderer, iconType: "MIX"),
                isEditable: OTPageJSON.menuHasIcon(renderer, iconType: "EDIT")))
        }
        if OTPageJSON.twoRowIsArtist(renderer) {
            guard let browseId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let title = OTPageJSON.lastRunText(renderer["title"]) else { return nil }
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            guard let shuffleEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                renderer, iconType: "MUSIC_SHUFFLE") else { return nil }
            guard let radioEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                renderer, iconType: "MIX") else { return nil }
            return .artist(OTPageArtistItem(
                id: browseId, title: title, thumbnail: thumbnail,
                shuffleEndpoint: shuffleEndpoint, radioEndpoint: radioEndpoint))
        }
        return nil
    }

    static func fromMusicResponsiveListItemRenderer(_ renderer: JSON) -> OTPageItem? {
        if OTPageJSON.listIsSong(renderer) {
            guard let videoId = OTPageJSON.str(
                OTPageJSON.dict(renderer["playlistItemData"])?["videoId"]) else { return nil }
            guard let title = OTPageJSON.flexColumnRuns(renderer, 0)?.first
                .flatMap({ OTPageJSON.str($0["text"]) }) else { return nil }
            var artists: [OTPageArtist] = []
            if let runs = OTPageJSON.flexColumnRuns(renderer, 1) {
                for run in OTPageJSON.oddElements(runs) {
                    guard let id = OTPageJSON.browseId(ofRun: run) else { return nil }
                    artists.append(OTPageArtist(name: OTPageJSON.str(run["text"]) ?? "", id: id))
                }
            }
            var album: OTPageAlbum? = nil
            if let run = OTPageJSON.flexColumnRuns(renderer, 2)?.first {
                guard let albumId = OTPageJSON.browseId(ofRun: run) else { return nil }
                album = OTPageAlbum(name: OTPageJSON.str(run["text"]) ?? "", id: albumId)
            }
            let duration = OTPageJSON.fixedColumns(renderer).first
                .flatMap { OTPageJSON.columnRuns($0)?.first }
                .flatMap { OTPageJSON.str($0["text"]) }
                .flatMap(OTPageJSON.parseTime)
            guard let thumbnail = OTPageJSON.listThumbnailUrl(renderer) else { return nil }
            return .song(OTPageSongItem(
                id: videoId, title: title, artists: artists, album: album,
                duration: duration, thumbnail: thumbnail,
                explicit: OTPageJSON.listExplicit(renderer),
                endpoint: OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer))))
        }
        if OTPageJSON.listIsArtist(renderer) {
            guard let browseId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let title = OTPageJSON.flexColumnRuns(renderer, 0)?.first
                .flatMap({ OTPageJSON.str($0["text"]) }) else { return nil }
            guard let thumbnail = OTPageJSON.listThumbnailUrl(renderer) else { return nil }
            return .artist(OTPageArtistItem(
                id: browseId, title: title, thumbnail: thumbnail,
                shuffleEndpoint: OTPageJSON.menuWatchPlaylistEndpoint(
                    renderer, iconType: "MUSIC_SHUFFLE"),
                radioEndpoint: OTPageJSON.menuWatchPlaylistEndpoint(renderer, iconType: "MIX")))
        }
        return nil
    }

    private static func parseArtists(runs: [JSON]?) -> [OTPageArtist] {
        var artists: [OTPageArtist] = []
        if let runs {
            for run in runs where run["navigationEndpoint"] != nil {
                // Kotlin: browseId!! — skip instead of crashing on malformed run.
                guard let id = OTPageJSON.browseId(ofRun: run) else { continue }
                artists.append(OTPageArtist(name: OTPageJSON.str(run["text"]) ?? "", id: id))
            }
        }
        return artists
    }
}

// MARK: - NextPage.kt

struct OTNextResult {
    var title: String? = nil
    var items: [OTPageSongItem]
    var currentIndex: Int? = nil
    var lyricsEndpoint: OTPageBrowseEndpoint? = nil
    var relatedEndpoint: OTPageBrowseEndpoint? = nil
    var continuation: String?
    var endpoint: OTPageWatchEndpoint
}

enum OTNextPage {
    static func fromPlaylistPanelVideoRenderer(_ renderer: JSON) -> OTPageSongItem? {
        guard renderer["longBylineText"] != nil else { return nil }
        let longByLineRuns = OTPageJSON.splitBySeparator(OTPageJSON.runs(renderer["longBylineText"]))
        guard let videoId = OTPageJSON.str(renderer["videoId"]) else { return nil }
        guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
        guard let firstGroup = longByLineRuns.first else { return nil }
        let artists = OTPageJSON.artists(fromRuns: OTPageJSON.oddElements(firstGroup))
        var album: OTPageAlbum? = nil
        if longByLineRuns.indices.contains(1),
           let run = longByLineRuns[1].first,
           OTPageJSON.browseEndpoint(OTPageJSON.dict(run["navigationEndpoint"])) != nil,
           let albumId = OTPageJSON.browseId(ofRun: run) {
            album = OTPageAlbum(name: OTPageJSON.str(run["text"]) ?? "", id: albumId)
        }
        guard let duration = OTPageJSON.firstRunText(renderer["lengthText"])
            .flatMap(OTPageJSON.parseTime) else { return nil }
        let thumbnails = OTPageJSON.arr(OTPageJSON.dict(renderer["thumbnail"])?["thumbnails"])
        guard let lastThumb = thumbnails.last.flatMap({ OTPageJSON.dict($0) }),
              var thumbnail = OTPageJSON.str(lastThumb["url"]) else { return nil }
        if thumbnail.hasPrefix("//") { thumbnail = "https:" + thumbnail }
        return OTPageSongItem(
            id: videoId, title: title, artists: artists, album: album,
            duration: duration, thumbnail: thumbnail,
            explicit: OTPageJSON.isExplicitBadges(renderer["badges"]))
    }
}

// MARK: - SearchPage.kt

struct OTSearchResult {
    var items: [OTPageItem]
    var continuation: String? = nil
}

enum OTSearchPage {
    static func toYTItem(renderer: JSON) -> OTPageItem? {
        guard let title = titleText(renderer) else { return nil }
        let thumbnail = OTPageJSON.listThumbnailUrl(renderer)
        let metadata = metadataGroups(renderer, clean: true)
        if OTPageJSON.listIsSong(renderer) {
            let endpoint = watchEndpoint(renderer)
            guard let videoId = OTPageJSON.str(
                OTPageJSON.dict(renderer["playlistItemData"])?["videoId"]) ?? endpoint?.videoId
            else { return nil }
            var album: OTPageAlbum? = nil
            if metadata.indices.contains(1), let run = metadata[1].first,
               OTPageJSON.browseEndpoint(OTPageJSON.dict(run["navigationEndpoint"])) != nil,
               let albumId = OTPageJSON.browseId(ofRun: run) {
                album = OTPageAlbum(name: OTPageJSON.str(run["text"]) ?? "", id: albumId)
            }
            guard let thumbnail else { return nil }
            return .song(OTPageSongItem(
                id: videoId, title: title,
                artists: toArtists(metadata.first),
                album: album,
                duration: duration(metadata),
                thumbnail: thumbnail,
                explicit: isExplicit(renderer),
                endpoint: endpoint))
        }
        if OTPageJSON.listIsArtist(renderer) {
            guard let browseId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            return .artist(OTPageArtistItem(
                id: browseId, title: title, thumbnail: thumbnail,
                playEndpoint: watchEndpoint(renderer),
                shuffleEndpoint: OTPageJSON.menuWatchPlaylistEndpoint(
                    renderer, iconType: "MUSIC_SHUFFLE"),
                radioEndpoint: OTPageJSON.menuWatchPlaylistEndpoint(renderer, iconType: "MIX")))
        }
        if OTPageJSON.listIsAlbum(renderer) {
            guard let browseId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let playlistId = watchEndpoint(renderer)?.playlistId else { return nil }
            guard let thumbnail else { return nil }
            let artists = toArtists(metadata.first)
            return .album(OTPageAlbumItem(
                browseId: browseId, playlistId: playlistId, title: title,
                artists: artists.isEmpty ? nil : artists,
                year: year(metadata),
                thumbnail: thumbnail,
                explicit: isExplicit(renderer)))
        }
        if OTPageJSON.listIsPlaylist(renderer) {
            let playlistMetadata = metadataGroups(renderer, clean: false)
            let rawId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId
                ?? watchEndpoint(renderer)?.playlistId
            guard let rawId else { return nil }
            return .playlist(OTPagePlaylistItem(
                id: rawId.hasPrefix("VL") ? String(rawId.dropFirst(2)) : rawId,
                title: title,
                author: playlistAuthor(playlistMetadata),
                songCountText: lastText(playlistMetadata),
                thumbnail: thumbnail,
                playEndpoint: watchEndpoint(renderer),
                shuffleEndpoint: OTPageJSON.menuWatchPlaylistEndpoint(
                    renderer, iconType: "MUSIC_SHUFFLE"),
                radioEndpoint: OTPageJSON.menuWatchPlaylistEndpoint(renderer, iconType: "MIX")))
        }
        return nil
    }

    // SearchPage.kt private extensions
    static func titleText(_ renderer: JSON) -> String? {
        guard let runs = OTPageJSON.flexColumnRuns(renderer, 0) else { return nil }
        let text = runs.compactMap { OTPageJSON.str($0["text"]) }.joined()
        return text.trimmingCharacters(in: .whitespaces).isEmpty ? nil : text
    }

    static func isExplicit(_ renderer: JSON) -> Bool {
        OTPageJSON.isExplicitBadges(renderer["badges"])
    }

    static func metadataGroups(_ renderer: JSON, clean: Bool = true) -> [[JSON]] {
        var groups: [[JSON]] = []
        for column in OTPageJSON.flexColumns(renderer).dropFirst() {
            groups.append(contentsOf: OTPageJSON.splitBySeparator(
                OTPageJSON.columnRuns(column) ?? []))
        }
        return clean ? OTPageJSON.clean(groups) : groups
    }

    static func watchEndpoint(_ renderer: JSON) -> OTPageWatchEndpoint? {
        OTPageJSON.anyWatchEndpoint(OTPageJSON.dict(renderer["navigationEndpoint"]))
            ?? OTPageJSON.anyWatchEndpoint(OTPageJSON.overlayEndpoint(renderer))
    }

    static func toArtists(_ runs: [JSON]?) -> [OTPageArtist] {
        OTPageJSON.artists(fromRuns: OTPageJSON.oddElements(runs ?? []))
    }

    static func duration(_ groups: [[JSON]]) -> Int? {
        for group in groups.reversed() {
            for run in group.reversed() {
                if let parsed = OTPageJSON.str(run["text"]).flatMap(OTPageJSON.parseTime) {
                    return parsed
                }
            }
        }
        return nil
    }

    static func year(_ groups: [[JSON]]) -> Int? {
        for group in groups.reversed() {
            for run in group.reversed() {
                if let parsed = OTPageJSON.str(run["text"]).flatMap(Int.init) {
                    return parsed
                }
            }
        }
        return nil
    }

    static func playlistAuthor(_ groups: [[JSON]]) -> OTPageArtist? {
        let authorIndex = groups.count >= 3 ? 1 : 0
        guard groups.indices.contains(authorIndex),
              let run = groups[authorIndex].first else { return nil }
        return OTPageArtist(name: OTPageJSON.str(run["text"]) ?? "",
                            id: OTPageJSON.browseId(ofRun: run))
    }

    static func lastText(_ groups: [[JSON]]) -> String? {
        guard let last = groups.last else { return nil }
        let text = last.compactMap { OTPageJSON.str($0["text"]) }.joined()
        return text.trimmingCharacters(in: .whitespaces).isEmpty ? nil : text
    }
}

// MARK: - ArtistItemsPage.kt

struct OTArtistItemsPage {
    var title: String
    var items: [OTPageItem]
    var continuation: String?

    static func fromMusicResponsiveListItemRenderer(_ renderer: JSON) -> OTPageSongItem? {
        guard let videoId = OTPageJSON.str(
            OTPageJSON.dict(renderer["playlistItemData"])?["videoId"]) else { return nil }
        guard let title = OTPageJSON.flexColumnRuns(renderer, 0)?.first
            .flatMap({ OTPageJSON.str($0["text"]) }) else { return nil }
        guard let artistRuns = OTPageJSON.flexColumnRuns(renderer, 1) else { return nil }
        let artists = OTPageJSON.artists(fromRuns: OTPageJSON.oddElements(artistRuns))
        var album: OTPageAlbum? = nil
        if let run = OTPageJSON.flexColumnRuns(renderer, 3)?.first {
            guard let albumId = OTPageJSON.browseId(ofRun: run) else { return nil }
            album = OTPageAlbum(name: OTPageJSON.str(run["text"]) ?? "", id: albumId)
        }
        guard let duration = OTPageJSON.fixedColumns(renderer).first
            .flatMap({ OTPageJSON.columnRuns($0)?.first })
            .flatMap({ OTPageJSON.str($0["text"]) })
            .flatMap(OTPageJSON.parseTime) else { return nil }
        guard let thumbnail = OTPageJSON.listThumbnailUrl(renderer) else { return nil }
        return OTPageSongItem(
            id: videoId, title: title, artists: artists, album: album,
            duration: duration, thumbnail: thumbnail,
            explicit: OTPageJSON.listExplicit(renderer),
            endpoint: OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer)))
    }

    static func fromMusicTwoRowItemRenderer(_ renderer: JSON) -> OTPageItem? {
        if OTPageJSON.twoRowIsAlbum(renderer) {
            guard let browseId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let playlistId = OTPageJSON.anyWatchEndpoint(
                OTPageJSON.overlayEndpoint(renderer))?.playlistId else { return nil }
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            return .album(OTPageAlbumItem(
                browseId: browseId, playlistId: playlistId, title: title, artists: nil,
                year: OTPageJSON.lastRunText(renderer["subtitle"]).flatMap(Int.init),
                thumbnail: thumbnail, explicit: OTPageJSON.twoRowExplicit(renderer)))
        }
        // Video
        if OTPageJSON.twoRowIsSong(renderer) {
            guard let videoId = OTPageJSON.watchEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.videoId else { return nil }
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            guard renderer["subtitle"] != nil,
                  let firstGroup = OTPageJSON.splitBySeparator(
                    OTPageJSON.runs(renderer["subtitle"])).first else { return nil }
            let artists = OTPageJSON.artists(fromRuns: OTPageJSON.oddElements(firstGroup))
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            return .song(OTPageSongItem(
                id: videoId, title: title, artists: artists, album: nil, duration: nil,
                thumbnail: thumbnail,
                endpoint: OTPageJSON.watchEndpoint(
                    OTPageJSON.dict(renderer["navigationEndpoint"]))))
        }
        if OTPageJSON.twoRowIsPlaylist(renderer) {
            guard let rawId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            let subtitleRuns = OTPageJSON.runs(renderer["subtitle"])
            var author: OTPageArtist? = nil
            if subtitleRuns.indices.contains(2) {
                let run = subtitleRuns[2]
                author = OTPageArtist(name: OTPageJSON.str(run["text"]) ?? "",
                                      id: OTPageJSON.browseId(ofRun: run))
            }
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            guard let playEndpoint = OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer))
            else { return nil }
            guard let shuffleEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                renderer, iconType: "MUSIC_SHUFFLE") else { return nil }
            guard let radioEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                renderer, iconType: "MIX") else { return nil }
            return .playlist(OTPagePlaylistItem(
                id: rawId.hasPrefix("VL") ? String(rawId.dropFirst(2)) : rawId,
                title: title,
                author: author,
                songCountText: subtitleRuns.indices.contains(4)
                    ? OTPageJSON.str(subtitleRuns[4]["text"]) : nil,
                thumbnail: thumbnail,
                playEndpoint: playEndpoint,
                shuffleEndpoint: shuffleEndpoint,
                radioEndpoint: radioEndpoint))
        }
        return nil
    }
}

// MARK: - RelatedPage.kt

struct OTRelatedPage {
    var songs: [OTPageSongItem]
    var albums: [OTPageAlbumItem]
    var artists: [OTPageArtistItem]
    var playlists: [OTPagePlaylistItem]

    static func fromMusicResponsiveListItemRenderer(_ renderer: JSON) -> OTPageSongItem? {
        guard let videoId = OTPageJSON.str(
            OTPageJSON.dict(renderer["playlistItemData"])?["videoId"]) else { return nil }
        guard let title = OTPageJSON.flexColumnRuns(renderer, 0)?.first
            .flatMap({ OTPageJSON.str($0["text"]) }) else { return nil }
        guard let artistRuns = OTPageJSON.flexColumnRuns(renderer, 1) else { return nil }
        let artists = OTPageJSON.artists(fromRuns: OTPageJSON.oddElements(artistRuns))
        var album: OTPageAlbum? = nil
        if let run = OTPageJSON.flexColumnRuns(renderer, 2)?.first {
            guard let albumId = OTPageJSON.browseId(ofRun: run) else { return nil }
            album = OTPageAlbum(name: OTPageJSON.str(run["text"]) ?? "", id: albumId)
        }
        guard let thumbnail = OTPageJSON.listThumbnailUrl(renderer) else { return nil }
        return OTPageSongItem(
            id: videoId, title: title, artists: artists, album: album,
            duration: nil, thumbnail: thumbnail,
            explicit: OTPageJSON.listExplicit(renderer))
    }

    static func fromMusicTwoRowItemRenderer(_ renderer: JSON) -> OTPageItem? {
        if OTPageJSON.twoRowIsAlbum(renderer) {
            guard let browseId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let playlistId = OTPageJSON.watchEndpoint(
                OTPageJSON.overlayEndpoint(renderer))?.playlistId else { return nil }
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            var artistId: String? = nil
            for item in OTPageJSON.arr(OTPageJSON.dict(OTPageJSON.dict(renderer["menu"])?["menuRenderer"])?["items"]) {
                guard let nav = OTPageJSON.dict(OTPageJSON.dict(item)?["menuNavigationItemRenderer"])
                else { continue }
                if OTPageJSON.str(OTPageJSON.dict(nav["icon"])?["iconType"]) == "ARTIST" {
                    artistId = OTPageJSON.browseEndpoint(
                        OTPageJSON.dict(nav["navigationEndpoint"]))?.browseId
                }
            }
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            return .album(OTPageAlbumItem(
                browseId: browseId, playlistId: playlistId, title: title,
                artists: [OTPageArtist(name: "", id: artistId)],
                year: OTPageJSON.lastRunText(renderer["subtitle"]).flatMap(Int.init),
                thumbnail: thumbnail, explicit: OTPageJSON.twoRowExplicit(renderer)))
        }
        if OTPageJSON.twoRowIsPlaylist(renderer) {
            guard let rawId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            guard let playEndpoint = OTPageJSON.watchEndpoint(OTPageJSON.overlayEndpoint(renderer))
            else { return nil }
            guard let shuffleEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                renderer, iconType: "MUSIC_SHUFFLE") else { return nil }
            return .playlist(OTPagePlaylistItem(
                id: rawId.hasPrefix("VL") ? String(rawId.dropFirst(2)) : rawId,
                title: title,
                author: nil,
                songCountText: OTPageJSON.lastRunText(renderer["subtitle"]),
                thumbnail: thumbnail,
                playEndpoint: playEndpoint,
                shuffleEndpoint: shuffleEndpoint,
                radioEndpoint: OTPageJSON.menuWatchPlaylistEndpoint(renderer, iconType: "MIX")))
        }
        if OTPageJSON.twoRowIsArtist(renderer) {
            guard let browseId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            guard let thumbnail = OTPageJSON.twoRowThumbnailUrl(renderer) else { return nil }
            guard let shuffleEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                renderer, iconType: "MUSIC_SHUFFLE") else { return nil }
            guard let radioEndpoint = OTPageJSON.menuWatchPlaylistEndpoint(
                renderer, iconType: "MIX") else { return nil }
            return .artist(OTPageArtistItem(
                id: browseId, title: title, thumbnail: thumbnail,
                shuffleEndpoint: shuffleEndpoint, radioEndpoint: radioEndpoint))
        }
        return nil
    }
}

// MARK: - SearchSuggestionPage.kt

enum OTSearchSuggestionPage {
    static func fromMusicResponsiveListItemRenderer(_ renderer: JSON) -> OTPageItem? {
        if OTPageJSON.listIsSong(renderer) {
            guard let videoId = OTPageJSON.str(
                OTPageJSON.dict(renderer["playlistItemData"])?["videoId"]) else { return nil }
            guard let title = OTPageJSON.flexColumnRuns(renderer, 0)?.first
                .flatMap({ OTPageJSON.str($0["text"]) }) else { return nil }
            guard let secondColumn = OTPageJSON.flexColumnRuns(renderer, 1) else { return nil }
            let groups = OTPageJSON.splitBySeparator(secondColumn)
            guard groups.indices.contains(1) else { return nil }
            let artists = OTPageJSON.artists(fromRuns: OTPageJSON.oddElements(groups[1]))
            var album: OTPageAlbum? = nil
            if let run = OTPageJSON.flexColumnRuns(renderer, 2)?.first {
                guard let albumId = OTPageJSON.browseId(ofRun: run) else { return nil }
                album = OTPageAlbum(name: OTPageJSON.str(run["text"]) ?? "", id: albumId)
            }
            guard let thumbnail = OTPageJSON.listThumbnailUrl(renderer) else { return nil }
            return .song(OTPageSongItem(
                id: videoId, title: title, artists: artists, album: album,
                duration: nil, thumbnail: thumbnail,
                explicit: OTPageJSON.listExplicit(renderer)))
        }
        if OTPageJSON.listIsArtist(renderer) {
            guard let browseId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let title = OTPageJSON.flexColumnRuns(renderer, 0)?.first
                .flatMap({ OTPageJSON.str($0["text"]) }) else { return nil }
            guard let thumbnail = OTPageJSON.listThumbnailUrl(renderer) else { return nil }
            return .artist(OTPageArtistItem(
                id: browseId, title: title, thumbnail: thumbnail,
                shuffleEndpoint: OTPageJSON.menuWatchPlaylistEndpoint(
                    renderer, iconType: "MUSIC_SHUFFLE"),
                radioEndpoint: OTPageJSON.menuWatchPlaylistEndpoint(renderer, iconType: "MIX")))
        }
        if OTPageJSON.listIsAlbum(renderer) {
            guard let secondColumn = OTPageJSON.flexColumnRuns(renderer, 1) else { return nil }
            let secondaryLine = OTPageJSON.splitBySeparator(secondColumn)
            guard let browseId = OTPageJSON.browseEndpoint(
                OTPageJSON.dict(renderer["navigationEndpoint"]))?.browseId else { return nil }
            guard let playlistId = OTPageJSON.menuWatchPlaylistEndpoint(
                renderer, iconType: "MUSIC_SHUFFLE")?.playlistId else { return nil }
            guard let title = OTPageJSON.flexColumnRuns(renderer, 0)?.first
                .flatMap({ OTPageJSON.str($0["text"]) }) else { return nil }
            guard secondaryLine.indices.contains(1) else { return nil }
            let artists = OTPageJSON.artists(
                fromRuns: OTPageJSON.oddElements(secondaryLine[1]))
            guard let thumbnail = OTPageJSON.listThumbnailUrl(renderer) else { return nil }
            return .album(OTPageAlbumItem(
                browseId: browseId, playlistId: playlistId, title: title,
                artists: artists,
                year: secondaryLine.last?.first
                    .flatMap { OTPageJSON.str($0["text"]) }.flatMap(Int.init),
                thumbnail: thumbnail,
                explicit: OTPageJSON.listExplicit(renderer)))
        }
        return nil
    }
}

// MARK: - SearchSummaryPage.kt

struct OTSearchSummary {
    var title: String
    var items: [OTPageItem]
}

struct OTSearchSummaryPage {
    var summaries: [OTSearchSummary]

    func filterExplicit(enabled: Bool) -> OTSearchSummaryPage {
        guard enabled else { return self }
        return OTSearchSummaryPage(summaries: summaries.compactMap { summary in
            let filtered = summary.items.filterExplicit()
            return filtered.isEmpty
                ? nil : OTSearchSummary(title: summary.title, items: filtered)
        })
    }

    func filterVideo(enabled: Bool) -> OTSearchSummaryPage {
        guard enabled else { return self }
        return OTSearchSummaryPage(summaries: summaries.compactMap { summary in
            let filtered = summary.items.filterVideo()
            return filtered.isEmpty
                ? nil : OTSearchSummary(title: summary.title, items: filtered)
        })
    }

    static func fromMusicCardShelfRenderer(_ renderer: JSON) -> OTPageItem? {
        let subtitle: [[JSON]]? = renderer["subtitle"] == nil
            ? nil : OTPageJSON.splitBySeparator(OTPageJSON.runs(renderer["subtitle"]))
        let onTap = OTPageJSON.dict(renderer["onTap"])
        if let watch = OTPageJSON.watchEndpoint(onTap) {
            guard let videoId = watch.videoId else { return nil }
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            guard let subtitle, subtitle.indices.contains(1) else { return nil }
            let artists = OTPageJSON.artists(fromRuns: OTPageJSON.oddElements(subtitle[1]))
            var album: OTPageAlbum? = nil
            if subtitle.indices.contains(2), let run = subtitle[2].first,
               OTPageJSON.browseEndpoint(OTPageJSON.dict(run["navigationEndpoint"])) != nil,
               let albumId = OTPageJSON.browseId(ofRun: run) {
                album = OTPageAlbum(name: OTPageJSON.str(run["text"]) ?? "", id: albumId)
            }
            guard let thumbnail = OTPageJSON.thumbnailUrl(
                OTPageJSON.dict(renderer["thumbnail"])) else { return nil }
            return .song(OTPageSongItem(
                id: videoId, title: title, artists: artists, album: album,
                duration: subtitle.last?.first
                    .flatMap { OTPageJSON.str($0["text"]) }.flatMap(OTPageJSON.parseTime),
                thumbnail: thumbnail,
                explicit: OTPageJSON.isExplicitBadges(renderer["subtitleBadges"])))
        }
        if let browse = OTPageJSON.browseEndpoint(onTap), browse.isArtistEndpoint {
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            guard let thumbnail = OTPageJSON.thumbnailUrl(
                OTPageJSON.dict(renderer["thumbnail"])) else { return nil }
            guard let shuffleEndpoint = cardButtonEndpoint(renderer, iconType: "MUSIC_SHUFFLE")
            else { return nil }
            guard let radioEndpoint = cardButtonEndpoint(renderer, iconType: "MIX")
            else { return nil }
            return .artist(OTPageArtistItem(
                id: browse.browseId, title: title, thumbnail: thumbnail,
                shuffleEndpoint: shuffleEndpoint, radioEndpoint: radioEndpoint))
        }
        if let browse = OTPageJSON.browseEndpoint(onTap), browse.isAlbumEndpoint {
            guard let title = OTPageJSON.firstRunText(renderer["title"]) else { return nil }
            guard let firstButton = OTPageJSON.arr(renderer["buttons"]).first
                .flatMap({ OTPageJSON.dict(OTPageJSON.dict($0)?["buttonRenderer"]) }),
                  let playlistId = OTPageJSON.anyWatchEndpoint(
                    OTPageJSON.dict(firstButton["command"]))?.playlistId else { return nil }
            guard let subtitle, subtitle.indices.contains(1) else { return nil }
            let artists = OTPageJSON.artists(fromRuns: OTPageJSON.oddElements(subtitle[1]))
            guard let thumbnail = OTPageJSON.thumbnailUrl(
                OTPageJSON.dict(renderer["thumbnail"])) else { return nil }
            return .album(OTPageAlbumItem(
                browseId: browse.browseId, playlistId: playlistId, title: title,
                artists: artists, year: nil, thumbnail: thumbnail,
                explicit: OTPageJSON.isExplicitBadges(renderer["subtitleBadges"])))
        }
        if let browse = OTPageJSON.browseEndpoint(onTap), browse.isPlaylistEndpoint {
            let header = OTPageJSON.dict(
                OTPageJSON.dict(renderer["header"])?["musicCardShelfHeaderBasicRenderer"])
            guard let title = OTPageJSON.joinedRunsText(header?["title"]) else { return nil }
            guard let authorName = OTPageJSON.joinedRunsText(renderer["subtitle"])
            else { return nil }
            guard let thumbnail = OTPageJSON.thumbnailUrl(
                OTPageJSON.dict(renderer["thumbnail"])) else { return nil }
            guard let playEndpoint = cardButtonEndpoint(renderer, iconType: "PLAY_ARROW")
            else { return nil }
            guard let shuffleEndpoint = cardButtonEndpoint(renderer, iconType: "MUSIC_SHUFFLE")
            else { return nil }
            return .playlist(OTPagePlaylistItem(
                id: browse.browseId.hasPrefix("VL")
                    ? String(browse.browseId.dropFirst(2)) : browse.browseId,
                title: title,
                author: OTPageArtist(name: authorName, id: nil),
                songCountText: nil,
                thumbnail: thumbnail,
                playEndpoint: playEndpoint,
                shuffleEndpoint: shuffleEndpoint,
                radioEndpoint: nil))
        }
        return nil
    }

    private static func cardButtonEndpoint(_ renderer: JSON,
                                           iconType: String) -> OTPageWatchEndpoint? {
        for button in OTPageJSON.arr(renderer["buttons"]) {
            guard let buttonRenderer = OTPageJSON.dict(
                OTPageJSON.dict(button)?["buttonRenderer"]) else { continue }
            if OTPageJSON.str(OTPageJSON.dict(buttonRenderer["icon"])?["iconType"]) == iconType {
                return OTPageJSON.watchEndpoint(OTPageJSON.dict(buttonRenderer["command"]))
            }
        }
        return nil
    }

    static func fromMusicResponsiveListItemRenderer(_ renderer: JSON) -> OTPageItem? {
        OTSearchPage.toYTItem(renderer: renderer)
    }
}

// MARK: - NewPipe.kt
// iOS-IMPOSSIBLE parts (captioned, not silently dropped):
//  - NewPipeExtractor (org.schabi.newpipe) is a JVM library; there is no iOS
//    equivalent, so signatureCipher/cipher JS deobfuscation cannot run here.
//    Android itself already skips it (see getStreamUrl below) and throws to
//    trigger the next-client fallback — the same behavior is kept.
//  - OkHttp proxy/timeout downloader -> URLSession equivalent below.

enum OTNewPipeError: Error {
    case recaptcha(url: String)
    case parsing(String)
}

struct OTNewPipeResponse {
    var statusCode: Int
    var statusMessage: String
    var headers: [String: [String]]
    var body: String
    var latestUrl: String
}

/// NewPipeDownloaderImpl: 15s connect / 30s read+write / 45s call timeouts,
/// default web User-Agent, HTTP 429 -> ReCaptchaException.
struct OTNewPipeDownloader {
    var proxy: [AnyHashable: Any]? = nil  // URLSession proxy dict; nil = direct
    static let userAgentWeb =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

    func execute(httpMethod: String, url: String,
                 headers: [String: [String]],
                 dataToSend: Data?) async throws -> OTNewPipeResponse {
        guard let requestUrl = URL(string: url) else {
            throw OTNewPipeError.parsing("Invalid URL: \(url)")
        }
        var request = URLRequest(url: requestUrl)
        request.httpMethod = httpMethod
        request.httpBody = dataToSend
        request.timeoutInterval = 45
        var hasUserAgent = false
        for (headerName, headerValueList) in headers {
            if headerName.lowercased() == "user-agent", !headerValueList.isEmpty {
                hasUserAgent = true
            }
            if headerValueList.count > 1 {
                request.setValue(headerValueList.joined(separator: ", "),
                                 forHTTPHeaderField: headerName)
            } else if headerValueList.count == 1 {
                request.setValue(headerValueList[0], forHTTPHeaderField: headerName)
            }
        }
        if !hasUserAgent {
            request.setValue(Self.userAgentWeb, forHTTPHeaderField: "User-Agent")
        }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 45
        if let proxy { config.connectionProxyDictionary = proxy }
        let session = URLSession(configuration: config)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw OTNewPipeError.parsing("Non-HTTP response for \(url)")
        }
        if http.statusCode == 429 {
            throw OTNewPipeError.recaptcha(url: url)
        }
        var responseHeaders: [String: [String]] = [:]
        for (key, value) in http.allHeaderFields {
            responseHeaders[String(describing: key)] = [String(describing: value)]
        }
        return OTNewPipeResponse(
            statusCode: http.statusCode,
            statusMessage: HTTPURLResponse.localizedString(forStatusCode: http.statusCode),
            headers: responseHeaders,
            body: String(data: data, encoding: .utf8) ?? "",
            latestUrl: http.url?.absoluteString ?? url)
    }
}

enum OTNewPipeUtils {
    /// Android stub: runCatching { 0 }
    static func getSignatureTimestamp(videoId: String) -> Result<Int, Error> {
        .success(0)
    }

    /// format is a PlayerResponse.StreamingData.Format JSON dictionary.
    /// appendGvsPoToken is injected by the caller (YouTube.appendGvsPoToken);
    /// default is identity, matching a client without a GVS PoToken.
    static func getStreamUrl(
        format: JSON,
        videoId: String,
        appendGvsPoToken: (String) -> String = { $0 }
    ) -> Result<String, Error> {
        if let directUrl = OTPageJSON.str(format["url"]) {
            return .success(appendGvsPoToken(directUrl))
        }
        let cipherString = OTPageJSON.str(format["signatureCipher"])
            ?? OTPageJSON.str(format["cipher"])
        guard cipherString != nil else {
            return .failure(OTNewPipeError.parsing("Could not find format url"))
        }
        // Same as Android: skip NewPipe JS deobfuscation, fail so the caller
        // falls back to the next client with direct URLs.
        return .failure(OTNewPipeError.parsing(
            "Ciphered streams require NewPipe JS deobfuscation which is unavailable for this "
            + "extractor version; use fallback client with direct URLs instead."))
    }
}
