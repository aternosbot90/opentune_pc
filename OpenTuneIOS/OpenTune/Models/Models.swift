import Foundation

// Mirrors models/MediaMetadata.kt, models/ItemMetadata.kt and the Innertube item types
// (SongItem / AlbumItem / ArtistItem / PlaylistItem) used across the Android app.

struct ArtistRef: Codable, Hashable, Identifiable {
    var id: String?
    var name: String
}

struct SongItem: Codable, Hashable, Identifiable {
    var id: String                 // videoId
    var title: String
    var artists: [ArtistRef]
    var album: ArtistRef?
    var duration: Int?             // seconds
    var thumbnailURL: URL?
    var explicit: Bool = false
    var isLocal: Bool = false
    var localFilePath: String?

    var artistNames: String { artists.map(\.name).joined(separator: ", ") }
    var durationText: String {
        guard let d = duration else { return "" }
        return d >= 3600
            ? String(format: "%d:%02d:%02d", d / 3600, (d % 3600) / 60, d % 60)
            : String(format: "%d:%02d", d / 60, d % 60)
    }
}

struct AlbumItem: Codable, Hashable, Identifiable {
    var id: String                 // browseId
    var title: String
    var artists: [ArtistRef]
    var year: Int?
    var thumbnailURL: URL?
    var explicit: Bool = false
}

struct ArtistItem: Codable, Hashable, Identifiable {
    var id: String                 // channelId / browseId
    var name: String
    var thumbnailURL: URL?
    var subscriberCountText: String?
}

struct PlaylistItem: Codable, Hashable, Identifiable {
    var id: String                 // playlistId / browseId
    var title: String
    var author: ArtistRef?
    var songCountText: String?
    var thumbnailURL: URL?
    var isEditable: Bool = false
}

enum YTItem: Hashable, Identifiable {
    case song(SongItem), album(AlbumItem), artist(ArtistItem), playlist(PlaylistItem)
    var id: String {
        switch self {
        case .song(let s): return "s-" + s.id
        case .album(let a): return "a-" + a.id
        case .artist(let a): return "ar-" + a.id
        case .playlist(let p): return "p-" + p.id
        }
    }
    var title: String {
        switch self {
        case .song(let s): return s.title
        case .album(let a): return a.title
        case .artist(let a): return a.name
        case .playlist(let p): return p.title
        }
    }
    var thumbnailURL: URL? {
        switch self {
        case .song(let s): return s.thumbnailURL
        case .album(let a): return a.thumbnailURL
        case .artist(let a): return a.thumbnailURL
        case .playlist(let p): return p.thumbnailURL
        }
    }
}

struct HomeSection: Identifiable {
    var id = UUID()
    var title: String
    var items: [YTItem]
    var browseId: String?
    var params: String?
}

struct AlbumPage {
    var album: AlbumItem
    var songs: [SongItem]
    var description: String?
}

struct ArtistPage {
    var artist: ArtistItem
    var sections: [HomeSection]
    var description: String?
}

struct PlaylistPage {
    var playlist: PlaylistItem
    var songs: [SongItem]
    var description: String?
}

enum SearchFilter: String, CaseIterable, Identifiable {
    case all = "All", songs = "Songs", albums = "Albums", artists = "Artists", playlists = "Playlists"
    var id: String { rawValue }
    // Innertube search params (same values the Android :innertube module sends)
    var params: String? {
        switch self {
        case .all: return nil
        case .songs: return "EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D"
        case .albums: return "EgWKAQIYAWoKEAkQChAFEAMQBA%3D%3D"
        case .artists: return "EgWKAQIgAWoKEAkQChAFEAMQBA%3D%3D"
        case .playlists: return "EgeKAQQoAEABagoQAxAEEAoQCRAF"
        }
    }
}

enum LibraryFilter: String, CaseIterable, Identifiable {
    case songs = "Songs", albums = "Albums", artists = "Artists", playlists = "Playlists"
    var id: String { rawValue }
}

enum StatPeriod: String, CaseIterable, Identifiable {
    case week = "1 Week", month = "1 Month", threeMonths = "3 Months", sixMonths = "6 Months", year = "1 Year", allTime = "All Time"
    var id: String { rawValue }
    var days: Int? {
        switch self {
        case .week: return 7
        case .month: return 30
        case .threeMonths: return 90
        case .sixMonths: return 180
        case .year: return 365
        case .allTime: return nil
        }
    }
}
