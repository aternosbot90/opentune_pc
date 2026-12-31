// PlaybackCore.swift — Batch 5A line-by-line port (OpenTune Android -> iOS Swift)
//
// Source Kotlin files ported (android-src/src/main/kotlin/com/arturo254/opentune/playback/):
//   MusicService.kt                 5317 lines -> OTMusicService (every function, see MARKs)
//   PlayerConnection.kt              232 lines -> OTPlayerConnection
//   SleepTimer.kt                     75 lines -> OTSleepTimer
//   MediaLibrarySessionCallback.kt   928 lines -> OTMediaLibrarySessionCallback
//   queues/Queue.kt                   66 lines -> OTPlaybackQueue / OTPlaybackQueueStatus + filterExplicit/filterVideo
//   queues/EmptyQueue.kt              22 lines -> OTEmptyQueue
//   queues/ListQueue.kt               27 lines -> OTListQueue
//   queues/YouTubeQueue.kt            54 lines -> OTYouTubeQueue (+ radio(song:))
//   queues/YouTubeAlbumRadio.kt       56 lines -> OTYouTubeAlbumRadio
//   queues/LocalAlbumRadio.kt         61 lines -> OTLocalAlbumRadio
//   queues/LocalMixQueue.kt           73 lines -> OTLocalMixQueue
// Total: 11 Kotlin files, 6911 lines.
//
// Platform mapping (captioned, not silently dropped):
//  - ExoPlayer/Media3 Player -> AVPlayer via existing PlayerEngine; MediaItem -> OTPlaybackMediaItem
//    wrapping SongItem (+ isMusicVideo extra, ExtraIsMusicVideo).
//  - MediaSessionService/foreground notification -> MPNowPlayingInfoCenter +
//    MPRemoteCommandCenter (PlayerEngine) + background-audio mode. No foreground service,
//    wakelock, stop-on-task-clear, audio offload, or screenshot blocking on iOS.
//  - AudioFocus -> AVAudioSession interruptions/route changes; ducking via volume factor.
//  - PCM-only features (crossfade/EQ/bass/virtualizer/loudness on streamed audio,
//    skip-silence, automix DSP) cannot tap AVPlayer output: settings/state/logic ported,
//    applied through hooks; AVAudioEngine path (AudioEngineExtras) serves local files.
//  - CacheDataSource/OkHttp stream resolution -> PlayerEngine/InnerTube mp4a-only stream
//    selection (never opus/webm: AVPlayer cannot play it) + JossRed fallback.
//  - Android Auto MediaLibraryService -> OTMediaLibrarySessionCallback browse tree logic;
//    CarPlay needs an Apple entitlement, so no system browse UI is registered here.
//  - DataStore -> UserDefaults with the same key strings; Room -> injected hook closures
//    (ConstantsModelsDb.swift owns the SwiftData store); StateFlow -> @Published/CurrentValueSubject.
//  - Discord presence / Together transport / scrobble / lyrics preload: state machine and
//    triggers ported here, transport delegated to AiTogetherSpotify/Integrations via hooks.

import Foundation
import Darwin
import Combine
import AVFoundation
import MediaPlayer
#if canImport(UIKit)
import UIKit
#endif

// MARK: - queues/Queue.kt + extensions/MediaItemExt (ExtraIsMusicVideo, metadata)

/// Media3 MediaItem equivalent: mediaId + metadata (MediaMetadata) + extras.
struct OTPlaybackMediaItem: Identifiable, Hashable {
    var song: SongItem
    var isMusicVideo: Bool = false
    var mediaId: String { song.id }
    var id: String { song.id }
    /// Kotlin: `mediaItem.metadata` (MediaMetadata) — here the SongItem itself.
    var metadata: SongItem { song }
    var explicit: Bool { song.explicit }
}

extension SongItem {
    /// SongItem.toMediaItem(): OMV/UGC musicVideoType marks ExtraIsMusicVideo.
    func otToMediaItem(musicVideoType: String?) -> OTPlaybackMediaItem {
        OTPlaybackMediaItem(song: self,
                    isMusicVideo: musicVideoType == "MUSIC_VIDEO_TYPE_OMV"
                        || musicVideoType == "MUSIC_VIDEO_TYPE_UGC")
    }
}

extension OTPageSongItem {
    func otToMediaItem() -> OTPlaybackMediaItem {
        OTPlaybackMediaItem(song: SongItem(
            id: id, title: title,
            artists: artists.map { ArtistRef(id: $0.id, name: $0.name) },
            album: album.map { ArtistRef(id: $0.id, name: $0.name) },
            duration: duration,
            thumbnailURL: URL(string: thumbnail),
            explicit: explicit),
            isMusicVideo: endpoint?.musicVideoType == "MUSIC_VIDEO_TYPE_OMV"
                || endpoint?.musicVideoType == "MUSIC_VIDEO_TYPE_UGC")
    }
}

/// Queue.Status
struct OTPlaybackQueueStatus {
    var title: String?
    var items: [OTPlaybackMediaItem]
    var mediaItemIndex: Int
    var positionMs: Int64 = 0

    func filterExplicit(enabled: Bool = true) -> OTPlaybackQueueStatus {
        guard enabled else { return self }
        var copy = self; copy.items = items.otFilterExplicit(); return copy
    }
    func filterVideo(enabled: Bool = true) -> OTPlaybackQueueStatus {
        guard enabled else { return self }
        var copy = self; copy.items = items.otFilterVideo(); return copy
    }
}

extension Array where Element == OTPlaybackMediaItem {
    /// List<MediaItem>.filterExplicit()
    func otFilterExplicit(enabled: Bool = true) -> [OTPlaybackMediaItem] {
        enabled ? filter { !$0.explicit } : self
    }
    /// List<MediaItem>.filterVideo()
    func otFilterVideo(enabled: Bool = true) -> [OTPlaybackMediaItem] {
        enabled ? filter { !$0.isMusicVideo } : self
    }
}

/// interface Queue
protocol OTPlaybackQueue: AnyObject {
    var preloadItem: SongItem? { get }
    func getInitialStatus() async throws -> OTPlaybackQueueStatus
    func hasNextPage() -> Bool
    func nextPage() async throws -> [OTPlaybackMediaItem]
}

enum OTPlaybackQueueError: Error { case unsupportedOperation, emptyAlbum, message(String) }

// MARK: - queues/EmptyQueue.kt

final class OTEmptyQueue: OTPlaybackQueue {
    static let shared = OTEmptyQueue()
    var preloadItem: SongItem? { nil }
    func getInitialStatus() async throws -> OTPlaybackQueueStatus {
        OTPlaybackQueueStatus(title: nil, items: [], mediaItemIndex: -1)
    }
    func hasNextPage() -> Bool { false }
    func nextPage() async throws -> [OTPlaybackMediaItem] { [] }
}

// MARK: - queues/ListQueue.kt

final class OTListQueue: OTPlaybackQueue {
    let title: String?
    let items: [OTPlaybackMediaItem]
    let startIndex: Int
    let positionMs: Int64
    init(title: String? = nil, items: [OTPlaybackMediaItem], startIndex: Int = 0, positionMs: Int64 = 0) {
        self.title = title; self.items = items
        self.startIndex = startIndex; self.positionMs = positionMs
    }
    var preloadItem: SongItem? { nil }
    func getInitialStatus() async throws -> OTPlaybackQueueStatus {
        OTPlaybackQueueStatus(title: title, items: items, mediaItemIndex: startIndex, positionMs: positionMs)
    }
    func hasNextPage() -> Bool { false }
    func nextPage() async throws -> [OTPlaybackMediaItem] { throw OTPlaybackQueueError.unsupportedOperation }
}

// MARK: - queues/YouTubeQueue.kt

final class OTYouTubeQueue: OTPlaybackQueue {
    private var endpoint: OTPageWatchEndpoint
    let preloadItem: SongItem?
    private var continuation: String?

    init(endpoint: OTPageWatchEndpoint, preloadItem: SongItem? = nil) {
        self.endpoint = endpoint; self.preloadItem = preloadItem
    }

    func getInitialStatus() async throws -> OTPlaybackQueueStatus {
        let nextResult = try await OTYouTube.next(endpoint: endpoint, continuation: continuation).get()
        endpoint = nextResult.endpoint
        continuation = nextResult.continuation
        return OTPlaybackQueueStatus(title: nextResult.title,
                             items: nextResult.items.map { $0.otToMediaItem() },
                             mediaItemIndex: nextResult.currentIndex ?? 0)
    }

    func hasNextPage() -> Bool { continuation != nil }

    func nextPage() async throws -> [OTPlaybackMediaItem] {
        let nextResult = try await OTYouTube.next(endpoint: endpoint, continuation: continuation).get()
        endpoint = nextResult.endpoint
        continuation = nextResult.continuation
        return nextResult.items.map { $0.otToMediaItem() }
    }

    /// companion object: fun radio(song: MediaMetadata)
    static func radio(song: SongItem) -> OTYouTubeQueue {
        OTYouTubeQueue(endpoint: OTPageWatchEndpoint(videoId: song.id), preloadItem: song)
    }
}

// MARK: - queues/YouTubeAlbumRadio.kt

final class OTYouTubeAlbumRadio: OTPlaybackQueue {
    private var playlistId: String
    private var endpoint: OTPageWatchEndpoint {
        OTPageWatchEndpoint(playlistId: playlistId, params: "wAEB")
    }
    private var albumSongCount = 0
    private var continuation: String?
    private var firstTimeLoaded = false

    init(playlistId: String) { self.playlistId = playlistId }
    var preloadItem: SongItem? { nil }

    func getInitialStatus() async throws -> OTPlaybackQueueStatus {
        let albumSongs = try await OTYouTube.albumSongs(playlistId: playlistId).get()
        albumSongCount = albumSongs.count
        guard let first = albumSongs.first else { throw OTPlaybackQueueError.emptyAlbum }
        return OTPlaybackQueueStatus(title: first.album?.name ?? "",
                             items: albumSongs.map { $0.otToMediaItem() },
                             mediaItemIndex: 0)
    }

    func hasNextPage() -> Bool { !firstTimeLoaded || continuation != nil }

    func nextPage() async throws -> [OTPlaybackMediaItem] {
        let nextResult = try await OTYouTube.next(endpoint: endpoint, continuation: continuation).get()
        continuation = nextResult.continuation
        if !firstTimeLoaded {
            firstTimeLoaded = true
            // Kotlin subList(albumSongCount, size) — clamped instead of crashing.
            return Array(nextResult.items.dropFirst(min(albumSongCount, nextResult.items.count)))
                .map { $0.otToMediaItem() }
        }
        return nextResult.items.map { $0.otToMediaItem() }
    }
}

// MARK: - queues/LocalAlbumRadio.kt

final class OTLocalAlbumRadio: OTPlaybackQueue {
    /// AlbumWithSongs equivalent (db/entities relation).
    struct AlbumWithSongs {
        var albumId: String
        var albumTitle: String
        var songs: [SongItem]
    }
    private let albumWithSongs: AlbumWithSongs
    private let startIndex: Int
    private var playlistId: String?
    private var endpoint: OTPageWatchEndpoint {
        OTPageWatchEndpoint(playlistId: playlistId, params: "wAEB")
    }
    private var continuation: String?
    private var firstTimeLoaded = false

    init(albumWithSongs: AlbumWithSongs, startIndex: Int = 0) {
        self.albumWithSongs = albumWithSongs; self.startIndex = startIndex
    }
    var preloadItem: SongItem? { nil }

    func getInitialStatus() async throws -> OTPlaybackQueueStatus {
        OTPlaybackQueueStatus(title: albumWithSongs.albumTitle,
                      items: albumWithSongs.songs.map { $0.otToMediaItem(musicVideoType: nil) },
                      mediaItemIndex: startIndex)
    }

    func hasNextPage() -> Bool { !firstTimeLoaded || continuation != nil }

    func nextPage() async throws -> [OTPlaybackMediaItem] {
        if !firstTimeLoaded {
            playlistId = try await OTYouTube.album(browseId: albumWithSongs.albumId).get().album.playlistId
            let nextResult = try await OTYouTube.next(endpoint: endpoint, continuation: continuation).get()
            continuation = nextResult.continuation
            firstTimeLoaded = true
            return Array(nextResult.items.dropFirst(min(albumWithSongs.songs.count, nextResult.items.count)))
                .map { $0.otToMediaItem() }
        }
        let nextResult = try await OTYouTube.next(endpoint: endpoint, continuation: continuation).get()
        continuation = nextResult.continuation
        return nextResult.items.map { $0.otToMediaItem() }
    }
}

// MARK: - queues/LocalMixQueue.kt

final class OTLocalMixQueue: OTPlaybackQueue {
    /// MusicDatabase hooks (playlistSongs / relatedSongs) injected by the DB layer.
    struct DatabaseHooks {
        var playlistSongIds: (String) async -> [String] = { _ in [] }
        var relatedSongs: (String) async -> [SongItem] = { _ in [] }
    }
    private let database: DatabaseHooks
    private let playlistId: String
    private let maxMixSize: Int

    init(database: DatabaseHooks, playlistId: String, maxMixSize: Int = 50) {
        self.database = database; self.playlistId = playlistId; self.maxMixSize = maxMixSize
    }
    var preloadItem: SongItem? { nil }

    func getInitialStatus() async throws -> OTPlaybackQueueStatus {
        let playlistSongIds = await database.playlistSongIds(playlistId)
        var related: [SongItem] = []
        for songId in playlistSongIds { related += await database.relatedSongs(songId) }
        var seen = Set<String>()
        let uniqueRelated = related.filter {
            !playlistSongIds.contains($0.id) && seen.insert($0.id).inserted
        }
        let finalMix = Array(uniqueRelated.prefix(maxMixSize))
        if !finalMix.isEmpty {
            return OTPlaybackQueueStatus(title: "Mix from Playlist",
                                 items: finalMix.map { $0.otToMediaItem(musicVideoType: nil) }, mediaItemIndex: 0)
        }
        guard let seedSongId = playlistSongIds.first else {
            return OTPlaybackQueueStatus(title: "Mix from Playlist", items: [], mediaItemIndex: 0)
        }
        let nextResult = try? await OTYouTube.next(
            endpoint: OTPageWatchEndpoint(videoId: seedSongId)).get()
        let fromNext = (nextResult?.items ?? [])
            .map { $0.otToMediaItem() }
            .filter { !playlistSongIds.contains($0.mediaId) }
        var fromRelated: [OTPlaybackMediaItem] = []
        if let relatedEndpoint = nextResult?.relatedEndpoint,
           let relatedPage = try? await OTYouTube.related(endpoint: relatedEndpoint).get() {
            fromRelated = relatedPage.songs
                .map { $0.otToMediaItem() }
                .filter { !playlistSongIds.contains($0.mediaId) }
        }
        var seenIds = Set<String>()
        let onlineMix = Array((fromNext + fromRelated)
            .filter { seenIds.insert($0.mediaId).inserted }
            .prefix(maxMixSize))
        return OTPlaybackQueueStatus(title: "Mix from Playlist", items: onlineMix, mediaItemIndex: 0)
    }

    func hasNextPage() -> Bool { false }
    func nextPage() async throws -> [OTPlaybackMediaItem] { [] }
}

// MARK: - SleepTimer.kt

/// Player.Listener equivalent callbacks the service forwards into the timer.
@MainActor
final class OTSleepTimer: ObservableObject {
    /// Kotlin: var triggerTime by mutableStateOf(-1L)
    @Published private(set) var triggerTimeMs: Int64 = -1
    @Published private(set) var pauseWhenSongEnd = false
    var isActive: Bool { triggerTimeMs != -1 || pauseWhenSongEnd }

    private var sleepTimerTask: Task<Void, Never>?
    /// player.pause()
    var onPause: () -> Void = {}

    /// fun start(minute: Int) — minute == -1 means pause at end of current song.
    func start(minute: Int) {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        if minute == -1 {
            pauseWhenSongEnd = true
        } else {
            triggerTimeMs = Int64(Date().timeIntervalSince1970 * 1000) + Int64(minute) * 60_000
            sleepTimerTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(minute) * 60 * 1_000_000_000)
                guard !Task.isCancelled, let self else { return }
                self.onPause()
                self.triggerTimeMs = -1
            }
        }
    }

    func clear() {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        pauseWhenSongEnd = false
        triggerTimeMs = -1
    }

    /// onMediaItemTransition
    func onMediaItemTransition() {
        if pauseWhenSongEnd {
            pauseWhenSongEnd = false
            onPause()
        }
    }

    /// onPlaybackStateChanged: STATE_ENDED && pauseWhenSongEnd
    func onPlaybackStateChanged(_ state: OTPlaybackState) {
        if state == .ended && pauseWhenSongEnd {
            pauseWhenSongEnd = false
            onPause()
        }
    }
}

// MARK: - Media3 Player constants (Player.STATE_*, REPEAT_MODE_*)

enum OTPlaybackState: Int {
    case idle = 1        // STATE_IDLE
    case buffering = 2   // STATE_BUFFERING
    case ready = 3       // STATE_READY
    case ended = 4       // STATE_ENDED
}

enum OTPlaybackRepeatMode: Int {
    case off = 0         // REPEAT_MODE_OFF
    case one = 1         // REPEAT_MODE_ONE
    case all = 2         // REPEAT_MODE_ALL
    /// Player.toggleRepeatMode() cycle: OFF -> ALL -> ONE -> OFF
    func toggled() -> OTPlaybackRepeatMode {
        switch self { case .off: return .all; case .all: return .one; case .one: return .off }
    }
}

struct OTPlaybackParameters: Equatable {
    var speed: Float = 1.0
    var pitch: Float = 1.0
}

struct OTPlaybackError: Error, Equatable {
    var errorCode: Int
    var message: String
    var httpStatusCode: Int?
}

// MARK: - MusicService.kt

/// Hooks into layers ported in other batches (DB, Discord, scrobble, Together
/// transport, lyrics preload, stream resolution). Defaults are no-ops so the
/// service state machine is complete and compile-safe standalone.
struct OTMusicServiceHooks {
    var insertSong: (SongItem) async -> Void = { _ in }
    var song: (String) async -> SongItem? = { _ in nil }
    var isLiked: (String) async -> Bool = { _ in false }
    var toggleLike: (SongItem) async -> Void = { _ in }
    var toggleLibrary: (SongItem) async -> Void = { _ in }
    var incrementPlayCount: (String) async -> Void = { _ in }
    var incrementTotalPlayTime: (String, Int64) async -> Void = { _, _ in }
    var recordEvent: (SongItem, Int64) async -> Void = { _, _ in }
    var relatedSongs: (String) async -> [SongItem] = { _ in [] }
    var scrobbleNowPlaying: (SongItem) -> Void = { _ in }
    var scrobble: (SongItem, Int64) -> Void = { _, _ in }
    var updateDiscordPresence: (SongItem?, Bool, TimeInterval, TimeInterval) -> Void = { _, _, _, _ in }
    var preloadLyrics: ([SongItem], Int) -> Void = { _, _ in }
    var resolveStreamURL: (SongItem) async throws -> URL = { _ in
        throw OTPlaybackError(errorCode: OTMusicService.errorCodeNoStream,
                              message: "No stream resolver installed")
    }
    var showToast: (String) -> Void = { _ in }
    var promptLoginRecovery: (String, String) -> Void = { _, _ in }
    var reportException: (Error) -> Void = { _ in }
}

@MainActor
final class OTMusicService: ObservableObject {
    // companion object constants
    static let root = "root"
    static let song = "song"
    static let artist = "artist"
    static let album = "album"
    static let playlist = "playlist"
    static let togetherGuestReconnectWindowMs: Int64 = 30_000
    /// How long an online host keeps trying to reach the relay; the relay holds the room for 2 minutes.
    static let togetherHostReconnectWindowMs: Int64 = 110_000
    static let channelId = "music_channel_01"
    static let notificationId = 888
    static let errorCodeNoStream = 1000001
    static let chunkLength: Int64 = 512 * 1024
    static let persistentQueueFile = "persistent_queue.data"
    static let persistentAutomixFile = "persistent_automix.data"
    static let persistentPlayerStateFile = "persistent_player_state.data"
    static let maxConsecutiveErr = 5
    static let minPresenceUpdateIntervalMs: Int64 = 20_000

    /// shouldStopServiceOnTaskRemoved — caption: iOS cannot stop on task clear;
    /// kept for parity/testing of the decision logic.
    static func shouldStopServiceOnTaskRemoved(
        stopMusicOnTaskClearEnabled: Bool,
        isHostSessionActive: Bool,
        isPlaybackInactive: Bool
    ) -> Bool {
        (isHostSessionActive && isPlaybackInactive) || stopMusicOnTaskClearEnabled
    }

    // -- player / queue state (ExoPlayer + currentQueue) --
    let engine: PlayerEngine
    var hooks = OTMusicServiceHooks()
    private(set) var currentQueue: OTPlaybackQueue = OTEmptyQueue.shared
    @Published var queueTitle: String?
    @Published private(set) var items: [OTPlaybackMediaItem] = []
    @Published private(set) var currentMediaItemIndex: Int = -1
    @Published private(set) var playbackState: OTPlaybackState = .idle
    @Published private(set) var playWhenReady = false
    @Published private(set) var playbackParameters = OTPlaybackParameters()
    @Published private(set) var shuffleModeEnabled = false
    @Published private(set) var repeatMode: OTPlaybackRepeatMode = .off
    @Published private(set) var playerError: OTPlaybackError?
    /// currentMediaMetadata StateFlow
    @Published private(set) var currentMediaMetadata: SongItem?
    @Published private(set) var queueRestoreCompleted = false
    @Published private(set) var waitingForNetworkConnection = false
    private var isNetworkConnected = false
    let sleepTimer = OTSleepTimer()

    var isPlaying: Bool { playWhenReady && playbackState != .ended && engine.isPlaying }
    var currentMediaItem: OTPlaybackMediaItem? {
        items.indices.contains(currentMediaItemIndex) ? items[currentMediaItemIndex] : nil
    }
    var mediaItemCount: Int { items.count }
    var nextMediaItemIndex: Int {
        if shuffleModeEnabled { return shuffledOrder.firstIndex(of: currentMediaItemIndex)
            .flatMap { $0 + 1 < shuffledOrder.count ? shuffledOrder[$0 + 1] : nil } ?? -1 }
        return currentMediaItemIndex + 1 < items.count ? currentMediaItemIndex + 1
            : (repeatMode == .all && !items.isEmpty ? 0 : -1)
    }
    private var shuffledOrder: [Int] = []

    // -- audio focus / mute / bluetooth (AVAudioSession equivalents) --
    private var lastAudioFocusState = 0 // AUDIOFOCUS_NONE
    private var wasPlayingBeforeAudioFocusLoss = false
    private var pauseOnDeviceMuteEnabled = false
    private var wasAutoPausedByDeviceMute = false
    private(set) var hasAudioFocus = false
    private var autoStartOnBluetoothEnabled = false
    private var bluetoothReceiverRegistered = false
    private var wakelockEnabled = false // caption: no wakelock API on iOS
    private var hasBoundClients = false
    private var idleStopTask: Task<Void, Never>?
    private var hasCalledStartForeground = false
    private var suppressAutoPlayback = false

    // -- stream recovery (playbackUrlCache / streamRecoveryState) --
    private var playbackUrlCache: [String: (url: String, atMs: Int64)] = [:]
    private var streamRecoveryState: [String: (count: Int, atMs: Int64)] = [:]
    private var pendingStreamRefreshValidationMediaId: String?
    private var refreshValidatedPlayingMediaId: String?
    private var consecutivePlaybackErr = 0
    private var lastLoginRecoveryPrompt: (mediaId: String, atMs: Int64)?

    // -- volume factors (normalize * user * focus * fade) --
    @Published private(set) var normalizeFactor: Float = 1
    @Published var playerVolume: Float = 1
    private var audioFocusVolumeFactor: Float = 1
    private var playbackFadeFactor: Float = 1
    @Published private(set) var crossfadeDurationMs: Int = 0
    private var audioNormalizationEnabled = true
    let maxSafeGainFactor: Float = 1.414 // +3 dB

    // -- EQ / audio effects --
    @Published private(set) var eqCapabilities: EqCapabilities?
    private var isAudioEffectSessionOpened = false
    private var openedAudioSessionId: Int?
    private var audioEffectsSessionId: Int?
    /// applyEqSettingsToEffects hook (AVAudioEngine graph for local files).
    var onApplyEqSettings: (EqSettings) -> Void = { _ in }
    /// PlayerEngine has no volume API yet; hook applies AVPlayer.volume.
    var onVolumeChanged: (Float) -> Void = { _ in }

    // -- presence / scrobble --
    private var lastPresenceToken: String?
    private var lastPresenceUpdateTime: Int64 = 0
    private var lastDiscordUpdateTime: Int64 = 0
    private var playStartElapsedMs: Int64 = 0
    private var accumulatedPlayMs: Int64 = 0
    private var scrobbledCurrent = false

    // -- automix / infinite queue --
    @Published private(set) var automixItems: [OTPlaybackMediaItem] = []
    @Published private(set) var automixLoading = false
    @Published private(set) var automixError: String?
    private var automixTask: Task<Void, Never>?
    private var automixSeedMediaId: String?
    private(set) var autoAddedMediaIds: Set<String> = []

    // -- together --
    @Published private(set) var togetherSessionState: OTAppTogetherSessionState = .idle
    private var togetherApplyingRemote = false
    private var togetherSuppressEchoUntilElapsedMs: Int64 = 0
    private var togetherLastAppliedRoomStateSentAtElapsedMs: Int64 = 0
    private var togetherLastRemoteAppliedPlayWhenReady: Bool?
    private var togetherLastRemoteAppliedIndex = -1
    private var togetherLastSentControlAtElapsedMs: Int64 = 0
    private var togetherLastSentControlAction: OTAppControlAction?
    private var togetherLastAppliedQueueHash: String?
    private var togetherIsOnlineSession = false
    private var togetherSelfParticipantId: String?
    private let togetherHostId = "host"
    private var lastTogetherNoticeAtElapsedMs: Int64 = 0
    private var lastTogetherNoticeKey: String?
    private var togetherSeekLeadMs: Int64 = 0
    private var togetherLastCorrectionAtElapsedMs: Int64 = 0
    private var togetherAwaitingSeekResidual = false
    private var togetherGuestLostAtElapsedMs: Int64 = 0
    private var togetherGuestReconnectTask: Task<Void, Never>?
    private var togetherHeartbeatTask: Task<Void, Never>?
    /// Transport hooks into AiTogetherSpotify (server/client/online host).
    var togetherTransport = OTTogetherTransportHooks()

    private struct TogetherPendingGuestControl {
        var desiredIsPlaying: Bool?
        var desiredIndex: Int?
        var desiredTrackId: String?
        var requestedAtElapsedMs: Int64
        var expiresAtElapsedMs: Int64
    }
    private var togetherPendingGuestControl: TogetherPendingGuestControl?

    private var cancellables: Set<AnyCancellable> = []
    private var persistentSaveTask: Task<Void, Never>?
    private var widgetTickerTask: Task<Void, Never>?
    private let defaults = UserDefaults.standard

    init(engine: PlayerEngine) {
        self.engine = engine
        sleepTimer.onPause = { [weak self] in self?.pause() }
    }

    private var nowMs: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
    private var elapsedMs: Int64 { Int64(ProcessInfo.processInfo.systemUptime * 1000) }

    private func isAppInForeground() -> Bool {
        #if canImport(UIKit)
        return UIApplication.shared.applicationState == .active
        #else
        return true
        #endif
    }

    private func promptLoginRecovery(mediaId: String, targetUrl: String) {
        let now = nowMs
        if let last = lastLoginRecoveryPrompt, last.mediaId == mediaId, now - last.atMs < 60_000 { return }
        lastLoginRecoveryPrompt = (mediaId, now)
        // Kotlin builds OpenTune://login?url=… deep link; iOS routes via hook.
        hooks.promptLoginRecovery(mediaId, targetUrl)
    }

    private func showTogetherNotice(message: String, key: String? = nil) {
        let now = elapsedMs
        let normalizedKey = key ?? message
        if normalizedKey == lastTogetherNoticeKey, now - lastTogetherNoticeAtElapsedMs < 3_000 { return }
        lastTogetherNoticeKey = normalizedKey
        lastTogetherNoticeAtElapsedMs = now
        hooks.showToast(message)
    }

    /// TogetherClientIdKey: existing id or generated UUID, persisted.
    func togetherClientId() -> String {
        let existing = (defaults.string(forKey: "together_client_id") ?? "")
            .trimmingCharacters(in: .whitespaces)
        if !existing.isEmpty { return existing }
        let generated = UUID().uuidString
        defaults.set(generated, forKey: "together_client_id")
        return generated
    }

    // MARK: foreground/idle lifecycle (ensureStartedAsForeground … scheduleStopIfIdle)

    private func ensureStartedAsForeground() {
        // Caption: no foreground service on iOS; background-audio mode + Now Playing.
        hasCalledStartForeground = true
        updateNotification()
    }
    private func promoteToStartedService() { ensureStartedAsForeground() }
    private func cancelIdleStop() { idleStopTask?.cancel(); idleStopTask = nil }
    private func stopForegroundAndSelf() {
        cancelIdleStop()
        hasCalledStartForeground = false
    }
    private func scheduleStopIfIdle() {
        cancelIdleStop()
        let keepAlive = playWhenReady || playbackState == .buffering
        let togetherIdle: Bool = { if case .idle = togetherSessionState { return true }; return false }()
        guard !keepAlive, togetherIdle, !hasBoundClients else { return }
        idleStopTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 30 * 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            if !self.playWhenReady { self.stopForegroundAndSelf() }
        }
    }

    // MARK: onCreate (load control, session, prefs, collectors, persistent restore)

    /// Kotlin onCreate(): builds ExoPlayer with DefaultLoadControl buffers,
    /// media session, restores repeat/volume/offload prefs, starts collectors
    /// (lyrics preload, skip-silence, crossfade, discord, normalization, cache
    /// size, scrobble prefs), restores persistent queue/automix, periodic save.
    func onCreate() {
        setupAudioFocusRequest()
        registerBluetoothReceiver()
        repeatMode = OTPlaybackRepeatMode(rawValue: defaults.integer(forKey: "repeatMode")) ?? .off
        playerVolume = min(max(defaults.object(forKey: "playerVolume") as? Float ?? 1, 0), 1)
        // AudioOffload pref: caption — no offload toggle for AVPlayer.
        crossfadeDurationMs = defaults.integer(forKey: "audioCrossfadeDuration") * 1000
        let automix = defaults.bool(forKey: "audioAutomix")
        if automix && crossfadeDurationMs == 0 { crossfadeDurationMs = 5000 }
        pauseOnDeviceMuteEnabled = defaults.bool(forKey: "pauseOnDeviceMute")
        autoStartOnBluetoothEnabled = defaults.bool(forKey: "autoStartOnBluetooth")
        wakelockEnabled = defaults.bool(forKey: "wakelock")
        applyVolumeFactors()
        observeEngine()
        observeAudioSession()
        Task { await restorePersistentQueue() }
        startPersistentSaveLoop()
    }

    private func observeEngine() {
        engine.$isPlaying
            .sink { [weak self] playing in
                guard let self else { return }
                if playing {
                    self.playbackState = .ready
                    self.consecutivePlaybackErr = 0
                    self.clearStreamRefreshGuards(activeMediaId: self.currentMediaItem?.mediaId)
                }
                self.onEvents()
            }
            .store(in: &cancellables)
        engine.$isBuffering
            .sink { [weak self] buffering in
                guard let self else { return }
                if buffering { self.playbackState = .buffering }
                else if self.playWhenReady { self.playbackState = .ready }
                self.onPlaybackStateChanged(self.playbackState)
            }
            .store(in: &cancellables)
        engine.$errorMessage
            .compactMap { $0 }
            .sink { [weak self] message in
                self?.onPlayerError(OTPlaybackError(errorCode: 0, message: message))
            }
            .store(in: &cancellables)
        engine.$currentIndex
            .sink { [weak self] index in
                guard let self, index >= 0, index != self.currentMediaItemIndex else { return }
                self.currentMediaItemIndex = index
                self.onMediaItemTransition(reason: .auto)
            }
            .store(in: &cancellables)
    }

    private func observeAudioSession() {
        let center = NotificationCenter.default
        center.publisher(for: AVAudioSession.interruptionNotification)
            .sink { [weak self] note in self?.handleAudioInterruption(note) }
            .store(in: &cancellables)
        center.publisher(for: AVAudioSession.routeChangeNotification)
            .sink { [weak self] note in self?.handleRouteChange(note) }
            .store(in: &cancellables)
    }

    /// Periodic persistent-state save: every 10s playing / 30s paused,
    /// only when PersistentQueueKey (default true) is on.
    private func startPersistentSaveLoop() {
        persistentSaveTask?.cancel()
        persistentSaveTask = Task { [weak self] in
            while !Task.isCancelled {
                let interval: UInt64 = (self?.engine.isPlaying ?? false) ? 10 : 30
                try? await Task.sleep(nanoseconds: interval * 1_000_000_000)
                guard let self, !Task.isCancelled else { return }
                if self.defaults.object(forKey: "persistentQueue") as? Bool ?? true {
                    self.savePersistentState()
                }
            }
        }
    }

    private func ensureScopesActive() {
        if persistentSaveTask == nil || persistentSaveTask?.isCancelled == true {
            startPersistentSaveLoop()
        }
    }

    // MARK: persistent queue restore (windowed: index-20 … index+50)

    private func restorePersistentQueue() async {
        defer { queueRestoreCompleted = true }
        guard defaults.object(forKey: "persistentQueue") as? Bool ?? true,
              let persisted = readPersistentQueue() else { return }
        let hideExplicit = defaults.bool(forKey: "hideExplicit")
        let hideVideo = defaults.bool(forKey: "hideVideo")
        var status = persisted
        status = status.filterExplicit(enabled: hideExplicit).filterVideo(enabled: hideVideo)
        guard !status.items.isEmpty else { return }
        let fullIndex = min(max(status.mediaItemIndex, 0), status.items.count - 1)
        let windowStart = max(fullIndex - 20, 0)
        let windowEnd = min(fullIndex + 50, status.items.count)
        let initialChunk = Array(status.items[windowStart..<windowEnd])
        let relativeIndex = min(max(fullIndex - windowStart, 0), initialChunk.count - 1)
        items = initialChunk
        currentMediaItemIndex = relativeIndex
        queueTitle = status.title
        currentMediaMetadata = currentMediaItem?.song
        playbackState = .ready
        playWhenReady = false // restored paused, like Android
        suppressAutoPlayback = true
        // Remaining head/tail chunks are re-attached around the window.
        let head = Array(status.items[..<windowStart])
        let tail = Array(status.items[windowEnd...])
        items = head + initialChunk + tail
        currentMediaItemIndex = fullIndex
        rebuildShuffleOrder(currentFirst: true)
        updateNotification()
    }

    // MARK: presence (ensurePresenceManager / canUpdatePresence)

    private func ensurePresenceManager() {
        let key = defaults.string(forKey: "discordToken") ?? ""
        guard !key.isEmpty else { lastPresenceToken = nil; return }
        if key != lastPresenceToken { lastPresenceToken = key }
    }

    private func canUpdatePresence() -> Bool {
        let now = nowMs
        guard now - lastPresenceUpdateTime >= Self.minPresenceUpdateIntervalMs else { return false }
        lastPresenceUpdateTime = now
        return true
    }

    func updatePresence(force: Bool = false) {
        ensurePresenceManager()
        guard lastPresenceToken != nil, force || canUpdatePresence() else { return }
        lastDiscordUpdateTime = nowMs
        hooks.updateDiscordPresence(currentMediaMetadata, engine.isPlaying,
                                    engine.currentTime, engine.duration)
    }

    // MARK: audio focus (setupAudioFocusRequest … handleDeviceMuteStateChanged)

    private func setupAudioFocusRequest() {
        // AVAudioSession category is configured by PlayerEngine (.playback).
        hasAudioFocus = true
    }

    /// handleAudioFocusChange: LOSS pause, LOSS_TRANSIENT pause+resume,
    /// LOSS_TRANSIENT_CAN_DUCK duck to 0.2, GAIN restore.
    func handleAudioFocusChange(_ focusChange: Int) {
        lastAudioFocusState = focusChange
        switch focusChange {
        case -1: // AUDIOFOCUS_LOSS
            hasAudioFocus = false
            wasPlayingBeforeAudioFocusLoss = false
            if engine.isPlaying { pause() }
        case -2: // AUDIOFOCUS_LOSS_TRANSIENT
            hasAudioFocus = false
            wasPlayingBeforeAudioFocusLoss = engine.isPlaying
            if engine.isPlaying { engine.pause() }
        case -3: // AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK
            audioFocusVolumeFactor = 0.2
            applyVolumeFactors()
        case 1: // AUDIOFOCUS_GAIN
            hasAudioFocus = true
            audioFocusVolumeFactor = 1
            applyVolumeFactors()
            if wasPlayingBeforeAudioFocusLoss {
                wasPlayingBeforeAudioFocusLoss = false
                play()
            }
        default: break
        }
    }

    private func handleAudioInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began: handleAudioFocusChange(-2)
        case .ended:
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            if AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume) {
                handleAudioFocusChange(1)
            } else {
                wasPlayingBeforeAudioFocusLoss = false
            }
        @unknown default: break
        }
    }

    private func handleRouteChange(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        if reason == .oldDeviceUnavailable, engine.isPlaying {
            // Headphones unplugged: pause like Android becoming-noisy.
            pause()
        }
        if reason == .newDeviceAvailable { handleBluetoothAutoStart() }
        handleDeviceMuteStateChanged()
    }

    @discardableResult
    private func requestAudioFocus() -> Bool {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            hasAudioFocus = true
        } catch { hasAudioFocus = false }
        return hasAudioFocus
    }

    private func abandonAudioFocus() {
        hasAudioFocus = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func hasAudioFocusForPlayback() -> Bool { hasAudioFocus }

    private func isDeviceMutedNow() -> Bool {
        // Caption: iOS exposes no system mute state; output volume 0 is the proxy.
        AVAudioSession.sharedInstance().outputVolume == 0
    }

    private func isTogetherGuestSession() -> Bool {
        if case .joined(let role, _, _, _) = togetherSessionState { return role == .guest }
        return false
    }

    private func handleDeviceMuteStateChanged() {
        guard pauseOnDeviceMuteEnabled else { return }
        if isDeviceMutedNow() {
            if engine.isPlaying {
                wasAutoPausedByDeviceMute = true
                engine.pause()
            }
        } else if wasAutoPausedByDeviceMute {
            wasAutoPausedByDeviceMute = false
            if playWhenReady { engine.play() }
        }
    }

    // MARK: bluetooth auto-start (bluetoothReceiver / register / unregister)

    private func handleBluetoothAutoStart() {
        guard autoStartOnBluetoothEnabled, !engine.isPlaying, currentMediaItem != nil else { return }
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        let bluetooth = outputs.contains {
            $0.portType == .bluetoothA2DP || $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE
        }
        if bluetooth { play() }
    }

    private func registerBluetoothReceiver() { bluetoothReceiverRegistered = true }
    private func unregisterBluetoothReceiver() { bluetoothReceiverRegistered = false }

    // MARK: error policy (waitOnNetworkError / skipOnError / stopOnError)

    private func waitOnNetworkError() {
        waitingForNetworkConnection = true
        playbackState = .buffering
        // NetworkConnectivityObserver equivalent: retry when connectivity returns.
        Task { [weak self] in
            while let self, self.waitingForNetworkConnection {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if self.isNetworkConnected {
                    self.waitingForNetworkConnection = false
                    self.retryCurrentFromFreshStream()
                }
            }
        }
    }

    func setNetworkConnected(_ connected: Bool) {
        isNetworkConnected = connected
        if connected { waitingForNetworkConnection = false }
    }

    private func skipOnError() {
        let next = nextMediaItemIndex
        if next >= 0, next != currentMediaItemIndex {
            seekTo(index: next, positionMs: 0)
            play()
        } else {
            stopOnError()
        }
    }

    private func stopOnError() {
        playWhenReady = false
        playbackState = .idle
        engine.pause()
        scheduleStopIfIdle()
    }

    // MARK: notification (updateNotification / refreshPlaybackNotification)

    private func updateNotification() {
        // Now Playing info + remote commands live in PlayerEngine; custom
        // layout actions (like/radio/library) map to MPRemoteCommandCenter
        // like/dislike commands registered there. Widget state refreshed here.
        updatePlayerWidgets()
    }

    func refreshPlaybackNotification() { updateNotification() }

    /// createTransientSongFromMedia: Song entity from MediaMetadata for
    /// presence/DB when the song is not in the library yet.
    func createTransientSongFromMedia(_ media: SongItem) -> SongItem { media }

    // MARK: playQueue / shuffle / radio (playQueue, applyCurrentFirstShuffleOrder, startRadioSeamlessly)

    /// playQueue(queue, playWhenReady = true): guest sessions forward the
    /// target track to the host; otherwise load initial status (windowed
    /// index-20…index+50, permanent-shuffle aware), then fetch next pages.
    func playQueue(_ queue: OTPlaybackQueue, playWhenReady: Bool = true) {
        ensureScopesActive()
        cancelIdleStop()
        if isTogetherGuestSession() {
            Task {
                guard let status = try? await queue.getInitialStatus(),
                      status.items.indices.contains(status.mediaItemIndex) else { return }
                let target = status.items[status.mediaItemIndex]
                requestTogetherAddTrack(track: target.song, mode: .playNext)
            }
            return
        }
        currentQueue = queue
        Task { [weak self] in
            guard let self else { return }
            do {
                var status = try await queue.getInitialStatus()
                let hideExplicit = self.defaults.bool(forKey: "hideExplicit")
                let hideVideo = self.defaults.bool(forKey: "hideVideo")
                status = status.filterExplicit(enabled: hideExplicit)
                    .filterVideo(enabled: hideVideo)
                guard !status.items.isEmpty else { return }
                let permanentShuffle = self.defaults.bool(forKey: "permanentShuffle")
                self.queueTitle = status.title
                self.autoAddedMediaIds.removeAll()
                if permanentShuffle {
                    self.shuffleModeEnabled = true
                }
                self.items = status.items
                self.currentMediaItemIndex = min(max(status.mediaItemIndex, 0), status.items.count - 1)
                self.rebuildShuffleOrder(currentFirst: true)
                self.currentMediaMetadata = self.currentMediaItem?.song
                self.playbackState = .buffering
                self.playWhenReady = playWhenReady
                self.suppressAutoPlayback = false
                self.ensureStartedAsForeground()
                await self.loadCurrentInEngine(autoplay: playWhenReady,
                                               positionMs: status.positionMs)
                self.onMediaItemTransition(reason: .playlistChanged)
                await self.loadNextQueuePageIfNeeded()
            } catch {
                self.hooks.reportException(error)
                self.onPlayerError(OTPlaybackError(errorCode: 0, message: "\(error)"))
            }
        }
    }

    private func loadNextQueuePageIfNeeded() async {
        // Android preloads the next page when nearing the end of the queue.
        guard currentQueue.hasNextPage(),
              currentMediaItemIndex >= items.count - 5 else { return }
        if let page = try? await currentQueue.nextPage(), !page.isEmpty {
            let existing = Set(items.map(\.mediaId))
            items += page.filter { !existing.contains($0.mediaId) }
            rebuildShuffleOrder(currentFirst: false)
            onTimelineChanged()
        }
    }

    private func rebuildShuffleOrder(currentFirst: Bool) {
        shuffledOrder = Array(items.indices)
        guard shuffleModeEnabled, items.count > 1 else { return }
        shuffledOrder.shuffle()
        if currentFirst, items.indices.contains(currentMediaItemIndex),
           let pos = shuffledOrder.firstIndex(of: currentMediaItemIndex) {
            shuffledOrder.swapAt(0, pos)
        }
    }

    /// applyCurrentFirstShuffleOrder: current item first, rest shuffled.
    private func applyCurrentFirstShuffleOrder() {
        let count = items.count
        guard count > 1 else { return }
        let current = min(max(currentMediaItemIndex, 0), count - 1)
        shuffledOrder = Array(0..<count).shuffled()
        if let pos = shuffledOrder.firstIndex(of: current) {
            shuffledOrder.swapAt(0, pos)
        }
    }

    func setShuffleModeEnabled(_ enabled: Bool) {
        shuffleModeEnabled = enabled
        if enabled { applyCurrentFirstShuffleOrder() }
        onShuffleModeEnabledChanged(enabled)
    }

    func setRepeatMode(_ mode: OTPlaybackRepeatMode) {
        repeatMode = mode
        defaults.set(mode.rawValue, forKey: "repeatMode")
        onRepeatModeChanged(mode)
    }

    func toggleRepeatMode() { setRepeatMode(repeatMode.toggled()) }

    /// startRadioSeamlessly: append radio items after current without
    /// interrupting playback; guest forwards a control request instead.
    func startRadioSeamlessly() {
        if isTogetherGuestSession() {
            requestTogetherControl(.play) // start-radio has no wire action; host starts radio
            return
        }
        guard let current = currentMediaMetadata else { return }
        let radioQueue = OTYouTubeQueue.radio(song: current)
        Task { [weak self] in
            guard let self,
                  let status = try? await radioQueue.getInitialStatus() else { return }
            let existing = Set(self.items.map(\.mediaId))
            let radioItems = status.items.filter {
                $0.mediaId != current.id && !existing.contains($0.mediaId)
            }
            guard !radioItems.isEmpty else { return }
            self.currentQueue = radioQueue
            self.items += radioItems
            self.autoAddedMediaIds.formUnion(radioItems.map(\.mediaId))
            self.rebuildShuffleOrder(currentFirst: false)
            self.onTimelineChanged()
        }
    }

    // MARK: automix (getAutomixAlbum/getAutomix/add/playNext/clear/refresh)

    func getAutomixAlbum(albumId: String) {
        Task { [weak self] in
            guard let self,
                  let page = try? await OTYouTube.album(browseId: albumId).get() else { return }
            self.automixItems = page.songs.map { $0.otToMediaItem() }
        }
    }

    func getAutomix(playlistId: String) {
        automixLoading = true
        automixError = nil
        let seedAtRequest = currentMediaItem?.mediaId
        automixTask?.cancel()
        automixTask = Task { [weak self] in
            guard let self else { return }
            defer { self.automixLoading = false }
            do {
                let songs = try await OTYouTube.playlist(playlistId: playlistId).get().songs
                guard self.currentMediaItem?.mediaId == seedAtRequest else { return }
                self.automixItems = songs.map { $0.otToMediaItem() }
            } catch {
                self.automixError = "\(error)"
            }
        }
    }

    func addToQueueAutomix(items newItems: [OTPlaybackMediaItem]) { addToQueue(newItems) }
    func playNextAutomix(items newItems: [OTPlaybackMediaItem]) { playNext(newItems) }

    func clearAutomix() {
        automixTask?.cancel()
        automixItems = []
        automixLoading = false
        automixError = nil
        automixSeedMediaId = nil
    }

    /// refreshAutomixForCurrentMedia: next + related pool, deduped against
    /// queue, explicit/video filtered, capped like Android (25 + 25).
    private func refreshAutomixForCurrentMedia(force: Bool) {
        guard let currentMeta = currentMediaMetadata else { return }
        let seedMediaId = currentMeta.id.trimmingCharacters(in: .whitespaces)
        guard !seedMediaId.isEmpty, force || seedMediaId != automixSeedMediaId else { return }
        automixSeedMediaId = seedMediaId
        automixLoading = true
        automixTask?.cancel()
        automixTask = Task { [weak self] in
            guard let self else { return }
            defer { self.automixLoading = false }
            let hideExplicit = self.defaults.bool(forKey: "hideExplicit")
            let hideVideo = self.defaults.bool(forKey: "hideVideo")
            guard let result = try? await OTYouTube.next(
                endpoint: OTPageWatchEndpoint(videoId: seedMediaId)).get() else { return }
            let queueIds = Set(self.items.map(\.mediaId))
            var pool = result.items.map { $0.otToMediaItem() }
                .filter { !queueIds.contains($0.mediaId) && $0.mediaId != seedMediaId }
            if let relatedEndpoint = result.relatedEndpoint,
               let related = try? await OTYouTube.related(endpoint: relatedEndpoint).get() {
                pool += related.songs.map { $0.otToMediaItem() }
                    .filter { !queueIds.contains($0.mediaId) }
            }
            pool = pool.otFilterExplicit(enabled: hideExplicit)
                .otFilterVideo(enabled: hideVideo)
            var seen = Set<String>()
            self.automixItems = Array(pool.filter { seen.insert($0.mediaId).inserted }.prefix(50))
        }
    }

    /// onInfiniteQueueDisabled: remove auto-added items after current.
    func onInfiniteQueueDisabled() {
        let idsToRemove = autoAddedMediaIds
        guard !idsToRemove.isEmpty else { return }
        var index = items.count - 1
        while index > currentMediaItemIndex {
            if idsToRemove.contains(items[index].mediaId) { items.remove(at: index) }
            index -= 1
        }
        autoAddedMediaIds.removeAll()
        rebuildShuffleOrder(currentFirst: false)
        onTimelineChanged()
    }

    /// onInfiniteQueueEnabled: top up queue from next (25) + related (25).
    func onInfiniteQueueEnabled() {
        guard currentMediaMetadata != nil else { return }
        refreshAutomixForCurrentMedia(force: true)
        Task { [weak self] in
            // Wait briefly for the automix pool, then append like Android.
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard let self, !self.automixItems.isEmpty else { return }
            let existing = Set(self.items.map(\.mediaId))
            let toAdd = Array(self.automixItems
                .filter { !existing.contains($0.mediaId) }.prefix(50))
            self.items += toAdd
            self.autoAddedMediaIds.formUnion(toAdd.map(\.mediaId))
            self.rebuildShuffleOrder(currentFirst: false)
            self.onTimelineChanged()
        }
    }

    func stopAndClearPlayback() {
        engine.pause()
        playWhenReady = false
        playbackState = .idle
        items = []
        currentMediaItemIndex = -1
        currentMediaMetadata = nil
        queueTitle = nil
        currentQueue = OTEmptyQueue.shared
        clearAutomix()
        autoAddedMediaIds.removeAll()
        updateNotification()
        scheduleStopIfIdle()
    }

    // MARK: playNext / addToQueue (guest forwards to host)

    func playNext(_ newItems: [OTPlaybackMediaItem]) {
        if isTogetherGuestSession() {
            for item in newItems { requestTogetherAddTrack(track: item.song, mode: .playNext) }
            return
        }
        guard !newItems.isEmpty else { return }
        if items.isEmpty {
            playQueue(OTListQueue(items: newItems))
            return
        }
        let insertAt = min(currentMediaItemIndex + 1, items.count)
        items.insert(contentsOf: newItems, at: insertAt)
        rebuildShuffleOrder(currentFirst: false)
        onTimelineChanged()
    }
    func playNext(_ item: OTPlaybackMediaItem) { playNext([item]) }

    func addToQueue(_ newItems: [OTPlaybackMediaItem]) {
        if isTogetherGuestSession() {
            for item in newItems { requestTogetherAddTrack(track: item.song, mode: .addToQueue) }
            return
        }
        guard !newItems.isEmpty else { return }
        if items.isEmpty {
            playQueue(OTListQueue(items: newItems))
            return
        }
        items += newItems
        rebuildShuffleOrder(currentFirst: false)
        onTimelineChanged()
        Task { await loadNextQueuePageIfNeeded() }
    }
    func addToQueue(_ item: OTPlaybackMediaItem) { addToQueue([item]) }

    func removeFromQueue(at index: Int) {
        guard items.indices.contains(index), index != currentMediaItemIndex else { return }
        items.remove(at: index)
        if index < currentMediaItemIndex { currentMediaItemIndex -= 1 }
        rebuildShuffleOrder(currentFirst: false)
        onTimelineChanged()
    }

    func moveInQueue(from: Int, to: Int) {
        guard items.indices.contains(from), items.indices.contains(to), from != to else { return }
        let item = items.remove(at: from)
        items.insert(item, at: to)
        if currentMediaItemIndex == from { currentMediaItemIndex = to }
        else if from < currentMediaItemIndex, to >= currentMediaItemIndex { currentMediaItemIndex -= 1 }
        else if from > currentMediaItemIndex, to <= currentMediaItemIndex { currentMediaItemIndex += 1 }
        onTimelineChanged()
    }

    // MARK: Together (start/join/leave/settings/approve/kick/ban/control)
    // Transport (TogetherServer/OnlineHost/Client) lives in AiTogetherSpotify;
    // this service owns session state, echo suppression, guest pending-control
    // reconciliation and applying remote room state to the player.

    func startTogetherHost(displayName: String, settings: OTAppTogetherRoomSettings) {
        leaveTogether()
        let sessionId = UUID().uuidString
        let sessionKey = UUID().uuidString
        guard let localIp = getLocalIpv4Address() else {
            togetherSessionState = .error(message: "No local network address")
            return
        }
        let joinInfo = OTAppTogetherJoinInfo(host: localIp, port: 0,
                                             sessionId: sessionId, sessionKey: sessionKey)
        let joinLink = OTAppTogetherLink.encode(joinInfo)
        togetherIsOnlineSession = false
        togetherSelfParticipantId = togetherHostId
        togetherSessionState = .hosting(sessionId: sessionId, joinLink: joinLink,
                                        localAddressHint: localIp, port: 0,
                                        settings: settings, roomState: nil)
        togetherTransport.startHost(sessionId, settings) { [weak self] state in
            self?.applyTogetherRoomState(state, asHost: true)
        }
        broadcastTogetherRoomState()
    }

    private func togetherOnlineErrorMessage(_ error: Error) -> String {
        let message = "\(error)"
        if message.contains("404") { return "Room not found" }
        if message.contains("429") { return "Too many requests, try again later" }
        return message
    }

    func startTogetherOnlineHost(displayName: String, settings: OTAppTogetherRoomSettings) {
        leaveTogether()
        togetherIsOnlineSession = true
        togetherSelfParticipantId = togetherHostId
        Task { [weak self] in
            guard let self else { return }
            do {
                let created = try await self.togetherTransport.createOnlineSession(displayName, settings)
                self.togetherSessionState = .hostingOnline(
                    sessionId: created.sessionId, code: created.code,
                    settings: settings, roomState: nil)
                self.broadcastTogetherRoomState()
            } catch {
                self.togetherSessionState = .error(
                    message: self.togetherOnlineErrorMessage(error))
            }
        }
    }

    func joinTogether(rawLink: String, displayName: String) {
        guard let joinInfo = OTAppTogetherLink.decode(rawLink) else {
            togetherSessionState = .error(message: "Invalid Together link")
            return
        }
        leaveTogether()
        togetherIsOnlineSession = false
        togetherSessionState = .joining(joinLink: rawLink)
        togetherTransport.join(joinInfo, displayName) { [weak self] event in
            self?.handleTogetherClientEvent(event)
        }
    }

    func joinTogetherOnline(code: String, displayName: String) {
        let trimmedCode = code.trimmingCharacters(in: .whitespaces).uppercased()
        guard !trimmedCode.isEmpty else {
            togetherSessionState = .error(message: "Enter a room code")
            return
        }
        leaveTogether()
        togetherIsOnlineSession = true
        togetherSessionState = .joiningOnline(code: trimmedCode)
        Task { [weak self] in
            guard let self else { return }
            do {
                let joinInfo = try await self.togetherTransport.resolveOnlineCode(trimmedCode)
                self.togetherTransport.join(joinInfo, displayName) { [weak self] event in
                    self?.handleTogetherClientEvent(event)
                }
            } catch {
                self.togetherSessionState = .error(
                    message: self.togetherOnlineErrorMessage(error))
            }
        }
    }

    private func handleTogetherClientEvent(_ event: OTTogetherClientEvent) {
        switch event {
        case .welcomed(let participantId, let roomState):
            togetherSelfParticipantId = participantId
            togetherGuestLostAtElapsedMs = 0
            onTogetherGuestWelcomed()
            applyTogetherRoomState(roomState, asHost: false)
        case .roomState(let state):
            applyTogetherRoomState(state, asHost: false)
        case .disconnected:
            if togetherGuestLostAtElapsedMs == 0 {
                togetherGuestLostAtElapsedMs = elapsedMs
            }
            _ = retryTogetherGuest()
        case .error(let message):
            showTogetherNotice(message: message)
        }
    }

    private func onTogetherGuestWelcomed() {
        togetherPendingGuestControl = nil
        togetherLastRemoteAppliedIndex = -1
        togetherLastRemoteAppliedPlayWhenReady = nil
    }

    /// retryTogetherGuest: reconnect inside the 30s guest window.
    private func retryTogetherGuest() -> Bool {
        let now = elapsedMs
        guard togetherGuestLostAtElapsedMs > 0,
              now - togetherGuestLostAtElapsedMs < Self.togetherGuestReconnectWindowMs else {
            togetherSessionState = .error(message: "Connection lost")
            return false
        }
        togetherGuestReconnectTask?.cancel()
        togetherGuestReconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            self?.togetherTransport.reconnect()
        }
        return true
    }

    func leaveTogether() {
        togetherHeartbeatTask?.cancel(); togetherHeartbeatTask = nil
        togetherGuestReconnectTask?.cancel(); togetherGuestReconnectTask = nil
        togetherTransport.leave()
        togetherSessionState = .idle
        togetherPendingGuestControl = nil
        togetherLastAppliedQueueHash = nil
        togetherIsOnlineSession = false
        scheduleStopIfIdle()
    }

    func updateTogetherSettings(_ settings: OTAppTogetherRoomSettings) {
        togetherTransport.updateSettings(settings)
        switch togetherSessionState {
        case .hosting(let sid, let link, let hint, let port, _, let room):
            togetherSessionState = .hosting(sessionId: sid, joinLink: link,
                                            localAddressHint: hint, port: port,
                                            settings: settings, roomState: room)
        case .hostingOnline(let sid, let code, _, let room):
            togetherSessionState = .hostingOnline(sessionId: sid, code: code,
                                                  settings: settings, roomState: room)
        default: break
        }
        broadcastTogetherRoomState()
    }

    func approveTogetherParticipant(participantId: String, approved: Bool) {
        togetherTransport.approve(participantId, approved)
    }
    func kickTogetherParticipant(participantId: String, reason: String? = nil) {
        togetherTransport.kick(participantId, reason)
    }
    func banTogetherParticipant(participantId: String, reason: String? = nil) {
        togetherTransport.ban(participantId, reason)
    }

    /// requestTogetherControl: guest-only, deduped, pending state recorded
    /// with 2s (LAN) / 5s (online) expiry for reconciliation.
    func requestTogetherControl(_ action: OTAppControlAction) {
        guard isTogetherGuestSession() else { return }
        let now = elapsedMs
        if action == togetherLastSentControlAction, now - togetherLastSentControlAtElapsedMs < 500 {
            return
        }
        togetherLastSentControlAction = action
        togetherLastSentControlAtElapsedMs = now
        let timeout: Int64 = togetherIsOnlineSession ? 5000 : 2000
        var pending = TogetherPendingGuestControl(
            requestedAtElapsedMs: now, expiresAtElapsedMs: now + timeout)
        switch action {
        case .play: pending.desiredIsPlaying = true
        case .pause: pending.desiredIsPlaying = false
        case .seekToIndex(let index, _): pending.desiredIndex = index
        case .seekToTrack(let trackId, _): pending.desiredTrackId = trackId
        default: break
        }
        togetherPendingGuestControl = pending
        togetherTransport.sendControl(action)
    }

    func requestTogetherAddTrack(track: SongItem, mode: OTAppAddTrackMode) {
        guard isTogetherGuestSession() else { return }
        togetherTransport.sendAddTrack(track, mode)
    }

    private func startTogetherHeartbeat(sessionId: String) {
        togetherHeartbeatTask?.cancel()
        togetherHeartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard let self, !Task.isCancelled else { return }
                self.togetherTransport.sendHeartbeat(sessionId)
                if !self.isTogetherGuestSession() { self.broadcastTogetherRoomState() }
            }
        }
    }

    /// buildTogetherRoomState + broadcast (host side).
    func broadcastTogetherRoomState() {
        guard !isTogetherGuestSession() else { return }
        let sessionId: String
        switch togetherSessionState {
        case .hosting(let sid, _, _, _, _, _): sessionId = sid
        case .hostingOnline(let sid, _, _, _): sessionId = sid
        default: return
        }
        let state = buildTogetherRoomState(sessionId: sessionId, hostId: togetherHostId)
        togetherTransport.broadcast(state)
    }

    private func buildTogetherRoomState(sessionId: String, hostId: String) -> OTAppTogetherRoomState {
        OTAppTogetherRoomState(
            sessionId: sessionId,
            hostId: hostId,
            participants: [],
            settings: currentTogetherSettings(),
            queue: items.map { item in
                OTAppTogetherTrack(id: item.song.id, title: item.song.title,
                                   artists: item.song.artists.map(\.name),
                                   durationSec: item.song.duration ?? -1,
                                   thumbnailUrl: item.song.thumbnailURL?.absoluteString)
            },
            queueHash: items.map(\.mediaId).joined(separator: "|"),
            currentIndex: max(currentMediaItemIndex, 0),
            isPlaying: engine.isPlaying,
            positionMs: Int64(engine.currentTime * 1000),
            repeatMode: repeatMode.rawValue,
            shuffleEnabled: shuffleModeEnabled,
            sentAtElapsedRealtimeMs: elapsedMs)
    }

    private func currentTogetherSettings() -> OTAppTogetherRoomSettings {
        switch togetherSessionState {
        case .hosting(_, _, _, _, let settings, _): return settings
        case .hostingOnline(_, _, let settings, _): return settings
        case .joined(_, _, _, let room): return room.settings
        default: return OTAppTogetherRoomSettings()
        }
    }

    /// applyTogetherRoomState: guest applies queue/index/play/position with
    /// echo suppression and drift correction thresholds (350ms LAN/700 online).
    private func applyTogetherRoomState(_ state: OTAppTogetherRoomState, asHost: Bool) {
        guard !asHost else { return }
        let queueHash = state.queue.map(\.id).joined(separator: "|")
        togetherApplyingRemote = true
        togetherSuppressEchoUntilElapsedMs = elapsedMs + 1000
        defer { togetherApplyingRemote = false }
        if queueHash != togetherLastAppliedQueueHash {
            togetherLastAppliedQueueHash = queueHash
            items = state.queue.map { track in
                OTPlaybackMediaItem(song: SongItem(
                    id: track.id, title: track.title,
                    artists: track.artists.map { ArtistRef(id: nil, name: $0) },
                    album: nil,
                    duration: track.durationSec >= 0 ? track.durationSec : nil,
                    thumbnailURL: track.thumbnailUrl.flatMap(URL.init(string:))))
            }
            onTimelineChanged()
        }
        let targetIndex = min(max(state.currentIndex, 0), max(items.count - 1, 0))
        if targetIndex != currentMediaItemIndex || togetherLastRemoteAppliedIndex != targetIndex {
            togetherLastRemoteAppliedIndex = targetIndex
            seekTo(index: targetIndex, positionMs: state.positionMs)
        } else {
            let driftMs = abs(Int64(engine.currentTime * 1000) - state.positionMs)
            let threshold: Int64 = togetherIsOnlineSession ? 700 : 350
            if driftMs > threshold, elapsedMs - togetherLastCorrectionAtElapsedMs > 2500 {
                togetherLastCorrectionAtElapsedMs = elapsedMs
                togetherAwaitingSeekResidual = true
                engine.seek(to: TimeInterval(state.positionMs) / 1000)
            }
        }
        if togetherLastRemoteAppliedPlayWhenReady != state.isPlaying {
            togetherLastRemoteAppliedPlayWhenReady = state.isPlaying
            if state.isPlaying { play() } else { pause() }
        }
        reconcilePendingGuestControl(state)
        togetherLastAppliedRoomStateSentAtElapsedMs = state.sentAtElapsedRealtimeMs
    }

    private func reconcilePendingGuestControl(_ state: OTAppTogetherRoomState) {
        guard let pending = togetherPendingGuestControl else { return }
        if elapsedMs > pending.expiresAtElapsedMs {
            togetherPendingGuestControl = nil
            return
        }
        let currentTrackId = state.queue.indices.contains(max(state.currentIndex, 0))
            ? state.queue[max(state.currentIndex, 0)].id : nil
        let mismatch =
            (pending.desiredIsPlaying != nil && pending.desiredIsPlaying != state.isPlaying)
            || (pending.desiredIndex != nil && pending.desiredIndex != state.currentIndex)
            || (pending.desiredTrackId != nil && pending.desiredTrackId != currentTrackId)
        if !mismatch { togetherPendingGuestControl = nil }
    }

    private func isTogetherApplyingRemote() -> Bool { togetherApplyingRemote }

    private func getLocalIpv4Address() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let interface = current.pointee
            if let addr = interface.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
               let name = interface.ifa_name, String(cString: name) == "en0" {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(addr, socklen_t(addr.pointee.sa_len),
                            &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST)
                address = String(cString: hostname)
            }
            pointer = interface.ifa_next
        }
        return address
    }

    // MARK: like / library / radio toggles

    private func toggleLibrary() {
        guard let song = currentMediaMetadata else { return }
        Task { await hooks.toggleLibrary(song); updateNotification() }
    }

    func toggleLike() {
        guard let song = currentMediaMetadata else { return }
        Task { await hooks.toggleLike(song); updateNotification() }
    }

    func toggleStartRadio() { startRadioSeamlessly() }

    // MARK: EQ (decode/encode band levels, presets, capabilities, session)

    private func decodeBandLevelsMb(_ raw: String?) -> [Int] {
        guard let raw, !raw.isEmpty else { return [] }
        return raw.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
    }
    private func encodeBandLevelsMb(_ levelsMb: [Int]) -> String {
        levelsMb.map(String.init).joined(separator: ",")
    }

    private func readEqSettingsFromPrefs() -> EqSettings {
        EqSettings(
            enabled: defaults.bool(forKey: "eqEnabled"),
            bandLevelsMb: decodeBandLevelsMb(defaults.string(forKey: "eqBandLevels")),
            outputGainEnabled: defaults.bool(forKey: "eqOutputGainEnabled"),
            outputGainMb: defaults.integer(forKey: "eqOutputGain"),
            bassBoostEnabled: defaults.bool(forKey: "bassBoostEnabled"),
            bassBoostStrength: defaults.integer(forKey: "bassBoostStrength"),
            virtualizerEnabled: defaults.bool(forKey: "virtualizerEnabled"),
            virtualizerStrength: defaults.integer(forKey: "virtualizerStrength"))
    }

    func applyEqFlatPreset() {
        var settings = readEqSettingsFromPrefs()
        settings.bandLevelsMb = Array(repeating: 0, count: max(settings.bandLevelsMb.count, 5))
        saveAndApplyEqSettings(settings)
    }

    func applySystemEqPreset(presetIndex: Int) {
        // Caption: AVAudioUnitEQ has no system presets; flat/bass/treble approximations.
        let presets: [[Int]] = [
            [0, 0, 0, 0, 0],          // Flat
            [600, 300, 0, 0, 0],      // Bass boost
            [0, 0, 0, 300, 600],      // Treble boost
            [500, 200, -200, 200, 500], // Rock
            [300, 0, 200, 300, 200],  // Pop
        ]
        var settings = readEqSettingsFromPrefs()
        settings.bandLevelsMb = presets[min(max(presetIndex, 0), presets.count - 1)]
        saveAndApplyEqSettings(settings)
    }

    private func resampleLevelsByIndex(_ levelsMb: [Int], targetCount: Int) -> [Int] {
        guard targetCount > 0 else { return [] }
        guard !levelsMb.isEmpty else { return Array(repeating: 0, count: targetCount) }
        if levelsMb.count == targetCount { return levelsMb }
        return (0..<targetCount).map { i in
            let pos = Double(i) * Double(levelsMb.count - 1) / Double(max(targetCount - 1, 1))
            let lower = Int(pos.rounded(.down)), upper = min(lower + 1, levelsMb.count - 1)
            let frac = pos - Double(lower)
            return Int((Double(levelsMb[lower]) * (1 - frac) + Double(levelsMb[upper]) * frac).rounded())
        }
    }

    private func updateEqCapabilitiesFromEffect() {
        eqCapabilities = EqCapabilities(
            bandCount: 5, minBandLevelMb: -1500, maxBandLevelMb: 1500,
            centerFreqHz: [60, 230, 910, 3600, 14000],
            systemPresets: ["Flat", "Bass", "Treble", "Rock", "Pop"])
    }

    private func releaseAudioEffects() {
        audioEffectsSessionId = nil
        isAudioEffectSessionOpened = false
        openedAudioSessionId = nil
    }

    private func ensureAudioEffects(sessionId: Int) {
        guard audioEffectsSessionId != sessionId else { return }
        releaseAudioEffects()
        audioEffectsSessionId = sessionId
        updateEqCapabilitiesFromEffect()
        applyEqSettingsToEffects(readEqSettingsFromPrefs())
    }

    private func applyEqSettingsToEffects(_ settings: EqSettings) {
        // Caption: streamed AVPlayer audio cannot be tapped; hook applies the
        // AVAudioEngine EQ graph for local/downloaded files.
        onApplyEqSettings(settings)
    }

    private func saveAndApplyEqSettings(_ settings: EqSettings) {
        defaults.set(settings.enabled, forKey: "eqEnabled")
        defaults.set(encodeBandLevelsMb(settings.bandLevelsMb), forKey: "eqBandLevels")
        defaults.set(settings.outputGainEnabled, forKey: "eqOutputGainEnabled")
        defaults.set(settings.outputGainMb, forKey: "eqOutputGain")
        defaults.set(settings.bassBoostEnabled, forKey: "bassBoostEnabled")
        defaults.set(settings.bassBoostStrength, forKey: "bassBoostStrength")
        defaults.set(settings.virtualizerEnabled, forKey: "virtualizerEnabled")
        defaults.set(settings.virtualizerStrength, forKey: "virtualizerStrength")
        applyEqSettingsToEffects(settings)
    }

    private func openAudioEffectSession() {
        guard !isAudioEffectSessionOpened else { return }
        isAudioEffectSessionOpened = true
        openedAudioSessionId = 0
        ensureAudioEffects(sessionId: 0)
    }

    private func closeAudioEffectSession() {
        guard isAudioEffectSessionOpened else { return }
        isAudioEffectSessionOpened = false
        openedAudioSessionId = nil
        releaseAudioEffects()
    }

    // MARK: transport controls (play/pause/seek/next/previous)

    func play() {
        if isTogetherGuestSession() { requestTogetherControl(.play); return }
        guard currentMediaItem != nil else { return }
        _ = requestAudioFocus()
        playWhenReady = true
        suppressAutoPlayback = false
        cancelIdleStop()
        ensureStartedAsForeground()
        if engine.currentIndex != currentMediaItemIndex || engine.queue.isEmpty {
            Task { await loadCurrentInEngine(autoplay: true) }
        } else {
            engine.play()
        }
        onEvents()
    }

    func pause() {
        if isTogetherGuestSession() { requestTogetherControl(.pause); return }
        playWhenReady = false
        engine.pause()
        accumulatePlayTime(record: true)
        savePersistentState()
        onEvents()
        scheduleStopIfIdle()
    }

    func togglePlayPause() { engine.isPlaying ? pause() : play() }

    func seekTo(positionMs: Int64) {
        if isTogetherGuestSession() {
            requestTogetherControl(.seekTo(positionMs: positionMs)); return
        }
        engine.seek(to: TimeInterval(positionMs) / 1000)
        onEvents()
    }

    func seekTo(index: Int, positionMs: Int64) {
        guard items.indices.contains(index) else { return }
        if isTogetherGuestSession() {
            requestTogetherControl(.seekToIndex(index: index, positionMs: positionMs)); return
        }
        currentMediaItemIndex = index
        currentMediaMetadata = currentMediaItem?.song
        Task { await loadCurrentInEngine(autoplay: playWhenReady, positionMs: positionMs) }
        onMediaItemTransition(reason: .seek)
    }

    func seekToNext() {
        if isTogetherGuestSession() { requestTogetherControl(.skipNext); return }
        let next = nextMediaItemIndex
        guard next >= 0 else { playbackState = .ended; sleepTimer.onPlaybackStateChanged(.ended); return }
        seekTo(index: next, positionMs: 0)
        playWhenReady = true
        Task { await loadNextQueuePageIfNeeded() }
    }

    func seekToPrevious() {
        if isTogetherGuestSession() { requestTogetherControl(.skipPrevious); return }
        // Media3: restart if >3s in, else previous item.
        if engine.currentTime > 3 {
            seekTo(positionMs: 0)
            return
        }
        let previous: Int
        if shuffleModeEnabled, let pos = shuffledOrder.firstIndex(of: currentMediaItemIndex),
           pos > 0 {
            previous = shuffledOrder[pos - 1]
        } else {
            previous = currentMediaItemIndex - 1
        }
        guard items.indices.contains(previous) else { seekTo(positionMs: 0); return }
        seekTo(index: previous, positionMs: 0)
        playWhenReady = true
    }

    func setPlaybackParameters(_ parameters: OTPlaybackParameters) {
        playbackParameters = parameters
        engine.setRate(parameters.speed)
    }

    func setPlayerVolume(_ volume: Float) {
        playerVolume = min(max(volume, 0), 1)
        defaults.set(playerVolume, forKey: "playerVolume")
        applyVolumeFactors()
    }

    /// player.volume = normalize * user * focusDuck * fade, capped +3dB.
    private func applyVolumeFactors() {
        let factor = audioNormalizationEnabled ? normalizeFactor : 1
        let volume = min(playerVolume * factor * audioFocusVolumeFactor * playbackFadeFactor,
                         maxSafeGainFactor)
        onVolumeChanged(min(volume, 1))
    }

    /// Loudness normalization: factor = 10^(-loudnessDb/20), clamped.
    func updateNormalizeFactor(loudnessDb: Float?) {
        guard let loudnessDb else { normalizeFactor = 1; applyVolumeFactors(); return }
        let factor = pow(Float(10), -loudnessDb / 20)
        normalizeFactor = min(max(factor, 0.25), maxSafeGainFactor)
        applyVolumeFactors()
    }

    private func loadCurrentInEngine(autoplay: Bool, positionMs: Int64 = 0) async {
        let songs = items.map(\.song)
        await engine.play(songs: songs, startIndex: max(currentMediaItemIndex, 0),
                          shuffle: false)
        engine.shuffleEnabled = shuffleModeEnabled
        engine.repeatMode = repeatMode == .one ? .one : (repeatMode == .all ? .all : .off)
        if positionMs > 0 { engine.seek(to: TimeInterval(positionMs) / 1000) }
        if !autoplay { engine.pause() }
    }

    // MARK: Player.Listener (onMediaItemTransition/onPlaybackStateChanged/onEvents/…)

    enum OTTransitionReason { case `repeat`, auto, seek, playlistChanged, `internal` }

    /// onMediaItemTransition: metadata, sleep timer, scrobble/history for the
    /// finished song, presence, lyrics preload, automix refresh, persistence.
    func onMediaItemTransition(reason: OTTransitionReason) {
        let previous = currentMediaMetadata
        if let previous, previous.id != currentMediaItem?.mediaId {
            finishCurrentSong(previous)
        }
        currentMediaMetadata = currentMediaItem?.song
        sleepTimer.onMediaItemTransition()
        playStartElapsedMs = elapsedMs
        accumulatedPlayMs = 0
        scrobbledCurrent = false
        if let song = currentMediaMetadata {
            hooks.scrobbleNowPlaying(song)
            Task { await hooks.insertSong(song) }
            hooks.preloadLyrics(items.map(\.song), currentMediaItemIndex)
            if defaults.bool(forKey: "audioAutomix") || defaults.bool(forKey: "infiniteQueue") {
                refreshAutomixForCurrentMedia(force: false)
            }
        }
        updatePresence(force: true)
        updateNotification()
        savePersistentState()
        broadcastTogetherRoomState()
    }

    private func finishCurrentSong(_ song: SongItem) {
        accumulatePlayTime(record: false)
        let playedMs = accumulatedPlayMs
        guard playedMs > 0 else { return }
        Task {
            await hooks.incrementTotalPlayTime(song.id, playedMs)
            await hooks.recordEvent(song, playedMs)
        }
        // Scrobble rule: >=50% or >=4min, min duration 30s (LastFM defaults).
        let durationMs = Int64((song.duration ?? 0) * 1000)
        if !scrobbledCurrent, durationMs >= 30_000,
           playedMs >= min(durationMs / 2, 240_000) {
            hooks.scrobble(song, nowMs / 1000 - playedMs / 1000)
            scrobbledCurrent = true
        }
    }

    private func accumulatePlayTime(record: Bool) {
        if engine.isPlaying, playStartElapsedMs > 0 {
            accumulatedPlayMs += elapsedMs - playStartElapsedMs
            playStartElapsedMs = elapsedMs
        }
        if record, let song = currentMediaMetadata, accumulatedPlayMs > 0 {
            let played = accumulatedPlayMs
            Task { await hooks.incrementTotalPlayTime(song.id, played) }
        }
    }

    func onPlaybackStateChanged(_ state: OTPlaybackState) {
        playbackState = state
        if state == .ended {
            sleepTimer.onPlaybackStateChanged(state)
            if let song = currentMediaMetadata { finishCurrentSong(song) }
            if repeatMode == .one {
                seekTo(positionMs: 0); play()
            } else if nextMediaItemIndex >= 0 {
                seekToNext()
            } else if defaults.bool(forKey: "infiniteQueue") {
                onInfiniteQueueEnabled()
            } else {
                playWhenReady = false
                scheduleStopIfIdle()
            }
        }
        updateNotification()
    }

    /// onEvents: presence + together broadcast + widget refresh on any change.
    func onEvents() {
        if !isTogetherApplyingRemote(),
           elapsedMs >= togetherSuppressEchoUntilElapsedMs {
            broadcastTogetherRoomState()
        }
        updatePresence()
        updatePlayerWidgets()
    }

    func onTimelineChanged() {
        updateNotification()
        savePersistentState()
        broadcastTogetherRoomState()
    }

    func onShuffleModeEnabledChanged(_ enabled: Bool) {
        engine.shuffleEnabled = enabled
        onTimelineChanged()
    }

    func onRepeatModeChanged(_ mode: OTPlaybackRepeatMode) {
        engine.repeatMode = mode == .one ? .one : (mode == .all ? .all : .off)
        onEvents()
    }

    // MARK: onPlayerError + stream recovery

    /// onPlayerError: network error waits, HTTP 403/410 refreshes stream,
    /// otherwise skip; MAX_CONSECUTIVE_ERR stops. Login-recovery prompt for
    /// age/region-gated failures like Android.
    func onPlayerError(_ error: OTPlaybackError) {
        playerError = error
        hooks.reportException(error)
        consecutivePlaybackErr += 1
        if consecutivePlaybackErr >= Self.maxConsecutiveErr {
            stopOnError()
            return
        }
        let message = error.message.lowercased()
        if message.contains("network") || message.contains("offline")
            || message.contains("connection") {
            if defaults.bool(forKey: "pauseOnNetworkError") {
                waitOnNetworkError()
            } else {
                skipOnError()
            }
            return
        }
        if let status = error.httpStatusCodeOrNull(), status == 403 || status == 410,
           let mediaId = currentMediaItem?.mediaId,
           markAndCheckRecoveryAllowance(mediaId: mediaId),
           !shouldSkipRedundantStreamRefresh(mediaId: mediaId) {
            pendingStreamRefreshValidationMediaId = mediaId
            playbackUrlCache.removeValue(forKey: mediaId)
            retryCurrentFromFreshStream()
            return
        }
        if message.contains("sign in") || message.contains("login")
            || message.contains("age") {
            if let mediaId = currentMediaItem?.mediaId {
                promptLoginRecovery(mediaId: mediaId,
                                    targetUrl: "https://music.youtube.com/watch?v=\(mediaId)")
            }
        }
        skipOnError()
    }

    func retryCurrentFromFreshStream() {
        guard currentMediaItem != nil else { return }
        let position = engine.currentTime
        Task {
            await loadCurrentInEngine(autoplay: playWhenReady,
                                      positionMs: Int64(position * 1000))
        }
    }

    private func markAndCheckRecoveryAllowance(mediaId: String) -> Bool {
        let now = nowMs
        let state = streamRecoveryState[mediaId] ?? (0, now)
        let count = now - state.atMs > 60_000 ? 1 : state.count + 1
        streamRecoveryState[mediaId] = (count, now)
        return count <= 3
    }

    private func shouldSkipRedundantStreamRefresh(mediaId: String) -> Bool {
        refreshValidatedPlayingMediaId == mediaId
            && pendingStreamRefreshValidationMediaId == mediaId
    }

    private func clearStreamRefreshGuards(activeMediaId: String? = nil) {
        if let activeMediaId {
            refreshValidatedPlayingMediaId = activeMediaId
            if pendingStreamRefreshValidationMediaId == activeMediaId {
                pendingStreamRefreshValidationMediaId = nil
            }
        }
        streamRecoveryState = streamRecoveryState.filter { nowMs - $0.value.atMs < 60_000 }
    }

    /// deviceSupportsMimeType: AVPlayer = mp4a/aac/mp3 only, never opus/webm.
    private func deviceSupportsMimeType(_ mimeType: String) -> Bool {
        let lower = mimeType.lowercased()
        return lower.contains("mp4a") || lower.contains("aac")
            || lower.contains("mpeg") || lower.contains("mp4")
    }

    // MARK: data source / renderers / offload / wakelock (captioned mappings)

    /// createCacheDataSource/createDataSourceFactory: stream URL cache with
    /// CHUNK_LENGTH reads on Android; URLSession + mp4a-only selection here.
    func cachedStreamURL(for song: SongItem) async throws -> URL {
        if let cached = playbackUrlCache[song.id], nowMs - cached.atMs < 3_600_000,
           let url = URL(string: cached.url) {
            return url
        }
        let url = try await hooks.resolveStreamURL(song)
        playbackUrlCache[song.id] = (url.absoluteString, nowMs)
        return url
    }

    private func createMediaSourceFactory() { /* AVPlayerItem via PlayerEngine */ }
    private func createRenderersFactory() { /* no renderer factory on iOS */ }
    private func updateAudioOffload(enabled: Bool) {
        // Caption: ExoPlayer audio offload has no AVPlayer equivalent.
        _ = enabled
    }
    private func updateWakeLock() {
        // Caption: background-audio mode replaces the wakelock.
        _ = wakelockEnabled
    }

    /// onPlaybackStatsReady: play count + total play time accounting.
    func onPlaybackStatsReady(mediaId: String, totalPlayTimeMs: Int64) {
        Task {
            await hooks.incrementPlayCount(mediaId)
            await hooks.incrementTotalPlayTime(mediaId, totalPlayTimeMs)
        }
    }

    // MARK: persistent state (writePersistentObject / toPersistableMetadata)

    private struct PersistedQueue: Codable {
        var title: String?
        var items: [SongItem]
        var mediaItemIndex: Int
        var positionMs: Int64
    }
    private struct PersistedPlayerState: Codable {
        var repeatMode: Int
        var shuffleEnabled: Bool
        var volume: Float
        var positionMs: Int64
    }

    private func persistentFileURL(_ fileName: String) -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory,
                                           in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return dir.appendingPathComponent(fileName)
    }

    private func writePersistentObject<T: Encodable>(_ fileName: String, _ payload: T) {
        guard let data = try? JSONEncoder().encode(payload) else { return }
        try? data.write(to: persistentFileURL(fileName), options: .atomic)
    }

    /// MediaItem.toPersistableMetadata: local files keep path, streams keep id.
    private func toPersistableMetadata(_ item: OTPlaybackMediaItem) -> SongItem { item.song }

    func savePersistentState() {
        guard defaults.object(forKey: "persistentQueue") as? Bool ?? true else { return }
        writePersistentObject(Self.persistentQueueFile, PersistedQueue(
            title: queueTitle,
            items: items.map { toPersistableMetadata($0) },
            mediaItemIndex: currentMediaItemIndex,
            positionMs: Int64(engine.currentTime * 1000)))
        writePersistentObject(Self.persistentAutomixFile,
                              automixItems.map { toPersistableMetadata($0) })
        writePersistentObject(Self.persistentPlayerStateFile, PersistedPlayerState(
            repeatMode: repeatMode.rawValue,
            shuffleEnabled: shuffleModeEnabled,
            volume: playerVolume,
            positionMs: Int64(engine.currentTime * 1000)))
    }

    private func readPersistentQueue() -> OTPlaybackQueueStatus? {
        guard let data = try? Data(contentsOf: persistentFileURL(Self.persistentQueueFile)),
              let persisted = try? JSONDecoder().decode(PersistedQueue.self, from: data)
        else { return nil }
        return OTPlaybackQueueStatus(title: persisted.title,
                             items: persisted.items.map { $0.otToMediaItem(musicVideoType: nil) },
                             mediaItemIndex: persisted.mediaItemIndex,
                             positionMs: persisted.positionMs)
    }

    // MARK: widget (handlePlayerWidgetAction / updatePlayerWidgets)

    private func handlePlayerWidgetAction(_ action: String?) {
        switch action {
        case "play_pause": togglePlayPause()
        case "next": seekToNext()
        case "previous": seekToPrevious()
        case "like": toggleLike()
        default: break
        }
    }

    /// WidgetKit state via App Group defaults (same keys as Android widget).
    private func updatePlayerWidgets() {
        guard let group = UserDefaults(suiteName: "group.com.throttlekillz.opentune.pc")
        else { return }
        group.set(currentMediaMetadata?.title ?? "", forKey: "widget_title")
        group.set(currentMediaMetadata?.artistNames ?? "", forKey: "widget_artist")
        group.set(engine.isPlaying, forKey: "widget_is_playing")
        group.set(currentMediaMetadata?.thumbnailURL?.absoluteString ?? "",
                  forKey: "widget_thumbnail")
    }

    func startWidgetTicker() {
        widgetTickerTask?.cancel()
        widgetTickerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, !Task.isCancelled else { return }
                if self.engine.isPlaying { self.updatePlayerWidgets() }
            }
        }
    }

    // MARK: lifecycle (onDestroy/onBind/onUnbind/onRebind/onTaskRemoved/onStartCommand)

    func onDestroy() {
        savePersistentState()
        persistentSaveTask?.cancel()
        widgetTickerTask?.cancel()
        automixTask?.cancel()
        leaveTogether()
        closeAudioEffectSession()
        unregisterBluetoothReceiver()
        abandonAudioFocus()
        cancellables.removeAll()
    }

    /// MusicBinder: onBind returns binder exposing the service.
    final class MusicBinder {
        let service: OTMusicService
        init(service: OTMusicService) { self.service = service }
    }
    func onBind() -> MusicBinder {
        hasBoundClients = true
        cancelIdleStop()
        return MusicBinder(service: self)
    }
    func onUnbind() -> Bool {
        hasBoundClients = false
        scheduleStopIfIdle()
        return true
    }
    func onRebind() {
        hasBoundClients = true
        cancelIdleStop()
    }

    /// onTaskRemoved: stopMusicOnTaskClear / host-session decision.
    /// Caption: iOS does not deliver task-removed; decision logic kept.
    func onTaskRemoved() {
        let stopOnClear = defaults.bool(forKey: "stopMusicOnTaskClear")
        let isHost: Bool = {
            switch togetherSessionState {
            case .hosting, .hostingOnline: return true
            default: return false
            }
        }()
        if Self.shouldStopServiceOnTaskRemoved(
            stopMusicOnTaskClearEnabled: stopOnClear,
            isHostSessionActive: isHost,
            isPlaybackInactive: !engine.isPlaying) {
            stopAndClearPlayback()
            stopForegroundAndSelf()
        } else {
            savePersistentState()
        }
    }

    /// onStartCommand: widget actions arrive as intent actions on Android.
    func onStartCommand(action: String?) {
        ensureScopesActive()
        handlePlayerWidgetAction(action)
    }

    /// onUpdateNotification(session, startInForegroundRequired)
    func onUpdateNotification(startInForegroundRequired: Bool) {
        if startInForegroundRequired { ensureStartedAsForeground() }
        updateNotification()
    }
}

extension OTPlaybackError {
    /// PlaybackException.httpStatusCodeOrNull()
    func httpStatusCodeOrNull() -> Int? { httpStatusCode }
}

// MARK: - Together transport hooks (AiTogetherSpotify owns the wire protocol)

enum OTTogetherClientEvent {
    case welcomed(participantId: String, roomState: OTAppTogetherRoomState)
    case roomState(OTAppTogetherRoomState)
    case disconnected
    case error(String)
}

struct OTTogetherTransportHooks {
    var startHost: (String, OTAppTogetherRoomSettings,
                    (OTAppTogetherRoomState) -> Void) -> Void = { _, _, _ in }
    var createOnlineSession: (String, OTAppTogetherRoomSettings) async throws
        -> (sessionId: String, code: String) = { _, _ in
            throw OTPlaybackError(errorCode: 0, message: "Online Together not installed")
        }
    var resolveOnlineCode: (String) async throws -> OTAppTogetherJoinInfo = { _ in
        throw OTPlaybackError(errorCode: 0, message: "Online Together not installed")
    }
    var join: (OTAppTogetherJoinInfo, String,
               (OTTogetherClientEvent) -> Void) -> Void = { _, _, _ in }
    var reconnect: () -> Void = {}
    var leave: () -> Void = {}
    var updateSettings: (OTAppTogetherRoomSettings) -> Void = { _ in }
    var approve: (String, Bool) -> Void = { _, _ in }
    var kick: (String, String?) -> Void = { _, _ in }
    var ban: (String, String?) -> Void = { _, _ in }
    var sendControl: (OTAppControlAction) -> Void = { _ in }
    var sendAddTrack: (SongItem, OTAppAddTrackMode) -> Void = { _, _ in }
    var sendHeartbeat: (String) -> Void = { _ in }
    var broadcast: (OTAppTogetherRoomState) -> Void = { _ in }
}

// MARK: - PlayerConnection.kt

/// Player.Listener -> @Published state flows; delegates commands to service.
@MainActor
final class OTPlayerConnection: ObservableObject {
    let service: OTMusicService
    var engine: PlayerEngine { service.engine }

    @Published private(set) var playbackState: OTPlaybackState
    @Published private(set) var playWhenReady: Bool
    @Published private(set) var playbackParameters: OTPlaybackParameters
    /// combine(playbackState, playWhenReady) { playWhenReady && state != ENDED }
    @Published private(set) var isPlaying: Bool
    @Published private(set) var mediaMetadata: SongItem?
    @Published private(set) var currentSong: SongItem?
    @Published private(set) var currentLyrics: String?
    @Published private(set) var currentFormat: String?
    @Published private(set) var queueTitle: String?
    @Published private(set) var queueWindows: [OTPlaybackMediaItem] = []
    @Published private(set) var currentMediaItemIndex: Int = -1
    @Published private(set) var currentWindowIndex: Int = -1
    @Published private(set) var shuffleModeEnabled = false
    @Published private(set) var repeatMode: OTPlaybackRepeatMode = .off
    @Published private(set) var canSkipPrevious = true
    @Published private(set) var canSkipNext = true
    @Published private(set) var error: OTPlaybackError?
    var waitingForNetworkConnection: Bool { service.waitingForNetworkConnection }
    var queueRestoreCompleted: Bool { service.queueRestoreCompleted }

    /// database.song/lyrics/format(id) lookups (flatMapLatest equivalents).
    var databaseHooks = OTPlayerConnectionDatabaseHooks()
    /// DiscordPresenceManager.restart() on skip, like Android.
    var onRestartDiscordPresence: () -> Void = {}
    var onReportException: (Error) -> Void = { _ in }

    private var cancellables: Set<AnyCancellable> = []

    init(service: OTMusicService) {
        self.service = service
        playbackState = service.playbackState
        playWhenReady = service.playWhenReady
        playbackParameters = service.playbackParameters
        isPlaying = service.playWhenReady && service.playbackState != .ended
        mediaMetadata = service.currentMediaMetadata
        queueTitle = service.queueTitle
        queueWindows = service.items
        currentMediaItemIndex = service.currentMediaItemIndex
        currentWindowIndex = service.currentMediaItemIndex
        shuffleModeEnabled = service.shuffleModeEnabled
        repeatMode = service.repeatMode
        observe()
    }

    private func observe() {
        service.$playbackState.sink { [weak self] in self?.onPlaybackStateChanged($0) }
            .store(in: &cancellables)
        service.$playWhenReady.sink { [weak self] in self?.onPlayWhenReadyChanged($0) }
            .store(in: &cancellables)
        service.$playbackParameters.sink { [weak self] in self?.onPlaybackParametersChanged($0) }
            .store(in: &cancellables)
        service.$currentMediaMetadata.sink { [weak self] metadata in
            guard let self else { return }
            self.mediaMetadata = metadata
            self.onMediaItemTransition()
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.currentSong = await self.databaseHooks.song(metadata?.id)
                self.currentLyrics = await self.databaseHooks.lyrics(metadata?.id)
                self.currentFormat = await self.databaseHooks.format(metadata?.id)
            }
        }.store(in: &cancellables)
        service.$items.sink { [weak self] _ in self?.onTimelineChanged() }
            .store(in: &cancellables)
        service.$shuffleModeEnabled.sink { [weak self] in self?.onShuffleModeEnabledChanged($0) }
            .store(in: &cancellables)
        service.$repeatMode.sink { [weak self] in self?.onRepeatModeChanged($0) }
            .store(in: &cancellables)
        service.$playerError.sink { [weak self] in self?.onPlayerErrorChanged($0) }
            .store(in: &cancellables)
    }

    func playQueue(_ queue: OTPlaybackQueue) { service.playQueue(queue) }
    func startRadioSeamlessly() { service.startRadioSeamlessly() }
    func playNext(_ item: OTPlaybackMediaItem) { playNext([item]) }
    func playNext(_ items: [OTPlaybackMediaItem]) { service.playNext(items) }
    func addToQueue(_ item: OTPlaybackMediaItem) { addToQueue([item]) }
    func addToQueue(_ items: [OTPlaybackMediaItem]) { service.addToQueue(items) }
    func toggleLike() { service.toggleLike() }

    func seekToNext() {
        // Guest check lives in service.seekToNext (Together control forward).
        service.seekToNext()
        service.playWhenReadyForConnection()
        onRestartDiscordPresence()
    }

    func seekToPrevious() {
        service.seekToPrevious()
        service.playWhenReadyForConnection()
        onRestartDiscordPresence()
    }

    // Player.Listener callbacks
    func onPlaybackStateChanged(_ state: OTPlaybackState) {
        playbackState = state
        error = service.playerError
        updateIsPlaying()
    }
    func onPlayWhenReadyChanged(_ newPlayWhenReady: Bool) {
        playWhenReady = newPlayWhenReady
        updateIsPlaying()
    }
    private func updateIsPlaying() {
        isPlaying = playWhenReady && playbackState != .ended
    }
    func onPlaybackParametersChanged(_ parameters: OTPlaybackParameters) {
        playbackParameters = parameters
    }
    func onMediaItemTransition() {
        currentMediaItemIndex = service.currentMediaItemIndex
        currentWindowIndex = service.currentMediaItemIndex
        updateCanSkipPreviousAndNext()
    }
    func onTimelineChanged() {
        queueWindows = service.items
        queueTitle = service.queueTitle
        currentMediaItemIndex = service.currentMediaItemIndex
        currentWindowIndex = service.currentMediaItemIndex
        updateCanSkipPreviousAndNext()
    }
    func onShuffleModeEnabledChanged(_ enabled: Bool) {
        shuffleModeEnabled = enabled
        queueWindows = service.items
        currentWindowIndex = service.currentMediaItemIndex
        updateCanSkipPreviousAndNext()
    }
    func onRepeatModeChanged(_ mode: OTPlaybackRepeatMode) {
        repeatMode = mode
        updateCanSkipPreviousAndNext()
    }
    func onPlayerErrorChanged(_ playbackError: OTPlaybackError?) {
        if let playbackError { onReportException(playbackError) }
        error = playbackError
    }

    private func updateCanSkipPreviousAndNext() {
        if !service.items.isEmpty {
            // COMMAND_SEEK_IN_CURRENT_MEDIA_ITEM || !window.isLive ||
            // COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM — all true for songs.
            canSkipPrevious = true
            // window.isLive && window.isDynamic || COMMAND_SEEK_TO_NEXT_MEDIA_ITEM
            canSkipNext = service.nextMediaItemIndex >= 0 || service.currentQueue.hasNextPage()
        } else {
            canSkipPrevious = false
            canSkipNext = false
        }
    }

    func dispose() { cancellables.removeAll() }
}

struct OTPlayerConnectionDatabaseHooks {
    var song: (String?) async -> SongItem? = { _ in nil }
    var lyrics: (String?) async -> String? = { _ in nil }
    var format: (String?) async -> String? = { _ in nil }
}

extension OTMusicService {
    /// player.prepare(); player.playWhenReady = true (PlayerConnection skip).
    func playWhenReadyForConnection() { play() }
}

// MARK: - MediaLibrarySessionCallback.kt (Android Auto browse tree)
// Caption: CarPlay requires an Apple entitlement; the full browse/search/
// resolve logic is ported so it can back CarPlay or an in-app browse UI.

struct OTMediaLibraryItem: Identifiable, Hashable {
    var id: String { mediaId }
    var mediaId: String
    var title: String
    var subtitle: String?
    var artworkURL: URL?
    var isBrowsable: Bool
    var isPlayable: Bool
    var mediaType: Int // MediaMetadata.MEDIA_TYPE_*
    var song: SongItem?
}

struct OTMediaLibraryDatabaseHooks {
    var songs: () async -> [SongItem] = { [] }
    var artists: () async -> [(id: String, title: String, songCount: Int, thumbnail: URL?)] = { [] }
    var albums: () async -> [(id: String, title: String, artists: String, thumbnail: URL?)] = { [] }
    var playlists: () async -> [(id: String, title: String, songCount: Int, thumbnail: URL?)] = { [] }
    var likedSongs: () async -> [SongItem] = { [] }
    var likedSongsCount: () async -> Int = { 0 }
    var downloadedSongs: () async -> [SongItem] = { [] }
    var historySongs: () async -> [SongItem] = { [] }
    var artistSongs: (String) async -> [SongItem] = { _ in [] }
    var albumSongs: (String) async -> [SongItem] = { _ in [] }
    var playlistSongs: (String) async -> [SongItem] = { _ in [] }
    var searchSongs: (String, Int) async -> [SongItem] = { _, _ in [] }
    var searchArtists: (String, Int) async -> [(id: String, title: String, songCount: Int, thumbnail: URL?)] = { _, _ in [] }
    var searchAlbums: (String, Int) async -> [(id: String, title: String, artists: String, thumbnail: URL?)] = { _, _ in [] }
    var searchPlaylists: (String, Int) async -> [(id: String, title: String, songCount: Int, thumbnail: URL?)] = { _, _ in [] }
    var onlineSearchSongs: (String) async -> [SongItem] = { _ in [] }
}

@MainActor
final class OTMediaLibrarySessionCallback {
    static let history = "history"
    static let ytSong = "yt_song"
    // CONTENT_STYLE hints / extras keys
    static let contentStyleListItem = 1
    static let contentStyleGridItem = 2
    static let extraContentStyleSupported = "android.media.browse.CONTENT_STYLE_SUPPORTED"
    static let extraContentStyleBrowsableHint = "android.media.browse.CONTENT_STYLE_BROWSABLE_HINT"
    static let extraContentStylePlayableHint = "android.media.browse.CONTENT_STYLE_PLAYABLE_HINT"
    // MediaSessionConstants custom actions
    static let actionToggleLike = "TOGGLE_LIKE"
    static let actionToggleStartRadio = "TOGGLE_START_RADIO"
    static let actionToggleLibrary = "TOGGLE_LIBRARY"
    static let actionToggleShuffle = "TOGGLE_SHUFFLE"
    static let actionToggleRepeatMode = "TOGGLE_REPEAT_MODE"
    static let likedPlaylistId = "LP_LIKED"
    static let downloadedPlaylistId = "LP_DOWNLOADED"

    var database = OTMediaLibraryDatabaseHooks()
    var toggleLike: () -> Void = {}
    var toggleStartRadio: () -> Void = {}
    var toggleLibrary: () -> Void = {}
    var toggleShuffle: () -> Void = {}
    var toggleRepeatMode: () -> Void = {}

    private var onlineSearchCache: [String: [OTMediaLibraryItem]] = [:]
    private var onlineSongCache: [String: SongItem] = [:]
    private let defaults = UserDefaults.standard

    private func browsableExtras(browsableHint: Int = OTMediaLibrarySessionCallback.contentStyleGridItem,
                                 playableHint: Int = OTMediaLibrarySessionCallback.contentStyleListItem) -> [String: Any] {
        [Self.extraContentStyleSupported: true,
         Self.extraContentStyleBrowsableHint: browsableHint,
         Self.extraContentStylePlayableHint: playableHint]
    }
    private func playableExtras(playableHint: Int = OTMediaLibrarySessionCallback.contentStyleListItem) -> [String: Any] {
        [Self.extraContentStyleSupported: true,
         Self.extraContentStylePlayableHint: playableHint]
    }

    /// onConnect: adds the five custom session commands.
    func onConnect() -> [String] {
        [Self.actionToggleLike, Self.actionToggleStartRadio, Self.actionToggleLibrary,
         Self.actionToggleShuffle, Self.actionToggleRepeatMode]
    }

    /// onCustomCommand -> RESULT_SUCCESS
    @discardableResult
    func onCustomCommand(_ action: String) -> Bool {
        switch action {
        case Self.actionToggleLike: toggleLike()
        case Self.actionToggleStartRadio: toggleStartRadio()
        case Self.actionToggleLibrary: toggleLibrary()
        case Self.actionToggleShuffle: toggleShuffle()
        case Self.actionToggleRepeatMode: toggleRepeatMode()
        default: break
        }
        return true
    }

    /// onGetLibraryRoot: error "Android Auto disabled" when pref off.
    func onGetLibraryRoot() -> Result<OTMediaLibraryItem, OTPlaybackError> {
        let isEnabled = defaults.object(forKey: "androidAutoEnabled") as? Bool ?? true
        guard isEnabled else {
            return .failure(OTPlaybackError(errorCode: -1, message: "Android Auto disabled"))
        }
        return .success(OTMediaLibraryItem(
            mediaId: OTMusicService.root, title: "", subtitle: nil, artworkURL: nil,
            isBrowsable: true, isPlayable: false, mediaType: 0, song: nil))
    }

    private func songCountText(_ count: Int) -> String {
        count == 1 ? "1 song" : "\(count) songs"
    }

    private func browsableMediaItem(_ mediaId: String, _ title: String,
                                    _ subtitle: String?, _ artwork: URL?,
                                    _ mediaType: Int) -> OTMediaLibraryItem {
        OTMediaLibraryItem(mediaId: mediaId, title: title, subtitle: subtitle,
                           artworkURL: artwork, isBrowsable: true, isPlayable: false,
                           mediaType: mediaType, song: nil)
    }

    /// Song.toMediaItem(path)
    private func songToMediaItem(_ song: SongItem, path: String) -> OTMediaLibraryItem {
        OTMediaLibraryItem(mediaId: "\(path)/\(song.id)", title: song.title,
                           subtitle: song.artistNames, artworkURL: song.thumbnailURL,
                           isBrowsable: false, isPlayable: true, mediaType: 3, song: song)
    }

    /// SongItem.toAutoMediaItem(mediaId)
    private func songItemToAutoMediaItem(_ song: SongItem, mediaId: String) -> OTMediaLibraryItem {
        OTMediaLibraryItem(mediaId: mediaId, title: song.title,
                           subtitle: song.artistNames, artworkURL: song.thumbnailURL,
                           isBrowsable: false, isPlayable: true, mediaType: 3, song: song)
    }

    /// performSearch: local songs, then online YT songs, artists, albums,
    /// playlists — deduped, capped at requested.
    private func performSearch(query: String, requested: Int) async -> [OTMediaLibraryItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, requested > 0 else { return [] }
        var items: [OTMediaLibraryItem] = []
        var seenSongIds = Set<String>()
        for song in await database.searchSongs(q, requested) {
            seenSongIds.insert(song.id)
            items.append(songToMediaItem(song, path: OTMusicService.song))
        }
        if items.count < requested {
            for ytSong in await database.onlineSearchSongs(q) {
                if items.count < requested, seenSongIds.insert(ytSong.id).inserted {
                    onlineSongCache[ytSong.id] = ytSong
                    items.append(songItemToAutoMediaItem(ytSong, mediaId: "\(Self.ytSong)/\(ytSong.id)"))
                }
            }
        }
        if items.count < requested {
            let remaining = requested - items.count
            items += await database.searchArtists(q, remaining).map {
                browsableMediaItem("\(OTMusicService.artist)/\($0.id)", $0.title,
                                   songCountText($0.songCount), $0.thumbnail, 4)
            }
        }
        if items.count < requested {
            let remaining = requested - items.count
            items += await database.searchAlbums(q, remaining).map {
                browsableMediaItem("\(OTMusicService.album)/\($0.id)", $0.title,
                                   $0.artists, $0.thumbnail, 2)
            }
        }
        if items.count < requested {
            let remaining = requested - items.count
            items += await database.searchPlaylists(q, remaining).map {
                browsableMediaItem("\(OTMusicService.playlist)/\($0.id)", $0.title,
                                   songCountText($0.songCount), $0.thumbnail, 5)
            }
        }
        return items
    }

    /// onSearch: performSearch(q, 50), cache, notify count.
    func onSearch(query: String) async -> Int {
        let q = query.trimmingCharacters(in: .whitespaces)
        let results = q.isEmpty ? [] : await performSearch(query: q, requested: 50)
        if !q.isEmpty { onlineSearchCache[q] = results }
        return results.count
    }

    /// onGetSearchResult: paged, cache-aware.
    func onGetSearchResult(query: String, page: Int, pageSize: Int) async -> [OTMediaLibraryItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, pageSize > 0, page >= 0 else { return [] }
        let requested = (page + 1) * pageSize
        let items: [OTMediaLibraryItem]
        if let cached = onlineSearchCache[q], cached.count >= requested {
            items = cached
        } else {
            items = await performSearch(query: q, requested: requested)
            onlineSearchCache[q] = items
        }
        let from = page * pageSize
        guard from < items.count else { return [] }
        return Array(items[from..<min(from + pageSize, items.count)])
    }

    /// onGetChildren: ROOT categories, SONG/ARTIST/ALBUM/PLAYLIST/HISTORY,
    /// then artist/album/playlist children; item limit pref (default 500).
    func onGetChildren(parentId: String, page: Int, pageSize: Int) async -> [OTMediaLibraryItem] {
        let itemLimit = defaults.object(forKey: "androidAutoItemLimit") as? Int ?? 500
        let all: [OTMediaLibraryItem]
        switch parentId {
        case OTMusicService.root:
            let simplified = defaults.bool(forKey: "androidAutoSimplified")
            let showHistory = defaults.object(forKey: "androidAutoShowHistory") as? Bool ?? true
            var categories = [
                browsableMediaItem(OTMusicService.song, "Songs", nil, nil, 0),
                browsableMediaItem(OTMusicService.artist, "Artists", nil, nil, 0),
                browsableMediaItem(OTMusicService.album, "Albums", nil, nil, 0),
                browsableMediaItem(OTMusicService.playlist, "Playlists", nil, nil, 0),
            ]
            if showHistory && !simplified {
                categories.append(browsableMediaItem(Self.history, "History", nil, nil, 0))
            }
            all = categories
        case OTMusicService.song:
            all = await database.songs().map { songToMediaItem($0, path: parentId) }
        case OTMusicService.artist:
            all = await database.artists().map {
                browsableMediaItem("\(OTMusicService.artist)/\($0.id)", $0.title,
                                   songCountText($0.songCount), $0.thumbnail, 4)
            }
        case OTMusicService.album:
            all = await database.albums().map {
                browsableMediaItem("\(OTMusicService.album)/\($0.id)", $0.title,
                                   $0.artists, $0.thumbnail, 2)
            }
        case OTMusicService.playlist:
            var items: [OTMediaLibraryItem] = []
            if defaults.object(forKey: "androidAutoShowLikedSongs") as? Bool ?? true {
                items.append(browsableMediaItem(
                    "\(OTMusicService.playlist)/\(Self.likedPlaylistId)", "Liked songs",
                    songCountText(await database.likedSongsCount()), nil, 5))
            }
            if defaults.object(forKey: "androidAutoShowDownloadedSongs") as? Bool ?? true {
                items.append(browsableMediaItem(
                    "\(OTMusicService.playlist)/\(Self.downloadedPlaylistId)", "Downloaded",
                    songCountText(await database.downloadedSongs().count), nil, 5))
            }
            items += await database.playlists().map {
                browsableMediaItem("\(OTMusicService.playlist)/\($0.id)", $0.title,
                                   songCountText($0.songCount), $0.thumbnail, 5)
            }
            all = items
        case Self.history:
            all = await database.historySongs().map { songToMediaItem($0, path: parentId) }
        default:
            if parentId.hasPrefix("\(OTMusicService.artist)/") {
                let artistId = String(parentId.dropFirst(OTMusicService.artist.count + 1))
                all = await database.artistSongs(artistId).map { songToMediaItem($0, path: parentId) }
            } else if parentId.hasPrefix("\(OTMusicService.album)/") {
                let albumId = String(parentId.dropFirst(OTMusicService.album.count + 1))
                all = await database.albumSongs(albumId).map { songToMediaItem($0, path: parentId) }
            } else if parentId.hasPrefix("\(OTMusicService.playlist)/") {
                let playlistId = String(parentId.dropFirst(OTMusicService.playlist.count + 1))
                switch playlistId {
                case Self.likedPlaylistId:
                    all = await database.likedSongs().map { songToMediaItem($0, path: parentId) }
                case Self.downloadedPlaylistId:
                    all = await database.downloadedSongs().map { songToMediaItem($0, path: parentId) }
                default:
                    all = await database.playlistSongs(playlistId).map { songToMediaItem($0, path: parentId) }
                }
            } else {
                all = []
            }
        }
        let limited = Array(all.prefix(max(itemLimit, 0)))
        guard page >= 0, pageSize > 0 else { return limited }
        let from = page * pageSize
        guard from < limited.count else { return [] }
        return Array(limited[from..<min(from + pageSize, limited.count)])
    }

    /// onGetItem: single item by mediaId path.
    func onGetItem(mediaId: String) async -> OTMediaLibraryItem? {
        switch mediaId {
        case OTMusicService.root, OTMusicService.song, OTMusicService.artist,
             OTMusicService.album, OTMusicService.playlist, Self.history:
            return browsableMediaItem(mediaId, mediaId, nil, nil, 0)
        default:
            break
        }
        if mediaId.hasPrefix("\(Self.ytSong)/") {
            let songId = String(mediaId.dropFirst(Self.ytSong.count + 1))
            if let cached = onlineSongCache[songId] {
                return songItemToAutoMediaItem(cached, mediaId: mediaId)
            }
            let found = await database.onlineSearchSongs(songId).first { $0.id == songId }
            return found.map { songItemToAutoMediaItem($0, mediaId: mediaId) }
        }
        if mediaId.hasPrefix("\(OTMusicService.song)/") {
            let songId = String(mediaId.dropFirst(OTMusicService.song.count + 1))
            return await database.songs().first { $0.id == songId }
                .map { songToMediaItem($0, path: OTMusicService.song) }
        }
        if mediaId.hasPrefix("\(OTMusicService.artist)/") {
            let artistId = String(mediaId.dropFirst(OTMusicService.artist.count + 1))
            return await database.artists().first { $0.id == artistId }.map {
                browsableMediaItem(mediaId, $0.title, songCountText($0.songCount), $0.thumbnail, 4)
            }
        }
        if mediaId.hasPrefix("\(OTMusicService.album)/") {
            let albumId = String(mediaId.dropFirst(OTMusicService.album.count + 1))
            return await database.albums().first { $0.id == albumId }.map {
                browsableMediaItem(mediaId, $0.title, $0.artists, $0.thumbnail, 2)
            }
        }
        if mediaId.hasPrefix("\(OTMusicService.playlist)/") {
            let playlistId = String(mediaId.dropFirst(OTMusicService.playlist.count + 1))
            return await database.playlists().first { $0.id == playlistId }.map {
                browsableMediaItem(mediaId, $0.title, songCountText($0.songCount), $0.thumbnail, 5)
            }
        }
        return nil
    }

    /// onSetMediaItems: resolve a tapped item into (queue, startIndex) by
    /// path kind; search-query items resolve via local then online search.
    func onSetMediaItems(mediaId: String, searchQuery: String? = nil) async
        -> (items: [OTPlaybackMediaItem], startIndex: Int)? {
        let path = mediaId.split(separator: "/").map(String.init).filter { !$0.isEmpty }
        switch path.first {
        case OTMusicService.song:
            let allSongs = await database.songs()
            let songId = path.count > 1 ? path[1] : nil
            let index = allSongs.firstIndex { $0.id == songId } ?? 0
            return (allSongs.map { $0.otToMediaItem(musicVideoType: nil) }, index)
        case OTMusicService.artist:
            guard path.count > 1 else { return nil }
            let songs = await database.artistSongs(path[1])
            let songId = path.count > 2 ? path[2] : nil
            return (songs.map { $0.otToMediaItem(musicVideoType: nil) },
                    songs.firstIndex { $0.id == songId } ?? 0)
        case OTMusicService.album:
            guard path.count > 1 else { return nil }
            let songs = await database.albumSongs(path[1])
            let songId = path.count > 2 ? path[2] : nil
            return (songs.map { $0.otToMediaItem(musicVideoType: nil) },
                    songs.firstIndex { $0.id == songId } ?? 0)
        case OTMusicService.playlist:
            guard path.count > 1 else { return nil }
            let songs: [SongItem]
            switch path[1] {
            case Self.likedPlaylistId: songs = await database.likedSongs()
            case Self.downloadedPlaylistId: songs = await database.downloadedSongs()
            default: songs = await database.playlistSongs(path[1])
            }
            let songId = path.count > 2 ? path[2] : nil
            return (songs.map { $0.otToMediaItem(musicVideoType: nil) },
                    songs.firstIndex { $0.id == songId } ?? 0)
        case Self.history:
            var seen = Set<String>()
            let songs = await database.historySongs().filter { seen.insert($0.id).inserted }
            let songId = path.count > 1 ? path[1] : nil
            return (songs.map { $0.otToMediaItem(musicVideoType: nil) },
                    songs.firstIndex { $0.id == songId } ?? 0)
        case Self.ytSong:
            guard path.count > 1 else { return nil }
            let songId = path[1]
            if let cached = onlineSongCache[songId] {
                return ([cached.otToMediaItem(musicVideoType: nil)], 0)
            }
            let resolved = await database.onlineSearchSongs(songId).first { $0.id == songId }
            return resolved.map { ([$0.otToMediaItem(musicVideoType: nil)], 0) }
        default:
            let query = (searchQuery ?? "").trimmingCharacters(in: .whitespaces)
            guard !query.isEmpty else { return nil }
            let matched = await database.searchSongs(query, 50)
            if let first = matched.first {
                let allSongs = await database.songs()
                if let index = allSongs.firstIndex(where: { $0.id == first.id }) {
                    return (allSongs.map { $0.otToMediaItem(musicVideoType: nil) }, index)
                }
                return (matched.map { $0.otToMediaItem(musicVideoType: nil) }, 0)
            }
            let online = await database.onlineSearchSongs(query)
            return online.isEmpty ? nil : (online.map { $0.otToMediaItem(musicVideoType: nil) }, 0)
        }
    }

    /// drawableUri: android.resource:// drawable -> nil on iOS (caption).
    private func drawableUri(_ name: String) -> URL? { nil }
}
