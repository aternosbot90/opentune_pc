// SpotifyModule.swift — LINE-BY-LINE port of :spotify (15 files, 2794 lines)
// + :jossredconnect (1 file, 59 lines). Total Kotlin: 2853 lines.
// Files ported:
//   spotify/Spotify.kt (1784)            -> OTSpotify
//   spotify/SpotifyAuth.kt (248)         -> OTSpotifyAuth
//   spotify/SpotifyHashProvider.kt (116) -> OTSpotifyHashProvider
//   spotify/SpotifyMapper.kt (258)       -> OTSpotifyMapper
//   spotify/models/SpotifyAlbum.kt (32), SpotifyArtist.kt (20),
//   SpotifyHomeFeed.kt (59), SpotifyLibraryItem.kt (51), SpotifyPaging.kt (21),
//   SpotifyPlaylist.kt (55), SpotifyRecommendations.kt (23),
//   SpotifySearchResult.kt (18), SpotifyToken.kt (28), SpotifyTrack.kt (53),
//   SpotifyUser.kt (28)                  -> OTSpotify* models below
//   jossredconnect/JossRedClient.kt (59) -> OTJossRedClient
// Kotlin Result<T> -> Swift Result<T, Error>; suspend -> async;
// @Serializable -> Codable with same SerialName keys and same defaults;
// Ktor/OkHttp -> URLSession; ConcurrentHashMap -> NSLock-guarded dictionary.
// iOS note (SpotifyAuth): Android extracts sp_dc/sp_key cookies from a WebView
// login; iOS does the same via WKWebView + WKHTTPCookieStore (see LoginWebView
// pattern) — there is no OAuth redirect/custom-scheme flow in either version,
// the token endpoint + TOTP flow below is identical.

import Foundation
import CryptoKit

// MARK: - models/SpotifyUser.kt (SpotifyImage lives here in Kotlin)

struct OTSpotifyImage: Codable, Hashable {
    var url: String = ""
    var height: Int?
    var width: Int?
    init(url: String = "", height: Int? = nil, width: Int? = nil) {
        self.url = url; self.height = height; self.width = width
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        height = try c.decodeIfPresent(Int.self, forKey: .height)
        width = try c.decodeIfPresent(Int.self, forKey: .width)
    }
}

struct OTSpotifyUser: Codable, Hashable {
    var id: String
    var displayName: String?
    var email: String?
    var images: [OTSpotifyImage] = []
    var product: String?
    var country: String?
    enum CodingKeys: String, CodingKey {
        case id, email, images, product, country
        case displayName = "display_name"
    }
    init(id: String, displayName: String? = nil, email: String? = nil,
         images: [OTSpotifyImage] = [], product: String? = nil, country: String? = nil) {
        self.id = id; self.displayName = displayName; self.email = email
        self.images = images; self.product = product; self.country = country
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        email = try c.decodeIfPresent(String.self, forKey: .email)
        images = try c.decodeIfPresent([OTSpotifyImage].self, forKey: .images) ?? []
        product = try c.decodeIfPresent(String.self, forKey: .product)
        country = try c.decodeIfPresent(String.self, forKey: .country)
    }
}

// MARK: - models/SpotifyPaging.kt

struct OTSpotifyPaging<T: Codable>: Codable {
    var items: [T] = []
    var total: Int = 0
    var limit: Int = 20
    var offset: Int = 0
    var next: String?
    var previous: String?
    var href: String?
    init(items: [T] = [], total: Int = 0, limit: Int = 20, offset: Int = 0,
         next: String? = nil, previous: String? = nil, href: String? = nil) {
        self.items = items; self.total = total; self.limit = limit; self.offset = offset
        self.next = next; self.previous = previous; self.href = href
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try c.decodeIfPresent([T].self, forKey: .items) ?? []
        total = try c.decodeIfPresent(Int.self, forKey: .total) ?? 0
        limit = try c.decodeIfPresent(Int.self, forKey: .limit) ?? 20
        offset = try c.decodeIfPresent(Int.self, forKey: .offset) ?? 0
        next = try c.decodeIfPresent(String.self, forKey: .next)
        previous = try c.decodeIfPresent(String.self, forKey: .previous)
        href = try c.decodeIfPresent(String.self, forKey: .href)
    }
}

// MARK: - models/SpotifyTrack.kt (+ SimpleArtist/SimpleAlbum/SavedTrack)

struct OTSpotifySimpleArtist: Codable, Hashable {
    var id: String?
    var name: String = ""
    var uri: String?
    init(id: String? = nil, name: String = "", uri: String? = nil) {
        self.id = id; self.name = name; self.uri = uri
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        uri = try c.decodeIfPresent(String.self, forKey: .uri)
    }
}

struct OTSpotifySimpleAlbum: Codable, Hashable {
    var id: String = ""
    var name: String = ""
    var images: [OTSpotifyImage] = []
    var releaseDate: String?
    var albumType: String?
    var artists: [OTSpotifySimpleArtist] = []
    var uri: String?
    enum CodingKeys: String, CodingKey {
        case id, name, images, artists, uri
        case releaseDate = "release_date"
        case albumType = "album_type"
    }
    init(id: String = "", name: String = "", images: [OTSpotifyImage] = [],
         releaseDate: String? = nil, albumType: String? = nil,
         artists: [OTSpotifySimpleArtist] = [], uri: String? = nil) {
        self.id = id; self.name = name; self.images = images
        self.releaseDate = releaseDate; self.albumType = albumType
        self.artists = artists; self.uri = uri
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        images = try c.decodeIfPresent([OTSpotifyImage].self, forKey: .images) ?? []
        releaseDate = try c.decodeIfPresent(String.self, forKey: .releaseDate)
        albumType = try c.decodeIfPresent(String.self, forKey: .albumType)
        artists = try c.decodeIfPresent([OTSpotifySimpleArtist].self, forKey: .artists) ?? []
        uri = try c.decodeIfPresent(String.self, forKey: .uri)
    }
}

struct OTSpotifyTrack: Codable, Hashable, Identifiable {
    var id: String = ""
    var name: String = ""
    var artists: [OTSpotifySimpleArtist] = []
    var album: OTSpotifySimpleAlbum?
    var durationMs: Int = 0
    var explicit: Bool = false
    var isLocal: Bool = false
    var previewUrl: String?
    var trackNumber: Int?
    var uri: String?
    var popularity: Int?
    enum CodingKeys: String, CodingKey {
        case id, name, artists, album, explicit, uri, popularity
        case durationMs = "duration_ms"
        case isLocal = "is_local"
        case previewUrl = "preview_url"
        case trackNumber = "track_number"
    }
    init(id: String = "", name: String = "", artists: [OTSpotifySimpleArtist] = [],
         album: OTSpotifySimpleAlbum? = nil, durationMs: Int = 0, explicit: Bool = false,
         isLocal: Bool = false, previewUrl: String? = nil, trackNumber: Int? = nil,
         uri: String? = nil, popularity: Int? = nil) {
        self.id = id; self.name = name; self.artists = artists; self.album = album
        self.durationMs = durationMs; self.explicit = explicit; self.isLocal = isLocal
        self.previewUrl = previewUrl; self.trackNumber = trackNumber
        self.uri = uri; self.popularity = popularity
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        artists = try c.decodeIfPresent([OTSpotifySimpleArtist].self, forKey: .artists) ?? []
        album = try c.decodeIfPresent(OTSpotifySimpleAlbum.self, forKey: .album)
        durationMs = try c.decodeIfPresent(Int.self, forKey: .durationMs) ?? 0
        explicit = try c.decodeIfPresent(Bool.self, forKey: .explicit) ?? false
        isLocal = try c.decodeIfPresent(Bool.self, forKey: .isLocal) ?? false
        previewUrl = try c.decodeIfPresent(String.self, forKey: .previewUrl)
        trackNumber = try c.decodeIfPresent(Int.self, forKey: .trackNumber)
        uri = try c.decodeIfPresent(String.self, forKey: .uri)
        popularity = try c.decodeIfPresent(Int.self, forKey: .popularity)
    }
}

struct OTSpotifySavedTrack: Codable {
    var addedAt: String?
    var track: OTSpotifyTrack
    enum CodingKeys: String, CodingKey {
        case track
        case addedAt = "added_at"
    }
    init(addedAt: String? = nil, track: OTSpotifyTrack) {
        self.addedAt = addedAt; self.track = track
    }
}

// MARK: - models/SpotifyAlbum.kt

struct OTSpotifyAlbum: Codable, Hashable, Identifiable {
    var id: String = ""
    var name: String = ""
    var albumType: String?
    var artists: [OTSpotifySimpleArtist] = []
    var images: [OTSpotifyImage] = []
    var releaseDate: String?
    var totalTracks: Int = 0
    var tracks: OTSpotifyPaging<OTSpotifyTrack>?
    var uri: String?
    var popularity: Int?
    var genres: [String] = []
    enum CodingKeys: String, CodingKey {
        case id, name, artists, images, tracks, uri, popularity, genres
        case albumType = "album_type"
        case releaseDate = "release_date"
        case totalTracks = "total_tracks"
    }
    init(id: String = "", name: String = "", albumType: String? = nil,
         artists: [OTSpotifySimpleArtist] = [], images: [OTSpotifyImage] = [],
         releaseDate: String? = nil, totalTracks: Int = 0,
         tracks: OTSpotifyPaging<OTSpotifyTrack>? = nil, uri: String? = nil,
         popularity: Int? = nil, genres: [String] = []) {
        self.id = id; self.name = name; self.albumType = albumType; self.artists = artists
        self.images = images; self.releaseDate = releaseDate; self.totalTracks = totalTracks
        self.tracks = tracks; self.uri = uri; self.popularity = popularity; self.genres = genres
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        albumType = try c.decodeIfPresent(String.self, forKey: .albumType)
        artists = try c.decodeIfPresent([OTSpotifySimpleArtist].self, forKey: .artists) ?? []
        images = try c.decodeIfPresent([OTSpotifyImage].self, forKey: .images) ?? []
        releaseDate = try c.decodeIfPresent(String.self, forKey: .releaseDate)
        totalTracks = try c.decodeIfPresent(Int.self, forKey: .totalTracks) ?? 0
        tracks = try c.decodeIfPresent(OTSpotifyPaging<OTSpotifyTrack>.self, forKey: .tracks)
        uri = try c.decodeIfPresent(String.self, forKey: .uri)
        popularity = try c.decodeIfPresent(Int.self, forKey: .popularity)
        genres = try c.decodeIfPresent([String].self, forKey: .genres) ?? []
    }
    // Hashable without paging equality surprises: synthesize via fields except tracks.
    static func == (lhs: OTSpotifyAlbum, rhs: OTSpotifyAlbum) -> Bool {
        lhs.id == rhs.id && lhs.name == rhs.name && lhs.uri == rhs.uri
    }
    func hash(into hasher: inout Hasher) { hasher.combine(id); hasher.combine(uri) }
}

struct OTSpotifySavedAlbum: Codable {
    var addedAt: String?
    var album: OTSpotifyAlbum
    enum CodingKeys: String, CodingKey {
        case album
        case addedAt = "added_at"
    }
    init(addedAt: String? = nil, album: OTSpotifyAlbum) {
        self.addedAt = addedAt; self.album = album
    }
}

// MARK: - models/SpotifyArtist.kt

struct OTSpotifyArtist: Codable, Hashable, Identifiable {
    var id: String = ""
    var name: String = ""
    var images: [OTSpotifyImage] = []
    var genres: [String] = []
    var popularity: Int?
    var uri: String?
    init(id: String = "", name: String = "", images: [OTSpotifyImage] = [],
         genres: [String] = [], popularity: Int? = nil, uri: String? = nil) {
        self.id = id; self.name = name; self.images = images
        self.genres = genres; self.popularity = popularity; self.uri = uri
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        images = try c.decodeIfPresent([OTSpotifyImage].self, forKey: .images) ?? []
        genres = try c.decodeIfPresent([String].self, forKey: .genres) ?? []
        popularity = try c.decodeIfPresent(Int.self, forKey: .popularity)
        uri = try c.decodeIfPresent(String.self, forKey: .uri)
    }
}

// MARK: - models/SpotifyPlaylist.kt

struct OTSpotifyPlaylistOwner: Codable, Hashable {
    var id: String = ""
    var displayName: String?
    var uri: String?
    enum CodingKeys: String, CodingKey {
        case id, uri
        case displayName = "display_name"
    }
    init(id: String = "", displayName: String? = nil, uri: String? = nil) {
        self.id = id; self.displayName = displayName; self.uri = uri
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        uri = try c.decodeIfPresent(String.self, forKey: .uri)
    }
}

struct OTSpotifyPlaylistTracksRef: Codable, Hashable {
    var total: Int?
    var href: String?
    init(total: Int? = nil, href: String? = nil) { self.total = total; self.href = href }
}

struct OTSpotifyPlaylist: Codable, Hashable, Identifiable {
    var id: String = ""
    var name: String = ""
    var description: String?
    var images: [OTSpotifyImage] = []
    var owner: OTSpotifyPlaylistOwner?
    var tracks: OTSpotifyPlaylistTracksRef?
    var uri: String?
    var `public`: Bool?
    var collaborative: Bool = false
    var snapshotId: String?
    enum CodingKeys: String, CodingKey {
        case id, name, description, images, owner, tracks, uri, `public`, collaborative
        case snapshotId = "snapshot_id"
    }
    init(id: String = "", name: String = "", description: String? = nil,
         images: [OTSpotifyImage] = [], owner: OTSpotifyPlaylistOwner? = nil,
         tracks: OTSpotifyPlaylistTracksRef? = nil, uri: String? = nil,
         public: Bool? = nil, collaborative: Bool = false, snapshotId: String? = nil) {
        self.id = id; self.name = name; self.description = description; self.images = images
        self.owner = owner; self.tracks = tracks; self.uri = uri
        self.public = `public`; self.collaborative = collaborative; self.snapshotId = snapshotId
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        description = try c.decodeIfPresent(String.self, forKey: .description)
        images = try c.decodeIfPresent([OTSpotifyImage].self, forKey: .images) ?? []
        owner = try c.decodeIfPresent(OTSpotifyPlaylistOwner.self, forKey: .owner)
        tracks = try c.decodeIfPresent(OTSpotifyPlaylistTracksRef.self, forKey: .tracks)
        uri = try c.decodeIfPresent(String.self, forKey: .uri)
        `public` = try c.decodeIfPresent(Bool.self, forKey: .public)
        collaborative = try c.decodeIfPresent(Bool.self, forKey: .collaborative) ?? false
        snapshotId = try c.decodeIfPresent(String.self, forKey: .snapshotId)
    }
}

struct OTSpotifyPlaylistTrack: Codable {
    var addedAt: String?
    var track: OTSpotifyTrack?
    var isLocal: Bool = false
    var uid: String?
    enum CodingKeys: String, CodingKey {
        case track, uid
        case addedAt = "added_at"
        case isLocal = "is_local"
    }
    init(addedAt: String? = nil, track: OTSpotifyTrack? = nil,
         isLocal: Bool = false, uid: String? = nil) {
        self.addedAt = addedAt; self.track = track; self.isLocal = isLocal; self.uid = uid
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        addedAt = try c.decodeIfPresent(String.self, forKey: .addedAt)
        track = try c.decodeIfPresent(OTSpotifyTrack.self, forKey: .track)
        isLocal = try c.decodeIfPresent(Bool.self, forKey: .isLocal) ?? false
        uid = try c.decodeIfPresent(String.self, forKey: .uid)
    }
}

// MARK: - models/SpotifyToken.kt

struct OTSpotifyToken: Codable {
    var accessToken: String
    var tokenType: String
    var scope: String = ""
    var expiresIn: Int
    var refreshToken: String?
    enum CodingKeys: String, CodingKey {
        case scope
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
    }
    init(accessToken: String, tokenType: String, scope: String = "",
         expiresIn: Int, refreshToken: String? = nil) {
        self.accessToken = accessToken; self.tokenType = tokenType; self.scope = scope
        self.expiresIn = expiresIn; self.refreshToken = refreshToken
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        accessToken = try c.decode(String.self, forKey: .accessToken)
        tokenType = try c.decode(String.self, forKey: .tokenType)
        scope = try c.decodeIfPresent(String.self, forKey: .scope) ?? ""
        expiresIn = try c.decode(Int.self, forKey: .expiresIn)
        refreshToken = try c.decodeIfPresent(String.self, forKey: .refreshToken)
    }
}

struct OTSpotifyInternalToken: Codable {
    var accessToken: String
    var accessTokenExpirationTimestampMs: Int64
    var isAnonymous: Bool = false
    var clientId: String = ""
    init(accessToken: String, accessTokenExpirationTimestampMs: Int64,
         isAnonymous: Bool = false, clientId: String = "") {
        self.accessToken = accessToken
        self.accessTokenExpirationTimestampMs = accessTokenExpirationTimestampMs
        self.isAnonymous = isAnonymous; self.clientId = clientId
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        accessToken = try c.decode(String.self, forKey: .accessToken)
        accessTokenExpirationTimestampMs = try c.decode(Int64.self, forKey: .accessTokenExpirationTimestampMs)
        isAnonymous = try c.decodeIfPresent(Bool.self, forKey: .isAnonymous) ?? false
        clientId = try c.decodeIfPresent(String.self, forKey: .clientId) ?? ""
    }
}

// MARK: - models/SpotifySearchResult.kt / SpotifyRecommendations.kt

struct OTSpotifySearchResult: Codable {
    var tracks: OTSpotifyPaging<OTSpotifyTrack>?
    var playlists: OTSpotifyPaging<OTSpotifyPlaylist>?
    var albums: OTSpotifyPaging<OTSpotifyAlbum>?
    var artists: OTSpotifyPaging<OTSpotifyArtist>?
    init(tracks: OTSpotifyPaging<OTSpotifyTrack>? = nil,
         playlists: OTSpotifyPaging<OTSpotifyPlaylist>? = nil,
         albums: OTSpotifyPaging<OTSpotifyAlbum>? = nil,
         artists: OTSpotifyPaging<OTSpotifyArtist>? = nil) {
        self.tracks = tracks; self.playlists = playlists
        self.albums = albums; self.artists = artists
    }
}

struct OTSpotifyRecommendationSeed: Codable {
    var id: String?
    var type: String?
    var href: String?
    init(id: String? = nil, type: String? = nil, href: String? = nil) {
        self.id = id; self.type = type; self.href = href
    }
}

struct OTSpotifyRecommendations: Codable {
    var tracks: [OTSpotifyTrack] = []
    var seeds: [OTSpotifyRecommendationSeed] = []
    init(tracks: [OTSpotifyTrack] = [], seeds: [OTSpotifyRecommendationSeed] = []) {
        self.tracks = tracks; self.seeds = seeds
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tracks = try c.decodeIfPresent([OTSpotifyTrack].self, forKey: .tracks) ?? []
        seeds = try c.decodeIfPresent([OTSpotifyRecommendationSeed].self, forKey: .seeds) ?? []
    }
}

// MARK: - models/SpotifyHomeFeed.kt

struct OTSpotifyHomeFeed {
    var greeting: String?
    var sections: [OTSpotifyHomeFeedSection]
}

struct OTSpotifyHomeFeedSection {
    var sectionUri: String
    var title: String?
    var typename: String
    var totalCount: Int
    var items: [OTSpotifyHomeFeedItem]
}

enum OTSpotifyHomeFeedItem {
    case playlist(uri: String, id: String, name: String, description: String?,
                  format: String?, totalCount: Int, imageUrl: String?,
                  extractedColorHex: String?, ownerName: String?, madeForUsername: String?)
    case album(uri: String, id: String, name: String, albumType: String?,
               artists: [OTSpotifySimpleArtist], imageUrl: String?)
    case artist(uri: String, id: String, name: String, imageUrl: String?)

    var uri: String {
        switch self {
        case .playlist(let uri, _, _, _, _, _, _, _, _, _): return uri
        case .album(let uri, _, _, _, _, _): return uri
        case .artist(let uri, _, _, _): return uri
        }
    }
}

// MARK: - models/SpotifyLibraryItem.kt

struct OTSpotifyLibraryFolder: Codable, Hashable {
    var uri: String
    var name: String
    var totalChildren: Int = 0
    init(uri: String, name: String, totalChildren: Int = 0) {
        self.uri = uri; self.name = name; self.totalChildren = totalChildren
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        uri = try c.decode(String.self, forKey: .uri)
        name = try c.decode(String.self, forKey: .name)
        totalChildren = try c.decodeIfPresent(Int.self, forKey: .totalChildren) ?? 0
    }
}

enum OTSpotifyLibraryItem: Codable {
    func encode(to encoder: Encoder) throws {
        switch self {
        case .playlist(let p): try p.encode(to: encoder)
        case .folder(let f): try f.encode(to: encoder)
        }
    }
    init(from decoder: Decoder) throws {
        if let playlist = try? OTSpotifyPlaylist(from: decoder) { self = .playlist(playlist) }
        else { self = .folder(try OTSpotifyLibraryFolder(from: decoder)) }
    }
    case playlist(OTSpotifyPlaylist)
    case folder(OTSpotifyLibraryFolder)
    var uri: String {
        switch self {
        case .playlist(let p): return p.uri ?? "spotify:playlist:\(p.id)"
        case .folder(let f): return f.uri
        }
    }
}

// MARK: - SpotifyHashProvider.kt
// Thread-safe provider for Spotify GQL persisted-query hashes.
// Resolution order: remote/cached -> hardcoded (always available).

enum OTSpotifyHashProvider {
    enum HashSource { case hardcoded, cached, remote }

    struct GqlHashEntry {
        var hash: String
        var previousHash: String?
        var source: HashSource = .hardcoded
    }

    struct UpdateResult { var updated: Int; var unchanged: Int }
    struct RemoteHashEntry { var hash: String; var previousHash: String? }

    private static let lock = NSLock()
    private static var hashes: [String: GqlHashEntry] = {
        var dict: [String: GqlHashEntry] = [:]
        for (op, hash) in hardcodedDefaults {
            dict[op] = GqlHashEntry(hash: hash, source: .hardcoded)
        }
        return dict
    }()

    private static let hardcodedDefaults: [String: String] = [
        "profileAttributes": "53bcb064f6cd18c23f752bc324a791194d20df612d8e1239c735144ab0399ced",
        "libraryV3": "973e511ca44261fda7eebac8b653155e7caee3675abb4fb110cc1b8c78b091c3",
        "fetchPlaylist": "346811f856fb0b7e4f6c59f8ebea78dd081c6e2fb01b77c954b26259d5fc6763",
        "fetchLibraryTracks": "087278b20b743578a6262c2b0b4bcd20d879c503cc359a2285baf083ef944240",
        "searchDesktop": "4801118d4a100f756e833d33984436a3899cff359c532f8fd3aaf174b60b3b49",
        "queryArtistOverview": "5b9e64f43843fa3a9b6a98543600299b0a2cbbbccfdcdcef2402eb9c1017ca4c",
        "getAlbum": "b9bfabef66ed756e5e13f68a942deb60bd4125ec1f1be8cc42769dc0259b4b10",
        "queryWhatsNewFeed": "3b53dede3c6054e8b7c962dd280eb6761c5d1c82b06b039f4110d76a62b4966b",
        "addToPlaylist": "47b2a1234b17748d332dd0431534f22450e9ecbb3d5ddcdacbd83368636a0990",
        "removeFromPlaylist": "47b2a1234b17748d332dd0431534f22450e9ecbb3d5ddcdacbd83368636a0990",
        "moveItemsInPlaylist": "47b2a1234b17748d332dd0431534f22450e9ecbb3d5ddcdacbd83368636a0990",
        "editPlaylistAttributes": "35a1a9ce3a2f4f8c32ee0e24c63c2069c6613c0a0b7e56d0e40dabe69a0b4f80",
        "addToLibrary": "7c5a69420e2bfae3da5cc4e14cbc8bb3f6090f80afc00ffc179177f19be3f33d",
        "removeFromLibrary": "7c5a69420e2bfae3da5cc4e14cbc8bb3f6090f80afc00ffc179177f19be3f33d",
        "home": "23e37f2e58d82d567f27080101d36609009d8c3676457b1086cb0acc55b72a5d",
    ]

    /// Throws if the operation is unknown (should never happen).
    static func getHash(_ operationName: String) throws -> String {
        lock.lock(); defer { lock.unlock() }
        guard let entry = hashes[operationName] else {
            throw OTSpotify.SpotifyException(statusCode: 500,
                message: "No hash registered for GQL operation: \(operationName)")
        }
        return entry.hash
    }

    static func getPreviousHash(_ operationName: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return hashes[operationName]?.previousHash
    }

    @discardableResult
    static func updateHashes(_ remoteHashes: [String: RemoteHashEntry],
                             source: HashSource) -> UpdateResult {
        lock.lock(); defer { lock.unlock() }
        var updated = 0
        var unchanged = 0
        for (op, remote) in remoteHashes {
            if let current = hashes[op] {
                if current.hash != remote.hash { updated += 1 } else { unchanged += 1 }
                hashes[op] = GqlHashEntry(hash: remote.hash,
                                          previousHash: remote.previousHash,
                                          source: source)
            }
        }
        return UpdateResult(updated: updated, unchanged: unchanged)
    }

    static func getAll() -> [String: GqlHashEntry] {
        lock.lock(); defer { lock.unlock() }
        return hashes
    }
}

// MARK: - SpotifyAuth.kt
// Internal web-player token via sp_dc cookie + TOTP (secret from community gist).

enum OTSpotifyAuth {
    private static let tokenURL = "https://open.spotify.com/api/token"
    private static let serverTimeURL = "https://open.spotify.com/api/server-time"
    private static let nuanceGistURL =
        "https://api.github.com/gists/22ed9c6ba463899e933427f7de1f0eef"
    private static let userAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

    static let loginURL =
        "https://accounts.spotify.com/login?continue=https%3A%2F%2Fopen.spotify.com%2F"

    private struct Nuance: Codable { var s: String; var v: Int }
    private struct GistFile: Codable { var content: String }
    private struct GistFiles: Codable { var files: [String: GistFile] }
    private struct ServerTimeResponse: Codable { var serverTime: Int64 }

    static func fetchAccessToken(spDc: String, spKey: String = "")
        async -> Result<OTSpotifyInternalToken, Error> {
        do {
            let nuance = try await fetchNuance()
            let serverTimeSec = try await fetchServerTime()
            let totp = generateTotp(secret: nuance.s, serverTimeSec: serverTimeSec)
            let url = tokenURL
                + "?reason=transport&productType=web-player"
                + "&totp=\(totp)&totpServer=\(totp)&totpVer=\(nuance.v)"
            var cookieHeader = "sp_dc=\(spDc)"
            if !spKey.isEmpty { cookieHeader += "; sp_key=\(spKey)" }
            let body = try await httpGet(url, headers: ["Cookie": cookieHeader])
            let token = try JSONDecoder().decode(OTSpotifyInternalToken.self, from: body)
            if token.isAnonymous || token.accessToken.isEmpty {
                throw OTSpotify.SpotifyException(statusCode: 401,
                    message: "Received anonymous token — sp_dc cookie is invalid or expired")
            }
            return .success(token)
        } catch {
            return .failure(error)
        }
    }

    private static func fetchNuance() async throws -> Nuance {
        let body: Data
        do {
            body = try await httpGet(nuanceGistURL, headers: [:])
        } catch {
            throw OTSpotify.SpotifyException(statusCode: 503,
                message: "Failed to fetch TOTP secret from gist: \(error.localizedDescription)")
        }
        let gist = try JSONDecoder().decode(GistFiles.self, from: body)
        guard let nuancesJSON = gist.files.values.first?.content else {
            throw OTSpotify.SpotifyException(statusCode: 500, message: "Gist has no files")
        }
        let nuances = try JSONDecoder().decode([Nuance].self, from: Data(nuancesJSON.utf8))
        guard let best = nuances.max(by: { $0.v < $1.v }) else {
            throw OTSpotify.SpotifyException(statusCode: 500, message: "No nuance data found in gist")
        }
        return best
    }

    private static func fetchServerTime() async throws -> Int64 {
        let body: Data
        do {
            body = try await httpGet(serverTimeURL, headers: [:])
        } catch {
            throw OTSpotify.SpotifyException(statusCode: 503,
                message: "Failed to fetch Spotify server time: \(error.localizedDescription)")
        }
        return try JSONDecoder().decode(ServerTimeResponse.self, from: body).serverTime
    }

    /// 6-digit TOTP, HMAC-SHA1, 30s interval (RFC 6238) — same as Kotlin.
    private static func generateTotp(secret: String, serverTimeSec: Int64) -> String {
        let key = base32Decode(secret)
        let interval: Int64 = 30
        let timeStep = Int64(floor(Double(serverTimeSec) / Double(interval)))
        var timeBytes = [UInt8](repeating: 0, count: 8)
        var value = timeStep
        for i in stride(from: 7, through: 0, by: -1) {
            timeBytes[i] = UInt8(value & 0xFF)
            value >>= 8
        }
        let mac = HMAC<Insecure.SHA1>.authenticationCode(
            for: Data(timeBytes), using: SymmetricKey(data: Data(key)))
        let hash = Array(mac)
        let offset = Int(hash[hash.count - 1] & 0x0F)
        let code = (Int(hash[offset] & 0x7F) << 24)
            | (Int(hash[offset + 1]) << 16)
            | (Int(hash[offset + 2]) << 8)
            | Int(hash[offset + 3])
        return String(format: "%06d", code % 1_000_000)
    }

    private static func base32Decode(_ input: String) -> [UInt8] {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        let cleaned = input.uppercased().replacingOccurrences(of: "=", with: "")
        var output: [UInt8] = []
        var buffer = 0
        var bitsLeft = 0
        for c in cleaned {
            guard let value = alphabet.firstIndex(of: c) else { continue }
            buffer = (buffer << 5) | value
            bitsLeft += 5
            if bitsLeft >= 8 {
                bitsLeft -= 8
                output.append(UInt8((buffer >> bitsLeft) & 0xFF))
            }
        }
        return output
    }

    private static func httpGet(_ urlString: String, headers: [String: String]) async throws -> Data {
        var req = URLRequest(url: URL(string: urlString)!)
        req.httpMethod = "GET"
        req.timeoutInterval = 15
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        req.setValue("en", forHTTPHeaderField: "Accept-Language")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(code) else {
            throw OTSpotify.SpotifyException(statusCode: code,
                message: "HTTP \(code): \(String(data: data, encoding: .utf8) ?? "")")
        }
        return data
    }
}

// MARK: - SpotifyMapper.kt

enum OTSpotifyMapper {
    private static let normCacheMaxSize = 256
    private static let earlyExitThreshold = 0.95
    private static let lock = NSLock()
    private static var normalizeCache: [String: String] = [:]
    private static var normalizeOrder: [String] = []
    private static var bigramCache: [String: Set<String>] = [:]
    private static var bigramOrder: [String] = []

    struct PrecomputedTrack {
        var normalizedTitle: String
        var titleBigrams: Set<String>
        var normalizedArtist: String
        var artistBigrams: Set<String>
        var durationMs: Int
    }

    static func buildSearchQuery(_ track: OTSpotifyTrack) -> String {
        let artist = track.artists.first?.name ?? ""
        return artist.isEmpty ? track.name : "\(artist) \(track.name)"
    }

    static func getPlaylistThumbnail(_ playlist: OTSpotifyPlaylist) -> String? {
        playlist.images.first { ($0.width ?? 0) >= 200 && ($0.width ?? 0) <= 400 }?.url
            ?? playlist.images.first?.url
    }

    static func getTrackThumbnail(_ track: OTSpotifyTrack) -> String? {
        guard let images = track.album?.images else { return nil }
        return images.first { ($0.width ?? 0) >= 200 && ($0.width ?? 0) <= 400 }?.url
            ?? images.first?.url
    }

    static func precompute(title: String, artist: String, durationMs: Int) -> PrecomputedTrack {
        let normTitle = cachedNormalize(title)
        let normArtist = cachedNormalize(artist)
        return PrecomputedTrack(normalizedTitle: normTitle,
                                titleBigrams: cachedBigrams(normTitle),
                                normalizedArtist: normArtist,
                                artistBigrams: cachedBigrams(normArtist),
                                durationMs: durationMs)
    }

    static func matchScore(spotifyTitle: String, spotifyArtist: String,
                           spotifyDurationMs: Int, candidateTitle: String,
                           candidateArtist: String, candidateDurationSec: Int?) -> Double {
        let normSpotifyTitle = cachedNormalize(spotifyTitle)
        let normCandidateTitle = cachedNormalize(candidateTitle)
        let normSpotifyArtist = cachedNormalize(spotifyArtist)
        let normCandidateArtist = cachedNormalize(candidateArtist)
        let titleScore = bigramSimilarity(normSpotifyTitle, cachedBigrams(normSpotifyTitle),
                                          normCandidateTitle, cachedBigrams(normCandidateTitle))
        let artistScore = bigramSimilarity(normSpotifyArtist, cachedBigrams(normSpotifyArtist),
                                           normCandidateArtist, cachedBigrams(normCandidateArtist))
        let dScore = durationScore(spotifyDurationMs, candidateDurationSec)
        return titleScore * 0.45 + artistScore * 0.35 + dScore * 0.20
    }

    static func matchScorePrecomputed(_ precomputed: PrecomputedTrack,
                                      candidateTitle: String, candidateArtist: String,
                                      candidateDurationSec: Int?) -> Double {
        let normCandidateTitle = cachedNormalize(candidateTitle)
        let normCandidateArtist = cachedNormalize(candidateArtist)
        let titleScore = bigramSimilarity(precomputed.normalizedTitle, precomputed.titleBigrams,
                                          normCandidateTitle, cachedBigrams(normCandidateTitle))
        let artistScore = bigramSimilarity(precomputed.normalizedArtist, precomputed.artistBigrams,
                                           normCandidateArtist, cachedBigrams(normCandidateArtist))
        let dScore = durationScore(precomputed.durationMs, candidateDurationSec)
        return titleScore * 0.45 + artistScore * 0.35 + dScore * 0.20
    }

    static func earlyExitThresholdValue() -> Double { earlyExitThreshold }

    private static func durationScore(_ spotifyDurationMs: Int,
                                      _ candidateDurationSec: Int?) -> Double {
        guard let candidateDurationSec, spotifyDurationMs > 0 else { return 0.5 }
        let diff = abs(spotifyDurationMs / 1000 - candidateDurationSec)
        switch diff {
        case ...2: return 1.0
        case ...5: return 0.8
        case ...10: return 0.5
        case ...30: return 0.2
        default: return 0.0
        }
    }

    private static func cachedNormalize(_ title: String) -> String {
        lock.lock(); defer { lock.unlock() }
        if let hit = normalizeCache[title] { return hit }
        let normalized = normalizeTitle(title)
        normalizeCache[title] = normalized
        normalizeOrder.append(title)
        if normalizeOrder.count > normCacheMaxSize {
            normalizeCache.removeValue(forKey: normalizeOrder.removeFirst())
        }
        return normalized
    }

    private static func cachedBigrams(_ normalized: String) -> Set<String> {
        lock.lock(); defer { lock.unlock() }
        if let hit = bigramCache[normalized] { return hit }
        let chars = Array(normalized)
        let bigrams: Set<String> = chars.count < 2 ? [] : Set(
            (0..<(chars.count - 1)).map { String([chars[$0], chars[$0 + 1]]) })
        bigramCache[normalized] = bigrams
        bigramOrder.append(normalized)
        if bigramOrder.count > normCacheMaxSize {
            bigramCache.removeValue(forKey: bigramOrder.removeFirst())
        }
        return bigrams
    }

    private static func normalizeTitle(_ title: String) -> String {
        var s = title.lowercased()
        // Same 7 regex replacements, same order as Kotlin.
        let patterns = [
            #"\(feat\..*?\)"#, #"\(ft\..*?\)"#, #"\[.*?\]"#,
            #"(?i)\(.*remaster.*?\)"#, #"(?i)\(.*remix.*?\)"#,
            #"[^a-z0-9\s]"#, #"\s+"#,
        ]
        let replacements = ["", "", "", "", "", "", " "]
        for (pattern, replacement) in zip(patterns, replacements) {
            s = s.replacingOccurrences(of: pattern, with: replacement,
                                       options: .regularExpression)
        }
        return s.trimmingCharacters(in: .whitespaces)
    }

    private static func bigramSimilarity(_ a: String, _ bigramsA: Set<String>,
                                         _ b: String, _ bigramsB: Set<String>) -> Double {
        if a == b { return 1.0 }
        if bigramsA.isEmpty || bigramsB.isEmpty { return 0.0 }
        let intersection = bigramsA.filter { bigramsB.contains($0) }.count
        return (2.0 * Double(intersection)) / Double(bigramsA.count + bigramsB.count)
    }
}

// MARK: - jossredconnect/JossRedClient.kt (exact; blocking -> async on iOS)

enum OTJossRedClient {
    private static let baseURLAPI = "https://jossred.josprox.com/api/"
    private static let baseStreamURL = "https://jossred.josprox.com/yt/v2/stream/"

    struct JossRedException: LocalizedError {
        var statusCode: Int
        var message: String
        var errorDescription: String? { message }
    }

    static func getStreamingUrl(mediaId: String) async throws -> String {
        let encoded = mediaId.addingPercentEncoding(
            withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? mediaId
        let requestUrl = baseStreamURL + encoded
        var req = URLRequest(url: URL(string: requestUrl)!)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 10
        let response: URLResponse
        do {
            (_, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw JossRedException(statusCode: -1,
                                   message: "Error de conexión: \(error.localizedDescription)")
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(code) else {
            let message: String
            switch code {
            case 403: message = "Acceso denegado (403) para el recurso"
            case 404: message = "Recurso no encontrado (404)"
            case 400...499: message = "Error del cliente (\(code))"
            case 500...599: message = "Error del servidor (\(code))"
            default: message = "Error desconocido (\(code))"
            }
            throw JossRedException(statusCode: code, message: message)
        }
        _ = baseURLAPI // Kotlin const, unused there too
        return requestUrl
    }
}

// MARK: - Spotify.kt
// Internal GraphQL API (api-partner.spotify.com) for most operations,
// public REST (api.spotify.com/v1/) only where no GQL equivalent exists.

enum OTSpotify {
    static var accessToken: String?
    private static let gqlURL = "https://api-partner.spotify.com/pathfinder/v2/query"
    private static let restBase = "https://api.spotify.com/v1/"

    struct SpotifyException: LocalizedError {
        var statusCode: Int
        var message: String
        var retryAfterSec: Int64 = 0
        var errorDescription: String? { message }
    }

    static var logger: ((_ level: String, _ message: String) -> Void)?
    static var onHashExpired: ((_ operationName: String) -> Void)?

    private static func log(_ level: String, _ message: String) {
        logger?(level, message)
    }

    private static func randomUserAgent() -> String {
        let osOptions = [
            "Windows NT 10.0; Win64; x64",
            "Macintosh; Intel Mac OS X 10_15_7",
            "X11; Linux x86_64",
        ]
        let chromeMajor = 140 - Int.random(in: 0...4)
        let chromePatch = Int.random(in: 0...499)
        let os = osOptions.randomElement()!
        return "Mozilla/5.0 (\(os)) AppleWebKit/537.36 (KHTML, like Gecko) "
            + "Chrome/\(chromeMajor).0.\(chromePatch).0 Safari/537.36"
    }

    // JSON navigation helpers (JsonObject.obj/str/int/arr)
    private typealias JObj = [String: Any]
    private static func obj(_ dict: JObj?, _ key: String) -> JObj? { dict?[key] as? JObj }
    private static func str(_ dict: JObj?, _ key: String) -> String? { dict?[key] as? String }
    private static func int(_ dict: JObj?, _ key: String) -> Int? {
        if let i = dict?[key] as? Int { return i }
        if let d = dict?[key] as? Double { return Int(d) }
        return nil
    }
    private static func arr(_ dict: JObj?, _ key: String) -> [Any]? { dict?[key] as? [Any] }
    private static func asObj(_ value: Any?) -> JObj? { value as? JObj }
    private static func afterLastColon(_ s: String) -> String {
        s.components(separatedBy: ":").last ?? s
    }

    // GraphQL core

    private static func graphqlPost(operationName: String,
                                    variables: JObj = [:]) async throws -> JObj {
        guard let token = accessToken else {
            log("E", "GQL \(operationName) — no token")
            throw SpotifyException(statusCode: 401, message: "Not authenticated")
        }
        let primaryHash = try OTSpotifyHashProvider.getHash(operationName)
        var hashCandidates = [primaryHash]
        if let prev = OTSpotifyHashProvider.getPreviousHash(operationName), prev != primaryHash {
            hashCandidates.append(prev)
        }
        for (hashIdx, sha256Hash) in hashCandidates.enumerated() {
            let body = buildGqlBody(operationName: operationName,
                                    sha256Hash: sha256Hash, variables: variables)
            let result = try await executeGqlWithRetries(
                operationName: operationName, token: token, body: body)
            if result.isPersistedQueryNotFound {
                if hashIdx < hashCandidates.count - 1 {
                    log("W", "GQL \(operationName) hash rejected, trying previous_hash")
                    continue
                }
                log("E", "GQL \(operationName) all known hashes rejected, triggering remote refresh")
                onHashExpired?(operationName)
                throw SpotifyException(statusCode: 412,
                    message: "PersistedQueryNotFound for \(operationName) — hash may have rotated")
            }
            return result.json!
        }
        throw SpotifyException(statusCode: 412,
                               message: "No valid hash found for \(operationName)")
    }

    private static func buildGqlBody(operationName: String, sha256Hash: String,
                                     variables: JObj) -> JObj {
        [
            "variables": variables,
            "operationName": operationName,
            "extensions": ["persistedQuery": ["version": 1, "sha256Hash": sha256Hash] as JObj] as JObj,
        ]
    }

    private struct GqlResult { var json: JObj?; var isPersistedQueryNotFound: Bool }

    private static func executeGqlWithRetries(operationName: String, token: String,
                                              body: JObj) async throws -> GqlResult {
        let maxRetries = 3
        for attempt in 0..<maxRetries {
            log("D", "GQL POST \(operationName) (token: \(token.prefix(8))...)"
                + (attempt > 0 ? " [retry \(attempt)]" : ""))
            var req = URLRequest(url: URL(string: gqlURL)!)
            req.httpMethod = "POST"
            req.timeoutInterval = 30
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            req.setValue(randomUserAgent(), forHTTPHeaderField: "User-Agent")
            req.setValue("WebPlayer", forHTTPHeaderField: "app-platform")
            req.setValue("https://open.spotify.com", forHTTPHeaderField: "Origin")
            req.setValue("https://open.spotify.com/", forHTTPHeaderField: "Referer")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await URLSession.shared.data(for: req)
            let http = resp as? HTTPURLResponse
            let code = http?.statusCode ?? 0
            log("D", "GQL POST \(operationName) -> \(code)")
            if code == 401 {
                throw SpotifyException(statusCode: 401, message: "Token expired or invalid")
            }
            if code == 429 {
                let retryAfter = Int64(http?.value(forHTTPHeaderField: "Retry-After") ?? "")
                    ?? Int64(2 * (attempt + 1))
                if attempt < maxRetries - 1 {
                    log("W", "GQL \(operationName) -> 429, waiting \(retryAfter)s (attempt \(attempt + 1)/\(maxRetries))")
                    try await Task.sleep(for: .seconds(retryAfter))
                    continue
                }
                throw SpotifyException(statusCode: 429, message: "Rate limited",
                                       retryAfterSec: retryAfter)
            }
            if code == 412 {
                return GqlResult(json: nil, isPersistedQueryNotFound: true)
            }
            guard (200...299).contains(code) else {
                let bodyText = String(data: data, encoding: .utf8) ?? ""
                log("E", "GQL \(operationName) FAILED: \(code) — \(bodyText.prefix(200))")
                throw SpotifyException(statusCode: code,
                                       message: "GraphQL error \(code): \(bodyText)")
            }
            let responseJson = (try JSONSerialization.jsonObject(with: data) as? JObj) ?? [:]
            if let errors = arr(responseJson, "errors"), !errors.isEmpty {
                let errorMsg = str(asObj(errors.first), "message") ?? "Unknown GraphQL error"
                if errorMsg.localizedCaseInsensitiveContains("PersistedQueryNotFound") {
                    return GqlResult(json: nil, isPersistedQueryNotFound: true)
                }
                log("E", "GQL \(operationName) returned error: \(errorMsg)")
                throw SpotifyException(statusCode: 400, message: "GraphQL: \(errorMsg)")
            }
            return GqlResult(json: responseJson, isPersistedQueryNotFound: false)
        }
        throw SpotifyException(statusCode: 429,
                               message: "Rate limited after \(maxRetries) retries")
    }

    // REST core

    private static func authenticatedGet<T: Decodable>(
        _ endpoint: String, failFastOn429: Bool = false,
        queryItems: [URLQueryItem] = []) async throws -> T {
        guard let token = accessToken else {
            log("E", "REST \(endpoint) — no token")
            throw SpotifyException(statusCode: 401, message: "Not authenticated")
        }
        let maxRetries = failFastOn429 ? 1 : 3
        let maxRetryDelaySec: Int64 = 3
        for attempt in 0..<maxRetries {
            log("D", "REST GET \(endpoint) (token: \(token.prefix(8))...)"
                + (attempt > 0 ? " [retry \(attempt)]" : ""))
            var comps = URLComponents(string: restBase + endpoint)!
            if !queryItems.isEmpty { comps.queryItems = queryItems }
            var req = URLRequest(url: comps.url!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue(randomUserAgent(), forHTTPHeaderField: "User-Agent")
            req.setValue("WebPlayer", forHTTPHeaderField: "app-platform")
            req.setValue("https://open.spotify.com", forHTTPHeaderField: "Origin")
            req.setValue("https://open.spotify.com/", forHTTPHeaderField: "Referer")
            let (data, resp) = try await URLSession.shared.data(for: req)
            let http = resp as? HTTPURLResponse
            let code = http?.statusCode ?? 0
            log("D", "REST GET \(endpoint) -> \(code)")
            if code == 401 {
                throw SpotifyException(statusCode: 401, message: "Token expired or invalid")
            }
            if code == 429 {
                let retryAfter = Int64(http?.value(forHTTPHeaderField: "Retry-After") ?? "")
                    ?? Int64(2 * (attempt + 1))
                if failFastOn429 || retryAfter > maxRetryDelaySec {
                    log("W", "REST \(endpoint) -> 429, failing fast (retryAfter=\(retryAfter)s)")
                    throw SpotifyException(statusCode: 429, message: "Rate limited",
                                           retryAfterSec: retryAfter)
                }
                if attempt < maxRetries - 1 {
                    log("W", "REST \(endpoint) -> 429, waiting \(retryAfter)s (attempt \(attempt + 1)/\(maxRetries))")
                    try await Task.sleep(for: .seconds(retryAfter))
                    continue
                }
                throw SpotifyException(statusCode: 429, message: "Rate limited",
                                       retryAfterSec: retryAfter)
            }
            guard (200...299).contains(code) else {
                let bodyText = String(data: data, encoding: .utf8) ?? ""
                log("E", "REST \(endpoint) FAILED: \(code) — \(bodyText.prefix(200))")
                throw SpotifyException(statusCode: code,
                                       message: "Spotify API error \(code): \(bodyText)")
            }
            return try JSONDecoder().decode(T.self, from: data)
        }
        throw SpotifyException(statusCode: 429,
                               message: "Rate limited after \(maxRetries) retries")
    }

    // GQL response converters

    private static func parseGqlImage(_ source: JObj) -> OTSpotifyImage? {
        guard let url = str(source, "url") else { return nil }
        return OTSpotifyImage(url: url, height: int(source, "height"),
                              width: int(source, "width"))
    }

    private static func parseGqlImages(_ sources: [Any]?) -> [OTSpotifyImage] {
        sources?.compactMap { asObj($0).flatMap(parseGqlImage) } ?? []
    }

    private static func parseGqlSimpleArtist(_ artistObj: JObj) -> OTSpotifySimpleArtist? {
        guard let uri = str(artistObj, "uri") else { return nil }
        return OTSpotifySimpleArtist(id: afterLastColon(uri),
                                     name: str(obj(artistObj, "profile"), "name") ?? "",
                                     uri: uri)
    }

    private static func parseGqlTrack(_ trackData: JObj,
                                      albumOverride: OTSpotifySimpleAlbum? = nil,
                                      uriOverride: String? = nil) -> OTSpotifyTrack {
        let uri = uriOverride ?? str(trackData, "uri") ?? str(trackData, "_uri") ?? ""
        let trackId = afterLastColon(uri)
        let artists = arr(obj(trackData, "artists"), "items")?
            .compactMap { asObj($0).flatMap(parseGqlSimpleArtist) } ?? []
        let album: OTSpotifySimpleAlbum
        if let albumOverride {
            album = albumOverride
        } else {
            let albumData = obj(trackData, "albumOfTrack")
            let albumUri = str(albumData, "uri") ?? ""
            album = OTSpotifySimpleAlbum(
                id: afterLastColon(albumUri),
                name: str(albumData, "name") ?? "",
                images: parseGqlImages(arr(obj(albumData, "coverArt"), "sources")),
                uri: albumUri.isEmpty ? nil : albumUri)
        }
        return OTSpotifyTrack(id: trackId,
                              name: str(trackData, "name") ?? "",
                              artists: artists,
                              album: album,
                              durationMs: parseGqlTrackDurationMs(trackData),
                              uri: uri.isEmpty ? nil : uri)
    }

    private static func parseGqlTrackDurationMs(_ trackData: JObj) -> Int {
        if let v = int(obj(trackData, "duration"), "totalMilliseconds"), v > 0 { return v }
        if let v = int(trackData, "durationMs"), v > 0 { return v }
        if let v = int(trackData, "duration_ms"), v > 0 { return v }
        if let sec = int(trackData, "duration"), sec > 0 { return sec * 1000 }
        return 0
    }

    private static func parseGqlPlaylistImages(_ imagesObj: JObj?) -> [OTSpotifyImage] {
        arr(imagesObj, "items")?.flatMap { group in
            parseGqlImages(arr(asObj(group), "sources"))
        } ?? []
    }

    private static func libraryVars(filters: [String], limit: Int, offset: Int,
                                    flatten: Bool, folderUri: String?,
                                    includeFoldersWhenFlattening: Bool) -> JObj {
        [
            "filters": filters,
            "order": NSNull(),
            "textFilter": "",
            "features": ["LIKED_SONGS", "YOUR_EPISODES_V2", "PRERELEASES", "EVENTS"],
            "limit": limit,
            "offset": offset,
            "flatten": flatten,
            "expandedFolders": [Any](),
            "folderUri": folderUri ?? NSNull(),
            "includeFoldersWhenFlattening": includeFoldersWhenFlattening,
        ]
    }

    // User profile (GQL with REST fallback)

    static func me() async -> Result<OTSpotifyUser, Error> {
        do {
            do {
                let response = try await graphqlPost(operationName: "profileAttributes")
                guard let profile = obj(obj(obj(response, "data"), "me"), "profile") else {
                    throw SpotifyException(statusCode: 500,
                                           message: "Invalid profileAttributes response")
                }
                let uri = str(profile, "uri") ?? ""
                return .success(OTSpotifyUser(
                    id: afterLastColon(uri),
                    displayName: str(profile, "name"),
                    email: nil,
                    images: parseGqlImages(arr(obj(profile, "avatar"), "sources"))))
            } catch {
                log("W", "GQL me() failed, falling back to REST: \(error.localizedDescription)")
                return .success(try await authenticatedGet("me"))
            }
        } catch {
            return .failure(error)
        }
    }

    // Playlists (GQL libraryV3, flatten=true)

    static func myPlaylists(limit: Int = 50, offset: Int = 0)
        async -> Result<OTSpotifyPaging<OTSpotifyPlaylist>, Error> {
        do {
            let vars = libraryVars(filters: ["Playlists"], limit: limit, offset: offset,
                                   flatten: true, folderUri: nil,
                                   includeFoldersWhenFlattening: false)
            let response = try await graphqlPost(operationName: "libraryV3", variables: vars)
            guard let libraryData = obj(obj(obj(response, "data"), "me"), "libraryV3") else {
                throw SpotifyException(statusCode: 500, message: "Invalid libraryV3 response")
            }
            let totalCount = int(libraryData, "totalCount") ?? 0
            let pagingInfo = obj(libraryData, "pagingInfo")
            let playlists = arr(libraryData, "items")?.compactMap { elem -> OTSpotifyPlaylist? in
                guard let wrapper = obj(asObj(elem), "item"),
                      str(wrapper, "__typename") == "PlaylistResponseWrapper" else { return nil }
                return parsePlaylistWrapper(wrapper)
            } ?? []
            return .success(OTSpotifyPaging(items: playlists, total: totalCount,
                                            limit: int(pagingInfo, "limit") ?? limit,
                                            offset: int(pagingInfo, "offset") ?? offset))
        } catch { return .failure(error) }
    }

    // Library hierarchy (folders preserved)

    static func myLibraryNode(folderUri: String? = nil, limit: Int = 50, offset: Int = 0)
        async -> Result<OTSpotifyPaging<OTSpotifyLibraryItem>, Error> {
        do {
            let vars = libraryVars(filters: ["Playlists"], limit: limit, offset: offset,
                                   flatten: false, folderUri: folderUri,
                                   includeFoldersWhenFlattening: true)
            let response = try await graphqlPost(operationName: "libraryV3", variables: vars)
            guard let libraryData = obj(obj(obj(response, "data"), "me"), "libraryV3") else {
                throw SpotifyException(statusCode: 500, message: "Invalid libraryV3 response")
            }
            let totalCount = int(libraryData, "totalCount") ?? 0
            let pagingInfo = obj(libraryData, "pagingInfo")
            let rawItems = arr(libraryData, "items") ?? []
            log("D", "myLibraryNode(folder=\(folderUri ?? "nil")): \(rawItems.count) raw items")
            var typeCounts: [String: Int] = [:]
            for elem in rawItems {
                let tn = str(obj(asObj(elem), "item"), "__typename") ?? "<missing>"
                typeCounts[tn, default: 0] += 1
            }
            log("D", "myLibraryNode: typename counts = \(typeCounts)")
            let items: [OTSpotifyLibraryItem] = rawItems.compactMap { elem in
                guard let wrapper = obj(asObj(elem), "item") else { return nil }
                let typeName = str(wrapper, "__typename") ?? ""
                if typeName == "PlaylistResponseWrapper"
                    || typeName.localizedCaseInsensitiveContains("Playlist") {
                    return parsePlaylistWrapper(wrapper).map(OTSpotifyLibraryItem.playlist)
                }
                if typeName == "FolderResponseWrapper"
                    || typeName.localizedCaseInsensitiveContains("Folder") {
                    if let folder = parseFolderWrapper(wrapper) {
                        return .folder(folder)
                    }
                    log("W", "myLibraryNode: failed to parse folder wrapper, keys=\(wrapper.keys)")
                    return nil
                }
                log("D", "myLibraryNode: skipping unknown __typename='\(typeName)'")
                return nil
            }
            return .success(OTSpotifyPaging(items: items, total: totalCount,
                                            limit: int(pagingInfo, "limit") ?? limit,
                                            offset: int(pagingInfo, "offset") ?? offset))
        } catch { return .failure(error) }
    }

    private static func parsePlaylistWrapper(_ wrapper: JObj) -> OTSpotifyPlaylist? {
        guard let data = obj(wrapper, "data"),
              str(data, "__typename") == "Playlist",
              let playlistUri = str(wrapper, "_uri") else { return nil }
        let playlistId = afterLastColon(playlistUri)
        let ownerData = obj(obj(data, "ownerV2"), "data")
        let ownerId = str(ownerData, "uri").map(afterLastColon) ?? str(ownerData, "id") ?? ""
        return OTSpotifyPlaylist(
            id: playlistId,
            name: str(data, "name") ?? "",
            description: str(data, "description"),
            images: parseGqlPlaylistImages(obj(data, "images")),
            owner: OTSpotifyPlaylistOwner(id: ownerId,
                                          displayName: str(ownerData, "name"),
                                          uri: str(ownerData, "uri")),
            tracks: OTSpotifyPlaylistTracksRef(total: parsePlaylistTrackCount(data)),
            uri: playlistUri)
    }

    private static func parsePlaylistTrackCount(_ data: JObj) -> Int? {
        int(obj(data, "content"), "totalCount")
            ?? int(obj(data, "contents"), "totalCount")
            ?? int(obj(data, "tracks"), "totalCount")
            ?? int(obj(data, "tracksV2"), "totalCount")
            ?? int(data, "totalCount")
            ?? int(data, "trackCount")
            ?? int(data, "numTracks")
    }

    private static func parseFolderWrapper(_ wrapper: JObj) -> OTSpotifyLibraryFolder? {
        guard let uri = str(wrapper, "_uri") else { return nil }
        guard let name = str(obj(wrapper, "data"), "name") ?? str(wrapper, "name")
        else { return nil }
        let total = int(obj(wrapper, "data"), "totalLength")
            ?? int(obj(wrapper, "data"), "numberOfItems")
            ?? int(wrapper, "totalLength") ?? 0
        return OTSpotifyLibraryFolder(uri: uri, name: name, totalChildren: total)
    }

    // Library artists

    static func myArtists(limit: Int = 50, offset: Int = 0)
        async -> Result<OTSpotifyPaging<OTSpotifyArtist>, Error> {
        do {
            let vars = libraryVars(filters: ["Artists"], limit: limit, offset: offset,
                                   flatten: false, folderUri: nil,
                                   includeFoldersWhenFlattening: true)
            let response = try await graphqlPost(operationName: "libraryV3", variables: vars)
            guard let libraryData = obj(obj(obj(response, "data"), "me"), "libraryV3") else {
                throw SpotifyException(statusCode: 500, message: "Invalid libraryV3 response")
            }
            let totalCount = int(libraryData, "totalCount") ?? 0
            let pagingInfo = obj(libraryData, "pagingInfo")
            let artists: [OTSpotifyArtist] = arr(libraryData, "items")?.compactMap { elem in
                guard let wrapper = obj(asObj(elem), "item") else { return nil }
                let typeName = str(wrapper, "__typename") ?? ""
                guard typeName.localizedCaseInsensitiveContains("Artist"),
                      let data = obj(wrapper, "data"),
                      let artistUri = str(wrapper, "_uri") ?? str(data, "uri"),
                      let name = str(obj(data, "profile"), "name") ?? str(data, "name")
                else { return nil }
                let images = parseGqlImages(
                    arr(obj(obj(data, "visuals"), "avatarImage"), "sources"))
                return OTSpotifyArtist(id: afterLastColon(artistUri), name: name,
                                       images: images, uri: artistUri)
            } ?? []
            return .success(OTSpotifyPaging(items: artists, total: totalCount,
                                            limit: int(pagingInfo, "limit") ?? limit,
                                            offset: int(pagingInfo, "offset") ?? offset))
        } catch { return .failure(error) }
    }

    // Playlist detail / tracks (fetchPlaylist)

    static func playlist(playlistId: String) async -> Result<OTSpotifyPlaylist, Error> {
        do {
            let vars: JObj = ["uri": "spotify:playlist:\(playlistId)", "offset": 0,
                              "limit": 25, "enableWatchFeedEntrypoint": true]
            let response = try await graphqlPost(operationName: "fetchPlaylist", variables: vars)
            guard let playlist = obj(obj(response, "data"), "playlistV2") else {
                throw SpotifyException(statusCode: 500,
                                       message: "Invalid fetchPlaylist response")
            }
            let ownerData = obj(obj(playlist, "ownerV2"), "data")
            let ownerUri = str(ownerData, "uri") ?? ""
            let images = arr(obj(playlist, "images"), "items")?.first
                .map { parseGqlImages(arr(asObj($0), "sources")) } ?? []
            return .success(OTSpotifyPlaylist(
                id: playlistId,
                name: str(playlist, "name") ?? "",
                description: str(playlist, "description"),
                images: images,
                owner: OTSpotifyPlaylistOwner(id: afterLastColon(ownerUri),
                                              displayName: str(ownerData, "name"),
                                              uri: ownerUri.isEmpty ? nil : ownerUri),
                tracks: OTSpotifyPlaylistTracksRef(total: parsePlaylistTrackCount(playlist)),
                collaborative: (arr(obj(playlist, "members"), "items")?.count ?? 0) > 1))
        } catch { return .failure(error) }
    }

    static func playlistTracks(playlistId: String, limit: Int = 100, offset: Int = 0)
        async -> Result<OTSpotifyPaging<OTSpotifyPlaylistTrack>, Error> {
        do {
            let vars: JObj = ["uri": "spotify:playlist:\(playlistId)", "offset": offset,
                              "limit": limit, "enableWatchFeedEntrypoint": false]
            let response = try await graphqlPost(operationName: "fetchPlaylist", variables: vars)
            guard let content = obj(obj(obj(response, "data"), "playlistV2"), "content") else {
                throw SpotifyException(statusCode: 500,
                                       message: "No content in fetchPlaylist response")
            }
            let tracks: [OTSpotifyPlaylistTrack] = arr(content, "items")?.compactMap { elem in
                guard let itemWrapper = obj(asObj(elem), "itemV2"),
                      let itemData = obj(itemWrapper, "data") else { return nil }
                let wrapperUri = str(itemWrapper, "_uri") ?? str(itemWrapper, "uri")
                let uid = str(asObj(elem), "uid") ?? str(itemWrapper, "uid")
                return OTSpotifyPlaylistTrack(
                    track: parseGqlTrack(itemData, uriOverride: wrapperUri), uid: uid)
            } ?? []
            return .success(OTSpotifyPaging(items: tracks,
                                            total: int(content, "totalCount") ?? 0,
                                            limit: limit, offset: offset))
        } catch { return .failure(error) }
    }

    // Playlist mutations

    struct PlaylistItemRef { var uri: String; var uid: String }

    static func addTracksToPlaylist(playlistId: String, trackUris: [String])
        async -> Result<Void, Error> {
        do {
            let vars: JObj = [
                "playlistUri": "spotify:playlist:\(playlistId)",
                "playlistItemUris": trackUris,
                "newPosition": ["moveType": "BOTTOM_OF_PLAYLIST", "fromUid": NSNull()] as JObj,
            ]
            log("D", "addTracksToPlaylist: sending mutation for \(playlistId) with \(trackUris.count) tracks")
            // Kotlin withTimeout(20_000); URLSession timeout is 30s in executeGql.
            _ = try await graphqlPost(operationName: "addToPlaylist", variables: vars)
            log("D", "addTracksToPlaylist: added \(trackUris.count) tracks to \(playlistId)")
            return .success(())
        } catch { return .failure(error) }
    }

    static func removeTracksFromPlaylist(playlistId: String, items: [PlaylistItemRef])
        async -> Result<Void, Error> {
        do {
            let vars: JObj = ["playlistUri": "spotify:playlist:\(playlistId)",
                              "uids": items.map(\.uid)]
            _ = try await graphqlPost(operationName: "removeFromPlaylist", variables: vars)
            log("D", "removeTracksFromPlaylist: removed \(items.count) items from \(playlistId)")
            return .success(())
        } catch { return .failure(error) }
    }

    static func moveItemsInPlaylist(playlistId: String, uids: [String], beforeUid: String?)
        async -> Result<Void, Error> {
        do {
            let newPosition: JObj = beforeUid != nil
                ? ["moveType": "BEFORE_UID", "fromUid": beforeUid!]
                : ["moveType": "BOTTOM_OF_PLAYLIST", "fromUid": NSNull()]
            let vars: JObj = ["playlistUri": "spotify:playlist:\(playlistId)",
                              "uids": uids, "newPosition": newPosition]
            _ = try await graphqlPost(operationName: "moveItemsInPlaylist", variables: vars)
            log("D", "moveItemsInPlaylist: moved \(uids.count) items (before=\(beforeUid ?? "nil")) in \(playlistId)")
            return .success(())
        } catch { return .failure(error) }
    }

    static func editPlaylistAttributes(playlistId: String, newName: String? = nil,
                                       newDescription: String? = nil)
        async -> Result<Void, Error> {
        do {
            var vars: JObj = ["playlistUri": "spotify:playlist:\(playlistId)"]
            if let newName { vars["newName"] = newName }
            if let newDescription { vars["newDescription"] = newDescription }
            _ = try await graphqlPost(operationName: "editPlaylistAttributes", variables: vars)
            log("D", "editPlaylistAttributes: updated \(playlistId) (name=\(newName ?? "nil"))")
            return .success(())
        } catch { return .failure(error) }
    }

    // Liked songs (fetchLibraryTracks)

    static func likedSongs(limit: Int = 50, offset: Int = 0)
        async -> Result<OTSpotifyPaging<OTSpotifySavedTrack>, Error> {
        do {
            let vars: JObj = ["offset": offset, "limit": limit]
            let response = try await graphqlPost(operationName: "fetchLibraryTracks",
                                                 variables: vars)
            guard let tracksData = obj(obj(obj(obj(response, "data"), "me"), "library"), "tracks")
            else {
                throw SpotifyException(statusCode: 500,
                                       message: "Invalid fetchLibraryTracks response")
            }
            let savedTracks: [OTSpotifySavedTrack] = arr(tracksData, "items")?.compactMap { elem in
                guard let trackWrapper = obj(asObj(elem), "track"),
                      let trackData = obj(trackWrapper, "data") else { return nil }
                let wrapperUri = str(trackWrapper, "_uri") ?? str(trackWrapper, "uri")
                return OTSpotifySavedTrack(
                    track: parseGqlTrack(trackData, uriOverride: wrapperUri))
            } ?? []
            return .success(OTSpotifyPaging(items: savedTracks,
                                            total: int(tracksData, "totalCount") ?? 0,
                                            limit: limit, offset: offset))
        } catch { return .failure(error) }
    }

    // Library mutations

    static func addToLibrary(uris: [String]) async -> Result<Void, Error> {
        do {
            _ = try await graphqlPost(operationName: "addToLibrary",
                                      variables: ["libraryItemUris": uris])
            log("D", "addToLibrary: added \(uris.count) items")
            return .success(())
        } catch { return .failure(error) }
    }

    static func removeFromLibrary(uris: [String]) async -> Result<Void, Error> {
        do {
            _ = try await graphqlPost(operationName: "removeFromLibrary",
                                      variables: ["libraryItemUris": uris])
            log("D", "removeFromLibrary: removed \(uris.count) items")
            return .success(())
        } catch { return .failure(error) }
    }

    // REST fallbacks

    static func topTracks(timeRange: String = "medium_term", limit: Int = 50, offset: Int = 0)
        async -> Result<OTSpotifyPaging<OTSpotifyTrack>, Error> {
        do {
            return .success(try await authenticatedGet("me/top/tracks", failFastOn429: true,
                queryItems: [.init(name: "time_range", value: timeRange),
                             .init(name: "limit", value: String(limit)),
                             .init(name: "offset", value: String(offset))]))
        } catch { return .failure(error) }
    }

    static func topArtists(timeRange: String = "medium_term", limit: Int = 50, offset: Int = 0)
        async -> Result<OTSpotifyPaging<OTSpotifyArtist>, Error> {
        do {
            return .success(try await authenticatedGet("me/top/artists", failFastOn429: true,
                queryItems: [.init(name: "time_range", value: timeRange),
                             .init(name: "limit", value: String(limit)),
                             .init(name: "offset", value: String(offset))]))
        } catch { return .failure(error) }
    }

    static func recommendations(seedTrackIds: [String] = [], seedArtistIds: [String] = [],
                                seedGenres: [String] = [], limit: Int = 50)
        async -> Result<OTSpotifyRecommendations, Error> {
        do {
            var items: [URLQueryItem] = []
            if !seedTrackIds.isEmpty {
                items.append(.init(name: "seed_tracks", value: seedTrackIds.joined(separator: ",")))
            }
            if !seedArtistIds.isEmpty {
                items.append(.init(name: "seed_artists", value: seedArtistIds.joined(separator: ",")))
            }
            if !seedGenres.isEmpty {
                items.append(.init(name: "seed_genres", value: seedGenres.joined(separator: ",")))
            }
            items.append(.init(name: "limit", value: String(limit)))
            return .success(try await authenticatedGet("recommendations", queryItems: items))
        } catch { return .failure(error) }
    }

    // Search (searchDesktop)

    static func search(query: String, types: [String] = ["track"],
                       limit: Int = 20, offset: Int = 0)
        async -> Result<OTSpotifySearchResult, Error> {
        do {
            _ = types // Kotlin accepts types but GQL vars ignore it (same here)
            let vars: JObj = [
                "searchTerm": query, "offset": offset, "limit": limit,
                "numberOfTopResults": 5, "includeAudiobooks": false,
                "includeArtistHasConcertsField": false, "includePreReleases": false,
                "includeLocalConcertsField": false, "includeAuthors": false,
            ]
            let response = try await graphqlPost(operationName: "searchDesktop", variables: vars)
            guard let searchData = obj(obj(response, "data"), "searchV2") else {
                throw SpotifyException(statusCode: 500,
                                       message: "Invalid searchDesktop response")
            }
            let tracksSection = obj(searchData, "tracksV2")
            let trackItems: [OTSpotifyTrack] = arr(tracksSection, "items")?.compactMap { elem in
                guard let itemWrapper = obj(asObj(elem), "item"),
                      str(itemWrapper, "__typename") == "TrackResponseWrapper",
                      let data = obj(itemWrapper, "data"),
                      str(data, "__typename") == "Track" else { return nil }
                let wrapperUri = str(itemWrapper, "_uri") ?? str(itemWrapper, "uri")
                return parseGqlTrack(data, uriOverride: wrapperUri)
            } ?? []
            let albumsSection = obj(searchData, "albumsV2")
            let albumItems: [OTSpotifyAlbum] = arr(albumsSection, "items")?.compactMap { elem in
                guard let wrapper = asObj(elem),
                      str(wrapper, "__typename") == "AlbumResponseWrapper",
                      let data = obj(wrapper, "data"),
                      str(data, "__typename") == "Album" else { return nil }
                return parseGqlSearchAlbum(data)
            } ?? []
            let artistsSection = obj(searchData, "artists")
            let artistItems: [OTSpotifyArtist] = arr(artistsSection, "items")?.compactMap { elem in
                guard let wrapper = asObj(elem),
                      str(wrapper, "__typename") == "ArtistResponseWrapper",
                      let data = obj(wrapper, "data"),
                      str(data, "__typename") == "Artist" else { return nil }
                return parseGqlSearchArtist(data)
            } ?? []
            let playlistsSection = obj(searchData, "playlists")
            let playlistItems: [OTSpotifyPlaylist] = arr(playlistsSection, "items")?.compactMap { elem in
                guard let wrapper = asObj(elem),
                      str(wrapper, "__typename") == "PlaylistResponseWrapper",
                      let data = obj(wrapper, "data"),
                      str(data, "__typename") == "Playlist" else { return nil }
                return parseGqlSearchPlaylist(data)
            } ?? []
            return .success(OTSpotifySearchResult(
                tracks: OTSpotifyPaging(items: trackItems,
                                        total: int(tracksSection, "totalCount") ?? 0,
                                        limit: limit, offset: offset),
                playlists: playlistItems.isEmpty ? nil : OTSpotifyPaging(
                    items: playlistItems, total: int(playlistsSection, "totalCount") ?? 0,
                    limit: limit, offset: offset),
                albums: albumItems.isEmpty ? nil : OTSpotifyPaging(
                    items: albumItems, total: int(albumsSection, "totalCount") ?? 0,
                    limit: limit, offset: offset),
                artists: artistItems.isEmpty ? nil : OTSpotifyPaging(
                    items: artistItems, total: int(artistsSection, "totalCount") ?? 0,
                    limit: limit, offset: offset)))
        } catch { return .failure(error) }
    }

    private static func parseGqlSearchAlbum(_ data: JObj) -> OTSpotifyAlbum {
        let uri = str(data, "uri") ?? ""
        return OTSpotifyAlbum(
            id: afterLastColon(uri),
            name: str(data, "name") ?? "",
            albumType: str(data, "type")?.lowercased(),
            artists: arr(obj(data, "artists"), "items")?
                .compactMap { asObj($0).flatMap(parseGqlSimpleArtist) } ?? [],
            images: parseGqlImages(arr(obj(data, "coverArt"), "sources")),
            releaseDate: int(obj(data, "date"), "year").map(String.init),
            uri: uri.isEmpty ? nil : uri)
    }

    private static func parseGqlSearchArtist(_ data: JObj) -> OTSpotifyArtist {
        let uri = str(data, "uri") ?? ""
        return OTSpotifyArtist(
            id: afterLastColon(uri),
            name: str(obj(data, "profile"), "name") ?? "",
            images: parseGqlImages(arr(obj(obj(data, "visuals"), "avatarImage"), "sources")),
            uri: uri.isEmpty ? nil : uri)
    }

    private static func parseGqlSearchPlaylist(_ data: JObj) -> OTSpotifyPlaylist {
        let uri = str(data, "uri") ?? ""
        let ownerData = obj(obj(data, "ownerV2"), "data")
        let ownerUri = str(ownerData, "uri") ?? ""
        return OTSpotifyPlaylist(
            id: afterLastColon(uri),
            name: str(data, "name") ?? "",
            description: str(data, "description"),
            images: parseGqlPlaylistImages(obj(data, "images")),
            owner: OTSpotifyPlaylistOwner(id: afterLastColon(ownerUri),
                                          displayName: str(ownerData, "name"),
                                          uri: ownerUri.isEmpty ? nil : ownerUri),
            uri: uri.isEmpty ? nil : uri)
    }

    // New releases (queryWhatsNewFeed)

    struct NewReleasesResponse: Codable {
        var albums: OTSpotifyPaging<OTSpotifyAlbum>?
        init(albums: OTSpotifyPaging<OTSpotifyAlbum>? = nil) { self.albums = albums }
    }

    static func newReleases(limit: Int = 20, offset: Int = 0)
        async -> Result<NewReleasesResponse, Error> {
        do {
            let vars: JObj = ["offset": offset, "limit": limit,
                              "onlyUnPlayedItems": false,
                              "includedContentTypes": ["ALBUM"]]
            let response = try await graphqlPost(operationName: "queryWhatsNewFeed",
                                                 variables: vars)
            guard let feedData = obj(obj(response, "data"), "whatsNewFeedItems") else {
                throw SpotifyException(statusCode: 500,
                                       message: "Invalid queryWhatsNewFeed response")
            }
            let pagingInfo = obj(feedData, "pagingInfo")
            let albums: [OTSpotifyAlbum] = arr(feedData, "items")?.compactMap { elem in
                guard let content = obj(asObj(elem), "content"),
                      str(content, "__typename") == "AlbumResponseWrapper",
                      let data = obj(content, "data"),
                      str(data, "__typename") == "Album",
                      let uri = str(data, "uri") else { return nil }
                return OTSpotifyAlbum(
                    id: afterLastColon(uri),
                    name: str(data, "name") ?? "",
                    albumType: str(data, "albumType")?.lowercased(),
                    artists: arr(obj(data, "artists"), "items")?
                        .compactMap { asObj($0).flatMap(parseGqlSimpleArtist) } ?? [],
                    images: parseGqlImages(arr(obj(data, "coverArt"), "sources")),
                    releaseDate: str(obj(data, "date"), "isoString"),
                    uri: uri)
            } ?? []
            return .success(NewReleasesResponse(albums: OTSpotifyPaging(
                items: albums, total: int(feedData, "totalCount") ?? 0,
                limit: int(pagingInfo, "limit") ?? limit,
                offset: int(pagingInfo, "offset") ?? offset)))
        } catch { return .failure(error) }
    }

    // Home feed (home)

    static func home(sectionItemsLimit: Int = 10,
                     timeZone: String = TimeZone.current.identifier)
        async -> Result<OTSpotifyHomeFeed, Error> {
        do {
            log("D", "spotifyHome: GQL home() request — timeZone=\(timeZone) limit=\(sectionItemsLimit)")
            let vars: JObj = [
                "homeEndUserIntegration": "INTEGRATION_WEB_PLAYER",
                "timeZone": timeZone, "sp_t": "", "facet": "",
                "sectionItemsLimit": sectionItemsLimit,
                "includeEpisodeContentRatingsV2": false,
            ]
            let response = try await graphqlPost(operationName: "home", variables: vars)
            guard let homeData = obj(obj(response, "data"), "home") else {
                log("E", "spotifyHome: GQL response has no data.home")
                throw SpotifyException(statusCode: 500, message: "Invalid home response")
            }
            let greeting = str(obj(homeData, "greeting"), "transformedLabel")
            log("D", "spotifyHome: GQL home() OK greeting='\(greeting ?? "nil")'")
            guard let sectionElements = arr(
                obj(obj(homeData, "sectionContainer"), "sections"), "items") else {
                log("W", "spotifyHome: no sectionContainer.sections.items in response")
                return .success(OTSpotifyHomeFeed(greeting: greeting, sections: []))
            }
            log("D", "spotifyHome: parsing \(sectionElements.count) raw sections")
            let sections = sectionElements.compactMap { asObj($0).flatMap(parseHomeSection) }
            log("D", "spotifyHome: parsed \(sections.count)/\(sectionElements.count) sections successfully")
            return .success(OTSpotifyHomeFeed(greeting: greeting, sections: sections))
        } catch { return .failure(error) }
    }

    private static func parseHomeSection(_ sectionObj: JObj) -> OTSpotifyHomeFeedSection? {
        guard let sectionData = obj(sectionObj, "data"),
              let typename = str(sectionData, "__typename") else { return nil }
        let titleObj = obj(sectionData, "title")
        let title = str(titleObj, "transformedLabel")
            ?? str(titleObj, "translatedBaseText")
            ?? str(titleObj, "text")
        let sectionItems = obj(sectionObj, "sectionItems")
        let totalCount = int(sectionItems, "totalCount") ?? 0
        guard let itemElements = arr(sectionItems, "items") else { return nil }
        let items = itemElements.compactMap { asObj($0).flatMap(parseHomeItem) }
        if items.isEmpty { return nil }
        return OTSpotifyHomeFeedSection(sectionUri: str(sectionObj, "uri") ?? "",
                                        title: title, typename: typename,
                                        totalCount: totalCount, items: items)
    }

    private static func parseHomeItem(_ itemObj: JObj) -> OTSpotifyHomeFeedItem? {
        guard let content = obj(itemObj, "content"),
              let wrapper = str(content, "__typename"),
              let data = obj(content, "data") else { return nil }
        switch wrapper {
        case "PlaylistResponseWrapper": return parseHomePlaylist(data)
        case "AlbumResponseWrapper": return parseHomeAlbum(data)
        case "ArtistResponseWrapper": return parseHomeArtist(data)
        default: return nil
        }
    }

    private static func parseHomePlaylist(_ data: JObj) -> OTSpotifyHomeFeedItem? {
        guard let uri = str(data, "uri") else { return nil }
        let imageItem = arr(obj(data, "images"), "items")?.first.flatMap { asObj($0) }
        let imageUrl = arr(imageItem, "sources")?.first.flatMap { asObj($0) }.flatMap { str($0, "url") }
        let colorHex = str(obj(obj(imageItem, "extractedColors"), "colorDark"), "hex")
        let madeFor = arr(data, "attributes")?
            .first { str(asObj($0), "key") == "madeFor.username" }
            .flatMap { asObj($0) }.flatMap { str($0, "value") }
        return .playlist(uri: uri, id: afterLastColon(uri),
                         name: str(data, "name") ?? "",
                         description: str(data, "description"),
                         format: str(data, "format"),
                         totalCount: int(obj(data, "content"), "totalCount") ?? 0,
                         imageUrl: imageUrl, extractedColorHex: colorHex,
                         ownerName: str(obj(obj(data, "ownerV2"), "data"), "name"),
                         madeForUsername: madeFor)
    }

    private static func parseHomeAlbum(_ data: JObj) -> OTSpotifyHomeFeedItem? {
        guard let uri = str(data, "uri") else { return nil }
        let artists = arr(obj(data, "artists"), "items")?
            .compactMap { asObj($0).flatMap(parseGqlSimpleArtist) } ?? []
        let imageUrl = arr(obj(data, "coverArt"), "sources")?.first
            .flatMap { asObj($0) }.flatMap { str($0, "url") }
        return .album(uri: uri, id: afterLastColon(uri),
                      name: str(data, "name") ?? "",
                      albumType: str(data, "type")?.lowercased(),
                      artists: artists, imageUrl: imageUrl)
    }

    private static func parseHomeArtist(_ data: JObj) -> OTSpotifyHomeFeedItem? {
        guard let uri = str(data, "uri") else { return nil }
        let imageUrl = arr(obj(obj(data, "visuals"), "avatarImage"), "sources")?.first
            .flatMap { asObj($0) }.flatMap { str($0, "url") }
        return .artist(uri: uri, id: afterLastColon(uri),
                       name: str(obj(data, "profile"), "name") ?? "",
                       imageUrl: imageUrl)
    }

    // Album (getAlbum)

    static func album(albumId: String) async -> Result<OTSpotifyAlbum, Error> {
        do {
            let vars: JObj = ["uri": "spotify:album:\(albumId)", "locale": "",
                              "offset": 0, "limit": 50]
            let response = try await graphqlPost(operationName: "getAlbum", variables: vars)
            guard let albumData = obj(obj(response, "data"), "albumUnion") else {
                throw SpotifyException(statusCode: 500, message: "Invalid getAlbum response")
            }
            let artists = arr(obj(albumData, "artists"), "items")?
                .compactMap { asObj($0).flatMap(parseGqlSimpleArtist) } ?? []
            let albumImages = parseGqlImages(arr(obj(albumData, "coverArt"), "sources"))
            let albumSimple = OTSpotifySimpleAlbum(
                id: albumId, name: str(albumData, "name") ?? "", images: albumImages,
                releaseDate: str(obj(albumData, "date"), "isoString"),
                albumType: str(albumData, "type")?.lowercased(),
                artists: artists, uri: "spotify:album:\(albumId)")
            let tracksData = obj(albumData, "tracksV2")
            let trackItems: [OTSpotifyTrack] = arr(tracksData, "items")?.compactMap { elem in
                guard let trackObj = obj(asObj(elem), "track") else { return nil }
                return parseGqlTrack(trackObj, albumOverride: albumSimple)
            } ?? []
            return .success(OTSpotifyAlbum(
                id: albumId, name: str(albumData, "name") ?? "",
                albumType: str(albumData, "type")?.lowercased(),
                artists: artists, images: albumImages,
                releaseDate: str(obj(albumData, "date"), "isoString"),
                totalTracks: int(tracksData, "totalCount") ?? 0,
                tracks: OTSpotifyPaging(items: trackItems,
                                        total: int(tracksData, "totalCount") ?? 0),
                uri: "spotify:album:\(albumId)"))
        } catch { return .failure(error) }
    }

    // Artist (queryArtistOverview)

    struct ArtistTopTracksResponse: Codable {
        var tracks: [OTSpotifyTrack] = []
        init(tracks: [OTSpotifyTrack] = []) { self.tracks = tracks }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            tracks = try c.decodeIfPresent([OTSpotifyTrack].self, forKey: .tracks) ?? []
        }
    }

    struct RelatedArtistsResponse: Codable {
        var artists: [OTSpotifyArtist] = []
        init(artists: [OTSpotifyArtist] = []) { self.artists = artists }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            artists = try c.decodeIfPresent([OTSpotifyArtist].self, forKey: .artists) ?? []
        }
    }

    private static func artistUnion(artistId: String) async throws -> JObj {
        let vars: JObj = ["uri": "spotify:artist:\(artistId)", "locale": ""]
        let response = try await graphqlPost(operationName: "queryArtistOverview",
                                             variables: vars)
        guard let artistData = obj(obj(response, "data"), "artistUnion") else {
            throw SpotifyException(statusCode: 500,
                                   message: "Invalid queryArtistOverview response")
        }
        return artistData
    }

    static func artist(artistId: String) async -> Result<OTSpotifyArtist, Error> {
        do {
            let artistData = try await artistUnion(artistId: artistId)
            return .success(OTSpotifyArtist(
                id: artistId,
                name: str(obj(artistData, "profile"), "name") ?? "",
                images: parseGqlImages(
                    arr(obj(obj(artistData, "visuals"), "avatarImage"), "sources")),
                uri: "spotify:artist:\(artistId)"))
        } catch { return .failure(error) }
    }

    static func artistTopTracks(artistId: String, market: String = "US")
        async -> Result<ArtistTopTracksResponse, Error> {
        do {
            _ = market // Kotlin param unused in GQL vars (same here)
            let artistData = try await artistUnion(artistId: artistId)
            let topTracksItems = arr(
                obj(obj(artistData, "discography"), "topTracks"), "items") ?? []
            let tracks: [OTSpotifyTrack] = topTracksItems.compactMap { elem in
                guard let trackObj = obj(asObj(elem), "track") else { return nil }
                return parseGqlTrack(trackObj)
            }
            return .success(ArtistTopTracksResponse(tracks: tracks))
        } catch { return .failure(error) }
    }

    static func artistRelatedArtists(artistId: String)
        async -> Result<[OTSpotifyArtist], Error> {
        do {
            let artistData = try await artistUnion(artistId: artistId)
            let relatedItems = arr(
                obj(obj(artistData, "relatedContent"), "relatedArtists"), "items") ?? []
            let artists: [OTSpotifyArtist] = relatedItems.compactMap { elem in
                guard let elemObj = asObj(elem),
                      let uri = str(elemObj, "uri"),
                      let name = str(obj(elemObj, "profile"), "name") else { return nil }
                let images = parseGqlImages(
                    arr(obj(obj(elemObj, "visuals"), "avatarImage"), "sources"))
                return OTSpotifyArtist(id: afterLastColon(uri), name: name,
                                       images: images, uri: uri)
            }
            return .success(artists)
        } catch { return .failure(error) }
    }

    static func relatedArtists(artistId: String)
        async -> Result<RelatedArtistsResponse, Error> {
        do {
            return .success(try await authenticatedGet("artists/\(artistId)/related-artists"))
        } catch { return .failure(error) }
    }

    static func isAuthenticated() -> Bool { accessToken != nil }
}
