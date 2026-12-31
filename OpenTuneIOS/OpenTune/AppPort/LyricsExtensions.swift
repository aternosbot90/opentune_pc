// LyricsExtensions.swift
// Line-by-line port (Batch 4B) of every .kt in:
//   android-src/src/main/kotlin/com/arturo254/opentune/extensions/
//     ContextExt.kt (33)          CoroutineExt.kt (35)
//     ExoPlayerExtensions.kt (35) FileExt.kt (28)
//     ListExt.kt (64)             MediaItemExt.kt (90)
//     PlayerExt.kt (112)          QueueExt.kt (116)
//     StringExt.kt (31)           UtilExt.kt (16)
//   android-src/src/main/kotlin/com/arturo254/opentune/lyrics/
//     BetterLyricsProvider.kt (55)   HinglishTransliterator.kt (312)
//     KuGouLyricsProvider.kt (40)    LrcLibLyricsProvider.kt (40)
//     LyricsEntry.kt (32)            LyricsHelper.kt (225)
//     LyricsOvhProvider.kt (59)      LyricsPreloadManager.kt (193)
//     LyricsProvider.kt (36)         LyricsUtils.kt (443)
//     MusixmatchLyricsProvider.kt (136)
//     NetEaseLyricsProvider.kt (70)
//     SimpMusicLyricsProvider.kt (42)
//     YouTubeLyricsProvider.kt (109)
//     YouTubeSubtitleLyricsProvider.kt (37)
// Total: 25 Kotlin files, 2389 lines.
//
// Platform mapping (Android -> iOS), logic/order preserved:
//   Context/DataStore   -> OTAppContext + UserDefaults (same pref key names)
//   ConnectivityManager -> NWPathMonitor (Network framework)
//   Flow/collectLatest  -> AsyncStream + Task cancellation
//   ExoPlayer/Media3    -> OTPlayerState/OTMediaItem value types below
//   Room LyricsEntity   -> injected OTLyricsStore closures (SwiftData layer)
//   Kuromoji tokenizer  -> CFStringTokenizer (kCFStringTokenizerUnitWord)
//   HttpURLConnection   -> URLSession, same URLs/headers/timeouts
// Provider modules (:kugou/:lrclib/:simpmusic/:betterlyrics) delegate to the
// already-ported OTKuGou/OTLrcLib/OTSimpMusicLyrics/OTBetterLyrics exactly
// like the Kotlin providers delegate to their modules. Musixmatch provider
// exists in Android source but is NOT in LyricsHelper.baseProviders (kept
// that way). All new types are OT-prefixed to avoid collisions.

import Foundation
import Network
import Combine

// MARK: - Shared value types (models/MediaMetadata.kt + Media3 MediaItem)
//
// The extensions/lyrics files operate on MediaMetadata, Song, Album and
// MediaItem; those live in other batches, so the minimal exact-shape value
// types they touch are declared here with OT prefix.

// OTDBMediaMetadata / OTDBSong / OTDBAlbum / OTDBPersistQueue / OTDBQueueType /
// OTDBQueueData / OTDBPreferredLyricsProvider are defined in
// AppPort/ConstantsModelsDb.swift (models + db batches) and reused here.

/// Media3 MediaItem + MediaMetadata builder result (MediaItemExt.kt).
struct OTMediaItem: Hashable {
    var mediaId: String
    var uri: String
    var customCacheKey: String
    var tag: OTDBMediaMetadata?
    var title: String?
    var subtitle: String?
    var artist: String?
    var artworkUri: String?
    var albumTitle: String?
    var mediaTypeMusic: Bool = true
    var extras: [String: Bool] = [:]
}

// MARK: - extensions/ContextExt.kt (33 lines)

/// Android Context + DataStore + ConnectivityManager equivalent.
final class OTAppContext {
    static let shared = OTAppContext()
    let defaults: UserDefaults
    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "opentune.connectivity")
    private var pathSatisfied = true   // optimistic until first path update
    private let lock = NSLock()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            self.lock.lock(); self.pathSatisfied = path.status == .satisfied; self.lock.unlock()
        }
        monitor.start(queue: monitorQueue)
    }

    // fun Context.isSyncEnabled(): Boolean =
    //     dataStore.get(YtmSyncKey, true) && isUserLoggedIn()
    func isSyncEnabled() -> Bool {
        (defaults.object(forKey: PrefKey.ytmSync) as? Bool ?? true) && isUserLoggedIn()
    }

    // fun Context.isUserLoggedIn(): Boolean {
    //     val cookie = dataStore[InnerTubeCookieKey] ?: ""
    //     return "SAPISID" in parseCookieString(cookie) && isInternetConnected()
    // }
    func isUserLoggedIn() -> Bool {
        let cookie = defaults.string(forKey: PrefKey.innertubeCookie) ?? ""
        return OTParseCookieString(cookie)["SAPISID"] != nil && isInternetConnected()
    }

    // fun Context.isInternetConnected(): Boolean { ... NET_CAPABILITY_INTERNET }
    func isInternetConnected() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return pathSatisfied
    }
}

/// innertube/utils parseCookieString: "a=1; b=2" -> map.
func OTParseCookieString(_ cookie: String) -> [String: String] {
    var map: [String: String] = [:]
    for part in cookie.split(separator: ";") {
        let kv = part.split(separator: "=", maxSplits: 1)
        guard kv.count == 2 else { continue }
        map[kv[0].trimmingCharacters(in: .whitespaces)] =
            kv[1].trimmingCharacters(in: .whitespaces)
    }
    return map
}

// MARK: - extensions/CoroutineExt.kt (35 lines)

// fun <T> Flow<T>.collect(scope, action) { scope.launch { collect(action) } }
extension AsyncStream {
    @discardableResult
    func otCollect(action: @escaping (Element) async -> Void) -> Task<Void, Never> {
        Task { for await value in self { await action(value) } }
    }

    // fun <T> Flow<T>.collectLatest(scope, action) { scope.launch { collectLatest(action) } }
    // collectLatest cancels the previous action when a new value arrives.
    @discardableResult
    func otCollectLatest(action: @escaping (Element) async -> Void) -> Task<Void, Never> {
        Task {
            var current: Task<Void, Never>?
            for await value in self {
                current?.cancel()
                current = Task { await action(value) }
            }
            await current?.value
        }
    }
}

// val SilentHandler = CoroutineExceptionHandler { _, _ -> }
/// Runs `block`, swallowing every error (SilentHandler equivalent).
func otSilent(_ block: () async throws -> Void) async {
    do { try await block() } catch { /* silent */ }
}

// MARK: - extensions/ExoPlayerExtensions.kt (35 lines)
//
// fun ExoPlayer.setOffloadEnabled(enabled) — reflection over
// experimentalSetOffloadSchedulingEnabled/setOffloadSchedulingEnabled/
// setOffloadEnabled. iOS AVPlayer has no audio-offload toggle; the exact
// candidate list + first-success/return semantics are kept as a no-op that
// records the requested state (documented iOS limitation).
enum OTExoPlayerExtensions {
    static let offloadCandidates = [
        "experimentalSetOffloadSchedulingEnabled",
        "setOffloadSchedulingEnabled",
        "setOffloadEnabled",
    ]
    private(set) static var offloadEnabled = false
    static func setOffloadEnabled(_ enabled: Bool) {
        // No AVPlayer equivalent exists; keep state for settings parity.
        offloadEnabled = enabled
    }
}

// MARK: - extensions/FileExt.kt (28 lines)

// operator fun File.div(child: String): File = File(this, child)
extension URL {
    static func / (lhs: URL, rhs: String) -> URL {
        lhs.appendingPathComponent(rhs)
    }

    // fun File.directorySizeBytes(): Long {
    //     if (!exists()) return 0L
    //     return walkTopDown().filter { it.isFile }.sumOf { it.length() }
    // }
    func directorySizeBytes() -> Int64 {
        let fm = FileManager.default
        guard fm.fileExists(atPath: path) else { return 0 }
        var isDir: ObjCBool = false
        fm.fileExists(atPath: path, isDirectory: &isDir)
        if !isDir.boolValue {
            let size = (try? fm.attributesOfItem(atPath: path)[.size] as? NSNumber)??.int64Value
            return size ?? 0
        }
        guard let enumerator = fm.enumerator(at: self,
                                             includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey])
        else { return 0 }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            if values?.isRegularFile == true {
                total += Int64(values?.fileSize ?? 0)
            }
        }
        return total
    }
}
// InputStream.zipInputStream()/OutputStream.zipOutputStream(): Foundation has
// no streaming zip type; callers use FileManager/Compression instead. The
// wrappers are intentionally not faked (documented skip).

// MARK: - extensions/ListExt.kt (64 lines)

extension Array {
    // fun <T> List<T>.reversed(reversed: Boolean) = if (reversed) asReversed() else this
    func otReversed(_ reversed: Bool) -> [Element] {
        reversed ? Array(self.reversed()) : self
    }

    // fun <T> MutableList<T>.move(fromIndex, toIndex): MutableList<T> {
    //     add(toIndex, removeAt(fromIndex)); return this
    // }
    mutating func otMove(fromIndex: Int, toIndex: Int) {
        insert(remove(at: fromIndex), at: toIndex)
    }

    // fun <T : Any> List<T>.mergeNearbyElements(key, merge): List<T>
    func mergeNearbyElements<Key: Equatable>(
        key: (Element) -> Key,
        merge: (Element, Element) -> Element = { first, _ in first }
    ) -> [Element] {
        if isEmpty { return [] }
        var mergedList: [Element] = []
        var currentItem = self[0]
        for i in 1..<count {
            let nextItem = self[i]
            if key(currentItem) == key(nextItem) {
                currentItem = merge(currentItem, nextItem)
            } else {
                mergedList.append(currentItem)
                currentItem = nextItem
            }
        }
        mergedList.append(currentItem)
        return mergedList
    }
}

extension Array where Element == OTDBSong {
    // fun List<Song>.filterExplicit(enabled: Boolean = true)
    func filterExplicit(enabled: Bool = true) -> [OTDBSong] {
        enabled ? filter { !$0.song.explicit } : self
    }
    // No-op for local songs (exact Kotlin behavior).
    func filterVideo(enabled: Bool = true) -> [OTDBSong] { self }
}

extension Array where Element == OTDBAlbum {
    // fun List<Album>.filterExplicitAlbums(enabled: Boolean = true)
    func filterExplicitAlbums(enabled: Bool = true) -> [OTDBAlbum] {
        enabled ? filter { !$0.album.explicit } : self
    }
}

// MARK: - extensions/MediaItemExt.kt (90 lines)

// const val ExtraIsMusicVideo = "com.arturo254.opentune.extra.IS_MUSIC_VIDEO"
let OTExtraIsMusicVideo = "com.arturo254.opentune.extra.IS_MUSIC_VIDEO"
let OTMusicVideoTypeOMV = "MUSIC_VIDEO_TYPE_OMV"
let OTMusicVideoTypeUGC = "MUSIC_VIDEO_TYPE_UGC"

extension OTMediaItem {
    // val MediaItem.metadata: MediaMetadata? get() = localConfiguration?.tag as? MediaMetadata
    var metadata: OTDBMediaMetadata? { tag }
}

extension OTDBSong {
    // fun Song.toMediaItem()
    func toMediaItem() -> OTMediaItem {
        OTMediaItem(
            mediaId: song.id,
            uri: (song.isLocal && song.localPath != nil) ? song.localPath! : song.id,
            customCacheKey: song.id,
            tag: toMediaMetadata(),
            title: song.title,
            subtitle: artists.map(\.name).joined(separator: ", "),
            artist: artists.map(\.name).joined(separator: ", "),
            artworkUri: song.thumbnailUrl,
            albumTitle: song.albumName,
            mediaTypeMusic: true,
            extras: [OTExtraIsMusicVideo: false])
    }
}

extension OTDBMediaMetadata {
    // fun SongItem.toMediaItem() / fun MediaMetadata.toMediaItem()
    // (SongItem variant: isMusicVideo from endpoint musicVideoType OMV/UGC;
    //  MediaMetadata variant: ExtraIsMusicVideo=false, album?.title.)
    func toMediaItem(musicVideoType: String? = nil) -> OTMediaItem {
        OTMediaItem(
            mediaId: id,
            uri: id,
            customCacheKey: id,
            tag: self,
            title: title,
            subtitle: artists.map(\.name).joined(separator: ", "),
            artist: artists.map(\.name).joined(separator: ", "),
            artworkUri: thumbnailUrl,
            albumTitle: album?.title,
            mediaTypeMusic: true,
            extras: [OTExtraIsMusicVideo: Self.isMusicVideo(musicVideoType)])
    }

    // private fun SongItem.isMusicVideo(): Boolean
    static func isMusicVideo(_ musicVideoType: String?) -> Bool {
        musicVideoType == OTMusicVideoTypeOMV || musicVideoType == OTMusicVideoTypeUGC
    }
}

extension SongItem {
    /// SongItem.toMediaItem() via its MediaMetadata (endpoint type unknown
    /// in the Swift model, so isMusicVideo is false like MediaMetadata path).
    func otToMediaItem() -> OTMediaItem {
        toOTMediaMetadata().toMediaItem()
    }
}

// MARK: - extensions/PlayerExt.kt (112 lines)
//
// Media3 Player/Timeline semantics ported onto an explicit state type.
// REPEAT_MODE_OFF=0, REPEAT_MODE_ONE=1, REPEAT_MODE_ALL=2 (Media3 values),
// C.INDEX_UNSET=-1, STATE_IDLE=1.

enum OTRepeatMode: Int {
    case off = 0   // REPEAT_MODE_OFF
    case one = 1   // REPEAT_MODE_ONE
    case all = 2   // REPEAT_MODE_ALL
}

let OTIndexUnset = -1          // C.INDEX_UNSET
let OTPlayerStateIdle = 1      // Player.STATE_IDLE

struct OTTimelineWindow {
    var mediaItem: OTMediaItem
    var index: Int
}

/// Minimal Media3 Player/Timeline surface PlayerExt.kt touches.
/// `shuffleOrder` is the permutation ExoPlayer's shuffle order maintains;
/// empty means identity order.
final class OTPlayerState {
    var windows: [OTMediaItem] = []
    var currentMediaItemIndex: Int = 0
    var playWhenReady: Bool = false
    var playbackState: Int = OTPlayerStateIdle
    var repeatMode: OTRepeatMode = .off
    var shuffleModeEnabled: Bool = false
    var shuffleOrder: [Int] = []
    var prepareCount = 0

    func prepare() { prepareCount += 1 }

    var mediaItemCount: Int { windows.count }
    func getMediaItemAt(_ index: Int) -> OTMediaItem { windows[index] }
    var currentMediaItem: OTMediaItem? {
        windows.indices.contains(currentMediaItemIndex) ? windows[currentMediaItemIndex] : nil
    }
    var timelineIsEmpty: Bool { windows.isEmpty }
    var windowCount: Int { windows.count }
    func getWindow(_ index: Int) -> OTTimelineWindow {
        OTTimelineWindow(mediaItem: windows[index], index: index)
    }

    /// Timeline.getNextWindowIndex(index, REPEAT_MODE_OFF, shuffle)
    func getNextWindowIndex(_ index: Int, shuffle: Bool) -> Int {
        if shuffle, shuffleOrder.count == windows.count,
           let pos = shuffleOrder.firstIndex(of: index) {
            return pos + 1 < shuffleOrder.count ? shuffleOrder[pos + 1] : OTIndexUnset
        }
        return index + 1 < windows.count ? index + 1 : OTIndexUnset
    }
    /// Timeline.getPreviousWindowIndex(index, REPEAT_MODE_OFF, shuffle)
    func getPreviousWindowIndex(_ index: Int, shuffle: Bool) -> Int {
        if shuffle, shuffleOrder.count == windows.count,
           let pos = shuffleOrder.firstIndex(of: index) {
            return pos - 1 >= 0 ? shuffleOrder[pos - 1] : OTIndexUnset
        }
        return index - 1 >= 0 ? index - 1 : OTIndexUnset
    }
}

extension OTPlayerState {
    // fun Player.togglePlayPause()
    func togglePlayPause() {
        if !playWhenReady && playbackState == OTPlayerStateIdle {
            prepare()
        }
        playWhenReady = !playWhenReady
    }

    // fun Player.toggleRepeatMode(): OFF -> ALL -> ONE -> OFF
    func toggleRepeatMode() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    // fun Player.getQueueWindows(): List<Timeline.Window>
    func getQueueWindows() -> [OTTimelineWindow] {
        if timelineIsEmpty { return [] }
        var queue: [OTTimelineWindow] = []
        let queueSize = windowCount
        let current = currentMediaItemIndex
        queue.append(getWindow(current))

        var firstMediaItemIndex = current
        var lastMediaItemIndex = current
        let shuffle = shuffleModeEnabled
        while (firstMediaItemIndex != OTIndexUnset || lastMediaItemIndex != OTIndexUnset)
                && queue.count < queueSize {
            if lastMediaItemIndex != OTIndexUnset {
                lastMediaItemIndex = getNextWindowIndex(lastMediaItemIndex, shuffle: shuffle)
                if lastMediaItemIndex != OTIndexUnset {
                    queue.append(getWindow(lastMediaItemIndex))
                }
            }
            if firstMediaItemIndex != OTIndexUnset && queue.count < queueSize {
                firstMediaItemIndex = getPreviousWindowIndex(firstMediaItemIndex, shuffle: shuffle)
                if firstMediaItemIndex != OTIndexUnset {
                    queue.insert(getWindow(firstMediaItemIndex), at: 0)
                }
            }
        }
        return queue
    }

    // fun Player.getCurrentQueueIndex(): Int
    func getCurrentQueueIndex() -> Int {
        if timelineIsEmpty { return -1 }
        var index = 0
        var current = currentMediaItemIndex
        while current != OTIndexUnset {
            current = getPreviousWindowIndex(current, shuffle: shuffleModeEnabled)
            if current != OTIndexUnset { index += 1 }
        }
        return index
    }

    // val Player.currentMetadata: MediaMetadata?
    var currentMetadata: OTDBMediaMetadata? { currentMediaItem?.metadata }

    // val Player.mediaItems: List<MediaItem> (AbstractList over getMediaItemAt)
    var mediaItems: [OTMediaItem] { (0..<mediaItemCount).map { getMediaItemAt($0) } }

    // fun Player.findNextMediaItemById(mediaId: String): MediaItem?
    func findNextMediaItemById(_ mediaId: String) -> OTMediaItem? {
        guard currentMediaItemIndex < mediaItemCount else { return nil }
        for i in currentMediaItemIndex..<mediaItemCount {
            if getMediaItemAt(i).mediaId == mediaId {
                return getMediaItemAt(i)
            }
        }
        return nil
    }
}

// MARK: - extensions/QueueExt.kt (116 lines)
//
// models/PersistQueue.kt + QueueType/QueueData + playback/queues/* shapes.

/// Which playback/queues/* class a queue is (instanceof checks in Kotlin).
enum OTQueueKind {
    case list, youTube, youTubeAlbumRadio, localAlbumRadio, other
}

struct OTListQueueResult {
    var title: String?
    var items: [OTMediaItem]
    var startIndex: Int
    var position: Int64
}

// fun Queue.toPersistQueue(title, items, mediaItemIndex, position): PersistQueue
func otToPersistQueue(kind: OTQueueKind, title: String?, items: [OTDBMediaMetadata],
                      mediaItemIndex: Int, position: Int64) -> OTDBPersistQueue {
    switch kind {
    case .list:
        return OTDBPersistQueue(title: title, items: items, mediaItemIndex: mediaItemIndex,
                              position: position, queueType: .list, queueData: nil)
    case .youTube:
        // Since endpoint is private, we'll store a simplified version
        let endpoint = "youtube_queue"
        return OTDBPersistQueue(title: title, items: items, mediaItemIndex: mediaItemIndex,
                              position: position, queueType: .youtube,
                              queueData: .youTubeData(endpoint: endpoint, continuation: nil))
    case .youTubeAlbumRadio:
        // Since playlistId is private, we'll store a simplified version
        return OTDBPersistQueue(title: title, items: items, mediaItemIndex: mediaItemIndex,
                              position: position, queueType: .youtubeAlbumRadio,
                              queueData: .youTubeAlbumRadioData(playlistId: "youtube_album_radio", albumSongCount: 0, continuation: nil, firstTimeLoaded: false))
    case .localAlbumRadio:
        // Since albumWithSongs and startIndex are private, simplified version
        return OTDBPersistQueue(title: title, items: items, mediaItemIndex: mediaItemIndex,
                              position: position, queueType: .localAlbumRadio,
                              queueData: .localAlbumRadioData(albumId: "local_album_radio",
                                                              startIndex: 0, playlistId: nil,
                                                              continuation: nil,
                                                              firstTimeLoaded: false))
    case .other:
        return OTDBPersistQueue(title: title, items: items, mediaItemIndex: mediaItemIndex,
                              position: position, queueType: .list, queueData: nil)
    }
}

extension OTDBPersistQueue {
    // fun PersistQueue.toQueue(): Queue
    // Every branch returns ListQueue in Kotlin (YouTube/album-radio/local
    // fall back because their private state cannot be reconstructed).
    func toQueue() -> OTListQueueResult {
        switch queueType {
        case .list, .youtube, .youtubeAlbumRadio, .localAlbumRadio:
            return OTListQueueResult(title: title,
                                     items: items.map { $0.toMediaItem() },
                                     startIndex: mediaItemIndex,
                                     position: position)
        }
    }
}

// MARK: - extensions/StringExt.kt (31 lines)

extension String {
    // inline fun <reified T : Enum<T>> String?.toEnum(defaultValue: T): T
    func toEnum<T: RawRepresentable>(_ defaultValue: T) -> T where T.RawValue == String {
        T(rawValue: self) ?? defaultValue
    }

    // fun String.toSQLiteQuery(): SimpleSQLiteQuery = SimpleSQLiteQuery(this)
    func toSQLiteQuery() -> OTSQLiteQuery { OTSQLiteQuery(sql: self) }

    // fun String.toInetSocketAddress(): InetSocketAddress {
    //     val (host, port) = split(":")
    //     return createUnresolved(host, port.toInt())
    // }
    // Kotlin destructuring throws if there is no ":"; port.toInt() throws on
    // non-numeric port. Swift mirrors with a throwing function.
    func toInetSocketAddress() throws -> (host: String, port: Int) {
        let parts = split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count >= 2, let port = Int(parts[1]) else {
            throw OTLyricsError.illegalArgument("Invalid host:port: \(self)")
        }
        return (String(parts[0]), port)
    }
}

extension Optional where Wrapped == String {
    func toEnum<T: RawRepresentable>(_ defaultValue: T) -> T where T.RawValue == String {
        guard let self else { return defaultValue }
        return T(rawValue: self) ?? defaultValue
    }
}

struct OTSQLiteQuery: Equatable {
    var sql: String
    var bindArgs: [String] = []
}

// MARK: - extensions/UtilExt.kt (16 lines)

// fun <T> tryOrNull(block: () -> T): T? = try { block() } catch (e: Exception) { null }
func otTryOrNull<T>(_ block: () throws -> T) -> T? {
    do { return try block() } catch { return nil }
}
func otTryOrNull<T>(_ block: () async throws -> T) async -> T? {
    do { return try await block() } catch { return nil }
}

enum OTLyricsError: LocalizedError {
    case illegalState(String)
    case illegalArgument(String)
    case http(Int)
    var errorDescription: String? {
        switch self {
        case .illegalState(let m), .illegalArgument(let m): return m
        case .http(let code): return "HTTP \(code)"
        }
    }
}

// MARK: - lyrics/LyricsEntry.kt (32 lines)

// data class WordTimestamp(text, startTime, endTime, isBackground = false)
struct OTWordTimestamp: Hashable {
    var text: String
    var startTime: Double
    var endTime: Double
    var isBackground: Bool = false
}

// data class LyricsEntry(time, text, words = null, agent = null,
//     romanizedTextFlow = MutableStateFlow(null)) : Comparable<LyricsEntry>
// MutableStateFlow<String?> -> CurrentValueSubject<String?, Never>.
struct OTLyricsEntry: Comparable {
    var time: Int64
    var text: String
    var words: [OTWordTimestamp]?
    var agent: String?
    var romanizedTextFlow = CurrentValueSubject<String?, Never>(nil)

    init(time: Int64, text: String, words: [OTWordTimestamp]? = nil,
         agent: String? = nil) {
        self.time = time; self.text = text; self.words = words; self.agent = agent
    }

    // override fun compareTo(other) = (time - other.time).toInt()
    static func < (lhs: OTLyricsEntry, rhs: OTLyricsEntry) -> Bool {
        Int(truncatingIfNeeded: lhs.time - rhs.time) < 0
    }
    static func == (lhs: OTLyricsEntry, rhs: OTLyricsEntry) -> Bool {
        lhs.time == rhs.time && lhs.text == rhs.text && lhs.words == rhs.words
            && lhs.agent == rhs.agent
    }

    // companion object { val HEAD_LYRICS_ENTRY = LyricsEntry(0L, "") }
    static let headLyricsEntry = OTLyricsEntry(time: 0, text: "")
}

// MARK: - lyrics/LyricsProvider.kt (36 lines)

// interface LyricsProvider {
//     val name: String
//     fun isEnabled(context: Context): Boolean
//     suspend fun getLyrics(id, title, artist, album, duration): Result<String>
//     suspend fun getAllLyrics(..., callback) { getLyrics(...).onSuccess(callback) }
// }
protocol OTLyricsProvider {
    var name: String { get }
    func isEnabled(context: OTAppContext) -> Bool
    func getLyrics(id: String, title: String, artist: String, album: String?,
                   duration: Int) async -> Result<String, Error>
    func getAllLyrics(id: String, title: String, artist: String, album: String?,
                      duration: Int, callback: @escaping (String) -> Void) async
}

extension OTLyricsProvider {
    func getAllLyrics(id: String, title: String, artist: String, album: String?,
                      duration: Int, callback: @escaping (String) -> Void) async {
        if case .success(let lyrics) = await getLyrics(id: id, title: title,
                                                        artist: artist, album: album,
                                                        duration: duration) {
            callback(lyrics)
        }
    }
}

/// HttpURLConnection equivalent used by the provider files below:
/// same method/headers/timeouts, non-2xx -> nil or throw per call site.
enum OTLyricsHTTP {
    static func get(_ urlString: String, headers: [String: String] = [:],
                    timeoutMs: Int = 5000) async -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = Double(timeoutMs) / 1000.0
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// URLEncoder.encode(s, "UTF-8") — form encoding (space -> +).
    static func urlEncode(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: ".-*_")
        return s.addingPercentEncoding(withAllowedCharacters: allowed)?
            .replacingOccurrences(of: "%20", with: "+") ?? s
    }

    static func jsonObject(_ text: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
    }
    static func optString(_ dict: [String: Any]?, _ key: String) -> String {
        (dict?[key] as? String) ?? ""
    }
    static func optObject(_ dict: [String: Any]?, _ key: String) -> [String: Any]? {
        dict?[key] as? [String: Any]
    }
}

extension String {
    var otIsBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    func otReplacingRegex(_ pattern: String, _ template: String,
                          caseInsensitive: Bool = false) -> String {
        let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options)
        else { return self }
        return regex.stringByReplacingMatches(
            in: self, range: NSRange(startIndex..., in: self), withTemplate: template)
    }
    func otSplitRegex(_ pattern: String, caseInsensitive: Bool = false) -> [String] {
        let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options)
        else { return [self] }
        var parts: [String] = []
        var lastEnd = startIndex
        for match in regex.matches(in: self, range: NSRange(startIndex..., in: self)) {
            guard let range = Range(match.range, in: self) else { continue }
            parts.append(String(self[lastEnd..<range.lowerBound]))
            lastEnd = range.upperBound
        }
        parts.append(String(self[lastEnd...]))
        return parts
    }
}

// MARK: - lyrics/BetterLyricsProvider.kt (55 lines)
//
// init { BetterLyrics.logger = { GlobalLog.append(Log.INFO, "BetterLyrics", it) } }
// (logger hook has no Swift counterpart in OTBetterLyrics; noted, not faked.)
struct OTBetterLyricsProvider: OTLyricsProvider {
    var name: String { "BetterLyrics" }
    func isEnabled(context: OTAppContext) -> Bool {
        context.defaults.object(forKey: PrefKey.enableBetterLyrics) as? Bool ?? true
    }
    func getLyrics(id: String, title: String, artist: String, album: String?,
                   duration: Int) async -> Result<String, Error> {
        await OTBetterLyrics.getLyrics(title: title, artist: artist, album: nil,
                                       durationSeconds: duration)
    }
    func getAllLyrics(id: String, title: String, artist: String, album: String?,
                      duration: Int, callback: @escaping (String) -> Void) async {
        await OTBetterLyrics.getAllLyrics(title: title, artist: artist, album: album,
                                          durationSeconds: duration, callback: callback)
    }
}

// MARK: - lyrics/KuGouLyricsProvider.kt (40 lines)
struct OTKuGouLyricsProvider: OTLyricsProvider {
    static let shared = OTKuGouLyricsProvider()
    var name: String { "Kugou" }
    func isEnabled(context: OTAppContext) -> Bool {
        context.defaults.object(forKey: PrefKey.enableKugou) as? Bool ?? true
    }
    func getLyrics(id: String, title: String, artist: String, album: String?,
                   duration: Int) async -> Result<String, Error> {
        await OTKuGou.getLyrics(title: title, artist: artist, duration: duration)
    }
    func getAllLyrics(id: String, title: String, artist: String, album: String?,
                      duration: Int, callback: @escaping (String) -> Void) async {
        try? await OTKuGou.getAllPossibleLyricsOptions(
            title: title, artist: artist, duration: duration, callback: callback)
    }
}

// MARK: - lyrics/LrcLibLyricsProvider.kt (40 lines)
struct OTLrcLibLyricsProvider: OTLyricsProvider {
    static let shared = OTLrcLibLyricsProvider()
    var name: String { "LrcLib" }
    func isEnabled(context: OTAppContext) -> Bool {
        context.defaults.object(forKey: PrefKey.enableLrclib) as? Bool ?? true
    }
    func getLyrics(id: String, title: String, artist: String, album: String?,
                   duration: Int) async -> Result<String, Error> {
        await OTLrcLib.getLyrics(title: title, artist: artist, duration: duration)
    }
    func getAllLyrics(id: String, title: String, artist: String, album: String?,
                      duration: Int, callback: @escaping (String) -> Void) async {
        // LrcLib.getAllLyrics(title, artist, duration, null, callback)
        try? await OTLrcLib.getAllLyrics(title: title, artist: artist,
                                         duration: duration, album: nil,
                                         callback: callback)
    }
}

// MARK: - lyrics/SimpMusicLyricsProvider.kt (42 lines)
struct OTSimpMusicLyricsProvider: OTLyricsProvider {
    static let shared = OTSimpMusicLyricsProvider()
    var name: String { "SimpMusic" }
    func isEnabled(context: OTAppContext) -> Bool {
        context.defaults.object(forKey: PrefKey.enableSimpMusicLyrics) as? Bool ?? true
    }
    func getLyrics(id: String, title: String, artist: String, album: String?,
                   duration: Int) async -> Result<String, Error> {
        await OTSimpMusicLyrics.getLyrics(videoId: id, duration: duration)
    }
    func getAllLyrics(id: String, title: String, artist: String, album: String?,
                      duration: Int, callback: @escaping (String) -> Void) async {
        await OTSimpMusicLyrics.getAllLyrics(videoId: id, duration: duration,
                                             callback: callback)
    }
}

// MARK: - lyrics/YouTubeSubtitleLyricsProvider.kt (37 lines)
struct OTYouTubeSubtitleLyricsProvider: OTLyricsProvider {
    static let shared = OTYouTubeSubtitleLyricsProvider()
    var name: String { "YouTube Subtitle" }
    func isEnabled(context: OTAppContext) -> Bool { true }
    // YouTube.transcript(id)
    func getLyrics(id: String, title: String, artist: String, album: String?,
                   duration: Int) async -> Result<String, Error> {
        do { return .success(try await InnerTube.shared.transcript(videoId: id)) }
        catch { return .failure(error) }
    }
    func getAllLyrics(id: String, title: String, artist: String, album: String?,
                      duration: Int, callback: @escaping (String) -> Void) async {
        if case .success(let lyrics) = await getLyrics(
            id: id, title: title, artist: artist, album: album, duration: duration) {
            callback(lyrics)
        }
    }
}

// MARK: - lyrics/LyricsOvhProvider.kt (59 lines)
struct OTLyricsOvhProvider: OTLyricsProvider {
    static let shared = OTLyricsOvhProvider()
    var name: String { "Lyrics.ovh" }
    func isEnabled(context: OTAppContext) -> Bool { true }

    func getLyrics(id: String, title: String, artist: String, album: String?,
                   duration: Int) async -> Result<String, Error> {
        do {
            if title.otIsBlank || artist.otIsBlank {
                throw OTLyricsError.illegalState("Missing title or artist")
            }
            let primaryArtist = artist
                .otSplitRegex("[,&]|feat\\.?", caseInsensitive: true)
                .first?.trimmingCharacters(in: .whitespaces) ?? ""
            var candidates: [String] = []
            for candidate in [artist.trimmingCharacters(in: .whitespaces), primaryArtist]
            where !candidate.otIsBlank && !candidates.contains(candidate) {
                candidates.append(candidate)
            }
            for a in candidates {
                let encA = OTLyricsHTTP.urlEncode(a).replacingOccurrences(of: "+", with: "%20")
                let encT = OTLyricsHTTP.urlEncode(title.trimmingCharacters(in: .whitespaces))
                    .replacingOccurrences(of: "+", with: "%20")
                let url = "https://api.lyrics.ovh/v1/\(encA)/\(encT)"
                if let body = await OTLyricsHTTP.get(
                    url, headers: ["User-Agent": "OpenTune-Android/3.1.28"], timeoutMs: 6000),
                   let json = OTLyricsHTTP.jsonObject(body) {
                    let lyrics = OTLyricsHTTP.optString(json, "lyrics")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !lyrics.isEmpty { return .success(lyrics) }
                }
            }
            throw OTLyricsError.illegalState("No Lyrics.ovh lyrics found")
        } catch {
            return .failure(error)
        }
    }
}

// MARK: - lyrics/MusixmatchLyricsProvider.kt (136 lines)
// NOTE: present in Android source, not in LyricsHelper.baseProviders.
final class OTMusixmatchLyricsProvider: OTLyricsProvider {
    static let shared = OTMusixmatchLyricsProvider()
    var name: String { "Musixmatch" }

    // @Volatile cachedToken / cachedTokenExpMs
    private var cachedToken = ""
    private var cachedTokenExpMs: Int64 = 0
    private let lock = NSLock()

    func isEnabled(context: OTAppContext) -> Bool { true }

    private func httpGet(_ urlStr: String, timeoutMs: Int = 5000) async -> String? {
        await OTLyricsHTTP.get(urlStr, headers: [
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
            "Cookie": "x-mxm-user-id=",
        ], timeoutMs: timeoutMs)
    }

    private func getToken() async -> String {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        lock.lock()
        let cached = cachedToken, exp = cachedTokenExpMs
        lock.unlock()
        if !cached.otIsBlank && now < exp { return cached }
        guard let raw = await httpGet(
            "https://apic-desktop.musixmatch.com/ws/1.1/token.get?app_id=web-desktop-app-v1.0",
            timeoutMs: 4500) else { return "" }
        let token = OTLyricsHTTP.optString(
            OTLyricsHTTP.optObject(
                OTLyricsHTTP.optObject(OTLyricsHTTP.jsonObject(raw), "message"), "body"),
            "user_token")
        if !token.otIsBlank && token.range(of: "UpgradeOnly", options: .caseInsensitive) == nil {
            lock.lock()
            cachedToken = token
            cachedTokenExpMs = now + 10 * 60 * 1000
            lock.unlock()
            return token
        }
        return ""
    }

    private func cleanTitle(_ t: String) -> String {
        t.otReplacingRegex(
            "\\([^)]*(official|video|audio|lyrics|lyric|hd|4k|visualizer|mv|remaster|live|feat\\.?[^)]*|ft\\.?[^)]*)[^)]*\\)",
            "", caseInsensitive: true)
            .otReplacingRegex(
                "\\[[^\\]]*(official|video|audio|lyrics|lyric|hd|4k|visualizer|mv|remaster|live)[^\\]]*\\]",
                "", caseInsensitive: true)
            .otReplacingRegex("\\s+", " ")
            .trimmingCharacters(in: .whitespaces)
    }

    private func cleanArtist(_ a: String) -> String {
        a.otReplacingRegex("\\s*-\\s*Topic$", "", caseInsensitive: true)
            .otSplitRegex("[,&]|feat\\.?|ft\\.?|\\sx\\s", caseInsensitive: true)
            .first?.trimmingCharacters(in: .whitespaces) ?? ""
    }

    func getLyrics(id: String, title: String, artist: String, album: String?,
                   duration: Int) async -> Result<String, Error> {
        do {
            let cleaned = cleanTitle(title)
            let t = cleaned.otIsBlank ? title.trimmingCharacters(in: .whitespaces) : cleaned
            if t.otIsBlank { throw OTLyricsError.illegalState("Missing title") }
            let a = cleanArtist(artist)
            let token = await getToken()
            if token.otIsBlank {
                throw OTLyricsError.illegalState("Musixmatch token unavailable")
            }
            let encToken = OTLyricsHTTP.urlEncode(token)
            let encTrack = OTLyricsHTTP.urlEncode(t)
            let encArtist = OTLyricsHTTP.urlEncode(a)
            let durParam = duration > 45 ? "&f_subtitle_length=\(duration)" : ""

            let subUrl = "https://apic-desktop.musixmatch.com/ws/1.1/matcher.subtitle.get"
                + "?format=json&app_id=web-desktop-app-v1.0&usertoken=\(encToken)"
                + "&q_track=\(encTrack)&q_artist=\(encArtist)&subtitle_format=lrc\(durParam)"
            if let subRaw = await httpGet(subUrl, timeoutMs: 5000), !subRaw.otIsBlank {
                let lrc = OTLyricsHTTP.optString(
                    OTLyricsHTTP.optObject(
                        OTLyricsHTTP.optObject(
                            OTLyricsHTTP.optObject(
                                OTLyricsHTTP.jsonObject(subRaw), "message"), "body"),
                        "subtitle"),
                    "subtitle_body").trimmingCharacters(in: .whitespacesAndNewlines)
                if !lrc.otIsBlank { return .success(lrc) }
            }

            let lyrUrl = "https://apic-desktop.musixmatch.com/ws/1.1/matcher.lyrics.get"
                + "?format=json&app_id=web-desktop-app-v1.0&usertoken=\(encToken)"
                + "&q_track=\(encTrack)&q_artist=\(encArtist)"
            if let lyrRaw = await httpGet(lyrUrl, timeoutMs: 4500), !lyrRaw.otIsBlank {
                let plain = OTLyricsHTTP.optString(
                    OTLyricsHTTP.optObject(
                        OTLyricsHTTP.optObject(
                            OTLyricsHTTP.optObject(
                                OTLyricsHTTP.jsonObject(lyrRaw), "message"), "body"),
                        "lyrics"),
                    "lyrics_body")
                    .otReplacingRegex(
                        "\\*+[\\s\\S]*This Lyrics is NOT for Commercial use[\\s\\S]*$",
                        "", caseInsensitive: true)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !plain.otIsBlank { return .success(plain) }
            }
            throw OTLyricsError.illegalState("No Musixmatch lyrics found")
        } catch {
            return .failure(error)
        }
    }
}

// MARK: - lyrics/NetEaseLyricsProvider.kt (70 lines)
struct OTNetEaseLyricsProvider: OTLyricsProvider {
    static let shared = OTNetEaseLyricsProvider()
    var name: String { "NetEase" }
    func isEnabled(context: OTAppContext) -> Bool { true }

    func getLyrics(id: String, title: String, artist: String, album: String?,
                   duration: Int) async -> Result<String, Error> {
        do {
            let kw = "\(title) \(artist)".trimmingCharacters(in: .whitespaces)
            if kw.isEmpty { throw OTLyricsError.illegalState("Empty query") }
            let searchUrl = "https://music.163.com/api/search/get?type=1&limit=3&s="
                + OTLyricsHTTP.urlEncode(kw)
            let searchJson = OTLyricsHTTP.jsonObject(try await fetchText(searchUrl))
            guard let songs = OTLyricsHTTP.optObject(searchJson, "result")?["songs"] as? [Any]
            else { throw OTLyricsError.illegalState("No NetEase songs found") }
            if songs.isEmpty { throw OTLyricsError.illegalState("No NetEase songs found") }

            for entry in songs {
                guard let song = entry as? [String: Any] else { continue }
                let songId = (song["id"] as? NSNumber)?.int64Value ?? -1
                if songId <= 0 { continue }
                let lrcUrl = "https://music.163.com/api/song/lyric?os=pc&id=\(songId)&lv=-1"
                let lrcJson = OTLyricsHTTP.jsonObject(try await fetchText(lrcUrl))
                let rawLrc = OTLyricsHTTP.optString(OTLyricsHTTP.optObject(lrcJson, "lrc"), "lyric")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if rawLrc.count >= 20 { return .success(rawLrc) }
            }
            throw OTLyricsError.illegalState("No NetEase lyrics found")
        } catch {
            return .failure(error)
        }
    }

    private func fetchText(_ urlStr: String) async throws -> String {
        guard let url = URL(string: urlStr) else {
            throw OTLyricsError.illegalArgument("Bad URL: \(urlStr)")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 6
        request.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? -1
        if !(200...299).contains(code) { throw OTLyricsError.http(code) }
        return String(data: data, encoding: .utf8) ?? ""
    }
}

// MARK: - lyrics/YouTubeLyricsProvider.kt (109 lines)
struct OTYouTubeLyricsProvider: OTLyricsProvider {
    static let shared = OTYouTubeLyricsProvider()
    var name: String { "YouTube Music" }
    func isEnabled(context: OTAppContext) -> Bool { true }

    private func fetchTimedLyricsFromBrowse(browseId: String) async -> String? {
        guard let url = URL(string: "https://music.youtube.com/youtubei/v1/browse?prettyPrint=false")
        else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 5
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("com.google.android.apps.youtube.music/7.16.53 (Linux; U; Android 14) gzip",
                         forHTTPHeaderField: "User-Agent")
        let payload: [String: Any] = [
            "browseId": browseId,
            "context": ["client": [
                "clientName": "ANDROID_MUSIC",
                "clientVersion": "7.16.53",
                "androidSdkVersion": 34,
                "hl": "en",
                "gl": "IN",
            ] as [String: Any]],
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return nil }
        // contents.elementRenderer.newElement.type.componentType.model
        //   .timedLyricsModel.lyricsData.timedLyricsData
        var node: [String: Any]? = OTLyricsHTTP.optObject(root, "contents")
        for key in ["elementRenderer", "newElement", "type", "componentType",
                    "model", "timedLyricsModel", "lyricsData"] {
            node = OTLyricsHTTP.optObject(node, key)
        }
        guard let timed = node?["timedLyricsData"] as? [Any] else { return nil }
        var sb = ""
        for entry in timed {
            guard let row = entry as? [String: Any],
                  let msString = OTLyricsHTTP.optObject(row, "cueRange")?["startTimeMilliseconds"] as? String,
                  let ms = Int64(msString) else { continue }
            let line = OTLyricsHTTP.optString(row, "lyricLine")
                .trimmingCharacters(in: .whitespaces)
            if line.otIsBlank { continue }
            let totalSec = Double(ms) / 1000.0
            let mm = Int(totalSec / 60)
            let ss = totalSec.truncatingRemainder(dividingBy: 60)
            if !sb.isEmpty { sb.append("\n") }
            sb.append(String(format: "[%02d:%05.2f] %@", mm, ss, line))
        }
        return sb.otIsBlank ? nil : sb
    }

    func getLyrics(id: String, title: String, artist: String, album: String?,
                   duration: Int) async -> Result<String, Error> {
        do {
            // YouTube.next(WatchEndpoint(videoId = id)).lyricsEndpoint
            let endpoints = try await InnerTube.shared.nextTabEndpoints(videoId: id)
            guard let endpoint = endpoints.lyrics else {
                throw OTLyricsError.illegalState("Lyrics endpoint not found")
            }
            if let timed = await fetchTimedLyricsFromBrowse(browseId: endpoint.browseId) {
                return .success(timed)
            }
            // YouTube.lyrics(endpoint)
            guard let lyrics = try await InnerTube.shared.lyrics(
                browseId: endpoint.browseId, params: endpoint.params) else {
                throw OTLyricsError.illegalState("Lyrics unavailable")
            }
            return .success(lyrics)
        } catch {
            return .failure(error)
        }
    }

    func getAllLyrics(id: String, title: String, artist: String, album: String?,
                      duration: Int, callback: @escaping (String) -> Void) async {
        if case .success(let lyrics) = await getLyrics(
            id: id, title: title, artist: artist, album: album, duration: duration) {
            callback(lyrics)
        }
    }
}

// MARK: - lyrics/LyricsHelper.kt (225 lines)

// data class LyricsResult(providerName, lyrics)
struct OTLyricsResult: Equatable {
    var providerName: String
    var lyrics: String
}

final class OTLyricsHelper {
    static let lyricsNotFound = "LYRICS_NOT_FOUND"   // LyricsEntity.LYRICS_NOT_FOUND
    private static let maxCacheSize = 3              // MAX_CACHE_SIZE
    private static let timestampRegex = try! NSRegularExpression(
        pattern: "\\[[0-9]{1,2}:[0-9]{2}(?:\\.[0-9]{1,3})?\\]")
    private static let invisibleCharsRegex = try! NSRegularExpression(
        pattern: "[\\u200B\\u200C\\u200D\\u2060\\u00AD]")

    private let context: OTAppContext
    private let isNetworkAvailable: () -> Bool

    // private val baseProviders = listOf(...) — EXACT order from Kotlin.
    // (MusixmatchLyricsProvider is deliberately absent, as in Kotlin.)
    private let baseProviders: [any OTLyricsProvider] = [
        OTYouTubeLyricsProvider.shared,
        OTSimpMusicLyricsProvider.shared,
        OTBetterLyricsProvider(),
        OTLrcLibLyricsProvider.shared,
        OTKuGouLyricsProvider.shared,
        OTNetEaseLyricsProvider.shared,
        OTLyricsOvhProvider.shared,
        OTYouTubeSubtitleLyricsProvider.shared,
    ]

    // private val cache = LruCache<String, List<LyricsResult>>(MAX_CACHE_SIZE)
    private var cache: [String: [OTLyricsResult]] = [:]
    private var cacheOrder: [String] = []   // LRU eviction order
    private let lock = NSLock()
    private var currentLyricsTask: Task<Void, Never>?

    init(context: OTAppContext = .shared,
         isNetworkAvailable: (() -> Bool)? = nil) {
        self.context = context
        self.isNetworkAvailable = isNetworkAvailable ?? { context.isInternetConnected() }
    }

    private func cacheGet(_ key: String) -> [OTLyricsResult]? {
        lock.lock(); defer { lock.unlock() }
        guard let value = cache[key] else { return nil }
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)
        return value
    }
    private func cachePut(_ key: String, _ value: [OTLyricsResult]) {
        lock.lock(); defer { lock.unlock() }
        cache[key] = value
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)
        while cache.count > Self.maxCacheSize, let oldest = cacheOrder.first {
            cacheOrder.removeFirst()
            cache.removeValue(forKey: oldest)
        }
    }

    // suspend fun getLyrics(mediaMetadata, preferredProviderOnly = false): String
    func getLyrics(_ mediaMetadata: OTDBMediaMetadata,
                   preferredProviderOnly: Bool = false) async -> String {
        currentLyricsTask?.cancel()

        if let cached = cacheGet(mediaMetadata.id)?.first {
            return cached.lyrics
        }

        let networkAvailable = isNetworkAvailable()
        if !networkAvailable {
            return Self.lyricsNotFound
        }

        let ordered = orderedProviders()
        let providers = preferredProviderOnly ? Array(ordered.prefix(1)) : ordered
        for provider in providers where provider.isEnabled(context: context) {
            let result = await provider.getLyrics(
                id: mediaMetadata.id,
                title: mediaMetadata.title,
                artist: mediaMetadata.artists.map(\.name).joined(separator: ", "),
                album: mediaMetadata.album?.title,
                duration: mediaMetadata.duration)
            if case .success(let lyrics) = result, isMeaningfulLyrics(lyrics) {
                return lyrics
            }
            // onFailure { reportException(it) } — no-op sink on iOS
        }
        return Self.lyricsNotFound
    }

    // suspend fun getAllLyrics(mediaId, songTitle, songArtists, songAlbum,
    //                          duration, callback: (LyricsResult) -> Unit)
    func getAllLyrics(mediaId: String, songTitle: String, songArtists: String,
                      songAlbum: String?, duration: Int,
                      callback: @escaping (OTLyricsResult) -> Void) async {
        currentLyricsTask?.cancel()

        let cacheKey = "\(songArtists)-\(songTitle)".replacingOccurrences(of: " ", with: "")
        if let results = cacheGet(cacheKey) {
            results.forEach(callback)
            return
        }

        if !isNetworkAvailable() { return }

        final class ResultBox { var all: [OTLyricsResult] = [] }
        let resultBox = ResultBox()
        let providers = orderedProviders()
        let task = Task { [weak self] in
            guard let self else { return }
            for provider in providers where provider.isEnabled(context: self.context) {
                await provider.getAllLyrics(
                    id: mediaId, title: songTitle, artist: songArtists,
                    album: songAlbum, duration: duration
                ) { lyrics in
                    if !self.isMeaningfulLyrics(lyrics) { return }
                    let result = OTLyricsResult(providerName: provider.name, lyrics: lyrics)
                    resultBox.all.append(result)
                    callback(result)
                }
            }
            self.cachePut(cacheKey, resultBox.all)
        }
        currentLyricsTask = task
        await task.value   // currentLyricsJob?.join()
    }

    // private fun PreferredLyricsProvider.toLyricsProvider(): LyricsProvider
    private func toLyricsProvider(_ preferred: OTDBPreferredLyricsProvider) -> any OTLyricsProvider {
        switch preferred {
        case .lrclib: return OTLrcLibLyricsProvider.shared
        case .kugou: return OTKuGouLyricsProvider.shared
        case .betterLyrics: return OTBetterLyricsProvider()
        case .simpmusic: return OTSimpMusicLyricsProvider.shared
        }
    }

    // private suspend fun orderedProviders(): List<LyricsProvider>
    private func orderedProviders() -> [any OTLyricsProvider] {
        let savedOrder = context.defaults.string(forKey: PrefKey.lyricsProviderOrder)?
            .split(separator: ",")
            .compactMap { OTDBPreferredLyricsProvider(rawValue: String($0)) }
            .map { toLyricsProvider($0) }

        if let savedOrder, !savedOrder.isEmpty {
            var allProviders = savedOrder
            for enumProvider in OTDBPreferredLyricsProvider.allCases {
                let provider = toLyricsProvider(enumProvider)
                if !allProviders.contains(where: { $0.name == provider.name }) {
                    allProviders.append(provider)
                }
            }
            return allProviders
        }

        // PreferredLyricsProviderKey = "lyricsProvider", default LRCLIB
        let preferred = context.defaults.string(forKey: "lyricsProvider")
            .toEnum(OTDBPreferredLyricsProvider.lrclib)
        let first = toLyricsProvider(preferred)
        return [first] + baseProviders.filter { $0.name != first.name }
    }

    // private fun isMeaningfulLyrics(lyrics: String): Boolean
    func isMeaningfulLyrics(_ lyrics: String) -> Bool {
        func strip(_ s: String, _ regex: NSRegularExpression) -> String {
            regex.stringByReplacingMatches(
                in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
        }
        func trim(_ s: String) -> String {
            s.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines
                .union(CharacterSet(charactersIn: "\u{00A0}")))
        }
        let normalized = trim(strip(
            lyrics.replacingOccurrences(of: "\u{FEFF}", with: ""),
            Self.invisibleCharsRegex))
        if normalized.isEmpty { return false }
        if normalized == Self.lyricsNotFound { return false }

        let remaining = trim(strip(strip(normalized, Self.timestampRegex),
                                   Self.invisibleCharsRegex))
        return remaining.contains { !$0.isWhitespace && $0 != "\u{00A0}" }
    }

    // fun cancelCurrentLyricsJob()
    func cancelCurrentLyricsJob() {
        currentLyricsTask?.cancel()
        currentLyricsTask = nil
    }
}

// MARK: - lyrics/LyricsUtils.kt (443 lines)

// data class LyricsRomanizationPreferences(romanizeJapanese, romanizeKorean)
struct OTLyricsRomanizationPreferences {
    var romanizeJapanese: Bool
    var romanizeKorean: Bool
    var isEnabled: Bool { romanizeJapanese || romanizeKorean }
}

enum OTLyricsUtils {
    // val LINE_REGEX = "((\[\d\d:\d\d\.\d{2,3}\] ?)+)(.+)".toRegex()
    static let lineRegex = try! NSRegularExpression(
        pattern: #"((\[\d\d:\d\d\.\d{2,3}\] ?)+)(.+)"#)
    // val TIME_REGEX = "\[(\d\d):(\d\d)\.(\d{2,3})\]".toRegex()
    static let timeRegex = try! NSRegularExpression(
        pattern: #"\[(\d\d):(\d\d)\.(\d{2,3})\]"#)

    private static let kanaRomajiMap: [String: String] = [
        "キャ": "kya",
        "キュ": "kyu",
        "キョ": "kyo",
        "シャ": "sha",
        "シュ": "shu",
        "ショ": "sho",
        "チャ": "cha",
        "チュ": "chu",
        "チョ": "cho",
        "ニャ": "nya",
        "ニュ": "nyu",
        "ニョ": "nyo",
        "ヒャ": "hya",
        "ヒュ": "hyu",
        "ヒョ": "hyo",
        "ミャ": "mya",
        "ミュ": "myu",
        "ミョ": "myo",
        "リャ": "rya",
        "リュ": "ryu",
        "リョ": "ryo",
        "ギャ": "gya",
        "ギュ": "gyu",
        "ギョ": "gyo",
        "ジャ": "ja",
        "ジュ": "ju",
        "ジョ": "jo",
        "ヂャ": "ja",
        "ヂュ": "ju",
        "ヂョ": "jo",
        "ビャ": "bya",
        "ビュ": "byu",
        "ビョ": "byo",
        "ピャ": "pya",
        "ピュ": "pyu",
        "ピョ": "pyo",
        "ア": "a",
        "イ": "i",
        "ウ": "u",
        "エ": "e",
        "オ": "o",
        "カ": "ka",
        "キ": "ki",
        "ク": "ku",
        "ケ": "ke",
        "コ": "ko",
        "サ": "sa",
        "シ": "shi",
        "ス": "su",
        "セ": "se",
        "ソ": "so",
        "タ": "ta",
        "チ": "chi",
        "ツ": "tsu",
        "テ": "te",
        "ト": "to",
        "ナ": "na",
        "ニ": "ni",
        "ヌ": "nu",
        "ネ": "ne",
        "ノ": "no",
        "ハ": "ha",
        "ヒ": "hi",
        "フ": "fu",
        "ヘ": "he",
        "ホ": "ho",
        "マ": "ma",
        "ミ": "mi",
        "ム": "mu",
        "メ": "me",
        "モ": "mo",
        "ヤ": "ya",
        "ユ": "yu",
        "ヨ": "yo",
        "ラ": "ra",
        "リ": "ri",
        "ル": "ru",
        "レ": "re",
        "ロ": "ro",
        "ワ": "wa",
        "ヲ": "o",
        "ン": "n",
        "ガ": "ga",
        "ギ": "gi",
        "グ": "gu",
        "ゲ": "ge",
        "ゴ": "go",
        "ザ": "za",
        "ジ": "ji",
        "ズ": "zu",
        "ゼ": "ze",
        "ゾ": "zo",
        "ダ": "da",
        "ヂ": "ji",
        "ヅ": "zu",
        "デ": "de",
        "ド": "do",
        "バ": "ba",
        "ビ": "bi",
        "ブ": "bu",
        "ベ": "be",
        "ボ": "bo",
        "パ": "pa",
        "ピ": "pi",
        "プ": "pu",
        "ペ": "pe",
        "ポ": "po",
        "ー": ""
    ]

    private static let hangulChoMap: [String: String] = [
        "ᄀ": "g",
        "ᄁ": "kk",
        "ᄂ": "n",
        "ᄃ": "d",
        "ᄄ": "tt",
        "ᄅ": "r",
        "ᄆ": "m",
        "ᄇ": "b",
        "ᄈ": "pp",
        "ᄉ": "s",
        "ᄊ": "ss",
        "ᄋ": "",
        "ᄌ": "j",
        "ᄍ": "jj",
        "ᄎ": "ch",
        "ᄏ": "k",
        "ᄐ": "t",
        "ᄑ": "p",
        "ᄒ": "h"
    ]
    private static let hangulJungMap: [String: String] = [
        "ᅡ": "a",
        "ᅢ": "ae",
        "ᅣ": "ya",
        "ᅤ": "yae",
        "ᅥ": "eo",
        "ᅦ": "e",
        "ᅧ": "yeo",
        "ᅨ": "ye",
        "ᅩ": "o",
        "ᅪ": "wa",
        "ᅫ": "wae",
        "ᅬ": "oe",
        "ᅭ": "yo",
        "ᅮ": "u",
        "ᅯ": "wo",
        "ᅰ": "we",
        "ᅱ": "wi",
        "ᅲ": "yu",
        "ᅳ": "eu",
        "ᅴ": "eui",
        "ᅵ": "i"
    ]
    private static let hangulJongMap: [String: String] = [
        "ᆨ": "k",
        "ᆨᄋ": "g",
        "ᆨᄂ": "ngn",
        "ᆨᄅ": "ngn",
        "ᆨᄆ": "ngm",
        "ᆨᄒ": "kh",
        "ᆩ": "kk",
        "ᆩᄋ": "kg",
        "ᆩᄂ": "ngn",
        "ᆩᄅ": "ngn",
        "ᆩᄆ": "ngm",
        "ᆩᄒ": "kh",
        "ᆪ": "k",
        "ᆪᄋ": "ks",
        "ᆪᄂ": "ngn",
        "ᆪᄅ": "ngn",
        "ᆪᄆ": "ngm",
        "ᆪᄒ": "kch",
        "ᆫ": "n",
        "ᆫᄅ": "ll",
        "ᆬ": "n",
        "ᆬᄋ": "nj",
        "ᆬᄂ": "nn",
        "ᆬᄅ": "nn",
        "ᆬᄆ": "nm",
        "ᆬㅎ": "nch",
        "ᆭ": "n",
        "ᆭᄋ": "nh",
        "ᆭᄅ": "nn",
        "ᆮ": "t",
        "ᆮᄋ": "d",
        "ᆮᄂ": "nn",
        "ᆮᄅ": "nn",
        "ᆮᄆ": "nm",
        "ᆮᄒ": "th",
        "ᆯ": "l",
        "ᆯᄋ": "r",
        "ᆯᄂ": "ll",
        "ᆯᄅ": "ll",
        "ᆰ": "k",
        "ᆰᄋ": "lg",
        "ᆰᄂ": "ngn",
        "ᆰᄅ": "ngn",
        "ᆰᄆ": "ngm",
        "ᆰᄒ": "lkh",
        "ᆱ": "m",
        "ᆱᄋ": "lm",
        "ᆱᄂ": "mn",
        "ᆱᄅ": "mn",
        "ᆱᄆ": "mm",
        "ᆱᄒ": "lmh",
        "ᆲ": "p",
        "ᆲᄋ": "lb",
        "ᆲᄂ": "mn",
        "ᆲᄅ": "mn",
        "ᆲᄆ": "mm",
        "ᆲᄒ": "lph",
        "ᆳ": "t",
        "ᆳᄋ": "ls",
        "ᆳᄂ": "nn",
        "ᆳᄅ": "nn",
        "ᆳᄆ": "nm",
        "ᆳᄒ": "lsh",
        "ᆴ": "t",
        "ᆴᄋ": "lt",
        "ᆴᄂ": "nn",
        "ᆴᄅ": "nn",
        "ᆴᄆ": "nm",
        "ᆴᄒ": "lth",
        "ᆵ": "p",
        "ᆵᄋ": "lp",
        "ᆵᄂ": "mn",
        "ᆵᄅ": "mn",
        "ᆵᄆ": "mm",
        "ᆵᄒ": "lph",
        "ᆶ": "l",
        "ᆶᄋ": "lh",
        "ᆶᄂ": "ll",
        "ᆶᄅ": "ll",
        "ᆶᄆ": "lm",
        "ᆶᄒ": "lh",
        "ᆷ": "m",
        "ᆷᄅ": "mn",
        "ᆸ": "p",
        "ᆸᄋ": "b",
        "ᆸᄂ": "mn",
        "ᆸᄅ": "mn",
        "ᆸᄆ": "mm",
        "ᆸᄒ": "ph",
        "ᆹ": "p",
        "ᆹᄋ": "ps",
        "ᆹᄂ": "mn",
        "ᆹᄅ": "mn",
        "ᆹᄆ": "mm",
        "ᆹᄒ": "psh",
        "ᆺ": "t",
        "ᆺᄋ": "s",
        "ᆺᄂ": "nn",
        "ᆺᄅ": "nn",
        "ᆺᄆ": "nm",
        "ᆺᄒ": "sh",
        "ᆻ": "t",
        "ᆻᄋ": "ss",
        "ᆻᄂ": "tn",
        "ᆻᄅ": "tn",
        "ᆻᄆ": "nm",
        "ᆻᄒ": "th",
        "ᆼ": "ng",
        "ᆽ": "t",
        "ᆽᄋ": "j",
        "ᆽᄂ": "nn",
        "ᆽᄅ": "nn",
        "ᆽᄆ": "nm",
        "ᆽᄒ": "ch",
        "ᆾ": "t",
        "ᆾᄋ": "ch",
        "ᆾᄂ": "nn",
        "ᆾᄅ": "nn",
        "ᆾᄆ": "nm",
        "ᆾᄒ": "ch",
        "ᆿ": "k",
        "ᆿᄋ": "k",
        "ᆿᄂ": "ngn",
        "ᆿᄅ": "ngn",
        "ᆿᄆ": "ngm",
        "ᆿᄒ": "kh",
        "ᇀ": "t",
        "ᇀᄋ": "t",
        "ᇀᄂ": "nn",
        "ᇀᄅ": "nn",
        "ᇀᄆ": "nm",
        "ᇀᄒ": "th",
        "ᇁ": "p",
        "ᇁᄋ": "p",
        "ᇁᄂ": "mn",
        "ᇁᄅ": "mn",
        "ᇁᄆ": "mm",
        "ᇁᄒ": "ph",
        "ᇂ": "t",
        "ᇂᄋ": "h",
        "ᇂᄂ": "nn",
        "ᇂᄅ": "nn",
        "ᇂᄆ": "mm",
        "ᇂᄒ": "t",
        "ᇂᄀ": "k"
    ]
}

extension OTLyricsUtils {
    // fun isTtml(lyrics: String): Boolean
    static func isTtml(_ lyrics: String) -> Bool {
        let trimmed = lyrics.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.hasPrefix("<") { return false }
        return trimmed.range(of: "<tt", options: .caseInsensitive) != nil
            || trimmed.range(of: "http://www.w3.org/ns/ttml",
                             options: .caseInsensitive) != nil
    }

    // fun parseTtml(lyrics, durationSeconds = null): List<LyricsEntry>
    // TTMLParser.parseTTML is the :betterlyrics port (OTTtmlParser).
    static func parseTtml(_ lyrics: String, durationSeconds: Int? = nil) -> [OTLyricsEntry] {
        let parsedLines = OTTtmlParser.parseTTML(lyrics)
        if parsedLines.isEmpty { return [] }
        let scale = 1.0
        return parsedLines.map { line in
            let words = line.words
                .filter { !$0.text.isEmpty }
                .map { word in
                    OTWordTimestamp(text: word.text,
                                    startTime: word.startTime * scale,
                                    endTime: word.endTime * scale,
                                    isBackground: word.isBackground)
                }
            return OTLyricsEntry(
                time: Int64(line.startTime * scale * 1000.0),
                text: line.text,
                words: words.isEmpty ? nil : words,
                agent: line.agent)
        }.sorted()
    }

    // fun parseLyrics(lyrics: String): List<LyricsEntry>
    static func parseLyrics(_ lyrics: String) -> [OTLyricsEntry] {
        var result: [OTLyricsEntry] = []
        for line in lyrics.components(separatedBy: "\n") {
            if let entries = parseLine(line) {
                result.append(contentsOf: entries)
            }
        }
        return result.sorted()
    }

    // private fun parseLine(line: String): List<LyricsEntry>?
    private static func parseLine(_ line: String) -> [OTLyricsEntry]? {
        if line.isEmpty { return nil }
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let ns = trimmed as NSString
        guard let match = lineRegex.firstMatch(
                in: trimmed, range: NSRange(location: 0, length: ns.length)),
              match.range.location == 0, match.range.length == ns.length
        else { return nil }
        let times = ns.substring(with: match.range(at: 1))
        let text = ns.substring(with: match.range(at: 3))
        let timesNs = times as NSString
        return timeRegex.matches(
            in: times, range: NSRange(location: 0, length: timesNs.length)
        ).map { timeMatch in
            let min = Int64(timesNs.substring(with: timeMatch.range(at: 1))) ?? 0
            let sec = Int64(timesNs.substring(with: timeMatch.range(at: 2))) ?? 0
            let milString = timesNs.substring(with: timeMatch.range(at: 3))
            var mil = Int64(milString) ?? 0
            if milString.count == 2 { mil *= 10 }
            // DateUtils.MINUTE_IN_MILLIS=60000, SECOND_IN_MILLIS=1000
            let time = min * 60_000 + sec * 1_000 + mil
            return OTLyricsEntry(time: time, text: text)
        }
    }

    // fun findCurrentLineIndex(lines, position, leadMs = 300): Int
    static func findCurrentLineIndex(lines: [OTLyricsEntry], position: Int64,
                                     leadMs: Int64 = 300) -> Int {
        if lines.isEmpty { return -1 }
        let target = position + leadMs
        var low = 0
        var high = lines.count - 1
        while low <= high {
            let mid = (low + high) >> 1   // (low + high).ushr(1)
            let midTime = lines[mid].time
            if midTime < target {
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return min(max(high, 0), lines.count - 1)
    }

    // fun katakanaToRomaji(katakana: String?): String
    static func katakanaToRomaji(_ katakana: String?) -> String {
        katakanaToRomaji(katakana, nextKatakana: nil, handleSokuon: false)
    }

    // fun katakanaToRomaji(katakana: String?, nextKatakana: String? = null): String
    static func katakanaToRomaji(_ katakana: String?, nextKatakana: String?) -> String {
        katakanaToRomaji(katakana, nextKatakana: nextKatakana, handleSokuon: true)
    }

    private static func katakanaToRomaji(_ katakana: String?, nextKatakana: String?,
                                         handleSokuon: Bool) -> String {
        guard let katakana, !katakana.isEmpty else { return "" }
        let chars = Array(katakana)
        var romaji = ""
        var i = 0
        let n = chars.count
        while i < n {
            var consumed = false
            // Prioritize 2-character sequences (e.g. キャ before キ)
            if i + 1 < n {
                let twoChar = String(chars[i...(i + 1)])
                if let mapped = kanaRomajiMap[twoChar] {
                    romaji += mapped
                    i += 2
                    consumed = true
                }
            }
            // Handle sokuon (ッ) - gemination (2-arg overload only, as Kotlin)
            if handleSokuon, !consumed, chars[i] == "ッ" {
                if let nextChar = nextKatakana?.first {
                    let nextRomaji = kanaRomajiMap[String(nextChar)]?.first
                        .map(String.init) ?? String(nextChar)
                    romaji += nextRomaji.lowercased()
                        .trimmingCharacters(in: .whitespaces)
                }
                i += 1
                consumed = true
            }
            if !consumed {
                let oneChar = String(chars[i])
                romaji += kanaRomajiMap[oneChar] ?? oneChar
                i += 1
            }
        }
        return romaji.lowercased()
    }

    // suspend fun romanizeJapanese(text: String): String
    // Kuromoji Tokenizer -> CFStringTokenizer word segmentation; token
    // "reading" (katakana) has no iOS equivalent, so surface is used —
    // katakana input romanizes identically, kanji stays kanji (documented).
    static func romanizeJapanese(_ text: String) async -> String {
        let tokens = tokenizeJapanese(text)
        let romanizedTokens = tokens.enumerated().map { index, token in
            let currentReading = token
            let nextTokenReading = index + 1 < tokens.count ? tokens[index + 1] : nil
            return katakanaToRomaji(currentReading, nextKatakana: nextTokenReading)
        }
        return romanizedTokens.joined(separator: " ")
    }

    private static func tokenizeJapanese(_ text: String) -> [String] {
        let cfText = text as CFString
        let tokenizer = CFStringTokenizerCreate(
            kCFAllocatorDefault, cfText,
            CFRange(location: 0, length: CFStringGetLength(cfText)),
            kCFStringTokenizerUnitWord,
            Locale(identifier: "ja") as CFLocale)
        var tokens: [String] = []
        var tokenType = CFStringTokenizerAdvanceToNextToken(tokenizer)
        while tokenType != [] {
            let range = CFStringTokenizerGetCurrentTokenRange(tokenizer)
            if range.length > 0,
               let token = CFStringCreateWithSubstring(kCFAllocatorDefault, cfText, range) {
                tokens.append(token as String)
            }
            tokenType = CFStringTokenizerAdvanceToNextToken(tokenizer)
        }
        return tokens.isEmpty ? [text] : tokens
    }

    // suspend fun romanizeKorean(text: String): String
    static func romanizeKorean(_ text: String) async -> String {
        var romaja = ""
        var prevFinal: String?

        for char in text {
            let scalars = Array(char.unicodeScalars)
            if scalars.count == 1, (0xAC00...0xD7A3).contains(scalars[0].value) {
                let syllableIndex = Int(scalars[0].value) - 0xAC00
                let choIndex = syllableIndex / (21 * 28)
                let jungIndex = (syllableIndex % (21 * 28)) / 28
                let jongIndex = syllableIndex % 28

                let choChar = String(UnicodeScalar(0x1100 + choIndex)!)
                let jungChar = String(UnicodeScalar(0x1161 + jungIndex)!)
                let jongChar = jongIndex == 0
                    ? nil : String(UnicodeScalar(0x11A7 + jongIndex)!)

                if let prevFinal {
                    let contextKey = prevFinal + choChar
                    romaja += hangulJongMap[contextKey]
                        ?? hangulJongMap[prevFinal] ?? prevFinal
                }
                romaja += hangulChoMap[choChar] ?? choChar
                romaja += hangulJungMap[jungChar] ?? jungChar
                prevFinal = jongChar
            } else {
                if let prevFinal {
                    romaja += hangulJongMap[prevFinal] ?? prevFinal
                    prevFinal = nil
                }
                romaja.append(char)
            }
        }
        if let prevFinal {
            romaja += hangulJongMap[prevFinal] ?? prevFinal
        }
        return romaja
    }

    // fun isJapanese(text: String): Boolean
    static func isJapanese(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x3040...0x309F).contains(scalar.value)      // Hiragana
                || (0x30A0...0x30FF).contains(scalar.value) // Katakana
                || (0x4E00...0x9FFF).contains(scalar.value) // CJK / Kanji
        }
    }

    // fun isKorean(text: String): Boolean
    static func isKorean(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) }
    }

    // fun isChinese(text: String): Boolean
    static func isChinese(_ text: String) -> Bool {
        if text.isEmpty { return false }
        let scalars = Array(text.unicodeScalars)
        let cjkCount = scalars.filter { (0x4E00...0x9FFF).contains($0.value) }.count
        let kanaCount = scalars.filter {
            (0x3040...0x309F).contains($0.value) || (0x30A0...0x30FF).contains($0.value)
        }.count
        // Kotlin divides by text.length (UTF-16 units); scalars approx. that
        // for BMP text, which all CJK/kana are.
        return cjkCount > 0 && (Double(kanaCount) / Double(text.utf16.count)) < 0.1
    }
}

// MARK: - lyrics/HinglishTransliterator.kt (312 lines)

enum OTHinglishTransliterator {
    private static let devanagariRegex = try! NSRegularExpression(pattern: "[\\u0900-\\u097F]")
    private static let urduRegex = try! NSRegularExpression(
        pattern: "[\\u0600-\\u06FF\\u0750-\\u077F\\uFB50-\\uFDFF\\uFE70-\\uFEFF]")
    private static let gurmukhiRegex = try! NSRegularExpression(pattern: "[\\u0A00-\\u0A7F]")
    private static let lrcPrefixRegex = try! NSRegularExpression(
        pattern: #"^((?:\[\d{1,2}:\d{2}(?:[.:]\d{1,3})?\]\s*)+)(.*)$"#)
    private static let metaLineRegex = try! NSRegularExpression(
        pattern: #"^\[[a-z]{1,4}:.*]$"#, options: [.caseInsensitive])
    private static let inlineTimestampRegex = try! NSRegularExpression(
        pattern: #"<\d{1,2}:\d{2}(?:[.:]\d{1,3})?>"#)
    private static let combiningMarksRegex = try! NSRegularExpression(
        pattern: "[\\u0300-\\u036F]")

    private static func contains(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    // fun hasIndicOrUrduScript(text: String?): Boolean
    static func hasIndicOrUrduScript(_ text: String?) -> Bool {
        guard let text, !text.isEmpty else { return false }
        return contains(devanagariRegex, text)
            || contains(urduRegex, text)
            || contains(gurmukhiRegex, text)
    }

    // private data class ParsedLine(prefix, body, isMeta)
    private struct ParsedLine {
        var prefix: String
        var body: String
        var isMeta: Bool
    }

    // suspend fun transliterate(rawText: String): String
    static func transliterate(_ rawText: String) async -> String {
        if rawText.otIsBlank { return rawText }

        var parsedLines: [ParsedLine] = rawText.components(separatedBy: "\n").map { rawLine in
            let ns = rawLine as NSString
            if let match = lrcPrefixRegex.firstMatch(
                in: rawLine, range: NSRange(location: 0, length: ns.length)),
               match.range.length == ns.length {
                return ParsedLine(prefix: ns.substring(with: match.range(at: 1)),
                                  body: ns.substring(with: match.range(at: 2)),
                                  isMeta: false)
            }
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if metaLineRegex.firstMatch(
                in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)) != nil {
                return ParsedLine(prefix: rawLine, body: "", isMeta: true)
            }
            return ParsedLine(prefix: "", body: rawLine, isMeta: false)
        }

        var targetIndices: [Int] = []
        var hasDevanagari = false
        var hasUrdu = false
        var hasGurmukhi = false

        for (idx, entry) in parsedLines.enumerated()
        where !entry.isMeta && !entry.body.isEmpty && hasIndicOrUrduScript(entry.body) {
            if contains(devanagariRegex, entry.body) { hasDevanagari = true }
            if contains(urduRegex, entry.body) { hasUrdu = true }
            if contains(gurmukhiRegex, entry.body) { hasGurmukhi = true }
            targetIndices.append(idx)
        }

        if targetIndices.isEmpty { return rawText }

        let sourceLang: String
        if hasGurmukhi { sourceLang = "pa" }
        else if hasDevanagari { sourceLang = "hi" }
        else if hasUrdu { sourceLang = "ur" }
        else { sourceLang = "auto" }

        var start = 0
        while start < targetIndices.count {
            let batchIndices = Array(
                targetIndices[start..<min(start + 25, targetIndices.count)])
            let batchBodies = batchIndices.map { idx in
                inlineTimestampRegex.stringByReplacingMatches(
                    in: parsedLines[idx].body,
                    range: NSRange(parsedLines[idx].body.startIndex...,
                                   in: parsedLines[idx].body),
                    withTemplate: "")
                    .trimmingCharacters(in: .whitespaces)
            }
            let remoteRomanized = await fetchGoogleRomanization(
                lines: batchBodies, sourceLang: sourceLang)

            for (pos, lineIdx) in batchIndices.enumerated() {
                let origBody = parsedLines[lineIdx].body
                var romLine: String? = (remoteRomanized?.indices.contains(pos) == true)
                    ? remoteRomanized![pos] : nil
                if romLine == nil || romLine!.otIsBlank || hasIndicOrUrduScript(romLine) {
                    if contains(gurmukhiRegex, origBody) {
                        romLine = offlineGurmukhiToHinglish(origBody)
                    } else if contains(devanagariRegex, origBody) {
                        romLine = offlineDevanagariToHinglish(origBody)
                    } else {
                        romLine = offlineUrduToHinglish(origBody)
                    }
                }
                parsedLines[lineIdx].body = cleanLine(romLine ?? "")
            }
            start += 25
        }

        return parsedLines.map { p in
            p.isMeta ? p.prefix : "\(p.prefix)\(p.body)"
        }.joined(separator: "\n")
    }

    // private fun fetchGoogleRomanization(lines, sourceLang): List<String>?
    private static func fetchGoogleRomanization(lines: [String],
                                                 sourceLang: String) async -> [String]? {
        if lines.isEmpty { return [] }
        let joined = lines.joined(separator: "\n")
        let encoded = OTLyricsHTTP.urlEncode(joined)
        let urlString = "https://translate.googleapis.com/translate_a/single"
            + "?client=gtx&sl=\(sourceLang)&tl=en&dt=rm&q=\(encoded)"
        guard let body = await OTLyricsHTTP.get(
                urlString, headers: ["User-Agent": "Mozilla/5.0"], timeoutMs: 7000),
              let root = (try? JSONSerialization.jsonObject(
                with: Data(body.utf8))) as? [Any],
              let segments = root.first as? [Any] else { return nil }
        var combined = ""
        for entry in segments {
            guard let seg = entry as? [Any] else { continue }
            func optString(_ i: Int) -> String {
                seg.indices.contains(i) ? (seg[i] as? String ?? "") : ""
            }
            let rom = !optString(3).otIsBlank ? optString(3)
                : !optString(2).otIsBlank ? optString(2)
                : optString(0)
            combined += rom
        }
        let split = combined.components(separatedBy: "\n")
        return split.count == lines.count ? split : nil
    }

    // private fun normalizeToPlainHinglish(input: String): String
    private static func normalizeToPlainHinglish(_ input: String) -> String {
        var pre = input
        let replacements: [(String, String)] = [
            ("ḵẖ", "kh"), ("ḴH̱", "Kh"),
            ("ā", "a"), ("Ā", "A"), ("ī", "i"), ("Ī", "I"),
            ("ū", "u"), ("Ū", "U"), ("ē", "e"), ("Ē", "E"),
            ("ō", "o"), ("Ō", "O"),
            ("ś", "sh"), ("Ś", "Sh"), ("ṣ", "sh"), ("Ṣ", "Sh"),
            ("ṛ", "r"), ("Ṛ", "R"), ("ṭ", "t"), ("Ṭ", "T"),
            ("ḍ", "d"), ("Ḍ", "D"),
            ("ḻ", "l"), ("Ḷ", "L"), ("ḥ", "h"), ("Ḥ", "H"),
            ("ġ", "gh"), ("Ġ", "Gh"), ("ẓ", "z"), ("Ẓ", "Z"),
        ]
        for (from, to) in replacements {
            pre = pre.replacingOccurrences(of: from, with: to)
        }
        pre = pre.otReplacingRegex("[ṇṅñṁṃ]", "n")
        pre = pre.otReplacingRegex("[ṆṄÑṀṂ]", "N")
        // Normalizer.normalize(pre, NFKD).replace(combiningMarksRegex, "")
        let decomposed = pre.decomposedStringWithCompatibilityMapping
        return combiningMarksRegex.stringByReplacingMatches(
            in: decomposed, range: NSRange(decomposed.startIndex..., in: decomposed),
            withTemplate: "")
    }

    // private fun cleanLine(input: String): String
    private static func cleanLine(_ input: String) -> String {
        let t = normalizeToPlainHinglish(input)
            .otReplacingRegex("\\s+", " ")
            .trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return "" }
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    private static let devaConsonants: [Character: String] = [
        "क": "k",
        "ख": "kh",
        "ग": "g",
        "घ": "gh",
        "ङ": "ng",
        "च": "ch",
        "छ": "chh",
        "ज": "j",
        "झ": "jh",
        "ञ": "ny",
        "ट": "t",
        "ठ": "th",
        "ड": "d",
        "ढ": "dh",
        "ण": "n",
        "त": "t",
        "थ": "th",
        "द": "d",
        "ध": "dh",
        "न": "n",
        "प": "p",
        "फ": "ph",
        "ब": "b",
        "भ": "bh",
        "म": "m",
        "य": "y",
        "र": "r",
        "ल": "l",
        "व": "v",
        "श": "sh",
        "ष": "sh",
        "स": "s",
        "ह": "h",
        "ळ": "l",
        "क़": "q",
        "ख़": "kh",
        "ग़": "gh",
        "ज़": "z",
        "ड़": "r",
        "ढ़": "rh",
        "फ़": "f"
    ]

    private static let devaVowels: [Character: String] = [
        "अ": "a",
        "आ": "aa",
        "इ": "i",
        "ई": "ee",
        "उ": "u",
        "ऊ": "oo",
        "ऋ": "ri",
        "ए": "e",
        "ऐ": "ai",
        "ओ": "o",
        "औ": "au",
        "ऑ": "o",
        "ऍ": "e"
    ]

    private static let devaMatras: [Character: String] = [
        "ा": "aa",
        "ि": "i",
        "ी": "ee",
        "ु": "u",
        "ू": "oo",
        "ृ": "ri",
        "े": "e",
        "ै": "ai",
        "ो": "o",
        "ौ": "au",
        "ॉ": "o",
        "ॅ": "e"
    ]

    private static let gurmukhiConsonants: [Character: String] = [
        "ਕ": "k",
        "ਖ": "kh",
        "ਗ": "g",
        "ਘ": "gh",
        "ਙ": "ng",
        "ਚ": "ch",
        "ਛ": "chh",
        "ਜ": "j",
        "ਝ": "jh",
        "ਞ": "ny",
        "ਟ": "t",
        "ਠ": "th",
        "ਡ": "d",
        "ਢ": "dh",
        "ਣ": "n",
        "ਤ": "t",
        "ਥ": "th",
        "ਦ": "d",
        "ਧ": "dh",
        "ਨ": "n",
        "ਪ": "p",
        "ਫ": "ph",
        "ਬ": "b",
        "ਭ": "bh",
        "ਮ": "m",
        "ਯ": "y",
        "ਰ": "r",
        "ਲ": "l",
        "ਵ": "v",
        "ੜ": "r",
        "ਸ਼": "sh",
        "ਖ਼": "kh",
        "ਗ਼": "gh",
        "ਜ਼": "z",
        "ਫ਼": "f",
        "ਲ਼": "l",
        "ਸ": "s",
        "ਹ": "h"
    ]

    private static let gurmukhiVowels: [Character: String] = [
        "ਅ": "a",
        "ਆ": "aa",
        "ਇ": "i",
        "ਈ": "ee",
        "ਉ": "u",
        "ਊ": "oo",
        "ਏ": "e",
        "ਐ": "ai",
        "ਓ": "o",
        "ਔ": "au"
    ]

    private static let gurmukhiMatras: [Character: String] = [
        "ਾ": "aa",
        "ਿ": "i",
        "ੀ": "ee",
        "ੁ": "u",
        "ੂ": "oo",
        "ੇ": "e",
        "ੈ": "ai",
        "ੋ": "o",
        "ੌ": "au"
    ]

    private static let urduMap: [Character: String] = [
        "ا": "a",
        "آ": "aa",
        "ب": "b",
        "پ": "p",
        "ت": "t",
        "ٹ": "t",
        "ث": "s",
        "ج": "j",
        "چ": "ch",
        "ح": "h",
        "خ": "kh",
        "د": "d",
        "ڈ": "d",
        "ذ": "z",
        "ر": "r",
        "ڑ": "r",
        "ز": "z",
        "ژ": "zh",
        "س": "s",
        "ش": "sh",
        "ص": "s",
        "ض": "z",
        "ط": "t",
        "ظ": "z",
        "ع": "a",
        "غ": "gh",
        "ف": "f",
        "ق": "q",
        "ک": "k",
        "گ": "g",
        "ل": "l",
        "م": "m",
        "ن": "n",
        "ں": "n",
        "و": "o",
        "ہ": "h",
        "ھ": "h",
        "ء": "",
        "ی": "y",
        "ے": "e",
        "ئ": "i",
        "ؤ": "o",
        "ۃ": "t"
    ]

    // private fun offlineDevanagariToHinglish(text: String): String
    private static func offlineDevanagariToHinglish(_ text: String) -> String {
        let chars = Array(text)
        var out = ""
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            if let vowel = devaVowels[ch] {
                out += vowel
                i += 1
            } else if let consonant = devaConsonants[ch] {
                out += consonant
                if next == "्" {
                    i += 2
                } else if let next, let matra = devaMatras[next] {
                    out += matra
                    i += 2
                } else {
                    if let next, devaConsonants[next] != nil || devaVowels[next] != nil {
                        out.append("a")
                    }
                    i += 1
                }
            } else if ch == "ं" || ch == "ँ" {
                out.append("n")
                i += 1
            } else if ch == "ः" {
                out.append("h")
                i += 1
            } else if ch == "।" || ch == "॥" {
                out.append(".")
                i += 1
            } else {
                out.append(ch)
                i += 1
            }
        }
        return out
    }

    // private fun offlineGurmukhiToHinglish(text: String): String
    private static func offlineGurmukhiToHinglish(_ text: String) -> String {
        let chars = Array(text)
        var out = ""
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            if let vowel = gurmukhiVowels[ch] {
                out += vowel
                i += 1
            } else if let consonant = gurmukhiConsonants[ch] {
                out += consonant
                if next == "੍" {
                    i += 2
                } else if let next, let matra = gurmukhiMatras[next] {
                    out += matra
                    i += 2
                } else {
                    if let next, gurmukhiConsonants[next] != nil || gurmukhiVowels[next] != nil {
                        out.append("a")
                    }
                    i += 1
                }
            } else if ch == "ਂ" || ch == "ੰ" {
                out.append("n")
                i += 1
            } else if ch == "ੱ" {
                i += 1
            } else {
                out.append(ch)
                i += 1
            }
        }
        return out
    }

    // private fun offlineUrduToHinglish(text: String): String
    private static func offlineUrduToHinglish(_ text: String) -> String {
        var out = ""
        for ch in text {
            out += urduMap[ch] ?? String(ch)
        }
        return out
    }
}

// MARK: - lyrics/LyricsPreloadManager.kt (193 lines)
//
// Room MusicDatabase.lyrics(id)/query{upsert} -> injected store closures so
// the SwiftData layer can plug in without this file importing SwiftData.

struct OTLyricsStore {
    /// database.lyrics(song.id).first()
    var fetch: (String) async -> String?
    /// database.query { upsert(LyricsEntity(id, lyrics)) }
    var upsert: (String, String) async -> Void
}

final class OTLyricsPreloadManager {
    private static let tag = "LyricsPreloadManager"
    private static let defaultPreloadCount = 3

    private let context: OTAppContext
    private let database: OTLyricsStore
    private let isNetworkAvailable: () -> Bool
    private var preloadTask: Task<Void, Never>?
    private var destroyed = false

    // Track current queue to detect changes (declared in Kotlin; the fields
    // are written nowhere there either — kept for parity).
    private var currentQueueIds: [String] = []
    private var currentIndex: Int = -1

    init(context: OTAppContext = .shared,
         database: OTLyricsStore,
         isNetworkAvailable: (() -> Bool)? = nil) {
        self.context = context
        self.database = database
        self.isNetworkAvailable = isNetworkAvailable ?? { context.isInternetConnected() }
    }

    // fun onSongChanged(currentIndex: Int, queue: List<MediaMetadata>)
    func onSongChanged(currentIndex: Int, queue: [OTDBMediaMetadata]) {
        preloadTask?.cancel()
        preloadTask = Task { [weak self] in
            guard let self, !self.destroyed else { return }
            // PreloadQueueLyricsEnabledKey, default true
            let isEnabled = self.context.defaults
                .object(forKey: "preload_queue_lyrics_enabled") as? Bool ?? true
            if !isEnabled { return }

            if !self.isNetworkAvailable() { return }

            // QueueLyricsPreloadCountKey, default DEFAULT_PRELOAD_COUNT
            let preloadCount = self.context.defaults
                .object(forKey: "queue_lyrics_preload_count") as? Int
                ?? Self.defaultPreloadCount

            let nextSongs = self.getNextSongs(queue: queue,
                                              currentIndex: currentIndex,
                                              count: preloadCount)
            if nextSongs.isEmpty { return }
            await self.preloadLyrics(nextSongs)
        }
    }

    // private fun getNextSongs(queue, currentIndex, count)
    private func getNextSongs(queue: [OTDBMediaMetadata], currentIndex: Int,
                              count: Int) -> [OTDBMediaMetadata] {
        if queue.isEmpty || currentIndex < 0 { return [] }
        let startIndex = currentIndex + 1
        let endIndex = min(startIndex + count, queue.count)
        if startIndex >= queue.count { return [] }
        return Array(queue[startIndex..<endIndex])
    }

    // private fun preloadLyrics(songs: List<MediaMetadata>)
    // Kotlin comment says "parallel with limited concurrency" but the code
    // is a sequential forEach — replicated sequentially.
    private func preloadLyrics(_ songs: [OTDBMediaMetadata]) async {
        for song in songs {
            if Task.isCancelled { return }
            let existingLyrics = await database.fetch(song.id)
            if let existingLyrics, existingLyrics != OTLyricsHelper.lyricsNotFound {
                continue   // already cached
            }
            if let lyrics = await fetchLyricsForSong(song),
               lyrics != OTLyricsHelper.lyricsNotFound {
                await database.upsert(song.id, lyrics)
            }
        }
    }

    // private suspend fun fetchLyricsForSong(song): String?
    private func fetchLyricsForSong(_ song: OTDBMediaMetadata) async -> String? {
        let lyricsHelper = OTLyricsHelper(
            context: context, isNetworkAvailable: isNetworkAvailable)
        return await lyricsHelper.getLyrics(song, preferredProviderOnly: true)
    }

    // fun cancel()
    func cancel() {
        preloadTask?.cancel()
        preloadTask = nil
    }

    // fun destroy() { cancel(); scope.cancel() }
    func destroy() {
        cancel()
        destroyed = true
    }
}
