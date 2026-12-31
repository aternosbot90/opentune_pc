import Foundation
import SwiftData

// Mirrors db/entities/*.kt + db/DatabaseDao.kt + db/MusicDatabase.kt (Room -> SwiftData).
// Entity/field names follow the Android schema (schemas/.../29.json).

@Model final class SongEntity {
    @Attribute(.unique) var id: String
    var title: String
    var duration: Int
    var thumbnailUrl: String?
    var albumId: String?
    var albumName: String?
    var explicit: Bool
    var liked: Bool
    var likedDate: Date?
    var totalPlayTime: Int64
    var inLibrary: Date?
    var dateDownload: Date?
    var isDownloaded: Bool
    var localPath: String?
    init(id: String, title: String, duration: Int = 0, thumbnailUrl: String? = nil,
         albumId: String? = nil, albumName: String? = nil, explicit: Bool = false,
         liked: Bool = false, likedDate: Date? = nil, totalPlayTime: Int64 = 0,
         inLibrary: Date? = nil, dateDownload: Date? = nil, isDownloaded: Bool = false,
         localPath: String? = nil) {
        self.id = id; self.title = title; self.duration = duration
        self.thumbnailUrl = thumbnailUrl; self.albumId = albumId; self.albumName = albumName
        self.explicit = explicit; self.liked = liked; self.likedDate = likedDate
        self.totalPlayTime = totalPlayTime; self.inLibrary = inLibrary
        self.dateDownload = dateDownload; self.isDownloaded = isDownloaded; self.localPath = localPath
    }
    func toSongItem(artists: [ArtistRef] = []) -> SongItem {
        SongItem(id: id, title: title, artists: artists,
                 album: albumId.map { ArtistRef(id: $0, name: albumName ?? "") },
                 duration: duration > 0 ? duration : nil,
                 thumbnailURL: thumbnailUrl.flatMap(URL.init(string:)),
                 explicit: explicit, isLocal: localPath != nil, localFilePath: localPath)
    }
}

@Model final class ArtistEntity {
    @Attribute(.unique) var id: String
    var name: String
    var thumbnailUrl: String?
    var channelId: String?
    var lastUpdateTime: Date
    var bookmarkedAt: Date?
    init(id: String, name: String, thumbnailUrl: String? = nil, channelId: String? = nil,
         lastUpdateTime: Date = .now, bookmarkedAt: Date? = nil) {
        self.id = id; self.name = name; self.thumbnailUrl = thumbnailUrl
        self.channelId = channelId; self.lastUpdateTime = lastUpdateTime; self.bookmarkedAt = bookmarkedAt
    }
}

@Model final class AlbumEntity {
    @Attribute(.unique) var id: String
    var title: String
    var year: Int?
    var thumbnailUrl: String?
    var songCount: Int
    var duration: Int
    var explicit: Bool
    var lastUpdateTime: Date
    var bookmarkedAt: Date?
    init(id: String, title: String, year: Int? = nil, thumbnailUrl: String? = nil,
         songCount: Int = 0, duration: Int = 0, explicit: Bool = false,
         lastUpdateTime: Date = .now, bookmarkedAt: Date? = nil) {
        self.id = id; self.title = title; self.year = year; self.thumbnailUrl = thumbnailUrl
        self.songCount = songCount; self.duration = duration; self.explicit = explicit
        self.lastUpdateTime = lastUpdateTime; self.bookmarkedAt = bookmarkedAt
    }
}

@Model final class PlaylistEntity {
    @Attribute(.unique) var id: String
    var name: String
    var browseId: String?
    var thumbnailUrl: String?
    var isEditable: Bool
    var bookmarkedAt: Date?
    var remoteSongCount: Int?
    var lastUpdateTime: Date?
    var isAutoSync: Bool
    init(id: String = UUID().uuidString, name: String, browseId: String? = nil,
         thumbnailUrl: String? = nil, isEditable: Bool = true, bookmarkedAt: Date? = nil,
         remoteSongCount: Int? = nil, lastUpdateTime: Date? = nil, isAutoSync: Bool = false) {
        self.id = id; self.name = name; self.browseId = browseId; self.thumbnailUrl = thumbnailUrl
        self.isEditable = isEditable; self.bookmarkedAt = bookmarkedAt
        self.remoteSongCount = remoteSongCount; self.lastUpdateTime = lastUpdateTime; self.isAutoSync = isAutoSync
    }
}

@Model final class PlaylistSongMap {
    var playlistId: String
    var songId: String
    var position: Int
    var setVideoId: String?
    init(playlistId: String, songId: String, position: Int, setVideoId: String? = nil) {
        self.playlistId = playlistId; self.songId = songId; self.position = position; self.setVideoId = setVideoId
    }
}

@Model final class SongArtistMap {
    var songId: String; var artistId: String; var position: Int
    init(songId: String, artistId: String, position: Int) {
        self.songId = songId; self.artistId = artistId; self.position = position
    }
}

@Model final class SongAlbumMap {
    var songId: String; var albumId: String; var index: Int
    init(songId: String, albumId: String, index: Int) {
        self.songId = songId; self.albumId = albumId; self.index = index
    }
}

@Model final class AlbumArtistMap {
    var albumId: String; var artistId: String; var order: Int
    init(albumId: String, artistId: String, order: Int) {
        self.albumId = albumId; self.artistId = artistId; self.order = order
    }
}

@Model final class EventEntity {
    var songId: String
    var timestamp: Date
    var playTime: Int64
    init(songId: String, timestamp: Date = .now, playTime: Int64 = 0) {
        self.songId = songId; self.timestamp = timestamp; self.playTime = playTime
    }
}

@Model final class LyricsEntity {
    @Attribute(.unique) var id: String
    var lyrics: String
    init(id: String, lyrics: String) { self.id = id; self.lyrics = lyrics }
}

@Model final class SearchHistoryEntity {
    @Attribute(.unique) var query: String
    var timestamp: Date
    init(query: String, timestamp: Date = .now) { self.query = query; self.timestamp = timestamp }
}

@Model final class TagEntity {
    @Attribute(.unique) var id: String
    var name: String
    var color: Int
    init(id: String = UUID().uuidString, name: String, color: Int = 0) {
        self.id = id; self.name = name; self.color = color
    }
}

@Model final class FormatEntity {
    @Attribute(.unique) var id: String
    var itag: Int
    var mimeType: String
    var codecs: String
    var bitrate: Int
    var sampleRate: Int?
    var contentLength: Int64
    var loudnessDb: Double?
    var playbackUrl: String?
    init(id: String, itag: Int, mimeType: String, codecs: String, bitrate: Int,
         sampleRate: Int? = nil, contentLength: Int64 = 0, loudnessDb: Double? = nil,
         playbackUrl: String? = nil) {
        self.id = id; self.itag = itag; self.mimeType = mimeType; self.codecs = codecs
        self.bitrate = bitrate; self.sampleRate = sampleRate; self.contentLength = contentLength
        self.loudnessDb = loudnessDb; self.playbackUrl = playbackUrl
    }
}

@Model final class RelatedSongMap {
    var songId: String; var relatedSongId: String
    init(songId: String, relatedSongId: String) { self.songId = songId; self.relatedSongId = relatedSongId }
}

enum Database {
    static let schema = Schema([
        SongEntity.self, ArtistEntity.self, AlbumEntity.self, PlaylistEntity.self,
        PlaylistSongMap.self, SongArtistMap.self, SongAlbumMap.self, AlbumArtistMap.self,
        EventEntity.self, LyricsEntity.self, SearchHistoryEntity.self, TagEntity.self,
        FormatEntity.self, RelatedSongMap.self,
    ])
    static func makeContainer() -> ModelContainer {
        do { return try ModelContainer(for: schema) }
        catch { fatalError("SwiftData container failed: \(error)") }
    }
}

/// DAO-equivalent helpers (subset of DatabaseDao.kt used by the UI layer).
@MainActor enum LibraryStore {
    static func upsert(song: SongItem, context: ModelContext, inLibrary: Bool = false) -> SongEntity {
        let id = song.id
        let existing = try? context.fetch(FetchDescriptor<SongEntity>(predicate: #Predicate { $0.id == id })).first
        let entity = existing ?? SongEntity(id: song.id, title: song.title)
        entity.title = song.title
        entity.duration = song.duration ?? entity.duration
        entity.thumbnailUrl = song.thumbnailURL?.absoluteString ?? entity.thumbnailUrl
        entity.albumId = song.album?.id ?? entity.albumId
        entity.albumName = song.album?.name ?? entity.albumName
        entity.explicit = song.explicit
        if inLibrary && entity.inLibrary == nil { entity.inLibrary = .now }
        if existing == nil { context.insert(entity) }
        for (i, artist) in song.artists.enumerated() {
            guard let aid = artist.id else { continue }
            let aExisting = try? context.fetch(FetchDescriptor<ArtistEntity>(predicate: #Predicate { $0.id == aid })).first
            if aExisting == nil { context.insert(ArtistEntity(id: aid, name: artist.name, channelId: aid)) }
            let sid = song.id
            let maps = (try? context.fetch(FetchDescriptor<SongArtistMap>(
                predicate: #Predicate { $0.songId == sid && $0.artistId == aid }))) ?? []
            if maps.isEmpty { context.insert(SongArtistMap(songId: sid, artistId: aid, position: i)) }
        }
        try? context.save()
        return entity
    }

    static func artists(forSong id: String, context: ModelContext) -> [ArtistRef] {
        let maps = ((try? context.fetch(FetchDescriptor<SongArtistMap>(
            predicate: #Predicate { $0.songId == id }))) ?? []).sorted { $0.position < $1.position }
        return maps.compactMap { map in
            let aid = map.artistId
            let artist = try? context.fetch(FetchDescriptor<ArtistEntity>(predicate: #Predicate { $0.id == aid })).first
            return artist.map { ArtistRef(id: $0.id, name: $0.name) }
        }
    }

    static func toggleLike(song: SongItem, context: ModelContext) {
        let e = upsert(song: song, context: context, inLibrary: true)
        e.liked.toggle()
        e.likedDate = e.liked ? .now : nil
        try? context.save()
        if e.liked && Prefs.bool(PrefKey.autoDownloadOnLike, true) {
            Task { @MainActor in await DownloadManager.shared.download(song) }
        }
    }

    static func recordPlay(song: SongItem, playTimeMs: Int64, context: ModelContext) {
        let e = upsert(song: song, context: context)
        e.totalPlayTime += playTimeMs
        context.insert(EventEntity(songId: song.id, playTime: playTimeMs))
        try? context.save()
    }
}
