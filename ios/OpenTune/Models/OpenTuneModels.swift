import Foundation

struct SongItem: Identifiable, Codable, Equatable, Hashable {
    let id: String
    var title: String
    var artist: String
    var album: String?
    var duration: Double
    var durationText: String?
    var thumbnailURL: String?
    var viewCount: String?
    var isExplicit: Bool = false

    var displayDuration: String {
        if let durationText, !durationText.isEmpty { return durationText }
        let total = max(0, Int(duration))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }

    var highResThumbnailURL: URL? {
        guard let raw = thumbnailURL, !raw.isEmpty else {
            return URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")
        }
        let upgraded = raw
            .replacingOccurrences(of: "w120-h120", with: "w544-h544")
            .replacingOccurrences(of: "w60-h60", with: "w544-h544")
            .replacingOccurrences(of: "=s120", with: "=s544")
        return URL(string: upgraded)
    }
}

struct HomeSection: Identifiable {
    let id = UUID()
    let title: String
    let items: [SongItem]
}

struct LyricLine: Identifiable, Equatable {
    let id = UUID()
    let timeMs: Int
    let text: String
}

struct LyricsResult {
    let lines: [LyricLine]
    let plainText: String
    let provider: String
    let isSynced: Bool
}

struct CommentItem: Identifiable {
    let id = UUID()
    let author: String
    let text: String
    let likes: String
    let time: String
}

struct AiChatMessage: Identifiable {
    let id = UUID()
    let isUser: Bool
    let text: String
    let songs: [SongItem]
}

struct UserPlaylist: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var songs: [SongItem]
    var createdAt: Date
}

enum RepeatMode: String, CaseIterable, Codable {
    case off, all, one
}

enum SearchFilterType: String, CaseIterable, Identifiable {
    case song = "Songs"
    case video = "Videos"
    case album = "Albums"
    case artist = "Artists"
    case playlist = "Playlists"

    var id: String { rawValue }
    var apiParam: String {
        switch self {
        case .song: return "song"
        case .video: return "video"
        case .album: return "album"
        case .artist: return "artist"
        case .playlist: return "playlist"
        }
    }
}

enum UiDesignStyle: String, CaseIterable, Identifiable, Codable {
    case `default` = "Default"
    case liquidGlass = "Liquid Glass"
    case hairline = "Hairline"
    case spectral = "Spectral"
    case impeccable = "Impeccable"
    case bitchord = "BitChord"
    case studio = "Studio"

    var id: String { rawValue }
}

enum AppThemeMode: String, CaseIterable, Identifiable, Codable {
    case dark = "Dark"
    case amoled = "AMOLED Black"
    case light = "Light"
    case system = "System"

    var id: String { rawValue }
}

enum LyricsFontStyle: String, CaseIterable, Identifiable, Codable {
    case system = "Sans"
    case rounded = "Rounded"
    case serif = "Serif"
    case mono = "Mono"

    var id: String { rawValue }
}

enum LyricsProviderOption: String, CaseIterable, Identifiable, Codable {
    case auto = "Auto"
    case ytmusic = "YouTube Music"
    case betterlyrics = "BetterLyrics"
    case lrclib = "LRCLIB"
    case netease = "NetEase"
    case kugou = "KuGou"
    case lyricsovh = "Lyrics.ovh"

    var id: String { rawValue }
    var apiParam: String {
        switch self {
        case .auto: return "auto"
        case .ytmusic: return "ytmusic"
        case .betterlyrics: return "betterlyrics"
        case .lrclib: return "lrclib"
        case .netease: return "netease"
        case .kugou: return "kugou"
        case .lyricsovh: return "lyricsovh"
        }
    }
}

enum AudioQualityOption: String, CaseIterable, Identifiable, Codable {
    case auto = "auto"
    case high = "high"
    case low = "low"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: return "Auto (OPUS HQ)"
        case .high: return "High"
        case .low: return "Data Saver"
        }
    }
}

enum EqualizerPreset: String, CaseIterable, Identifiable, Codable {
    case flat = "Flat"
    case bassBoost = "Bass Boost"
    case treble = "Treble Boost"
    case vocal = "Vocal"
    case rock = "Rock"
    case pop = "Pop"
    case electronic = "Electronic"

    var id: String { rawValue }
}

enum PlayerLayoutStyle: String, CaseIterable, Identifiable, Codable {
    case modern = "Modern"
    case classic = "Classic"
    case minimal = "Minimal"

    var id: String { rawValue }
}

enum SliderStyleOption: String, CaseIterable, Identifiable, Codable {
    case `default` = "Default"
    case wavy = "Wavy"
    case slim = "Slim"

    var id: String { rawValue }
}
