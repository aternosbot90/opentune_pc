import Foundation

// Line-by-line port of the remaining :innertube YouTube API surface.
// Kotlin -> Swift mapping:
//   innertube/YouTube.kt        -> extension InnerTube (this file)
//   innertube/InnerTube.kt      -> endpoint names + request bodies below
//   innertube/models/body/*.kt  -> JSON bodies built inline (same field names)
//   innertube/pages/*.kt        -> AccountInfo / ItemsPage / SongsPage /
//                                  MoodGenreSection result types below
//   innertube/models/Continuation.kt -> continuationToken(in:)
// Already ported in InnerTube.swift: home/explore/charts/newReleases/
// moodAndGenres(basic)/browse/search/searchSuggestions/album/artist/
// playlist/next/playerStream. This file adds everything else YouTube.kt has:
// accountInfo, library*, liked, history, playlist CRUD, like/subscribe,
// queue, transcript, lyrics/related endpoints, and all continuations.
//
// Login note (same as Android setLogin=true): these calls only return data
// when the user cookie is stored in PrefKey.innertubeCookie; InnerTube.post
// already attaches it. Android also sends dataSyncId + SAPISIDHASH auth
// headers (InnerTube.ytClient) which the current post() does not — account
// endpoints may 401 until that header support lands in InnerTube.swift.

/// models/AccountInfo.kt
struct AccountInfo: Hashable {
    var name: String
    var email: String?
    var channelHandle: String?
    var thumbnailURL: URL?
}

/// pages/LibraryPage.kt / ArtistItemsPage.kt / SearchPage.kt (SearchResult):
/// a page of items plus the token for the next page.
struct ItemsPage {
    var title: String?
    var items: [YTItem]
    var continuation: String?
}

/// pages/PlaylistContinuationPage.kt
struct SongsPage {
    var songs: [SongItem]
    var continuation: String?
}

/// pages/MoodAndGenres.kt
struct MoodGenreSection: Identifiable {
    var id = UUID()
    var title: String
    var items: [MoodGenreItem]
}

struct MoodGenreItem: Identifiable, Hashable {
    var id: String { browseId + (params ?? "") }
    var title: String
    var stripeColor: Int64          // ARGB, MusicNavigationButtonRenderer.solid.leftStripeColor
    var browseId: String
    var params: String?
}

extension InnerTube {

    // MARK: - Continuation plumbing (models/Continuation.kt, getContinuation)

    /// Kotlin: List<Continuation>.getContinuation() +
    /// MusicShelfRenderer.Content.getContinuation() (continuationItemRenderer).
    func continuationToken(in root: Any?) -> String? {
        for renderer in JSONWalk.collect(root, key: "continuationItemRenderer") {
            if let token = JSONWalk.str(JSONWalk.dict(
                JSONWalk.dict(renderer["continuationEndpoint"])?["continuationCommand"])?["token"]),
               !token.isEmpty {
                return token
            }
        }
        for key in ["nextContinuationData", "nextRadioContinuationData"] {
            for data in JSONWalk.collect(root, key: key) {
                if let token = JSONWalk.str(data["continuation"]), !token.isEmpty {
                    return token
                }
            }
        }
        return nil
    }

    /// InnerTube.browse(continuation:) — BrowseBody with continuation set.
    func browseContinuation(_ continuation: String, browseId: String? = nil) async throws -> JSON {
        var body: JSON = ["continuation": continuation]
        if let browseId { body["browseId"] = browseId }
        return try await post("browse", body: body)
    }

    private func parseSongs(from root: Any?) -> [SongItem] {
        parseItems(root).compactMap { if case .song(let s) = $0 { return s }; return nil }
    }

    // MARK: - Account (YouTube.accountInfo, InnerTube.accountMenu)

    func accountInfo() async throws -> AccountInfo {
        // AccountMenuBody(deviceTheme/userInterfaceTheme defaults)
        let json = try await post("account/account_menu", body: [
            "deviceTheme": "DEVICE_THEME_SELECTED",
            "userInterfaceTheme": "USER_INTERFACE_THEME_DARK",
        ])
        guard let header = JSONWalk.first(json, key: "activeAccountHeaderRenderer") else {
            throw InnerTubeError.parse("Failed to get account info - user may not be logged in")
        }
        let name = JSONWalk.runsText(header["accountName"])
        guard !name.isEmpty else {
            throw InnerTubeError.parse("Failed to get account info - user may not be logged in")
        }
        var thumbnail: URL?
        var bestWidth = -1
        for thumbs in JSONWalk.collect(header, key: "thumbnails") {
            for entry in JSONWalk.arr(thumbs["thumbnails"]) {
                guard let dict = JSONWalk.dict(entry),
                      let url = JSONWalk.str(dict["url"]) else { continue }
                let width = (dict["width"] as? Int) ?? 0
                if width > bestWidth { bestWidth = width; thumbnail = URL(string: url) }
            }
        }
        return AccountInfo(
            name: name,
            email: JSONWalk.runsText(header["email"]).nilIfEmpty,
            channelHandle: JSONWalk.runsText(header["channelHandle"]).nilIfEmpty,
            thumbnailURL: thumbnail)
    }

    // MARK: - Library (YouTube.library / libraryContinuation / libraryRecentActivity)

    /// YouTube.LibraryFilter tokens (continuation-based library filters).
    enum LibraryFilterToken {
        static let recentActivity = "4qmFsgIrEhdGRW11c2ljX2xpYnJhcnlfbGFuZGluZxoQZ2dNR0tnUUlCaEFCb0FZQg%3D%3D"
        static let recentlyPlayed = "4qmFsgIrEhdGRW11c2ljX2xpYnJhcnlfbGFuZGluZxoQZ2dNR0tnUUlCUkFCb0FZQg%3D%3D"
        static let playlistsAlphabetical = "4qmFsgIrEhdGRW11c2ljX2xpa2VkX3BsYXlsaXN0cxoQZ2dNR0tnUUlBUkFBb0FZQg%3D%3D"
        static let playlistsRecentlySaved = "4qmFsgIrEhdGRW11c2ljX2xpa2VkX3BsYXlsaXN0cxoQZ2dNR0tnUUlBQkFCb0FZQg%3D%3D"
    }

    /// YouTube.library(browseId, tabIndex) — grid or shelf contents of one tab.
    func library(browseId: String, tabIndex: Int = 0) async throws -> ItemsPage {
        let json = try await browse(browseId: browseId)
        let tabs = JSONWalk.collect(json, key: "tabRenderer")
        let scope: Any? = tabs.indices.contains(tabIndex) ? tabs[tabIndex] : json
        let items = parseItems(scope)
        return ItemsPage(title: nil, items: items,
                         continuation: items.isEmpty ? nil : continuationToken(in: scope))
    }

    func libraryContinuation(_ continuation: String) async throws -> ItemsPage {
        let json = try await browseContinuation(continuation)
        let items = parseItems(json)
        return ItemsPage(title: nil, items: items,
                         continuation: items.isEmpty ? nil : continuationToken(in: json))
    }

    /// AccountViewModel / HomeViewModel library shelves.
    func libraryPlaylists() async throws -> ItemsPage {
        try await library(browseId: "FEmusic_liked_playlists")
    }

    func libraryAlbums() async throws -> ItemsPage {
        try await library(browseId: "FEmusic_liked_albums")
    }

    func libraryArtists() async throws -> ItemsPage {
        try await library(browseId: "FEmusic_library_corpus_artists")
    }

    /// YouTube.libraryRecentActivity — browse with the filter continuation.
    func libraryRecentActivity() async throws -> ItemsPage {
        let json = try await browseContinuation(LibraryFilterToken.recentActivity)
        return ItemsPage(title: nil, items: parseItems(json), continuation: nil)
    }

    // MARK: - Liked songs + history

    /// FEmusic_liked_videos shelf (liked songs), with continuation.
    func likedSongs() async throws -> SongsPage {
        let json = try await browse(browseId: "FEmusic_liked_videos")
        let songs = parseSongs(from: json)
        return SongsPage(songs: songs,
                         continuation: songs.isEmpty ? nil : continuationToken(in: json))
    }

    /// The auto "Liked Music" playlist (LM), full PlaylistPage via VL browse.
    func likedMusicPlaylist() async throws -> PlaylistPage {
        try await playlist(browseId: "VLLM")
    }

    /// YouTube.musicHistory — FEmusic_history, one section per shelf
    /// (pages/HistoryPage.kt: title + songs).
    func musicHistory() async throws -> [HomeSection] {
        let json = try await browse(browseId: "FEmusic_history")
        return parseSections(json)
    }

    // MARK: - Playlist CRUD (InnerTube.createPlaylist/editPlaylist/deletePlaylist)

    /// playlist/create — CreatePlaylistBody(title, privacyStatus, videoIds).
    /// Returns the new playlistId (CreatePlaylistResponse.playlistId).
    func createPlaylist(title: String, privacyStatus: String = "PRIVATE",
                        videoIds: [String]? = nil) async throws -> String {
        var body: JSON = ["title": title, "privacyStatus": privacyStatus]
        if let videoIds { body["videoIds"] = videoIds }
        let json = try await post("playlist/create", body: body)
        guard let playlistId = JSONWalk.str(json["playlistId"]), !playlistId.isEmpty else {
            throw InnerTubeError.parse("Create playlist failed: no playlistId in response")
        }
        return playlistId
    }

    /// browse/edit_playlist — EditPlaylistBody(playlistId, actions).
    @discardableResult
    private func editPlaylist(playlistId: String, action: JSON) async throws -> JSON {
        try await post("browse/edit_playlist", body: [
            "playlistId": playlistId.hasPrefix("VL") ? String(playlistId.dropFirst(2)) : playlistId,
            "actions": [action],
        ])
    }

    /// Action.RenamePlaylistAction (ACTION_SET_PLAYLIST_NAME).
    func renamePlaylist(playlistId: String, name: String) async throws {
        try await editPlaylist(playlistId: playlistId, action: [
            "action": "ACTION_SET_PLAYLIST_NAME", "playlistName": name,
        ])
    }

    /// Action.AddVideoAction — returns the new setVideoId
    /// (AddItemYouTubePlaylistResponse.playlistEditResults).
    @discardableResult
    func addToPlaylist(playlistId: String, videoId: String) async throws -> String? {
        let json = try await editPlaylist(playlistId: playlistId, action: [
            "action": "ACTION_ADD_VIDEO", "addedVideoId": videoId,
        ])
        return JSONWalk.collect(json, key: "playlistEditVideoAddedResultData")
            .compactMap { JSONWalk.str($0["setVideoId"]) }.first
    }

    /// Action.AddPlaylistAction (ACTION_ADD_PLAYLIST).
    func addPlaylistToPlaylist(playlistId: String, addPlaylistId: String) async throws {
        try await editPlaylist(playlistId: playlistId, action: [
            "action": "ACTION_ADD_PLAYLIST", "addedFullListId": addPlaylistId,
        ])
    }

    /// Action.RemoveVideoAction (ACTION_REMOVE_VIDEO).
    func removeFromPlaylist(playlistId: String, videoId: String, setVideoId: String) async throws {
        try await editPlaylist(playlistId: playlistId, action: [
            "action": "ACTION_REMOVE_VIDEO",
            "setVideoId": setVideoId, "removedVideoId": videoId,
        ])
    }

    /// Action.MoveVideoAction (ACTION_MOVE_VIDEO_BEFORE); successor nil = move to end.
    func moveSongInPlaylist(playlistId: String, setVideoId: String,
                            successorSetVideoId: String?) async throws {
        var action: JSON = ["action": "ACTION_MOVE_VIDEO_BEFORE", "setVideoId": setVideoId]
        if let successorSetVideoId { action["movedSetVideoIdSuccessor"] = successorSetVideoId }
        try await editPlaylist(playlistId: playlistId, action: action)
    }

    /// playlist/delete — PlaylistDeleteBody(playlistId).
    func deletePlaylist(playlistId: String) async throws {
        _ = try await post("playlist/delete", body: [
            "playlistId": playlistId.hasPrefix("VL") ? String(playlistId.dropFirst(2)) : playlistId,
        ])
    }

    // MARK: - Like / dislike / subscribe (LikeBody, SubscribeBody)

    /// like/like or like/removelike with VideoTarget (YouTube.likeVideo).
    func likeVideo(videoId: String, like: Bool) async throws {
        _ = try await post(like ? "like/like" : "like/removelike",
                           body: ["target": ["videoId": videoId] as JSON])
    }

    /// like/dislike with VideoTarget. (Android only exposes like/removelike;
    /// this is the same endpoint family the web client uses for dislike.)
    func dislikeVideo(videoId: String) async throws {
        _ = try await post("like/dislike",
                           body: ["target": ["videoId": videoId] as JSON])
    }

    /// like/like or like/removelike with PlaylistTarget (YouTube.likePlaylist).
    func likePlaylist(playlistId: String, like: Bool) async throws {
        _ = try await post(like ? "like/like" : "like/removelike",
                           body: ["target": ["playlistId": playlistId] as JSON])
    }

    /// subscription/subscribe|unsubscribe — SubscribeBody(channelIds).
    func subscribeChannel(channelId: String, subscribe: Bool) async throws {
        _ = try await post(subscribe ? "subscription/subscribe" : "subscription/unsubscribe",
                           body: ["channelIds": [channelId]])
    }

    // MARK: - Queue (YouTube.queue, music/get_queue, GetQueueBody)

    /// MAX_GET_QUEUE_SIZE = 1000 in YouTube.kt.
    func getQueue(videoIds: [String]? = nil, playlistId: String? = nil) async throws -> [SongItem] {
        if let videoIds, videoIds.count > 1000 {
            throw InnerTubeError.parse("getQueue: max 1000 videoIds")
        }
        var body: JSON = [:]
        if let videoIds { body["videoIds"] = videoIds }
        if let playlistId { body["playlistId"] = playlistId }
        let json = try await post("music/get_queue", body: body)
        return panelSongs(from: json)
    }

    /// NextPage.fromPlaylistPanelVideoRenderer, shared by get_queue responses.
    private func panelSongs(from root: Any?) -> [SongItem] {
        var songs: [SongItem] = []
        var seen = Set<String>()
        for renderer in JSONWalk.collect(root, key: "playlistPanelVideoRenderer") {
            guard let videoId = JSONWalk.str(renderer["videoId"]),
                  seen.insert(videoId).inserted else { continue }
            let byline = JSONWalk.runs(renderer["longBylineText"] ?? renderer["shortBylineText"])
            let artists = byline.compactMap { run -> ArtistRef? in
                guard let raw = JSONWalk.str(run["text"]) else { return nil }
                let name = raw.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty, name != "•" else { return nil }
                let browseId = JSONWalk.str(JSONWalk.dict(
                    JSONWalk.dict(run["navigationEndpoint"])?["browseEndpoint"])?["browseId"])
                return ArtistRef(id: browseId, name: name)
            }
            var thumbnail: URL?
            var bestWidth = -1
            for thumbs in JSONWalk.collect(renderer, key: "thumbnails") {
                for entry in JSONWalk.arr(thumbs["thumbnails"]) {
                    guard let dict = JSONWalk.dict(entry),
                          let url = JSONWalk.str(dict["url"]) else { continue }
                    let width = (dict["width"] as? Int) ?? 0
                    if width > bestWidth { bestWidth = width; thumbnail = URL(string: url) }
                }
            }
            songs.append(SongItem(
                id: videoId,
                title: JSONWalk.runsText(renderer["title"]),
                artists: artists,
                duration: Self.parsePanelDuration(JSONWalk.runsText(renderer["lengthText"])),
                thumbnailURL: thumbnail))
        }
        return songs
    }

    private static func parsePanelDuration(_ text: String) -> Int? {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 || parts.count == 3 else { return nil }
        return parts.reduce(0) { $0 * 60 + $1 }
    }

    // MARK: - Transcript + lyrics browse (YouTube.transcript / lyrics / related)

    /// get_transcript — GetTranscriptBody(params = base64("\n\u{0B}" + videoId)).
    /// Returns LRC-style lines exactly like Kotlin: [mm:ss.mmm]text, ♪ trimmed.
    /// Note: Kotlin also sends ?key=... (WEB client API key); post() cannot add
    /// query params, so this relies on the cookie/context only.
    func transcript(videoId: String) async throws -> String {
        var bytes: [UInt8] = [0x0A, 0x0B]
        bytes.append(contentsOf: Array(videoId.utf8))
        let params = Data(bytes).base64EncodedString()
        let json = try await post("get_transcript", body: ["params": params])
        var lines: [String] = []
        for group in JSONWalk.collect(json, key: "transcriptCueGroupRenderer") {
            guard let cue = JSONWalk.arr(group["cues"]).first,
                  let renderer = JSONWalk.dict(JSONWalk.dict(cue)?["transcriptCueRenderer"])
            else { continue }
            let startMs = (renderer["startOffsetMs"] as? Int)
                ?? Int(JSONWalk.str(renderer["startOffsetMs"]) ?? "") ?? 0
            var text = JSONWalk.runsText(renderer["cue"])
            text = text.trimmingCharacters(in: CharacterSet(charactersIn: "♪ "))
            lines.append(String(format: "[%02d:%02d.%03d]%@",
                                startMs / 60000, (startMs / 1000) % 60, startMs % 1000, text))
        }
        return lines.joined(separator: "\n")
    }

    /// YouTube.lyrics(endpoint) — browse the lyrics tab endpoint from next().
    func lyrics(browseId: String, params: String? = nil) async throws -> String? {
        let json = try await browse(browseId: browseId, params: params)
        for shelf in JSONWalk.collect(json, key: "musicDescriptionShelfRenderer") {
            let text = JSONWalk.runsText(shelf["description"])
            if !text.isEmpty { return text }
        }
        return nil
    }

    /// YouTube.related(endpoint) — carousel shelves of the related tab.
    func related(browseId: String, params: String? = nil) async throws -> [HomeSection] {
        parseSections(try await browse(browseId: browseId, params: params))
    }

    /// Lyrics/related tab endpoints + queue continuation from a next() call
    /// (YouTube.next: tabs[1] = lyrics, tabs[2] = related).
    func nextTabEndpoints(videoId: String, playlistId: String? = nil) async throws
        -> (lyrics: (browseId: String, params: String?)?,
            related: (browseId: String, params: String?)?,
            continuation: String?)
    {
        var body: JSON = ["videoId": videoId, "isAudioOnly": true]
        if let playlistId { body["playlistId"] = playlistId }
        let json = try await post("next", body: body)
        let tabs = JSONWalk.collect(json, key: "tabRenderer")
        func endpoint(at index: Int) -> (browseId: String, params: String?)? {
            guard tabs.indices.contains(index),
                  let browse = JSONWalk.dict(JSONWalk.dict(tabs[index]["endpoint"])?["browseEndpoint"]),
                  let browseId = JSONWalk.str(browse["browseId"]) else { return nil }
            return (browseId, JSONWalk.str(browse["params"]))
        }
        return (endpoint(at: 1), endpoint(at: 2), continuationToken(in: json))
    }

    /// next() continuation page (playlistPanelContinuation).
    func nextContinuation(_ continuation: String) async throws -> SongsPage {
        let json = try await post("next", body: ["continuation": continuation])
        let songs = panelSongs(from: json)
        return SongsPage(songs: songs,
                         continuation: songs.isEmpty ? nil : continuationToken(in: json))
    }

    // MARK: - Album songs + playlist continuation

    /// YouTube.albumSongs — VL browse then follow continuations (max 50
    /// requests, dedupe by id, stop after 2 empty pages; same as Kotlin).
    func albumSongs(playlistId: String, album: AlbumItem? = nil) async throws -> [SongItem] {
        var ordered: [SongItem] = []
        var seen = Set<String>()
        func append(_ candidates: [SongItem]) -> Bool {
            var added = false
            for var song in candidates where seen.insert(song.id).inserted {
                if let album {
                    if song.album == nil { song.album = ArtistRef(id: album.id, name: album.title) }
                    if song.artists.isEmpty { song.artists = album.artists }
                    if song.thumbnailURL == nil { song.thumbnailURL = album.thumbnailURL }
                }
                ordered.append(song)
                added = true
            }
            return added
        }
        var json = try await browse(browseId: "VL" + playlistId)
        _ = append(parseSongs(from: json))
        var continuation = continuationToken(in: json)
        var seenTokens = Set<String>()
        var requests = 0
        var emptyStreak = 0
        while let token = continuation, requests < 50 {
            if !seenTokens.insert(token).inserted { break }
            requests += 1
            json = try await browseContinuation(token)
            if append(parseSongs(from: json)) {
                emptyStreak = 0
            } else {
                emptyStreak += 1
                if emptyStreak >= 2 { break }
            }
            continuation = continuationToken(in: json)
        }
        return ordered
    }

    /// YouTube.playlistContinuation (playlistContinuationPageFromResponse).
    func playlistContinuation(_ continuation: String) async throws -> SongsPage {
        let json = try await browseContinuation(continuation, browseId: "")
        let songs = parseSongs(from: json)
        return SongsPage(songs: songs,
                         continuation: songs.isEmpty ? nil : continuationToken(in: json))
    }

    /// First page + every continuation, deduped (playlistEntrySetVideoIds loop).
    func playlistAllSongs(playlistId: String) async throws -> [SongItem] {
        let browseId = playlistId.hasPrefix("VL") ? playlistId : "VL" + playlistId
        let json = try await browse(browseId: browseId)
        var ordered: [SongItem] = []
        var seen = Set<String>()
        func append(_ candidates: [SongItem]) {
            for song in candidates where seen.insert(song.id).inserted {
                ordered.append(song)
            }
        }
        append(parseSongs(from: json))
        var continuation = continuationToken(in: json)
        var seenTokens = Set<String>()
        var requests = 0
        while let token = continuation, requests < 50 {
            if !seenTokens.insert(token).inserted { break }
            requests += 1
            let page = try await playlistContinuation(token)
            append(page.songs)
            continuation = page.continuation
        }
        return ordered
    }

    // MARK: - Search continuation (YouTube.searchContinuation)

    /// Like search() but keeps the continuation token SearchResult carries.
    func searchPage(query: String, filter: SearchFilter = .all) async throws -> ItemsPage {
        var body: JSON = ["query": query]
        if let params = filter.params { body["params"] = params }
        let json = try await post("search", body: body)
        let items = parseSections(json).flatMap(\.items)
        return ItemsPage(title: nil, items: items,
                         continuation: items.isEmpty ? nil : continuationToken(in: json))
    }

    func searchContinuation(_ continuation: String) async throws -> ItemsPage {
        // InnerTube.search(continuation:) sends it as query params; the
        // youtubei endpoint also accepts it in the body (SearchBody + token).
        let json = try await post("search", body: ["continuation": continuation])
        let items = parseItems(json)
        return ItemsPage(title: nil, items: items,
                         continuation: items.isEmpty ? nil : continuationToken(in: json))
    }

    // MARK: - Artist items (YouTube.artistItems / artistItemsContinuation)

    func artistItems(browseId: String, params: String? = nil) async throws -> ItemsPage {
        let json = try await browse(browseId: browseId, params: params)
        let header = JSONWalk.first(json, key: "gridHeaderRenderer")
            ?? JSONWalk.first(json, key: "musicHeaderRenderer")
        let title = header.map { JSONWalk.runsText($0["title"]) }?.nilIfEmpty
        let items = parseItems(json)
        return ItemsPage(title: title, items: items,
                         continuation: items.isEmpty ? nil : continuationToken(in: json))
    }

    func artistItemsContinuation(_ continuation: String) async throws -> ItemsPage {
        let json = try await browseContinuation(continuation)
        let items = parseItems(json)
        return ItemsPage(title: nil, items: items,
                         continuation: items.isEmpty ? nil : continuationToken(in: json))
    }

    // MARK: - Home continuation + generic browse (YouTube.home(continuation), browse)

    func homePage(params: String? = nil) async throws -> (sections: [HomeSection], continuation: String?) {
        var body: JSON = ["browseId": "FEmusic_home"]
        if let params { body["params"] = params }
        let json = try await post("browse", body: body)
        return (parseSections(json), continuationToken(in: json))
    }

    func homeContinuation(_ continuation: String) async throws
        -> (sections: [HomeSection], continuation: String?)
    {
        let json = try await browseContinuation(continuation)
        let sections = parseSections(json)
        return (sections, sections.isEmpty ? nil : continuationToken(in: json))
    }

    /// YouTube.browse -> BrowseResult(title, items) for mood/genre detail pages.
    func browsePage(browseId: String, params: String? = nil) async throws
        -> (title: String?, sections: [HomeSection])
    {
        let json = try await browse(browseId: browseId, params: params)
        let header = JSONWalk.first(json, key: "musicHeaderRenderer")
            ?? JSONWalk.first(json, key: "musicImmersiveHeaderRenderer")
            ?? JSONWalk.first(json, key: "musicVisualHeaderRenderer")
        let title = header.map { JSONWalk.runsText($0["title"]) }?.nilIfEmpty
        return (title, parseSections(json))
    }

    // MARK: - New releases + moods & genres (full versions)

    /// YouTube.newReleaseAlbums — FEmusic_new_releases_albums grid, falling
    /// back to the explore page's new-release shelf on 400/404 (Kotlin:
    /// isBrowsePageUnavailable -> explore().newReleaseAlbums).
    func newReleaseAlbums() async throws -> [AlbumItem] {
        do {
            let json = try await browse(browseId: "FEmusic_new_releases_albums")
            let albums = parseItems(json).compactMap {
                if case .album(let a) = $0 { return a }; return nil
            }
            if !albums.isEmpty { return albums }
        } catch InnerTubeError.http(let code) where code == 400 || code == 404 {
            // fall through to explore, same as Kotlin
        }
        let sections = try await explore()
        return sections.flatMap(\.items).compactMap {
            if case .album(let a) = $0 { return a }; return nil
        }
    }

    /// YouTube.moodAndGenres — FEmusic_moods_and_genres grids of
    /// musicNavigationButtonRenderer (title, stripe color, browse endpoint).
    func moodAndGenresFull() async throws -> [MoodGenreSection] {
        let json = try await browse(browseId: "FEmusic_moods_and_genres")
        var sections: [MoodGenreSection] = []
        for grid in JSONWalk.collect(json, key: "gridRenderer") {
            let header = JSONWalk.first(grid, key: "gridHeaderRenderer")
            let title = header.map { JSONWalk.runsText($0["title"]) } ?? ""
            var items: [MoodGenreItem] = []
            for button in JSONWalk.collect(grid, key: "musicNavigationButtonRenderer") {
                let itemTitle = JSONWalk.runsText(button["buttonText"])
                guard !itemTitle.isEmpty,
                      let browse = JSONWalk.dict(JSONWalk.dict(
                          button["clickCommand"])?["browseEndpoint"]),
                      let browseId = JSONWalk.str(browse["browseId"]) else { continue }
                let stripe = (JSONWalk.dict(button["solid"])?["leftStripeColor"] as? NSNumber)?
                    .int64Value ?? 0
                items.append(MoodGenreItem(
                    title: itemTitle, stripeColor: stripe,
                    browseId: browseId, params: JSONWalk.str(browse["params"])))
            }
            if !items.isEmpty {
                sections.append(MoodGenreSection(
                    title: title.isEmpty ? "Moods & genres" : title, items: items))
            }
        }
        return sections
    }

    /// Detail page behind a mood/genre button (browse with its params).
    func moodGenrePage(item: MoodGenreItem) async throws -> [HomeSection] {
        parseSections(try await browse(browseId: item.browseId, params: item.params))
    }
}
