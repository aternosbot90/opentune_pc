// Utils.swift — LINE-BY-LINE port of android app utils/ (Batch 5C)
// Source: android-src/src/main/kotlin/com/arturo254/opentune/utils/ — 31 Kotlin files, 6730 lines:
// AppKizzyLogger.kt (33), ArtworkStorage.kt (75), CacheModels.kt (33), CoilBitmapLoader.kt (115),
// ComposeDebugUtils.kt (107), ComposeToImage.kt (1074), DataStore.kt (176), DiscordImageResolver.kt (217),
// DiscordIntervalUtils.kt (40), DiscordRPC.kt (430), DiscordSocialSdkBridge.kt (268),
// DiscordSocialSdkInitCompat.kt (33), DiscordSocialSdkTokenStore.kt (38), GlobalLog.kt (61),
// HapticUtils.kt (284), LocalMediaScanner.kt (377), NetworkConnectivityObserver.kt (84),
// NetworkUtils.kt (28), PlaylistSuggestionQueryBuilder.kt (136), ResolveImages.kt (197),
// ScrobbleManager.kt (154), StreamClientUtils.kt (217), StringUtils.kt (52), SyncUtils.kt (604),
// TranslatorLanguages.kt (56), UpdateCheckWorker.kt (52), UpdateNotificationManager.kt (157),
// Updater.kt (705), Utils.kt (23), WebAuthSessionCleaner.kt (83), YTPlayerUtils.kt (821).
// iOS-impossible, captioned in place: Discord Social SDK native bridge (unavailable path),
// device-wide media scan (Files import only), APK install (report + release link only),
// opus/webm streams filtered to mp4a for AVPlayer, WorkManager -> BGTaskScheduler,
// Compose rendering -> SwiftUI ImageRenderer. No embedded secrets copied.
import Foundation
import SwiftUI
import UIKit
import WebKit
import Network
import UserNotifications
import Security
import Combine

// MARK: - utils/AppKizzyLogger.kt (33 lines)

// Timber-backed implementation of KizzyLogger for the Android app.
// iOS: Timber -> OTGlobalLog (the existing GlobalLog port in
// InnerTubeModels/CanvasShazam.swift, reused so there is one log store).
// OTKizzyLogger is the existing protocol from InnerTubeModels/Kizzy.swift.
struct OTAppKizzyLogger: OTKizzyLogger {
    private let tag: String

    init(tag: String = "Kizzy") {
        self.tag = tag
    }

    // Timber.tag(tag).i(message)
    func info(_ message: String) {
        OTGlobalLog.append(level: OTAndroidLogLevel.info, tag: tag, message: message)
    }

    // Timber.tag(tag).v(message)
    func fine(_ message: String) {
        OTGlobalLog.append(level: OTAndroidLogLevel.verbose, tag: tag, message: message)
    }

    // Timber.tag(tag).w(message)
    func warning(_ message: String) {
        OTGlobalLog.append(level: OTAndroidLogLevel.warn, tag: tag, message: message)
    }

    // Timber.tag(tag).e(message)
    func severe(_ message: String) {
        OTGlobalLog.append(level: OTAndroidLogLevel.error, tag: tag, message: message)
    }
}

// MARK: - utils/ArtworkStorage.kt (75 lines)

// @Serializable data class SavedArtwork(songId, thumbnail, artist)
struct OTSavedArtwork: Codable, Equatable, Hashable {
    var songId: String
    var thumbnail: String? = nil
    var artist: String? = nil
}

// object ArtworkStorage — JSON file in the app's files dir.
// iOS: context.filesDir -> Documents directory. The Context parameter is
// dropped (no Android Context on iOS); every other behaviour is identical:
// load failures yield [], write failures are swallowed.
enum OTArtworkStorage {
    private static let filename = "OpenTune_saved_artworks.json"

    // Json { prettyPrint = true; ignoreUnknownKeys = true }
    // (Codable ignores unknown keys by default.)
    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
    private static var decoder: JSONDecoder { JSONDecoder() }

    // private fun fileFor(context: Context): File = File(context.filesDir, FILENAME)
    private static func fileURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(filename)
    }

    static func loadAll() -> [OTSavedArtwork] {
        do {
            let file = fileURL()
            if !FileManager.default.fileExists(atPath: file.path) { return [] }
            let text = try String(contentsOf: file, encoding: .utf8)
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [] }
            return try decoder.decode([OTSavedArtwork].self, from: Data(text.utf8))
        } catch {
            return []
        }
    }

    static func findBySongId(_ songId: String) -> OTSavedArtwork? {
        loadAll().first { $0.songId == songId }
    }

    static func saveOrUpdate(_ artwork: OTSavedArtwork) {
        do {
            var list = loadAll()
            if let idx = list.firstIndex(where: { $0.songId == artwork.songId }) {
                list[idx] = artwork
            } else {
                list.append(artwork)
            }
            try encoder.encode(list).write(to: fileURL(), options: .atomic)
        } catch {
            // ignore write errors
        }
    }

    static func clear() {
        do {
            let file = fileURL()
            if FileManager.default.fileExists(atPath: file.path) {
                try Data("[]".utf8).write(to: file, options: .atomic)
            }
        } catch {
        }
    }

    static func removeBySongId(_ songId: String) {
        do {
            var list = loadAll()
            if let idx = list.firstIndex(where: { $0.songId == songId }) {
                list.remove(at: idx)
                try encoder.encode(list).write(to: fileURL(), options: .atomic)
            }
        } catch {
        }
    }
}

// MARK: - utils/CacheModels.kt (33 lines)

// @Immutable data class CacheItem(...)
struct OTCacheItem: Equatable, Hashable, Identifiable {
    var key: String
    var title: String
    var subtitle: String?
    var thumbnailUrl: String?
    var sizeBytes: Int64
    var type: OTCacheType
    var id: String { key }
}

enum OTCacheType: String, CaseIterable {
    case song = "SONG"
    case image = "IMAGE"
    case other = "OTHER"
}

// data class CacheSectionState(type, items, totalSize, isExpanded = true)
struct OTCacheSectionState: Equatable {
    var type: OTCacheType
    var items: [OTCacheItem]
    var totalSize: Int64
    var isExpanded: Bool = true
}

// fun formatFileSize(bytes: Long): String
func otFormatFileSize(_ bytes: Int64) -> String {
    if bytes <= 0 { return "0 B" }
    let units = ["B", "KB", "MB", "GB", "TB"]
    let digitGroups = Int(log10(Double(bytes)) / log10(1024.0))
    let value = Double(bytes) / pow(1024.0, Double(digitGroups))
    return String(format: "%.1f %@", value, units[min(digitGroups, units.count - 1)])
}

// MARK: - utils/CoilBitmapLoader.kt (115 lines)

// androidx.media3 BitmapLoader -> protocol with the same three operations.
// ListenableFuture<Bitmap> -> async UIImage; Coil ImageLoader -> URLSession
// + UIImage decoding; Bitmap -> UIImage. reportException(e) (utils/Utils.kt,
// not in this part) -> error line in OTGlobalLog, same swallow-and-continue
// behaviour. Android content:// URIs have no iOS equivalent; http(s)/file
// URLs load through URLSession exactly as Coil loaded them.
protocol OTMediaBitmapLoader {
    func supportsMimeType(_ mimeType: String) -> Bool
    func decodeBitmap(_ data: Data) async -> UIImage
    func loadBitmap(_ uri: URL) async -> UIImage
}

final class OTCoilBitmapLoader: OTMediaBitmapLoader {
    // Kotlin: CoilBitmapLoader(context, scope). Context/scope have no iOS
    // counterpart (URLSession + structured concurrency replace them); the
    // display density is read from UIScreen at load time instead.
    init() {}

    func supportsMimeType(_ mimeType: String) -> Bool {
        mimeType.hasPrefix("image/")
    }

    private func reportException(_ error: Error) {
        OTGlobalLog.append(level: OTAndroidLogLevel.error, tag: "CoilBitmapLoader",
                           message: "\(error)")
    }

    // createBitmap(64, 64) — blank 64x64 bitmap used as the failure fallback.
    private static func placeholderBitmap() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64), format: format)
            .image { _ in }
    }

    // Bitmap.copy(Bitmap.Config.ARGB_8888, false) — redraw into a fresh
    // non-mutable ARGB bitmap at scale 1.
    private static func argb8888Copy(of image: UIImage) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(at: .zero)
        }
    }

    func decodeBitmap(_ data: Data) async -> UIImage {
        do {
            if data.isEmpty {
                throw NSError(domain: "CoilBitmapLoader", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: "Empty image data"])
            }
            // BitmapFactory.decodeByteArray(data, 0, data.size)
            if let bitmap = UIImage(data: data) {
                return bitmap
            }
            throw NSError(domain: "CoilBitmapLoader", code: -2, userInfo: [
                NSLocalizedDescriptionKey: "Could not decode image data"])
        } catch {
            reportException(error)
            return Self.placeholderBitmap()
        }
    }

    func loadBitmap(_ uri: URL) async -> UIImage {
        // val density = context.resources.displayMetrics.density
        let density = await MainActor.run { UIScreen.main.scale }
        let maxIconSizePx = min(max(Int((density * 128).rounded()), 128), 512)
        let attempts = 3
        for attempt in 1...attempts {
            do {
                // ImageRequest.Builder(context).data(uri).allowHardware(false)
                //     .size(maxIconSizePx, maxIconSizePx).build()
                // allowHardware(false): software bitmap — UIImage is always
                // CPU-backed here, and the result is redrawn below.
                let (data, _) = try await URLSession.shared.data(from: uri)
                if let bitmap = UIImage(data: data) {
                    // SuccessResult -> result.image.toBitmap(), then scale down
                    // to fit maxIconSizePx x maxIconSizePx preserving aspect.
                    let pixelWidth = bitmap.size.width * bitmap.scale
                    let pixelHeight = bitmap.size.height * bitmap.scale
                    let scaled: UIImage?
                    if pixelWidth <= 0 || pixelHeight <= 0 {
                        scaled = nil
                    } else if pixelWidth <= CGFloat(maxIconSizePx)
                                && pixelHeight <= CGFloat(maxIconSizePx) {
                        scaled = bitmap
                    } else {
                        let scale = min(CGFloat(maxIconSizePx) / pixelWidth,
                                        CGFloat(maxIconSizePx) / pixelHeight)
                        let targetWidth = max(Int((pixelWidth * scale).rounded()), 1)
                        let targetHeight = max(Int((pixelHeight * scale).rounded()), 1)
                        // Bitmap.createScaledBitmap(bitmap, w, h, true)
                        let format = UIGraphicsImageRendererFormat()
                        format.scale = 1
                        format.opaque = false
                        scaled = UIGraphicsImageRenderer(
                            size: CGSize(width: targetWidth, height: targetHeight),
                            format: format
                        ).image { _ in
                            bitmap.draw(in: CGRect(x: 0, y: 0,
                                                   width: targetWidth, height: targetHeight))
                        }
                    }
                    guard let scaled else {
                        return Self.placeholderBitmap()
                    }
                    return Self.argb8888Copy(of: scaled)
                } else {
                    // ErrorResult -> result.throwable?.let { reportException(it) }
                    reportException(NSError(domain: "CoilBitmapLoader", code: -3, userInfo: [
                        NSLocalizedDescriptionKey: "Could not decode image data"]))
                }
            } catch {
                reportException(error)
            }

            if attempt < attempts {
                // delay(250L * attempt)
                try? await Task.sleep(nanoseconds: UInt64(250 * attempt) * 1_000_000)
                continue
            }
        }
        return Self.placeholderBitmap()
    }
}

// MARK: - utils/ComposeDebugUtils.kt (107 lines)

// Compose-only debug aid: Modifier.recomposeHighlighter() draws a border
// around elements that are recomposing. The border increases in size and
// interpolates from red to green as more recompositions occur before a
// timeout. Ported to a SwiftUI ViewModifier with the identical state
// machine: count body evaluations, reset the baseline 3s after the last
// evaluation, then colour/size the border by compositions since timeout:
//   1     -> blue, 1pt
//   2     -> green, 2pt
//   3+    -> lerp(yellow@0.8, red@0.5, min(1, (n-1)/100)), n pt
//   fill instead of stroke when strokeWidth * 2 > minDimension.
// Compose specifics with no iOS counterpart (captioned, not ported):
// @Stable single-instance modifier, debugInspectorInfo, drawWithCache.
private final class OTRecomposeCounter {
    // Not @State: read/write without invalidating (would loop forever),
    // exactly why Kotlin used remember { arrayOf(0L) } instead of State.
    var totalCompositions: Int64 = 0
    var totalCompositionsAtLastTimeout: Int64 = 0
}

struct OTRecomposeHighlighterModifier: ViewModifier {
    @State private var counter = OTRecomposeCounter()
    // Bumped when the timeout fires so the border redraws (Compose redraws
    // because totalCompositionsAtLastTimeout is a MutableState).
    @State private var timeoutTick = 0

    func body(content: Content) -> some View {
        counter.totalCompositions += 1
        let compositions = counter.totalCompositions
        _ = timeoutTick
        return content
            .overlay {
                GeometryReader { geometry in
                    border(size: geometry.size)
                }
                .allowsHitTesting(false)
            }
            // LaunchedEffect(totalCompositions[0]) { delay(3000); baseline = total }
            .task(id: compositions) {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if Task.isCancelled { return }
                counter.totalCompositionsAtLastTimeout = counter.totalCompositions
                timeoutTick += 1
            }
    }

    @ViewBuilder
    private func border(size: CGSize) -> some View {
        let numCompositionsSinceTimeout =
            counter.totalCompositions - counter.totalCompositionsAtLastTimeout
        let hasValidBorderParams = min(size.width, size.height) > 0
        if hasValidBorderParams && numCompositionsSinceTimeout > 0 {
            let (color, strokeWidth): (Color, CGFloat) = {
                switch numCompositionsSinceTimeout {
                case 1:
                    // At least one composition: smallest border, blue.
                    return (.blue, 1)
                case 2:
                    // 2 compositions is probably okay.
                    return (.green, 2)
                default:
                    // 3+ before timeout may indicate an issue: lerp yellow
                    // to red and continually increase the border size.
                    let fraction = min(1, Double(numCompositionsSinceTimeout - 1) / 100)
                    return (Self.lerpColor(
                                from: UIColor.yellow.withAlphaComponent(0.8),
                                to: UIColor.red.withAlphaComponent(0.5),
                                fraction: fraction),
                            CGFloat(numCompositionsSinceTimeout))
                }
            }()
            let halfStroke = strokeWidth / 2
            let fillArea = (strokeWidth * 2) > min(size.width, size.height)
            if fillArea {
                // drawRect(brush, Offset.Zero, size, Fill)
                Rectangle().fill(color)
            } else {
                // drawRect(brush, Offset(halfStroke, halfStroke),
                //          Size(w - stroke, h - stroke), Stroke(stroke))
                Rectangle()
                    .stroke(color, lineWidth: strokeWidth)
                    .padding(halfStroke)
            }
        }
    }

    // androidx.compose.ui.graphics.lerp(start, stop, fraction)
    private static func lerpColor(from start: UIColor, to stop: UIColor,
                                  fraction: Double) -> Color {
        var sr: CGFloat = 0, sg: CGFloat = 0, sb: CGFloat = 0, sa: CGFloat = 0
        var er: CGFloat = 0, eg: CGFloat = 0, eb: CGFloat = 0, ea: CGFloat = 0
        start.getRed(&sr, green: &sg, blue: &sb, alpha: &sa)
        stop.getRed(&er, green: &eg, blue: &eb, alpha: &ea)
        let f = CGFloat(fraction)
        return Color(red: Double(sr + (er - sr) * f),
                     green: Double(sg + (eg - sg) * f),
                     blue: Double(sb + (eb - sb) * f),
                     opacity: Double(sa + (ea - sa) * f))
    }
}

extension View {
    // fun Modifier.recomposeHighlighter(): Modifier
    func otRecomposeHighlighter() -> some View {
        modifier(OTRecomposeHighlighterModifier())
    }
}

// MARK: - utils/DataStore.kt (176 lines)

// val Context.dataStore: DataStore<Preferences> by preferencesDataStore(name = "settings")
// iOS: UserDefaults.standard is the backing store (NOT a "settings" suite) so
// the keys written here are the same ones OTPreferenceKeys' OTBoolPref /
// OTStringPref / ... wrappers read in ConstantsModelsDb.swift. UserDefaults
// reads are synchronous and thread-safe, so the Android main-thread guard
// (return null/default instead of runBlocking with a 1500ms timeout) and the
// IO-dispatcher edit launch are unnecessary; the observable semantics —
// cached snapshot first, default when absent — are preserved below.

// Preferences.Key<T> equivalent. The OT*Pref wrappers from
// ConstantsModelsDb.swift are conformed here so every existing key works
// with OTDataStore / OTPreferenceStore / the remember* wrappers unchanged.
protocol OTPreferenceKey {
    associatedtype Value
    var name: String { get }
    func readValue(from defaults: UserDefaults) -> Value?
    func writeValue(_ value: Value, to defaults: UserDefaults)
}

extension OTBoolPref: OTPreferenceKey {
    func readValue(from defaults: UserDefaults) -> Bool? {
        defaults.object(forKey: name) as? Bool
    }
    func writeValue(_ value: Bool, to defaults: UserDefaults) {
        defaults.set(value, forKey: name)
    }
}

extension OTStringPref: OTPreferenceKey {
    func readValue(from defaults: UserDefaults) -> String? {
        defaults.string(forKey: name)
    }
    func writeValue(_ value: String, to defaults: UserDefaults) {
        defaults.set(value, forKey: name)
    }
}

extension OTIntPref: OTPreferenceKey {
    func readValue(from defaults: UserDefaults) -> Int? {
        defaults.object(forKey: name) as? Int
    }
    func writeValue(_ value: Int, to defaults: UserDefaults) {
        defaults.set(value, forKey: name)
    }
}

extension OTFloatPref: OTPreferenceKey {
    func readValue(from defaults: UserDefaults) -> Float? {
        (defaults.object(forKey: name) as? NSNumber)?.floatValue
    }
    func writeValue(_ value: Float, to defaults: UserDefaults) {
        defaults.set(value, forKey: name)
    }
}

extension OTLongPref: OTPreferenceKey {
    func readValue(from defaults: UserDefaults) -> Int64? {
        (defaults.object(forKey: name) as? NSNumber)?.int64Value
    }
    func writeValue(_ value: Int64, to defaults: UserDefaults) {
        defaults.set(NSNumber(value: value), forKey: name)
    }
}

extension OTStringSetPref: OTPreferenceKey {
    func readValue(from defaults: UserDefaults) -> Set<String>? {
        defaults.stringArray(forKey: name).map { Set($0) }
    }
    func writeValue(_ value: Set<String>, to defaults: UserDefaults) {
        defaults.set(Array(value), forKey: name)
    }
}

// object PreferenceStore — process-wide cached snapshot of all preferences,
// fed by collecting dataStore.data. iOS: snapshot refreshed from
// UserDefaults.didChangeNotification (the collect equivalent).
final class OTPreferenceStore: ObservableObject {
    static let shared = OTPreferenceStore()

    // private val _prefs = MutableStateFlow<Preferences?>(null)
    @Published private(set) var prefs: [String: Any]?

    private let lock = NSLock()
    private var started = false // @Volatile private var started
    private var observer: NSObjectProtocol?

    private init() {}

    // fun start(context: Context) — double-checked locking, collect forever.
    func start() {
        lock.lock()
        if started {
            lock.unlock()
            return
        }
        started = true
        lock.unlock()
        refreshSnapshot()
        observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: nil
        ) { [weak self] _ in
            self?.refreshSnapshot()
        }
    }

    private func refreshSnapshot() {
        let snapshot = UserDefaults.standard.dictionaryRepresentation()
        if Thread.isMainThread {
            prefs = snapshot
        } else {
            DispatchQueue.main.async { [weak self] in self?.prefs = snapshot }
        }
    }

    // fun <T> get(key: Preferences.Key<T>): T? = _prefs.value?.get(key)
    func get<Key: OTPreferenceKey>(_ key: Key) -> Key.Value? {
        guard let prefs, let raw = prefs[key.name] else { return nil }
        return raw as? Key.Value
    }

    // fun launchEdit(dataStore, block: MutablePreferences.() -> Void)
    // Android launches the edit on an IO scope; the block mutates a mutable
    // copy and DataStore persists it. iOS applies the same mutation to a
    // dictionary copy and writes the changed entries back to UserDefaults
    // (synchronous + thread-safe, so no dispatcher hop is needed; a nil
    // value removes the key, as MutablePreferences.remove does).
    func launchEdit(_ block: (inout [String: Any?]) -> Void) {
        var mutable: [String: Any?] = UserDefaults.standard.dictionaryRepresentation()
        let before = mutable
        block(&mutable)
        // Write back only what the block changed; a key the block removed
        // (or set to nil) is removed from UserDefaults.
        for name in Set(before.keys).union(mutable.keys) {
            let oldValue = before[name] ?? nil
            let newValue = mutable[name] ?? nil
            let unchanged = (oldValue as? NSObject) == (newValue as? NSObject)
                || (oldValue == nil && newValue == nil)
            if unchanged { continue }
            if let newValue {
                UserDefaults.standard.set(newValue, forKey: name)
            } else {
                UserDefaults.standard.removeObject(forKey: name)
            }
        }
        refreshSnapshot()
    }
}

// The DataStore<Preferences> receiver itself: operator get / getAsync.
enum OTDataStore {
    static let name = "settings" // preferencesDataStore(name = "settings")
    static var defaults: UserDefaults { .standard }

    // operator fun <T> DataStore<Preferences>.get(key): T?
    // PreferenceStore cache first; on Android a cache miss on the main
    // thread returns null rather than blocking, off-main it runBlocking-
    // reads with a 1500ms timeout. UserDefaults never blocks, so a miss
    // here falls through to the live value on any thread (superset of the
    // Android result, same value whenever Android would return one).
    static func get<Key: OTPreferenceKey>(_ key: Key) -> Key.Value? {
        OTPreferenceStore.shared.get(key) ?? key.readValue(from: defaults)
    }

    // operator fun <T> DataStore<Preferences>.get(key, defaultValue): T
    static func get<Key: OTPreferenceKey>(_ key: Key,
                                          defaultValue: Key.Value) -> Key.Value {
        get(key) ?? defaultValue
    }

    // suspend fun <T> DataStore<Preferences>.getAsync(key): T? = data.first()[key]
    static func getAsync<Key: OTPreferenceKey>(_ key: Key) async -> Key.Value? {
        key.readValue(from: defaults)
    }

    // suspend fun <T> DataStore<Preferences>.getAsync(key, defaultValue): T
    static func getAsync<Key: OTPreferenceKey>(_ key: Key,
                                               defaultValue: Key.Value) async -> Key.Value {
        key.readValue(from: defaults) ?? defaultValue
    }

    static func set<Key: OTPreferenceKey>(_ key: Key, _ value: Key.Value) {
        key.writeValue(value, to: defaults)
    }
}

// fun <T> preference(context, key, defaultValue) = ReadOnlyProperty<Any?, T>
// Swift property-wrapper equivalent: `@OTPreference(key, default)` reads
// through OTDataStore on every access, exactly like the Kotlin delegate.
@propertyWrapper
struct OTPreference<Key: OTPreferenceKey> {
    let key: Key
    let defaultValue: Key.Value

    init(_ key: Key, _ defaultValue: Key.Value) {
        self.key = key
        self.defaultValue = defaultValue
    }

    var wrappedValue: Key.Value {
        OTDataStore.get(key, defaultValue: defaultValue)
    }
}

// inline fun <reified T : Enum<T>> enumPreference(context, key, defaultValue)
// Stored as the enum's name string; String?.toEnum(default) is the existing
// helper from AppPort/LyricsExtensions.swift (extensions/StringExt.kt).
@propertyWrapper
struct OTEnumPreference<T: RawRepresentable> where T.RawValue == String {
    let key: OTStringPref
    let defaultValue: T

    init(_ key: OTStringPref, _ defaultValue: T) {
        self.key = key
        self.defaultValue = defaultValue
    }

    var wrappedValue: T {
        OTDataStore.get(key).toEnum(defaultValue)
    }
}

// @Composable fun <T> rememberPreference(key, defaultValue): MutableState<T>
// SwiftUI equivalent: a DynamicProperty whose wrappedValue reads the live
// preference and whose setter writes through PreferenceStore.launchEdit,
// with a Binding as projectedValue (component1/component2 destructuring).
// The collectAsState + distinctUntilChanged flow becomes a
// UserDefaults.didChangeNotification subscription that republishes only
// when the value actually changes (for Equatable values).
@propertyWrapper
struct OTRememberPreference<Key: OTPreferenceKey>: DynamicProperty {
    let key: Key
    let defaultValue: Key.Value
    @StateObject private var box: OTPreferenceBox<Key>

    init(_ key: Key, _ defaultValue: Key.Value) {
        self.key = key
        self.defaultValue = defaultValue
        _box = StateObject(wrappedValue: OTPreferenceBox(key: key, defaultValue: defaultValue))
    }

    var wrappedValue: Key.Value {
        get { box.value }
        nonmutating set { box.value = newValue }
    }

    var projectedValue: Binding<Key.Value> {
        Binding(get: { box.value }, set: { box.value = $0 })
    }
}

final class OTPreferenceBox<Key: OTPreferenceKey>: ObservableObject {
    let key: Key
    let defaultValue: Key.Value
    private var observer: NSObjectProtocol? = nil

    init(key: Key, defaultValue: Key.Value) {
        self.key = key
        self.defaultValue = defaultValue
        observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    var value: Key.Value {
        get { OTDataStore.get(key, defaultValue: defaultValue) }
        set {
            // PreferenceStore.launchEdit(context.dataStore) { this[key] = value }
            key.writeValue(newValue, to: OTDataStore.defaults)
            objectWillChange.send()
        }
    }
}

// @Composable inline fun <reified T : Enum<T>> rememberEnumPreference(...)
// Same wrapper, value mapped through the enum name string both ways.
@propertyWrapper
struct OTRememberEnumPreference<T: RawRepresentable>: DynamicProperty
where T.RawValue == String {
    let key: OTStringPref
    let defaultValue: T
    @StateObject private var box: OTPreferenceBox<OTStringPref>

    init(_ key: OTStringPref, _ defaultValue: T) {
        self.key = key
        self.defaultValue = defaultValue
        _box = StateObject(wrappedValue: OTPreferenceBox(key: key,
                                                         defaultValue: defaultValue.rawValue))
    }

    var wrappedValue: T {
        get { box.value.toEnum(defaultValue) }
        nonmutating set { box.value = newValue.rawValue }
    }

    var projectedValue: Binding<T> {
        Binding(get: { wrappedValue }, set: { wrappedValue = $0 })
    }
}

// MARK: - utils/DiscordImageResolver.kt (217 lines)

// data class ResolvedDiscordImages(...)
struct OTResolvedDiscordImages: Equatable, Sendable {
    var thumbnailOriginalUrl: String?
    var thumbnailResolvedId: String?
    var artistOriginalUrl: String?
    var artistResolvedId: String?
}

// object DiscordImageResolver — Song (db/entities/Song.kt) is OTDBSong from
// ConstantsModelsDb.swift; KizzyRepository/RpcImage are OTKizzyRepository /
// OTRpcImage from InnerTubeModels/Kizzy.swift. Timber -> OTGlobalLog.
// The Context parameter is dropped (only used for ArtworkStorage).
enum OTDiscordImageResolver {
    private static let tag = "DiscordImageResolver"
    private static let resolutionTimeoutMs: Int64 = 8000
    private static let singleImageTimeoutMs: Int64 = 5000

    private static let repository = OTKizzyRepository()

    private static let lock = NSLock()
    private static var cachedSongId: String?
    private static var cachedImages: OTResolvedDiscordImages?

    // @Synchronized fun getCachedImages(songId)
    static func getCachedImages(songId: String) -> OTResolvedDiscordImages? {
        lock.lock(); defer { lock.unlock() }
        return cachedSongId == songId ? cachedImages : nil
    }

    // @Synchronized private fun setCachedImages(songId, images)
    private static func setCachedImages(songId: String, images: OTResolvedDiscordImages) {
        lock.lock(); defer { lock.unlock() }
        cachedSongId = songId
        cachedImages = images
    }

    // @Synchronized fun clearCache()
    static func clearCache() {
        lock.lock(); defer { lock.unlock() }
        cachedSongId = nil
        cachedImages = nil
    }

    // withTimeoutOrNull(ms) { ... } — nil on timeout, cancels the block.
    private static func otDiscordWithTimeoutOrNull<T: Sendable>(
        _ millis: Int64, _ operation: @escaping () async -> T
    ) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await operation() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(millis) * 1_000_000)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    // suspend fun resolveImagesForSong(context, song): ResolvedDiscordImages
    static func resolveImagesForSong(song: OTDBSong) async -> OTResolvedDiscordImages {
        let songId = song.song.id

        if let cached = getCachedImages(songId: songId) {
            OTGlobalLog.append(level: OTAndroidLogLevel.debug, tag: tag,
                               message: "Using cached images for song: \(songId)")
            return cached
        }

        let thumbnailUrl = song.song.thumbnailUrl.flatMap {
            (!$0.trimmingCharacters(in: .whitespaces).isEmpty && $0.otIsValidHttpUrl) ? $0 : nil
        }
        let artistUrl = song.artists.first?.thumbnailUrl.flatMap {
            (!$0.trimmingCharacters(in: .whitespaces).isEmpty && $0.otIsValidHttpUrl) ? $0 : nil
        }

        OTGlobalLog.append(level: OTAndroidLogLevel.debug, tag: tag,
                           message: "Resolving images for song: \(songId), "
                               + "thumbnail=\(thumbnailUrl ?? "null"), artist=\(artistUrl ?? "null")")

        let savedArtwork = OTArtworkStorage.findBySongId(songId)

        var thumbnailResolved: String? = savedArtwork?.thumbnail.flatMap {
            (!$0.trimmingCharacters(in: .whitespaces).isEmpty && $0.otIsResolvedId) ? $0 : nil
        }
        var artistResolved: String? = savedArtwork?.artist.flatMap {
            (!$0.trimmingCharacters(in: .whitespaces).isEmpty && $0.otIsResolvedId) ? $0 : nil
        }

        if let thumbnailResolved, let thumbnailUrl {
            repository.putToCache(key: thumbnailUrl, value: thumbnailResolved)
        }
        if let artistResolved, let artistUrl {
            repository.putToCache(key: artistUrl, value: artistResolved)
        }

        // Captured by the timeout block; Kotlin mutates the outer vars from
        // inside withTimeoutOrNull, Swift returns them in the result instead.
        let initialThumbnailResolved = thumbnailResolved
        let initialArtistResolved = artistResolved
        let result = await otDiscordWithTimeoutOrNull(resolutionTimeoutMs) {
            // async { resolveImageUrl(...) } for whichever side is missing,
            // awaited in parallel (async let).
            async let newThumbnailResolved: String? =
                resolveImageUrlIfNeeded(existing: initialThumbnailResolved,
                                        url: thumbnailUrl)
            async let newArtistResolved: String? =
                resolveImageUrlIfNeeded(existing: initialArtistResolved,
                                        url: artistUrl)

            var thumbnail = initialThumbnailResolved
            var artist = initialArtistResolved
            if let resolved = await newThumbnailResolved {
                thumbnail = resolved
                OTGlobalLog.append(level: OTAndroidLogLevel.debug, tag: tag,
                                   message: "Thumbnail resolved: \(thumbnailUrl ?? "null") -> \(resolved)")
            }
            if let resolved = await newArtistResolved {
                artist = resolved
                OTGlobalLog.append(level: OTAndroidLogLevel.debug, tag: tag,
                                   message: "Artist resolved: \(artistUrl ?? "null") -> \(resolved)")
            }

            return OTResolvedDiscordImages(
                thumbnailOriginalUrl: thumbnailUrl,
                thumbnailResolvedId: thumbnail,
                artistOriginalUrl: artistUrl,
                artistResolvedId: artist)
        } ?? OTResolvedDiscordImages(
            thumbnailOriginalUrl: thumbnailUrl,
            thumbnailResolvedId: thumbnailResolved,
            artistOriginalUrl: artistUrl,
            artistResolvedId: artistResolved)

        if result.thumbnailResolvedId != nil || result.artistResolvedId != nil {
            // Kotlin wraps this in try/catch (Timber.w "Failed to save
            // artwork"); OTArtworkStorage.saveOrUpdate swallows write
            // errors itself, exactly like ArtworkStorage does on Android.
            let artwork = OTSavedArtwork(
                songId: songId,
                thumbnail: result.thumbnailResolvedId,
                artist: result.artistResolvedId)
            OTArtworkStorage.saveOrUpdate(artwork)
        }

        setCachedImages(songId: songId, images: result)

        OTGlobalLog.append(level: OTAndroidLogLevel.info, tag: tag,
                           message: "Final resolved images for \(songId): "
                               + "thumbnail=\(result.thumbnailResolvedId.map { String($0.prefix(30)) } ?? "null"), "
                               + "artist=\(result.artistResolvedId.map { String($0.prefix(30)) } ?? "null")")

        return result
    }

    // async { resolveImageUrl(...) } for whichever side is missing:
    // nil when an id is already resolved or there is no URL to resolve.
    private static func resolveImageUrlIfNeeded(existing: String?,
                                                url: String?) async -> String? {
        guard existing == nil, let url else { return nil }
        return await resolveImageUrl(url)
    }

    // private suspend fun resolveImageUrl(url: String): String?
    private static func resolveImageUrl(_ url: String) async -> String? {
        await otDiscordWithTimeoutOrNull(singleImageTimeoutMs) {
            // Kotlin try/catch around peekCache + getImage, null on error.
            // OTKizzyRepository.getImage already returns nil on failure.
            if let cached = repository.peekCache(key: url) {
                OTGlobalLog.append(level: OTAndroidLogLevel.verbose, tag: tag,
                                   message: "Cache hit for \(url)")
                return cached
            }
            let resolved = await repository.getImage(url: url)
            if let resolved {
                OTGlobalLog.append(level: OTAndroidLogLevel.verbose, tag: tag,
                                   message: "Resolved \(url) -> \(resolved)")
                return resolved
            } else {
                OTGlobalLog.append(level: OTAndroidLogLevel.warn, tag: tag,
                                   message: "Failed to resolve image: \(url)")
                return nil
            }
        } ?? nil
    }

    // fun buildRpcImage(imageType, customUrl, resolvedImages, song): RpcImage?
    static func buildRpcImage(
        imageType: String,
        customUrl: String?,
        resolvedImages: OTResolvedDiscordImages,
        song: OTDBSong
    ) -> OTRpcImage? {
        switch imageType.lowercased() {
        case "thumbnail", "song", "album":
            return resolvedImages.thumbnailResolvedId.flatMap { createRpcImageFromId($0) }
                ?? resolvedImages.thumbnailOriginalUrl.map { OTRpcImage.externalImage($0) }
                ?? song.song.thumbnailUrl.flatMap {
                    $0.otIsValidHttpUrl ? OTRpcImage.externalImage($0) : nil
                }
        case "artist":
            return resolvedImages.artistResolvedId.flatMap { createRpcImageFromId($0) }
                ?? resolvedImages.artistOriginalUrl.map { OTRpcImage.externalImage($0) }
                ?? song.artists.first?.thumbnailUrl.flatMap {
                    $0.otIsValidHttpUrl ? OTRpcImage.externalImage($0) : nil
                }
        case "appicon":
            return OTRpcImage.externalImage(
                "https://raw.githubusercontent.com/Arturo254/OpenTune/refs/heads/master/assets/icon.png")
        case "custom":
            let url = customUrl.flatMap {
                    (!$0.trimmingCharacters(in: .whitespaces).isEmpty && $0.otIsValidHttpUrl)
                        ? $0 : nil
                }
                ?? resolvedImages.thumbnailOriginalUrl
                ?? song.song.thumbnailUrl.flatMap { $0.otIsValidHttpUrl ? $0 : nil }
            return url.map { OTRpcImage.externalImage($0) }
        case "dontshow", "none":
            return nil
        default:
            return resolvedImages.thumbnailResolvedId.flatMap { createRpcImageFromId($0) }
                ?? resolvedImages.thumbnailOriginalUrl.map { OTRpcImage.externalImage($0) }
        }
    }

    // private fun createRpcImageFromId(id: String): RpcImage?
    private static func createRpcImageFromId(_ id: String) -> OTRpcImage? {
        if id.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
        if id.hasPrefix("mp:") { return OTRpcImage.discordImage(String(id.dropFirst(3))) }
        if id.hasPrefix("external/") { return OTRpcImage.discordImage(id) }
        if id.hasPrefix("attachments/") { return OTRpcImage.discordImage(id) }
        if id.hasPrefix("http") { return OTRpcImage.externalImage(id) }
        return OTRpcImage.discordImage(id)
    }
}

// private fun String.isValidHttpUrl() / String.isResolvedId()
// (file-private in Kotlin's DiscordImageResolver; internal here because
// OTDiscordRPC below applies the same checks — names are OT-prefixed to
// avoid colliding with the other Utils parts.)
extension String {
    var otIsValidHttpUrl: Bool {
        lowercased().hasPrefix("http://") || lowercased().hasPrefix("https://")
    }

    var otIsResolvedId: Bool {
        hasPrefix("mp:") || hasPrefix("b7.")
            || (hasPrefix("http") && contains("discord"))
    }
}

// MARK: - utils/DiscordIntervalUtils.kt (40 lines)

// fun getPresenceIntervalMillis(context: Context): Long
// Context dropped; reads go through OTDataStore with the same keys and the
// same defaults ("20s" preset, custom 30, unit "S").
func otGetPresenceIntervalMillis() -> Int64 {
    // context.dataStore[stringPreferencesKey("discordPresenceIntervalPreset")] ?: "20s"
    let intervalPreset = OTDataStore.get(OTStringPref("discordPresenceIntervalPreset"),
                                         defaultValue: "20s")
    let customValue = OTDataStore.get(OTPreferenceKeys.DiscordPresenceIntervalValueKey,
                                      defaultValue: 30)
    let customUnit = OTDataStore.get(OTPreferenceKeys.DiscordPresenceIntervalUnitKey,
                                     defaultValue: "S")

    switch intervalPreset {
    case "Disabled":
        return 0 // no throttling
    case "20s":
        return 20_000
    case "50s":
        return 50_000
    case "1m":
        return 60_000
    case "5m":
        return 300_000
    case "Custom":
        let safeValue = (customUnit == "S" && customValue < 30) ? 30 : customValue
        let multiplier: Int64
        switch customUnit {
        case "M": multiplier = 60_000
        case "H": multiplier = 3_600_000
        default: multiplier = 1_000
        }
        return Int64(safeValue) * multiplier
    default:
        return 20_000
    }
}

// MARK: - utils/DiscordRPC.kt (430 lines)

// class DiscordRPC(context, token) : KizzyRPC(token)
// iOS: OTKizzyRPC is the existing kizzy port (InnerTubeModels/Kizzy.swift,
// @MainActor); Context is dropped, preference reads go through
// OTPreferenceKeys (same storage strings/defaults as the DataStore reads),
// R.string.app_name -> "OpenTune", Timber -> OTGlobalLog. The existing
// OTDiscordPresenceManager (IntegrationsFull.swift) is the app-level wiring
// around the legacy gateway client; this is the literal DiscordRPC class.
// NOTE: the token is a caller-supplied credential, never stored or logged
// here; APPLICATION_ID is Discord's public application id from the source.
@MainActor
final class OTDiscordRPC: OTKizzyRPC {
    // companion object
    private static let applicationId = "1568004713419378830"
    private static let pauseImageUrl =
        "https://raw.githubusercontent.com/Arturo254/OpenTune/master/fastlane/metadata/android/en-US/images/RPC/pause_icon.png"
    private static let appIconUrl =
        "https://raw.githubusercontent.com/Arturo254/OpenTune/refs/heads/master/assets/icon.png"
    private static let logtag = "DiscordRPC"

    // R.string.app_name / R.string.discord_paused
    private static let appName = "OpenTune"
    private static let discordPaused = "Paused"

    private var translationCache: [String: String] = [:]
    private var lastSongId: String?

    init(token: String) {
        super.init(token: token)
    }

    private func otDiscordIsBlank(_ value: String?) -> Bool {
        value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
    }

    // private fun pickSourceValue(pref, song, default)
    private func pickSourceValue(pref: String, song: OTDBSong?, default defaultValue: String) -> String {
        switch pref {
        case "ARTIST": return song?.artists.first?.name ?? defaultValue
        case "ALBUM": return song?.song.albumName ?? song?.album?.title ?? defaultValue
        case "SONG": return song?.song.title ?? defaultValue
        case "APP": return defaultValue
        default: return defaultValue
        }
    }

    // private fun resolveUrl(source, song, custom)
    private func resolveUrl(source: String, song: OTDBSong, custom: String) -> String? {
        switch source.lowercased() {
        case "songurl":
            return "https://music.youtube.com/watch?v=\(song.song.id)"
        case "artisturl":
            return song.artists.first.map { "https://music.youtube.com/channel/\($0.id)" }
        case "albumurl":
            return song.album?.playlistId.map { "https://music.youtube.com/playlist?list=\($0)" }
        case "custom":
            return otDiscordIsBlank(custom) ? nil : normalizeUrl(custom)
        default:
            return nil
        }
    }

    // private fun normalizeUrl(input)
    private func normalizeUrl(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if trimmed.lowercased().hasPrefix("http://")
            || trimmed.lowercased().hasPrefix("https://") {
            return trimmed
        }
        return "https://\(trimmed)"
    }

    // private fun createRpcImage(imageId): RpcImage?
    private func createRpcImage(_ imageId: String?) -> OTRpcImage? {
        guard let imageId, !otDiscordIsBlank(imageId) else { return nil }
        if imageId.hasPrefix("mp:") { return OTRpcImage.discordImage(String(imageId.dropFirst(3))) }
        if imageId.hasPrefix("external/") { return OTRpcImage.discordImage(imageId) }
        if imageId.hasPrefix("attachments/") { return OTRpcImage.discordImage(imageId) }
        if imageId.lowercased().hasPrefix("http://")
            || imageId.lowercased().hasPrefix("https://") {
            return OTRpcImage.externalImage(imageId)
        }
        return OTRpcImage.discordImage(imageId)
    }

    // suspend fun updateSong(song, currentPlaybackTimeMillis, isPaused)
    //     = runCatching { ... }
    func updateSong(
        song: OTDBSong,
        currentPlaybackTimeMillis: Int64,
        isPaused: Bool = false
    ) async -> Result<Void, Error> {
        do {
            let currentTime = Int64(Date().timeIntervalSince1970 * 1000)
            let calculatedStartTime = currentTime - currentPlaybackTimeMillis

            if lastSongId != song.song.id {
                translationCache.removeAll()
                OTDiscordImageResolver.clearCache()
                lastSongId = song.song.id
            }

            let namePref = OTPreferenceKeys.DiscordActivityNameKey.get("APP")
            let detailsPref = OTPreferenceKeys.DiscordActivityDetailsKey.get("SONG")
            let statePref = OTPreferenceKeys.DiscordActivityStateKey.get("ARTIST")
            let statusPref = OTPreferenceKeys.DiscordPresenceStatusKey.get("online")
            let showWhenPaused = OTPreferenceKeys.DiscordShowWhenPausedKey.get(false)

            if isPaused && !showWhenPaused {
                OTGlobalLog.append(level: OTAndroidLogLevel.verbose, tag: Self.logtag,
                                   message: "paused and 'showWhenPaused' disabled → stopping activity")
                await stopActivity()
                return .success(())
            }

            // --- Translator Integration with Cache ---
            // Android: me.bush.translator.Translator.translateBlocking(value,
            // Language.valueOf(targetLang)). That library has no iOS build;
            // Apple's Translation framework needs a SwiftUI session and is
            // not wired here, so every lookup takes the Kotlin failure path:
            // log, fall back to the original text, cache the fallback.
            let translatorEnabled = OTPreferenceKeys.EnableTranslatorKey.get(false)
            var translatedMap: [String: String] = [:]

            if translatorEnabled {
                let contextList = OTPreferenceKeys.TranslatorContextsKey.get("{song}")
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                let targetLang = OTPreferenceKeys.TranslatorTargetLangKey.get("ENGLISH")

                let rawMap: [String: String] = [
                    "{song}": song.song.title,
                    "{artist}": song.artists.map(\.name).joined(separator: ", "),
                    "{album}": song.song.albumName ?? song.album?.title ?? "",
                ]

                for ctx in contextList {
                    guard let value = rawMap[ctx], !otDiscordIsBlank(value) else { continue }
                    let cacheKey = "\(song.song.id):\(ctx):\(targetLang)"
                    if let translated = translationCache[cacheKey] {
                        translatedMap[ctx] = translated
                    } else {
                        OTGlobalLog.append(level: OTAndroidLogLevel.error, tag: Self.logtag,
                                           message: "Translation failed for \(ctx): "
                                               + "translator unavailable on iOS")
                        translatedMap[ctx] = value // fallback original
                        translationCache[cacheKey] = value
                    }
                }
            }
            // --- End Translator ---

            let activityName: String
            switch namePref.uppercased() {
            case "ARTIST":
                activityName = translatedMap["{artist}"]
                    ?? pickSourceValue(pref: namePref, song: song, default: Self.appName)
            case "ALBUM":
                activityName = translatedMap["{album}"]
                    ?? pickSourceValue(pref: namePref, song: song, default: Self.appName)
            case "SONG":
                activityName = translatedMap["{song}"]
                    ?? pickSourceValue(pref: namePref, song: song, default: Self.appName)
            case "APP":
                activityName = Self.appName
            default:
                activityName = pickSourceValue(pref: namePref, song: song, default: Self.appName)
            }

            var activityDetails: String
            switch detailsPref.uppercased() {
            case "ARTIST":
                activityDetails = translatedMap["{artist}"]
                    ?? pickSourceValue(pref: detailsPref, song: song, default: song.song.title)
            case "ALBUM":
                activityDetails = translatedMap["{album}"]
                    ?? pickSourceValue(pref: detailsPref, song: song, default: song.song.title)
            case "SONG":
                activityDetails = translatedMap["{song}"]
                    ?? pickSourceValue(pref: detailsPref, song: song, default: song.song.title)
            case "APP":
                activityDetails = Self.appName
            default:
                activityDetails = pickSourceValue(pref: detailsPref, song: song,
                                                  default: song.song.title)
            }

            // Ensure details are not empty — fallback to song title or app
            // name so Discord shows something.
            if otDiscordIsBlank(activityDetails) {
                activityDetails = otDiscordIsBlank(song.song.title)
                    ? Self.appName : song.song.title
            }

            let joinedArtists = song.artists.map(\.name).joined(separator: ", ")
            var activityState: String
            switch statePref.uppercased() {
            case "ARTIST":
                activityState = translatedMap["{artist}"]
                    ?? pickSourceValue(pref: statePref, song: song, default: joinedArtists)
            case "ALBUM":
                activityState = translatedMap["{album}"]
                    ?? pickSourceValue(pref: statePref, song: song, default: joinedArtists)
            case "SONG":
                activityState = translatedMap["{song}"]
                    ?? pickSourceValue(pref: statePref, song: song, default: joinedArtists)
            case "APP":
                activityState = Self.appName
            default:
                activityState = pickSourceValue(pref: statePref, song: song,
                                                default: joinedArtists)
            }

            if otDiscordIsBlank(activityState) {
                activityState = song.artists.first?.name ?? Self.appName
            }

            let baseSongUrl = "https://music.youtube.com/watch?v=\(song.song.id)"

            let button1Label = OTPreferenceKeys.DiscordActivityButton1LabelKey
                .get("Listen on YouTube Music")
            let button1Enabled = OTPreferenceKeys.DiscordActivityButton1EnabledKey.get(true)
            let button2Label = OTPreferenceKeys.DiscordActivityButton2LabelKey
                .get("Go to OpenTune")
            let button2Enabled = OTPreferenceKeys.DiscordActivityButton2EnabledKey.get(true)

            let button1UrlSource = OTPreferenceKeys.DiscordActivityButton1UrlSourceKey
                .get("songurl")
            let button1CustomUrl = OTPreferenceKeys.DiscordActivityButton1CustomUrlKey.get("")
            let button2UrlSource = OTPreferenceKeys.DiscordActivityButton2UrlSourceKey
                .get("custom")
            let button2CustomUrl = OTPreferenceKeys.DiscordActivityButton2CustomUrlKey
                .get("https://codeberg.org/Arturo254/OpenTune")

            let resolvedButton1Url = resolveUrl(source: button1UrlSource, song: song,
                                                custom: button1CustomUrl)
            let resolvedButton2Url = resolveUrl(source: button2UrlSource, song: song,
                                                custom: button2CustomUrl)

            var buttons: [(String, String)] = []
            if button1Enabled && !otDiscordIsBlank(button1Label),
               let resolvedButton1Url, !otDiscordIsBlank(resolvedButton1Url) {
                buttons.append((button1Label, resolvedButton1Url))
            }
            if button2Enabled && !otDiscordIsBlank(button2Label),
               let resolvedButton2Url, !otDiscordIsBlank(resolvedButton2Url) {
                buttons.append((button2Label, resolvedButton2Url))
            }
            let finalButtons = Array(buttons.prefix(2))

            let activityTypePref = OTPreferenceKeys.DiscordActivityTypeKey.get("LISTENING")
            let resolvedType: OTKizzyRPC.OTType
            switch activityTypePref.uppercased() {
            case "PLAYING": resolvedType = .playing
            case "STREAMING": resolvedType = .streaming
            case "LISTENING": resolvedType = .listening
            case "WATCHING": resolvedType = .watching
            case "COMPETING": resolvedType = .competing
            default: resolvedType = .listening
            }

            let largeImageTypePref = OTPreferenceKeys.DiscordLargeImageTypeKey.get("thumbnail")
            let largeImageCustomPref = OTPreferenceKeys.DiscordLargeImageCustomUrlKey.get("")
            let smallImageTypePref = OTPreferenceKeys.DiscordSmallImageTypeKey.get("artist")
            let smallImageCustomPref = OTPreferenceKeys.DiscordSmallImageCustomUrlKey.get("")

            let resolvedImages = await OTDiscordImageResolver.resolveImagesForSong(song: song)

            OTGlobalLog.append(level: OTAndroidLogLevel.debug, tag: Self.logtag,
                               message: "Resolved images - thumbnail: "
                                   + "\(resolvedImages.thumbnailResolvedId.map { String($0.prefix(40)) } ?? "null"), "
                                   + "artist: \(resolvedImages.artistResolvedId.map { String($0.prefix(40)) } ?? "null")")

            let finalLargeImage: OTRpcImage?
            switch largeImageTypePref.lowercased() {
            case "thumbnail", "song", "album":
                finalLargeImage = createRpcImage(resolvedImages.thumbnailResolvedId)
                    ?? createRpcImage(resolvedImages.thumbnailOriginalUrl)
                    ?? song.song.thumbnailUrl.flatMap {
                        otDiscordIsBlank($0) ? nil : OTRpcImage.externalImage($0)
                    }
            case "artist":
                finalLargeImage = createRpcImage(resolvedImages.artistResolvedId)
                    ?? createRpcImage(resolvedImages.artistOriginalUrl)
                    ?? song.artists.first?.thumbnailUrl.flatMap {
                        otDiscordIsBlank($0) ? nil : OTRpcImage.externalImage($0)
                    }
            case "appicon":
                finalLargeImage = OTRpcImage.externalImage(Self.appIconUrl)
            case "custom":
                if !otDiscordIsBlank(largeImageCustomPref) {
                    finalLargeImage = OTRpcImage.externalImage(largeImageCustomPref)
                } else {
                    finalLargeImage = createRpcImage(resolvedImages.thumbnailResolvedId)
                        ?? createRpcImage(resolvedImages.thumbnailOriginalUrl)
                        ?? song.song.thumbnailUrl.flatMap {
                            otDiscordIsBlank($0) ? nil : OTRpcImage.externalImage($0)
                        }
                }
            case "none", "dontshow":
                finalLargeImage = nil
            default:
                finalLargeImage = createRpcImage(resolvedImages.thumbnailResolvedId)
                    ?? createRpcImage(resolvedImages.thumbnailOriginalUrl)
            }

            let finalSmallImage: OTRpcImage?
            if isPaused {
                finalSmallImage = OTRpcImage.externalImage(Self.pauseImageUrl)
            } else if ["none", "dontshow"].contains(smallImageTypePref.lowercased()) {
                finalSmallImage = nil
            } else if smallImageTypePref.lowercased() == "appicon" {
                finalSmallImage = OTRpcImage.externalImage(Self.appIconUrl)
            } else if smallImageTypePref.lowercased() == "artist" {
                finalSmallImage = createRpcImage(resolvedImages.artistResolvedId)
                    ?? createRpcImage(resolvedImages.artistOriginalUrl)
                    ?? song.artists.first?.thumbnailUrl.flatMap {
                        otDiscordIsBlank($0) ? nil : OTRpcImage.externalImage($0)
                    }
            } else if ["thumbnail", "song", "album"].contains(smallImageTypePref.lowercased()) {
                finalSmallImage = createRpcImage(resolvedImages.thumbnailResolvedId)
                    ?? createRpcImage(resolvedImages.thumbnailOriginalUrl)
                    ?? song.song.thumbnailUrl.flatMap {
                        otDiscordIsBlank($0) ? nil : OTRpcImage.externalImage($0)
                    }
            } else if smallImageTypePref.lowercased() == "custom" {
                if !otDiscordIsBlank(smallImageCustomPref) {
                    finalSmallImage = OTRpcImage.externalImage(smallImageCustomPref)
                } else {
                    finalSmallImage = createRpcImage(resolvedImages.artistResolvedId)
                        ?? createRpcImage(resolvedImages.artistOriginalUrl)
                        ?? song.artists.first?.thumbnailUrl.flatMap {
                            otDiscordIsBlank($0) ? nil : OTRpcImage.externalImage($0)
                        }
                }
            } else {
                finalSmallImage = createRpcImage(resolvedImages.artistResolvedId)
                    ?? createRpcImage(resolvedImages.artistOriginalUrl)
            }

            func otDiscordImageDescription(_ image: OTRpcImage?) -> String {
                switch image {
                case .some(.discordImage(let value)): return "discord:\(value.prefix(30))"
                case .some(.externalImage(let value)): return "external:\(value.prefix(30))"
                case nil: return "null"
                }
            }
            OTGlobalLog.append(level: OTAndroidLogLevel.debug, tag: Self.logtag,
                               message: "Final images - large: "
                                   + "\(otDiscordImageDescription(finalLargeImage)), "
                                   + "small: \(otDiscordImageDescription(finalSmallImage))")

            let largeTextSource = OTPreferenceKeys.DiscordLargeTextSourceKey
                .get("album").lowercased()
            let resolvedLargeText: String?
            switch largeTextSource {
            case "song":
                resolvedLargeText = translatedMap["{song}"] ?? song.song.title
            case "artist":
                resolvedLargeText = translatedMap["{artist}"] ?? song.artists.first?.name
            case "album":
                resolvedLargeText = translatedMap["{album}"] ?? song.song.albumName
                    ?? song.album?.title ?? song.song.title
            case "app":
                resolvedLargeText = Self.appName
            case "custom":
                let custom = OTPreferenceKeys.DiscordLargeTextCustomKey.get("")
                resolvedLargeText = otDiscordIsBlank(custom) ? nil : custom
            case "dontshow":
                resolvedLargeText = nil
            default:
                resolvedLargeText = translatedMap["{album}"] ?? song.song.albumName
                    ?? song.album?.title
            }

            // Derive small text from small image type, prefer translated
            // values when available. (Kotlin interpolates a nullable base
            // as "null on OpenTune"; mirrored here.)
            let sendSmallText: String
            if isPaused {
                sendSmallText = Self.discordPaused
            } else {
                let baseSmallText: String?
                switch smallImageTypePref.lowercased() {
                case "song":
                    baseSmallText = translatedMap["{song}"] ?? song.song.title
                case "artist":
                    baseSmallText = translatedMap["{artist}"] ?? song.artists.first?.name
                case "thumbnail", "album":
                    baseSmallText = translatedMap["{album}"] ?? song.song.albumName
                        ?? song.album?.title
                case "appicon", "app":
                    baseSmallText = Self.appName
                case "custom":
                    baseSmallText = song.artists.first?.name
                default:
                    baseSmallText = translatedMap["{artist}"] ?? song.artists.first?.name
                }
                sendSmallText = "\(baseSmallText ?? "null") on OpenTune"
            }

            let applicationIdToSend = Self.applicationId

            let platformPref = OTPreferenceKeys.DiscordActivityPlatformKey.get("desktop")
            _ = setPlatform(platformPref)

            // song.song.duration is Int seconds, -1 when unknown.
            let hasValidDuration = song.song.duration > 0
            let durationMs: Int64 = hasValidDuration ? Int64(song.song.duration) * 1000 : 0

            let sendStartTime: Int64?
            let sendEndTime: Int64?
            let sendSince: Int64?
            if isPaused && showWhenPaused {
                sendStartTime = nil
                sendEndTime = nil
                sendSince = currentTime
            } else if isPaused && !showWhenPaused {
                // Unreachable (early return above), kept for parity.
                sendStartTime = nil
                sendEndTime = nil
                sendSince = nil
            } else if !isPaused && hasValidDuration {
                sendStartTime = calculatedStartTime
                sendEndTime = calculatedStartTime + durationMs
                sendSince = nil
            } else {
                sendStartTime = nil
                sendEndTime = nil
                sendSince = nil
            }

            OTGlobalLog.append(level: OTAndroidLogLevel.debug, tag: Self.logtag,
                               message: "Timestamps - isPaused=\(isPaused), "
                                   + "showWhenPaused=\(showWhenPaused), "
                                   + "hasValidDuration=\(hasValidDuration), "
                                   + "startTime=\(sendStartTime.map(String.init) ?? "null"), "
                                   + "endTime=\(sendEndTime.map(String.init) ?? "null"), "
                                   + "since=\(sendSince.map(String.init) ?? "null")")

            let safeStatus = ["online", "idle", "dnd", "invisible"]
                .contains(statusPref.lowercased()) ? statusPref : "online"

            // Only include the buttons argument when we actually have
            // buttons to send. (OTKizzyRPC.refreshRPC takes buttons: nil
            // for the no-buttons call, same wire result.)
            let nameWithoutDebugSuffix = activityName.hasSuffix(" Debug")
                ? String(activityName.dropLast(" Debug".count)) : activityName
            do {
                try await refreshRPC(
                    name: nameWithoutDebugSuffix,
                    state: activityState,
                    details: activityDetails,
                    detailsUrl: baseSongUrl,
                    largeImage: finalLargeImage,
                    smallImage: finalSmallImage,
                    largeText: resolvedLargeText ?? "",
                    smallText: sendSmallText,
                    buttons: finalButtons.isEmpty ? nil : finalButtons,
                    startTime: sendStartTime,
                    endTime: sendEndTime,
                    type: resolvedType,
                    statusDisplayType: .state,
                    applicationId: applicationIdToSend,
                    status: safeStatus,
                    since: sendSince)
                OTGlobalLog.append(level: OTAndroidLogLevel.info, tag: Self.logtag,
                                   message: "sending presence name=\(activityName) "
                                       + "details=\(activityDetails) state=\(activityState)")
            } catch {
                OTGlobalLog.append(level: OTAndroidLogLevel.error, tag: Self.logtag,
                                   message: "updatePresence failed: \(error)")
                throw error
            }
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    // suspend fun refreshActivity(song, currentPlaybackTimeMillis, isPaused)
    //     = runCatching { updateSong(...).getOrThrow() } with error logging
    //     to both Timber and GlobalLog before rethrowing.
    func refreshActivity(
        song: OTDBSong,
        currentPlaybackTimeMillis: Int64,
        isPaused: Bool = false
    ) async -> Result<Void, Error> {
        switch await updateSong(song: song,
                                currentPlaybackTimeMillis: currentPlaybackTimeMillis,
                                isPaused: isPaused) {
        case .success:
            return .success(())
        case .failure(let error):
            let msg = (error as NSError).localizedDescription
            OTGlobalLog.append(level: OTAndroidLogLevel.error, tag: "DiscordRPC",
                               message: "refreshActivity updateSong failed: \(msg)")
            OTGlobalLog.append(level: OTAndroidLogLevel.error, tag: "DiscordRPC",
                               message: "refreshActivity updateSong failed: \(msg)\n"
                                   + Thread.callStackSymbols.joined(separator: "\n"))
            return .failure(error)
        }
    }
}

// MARK: - utils/DiscordSocialSdkBridge.kt (268 lines)

// JNI bridge to the official Discord Social SDK (discordpp::Client), used
// for Rich Presence via proper OAuth2 (PKCE, public client) account-linking
// — replaces the legacy kizzy token-scraping and gateway-impersonation path.
//
// Usage is a single, sequential flow (create -> authorize -> exchange code
// for token -> connect -> update presence), so each pending native call is
// tracked with a single CompletableDeferred rather than a request-id map;
// callers must not overlap calls of the same kind.
//
// iOS CAPTION: there is no discord_partner_sdk binary in this build (the
// Android .aar/.so + discord_bridge JNI layer have no iOS counterpart
// linked), so isAvailable is false and every public function takes exactly
// the Kotlin unavailable path: no-op / failure result with UNAVAILABLE_ERROR,
// never a crash. The full state machine — pending continuations, callback
// pump, result callbacks, ActivityType ordinals — is ported faithfully
// behind native* stubs so linking Discord's iOS Social SDK later only
// means filling in those stubs and flipping isAvailable.
enum OTDiscordSocialSdkBridge {
    private static let unavailableError =
        "Discord Social SDK not available in this build (discord_partner_sdk.aar missing)"

    // False when discord_partner_sdk.aar wasn't present at build time —
    // every public function below becomes a no-op/failure instead of
    // throwing UnsatisfiedLinkError. (Android loads "discord_partner_sdk"
    // then "discord_bridge" via System.loadLibrary; see the Kotlin comment
    // on JNI_OnLoad ordering. No equivalent load exists on iOS.)
    static let isAvailable: Bool = false

    // BuildConfig.DISCORD_SOCIAL_SDK_CLIENT_ID — injected at build time on
    // Android; placeholder here, set from build config before enabling.
    static var clientIdString: String = ""

    // True only if both the binary SDK is loaded and a valid client ID was
    // injected at build time.
    static var isConfigured: Bool {
        isAvailable && Int64(clientIdString) != nil
    }

    struct AuthorizeResult: Equatable {
        var success: Bool
        var code: String
        var redirectUri: String
        var error: String
    }

    struct TokenResult: Equatable {
        var success: Bool
        var accessToken: String
        var refreshToken: String
        var expiresIn: Int
        var scopes: String
        var error: String
    }

    struct SimpleResult: Equatable {
        var success: Bool
        var error: String
    }

    // CompletableDeferred<T> -> CheckedContinuation<T, Never>, one pending
    // slot per call kind, guarded by a lock (JNI callbacks arrived on SDK
    // threads; native iOS callbacks would too).
    private static let lock = NSLock()
    private static var pendingAuthorize: CheckedContinuation<AuthorizeResult, Never>?
    private static var pendingToken: CheckedContinuation<TokenResult, Never>?
    private static var pendingUpdateToken: CheckedContinuation<SimpleResult, Never>?
    private static var pendingUpdateRichPresence: CheckedContinuation<SimpleResult, Never>?

    private static var onStatusChangedListener:
        ((_ status: Int, _ error: Int, _ errorDetail: Int) -> Void)?

    static func setStatusChangedListener(
        _ listener: ((_ status: Int, _ error: Int, _ errorDetail: Int) -> Void)?
    ) {
        lock.lock(); defer { lock.unlock() }
        onStatusChangedListener = listener
    }

    private static var pumpTask: Task<Void, Never>?

    // The SDK queues callback results internally and only delivers them
    // when nativeRunCallbacks is pumped — it does not dispatch them on its
    // own. Runs for as long as the client exists (started here, never
    // explicitly stopped since this is a process-lifetime singleton),
    // matching the "call periodically, e.g. once per frame" guidance in
    // discordpp.h. Kotlin: CoroutineScope(Dispatchers.Default) loop with
    // delay(50L).
    private static func startCallbackPump() {
        lock.lock()
        pumpTask?.cancel()
        pumpTask = Task.detached {
            while !Task.isCancelled {
                nativeRunCallbacks()
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }
        lock.unlock()
    }

    // True once createClient has succeeded in this process — the native
    // g_client is a process-lifetime singleton, so a fresh process always
    // starts back at false, even if the user linked their account in a
    // previous run.
    private(set) static var isClientCreated: Bool = false

    static func createClient() -> Bool {
        if !isAvailable { return false }
        let created = nativeCreateClient()
        lock.lock()
        isClientCreated = created
        lock.unlock()
        if created { startCallbackPump() }
        return created
    }

    static func defaultPresenceScopes() -> String {
        isAvailable ? nativeGetDefaultPresenceScopes() : ""
    }

    static func authorize(clientId: Int64, scopes: String) async -> AuthorizeResult {
        if !isAvailable {
            return AuthorizeResult(success: false, code: "", redirectUri: "",
                                   error: unavailableError)
        }
        return await withCheckedContinuation { continuation in
            lock.lock()
            pendingAuthorize = continuation
            lock.unlock()
            nativeAuthorize(clientId: clientId, scopes: scopes)
        }
    }

    static func getToken(applicationId: Int64, code: String,
                         redirectUri: String) async -> TokenResult {
        if !isAvailable {
            return TokenResult(success: false, accessToken: "", refreshToken: "",
                               expiresIn: 0, scopes: "", error: unavailableError)
        }
        return await withCheckedContinuation { continuation in
            lock.lock()
            pendingToken = continuation
            lock.unlock()
            nativeGetToken(applicationId: applicationId, code: code, redirectUri: redirectUri)
        }
    }

    static func updateToken(accessToken: String) async -> SimpleResult {
        if !isAvailable { return SimpleResult(success: false, error: unavailableError) }
        return await withCheckedContinuation { continuation in
            lock.lock()
            pendingUpdateToken = continuation
            lock.unlock()
            nativeUpdateToken(accessToken: accessToken)
        }
    }

    // Exchanges a stored refresh token for a new access token, without the
    // user re-authorizing.
    static func refreshToken(applicationId: Int64,
                             refreshToken: String) async -> TokenResult {
        if !isAvailable {
            return TokenResult(success: false, accessToken: "", refreshToken: "",
                               expiresIn: 0, scopes: "", error: unavailableError)
        }
        return await withCheckedContinuation { continuation in
            lock.lock()
            pendingToken = continuation
            lock.unlock()
            nativeRefreshToken(applicationId: applicationId, refreshToken: refreshToken)
        }
    }

    static func connect() { if isAvailable { nativeConnect() } }

    static func disconnect() { if isAvailable { nativeDisconnect() } }

    static func isAuthenticated() -> Bool { isAvailable && nativeIsAuthenticated() }

    // Matches discordpp::ActivityTypes ordinals — pass the raw value
    // through, no mapping needed.
    enum ActivityType {
        static let playing = 0
        static let streaming = 1
        static let listening = 2
        static let watching = 3
        static let competing = 5
    }

    static func updateRichPresence(
        activityType: Int = ActivityType.listening,
        details: String,
        detailsUrl: String? = nil,
        state: String,
        largeImageUrl: String? = nil,
        largeImageText: String? = nil,
        smallImageUrl: String? = nil,
        smallImageText: String? = nil,
        startTimestampMs: Int64 = 0,
        endTimestampMs: Int64 = 0,
        button1Label: String? = nil,
        button1Url: String? = nil,
        button2Label: String? = nil,
        button2Url: String? = nil
    ) async -> SimpleResult {
        if !isAvailable { return SimpleResult(success: false, error: unavailableError) }
        return await withCheckedContinuation { continuation in
            lock.lock()
            pendingUpdateRichPresence = continuation
            lock.unlock()
            nativeUpdateRichPresence(
                activityType: activityType, details: details, detailsUrl: detailsUrl,
                state: state, largeImageUrl: largeImageUrl, largeImageText: largeImageText,
                smallImageUrl: smallImageUrl, smallImageText: smallImageText,
                startTimestampMs: startTimestampMs, endTimestampMs: endTimestampMs,
                button1Label: button1Label, button1Url: button1Url,
                button2Label: button2Label, button2Url: button2Url)
        }
    }

    static func clearRichPresence() { if isAvailable { nativeClearRichPresence() } }

    struct CurrentUser: Equatable {
        var displayName: String
        var username: String
        var avatarUrl: String?
    }

    // Only populated once the client's websocket status reaches `Ready`
    // (see discordpp.h's Client::Status) — returns nil before that, or if
    // there's no client in this process.
    static func currentUser() -> CurrentUser? {
        if !isAvailable { return nil }
        guard let displayName = nativeGetCurrentUserDisplayName() else { return nil }
        let username = nativeGetCurrentUserUsername() ?? displayName
        let avatarUrl = nativeGetCurrentUserAvatarUrl()
        return CurrentUser(displayName: displayName, username: username, avatarUrl: avatarUrl)
    }

    // Called from native code (JNI static method lookups on Android) — do
    // not rename without updating the native bridge's callback wiring.
    private static func onStatusChanged(status: Int, error: Int, errorDetail: Int) {
        lock.lock()
        let listener = onStatusChangedListener
        lock.unlock()
        listener?(status, error, errorDetail)
    }

    private static func onAuthorizeResult(success: Bool, code: String,
                                          redirectUri: String, error: String) {
        lock.lock()
        let pending = pendingAuthorize
        pendingAuthorize = nil
        lock.unlock()
        pending?.resume(returning: AuthorizeResult(success: success, code: code,
                                                   redirectUri: redirectUri, error: error))
    }

    private static func onTokenResult(success: Bool, accessToken: String,
                                      refreshToken: String, expiresIn: Int,
                                      scopes: String, error: String) {
        lock.lock()
        let pending = pendingToken
        pendingToken = nil
        lock.unlock()
        pending?.resume(returning: TokenResult(success: success, accessToken: accessToken,
                                               refreshToken: refreshToken,
                                               expiresIn: expiresIn, scopes: scopes,
                                               error: error))
    }

    private static func onUpdateTokenResult(success: Bool, error: String) {
        lock.lock()
        let pending = pendingUpdateToken
        pendingUpdateToken = nil
        lock.unlock()
        pending?.resume(returning: SimpleResult(success: success, error: error))
    }

    private static func onUpdateRichPresenceResult(success: Bool, error: String) {
        lock.lock()
        let pending = pendingUpdateRichPresence
        pendingUpdateRichPresence = nil
        lock.unlock()
        pending?.resume(returning: SimpleResult(success: success, error: error))
    }

    // private external fun native* — JNI declarations on Android. iOS stubs:
    // unreachable while isAvailable is false; fill in against Discord's iOS
    // Social SDK (discordpp) when it is linked. The on*Result callbacks
    // above are what the native side must invoke, exactly as the JNI
    // bridge did.
    private static func nativeCreateClient() -> Bool { false }
    private static func nativeRunCallbacks() {}
    private static func nativeGetDefaultPresenceScopes() -> String { "" }
    private static func nativeAuthorize(clientId: Int64, scopes: String) {}
    private static func nativeGetToken(applicationId: Int64, code: String,
                                       redirectUri: String) {}
    private static func nativeUpdateToken(accessToken: String) {}
    private static func nativeRefreshToken(applicationId: Int64, refreshToken: String) {}
    private static func nativeConnect() {}
    private static func nativeDisconnect() {}
    private static func nativeIsAuthenticated() -> Bool { false }
    private static func nativeUpdateRichPresence(
        activityType: Int, details: String, detailsUrl: String?, state: String,
        largeImageUrl: String?, largeImageText: String?,
        smallImageUrl: String?, smallImageText: String?,
        startTimestampMs: Int64, endTimestampMs: Int64,
        button1Label: String?, button1Url: String?,
        button2Label: String?, button2Url: String?
    ) {}
    private static func nativeClearRichPresence() {}
    private static func nativeGetCurrentUserDisplayName() -> String? { nil }
    private static func nativeGetCurrentUserUsername() -> String? { nil }
    private static func nativeGetCurrentUserAvatarUrl() -> String? { nil }
}

// MARK: - utils/DiscordSocialSdkInitCompat.kt (33 lines)

// Reflection wrapper around `com.discord.socialsdk.DiscordSocialSdkInit`, a
// plain static-methods class shipped inside discord_partner_sdk.aar. That
// AAR is Discord's proprietary binary and isn't committed to the repo, so
// builds without it locally present can't reference the class directly — a
// compile-time import would break the whole app's build, not just the
// Discord feature. Reflection keeps everything else buildable; when the
// class isn't on the classpath, these calls just no-op/return null,
// matching OTDiscordSocialSdkBridge's own isAvailable degradation.
//
// iOS: NSClassFromString is the Class.forName equivalent; Activity ->
// UIViewController, Context -> the SDK's application-context object. The
// class is absent in this build, so both calls no-op/return nil exactly as
// on an Android build without the .aar.
enum OTDiscordSocialSdkInitCompat {
    private static let className = "com.discord.socialsdk.DiscordSocialSdkInit"

    // private val clazz: Class<*>? = runCatching { Class.forName(CLASS_NAME) }.getOrNull()
    private static let clazz: AnyClass? = NSClassFromString(className)

    static func setEngineActivity(_ viewController: UIViewController) {
        guard let cls = clazz as? NSObject.Type else { return }
        // cls.getMethod("setEngineActivity", Activity::class.java).invoke(null, activity)
        let selector = Selector(("setEngineActivity:"))
        if cls.responds(to: selector) {
            _ = cls.perform(selector, with: viewController)
        }
    }

    static func getApplicationContext() -> AnyObject? {
        guard let cls = clazz as? NSObject.Type else { return nil }
        // cls.getMethod("getApplicationContext").invoke(null) as? Context
        let selector = Selector(("getApplicationContext"))
        guard cls.responds(to: selector),
              let result = cls.perform(selector) else { return nil }
        return result.takeUnretainedValue()
    }
}

// MARK: - utils/DiscordSocialSdkTokenStore.kt (38 lines)

// Stores the Discord Social SDK access/refresh tokens in an
// Android-Keystore-backed encrypted file (EncryptedSharedPreferences,
// AES256_GCM master key, AES256_SIV key encryption, AES256_GCM value
// encryption), unlike the legacy kizzy path's plaintext DataStore
// DiscordTokenKey.
//
// iOS: the Keychain is the Keystore equivalent — generic-password items
// under service "discord_social_sdk_tokens" (the Android FILE_NAME),
// accessible after first unlock, this device only. The exact Android key
// strings are not copied; account names below are placeholders with the
// same roles. Requires `import Security` in the file header.
enum OTDiscordSocialSdkTokenStore {
    private static let fileName = "discord_social_sdk_tokens"
    private static let keyAccessToken = "access_token" // placeholder account name
    private static let keyRefreshToken = "refresh_token" // placeholder account name

    private static func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: fileName,
            kSecAttrAccount as String: account,
        ]
    }

    private static func otDiscordKeychainSet(_ value: String, account: String) {
        let data = Data(value.utf8)
        var query = baseQuery(account: account)
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        if status == errSecSuccess {
            SecItemUpdate(query as CFDictionary,
                          [kSecValueData as String: data] as CFDictionary)
        } else {
            query[kSecValueData as String] = data
            query[kSecAttrAccessible as String] =
                kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(query as CFDictionary, nil)
        }
    }

    private static func otDiscordKeychainGet(account: String) -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // fun save(context, accessToken, refreshToken) — edit().putString x2.apply()
    static func save(accessToken: String, refreshToken: String) {
        otDiscordKeychainSet(accessToken, account: keyAccessToken)
        otDiscordKeychainSet(refreshToken, account: keyRefreshToken)
    }

    static func accessToken() -> String? {
        otDiscordKeychainGet(account: keyAccessToken)
    }

    static func refreshToken() -> String? {
        otDiscordKeychainGet(account: keyRefreshToken)
    }

    // fun clear(context) — edit().clear().apply(): every entry in the file.
    static func clear() {
        SecItemDelete(baseQuery(account: keyAccessToken) as CFDictionary)
        SecItemDelete(baseQuery(account: keyRefreshToken) as CFDictionary)
    }
}

// MARK: - utils/GlobalLog.kt (61 lines)

// data class LogEntry(time, level, tag, message) and object GlobalLog are
// already ported as OTLogEntry / OTGlobalLog in
// InnerTubeModels/CanvasShazam.swift (MAX_ENTRIES 500, StateFlow snapshot,
// "HH:mm:ss.SSS" format, V/D/I/W/E level letters, GlobalLogTree). Reused
// here under OTUtils* names so this part does not split the log store into
// two buffers; behaviour is identical, including append/clear/format.
typealias OTUtilsLogEntry = OTLogEntry

enum OTUtilsGlobalLog {
    static let maxEntries = 500 // private const val MAX_ENTRIES

    // val logs = _logs.asStateFlow() — snapshot read.
    static var logs: [OTUtilsLogEntry] { OTGlobalLog.logs }

    static func append(level: Int, tag: String?, message: String) {
        OTGlobalLog.append(level: level, tag: tag, message: message)
    }

    static func clear() {
        OTGlobalLog.clear()
    }

    // fun format(entry): "[HH:mm:ss.SSS] L/tag: message"
    static func format(_ entry: OTUtilsLogEntry) -> String {
        OTGlobalLog.format(entry)
    }
}

// class GlobalLogTree : Timber.Tree() — forwards logs to GlobalLog,
// swallowing any exception. OTGlobalLogTree is the existing port.
struct OTUtilsGlobalLogTree {
    private let tree = OTGlobalLogTree()

    func log(priority: Int, tag: String?, message: String, error: Error? = nil) {
        // try { GlobalLog.append(priority, tag, final) } catch { /* swallow */ }
        tree.log(priority: priority, tag: tag, message: message, error: error)
    }
}

// MARK: - utils/HapticUtils.kt (284 lines)

// enum class HapticType — raw values keep the Kotlin case names.
enum OTHapticType: String, CaseIterable {
    case click = "Click"
    case toggleOn = "ToggleOn"
    case toggleOff = "ToggleOff"
    case confirm = "Confirm"
    case reject = "Reject"
    case longPress = "LongPress"
    case keyboard = "Keyboard"
    case segmentTick = "SegmentTick"
    case segmentFrequentTick = "SegmentFrequentTick"
    case dragStart = "DragStart"
    case gestureEnd = "GestureEnd"
}

// class HapticManager(view, enabled = true)
// iOS: View.performHapticFeedback(constant, FLAG_IGNORE_GLOBAL_SETTING) ->
// UIKit feedback generators (no view needed; the weak view is kept only
// for call-site parity with the Kotlin constructor). Android's API-level
// fallbacks (TOGGLE_ON/OFF, DRAG_START, GESTURE_END need API 34;
// CONFIRM/REJECT, SEGMENT_TICK/SEGMENT_FREQUENT_TICK need API 30, else
// CONTEXT_CLICK / LONG_PRESS / CLOCK_TICK) collapse on iOS 17, where every
// mapped generator exists; the constant each type maps from is noted per
// case. FLAG_IGNORE_GLOBAL_SETTING has no iOS equivalent — the system
// haptics setting always applies, and `enabled` is the in-app gate,
// exactly as in Kotlin.
final class OTHapticManager {
    private weak var view: UIView?
    private let enabled: Bool

    init(view: UIView? = nil, enabled: Bool = true) {
        self.view = view
        self.enabled = enabled
    }

    func perform(_ type: OTHapticType = .click) {
        if !enabled { return }
        // UIKit feedback generators must fire on the main thread
        // (View.performHapticFeedback was likewise UI-thread only).
        if !Thread.isMainThread {
            DispatchQueue.main.async { [weak self] in self?.perform(type) }
            return
        }

        switch type {
        case .click:
            // HapticFeedbackConstants.CONTEXT_CLICK
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .toggleOn, .toggleOff:
            // TOGGLE_ON / TOGGLE_OFF (API 34+), else CONTEXT_CLICK
            UISelectionFeedbackGenerator().selectionChanged()
        case .confirm:
            // CONFIRM (API 30+), else LONG_PRESS
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .reject:
            // REJECT (API 30+), else LONG_PRESS
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .longPress:
            // LONG_PRESS
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case .keyboard:
            // KEYBOARD_TAP
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .segmentTick, .segmentFrequentTick:
            // SEGMENT_TICK / SEGMENT_FREQUENT_TICK (API 30+), else CLOCK_TICK
            UISelectionFeedbackGenerator().selectionChanged()
        case .dragStart:
            // DRAG_START (API 34+), else LONG_PRESS
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .gestureEnd:
            // GESTURE_END (API 34+), else CONTEXT_CLICK
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        _ = view
    }

    func click() { perform(.click) }

    func toggleOn() { perform(.toggleOn) }

    func toggleOff() { perform(.toggleOff) }

    func toggle(enabled: Bool) {
        perform(enabled ? .toggleOn : .toggleOff)
    }

    func confirm() { perform(.confirm) }

    func reject() { perform(.reject) }

    func longPress() { perform(.longPress) }

    func keyboard() { perform(.keyboard) }

    func segmentTick() { perform(.segmentTick) }

    func segmentFrequentTick() { perform(.segmentFrequentTick) }

    func dragStart() { perform(.dragStart) }

    func gestureEnd() { perform(.gestureEnd) }
}

// @Composable fun rememberHaptic(enabled = true): HapticManager
// remember(view, enabled) identity -> @State-held manager in this wrapper;
// recreated when `enabled` changes, as remember's keys do.
@propertyWrapper
struct OTRememberHaptic: DynamicProperty {
    let enabled: Bool
    @StateObject private var box = OTHapticManagerBox()

    init(enabled: Bool = true) {
        self.enabled = enabled
    }

    var wrappedValue: OTHapticManager {
        box.manager(enabled: enabled)
    }
}

final class OTHapticManagerBox: ObservableObject {
    private var cached: OTHapticManager?
    private var cachedEnabled: Bool?

    func manager(enabled: Bool) -> OTHapticManager {
        if let cached, cachedEnabled == enabled {
            return cached
        }
        let created = OTHapticManager(enabled: enabled)
        cached = created
        cachedEnabled = enabled
        return created
    }
}

// Non-Compose convenience equivalent of rememberHaptic(enabled) for call
// sites outside a View (fresh manager per call; prefer @OTRememberHaptic
// inside SwiftUI views for remember() identity).
func otRememberHaptic(enabled: Bool = true) -> OTHapticManager {
    OTHapticManager(enabled: enabled)
}

// MARK: - utils/LocalMediaScanner.kt (377 lines)
// iOS caption: there is no device-wide MediaStore on iOS and no permission
// that enumerates the user's audio files. The exact Android scan() query
// (IS_MUSIC != 0, folder LIKE filter, dead-row cleanup) therefore maps to
// scanning URLs the user explicitly imported through the Files picker /
// "Open in" (security-scoped bookmarks are the caller's job; pass resolved
// file URLs). Everything downstream of the cursor — tag fallback order,
// Unknown title/artist, LM-prefixed ids, upsert preserving liked/inLibrary/
// totalPlayTime, artist-map replacement, embedded-art file, folder filter
// by last path segment, dead-row cleanup — is ported line-by-line.
// Embedded tags: Android MediaMetadataRetriever -> injected hook (parent
// wires AVFoundation AVURLAsset commonMetadata; this part stays
// Foundation-only so it compiles without AVFoundation imported).

struct OTUtilEmbeddedTags {
    var title: String?
    var artist: String?
    var albumArtist: String?
    var album: String?
    var year: Int?
    var durationMs: Int64?
    var embeddedArt: Data?
}

@MainActor
final class OTUtilLocalMediaScanner {
    /// Stable id prefix for songs sourced from on-device audio. (LOCAL_SONG_ID_PREFIX)
    static let localSongIdPrefix = "LM"
    /// Sentinel meaning "no folder filter" in SelectedLocalFoldersKey-style sets.
    static let allFoldersSentinel = "Todas"

    /// MediaMetadataRetriever equivalent; nil = no embedded tags readable.
    var extractEmbeddedTagsHook: (URL) async -> OTUtilEmbeddedTags? = { _ in nil }

    init() {}

    /// One imported file plus whatever the (former MediaStore) index knew.
    /// On iOS the index fields are normally nil and the tag fallback runs,
    /// exactly as Android does for untagged/mislabelled files.
    struct OTUtilLocalFileEntry {
        var url: URL
        var mediaStoreId: Int64? = nil      // nil on iOS -> hash id (scanUri style)
        var storeTitle: String? = nil
        var storeArtist: String? = nil
        var storeAlbumArtist: String? = nil
        var albumName: String? = nil
        var storeYear: Int? = nil
        var durationMs: Int64 = 0
        var dateModifiedSec: Int64 = 0
        var filePath: String? = nil
    }

    /// scan(context, database, selectedFolders): Int
    /// @param selectedFolders when non-empty (and not containing the "all
    /// folders" sentinel), restricts both the scan and the dead-row cleanup
    /// to files whose parent folder name matches one of these. Tracks
    /// outside the selected folders are left untouched.
    @discardableResult
    func scan(entries: [OTUtilLocalFileEntry],
              database: OTDatabaseDao,
              selectedFolders: Set<String> = []) async -> Int {
        let folderFilter: Set<String>? =
            (selectedFolders.isEmpty || selectedFolders.contains(Self.allFoldersSentinel))
                ? nil : selectedFolders

        // Android selection: IS_MUSIC != 0 AND (DATA LIKE %/folder/% OR ...)
        let filtered = entries.filter { entry in
            guard let folderFilter else { return true }
            let path = entry.filePath ?? entry.url.path
            return folderFilter.contains { path.contains("/\($0)/") }
        }

        var count = 0
        var seenSongIds = Set<String>()
        var scannedParentPaths = Set<String>()

        for entry in filtered {
            let contentUri = entry.url
            scannedParentPaths.insert(entry.url.deletingLastPathComponent().path)
            let storeTitle = entry.storeTitle
            let storeArtist = entry.storeArtist.flatMap { Self.isUnknownTag($0) ? nil : $0 }
            let storeAlbumArtist = entry.storeAlbumArtist.flatMap { Self.isUnknownTag($0) ? nil : $0 }
            let albumName = entry.albumName.flatMap { Self.isUnknownTag($0) ? nil : $0 }
            let storeYear = entry.storeYear.flatMap { $0 > 0 ? $0 : nil }
            let durationMs = entry.durationMs
            let dateModifiedSec = entry.dateModifiedSec
            let filePath = entry.filePath

            // MediaStore's tag indexing misses/mislabels artists on plenty of
            // real-world files; fall back to embedded tags only when needed.
            let needsTagFallback = (storeTitle?.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
                || storeArtist == nil || storeYear == nil
            let tags = needsTagFallback ? await extractEmbeddedTags(url: contentUri) : nil

            let title = storeTitle.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
                ?? tags?.title ?? "Unknown title"
            let artistName = storeArtist
                ?? storeAlbumArtist
                ?? tags?.artist
                ?? tags?.albumArtist
                ?? "Unknown artist"
            let year = storeYear ?? tags?.year

            // Prefer embedded art when the tag fallback already ran;
            // otherwise point at the track's own URI and let the thumbnail
            // fetcher resolve it lazily at display time.
            let thumbnailUrl = tags?.embeddedArt.flatMap { saveEmbeddedArt(sourceUrl: contentUri, art: $0) }
                ?? contentUri.absoluteString

            let songId = entry.mediaStoreId.map { "\(Self.localSongIdPrefix)\($0)" }
                ?? "\(Self.localSongIdPrefix)\(Self.stableHash(contentUri.absoluteString))"
            seenSongIds.insert(songId)
            let now = Date()
            let dateModified: Date? = dateModifiedSec > 0
                ? Date(timeIntervalSince1970: TimeInterval(dateModifiedSec)) : nil

            // Guardar la ruta completa del archivo
            let localPath: String
            if let filePath, !filePath.trimmingCharacters(in: .whitespaces).isEmpty {
                localPath = URL(fileURLWithPath: filePath).absoluteString
            } else {
                localPath = contentUri.absoluteString
            }

            await upsertLocalSong(
                database: database,
                songId: songId,
                title: title,
                artistName: artistName,
                durationSec: durationMs > 0 ? Int(durationMs / 1000) : -1,
                thumbnailUrl: thumbnailUrl,
                albumName: albumName,
                year: year,
                dateModified: dateModified,
                localPath: localPath,
                now: now)

            count += 1
        }

        // Drop library rows for scanned tracks whose file no longer exists.
        // Android only touches numeric MediaStore ids here; iOS ids are
        // hash-based, so eligibility is instead: LM id, not seen this pass,
        // inside a folder actually scanned this pass (rows outside the
        // current selection weren't looked at, so they can't be judged dead),
        // and the backing file is really gone.
        for item in database.localSongs()
        where item.song.id.hasPrefix(Self.localSongIdPrefix)
            && !seenSongIds.contains(item.song.id)
            && (folderFilter == nil
                || Self.folderNameOfLocalPath(item.song.localPath).map { folderFilter!.contains($0) } == true)
            && Self.parentPathOfLocalPath(item.song.localPath).map { scannedParentPaths.contains($0) } == true
            && !Self.localPathIsAlive(item.song.localPath) {
            database.delete(item.song)
        }

        cleanUpDeadScanUriSongs(database: database)

        return count
    }

    /// Convenience: scan plain imported file URLs (Files import only).
    @discardableResult
    func scan(urls: [URL], database: OTDatabaseDao,
              selectedFolders: Set<String> = []) async -> Int {
        await scan(entries: urls.map { OTUtilLocalFileEntry(url: $0) },
                   database: database, selectedFolders: selectedFolders)
    }

    /// Removes isLocal rows added via scanUri whose backing file/content URI
    /// can no longer be opened. (Android: non-numeric id suffix; iOS: every
    /// LM id is hash-based, so liveness of the file itself is the test, and
    /// rows with a missing/unparseable localPath are removed, as in Kotlin.)
    private func cleanUpDeadScanUriSongs(database: OTDatabaseDao) {
        database.localSongs()
            .filter { $0.song.id.hasPrefix(Self.localSongIdPrefix) }
            .filter { songItem in
                guard let path = songItem.song.localPath,
                      URL(string: path) != nil else { return true }
                return !Self.localPathIsAlive(path)
            }
            .forEach { database.delete($0.song) }
    }

    private static func localPathIsAlive(_ localPath: String?) -> Bool {
        guard let localPath, let url = URL(string: localPath) else { return false }
        if url.isFileURL {
            return FileManager.default.fileExists(atPath: url.path)
        }
        // Non-file content URIs cannot be probed synchronously on iOS;
        // treat as alive rather than deleting library rows blindly.
        return true
    }

    /// Same "last path segment" matching the folder-filter UI uses.
    private static func folderNameOfLocalPath(_ localPath: String?) -> String? {
        guard let parent = parentPathOfLocalPath(localPath) else { return nil }
        let name = (parent as NSString).lastPathComponent
        return name.isEmpty ? nil : name
    }

    private static func parentPathOfLocalPath(_ localPath: String?) -> String? {
        guard let localPath,
              !localPath.trimmingCharacters(in: .whitespaces).isEmpty,
              let url = URL(string: localPath) else { return nil }
        let path = url.isFileURL ? url.path : (url.path.isEmpty ? nil : url.path)
        guard let path, !path.isEmpty else { return nil }
        return (path as NSString).deletingLastPathComponent
    }

    /// Cheap folder discovery (no tag fallback, no DB writes) so the folder
    /// picker lists every folder among the imported files.
    func listAvailableFolders(urls: [URL]) -> [String] {
        var folders = Set<String>()
        for url in urls {
            let name = url.deletingLastPathComponent().lastPathComponent
            if !name.trimmingCharacters(in: .whitespaces).isEmpty {
                folders.insert(name)
            }
        }
        return folders.sorted()
    }

    /// Scans a single arbitrary file URL (e.g. from "Open in") and upserts
    /// it into the library the same way scan() does.
    @discardableResult
    func scanUri(url: URL, database: OTDatabaseDao) async -> OTDBSong? {
        let displayName = url.lastPathComponent.isEmpty ? nil : url.lastPathComponent

        let tags = await extractEmbeddedTags(url: url)
        let title = tags?.title
            ?? displayName.flatMap { name -> String? in
                let base = (name as NSString).deletingPathExtension
                return base.trimmingCharacters(in: .whitespaces).isEmpty ? nil : base
            }
            ?? "Unknown title"
        let artistName = tags?.artist ?? tags?.albumArtist ?? "Unknown artist"
        let thumbnailUrl = tags?.embeddedArt.flatMap { saveEmbeddedArt(sourceUrl: url, art: $0) }

        let songId = "\(Self.localSongIdPrefix)\(Self.stableHash(url.absoluteString))"
        await upsertLocalSong(
            database: database,
            songId: songId,
            title: title,
            artistName: artistName,
            durationSec: tags?.durationMs.flatMap { $0 > 0 ? Int($0 / 1000) : nil } ?? -1,
            thumbnailUrl: thumbnailUrl,
            albumName: tags?.album,
            year: tags?.year,
            dateModified: nil,
            localPath: url.absoluteString,
            now: Date())

        return database.song(songId: songId)
    }

    private func upsertLocalSong(
        database: OTDatabaseDao,
        songId: String,
        title: String,
        artistName: String,
        durationSec: Int,
        thumbnailUrl: String?,
        albumName: String?,
        year: Int?,
        dateModified: Date?,
        localPath: String,
        now: Date
    ) async {
        await database.withTransaction { dao in
            let existing = dao.song(songId: songId)

            dao.upsert(OTSongEntity(
                id: songId,
                title: title,
                duration: durationSec,
                thumbnailUrl: thumbnailUrl ?? existing?.song.thumbnailUrl,
                albumName: albumName,
                year: year,
                dateModified: dateModified,
                liked: existing?.song.liked ?? false,
                likedDate: existing?.song.likedDate,
                totalPlayTime: existing?.song.totalPlayTime ?? 0,
                inLibrary: existing?.song.inLibrary ?? now,
                isLocal: true,
                localPath: localPath))

            let currentMaps = dao.songArtistMap(songId: songId)
            let currentArtistNames = currentMaps.compactMap { dao.artist(id: $0.artistId)?.artist.name }
            if currentMaps.isEmpty || currentArtistNames != [artistName] {
                currentMaps.forEach { dao.delete($0) }
                let artistId = dao.artistByName(name: artistName)?.id
                    ?? OTArtistEntity.generateArtistId()
                dao.insert(OTArtistEntity(id: artistId, name: artistName))
                dao.insert(OTSongArtistMap(songId: songId, artistId: artistId, position: 0))
            }
        }
    }

    /// MD5 hex, first 16 chars (Kotlin String.stableHash()).
    static func stableHash(_ string: String) -> String {
        String(OTUtilStringUtils.md5(string).prefix(16))
    }

    private func saveEmbeddedArt(sourceUrl: URL, art: Data) -> String? {
        do {
            let dir = try FileManager.default.url(
                for: .documentDirectory, in: .userDomainMask,
                appropriateFor: nil, create: true)
                .appendingPathComponent("local_album_art", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let file = dir.appendingPathComponent("\(Self.stableHash(sourceUrl.absoluteString)).jpg")
            try art.write(to: file)
            return file.absoluteString
        } catch {
            return nil
        }
    }

    private static func isUnknownTag(_ string: String) -> Bool {
        string.trimmingCharacters(in: .whitespaces).isEmpty
            || string.caseInsensitiveCompare("<unknown>") == .orderedSame
    }

    /// Reads ID3/Vorbis/etc tags embedded in the file itself
    /// (MediaMetadataRetriever -> injected AVFoundation hook), applying the
    /// same <unknown>/blank filtering and year truncation as Kotlin.
    private func extractEmbeddedTags(url: URL) async -> OTUtilEmbeddedTags? {
        guard var tags = await extractEmbeddedTagsHook(url) else { return nil }
        func clean(_ value: String?) -> String? {
            value.flatMap { Self.isUnknownTag($0) ? nil : $0 }
        }
        tags.title = clean(tags.title)
        tags.artist = clean(tags.artist)
        tags.albumArtist = clean(tags.albumArtist)
        tags.album = clean(tags.album)
        if let year = tags.year, year <= 0 { tags.year = nil }
        return tags
    }
}

// MARK: - utils/NetworkConnectivityObserver.kt (84 lines)
// ConnectivityManager.NetworkCallback -> NWPathMonitor (Network framework).
// Channel<Boolean>(CONFLATED).receiveAsFlow() -> AsyncStream with
// .bufferingNewest(1), same conflation semantics.

final class OTUtilNetworkConnectivityObserver: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "OTUtilNetworkConnectivityObserver")
    private let lock = NSLock()
    private var continuation: AsyncStream<Bool>.Continuation?
    private var started = false

    /// networkStatus flow (conflated). Single-consumer, like the Kotlin
    /// Channel; subscribing again replaces the previous continuation.
    var networkStatus: AsyncStream<Bool> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            lock.lock()
            self.continuation = continuation
            lock.unlock()
            // Send initial state (Kotlin init does this after registering).
            continuation.yield(isCurrentlyConnected())
        }
    }

    /// Optional callback mirror of networkStatus for non-async call sites.
    var onStatusChanged: ((Bool) -> Void)?

    init() {
        // NetworkRequest: NET_CAPABILITY_INTERNET + NOT_RESTRICTED.
        // NWPathMonitor has no capability filter; a satisfied path is the
        // iOS equivalent of internet-capable + validated (see below).
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            // onAvailable -> true; onLost -> isCurrentlyConnected().
            // NWPathMonitor reports both as one path update.
            let connected = path.status == .satisfied
            lock.lock()
            let continuation = self.continuation
            lock.unlock()
            continuation?.yield(connected)
            onStatusChanged?(connected)
        }
        lock.lock()
        started = true
        lock.unlock()
        monitor.start(queue: queue)
    }

    deinit { unregister() }

    func unregister() {
        lock.lock()
        let wasStarted = started
        started = false
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        if wasStarted { monitor.cancel() }
        continuation?.finish()
    }

    /// Check current connectivity state synchronously.
    /// Kotlin: hasCapability(INTERNET) && (SDK >= M ? VALIDATED : true).
    /// iOS: path.status == .satisfied means a usable, validated route.
    func isCurrentlyConnected() -> Bool {
        monitor.currentPath.status == .satisfied
    }
}

// MARK: - utils/NetworkUtils.kt (28 lines)
// ConnectivityManager transports -> NWPath interface types.

enum OTUtilNetworkUtils {
    private static let monitor: NWPathMonitor = {
        let monitor = NWPathMonitor()
        monitor.start(queue: DispatchQueue(label: "OTUtilNetworkUtils"))
        return monitor
    }()

    /// isInternetAvailable(context): true only on Wi-Fi / cellular /
    /// ethernet transports, false otherwise (incl. no active network).
    static func isInternetAvailable() -> Bool {
        let path = monitor.currentPath
        guard path.status == .satisfied else { return false }
        if path.usesInterfaceType(.wifi) { return true }
        if path.usesInterfaceType(.cellular) { return true }
        if path.usesInterfaceType(.wiredEthernet) { return true }
        return false
    }
}

// MARK: - utils/PlaylistSuggestionQueryBuilder.kt (136 lines)

enum OTUtilPlaylistSuggestionQueryBuilder {
    private static let genreKeywords = [
        "pop", "rock", "hip hop", "rap", "electronic", "dance", "jazz", "blues", "country",
        "folk", "classical", "metal", "punk", "indie", "alternative", "r&b", "soul",
        "reggae", "ska", "latin", "k-pop", "j-pop", "house", "techno", "ambient", "experimental",
    ]

    private static let moodKeywords = [
        "chill", "upbeat", "energetic", "relaxing", "romantic", "sad", "happy", "angry",
        "motivational", "calm", "intense", "dreamy", "nostalgic", "mysterious", "epic",
    ]

    private static var fallbackQueries: [String] {
        let year = Calendar.current.component(.year, from: Date())
        return [
            "trending songs", "popular music", "new music", "top hits", "music \(year)",
            "viral songs", "best songs", "music discovery", "fresh music", "recommended songs",
        ]
    }

    static func buildSuggestionQueries(
        playlistName: String,
        playlistSongs: [OTPlaylistSong]
    ) -> [OTPlaylistSuggestionQuery] {
        var queries: [OTPlaylistSuggestionQuery] = []

        // Priority 1: Direct playlist name query
        if !playlistName.trimmingCharacters(in: .whitespaces).isEmpty {
            queries.append(OTPlaylistSuggestionQuery(query: playlistName, priority: 1))
        }

        // Priority 2: Extract and combine genres/moods from playlist name
        let nameGenres = extractGenres(playlistName)
        let nameMoods = extractMoods(playlistName)

        for genre in nameGenres {
            queries.append(OTPlaylistSuggestionQuery(query: "\(genre) music", priority: 2))
        }

        for mood in nameMoods {
            queries.append(OTPlaylistSuggestionQuery(query: "\(mood) music", priority: 3))
        }

        // Priority 3: Artist-based queries from existing songs
        let artists = extractArtists(playlistSongs)
        for artist in artists.prefix(3) {
            queries.append(OTPlaylistSuggestionQuery(query: "songs like \(artist)", priority: 4))
        }

        // Priority 4: Genre + Artist combinations
        for genre in nameGenres.prefix(2) {
            for artist in artists.prefix(2) {
                queries.append(OTPlaylistSuggestionQuery(query: "\(genre) music like \(artist)", priority: 5))
            }
        }

        // Priority 5: Artist + Mood combinations
        for artist in artists.prefix(2) {
            for mood in nameMoods.prefix(2) {
                queries.append(OTPlaylistSuggestionQuery(query: "\(mood) songs by \(artist)", priority: 6))
            }
        }

        // Priority 6: Time-based queries
        let timeQuery = getTimeBasedQuery()
        queries.append(OTPlaylistSuggestionQuery(query: timeQuery, priority: 7))

        // Priority 7: Fallback queries
        let shuffledFallbacks = fallbackQueries.shuffled()
        for (index, query) in shuffledFallbacks.enumerated() {
            queries.append(OTPlaylistSuggestionQuery(query: query, priority: 8 + index))
        }

        return queries.sorted { $0.priority < $1.priority }
    }

    private static func extractGenres(_ text: String) -> [String] {
        let lowerText = text.lowercased()
        return genreKeywords.filter { genre in
            lowerText.contains(genre.lowercased())
        }
    }

    private static func extractMoods(_ text: String) -> [String] {
        let lowerText = text.lowercased()
        return moodKeywords.filter { mood in
            lowerText.contains(mood.lowercased())
        }
    }

    private static func extractArtists(_ playlistSongs: [OTPlaylistSong]) -> [String] {
        let names = playlistSongs.flatMap { $0.song.artists }.map { $0.name }
        var counts: [String: Int] = [:]
        for name in names { counts[name, default: 0] += 1 }
        // groupBy -> counts -> sortedByDescending(count) -> keys ->
        // filterNotBlank -> distinct -> shuffled -> take(5).
        // (Kotlin's sort is stable; the shuffle right after makes the
        // pre-shuffle tie order unobservable, as here.)
        return counts
            .sorted { $0.value > $1.value }
            .map { $0.key }
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .reduce(into: [String]()) { result, name in
                if !result.contains(name) { result.append(name) }
            }
            .shuffled()
            .prefix(5)
            .map { $0 }
    }

    private static func getTimeBasedQuery() -> String {
        let currentHour = Calendar.current.component(.hour, from: Date())

        switch currentHour {
        case 6...11: return "morning music"
        case 12...17: return "afternoon vibes"
        case 18...22: return "evening music"
        default: return "late night music"
        }
    }

    static func shouldRefreshSuggestions(lastTimestamp: Int64, cacheExpiryHours: Int64 = 12) -> Bool {
        let currentTime = Int64(Date().timeIntervalSince1970 * 1000)
        let timeDiff = currentTime - lastTimestamp
        let expiryTime = cacheExpiryHours * 60 * 60 * 1000 // Convert hours to milliseconds

        return timeDiff > expiryTime
    }
}

// MARK: - utils/ResolveImages.kt (197 lines)
// KizzyRepository -> existing OTKizzyRepository (putToCache/peekCache/
// getImage, same semantics). ArtworkStorage/SavedArtwork (utils/Artwork-
// Storage.kt, another part) -> OTUtilArtworkStorage below, UserDefaults-
// backed with the same songId -> (thumbnail, artist) shape, so this part
// compiles standalone; parent may swap in the canonical storage.

struct OTUtilSavedArtwork: Codable, Hashable {
    var songId: String
    var thumbnail: String?
    var artist: String?
}

enum OTUtilArtworkStorage {
    private static let defaultsKey = "otUtilSavedArtworkBySongId"

    private static func loadAll() -> [String: OTUtilSavedArtwork] {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([String: OTUtilSavedArtwork].self, from: data)
        else { return [:] }
        return decoded
    }

    static func findBySongId(_ songId: String) -> OTUtilSavedArtwork? {
        loadAll()[songId]
    }

    static func saveOrUpdate(_ artwork: OTUtilSavedArtwork) {
        var all = loadAll()
        all[artwork.songId] = artwork
        if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }
}

enum OTUtilResolveImages {
    private static let tag = "ResolveImages"

    // Pause image constant reused from DiscordRPC companion
    static let pauseImageUrl =
        "https://raw.githubusercontent.com/Arturo254/OpenTune/master/fastlane/metadata/android/en-US/images/RPC/pause_icon.png"

    /// Resolve (and persist) large (thumbnail) and small (artist) image
    /// external URLs for a song. Returns (largeUrl, smallUrl), each an
    /// external HTTP URL or nil.
    static func resolveAndPersistImages(
        song: OTDBSong,
        isPaused: Bool,
        repository: OTKizzyRepository = OTKizzyRepository()
    ) async -> (String?, String?) {
        let repo = repository

        // Seed repo cache from saved artwork (if any)
        let saved = OTUtilArtworkStorage.findBySongId(song.song.id)
        if let saved {
            if let original = song.song.thumbnailUrl,
               !original.trimmingCharacters(in: .whitespaces).isEmpty,
               let savedThumbnail = saved.thumbnail,
               !savedThumbnail.trimmingCharacters(in: .whitespaces).isEmpty {
                repo.putToCache(key: original, value: savedThumbnail)
            }
            if let originalArtist = song.artists.first?.thumbnailUrl,
               !originalArtist.trimmingCharacters(in: .whitespaces).isEmpty,
               let savedArtist = saved.artist,
               !savedArtist.trimmingCharacters(in: .whitespaces).isEmpty {
                repo.putToCache(key: originalArtist, value: savedArtist)
            }
        }

        let largeImageTypePref = OTPreferenceKeys.DiscordLargeImageTypeKey.get("thumbnail")
        let largeImageCustomPref = OTPreferenceKeys.DiscordLargeImageCustomUrlKey.get("")
        let smallImageTypePref = OTPreferenceKeys.DiscordSmallImageTypeKey.get("artist")
        let smallImageCustomPref = OTPreferenceKeys.DiscordSmallImageCustomUrlKey.get("")

        func asHttp(_ value: String?) -> String? {
            guard let value else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespaces)
            if trimmed.lowercased().hasPrefix("http://")
                || trimmed.lowercased().hasPrefix("https://") {
                return trimmed
            }
            return nil
        }

        func resolveUrlCandidate(_ candidate: String?) async -> String? {
            guard let url = candidate?.trimmingCharacters(in: .whitespaces),
                  !url.isEmpty else { return nil }
            // check repo cache first; withTimeoutOrNull(4000)
            let cached = repo.peekCache(key: url)
            let resolved = await withTimeout(seconds: 4) { () async -> String? in
                if let cached, !cached.trimmingCharacters(in: .whitespaces).isEmpty {
                    return cached
                }
                return await repo.getImage(url: url) ?? url
            }
            if let resolved, !resolved.trimmingCharacters(in: .whitespaces).isEmpty {
                return resolved
            }
            if url.hasPrefix("http://") || url.hasPrefix("https://") {
                return url
            }
            return nil
        }

        // Choose original candidate URLs based on prefs
        let originalLargeCandidate: String?
        switch largeImageTypePref.lowercased() {
        case "thumbnail": originalLargeCandidate = song.song.thumbnailUrl
        case "artist": originalLargeCandidate = song.artists.first?.thumbnailUrl
        case "appicon": originalLargeCandidate = nil
        case "custom":
            originalLargeCandidate = largeImageCustomPref.trimmingCharacters(in: .whitespaces).isEmpty
                ? song.song.thumbnailUrl : largeImageCustomPref
        default: originalLargeCandidate = song.song.thumbnailUrl
        }

        // --- small image resolution ---
        let originalSmallCandidate: String?
        let smallPref = smallImageTypePref.lowercased()
        if smallPref == "none" || smallPref == "dontshow" {
            // user explicitly disabled small image
            originalSmallCandidate = nil
        } else if isPaused {
            // only override the small image when paused; keep large untouched
            originalSmallCandidate = pauseImageUrl
        } else if smallPref == "song" {
            originalSmallCandidate = song.song.thumbnailUrl
        } else if smallPref == "artist" {
            originalSmallCandidate = song.artists.first?.thumbnailUrl
        } else if smallPref == "thumbnail" || smallPref == "album" {
            originalSmallCandidate = song.song.thumbnailUrl
        } else if smallPref == "appicon" || smallPref == "app" {
            // app icon (Discord internal asset, so no HTTP here)
            originalSmallCandidate = nil
        } else if smallPref == "custom" {
            originalSmallCandidate = smallImageCustomPref.trimmingCharacters(in: .whitespaces).isEmpty
                ? song.artists.first?.thumbnailUrl : smallImageCustomPref
        } else {
            // fallback: artist image
            originalSmallCandidate = song.artists.first?.thumbnailUrl
        }

        // Determine which saved field to use based on the large image source
        let largePrefLower = largeImageTypePref.lowercased()
        let isLargeFromArtist = largePrefLower == "artist"
        let resolvedLargeFromSaved: String? = {
            let candidate = isLargeFromArtist ? asHttp(saved?.artist) : asHttp(saved?.thumbnail)
            return candidate.flatMap { $0 != pauseImageUrl ? $0 : nil }
        }()

        let smallPrefLower = smallImageTypePref.lowercased()
        let allowSavedSmall: Bool
        if ["none", "dontshow", "appicon", "app"].contains(smallPrefLower) {
            allowSavedSmall = false
        } else if isPaused {
            allowSavedSmall = false
        } else if ["song", "artist", "thumbnail", "album"].contains(smallPrefLower) {
            allowSavedSmall = true
        } else {
            allowSavedSmall = true
        }

        // Determine which saved field to use based on the small image source
        let isSmallFromArtist = smallPrefLower == "artist"
        let resolvedSmallFromSaved: String? = allowSavedSmall ? ({
            let candidate = isSmallFromArtist ? asHttp(saved?.artist) : asHttp(saved?.thumbnail)
            return candidate.flatMap { $0 != pauseImageUrl ? $0 : nil }
        })() : nil

        var finalLarge: String?
        var finalSmall: String?

        // Track current saved values so saving both images loses no data
        var currentSavedThumbnail = saved?.thumbnail
        var currentSavedArtist = saved?.artist

        if let resolvedLargeFromSaved,
           !resolvedLargeFromSaved.trimmingCharacters(in: .whitespaces).isEmpty {
            finalLarge = resolvedLargeFromSaved
        } else {
            let candidate = originalLargeCandidate.flatMap {
                $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0
            }
            finalLarge = await resolveUrlCandidate(candidate)
            if let large = finalLarge,
               !large.trimmingCharacters(in: .whitespaces).isEmpty,
               large.hasPrefix("http://") || large.hasPrefix("https://"),
               large != pauseImageUrl {
                // Save to the correct field based on image source type
                if isLargeFromArtist {
                    currentSavedArtist = large
                    OTUtilArtworkStorage.saveOrUpdate(OTUtilSavedArtwork(
                        songId: song.song.id, thumbnail: currentSavedThumbnail, artist: large))
                } else {
                    currentSavedThumbnail = large
                    OTUtilArtworkStorage.saveOrUpdate(OTUtilSavedArtwork(
                        songId: song.song.id, thumbnail: large, artist: currentSavedArtist))
                }
                if let candidate,
                   !candidate.trimmingCharacters(in: .whitespaces).isEmpty {
                    repo.putToCache(key: candidate, value: large)
                }
            }
        }

        if let resolvedSmallFromSaved,
           !resolvedSmallFromSaved.trimmingCharacters(in: .whitespaces).isEmpty {
            finalSmall = resolvedSmallFromSaved
        } else {
            let candidate = originalSmallCandidate.flatMap {
                $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0
            }
            finalSmall = await resolveUrlCandidate(candidate)
            if let small = finalSmall,
               !small.trimmingCharacters(in: .whitespaces).isEmpty,
               small.hasPrefix("http://") || small.hasPrefix("https://"),
               small != pauseImageUrl {
                // Save to the correct field based on image source type
                if isSmallFromArtist {
                    currentSavedArtist = small
                    OTUtilArtworkStorage.saveOrUpdate(OTUtilSavedArtwork(
                        songId: song.song.id, thumbnail: currentSavedThumbnail, artist: small))
                } else {
                    currentSavedThumbnail = small
                    OTUtilArtworkStorage.saveOrUpdate(OTUtilSavedArtwork(
                        songId: song.song.id, thumbnail: small, artist: currentSavedArtist))
                }
                if let candidate,
                   !candidate.trimmingCharacters(in: .whitespaces).isEmpty {
                    repo.putToCache(key: candidate, value: small)
                }
            }
        }

        // Timber.tag(TAG).v("resolved images for %s -> large=%s small=%s", ...)
        _ = tag
        return (finalLarge, finalSmall)
    }

    /// withTimeoutOrNull equivalent.
    private static func withTimeout<T: Sendable>(
        seconds: TimeInterval,
        operation: @escaping @Sendable () async -> T?
    ) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await operation() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}

// MARK: - utils/ScrobbleManager.kt (154 lines)
// CoroutineScope + Job/delay -> Task + Task.sleep; LastFM -> existing
// OTLastFM (scrobble/updateNowPlaying, same argument order as Kotlin).

@MainActor
final class OTUtilScrobbleManager {
    var minSongDuration: Int
    var scrobbleDelayPercent: Float
    var scrobbleDelaySeconds: Int
    var useNowPlaying = true

    /// Injection hooks (default: OTLastFM, exactly as Kotlin calls LastFM).
    var scrobbleHook: (_ artist: String, _ track: String, _ duration: Int,
                       _ timestamp: Int64, _ album: String?) async -> Void = { artist, track, duration, timestamp, album in
        _ = await OTLastFM.scrobble(artist: artist, track: track,
                                    timestamp: timestamp, album: album,
                                    duration: duration)
    }
    var updateNowPlayingHook: (_ artist: String, _ track: String,
                               _ album: String?, _ duration: Int) async -> Void = { artist, track, album, duration in
        _ = await OTLastFM.updateNowPlaying(artist: artist, track: track,
                                            album: album, duration: duration)
    }

    private var scrobbleJob: Task<Void, Never>?
    private var scrobbleRemainingMillis: Int64 = 0
    private var scrobbleTimerStartedAt: Int64 = 0
    private var songStartedAt: Int64 = 0
    private var songStarted = false

    init(minSongDuration: Int = 30,
         scrobbleDelayPercent: Float = 0.5,
         scrobbleDelaySeconds: Int = 180) {
        self.minSongDuration = minSongDuration
        self.scrobbleDelayPercent = scrobbleDelayPercent
        self.scrobbleDelaySeconds = scrobbleDelaySeconds
    }

    private static func nowMillis() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }

    func destroy() {
        scrobbleJob?.cancel()
        scrobbleRemainingMillis = 0
        scrobbleTimerStartedAt = 0
        songStartedAt = 0
        songStarted = false
    }

    func onSongStart(metadata: OTDBMediaMetadata?, duration: Int64? = nil) {
        guard let metadata else { return }
        songStartedAt = Self.nowMillis() / 1000
        songStarted = true
        startScrobbleTimer(metadata: metadata, duration: duration)
        if useNowPlaying {
            updateNowPlaying(metadata: metadata)
        }
    }

    func onSongResume(metadata: OTDBMediaMetadata) {
        resumeScrobbleTimer(metadata: metadata)
    }

    func onSongPause() {
        pauseScrobbleTimer()
    }

    func onSongStop() {
        stopScrobbleTimer()
        songStarted = false
    }

    private func startScrobbleTimer(metadata: OTDBMediaMetadata, duration: Int64? = nil) {
        scrobbleJob?.cancel()
        let durationSec = duration.map { Int($0 / 1000) } ?? metadata.duration

        if durationSec <= minSongDuration { return }

        let threshold = Double(durationSec) * 1000 * Double(scrobbleDelayPercent)
        scrobbleRemainingMillis = min(Int64(threshold), Int64(scrobbleDelaySeconds) * 1000)

        if scrobbleRemainingMillis <= 0 {
            scrobbleSong(metadata: metadata)
            return
        }
        scrobbleTimerStartedAt = Self.nowMillis()
        let delayMillis = scrobbleRemainingMillis
        scrobbleJob = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(delayMillis, 0)) * 1_000_000)
            guard !Task.isCancelled, let self else { return }
            self.scrobbleSong(metadata: metadata)
            self.scrobbleJob = nil
        }
    }

    private func pauseScrobbleTimer() {
        scrobbleJob?.cancel()
        if scrobbleTimerStartedAt != 0 {
            let elapsed = Self.nowMillis() - scrobbleTimerStartedAt
            scrobbleRemainingMillis -= elapsed
            if scrobbleRemainingMillis < 0 { scrobbleRemainingMillis = 0 }
            scrobbleTimerStartedAt = 0
        }
    }

    private func resumeScrobbleTimer(metadata: OTDBMediaMetadata) {
        if scrobbleRemainingMillis <= 0 { return }
        scrobbleJob?.cancel()
        scrobbleTimerStartedAt = Self.nowMillis()
        let delayMillis = scrobbleRemainingMillis
        scrobbleJob = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(delayMillis, 0)) * 1_000_000)
            guard !Task.isCancelled, let self else { return }
            self.scrobbleSong(metadata: metadata)
            self.scrobbleJob = nil
        }
    }

    private func stopScrobbleTimer() {
        scrobbleJob?.cancel()
        scrobbleJob = nil
        scrobbleRemainingMillis = 0
    }

    private func scrobbleSong(metadata: OTDBMediaMetadata) {
        let hook = scrobbleHook
        let timestamp = songStartedAt
        Task {
            await hook(metadata.artists.map { $0.name }.joined(separator: ", "),
                       metadata.title, metadata.duration, timestamp,
                       metadata.album?.title)
            // Timber: "Scrobbled: <title> by <artists>"
        }
    }

    private func updateNowPlaying(metadata: OTDBMediaMetadata) {
        let hook = updateNowPlayingHook
        Task {
            await hook(metadata.artists.map { $0.name }.joined(separator: ", "),
                       metadata.title, metadata.album?.title, metadata.duration)
            // Timber: "Updated now playing: <title>"
        }
    }

    func onPlayerStateChanged(isPlaying: Bool, metadata: OTDBMediaMetadata?,
                              duration: Int64? = nil) {
        guard let metadata else { return }
        if isPlaying {
            if !songStarted {
                onSongStart(metadata: metadata, duration: duration)
            } else {
                onSongResume(metadata: metadata)
            }
        } else {
            onSongPause()
        }
    }
}

// MARK: - utils/StreamClientUtils.kt (217 lines)
// OkHttp HttpUrl/Request.Builder -> URLComponents/URLRequest;
// YouTubeClient -> existing OTYouTubeClient statics (same names/versions).

enum OTUtilStreamClientUtils {
    struct OTUtilStreamRequestProfile: Hashable {
        var requestedClientName: String
        var requestedClientVersion: String
        var resolvedClientFamily: String
        var resolvedClientVersion: String
        var userAgent: String
        var origin: String?
        var referer: String?
        var requiresPlaybackProbeRanges: Bool

        var clientKey: String {
            OTUtilStreamClientUtils.normalizeClientKey("\(resolvedClientFamily)@\(resolvedClientVersion)")
        }

        var variantLabel: String {
            "\(resolvedClientFamily)@\(resolvedClientVersion)"
        }
    }

    /// Resolve the correct User-Agent for a YouTube media request based on
    /// the `c` query parameter from the stream URL.
    static func resolveUserAgent(clientParam: String) -> String {
        resolveRequestProfile(clientParam: clientParam).userAgent
    }

    /// Origin and Referer header values (nil when not required).
    struct OTUtilOriginReferer: Hashable {
        var origin: String?
        var referer: String?
    }

    /// Web-type clients need YouTube Music origin; TV clients need YouTube
    /// origin. Other clients (native app clients) need neither.
    static func resolveOriginReferer(clientParam: String) -> OTUtilOriginReferer {
        let profile = resolveRequestProfile(clientParam: clientParam)
        return OTUtilOriginReferer(origin: profile.origin, referer: profile.referer)
    }

    static func resolveRequestProfile(url: String) -> OTUtilStreamRequestProfile {
        resolveRequestProfile(url: URL(string: url))
    }

    static func resolveRequestProfile(url: URL?) -> OTUtilStreamRequestProfile {
        let items = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems }
        return resolveRequestProfile(
            clientParam: items?.first { $0.name == "c" }?.value,
            clientVersion: items?.first { $0.name == "cver" }?.value)
    }

    static func resolveRequestProfile(
        clientParam: String?,
        clientVersion: String? = nil
    ) -> OTUtilStreamRequestProfile {
        let requestedClientName = normalizedOrEmpty(clientParam)
        let requestedClientVersion = normalizedOrEmpty(clientVersion)
        let client = resolveClient(requestedClientName: requestedClientName,
                                   requestedClientVersion: requestedClientVersion)
        let originReferer = resolveOriginReferer(client: client)

        return OTUtilStreamRequestProfile(
            requestedClientName: requestedClientName.isEmpty ? client.clientName : requestedClientName,
            requestedClientVersion: requestedClientVersion.isEmpty ? client.clientVersion : requestedClientVersion,
            resolvedClientFamily: client.clientName,
            resolvedClientVersion: client.clientVersion,
            userAgent: client.userAgent,
            origin: originReferer.origin,
            referer: originReferer.referer,
            requiresPlaybackProbeRanges: isWebLikeClient(client))
    }

    /// OkHttp Request.Builder header application -> URLRequest mutation:
    /// User-Agent always set; Origin/Referer set or removed.
    static func applyRequestProfile(
        to request: inout URLRequest,
        requestProfile: OTUtilStreamRequestProfile
    ) {
        request.setValue(requestProfile.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(requestProfile.origin, forHTTPHeaderField: "Origin")
        request.setValue(requestProfile.referer, forHTTPHeaderField: "Referer")
    }

    /// Whether the client parameter is a web-type client that requires
    /// poToken for playback requests.
    static func isWebClient(clientParam: String) -> Bool {
        resolveRequestProfile(clientParam: clientParam).requiresPlaybackProbeRanges
    }

    static func isWebClient(requestProfile: OTUtilStreamRequestProfile) -> Bool {
        requestProfile.requiresPlaybackProbeRanges
    }

    static func buildClientKey(client: OTYouTubeClient) -> String {
        normalizeClientKey("\(client.clientName)@\(client.clientVersion)")
    }

    static func normalizeClientKey(_ clientKey: String?) -> String {
        guard let trimmed = clientKey?.trimmingCharacters(in: .whitespaces),
              !trimmed.isEmpty else { return "" }
        return trimmed.uppercased(with: Locale(identifier: "en_US"))
    }

    /// Patch the `cver` parameter in a stream URL to match the actual
    /// client version used, preventing version mismatch 403 errors.
    static func patchClientVersion(url: String, clientVersion: String) -> String {
        if !url.contains("cver=") { return url }
        return url.replacingOccurrences(
            of: "cver=[^&]+", with: "cver=\(clientVersion)",
            options: .regularExpression)
    }

    /// Append a poToken to a stream URL as the `pot` query parameter.
    static func appendPoToken(url: String, poToken: String) -> String {
        if url.contains("pot=") { return url }
        let separator = url.contains("?") ? "&" : "?"
        return "\(url)\(separator)pot=\(poToken)"
    }

    private static func resolveClient(
        requestedClientName: String,
        requestedClientVersion: String
    ) -> OTYouTubeClient {
        let clientName = requestedClientName.uppercased(with: Locale(identifier: "en_US"))
        switch true {
        case clientName == "WEB_REMIX": return .WEB_REMIX
        case clientName == "WEB": return .WEB
        case clientName == "WEB_CREATOR": return .WEB_CREATOR
        case clientName == "MWEB": return .MWEB
        case clientName == "WEB_EMBEDDED_PLAYER" || clientName == "WEB_EMBEDDED":
            return .WEB_EMBEDDED
        case clientName == "TVHTML5": return .TVHTML5
        case clientName == "TVHTML5_SIMPLY_EMBEDDED_PLAYER" || clientName == "TVHTML5_SIMPLY":
            return .TVHTML5_SIMPLY_EMBEDDED_PLAYER
        case clientName == "IOS_MUSIC": return .IOS_MUSIC
        case clientName.hasPrefix("IOS"):
            return requestedClientVersion == OTYouTubeClient.IPADOS.clientVersion
                ? .IPADOS : .IOS
        case clientName == "ANDROID_MUSIC": return .ANDROID_MUSIC
        case clientName == "ANDROID_TESTSUITE": return .ANDROID_TESTSUITE
        case clientName == "ANDROID_UNPLUGGED": return .ANDROID_UNPLUGGED
        case clientName.hasPrefix("ANDROID_CREATOR"): return .ANDROID_CREATOR
        case clientName.hasPrefix("ANDROID_VR"):
            switch requestedClientVersion {
            case OTYouTubeClient.ANDROID_VR_1_61_48.clientVersion:
                return .ANDROID_VR_1_61_48
            case OTYouTubeClient.ANDROID_VR_1_43_32.clientVersion:
                return .ANDROID_VR_1_43_32
            default:
                return .ANDROID_VR_NO_AUTH
            }
        case clientName.hasPrefix("ANDROID"): return .MOBILE
        case clientName.hasPrefix("VISIONOS"): return .VISIONOS
        default: return .ANDROID_VR_NO_AUTH
        }
    }

    private static func resolveOriginReferer(client: OTYouTubeClient) -> OTUtilOriginReferer {
        if isTvClient(client) {
            return OTUtilOriginReferer(origin: OTYouTubeClient.ORIGIN_YOUTUBE,
                                       referer: OTYouTubeClient.REFERER_YOUTUBE_TV)
        }
        if isWebMusicClient(client) {
            return OTUtilOriginReferer(origin: OTYouTubeClient.ORIGIN_YOUTUBE_MUSIC,
                                       referer: OTYouTubeClient.REFERER_YOUTUBE_MUSIC)
        }
        return OTUtilOriginReferer(origin: nil, referer: nil)
    }

    private static func isWebLikeClient(_ client: OTYouTubeClient) -> Bool {
        isTvClient(client) || isWebMusicClient(client)
    }

    private static func isTvClient(_ client: OTYouTubeClient) -> Bool {
        let clientName = client.clientName.uppercased(with: Locale(identifier: "en_US"))
        return clientName == "TVHTML5"
            || clientName == "TVHTML5_SIMPLY_EMBEDDED_PLAYER"
            || clientName == "TVHTML5_SIMPLY"
    }

    private static func isWebMusicClient(_ client: OTYouTubeClient) -> Bool {
        let clientName = client.clientName.uppercased(with: Locale(identifier: "en_US"))
        return clientName == "WEB"
            || clientName == "WEB_REMIX"
            || clientName == "WEB_CREATOR"
            || clientName == "MWEB"
            || clientName == "WEB_EMBEDDED_PLAYER"
    }

    private static func normalizedOrEmpty(_ value: String?) -> String {
        value?.trimmingCharacters(in: .whitespaces) ?? ""
    }
}

// MARK: - utils/StringUtils.kt (52 lines)
// MessageDigest MD5 -> pure-Swift MD5 below (no CryptoKit import needed in
// this part; identical digest, lowercase hex padded to 32 chars).

enum OTUtilStringUtils {
    static func makeTimeString(duration: Int64?) -> String {
        guard let duration, duration >= 0 else { return "" }

        // Heuristic: if the value looks like an epoch millis (greater than
        // ~1e12), format as a human-readable date/time rather than a
        // duration. (1_000_000_000_000 ~= 2001-09-09 UTC)
        if duration > 1_000_000_000_000 {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
            formatter.timeZone = TimeZone.current
            return formatter.string(from: Date(timeIntervalSince1970: Double(duration) / 1000))
        }

        var sec = duration / 1000
        let day = sec / 86400
        sec %= 86400
        let hour = sec / 3600
        sec %= 3600
        let minute = sec / 60
        sec %= 60

        // More human-friendly duration strings:
        if day > 0 {
            return String(format: "%lldd %lldh %lldm %llds", day, hour, minute, sec)
        } else if hour > 0 {
            return String(format: "%lldh %lldm %llds", hour, minute, sec)
        } else if minute > 0 {
            return String(format: "%lld:%02lld", minute, sec)
        } else {
            return String(format: "%d:%02lld", 0, sec)
        }
    }

    static func md5(_ str: String) -> String {
        otUtilMD5Hex(Array(str.utf8))
    }

    static func joinByBullet(_ str: [String?]) -> String {
        str.compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " \u{2022} ")
    }

    static func joinByBullet(_ str: String?...) -> String {
        joinByBullet(str)
    }
}

/// RFC 1321 MD5, lowercase hex (BigInteger(1, digest).toString(16)
/// .padStart(32, '0') equivalent).
private func otUtilMD5Hex(_ input: [UInt8]) -> String {
    let shifts: [UInt32] = [
        7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
        5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
        4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
        6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
    ]
    let table: [UInt32] = (0..<64).map { i in
        UInt32(floor(abs(sin(Double(i + 1))) * 4294967296.0))
    }

    var message = input
    let bitLength = UInt64(input.count) * 8
    message.append(0x80)
    while message.count % 64 != 56 { message.append(0) }
    for i in 0..<8 {
        message.append(UInt8((bitLength >> UInt64(8 * i)) & 0xff))
    }

    var a0: UInt32 = 0x67452301
    var b0: UInt32 = 0xefcdab89
    var c0: UInt32 = 0x98badcfe
    var d0: UInt32 = 0x10325476

    func rotateLeft(_ value: UInt32, _ amount: UInt32) -> UInt32 {
        (value << amount) | (value >> (32 - amount))
    }

    for chunkStart in stride(from: 0, to: message.count, by: 64) {
        var words = [UInt32](repeating: 0, count: 16)
        for i in 0..<16 {
            let j = chunkStart + i * 4
            words[i] = UInt32(message[j])
                | (UInt32(message[j + 1]) << 8)
                | (UInt32(message[j + 2]) << 16)
                | (UInt32(message[j + 3]) << 24)
        }
        var a = a0, b = b0, c = c0, d = d0
        for i in 0..<64 {
            let f: UInt32
            let g: Int
            switch i / 16 {
            case 0:
                f = (b & c) | (~b & d)
                g = i
            case 1:
                f = (d & b) | (~d & c)
                g = (5 * i + 1) % 16
            case 2:
                f = b ^ c ^ d
                g = (3 * i + 5) % 16
            default:
                f = c ^ (b | ~d)
                g = (7 * i) % 16
            }
            let sum = f &+ a &+ table[i] &+ words[g]
            a = d
            d = c
            c = b
            b = b &+ rotateLeft(sum, shifts[i])
        }
        a0 = a0 &+ a
        b0 = b0 &+ b
        c0 = c0 &+ c
        d0 = d0 &+ d
    }

    var hex = ""
    for value in [a0, b0, c0, d0] {
        for i in 0..<4 {
            hex += String(format: "%02x", (value >> UInt32(8 * i)) & 0xff)
        }
    }
    return hex
}

// MARK: - utils/SyncUtils.kt (604 lines)
// Hilt @Singleton -> @MainActor class (OTDatabaseDao is @MainActor);
// DataStore flows -> OTPreferenceKeys (same key names) + UserDefaults
// change observation; YouTube.* -> existing OTYouTube (same browse ids,
// Result-returning); .completed() -> OTInnerTubeUtils.completePlaylistPage /
// completeLibraryPage over OTYouTube continuations; Mutex/Semaphore(2) ->
// actor-isolated flags + a 2-permit async semaphore below; supervisorScope
// async/awaitAll -> TaskGroup. Logic, guards, generation checks, empty-
// remote early-outs and log strings preserved line-by-line.

/// Kotlin Mutex equivalent for the playlist-sync critical section.
private actor OTUtilAsyncMutex {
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

    func withLock<T>(_ body: @MainActor () async -> T) async -> T {
        await lock()
        let result = await body()
        unlock()
        return result
    }
}

/// Kotlin Semaphore(2) equivalent (dbWriteSemaphore).
private actor OTUtilAsyncSemaphore {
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

    func withPermit<T>(_ body: @MainActor () async -> T) async -> T {
        await acquire()
        let result = await body()
        release()
        return result
    }
}

@MainActor
final class OTUtilSyncManager {
    private let database: OTDatabaseDao
    private var syncEnabled = true
    private var syncGeneration: Int64 = 0

    private let syncMutex = OTUtilAsyncMutex()
    private let playlistSyncMutex = OTUtilAsyncMutex()
    private let dbWriteSemaphore = OTUtilAsyncSemaphore(permits: 2)
    private var isSyncing = false
    private var prefObserver: NSObjectProtocol?

    init(database: OTDatabaseDao) {
        self.database = database
        // init { syncScope.launch { dataStore.data.map { it[YtmSyncKey] ?: true }
        //     .distinctUntilChanged().collect { ... } } }
        syncEnabled = OTPreferenceKeys.YtmSyncKey.get(true)
        prefObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let enabled = OTPreferenceKeys.YtmSyncKey.get(true)
                if enabled != self.syncEnabled {
                    self.syncEnabled = enabled
                    if !enabled {
                        self.syncGeneration += 1
                    }
                }
            }
        }
    }

    deinit {
        if let prefObserver {
            NotificationCenter.default.removeObserver(prefObserver)
        }
    }

    func performFullSync() async {
        if isSyncing {
            // Timber.d("Sync already in progress, skipping")
            return
        }
        isSyncing = true
        defer { isSyncing = false }

        await syncMutex.withLock {
            if !isLoggedIn() {
                // Timber.w("Skipping full sync - user not logged in")
                return
            }
            if !isYtmSyncEnabled() {
                // Timber.w("Skipping full sync - sync disabled")
                return
            }

            // supervisorScope { sequential, then async pair, then sequential }
            await syncLikedSongs()
            await syncLibrarySongs()

            await withTaskGroup(of: Void.self) { group in
                group.addTask { @MainActor [weak self] in await self?.syncLikedAlbums() }
                group.addTask { @MainActor [weak self] in await self?.syncArtistsSubscriptions() }
            }

            await syncSavedPlaylists()
            await syncAutoSyncPlaylists()
        }
    }

    func cleanupDuplicatePlaylists() async {
        let allPlaylists = database.playlistsByNameAsc()
        let browseIdGroups = Dictionary(
            grouping: allPlaylists.filter { $0.playlist.browseId != nil },
            by: { $0.playlist.browseId! })

        for (browseId, playlists) in browseIdGroups {
            if playlists.count > 1 {
                // Timber.w("Found \(playlists.count) duplicate playlists for browseId: \(browseId)")
                _ = browseId
                let toKeep = playlists.max { $0.songCount < $1.songCount }
                    ?? playlists[0]

                for duplicate in playlists where duplicate.id != toKeep.id {
                    // Timber.d("Removing duplicate playlist: ...")
                    database.clearPlaylist(playlistId: duplicate.id)
                    database.delete(duplicate.playlist)
                }
            }
        }
    }

    /// Check if user is properly logged in with a valid SAPISID cookie.
    private func isLoggedIn() -> Bool {
        let cookie = UserDefaults.standard.string(
            forKey: OTPreferenceKeys.InnerTubeCookieKey.name)
        guard let cookie else { return false }
        return OTInnerTubeUtils.parseCookieString(cookie)["SAPISID"] != nil
    }

    private func isYtmSyncEnabled() -> Bool {
        let enabled = OTPreferenceKeys.YtmSyncKey.get(true)
        syncEnabled = enabled
        if !enabled {
            syncGeneration += 1
        }
        return enabled
    }

    private func isSyncStillEnabled(gen: Int64) -> Bool {
        syncEnabled && syncGeneration == gen
    }

    func likeSong(_ s: OTSongEntity) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if !isLoggedIn() {
                // Timber.w("Skipping likeSong - user not logged in")
                return
            }
            if !isYtmSyncEnabled() {
                // Timber.w("Skipping likeSong - sync disabled")
                return
            }
            let gen = syncGeneration
            if !isSyncStillEnabled(gen: gen) { return }
            _ = await OTYouTube.likeVideo(videoId: s.id, like: s.liked)
        }
    }

    func syncLikedSongs() async {
        if !isLoggedIn() {
            // Timber.w("Skipping syncLikedSongs - user not logged in")
            return
        }
        if !isYtmSyncEnabled() {
            // Timber.w("Skipping syncLikedSongs - sync disabled")
            return
        }
        let gen = syncGeneration
        // YouTube.playlist("LM").completed()
        switch await completedPlaylist(playlistId: "LM") {
        case .failure:
            // Timber.e(e, "syncLikedSongs: Failed to sync liked songs")
            return
        case .success(let remoteSongs):
            if !isSyncStillEnabled(gen: gen) { return }
            if remoteSongs.isEmpty {
                // Timber.w("syncLikedSongs: Remote playlist is empty")
                return
            }
            let baseTimestamp = Date()

            await withTaskGroup(of: Void.self) { group in
                for (index, song) in remoteSongs.enumerated() {
                    let timestamp = Self.likedSongTimestamp(
                        baseTimestamp: baseTimestamp, index: index)
                    group.addTask { @MainActor [weak self] in
                        guard let self, self.isSyncStillEnabled(gen: gen) else { return }
                        await dbWriteSemaphore.withPermit {
                            await MainActor.run {
                                guard self.isSyncStillEnabled(gen: gen) else { return }
                                let dbSong = self.database.song(songId: song.id)
                                guard self.isSyncStillEnabled(gen: gen) else { return }
                                if dbSong == nil {
                                    self.database.insert(mediaMetadata: Self.toMediaMetadata(song)) { entity in
                                        entity.liked = true
                                        entity.likedDate = timestamp
                                        return entity
                                    }
                                } else if !dbSong!.song.liked || dbSong!.song.likedDate != timestamp {
                                    dbSong!.song.liked = true
                                    dbSong!.song.likedDate = timestamp
                                    self.database.update(dbSong!.song)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    func syncLibrarySongs() async {
        if !isLoggedIn() {
            // Timber.w("Skipping syncLibrarySongs - user not logged in")
            return
        }
        if !isYtmSyncEnabled() {
            // Timber.w("Skipping syncLibrarySongs - sync disabled")
            return
        }
        let gen = syncGeneration
        // YouTube.library("FEmusic_liked_videos").completed()
        switch await completedLibrary(browseId: "FEmusic_liked_videos") {
        case .failure:
            // Timber.e(e, "syncLibrarySongs: Failed to sync library songs")
            return
        case .success(let items):
            if !isSyncStillEnabled(gen: gen) { return }
            let remoteSongs = items.compactMap { item -> OTPageSongItem? in
                if case .song(let song) = item { return song }
                return nil
            }.reversed()
            if remoteSongs.isEmpty {
                // Timber.w("syncLibrarySongs: Remote library is empty")
                return
            }
            let remoteIds = Set(remoteSongs.map { $0.id })
            let localSongs = database.songsByNameAsc()

            if !isSyncStillEnabled(gen: gen) { return }
            for local in localSongs
            where !remoteIds.contains(local.id) && !local.song.isLocal {
                local.song.inLibrary = nil
                database.update(local.song)
            }

            await withTaskGroup(of: Void.self) { group in
                for song in remoteSongs {
                    group.addTask { @MainActor [weak self] in
                        guard let self, self.isSyncStillEnabled(gen: gen) else { return }
                        await dbWriteSemaphore.withPermit {
                            await MainActor.run {
                                guard self.isSyncStillEnabled(gen: gen) else { return }
                                let dbSong = self.database.song(songId: song.id)
                                guard self.isSyncStillEnabled(gen: gen) else { return }
                                if dbSong == nil {
                                    self.database.insert(mediaMetadata: Self.toMediaMetadata(song)) { entity in
                                        entity.toggleLibrary()
                                        return entity
                                    }
                                } else if dbSong!.song.inLibrary == nil {
                                    dbSong!.song.toggleLibrary()
                                    self.database.update(dbSong!.song)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    func syncLikedAlbums() async {
        if !isLoggedIn() {
            // Timber.w("Skipping syncLikedAlbums - user not logged in")
            return
        }
        if !isYtmSyncEnabled() {
            // Timber.w("Skipping syncLikedAlbums - sync disabled")
            return
        }
        let gen = syncGeneration
        // YouTube.library("FEmusic_liked_albums").completed()
        switch await completedLibrary(browseId: "FEmusic_liked_albums") {
        case .failure:
            // Timber.e(e, "syncLikedAlbums: Failed to sync liked albums")
            return
        case .success(let items):
            if !isSyncStillEnabled(gen: gen) { return }
            let remoteAlbums = items.compactMap { item -> OTPageAlbumItem? in
                if case .album(let album) = item { return album }
                return nil
            }.reversed()
            if remoteAlbums.isEmpty {
                // Timber.w("syncLikedAlbums: No liked albums found")
                return
            }
            let remoteIds = Set(remoteAlbums.map { $0.id })
            let localAlbums = database.albumsLikedByNameAsc()

            if !isSyncStillEnabled(gen: gen) { return }
            for local in localAlbums
            where !remoteIds.contains(local.id) && !local.album.isLocal {
                local.album.localToggleLike()
                database.update(local.album)
            }

            await withTaskGroup(of: Void.self) { group in
                for album in remoteAlbums {
                    group.addTask { @MainActor [weak self] in
                        guard let self, self.isSyncStillEnabled(gen: gen) else { return }
                        await dbWriteSemaphore.withPermit {
                            let dbAlbum = await MainActor.run { self.database.album(id: album.id) }
                            // YouTube.album(album.browseId)
                            switch await OTYouTube.album(browseId: album.browseId) {
                            case .failure:
                                // Timber.w("syncLikedAlbums: Failed to fetch album \(album.id)", e)
                                return
                            case .success(let albumPage):
                                await MainActor.run {
                                    guard self.isSyncStillEnabled(gen: gen) else { return }
                                    if dbAlbum == nil {
                                        self.insertAlbumPage(albumPage)
                                        if let newDbAlbum = self.database.album(id: album.id) {
                                            newDbAlbum.album.localToggleLike()
                                            self.database.update(newDbAlbum.album)
                                        }
                                    } else if dbAlbum!.album.bookmarkedAt == nil {
                                        dbAlbum!.album.localToggleLike()
                                        self.database.update(dbAlbum!.album)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// database.insert(albumPage) for OTAlbumPage (the DAO overload takes
    /// the older AlbumPage type; same rows written: album, songs,
    /// song-album maps, artists, album-artist maps).
    private func insertAlbumPage(_ albumPage: OTAlbumPage) {
        let albumEntity = OTAlbumEntity(
            id: albumPage.album.id,
            playlistId: albumPage.album.playlistId,
            title: albumPage.album.title,
            year: albumPage.album.year,
            thumbnailUrl: albumPage.album.thumbnail,
            songCount: albumPage.songs.count,
            duration: albumPage.songs.reduce(0) { $0 + ($1.duration ?? 0) },
            explicit: albumPage.album.explicit
                || albumPage.songs.contains { $0.explicit })
        if database.insert(albumEntity) == -1 {
            database.update(albumEntity)
        }
        for (index, songItem) in albumPage.songs.enumerated() {
            let metadata = Self.toMediaMetadata(songItem)
            database.insert(mediaMetadata: metadata)
            database.upsert(OTSongAlbumMap(
                songId: metadata.id, albumId: albumPage.album.id, index: index))
        }
        for (index, artist) in (albumPage.album.artists ?? []).enumerated() {
            let entity = OTArtistEntity(
                id: artist.id ?? database.artistByName(name: artist.name)?.id
                    ?? OTArtistEntity.generateArtistId(),
                name: artist.name)
            database.insert(entity)
            database.insert(OTAlbumArtistMap(
                albumId: albumPage.album.id, artistId: entity.id, order: index))
        }
        albumEntity.lastUpdateTime = Date()
        database.update(albumEntity)
    }

    func syncArtistsSubscriptions() async {
        if !isLoggedIn() {
            // Timber.w("Skipping syncArtistsSubscriptions - user not logged in")
            return
        }
        if !isYtmSyncEnabled() {
            // Timber.w("Skipping syncArtistsSubscriptions - sync disabled")
            return
        }
        let gen = syncGeneration
        // YouTube.library("FEmusic_library_corpus_artists").completed()
        switch await completedLibrary(browseId: "FEmusic_library_corpus_artists") {
        case .failure:
            // Timber.e(e, "syncArtistsSubscriptions: Failed to sync artist subscriptions")
            return
        case .success(let items):
            if !isSyncStillEnabled(gen: gen) { return }
            let remoteArtists = items.compactMap { item -> OTPageArtistItem? in
                if case .artist(let artist) = item { return artist }
                return nil
            }
            if remoteArtists.isEmpty {
                // Timber.w("syncArtistsSubscriptions: No artist subscriptions found")
                return
            }
            let remoteIds = Set(remoteArtists.map { $0.id })
            let localArtists = database.artistsBookmarkedByNameAsc()

            if !isSyncStillEnabled(gen: gen) { return }
            for local in localArtists
            where !remoteIds.contains(local.id) && !local.artist.isLocal {
                local.artist.localToggleLike()
                database.update(local.artist)
            }

            await withTaskGroup(of: Void.self) { group in
                for artist in remoteArtists {
                    group.addTask { @MainActor [weak self] in
                        guard let self, self.isSyncStillEnabled(gen: gen) else { return }
                        await dbWriteSemaphore.withPermit {
                            await MainActor.run {
                                guard self.isSyncStillEnabled(gen: gen) else { return }
                                let dbArtist = self.database.artist(id: artist.id)
                                guard self.isSyncStillEnabled(gen: gen) else { return }
                                if dbArtist == nil {
                                    self.database.insert(OTArtistEntity(
                                        id: artist.id,
                                        name: artist.title,
                                        thumbnailUrl: artist.thumbnail,
                                        channelId: artist.channelId))
                                } else {
                                    let existing = dbArtist!.artist
                                    if existing.name != artist.title
                                        || existing.thumbnailUrl != artist.thumbnail
                                        || existing.channelId != artist.channelId {
                                        existing.name = artist.title
                                        existing.thumbnailUrl = artist.thumbnail
                                        existing.channelId = artist.channelId
                                        existing.lastUpdateTime = Date()
                                        self.database.update(existing)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    func syncSavedPlaylists() async {
        await playlistSyncMutex.withLock {
            if !isLoggedIn() {
                // Timber.w("Skipping syncSavedPlaylists - user not logged in")
                return
            }
            if !isYtmSyncEnabled() {
                // Timber.w("Skipping syncSavedPlaylists - sync disabled")
                return
            }
            let gen = syncGeneration

            // YouTube.library("FEmusic_liked_playlists").completed()
            switch await completedLibrary(browseId: "FEmusic_liked_playlists") {
            case .failure:
                // Timber.e(e, "syncSavedPlaylists: Failed to fetch playlists from YouTube")
                return
            case .success(let items):
                if !isSyncStillEnabled(gen: gen) { return }
                let remotePlaylists = Array(items.compactMap { item -> OTPagePlaylistItem? in
                    if case .playlist(let playlist) = item { return playlist }
                    return nil
                }
                .filter { $0.id != "LM" && $0.id != "SE" }
                .reversed())

                if remotePlaylists.isEmpty {
                    // Timber.w("syncSavedPlaylists: No playlists found")
                    return
                }

                let selectedCsv = OTPreferenceKeys.SelectedYtmPlaylistsKey.get("")
                let selectedIds = Set(selectedCsv.split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty })

                let localPlaylists = database.playlistsByNameAsc()
                if !isSyncStillEnabled(gen: gen) { return }

                let now = Date()
                let remoteLikedIds = Set(remotePlaylists.map { $0.id })

                for playlist in localPlaylists.map({ $0.playlist })
                where playlist.browseId != nil && !remoteLikedIds.contains(playlist.browseId!) {
                    playlist.bookmarkedAt = nil
                    playlist.lastUpdateTime = now
                    database.update(playlist)
                }

                var localPlaylistIdByBrowseId: [String: String] = [:]
                localPlaylistIdByBrowseId.reserveCapacity(remotePlaylists.count)
                for playlist in remotePlaylists {
                    if !isSyncStillEnabled(gen: gen) { return }
                    let existingPlaylist = database.playlistByBrowseId(browseId: playlist.id)
                    if existingPlaylist == nil {
                        let playlistEntity = OTPlaylistEntity(
                            name: playlist.title,
                            browseId: playlist.id,
                            lastUpdateTime: now,
                            isEditable: playlist.isEditable,
                            bookmarkedAt: now,
                            remoteSongCount: playlist.songCountText.flatMap { text in
                                text.range(of: #"\d+"#, options: .regularExpression)
                                    .flatMap { Int(text[$0]) }
                            },
                            playEndpointParams: playlist.playEndpoint?.params,
                            thumbnailUrl: playlist.thumbnail,
                            shuffleEndpointParams: playlist.shuffleEndpoint?.params,
                            radioEndpointParams: playlist.radioEndpoint?.params)
                        database.insert(playlistEntity)
                        localPlaylistIdByBrowseId[playlist.id] = playlistEntity.id
                        // Timber.d("syncSavedPlaylists: Created new playlist ...")
                    } else {
                        let baseEntity = existingPlaylist!.playlist
                        if baseEntity.bookmarkedAt == nil {
                            baseEntity.bookmarkedAt = now
                            baseEntity.lastUpdateTime = now
                        }
                        // database.update(likedEntity, playlist): refresh
                        // name/browseId/thumbnail/isEditable/remoteSongCount
                        // from the remote item (DAO overload takes the older
                        // PlaylistItem type; same fields written here).
                        baseEntity.name = playlist.title
                        baseEntity.browseId = playlist.id
                        baseEntity.thumbnailUrl = playlist.thumbnail
                        baseEntity.isEditable = playlist.isEditable
                        baseEntity.remoteSongCount = playlist.songCountText.flatMap { text in
                            text.range(of: #"\d+"#, options: .regularExpression)
                                .flatMap { Int(text[$0]) }
                        }
                        database.update(baseEntity)
                        localPlaylistIdByBrowseId[playlist.id] = baseEntity.id
                        // Timber.d("syncSavedPlaylists: Updated existing playlist ...")
                    }
                }

                let playlistsToSync = selectedIds.isEmpty
                    ? remotePlaylists
                    : remotePlaylists.filter { selectedIds.contains($0.id) }
                if !selectedIds.isEmpty && playlistsToSync.isEmpty {
                    // Timber.w("syncSavedPlaylists: Selected playlists not
                    // found in remote library; skipping song sync ...")
                }

                for playlist in playlistsToSync {
                    if !isSyncStillEnabled(gen: gen) { return }
                    guard let playlistId = localPlaylistIdByBrowseId[playlist.id]
                        ?? database.playlistByBrowseId(browseId: playlist.id)?.playlist.id
                    else { continue }
                    await syncPlaylist(browseId: playlist.id, playlistId: playlistId)
                }
            }
        }
    }

    func syncAutoSyncPlaylists() async {
        if !isLoggedIn() {
            // Timber.w("Skipping syncAutoSyncPlaylists - user not logged in")
            return
        }
        if !isYtmSyncEnabled() {
            // Timber.w("Skipping syncAutoSyncPlaylists - sync disabled")
            return
        }
        let gen = syncGeneration
        let autoSyncPlaylists = database.playlistsByNameAsc()
            .filter { $0.playlist.isAutoSync && $0.playlist.browseId != nil }

        // Timber.d("syncAutoSyncPlaylists: Found \(autoSyncPlaylists.count) playlists to sync")

        await withTaskGroup(of: Void.self) { group in
            for playlist in autoSyncPlaylists {
                group.addTask { @MainActor [weak self] in
                    guard let self, self.isSyncStillEnabled(gen: gen) else { return }
                    await dbWriteSemaphore.withPermit {
                        guard let browseId = playlist.playlist.browseId else {
                            // Timber.w("syncAutoSyncPlaylists: browseId is null ...")
                            return
                        }
                        await self.syncPlaylist(browseId: browseId,
                                                playlistId: playlist.playlist.id)
                    }
                }
            }
        }
    }

    func syncPlaylistNow(browseId: String, playlistId: String) async {
        await playlistSyncMutex.withLock {
            await syncPlaylist(browseId: browseId, playlistId: playlistId)
        }
    }

    private func syncPlaylist(browseId: String, playlistId: String) async {
        if !isYtmSyncEnabled() {
            // Timber.w("syncPlaylist: Skipping - sync disabled")
            return
        }
        let gen = syncGeneration
        if !isSyncStillEnabled(gen: gen) { return }
        // Timber.d("syncPlaylist: Starting sync for browseId=..., playlistId=...")

        // YouTube.playlist(browseId).completed()
        switch await completedPlaylist(playlistId: browseId) {
        case .failure:
            // Timber.e(e, "syncPlaylist: Failed to fetch playlist from YouTube")
            return
        case .success(let remoteSongs):
            if !isSyncStillEnabled(gen: gen) { return }
            let songs = remoteSongs.map { Self.toMediaMetadata($0) }
            // Timber.d("syncPlaylist: Fetched \(songs.count) songs from remote")

            if songs.isEmpty {
                // Timber.w("syncPlaylist: Remote playlist is empty, skipping sync")
                return
            }

            let remoteIds = songs.map { $0.id }
            if remoteIds.isEmpty {
                // Timber.w("syncPlaylist: No valid song IDs found, skipping sync")
                return
            }

            let localIds = database.playlistSongs(playlistId: playlistId)
                .sorted { $0.map.position < $1.map.position }
                .map { $0.song.id }

            if remoteIds == localIds {
                // Timber.d("syncPlaylist: Local and remote are in sync, no changes needed")
                return
            }

            // Timber.d("syncPlaylist: Updating local playlist ...")
            await database.withTransaction { dao in
                guard isSyncStillEnabled(gen: gen) else { return }
                dao.clearPlaylist(playlistId: playlistId)
                for (idx, song) in songs.enumerated() {
                    guard isSyncStillEnabled(gen: gen) else { return }
                    if dao.song(songId: song.id) == nil {
                        dao.insert(mediaMetadata: song)
                    }
                    dao.insert(OTPlaylistSongMap(
                        playlistId: playlistId,
                        songId: song.id,
                        position: idx,
                        setVideoId: song.setVideoId))
                }
            }
            // Timber.d("syncPlaylist: Successfully synced playlist")
        }
    }

    // -- .completed() equivalents -------------------------------------------
    // PlaylistPage.completed() / LibraryPage.completed(): page through
    // continuations with OTInnerTubeUtils' guards (max 50 requests, stop on
    // repeated continuation / 2 consecutive empty pages).

    private func completedPlaylist(
        playlistId: String
    ) async -> Result<[OTPageSongItem], Error> {
        switch await OTYouTube.playlist(playlistId: playlistId) {
        case .failure(let error):
            return .failure(error)
        case .success(let page):
            let songs = await OTInnerTubeUtils.completePlaylistPage(
                songs: page.songs,
                songsContinuation: page.songsContinuation,
                continuation: page.continuation
            ) { continuation in
                switch await OTYouTube.playlistContinuation(continuation: continuation) {
                case .success(let next):
                    return (songs: next.songs, continuation: next.continuation)
                case .failure:
                    return nil
                }
            }
            return .success(songs)
        }
    }

    private func completedLibrary(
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

    /// SongItem.toMediaMetadata() for OTPageSongItem (thumbnail resized
    /// 544x544, as in models/MediaMetadata.kt conversion).
    private static func toMediaMetadata(_ song: OTPageSongItem) -> OTDBMediaMetadata {
        OTDBMediaMetadata(
            id: song.id,
            title: song.title,
            artists: song.artists.map {
                OTDBMediaMetadata.Artist(id: $0.id, name: $0.name, thumbnailUrl: nil)
            },
            duration: song.duration ?? OTDBMediaMetadata.UNKNOWN_DURATION,
            thumbnailUrl: OTResizeThumbnail(song.thumbnail, 544, 544),
            album: song.album.map {
                OTDBMediaMetadata.Album(id: $0.id, title: $0.name)
            },
            setVideoId: song.setVideoId,
            explicit: song.explicit)
    }

    /// internal fun likedSongTimestamp(baseTimestamp, index)
    static func likedSongTimestamp(baseTimestamp: Date, index: Int) -> Date {
        baseTimestamp.addingTimeInterval(-TimeInterval(index))
    }
}

// MARK: - utils/TranslatorLanguages.kt (56 lines)
// assets/translator_languages.json -> Bundle resource of the same name.
// (OTTranslatorLang/OTTranslatorLanguages already exist elsewhere; this
// port uses distinct OTUtil names with identical parsing/fallback.)

struct OTUtilTranslatorLang: Codable, Hashable {
    var name: String
    var code: String
}

enum OTUtilTranslatorLanguages {
    /// Load languages from translator_languages.json.
    /// Expected format: [{"name":"Japanese","code":"JAPANESE"}, ...]
    /// Falls back to a small built-in list on error or missing asset.
    static func load(bundle: Bundle = .main) -> [OTUtilTranslatorLang] {
        if let url = bundle.url(forResource: "translator_languages", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let parsed = try? JSONSerialization.jsonObject(with: data),
           let arr = parsed as? [Any] {
            var out: [OTUtilTranslatorLang] = []
            for element in arr {
                if let name = element as? String {
                    let code = name.uppercased().replacingOccurrences(of: " ", with: "_")
                    out.append(OTUtilTranslatorLang(name: name, code: code))
                } else if let obj = element as? [String: Any] {
                    let name = (obj["name"] as? String) ?? (obj["label"] as? String) ?? ""
                    let code = (obj["code"] as? String)
                        ?? name.uppercased().replacingOccurrences(of: " ", with: "_")
                    if !name.trimmingCharacters(in: .whitespaces).isEmpty {
                        out.append(OTUtilTranslatorLang(name: name, code: code))
                    }
                }
            }
            if !out.isEmpty { return out }
        }
        // ignore and fallback

        // Fallback list
        return [
            OTUtilTranslatorLang(name: "English", code: "ENGLISH"),
            OTUtilTranslatorLang(name: "Japanese", code: "JAPANESE"),
            OTUtilTranslatorLang(name: "Spanish", code: "SPANISH"),
            OTUtilTranslatorLang(name: "Chinese", code: "CHINESE"),
            OTUtilTranslatorLang(name: "Korean", code: "KOREAN"),
            OTUtilTranslatorLang(name: "French", code: "FRENCH"),
            OTUtilTranslatorLang(name: "German", code: "GERMAN"),
        ]
    }
}

// MARK: - utils/UpdateCheckWorker.kt (52 lines)
// WorkManager CoroutineWorker -> BGTaskScheduler background task on iOS
// (parent registers the BGAppRefreshTask identifier in Info.plist and
// calls doWork() from its handler; no BackgroundTasks import needed here).
// Result.success()/retry() -> OTUtilUpdateCheckResult. Updater ->
// existing OTUpdater (checkForUpdate/isNewerVersion/currentVersion);
// BuildConfig.VERSION_NAME -> OTUpdater.currentVersion.

enum OTUtilUpdateCheckResult {
    case success
    case retry
}

enum OTUtilUpdateCheckWorker {
    /// BGAppRefreshTask identifier the parent registers/schedules.
    static let taskIdentifier = "update_check_work"

    static func doWork() async -> OTUtilUpdateCheckResult {
        let isEnabled = OTPreferenceKeys.EnableUpdateNotificationKey.get(true)
        if !isEnabled { return .success }

        let updateChannel = OTUpdateChannel(
            rawValue: OTPreferenceKeys.UpdateChannelKey.get("")) ?? .stable

        if updateChannel == .nightly { return .success }

        // Updater.getLatestVersionName(forceRefresh = true).onSuccess { ... }
        // A failed fetch is swallowed exactly as Kotlin's onSuccess-only
        // chain (only a thrown exception outside it would retry).
        if case .success(let info) = await OTUpdater.checkForUpdate() {
            let latestVersion = info.latestVersion
            if OTUpdater.isNewerVersion(latest: latestVersion,
                                        current: OTUpdater.currentVersion) {
                await OTUtilUpdateNotificationManager.notifyIfNewVersion(
                    latestVersion: latestVersion)
            }
        }

        return .success
    }
}

// MARK: - utils/UpdateNotificationManager.kt (157 lines)
// NotificationChannel/NotificationCompat -> UserNotifications
// (UNUserNotificationCenter, category + download action);
// WorkManager periodic work (6h, 30min flex, CONNECTED + battery-not-low,
// KEEP) -> BGTaskScheduler note: iOS decides actual run times, earliest
// begin date = +6h, requiresNetworkConnectivity = true; parent owns the
// BGTaskScheduler registration (Info.plist BGTaskSchedulerPermitted-
// Identifiers + handler calling OTUtilUpdateCheckWorker.doWork()).
// PendingIntent open-app (navigate_to=settings/update) -> notification
// userInfo; download action -> OTUpdater release page URL (iOS cannot
// sideload-install an APK; same caption as OTUpdater).

enum OTUtilUpdateNotificationManager {
    private static let channelId = "update_notification_channel"
    private static let notificationId = "9999" // NOTIFICATION_ID = 9999
    private static let workName = "update_check_work"
    private static let checkIntervalMs: Int64 = 6 * 60 * 60 * 1000
    private static let downloadActionId = "download"

    /// createNotificationChannel: iOS has no channels; the equivalent is
    /// registering the notification category (with the download action)
    /// and requesting authorization.
    static func createNotificationChannel() {
        let downloadAction = UNNotificationAction(
            identifier: downloadActionId,
            title: "Download", // R.string.download
            options: [.foreground])
        let category = UNNotificationCategory(
            identifier: channelId,
            actions: [downloadAction],
            intentIdentifiers: [],
            options: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// schedulePeriodicUpdateCheck: record the KEEP-policy schedule intent
    /// (6h interval, network + battery-not-low constraints). Parent turns
    /// this into a BGAppRefreshTaskRequest(identifier: workName) with
    /// earliestBeginDate = now + 6h; ExistingPeriodicWorkPolicy.KEEP means
    /// an already-scheduled check is left alone.
    static func schedulePeriodicUpdateCheck() {
        let defaults = UserDefaults.standard
        let key = "\(workName).nextEarliestBegin"
        if defaults.object(forKey: key) != nil {
            return // KEEP
        }
        defaults.set(Date().addingTimeInterval(TimeInterval(checkIntervalMs) / 1000),
                     forKey: key)
    }

    /// cancelPeriodicUpdateCheck: WorkManager.cancelUniqueWork(WORK_NAME)
    /// -> parent calls BGTaskScheduler.cancel(taskRequestWithIdentifier:);
    /// here the recorded schedule intent is cleared.
    static func cancelPeriodicUpdateCheck() {
        UserDefaults.standard.removeObject(forKey: "\(workName).nextEarliestBegin")
    }

    /// checkForUpdates (Kotlin body only cancels the periodic work on IO,
    /// silently failing) — ported as-is.
    static func checkForUpdates() {
        Task {
            cancelPeriodicUpdateCheck()
        }
    }

    static func notifyIfNewVersion(latestVersion: String) async {
        let lastNotified = OTPreferenceKeys.LastNotifiedVersionKey.get("")

        if latestVersion != lastNotified
            && OTUpdater.isNewerVersion(latest: latestVersion,
                                        current: OTUpdater.currentVersion) {
            await showUpdateNotification(newVersion: latestVersion)
            OTPreferenceKeys.LastNotifiedVersionKey.set(latestVersion)
        }
        // catch: silently fail (Kotlin)
    }

    private static func showUpdateNotification(newVersion: String) async {
        createNotificationChannel()

        let content = UNMutableNotificationContent()
        // R.string.update_notification_title / _text(newVersion)
        content.title = "Update available"
        content.body = "Version \(newVersion) is available"
        content.sound = .default
        content.categoryIdentifier = channelId
        // openAppIntent extra navigate_to=settings/update +
        // downloadIntent ACTION_VIEW Updater.getLatestDownloadUrl()
        content.userInfo = [
            "navigate_to": "settings/update",
            "download_url": OTUpdater.repoURL + "/releases/latest",
        ]

        let request = UNNotificationRequest(
            identifier: notificationId,
            content: content,
            trigger: nil) // notify immediately, autoCancel on tap
        // Missing POST_NOTIFICATIONS permission -> add() errors; swallowed.
        try? await UNUserNotificationCenter.current().add(request)
    }

    static func cancelUpdateNotification() {
        UNUserNotificationCenter.current()
            .removeDeliveredNotifications(withIdentifiers: [notificationId])
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [notificationId])
    }
}

// MARK: - utils/Utils.kt (23 lines)
// OpenTune Project Original (2026), Arturo254, GPL-3.0.
// Android: reportException(Throwable) + setAppLocale(Context, Locale).
// iOS: printStackTrace -> debugPrint of the error; Configuration locale
// override has no per-process equivalent, so the choice is persisted to
// AppleLanguages (takes full effect on next launch) and also exposed via
// OTUtils.currentLocaleOverride for in-app string lookup.

enum OTUtils {
    /// Utils.kt:14-16 `fun reportException(throwable: Throwable)`.
    static func reportException(_ error: Error) {
        // throwable.printStackTrace()
        debugPrint(error)
    }

    /// Last locale set through setAppLocale (Android mutates the live
    /// Configuration; iOS cannot, see caption below).
    private(set) static var currentLocaleOverride: Locale?

    /// Utils.kt:18-23 `fun setAppLocale(context, locale)` (@Suppress DEPRECATION).
    /// iOS-impossible as written: there is no Resources.updateConfiguration.
    /// Equivalent: persist AppleLanguages so the next launch uses it, and
    /// remember it in-process for callers that resolve strings manually.
    static func setAppLocale(_ locale: Locale) {
        currentLocaleOverride = locale
        let identifier = locale.identifier
        UserDefaults.standard.set([identifier], forKey: "AppleLanguages")
        UserDefaults.standard.synchronize()
    }

    /// Convenience overload taking a BCP-47 / POSIX identifier string.
    static func setAppLocale(identifier: String) {
        setAppLocale(Locale(identifier: identifier))
    }
}

// MARK: - utils/WebAuthSessionCleaner.kt (83 lines)
// ArchiveTune (2026), Rukamori, GPL-3.0.
// Android CookieManager/WebStorage/WebViewDatabase ->
// WKWebsiteDataStore.default() + WKHTTPCookieStore (WebKit).
// Android removeSessionCookies + removeAllCookies == delete every cookie;
// WebStorage.deleteAllData + WebViewDatabase clear* == remove all website
// data types (local/session storage, IndexedDB, caches, form data).

enum OTWebAuthSessionCleaner {
    /// WebAuthSessionCleaner.kt:19-25 `clearPlaybackWebAuthSession(context)`.
    /// Synchronous fire-and-forget variant (Android passes null callbacks).
    static func clearPlaybackWebAuthSession() {
        clearWebAuthStorage()
        let cookieStore = WKWebsiteDataStore.default().httpCookieStore
        cookieStore.getAllCookies { cookies in
            // removeSessionCookies(null); removeAllCookies(null); flush()
            for cookie in cookies {
                cookieStore.delete(cookie)
            }
        }
    }

    /// WebAuthSessionCleaner.kt:27-42 `suspend clearWebAuthSession(context)`.
    /// withContext(Dispatchers.Main.immediate) -> @MainActor; the nested
    /// removeSessionCookies { removeAllCookies { flush(); resume } }
    /// callback chain -> awaited cookie deletion.
    @MainActor
    static func clearWebAuthSession() async {
        clearWebAuthStorage()
        let cookieStore = WKWebsiteDataStore.default().httpCookieStore
        let cookies: [HTTPCookie] = await withCheckedContinuation { continuation in
            cookieStore.getAllCookies { continuation.resume(returning: $0) }
        }
        for cookie in cookies {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                cookieStore.delete(cookie) { continuation.resume() }
            }
        }
        // cookieManager.flush() has no iOS equivalent; WKHTTPCookieStore
        // persists deletions itself.
    }

    /// WebAuthSessionCleaner.kt:44-71 `resetAuthWebViewSession(...)`.
    /// setAcceptCookie(true) / setAcceptThirdPartyCookies(webView, true):
    /// WKWebView accepts first- and third-party cookies by default and has
    /// no toggle, so those two calls are captions only.
    @MainActor
    static func resetAuthWebViewSession(
        webView: WKWebView,
        clearCookies: Bool = true,
        onReady: @escaping () -> Void
    ) {
        webView.stopLoading()
        // webView.clearHistory(): no public WKWebView API (backForwardList
        // is read-only). Loading about:blank would also destroy the page
        // the caller is about to navigate, so this step is captioned.
        // webView.clearFormData() + webView.clearCache(true):
        clearWebAuthStorage()

        // cookieManager.setAcceptCookie(true)
        // cookieManager.setAcceptThirdPartyCookies(webView, true)
        if !clearCookies {
            onReady()
            return
        }

        let cookieStore = webView.configuration.websiteDataStore.httpCookieStore
        cookieStore.getAllCookies { cookies in
            // removeSessionCookies { removeAllCookies { flush(); ... } }
            let group = DispatchGroup()
            for cookie in cookies {
                group.enter()
                cookieStore.delete(cookie) { group.leave() }
            }
            group.notify(queue: .main) {
                // setAcceptCookie(true); setAcceptThirdPartyCookies(webView, true)
                onReady()
            }
        }
    }

    /// WebAuthSessionCleaner.kt:73-82 `private clearWebAuthStorage(context)`.
    /// WebStorage.deleteAllData() + WebViewDatabase.clearFormData() /
    /// clearHttpAuthUsernamePassword() / clearUsernamePassword().
    /// iOS keeps HTTP-auth credentials in the shared URLCredentialStorage
    /// and form/autofill data inside the website data store; both are
    /// cleared here. (Keychain-stored passwords are the user's, untouched,
    /// exactly as Android cannot clear the system autofill service.)
    private static func clearWebAuthStorage() {
        let dataStore = WKWebsiteDataStore.default()
        let allTypes = WKWebsiteDataStore.allWebsiteDataTypes()
        dataStore.removeData(ofTypes: allTypes,
                             modifiedSince: Date(timeIntervalSince1970: 0)) {}
        // clearHttpAuthUsernamePassword()
        let credentialStorage = URLCredentialStorage.shared
        for (protectionSpace, credentials) in credentialStorage.allCredentials {
            for (_, credential) in credentials {
                credentialStorage.remove(credential, for: protectionSpace)
            }
        }
    }
}

// MARK: - utils/Updater.kt (705 lines)
// OpenTune Project Original (2026), Arturo254, GPL-3.0.
// Version-check / changelog / release-cache logic ported exactly:
// GitHub releases API (the CODEBERG_* names are Android's own misnomer,
// kept verbatim), ETag + fingerprint + 6h cache in DataStore ->
// UserDefaults via OTPreferenceKeys (same storage strings), nightly
// update.json channel, SemVer compare, commit history.
// iOS-IMPOSSIBLE: APK download-for-install and installApk (unknown-source
// settings intent + FileProvider ACTION_VIEW). iOS apps cannot install
// other apps; downloadApk still streams the file with progress, and
// installApk reports false and surfaces the release page URL instead.
// Type names are OTUtils*-prefixed: OTUpdater/OTReleaseInfo/OTUpdateInfo
// already exist in IntegrationsFull.swift (feature-level port).

/// Updater.kt:46-52 `data class GitCommit`.
struct OTUtilsGitCommit: Equatable, Hashable, Identifiable {
    var sha: String
    var message: String
    var author: String
    var date: String
    var url: String
    var id: String { sha + url }
}

/// Updater.kt:54-60 `data class ReleaseInfo`.
struct OTUtilsReleaseInfo: Equatable, Hashable, Identifiable {
    var tagName: String
    var name: String
    var body: String?
    var publishedAt: String
    var htmlUrl: String
    var id: String { tagName + publishedAt }
}

/// Updater.kt:62-67 `data class NightlyInfo`.
struct OTUtilsNightlyInfo: Equatable, Hashable {
    var versionName: String
    var apkUrl: String
    var changelog: String?
    var publishedAt: String
}

/// Updater.kt:69-76 `data class UpdateInfo`.
struct OTUtilsUpdateInfo: Equatable, Hashable {
    var tagName: String
    var versionName: String
    var downloadUrl: String
    var releasePageUrl: String
    var releaseNotes: String?
    var publishedAt: String
}

/// Updater.kt error surface: Kotlin throws IllegalStateException(message);
/// Swift Result failure needs an Error, so the message rides here verbatim.
struct OTUtilsUpdaterError: LocalizedError, Equatable {
    var message: String
    var errorDescription: String? { message }
}

/// Updater.kt:88-705 `object Updater`.
enum OTUtilsUpdater {
    // Updater.kt:43-44 (names kept verbatim from Android).
    private static let CODEBERG_API_BASE = "https://api.github.com/repos/aternosbot90/opentune_pc"
    private static let CODEBERG_REPO_URL = "https://github.com/aternosbot90/opentune_pc"
    // Updater.kt:78-79
    private static let APK_ASSET_NAME = "OpenTune-PC-3.1.28-universal-release.apk"
    private static let NIGHTLY_JSON_URL = "https://pub-2218e6bbd5b948e1b5d882cf4d92086d.r2.dev/update.json"

    /// Public release page, for the iOS "report + release link only" path.
    static var releasePageURL: String { CODEBERG_REPO_URL + "/releases" }

    // Updater.kt:81-85 `private data class ReleasesNetworkResult`.
    private struct ReleasesNetworkResult {
        var status: Int // HttpStatusCode.value
        var body: String?
        var etag: String?
    }

    // Updater.kt:89-95: `private val client = HttpClient()`,
    // ReleaseCacheCheckIntervalMs, lastCheckTime, cachedNightlyInfo.
    private static let client = URLSession(configuration: .default)
    private static let ReleaseCacheCheckIntervalMs: Int64 = 6 * 60 * 60 * 1000
    private(set) static var lastCheckTime: Int64 = -1
    private static var cachedNightlyInfo: OTUtilsNightlyInfo?

    private static func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }

    // MARK: SemVer (Updater.kt:97-212)

    /// Updater.kt:97-130 `private data class SemVer : Comparable<SemVer>`.
    private struct SemVer: Comparable, Equatable {
        var major: Int
        var minor: Int
        var patch: Int
        var preRelease: [PreReleaseIdentifier]

        static func < (lhs: SemVer, rhs: SemVer) -> Bool {
            if lhs.major != rhs.major { return lhs.major < rhs.major }
            if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
            if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
            let thisIsStable = lhs.preRelease.isEmpty
            let otherIsStable = rhs.preRelease.isEmpty
            if thisIsStable && !otherIsStable { return false } // return 1
            if !thisIsStable && otherIsStable { return true } // return -1
            let maxIndex = min(lhs.preRelease.count, rhs.preRelease.count)
            for i in 0..<maxIndex {
                if lhs.preRelease[i] != rhs.preRelease[i] {
                    return lhs.preRelease[i] < rhs.preRelease[i]
                }
            }
            return lhs.preRelease.count < rhs.preRelease.count
        }

        /// Updater.kt:124-129 `normalizedName()`.
        func normalizedName() -> String {
            if preRelease.isEmpty {
                return "\(major).\(minor).\(patch)"
            } else {
                return "\(major).\(minor).\(patch)-"
                    + preRelease.map { $0.raw }.joined(separator: ".")
            }
        }
    }

    /// Updater.kt:132-152 sealed PreReleaseIdentifier +
    /// NumericIdentifier / AlphaIdentifier (numeric < alpha, numeric
    /// compares by value, alpha lexicographically; data-class equality
    /// compares raw + value, which synthesized Equatable reproduces).
    private enum PreReleaseIdentifier: Comparable, Equatable {
        case numeric(raw: String, value: Int64)
        case alpha(raw: String)

        var raw: String {
            switch self {
            case .numeric(let raw, _): return raw
            case .alpha(let raw): return raw
            }
        }

        static func < (lhs: PreReleaseIdentifier, rhs: PreReleaseIdentifier) -> Bool {
            switch (lhs, rhs) {
            case (.numeric(_, let a), .numeric(_, let b)): return a < b
            case (.numeric, .alpha): return true // NumericIdentifier -> -1
            case (.alpha, .numeric): return false // AlphaIdentifier -> 1
            case (.alpha(let a), .alpha(let b)): return a < b
            }
        }
    }

    // Updater.kt:154-155 semVerRegex (verbatim pattern).
    private static let semVerRegex = try! NSRegularExpression(
        pattern: #"(?i)\bv?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?\b"#)

    /// Updater.kt:157-179 `parseSemVerOrNull`.
    private static func parseSemVerOrNull(_ text: String) -> SemVer? {
        let range = NSRange(text.startIndex..., in: text)
        guard let match = semVerRegex.firstMatch(in: text, range: range) else { return nil }
        func group(_ index: Int) -> String? {
            let r = match.range(at: index)
            guard r.location != NSNotFound, let swiftRange = Range(r, in: text) else { return nil }
            return String(text[swiftRange])
        }
        guard let major = group(1).flatMap({ Int($0) }),
              let minor = group(2).flatMap({ Int($0) }),
              let patch = group(3).flatMap({ Int($0) }) else { return nil }
        let preReleaseText = group(4).flatMap {
            $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0
        }
        let preRelease: [PreReleaseIdentifier] = preReleaseText?
            .split(separator: ".", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { identifier in
                if identifier.allSatisfy({ $0.isNumber && $0.isASCII }),
                   let value = Int64(identifier) {
                    return .numeric(raw: identifier, value: value)
                } else {
                    return .alpha(raw: identifier)
                }
            } ?? []
        return SemVer(major: major, minor: minor, patch: patch, preRelease: preRelease)
    }

    /// Updater.kt:181-182 `parseReleaseSemVerOrNull`.
    private static func parseReleaseSemVerOrNull(_ release: OTUtilsReleaseInfo) -> SemVer? {
        parseSemVerOrNull(release.tagName) ?? parseSemVerOrNull(release.name)
    }

    /// Updater.kt:184-195 `isSameVersion` (internal in Kotlin).
    static func isSameVersion(_ a: String, _ b: String) -> Bool {
        let aSemVer = parseSemVerOrNull(a)
        let bSemVer = parseSemVerOrNull(b)
        if let aSemVer, let bSemVer {
            return aSemVer.major == bSemVer.major
                && aSemVer.minor == bSemVer.minor
                && aSemVer.patch == bSemVer.patch
                && aSemVer.preRelease == bSemVer.preRelease
        } else {
            return a.trimmingCharacters(in: .whitespacesAndNewlines)
                == b.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// Updater.kt:197-205 `isNewerVersion` (internal in Kotlin).
    static func isNewerVersion(latest: String, current: String) -> Bool {
        let latestSemVer = parseSemVerOrNull(latest)
        let currentSemVer = parseSemVerOrNull(current)
        if let latestSemVer, let currentSemVer {
            return latestSemVer > currentSemVer
        } else {
            return !isSameVersion(latest, current)
        }
    }

    /// Updater.kt:207-218 `findLatestRelease` (internal in Kotlin):
    /// stable releases preferred, then highest SemVer, then publishedAt.
    static func findLatestRelease(_ releases: [OTUtilsReleaseInfo]) -> OTUtilsReleaseInfo? {
        if releases.isEmpty { return nil }
        let parsed: [(SemVer, OTUtilsReleaseInfo)] = releases.compactMap { release in
            parseReleaseSemVerOrNull(release).map { ($0, release) }
        }
        if parsed.isEmpty { return releases.first }
        let stable = parsed.filter { $0.0.preRelease.isEmpty }
        let candidates = stable.isEmpty ? parsed : stable
        return candidates.max { a, b in
            if a.0 != b.0 { return a.0 < b.0 }
            return a.1.publishedAt < b.1.publishedAt
        }?.1
    }

    /// Updater.kt:220-221 `preferredReleaseVersionNameOrNull`.
    private static func preferredReleaseVersionNameOrNull(_ release: OTUtilsReleaseInfo) -> String? {
        parseReleaseSemVerOrNull(release)?.normalizedName()
    }

    // MARK: JSON helpers (org.json optString/optJSONArray semantics)

    private static func parseJSONObject(_ text: String) throws -> [String: Any] {
        let obj = try JSONSerialization.jsonObject(with: Data(text.utf8))
        guard let dict = obj as? [String: Any] else {
            throw OTUtilsUpdaterError(message: "JSON object expected")
        }
        return dict
    }

    private static func parseJSONArray(_ text: String) throws -> [Any] {
        let obj = try JSONSerialization.jsonObject(with: Data(text.utf8))
        guard let array = obj as? [Any] else {
            throw OTUtilsUpdaterError(message: "JSON array expected")
        }
        return array
    }

    /// JSONObject.optString(name, fallback).
    private static func optString(_ obj: [String: Any], _ name: String, _ fallback: String = "") -> String {
        guard let value = obj[name], !(value is NSNull) else { return fallback }
        if let string = value as? String { return string }
        return String(describing: value)
    }

    /// Updater.kt:223-248 `parseReleasesJson`: only releases carrying an
    /// .apk asset (exact APK_ASSET_NAME or any *.apk, case-insensitive).
    private static func parseReleasesJson(_ json: String) throws -> [OTUtilsReleaseInfo] {
        let jsonArray = try parseJSONArray(json)
        var releases: [OTUtilsReleaseInfo] = []
        releases.reserveCapacity(jsonArray.count)
        for element in jsonArray {
            guard let item = element as? [String: Any] else {
                throw OTUtilsUpdaterError(message: "Release entry is not an object")
            }
            let assets = item["assets"] as? [Any]
            var hasApkAsset = false
            if let assets {
                for assetElement in assets {
                    let assetName = (assetElement as? [String: Any])
                        .map { optString($0, "name", "") } ?? ""
                    if assetName == APK_ASSET_NAME
                        || assetName.lowercased().hasSuffix(".apk") {
                        hasApkAsset = true
                        break
                    }
                }
            }
            if !hasApkAsset { continue }
            releases.append(OTUtilsReleaseInfo(
                tagName: optString(item, "tag_name", ""),
                name: optString(item, "name", ""),
                body: item["body"] != nil ? optString(item, "body") : nil,
                publishedAt: optString(item, "published_at", ""),
                htmlUrl: optString(item, "html_url", "")
            ))
        }
        return releases
    }

    /// Updater.kt:250-260 `getTopReleaseFingerprint`.
    private static func getTopReleaseFingerprint(_ releases: [OTUtilsReleaseInfo]) -> String {
        guard let latest = findLatestRelease(releases) else { return "" }
        return [latest.tagName, latest.name, latest.publishedAt,
                latest.body ?? "", latest.htmlUrl].joined(separator: "||")
    }

    // MARK: Network + channel (Updater.kt:263-341)

    private static func httpGet(_ urlString: String,
                                headers: [String: String]) async throws -> (Int, String, [AnyHashable: Any]) {
        guard let url = URL(string: urlString) else {
            throw OTUtilsUpdaterError(message: "Invalid URL: \(urlString)")
        }
        var request = URLRequest(url: url)
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        let (data, response) = try await client.data(for: request)
        let http = response as? HTTPURLResponse
        return (http?.statusCode ?? -1,
                String(data: data, encoding: .utf8) ?? "",
                http?.allHeaderFields ?? [:])
    }

    /// Updater.kt:263-292 `fetchReleasesNetwork`.
    private static func fetchReleasesNetwork(perPage: Int,
                                             cachedEtag: String?) async throws -> ReleasesNetworkResult {
        var headers = ["Accept": "application/vnd.github+json", "User-Agent": "OpenTune"]
        if let cachedEtag, !cachedEtag.trimmingCharacters(in: .whitespaces).isEmpty {
            headers["If-None-Match"] = cachedEtag
        }
        let (status, body, responseHeaders) = try await httpGet(
            "\(CODEBERG_API_BASE)/releases?per_page=\(perPage)", headers: headers)
        let etag = responseHeaders.first {
            ($0.key as? String)?.lowercased() == "etag"
        }?.value as? String
        if status == 304 { // HttpStatusCode.NotModified
            return ReleasesNetworkResult(status: status, body: nil, etag: cachedEtag ?? etag)
        } else {
            return ReleasesNetworkResult(status: status, body: body, etag: etag)
        }
    }

    /// Updater.kt:294-297 `getCurrentUpdateChannel`: DataStore
    /// UpdateChannelKey -> UserDefaults (same "updateChannel" string),
    /// unknown values fall back to STABLE (runCatching valueOf).
    private static func getCurrentUpdateChannel() async -> OTUpdateChannel {
        let channelName = UserDefaults.standard.string(
            forKey: OTPreferenceKeys.UpdateChannelKey.name) ?? OTUpdateChannel.stable.rawValue
        return OTUpdateChannel(rawValue: channelName) ?? .stable
    }

    /// Updater.kt:299-323 `fetchNightlyJson`.
    private static func fetchNightlyJson() async throws -> OTUtilsNightlyInfo {
        let (_, response, _) = try await httpGet(NIGHTLY_JSON_URL, headers: [
            "Accept": "application/json", "User-Agent": "OpenTune",
        ])
        let json = try parseJSONObject(response)
        // El JSON está en /nightly/update.json pero el APK debe servirse sin /nightly/
        // (Android's replace is a same-string no-op; preserved verbatim.)
        let rawApkUrl = optString(json, "apkUrl", "")
        let fixedApkUrl = rawApkUrl.replacingOccurrences(
            of: "https://pub-2218e6bbd5b948e1b5d882cf4d92086d.r2.dev/",
            with: "https://pub-2218e6bbd5b948e1b5d882cf4d92086d.r2.dev/")
        let changelog = optString(json, "changelog", "")
        return OTUtilsNightlyInfo(
            versionName: optString(json, "versionName", "unknown"),
            apkUrl: fixedApkUrl.isEmpty
                ? "https://pub-2218e6bbd5b948e1b5d882cf4d92086d.r2.dev/app-universal-release.apk"
                : fixedApkUrl,
            changelog: changelog.isEmpty ? nil : changelog,
            publishedAt: optString(json, "publishedAt", "")
        )
    }

    // MARK: Public API (Updater.kt:325-405, "compatibilidad obligatoria")

    /// Updater.kt:327-335 `getCachedReleases` (empty on NIGHTLY channel).
    static func getCachedReleases() async -> [OTUtilsReleaseInfo] {
        if await getCurrentUpdateChannel() == .nightly { return [] }
        let cachedJson = UserDefaults.standard.string(
            forKey: OTPreferenceKeys.GitHubReleasesJsonKey.name)
        guard let cachedJson,
              !cachedJson.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return (try? parseReleasesJson(cachedJson)) ?? []
    }

    /// Updater.kt:337-347 `getLatestVersionName`.
    static func getLatestVersionName(forceRefresh: Bool = false) async -> Result<String, Error> {
        do {
            switch await getCurrentUpdateChannel() {
            case .stable:
                let latest = try await getLatestReleaseInfo(forceRefresh: forceRefresh).get()
                return .success(preferredReleaseVersionNameOrNull(latest)
                    ?? (latest.name.trimmingCharacters(in: .whitespaces).isEmpty
                        ? latest.tagName : latest.name))
            case .nightly:
                return .success(try await fetchNightlyJson().versionName)
            }
        } catch { return .failure(error) }
    }

    /// Updater.kt:349-355 `getLatestReleaseNotes`.
    static func getLatestReleaseNotes() async -> Result<String?, Error> {
        do {
            switch await getCurrentUpdateChannel() {
            case .stable:
                return .success(try await getLatestReleaseInfo().get().body)
            case .nightly:
                return .success(try await fetchNightlyJson().changelog)
            }
        } catch { return .failure(error) }
    }

    /// Updater.kt:357-379 `getLatestReleaseInfo`.
    static func getLatestReleaseInfo(forceRefresh: Bool = false) async -> Result<OTUtilsReleaseInfo, Error> {
        do {
            switch await getCurrentUpdateChannel() {
            case .stable:
                let releases = try await getAllReleases(forceRefresh: forceRefresh).get()
                guard let latest = findLatestRelease(releases) else {
                    throw OTUtilsUpdaterError(message: "No releases found")
                }
                lastCheckTime = nowMs()
                return .success(latest)
            case .nightly:
                let nightly = try await fetchNightlyJson()
                cachedNightlyInfo = nightly
                return .success(OTUtilsReleaseInfo(
                    tagName: nightly.versionName,
                    name: nightly.versionName,
                    body: nightly.changelog,
                    publishedAt: nightly.publishedAt,
                    htmlUrl: nightly.apkUrl
                ))
            }
        } catch { return .failure(error) }
    }

    // MARK: Update check (Updater.kt:381-482)

    /// Updater.kt:386-398 `checkForUpdate(currentVersionName, forceRefresh)`.
    /// Comprueba si hay una versión más reciente que currentVersionName.
    static func checkForUpdate(currentVersionName: String,
                               forceRefresh: Bool = true) async -> Result<OTUtilsUpdateInfo?, Error> {
        do {
            switch await getCurrentUpdateChannel() {
            case .stable:
                return .success(try await checkForUpdateStable(
                    currentVersionName, forceRefresh: forceRefresh))
            case .nightly:
                return .success(try await checkForUpdateNightly(currentVersionName))
            }
        } catch { return .failure(error) }
    }

    /// Updater.kt:400-418 `checkForUpdateStable`.
    private static func checkForUpdateStable(_ currentVersionName: String,
                                             forceRefresh: Bool = true) async throws -> OTUtilsUpdateInfo? {
        let latest = try await getLatestReleaseInfo(forceRefresh: forceRefresh).get()
        let latestVersionName = preferredReleaseVersionNameOrNull(latest)
            ?? (latest.name.trimmingCharacters(in: .whitespaces).isEmpty
                ? latest.tagName : latest.name)
        if !isNewerVersion(latest: latestVersionName, current: currentVersionName) {
            return nil
        }
        let downloadUrl = await resolveApkDownloadUrl(tagName: latest.tagName)
        return OTUtilsUpdateInfo(
            tagName: latest.tagName,
            versionName: latestVersionName,
            downloadUrl: downloadUrl,
            releasePageUrl: latest.htmlUrl,
            releaseNotes: latest.body,
            publishedAt: latest.publishedAt
        )
    }

    /// Updater.kt:420-436 `checkForUpdateNightly` (any difference counts).
    private static func checkForUpdateNightly(_ currentVersionName: String) async throws -> OTUtilsUpdateInfo? {
        let nightly = try await fetchNightlyJson()
        if isSameVersion(nightly.versionName, currentVersionName) {
            return nil
        } else {
            cachedNightlyInfo = nightly
            return OTUtilsUpdateInfo(
                tagName: nightly.versionName,
                versionName: nightly.versionName,
                downloadUrl: nightly.apkUrl,
                releasePageUrl: nightly.apkUrl,
                releaseNotes: nightly.changelog,
                publishedAt: nightly.publishedAt
            )
        }
    }

    /// android.net.Uri.encode: leaves [A-Za-z0-9_-!.~'()*] unescaped.
    private static func uriEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "_-!.~'()*")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    /// Updater.kt:438-465 `resolveApkDownloadUrl`: exact APK_ASSET_NAME
    /// asset wins, else first *.apk asset, else the constructed fallback.
    private static func resolveApkDownloadUrl(tagName: String) async -> String {
        let encodedTag = uriEncode(tagName)
        let fallback = "\(CODEBERG_REPO_URL)/releases/download/\(encodedTag)/\(APK_ASSET_NAME)"
        do {
            let (_, response, _) = try await httpGet(
                "\(CODEBERG_API_BASE)/releases/tags/\(encodedTag)",
                headers: ["Accept": "application/json", "User-Agent": "OpenTune"])
            let root = try parseJSONObject(response)
            guard let assets = root["assets"] as? [Any] else { return fallback }
            var fallbackApkUrl: String?
            for element in assets {
                guard let asset = element as? [String: Any] else { continue }
                let name = optString(asset, "name")
                let url = optString(asset, "browser_download_url")
                if url.trimmingCharacters(in: .whitespaces).isEmpty { continue }
                if name.caseInsensitiveCompare(APK_ASSET_NAME) == .orderedSame {
                    return url
                }
                if fallbackApkUrl == nil && name.lowercased().hasSuffix(".apk") {
                    fallbackApkUrl = url
                }
            }
            return fallbackApkUrl ?? fallback
        } catch {
            return fallback // runCatching{}.getOrDefault(fallback)
        }
    }

    // MARK: Download / install (Updater.kt:467-515)

    /// Updater.kt:468-490 `downloadApk(url, destinationFile): Flow<Float>`.
    /// Emits downloaded/total, or -1 when content length is unknown,
    /// reading in 8 KiB chunks exactly like the ByteReadChannel loop.
    /// iOS caption: the downloaded .apk cannot be installed (see
    /// installApk); this only fetches the file, e.g. for sharing/report.
    static func downloadApk(url: String,
                            destinationFile: URL) -> AsyncThrowingStream<Float, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard let remote = URL(string: url) else {
                        throw OTUtilsUpdaterError(message: "Invalid URL: \(url)")
                    }
                    let (bytes, response) = try await client.bytes(from: remote)
                    let totalBytes = response.expectedContentLength // -1 if unknown
                    var downloadedBytes: Int64 = 0
                    // destinationFile.parentFile?.mkdirs()
                    try FileManager.default.createDirectory(
                        at: destinationFile.deletingLastPathComponent(),
                        withIntermediateDirectories: true)
                    FileManager.default.createFile(atPath: destinationFile.path, contents: nil)
                    let output = try FileHandle(forWritingTo: destinationFile)
                    defer { try? output.close() }
                    var buffer = Data()
                    buffer.reserveCapacity(1024 * 8)
                    for try await byte in bytes {
                        buffer.append(byte)
                        if buffer.count >= 1024 * 8 {
                            try output.write(contentsOf: buffer)
                            downloadedBytes += Int64(buffer.count)
                            buffer.removeAll(keepingCapacity: true)
                            continuation.yield(totalBytes > 0
                                ? Float(downloadedBytes) / Float(totalBytes) : -1)
                        }
                    }
                    if !buffer.isEmpty {
                        try output.write(contentsOf: buffer)
                        downloadedBytes += Int64(buffer.count)
                        continuation.yield(totalBytes > 0
                            ? Float(downloadedBytes) / Float(totalBytes) : -1)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Updater.kt:492-515 `installApk(context, apkFile)`.
    /// iOS-IMPOSSIBLE: no unknown-source install permission, no
    /// FileProvider, no ACTION_VIEW package-archive intent; an iOS app
    /// cannot install another app. Report-only equivalent: returns false
    /// and the caller should open `releasePageURL` (or the update's
    /// releasePageUrl) so the user can get the new build themselves
    /// (TestFlight / AltStore / Sideloadly / App Store).
    @discardableResult
    static func installApk(apkFile: URL) -> Bool {
        _ = apkFile
        return false
    }

    // MARK: Commits / latest download URL (Updater.kt:517-603)

    /// Updater.kt:519-545 `getCommitHistory(count, branch)`.
    static func getCommitHistory(count: Int = 20,
                                 branch: String = "main") async -> Result<[OTUtilsGitCommit], Error> {
        do {
            let (_, response, _) = try await httpGet(
                "\(CODEBERG_API_BASE)/commits?sha=\(uriEncode(branch))&per_page=\(count)",
                headers: ["Accept": "application/vnd.github+json", "User-Agent": "OpenTune"])
            let jsonArray = try parseJSONArray(response)
            var commits: [OTUtilsGitCommit] = []
            for element in jsonArray {
                guard let commitObj = element as? [String: Any],
                      let commit = commitObj["commit"] as? [String: Any] else {
                    throw OTUtilsUpdaterError(message: "Commit entry missing 'commit' object")
                }
                let authorObj = commit["author"] as? [String: Any]
                commits.append(OTUtilsGitCommit(
                    sha: String(optString(commitObj, "sha", "").prefix(7)),
                    message: optString(commit, "message", "")
                        .components(separatedBy: "\n").first ?? "",
                    author: authorObj.map { optString($0, "name", "Unknown") } ?? "Unknown",
                    date: authorObj.map { optString($0, "date", "") } ?? "",
                    url: optString(commitObj, "html_url", "")
                ))
            }
            return .success(commits)
        } catch { return .failure(error) }
    }

    /// Updater.kt:547-595 `getLatestDownloadUrl` (synchronous; Android
    /// runBlocking around DataStore reads, UserDefaults reads are sync).
    /// Uses the cached release list to avoid network I/O, per Android.
    static func getLatestDownloadUrl() -> String {
        let channelName = UserDefaults.standard.string(
            forKey: OTPreferenceKeys.UpdateChannelKey.name) ?? OTUpdateChannel.stable.rawValue
        let channel = OTUpdateChannel(rawValue: channelName) ?? .stable
        switch channel {
        case .stable:
            let cachedJson = UserDefaults.standard.string(
                forKey: OTPreferenceKeys.GitHubReleasesJsonKey.name)
            let latest: OTUtilsReleaseInfo? = {
                guard let cachedJson,
                      !cachedJson.trimmingCharacters(in: .whitespaces).isEmpty,
                      let releases = try? parseReleasesJson(cachedJson) else { return nil }
                return findLatestRelease(releases)
            }()
            guard let rel = latest else { return "\(CODEBERG_REPO_URL)/releases" }
            let dynamicUrl: String? = {
                guard let arr = try? parseJSONArray(cachedJson ?? "[]") else { return nil }
                for element in arr {
                    guard let obj = element as? [String: Any],
                          optString(obj, "tag_name") == rel.tagName,
                          let assets = obj["assets"] as? [Any] else { continue }
                    for assetElement in assets {
                        guard let asset = assetElement as? [String: Any] else { continue }
                        let name = optString(asset, "name", "")
                        if name.lowercased().hasSuffix(".apk") {
                            let url = optString(asset, "browser_download_url", "")
                            if !url.trimmingCharacters(in: .whitespaces).isEmpty { return url }
                        }
                    }
                }
                return nil
            }()
            return dynamicUrl
                ?? "\(CODEBERG_REPO_URL)/releases/download/\(uriEncode(rel.tagName))/\(APK_ASSET_NAME)"
        case .nightly:
            return cachedNightlyInfo?.apkUrl
                ?? "https://pub-2218e6bbd5b948e1b5d882cf4d92086d.r2.dev/app-universal-release.apk"
        }
    }

    // MARK: All releases + cache (Updater.kt:597-704)

    /// Updater.kt:597-704 `getAllReleases(perPage, forceRefresh)`.
    /// Cache policy exact: serve cache inside 6h, conditional request
    /// with If-None-Match, 304 refreshes lastCheckedAt/etag only,
    /// 2xx rewrites json+fingerprint only when payload or top release
    /// changed, 403/429 and other errors fall back to cache unless
    /// forceRefresh. DataStore.edit -> UserDefaults writes.
    static func getAllReleases(perPage: Int = 30,
                               forceRefresh: Bool = false) async -> Result<[OTUtilsReleaseInfo], Error> {
        do {
            if await getCurrentUpdateChannel() == .nightly {
                return .success([])
            }
            let defaults = UserDefaults.standard
            let now = nowMs()
            let cachedJson = defaults.string(forKey: OTPreferenceKeys.GitHubReleasesJsonKey.name)
            let cachedEtag = defaults.string(forKey: OTPreferenceKeys.GitHubReleasesEtagKey.name)
            let lastCheckedAt = OTPreferenceKeys.GitHubReleasesLastCheckedAtKey.get(0)
            let cachedFingerprint = defaults.string(
                forKey: OTPreferenceKeys.GitHubReleasesFingerprintKey.name)

            let cachedReleases: [OTUtilsReleaseInfo]? = {
                guard let cachedJson,
                      !cachedJson.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
                return try? parseReleasesJson(cachedJson)
            }()

            let shouldCheckNetwork = forceRefresh
                || (cachedJson?.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
                || (now - lastCheckedAt) >= ReleaseCacheCheckIntervalMs

            if !shouldCheckNetwork {
                lastCheckTime = now
                return .success(cachedReleases ?? [])
            }

            let networkResult = try? await fetchReleasesNetwork(
                perPage: perPage, cachedEtag: forceRefresh ? nil : cachedEtag)

            guard let networkResult else {
                if let fallback = cachedReleases, !forceRefresh {
                    lastCheckTime = now
                    return .success(fallback)
                }
                throw OTUtilsUpdaterError(message: "Failed to connect to Codeberg")
            }

            if networkResult.status == 304 { // HttpStatusCode.NotModified
                OTPreferenceKeys.GitHubReleasesLastCheckedAtKey.set(now)
                if let etag = networkResult.etag {
                    OTPreferenceKeys.GitHubReleasesEtagKey.set(etag)
                }
                if let fallback = cachedReleases {
                    lastCheckTime = now
                    return .success(fallback)
                }
                throw OTUtilsUpdaterError(message: "Release cache is empty")
            } else if (200...299).contains(networkResult.status),
                      let networkBody = networkResult.body,
                      !networkBody.trimmingCharacters(in: .whitespaces).isEmpty {
                let releases = try parseReleasesJson(networkBody)
                let newFingerprint = getTopReleaseFingerprint(releases)
                let hasPayloadChanged = cachedJson != networkBody
                let hasTopReleaseChanged = cachedFingerprint != newFingerprint
                OTPreferenceKeys.GitHubReleasesLastCheckedAtKey.set(now)
                if let etag = networkResult.etag {
                    OTPreferenceKeys.GitHubReleasesEtagKey.set(etag)
                }
                if hasPayloadChanged || hasTopReleaseChanged
                    || (cachedJson?.trimmingCharacters(in: .whitespaces).isEmpty ?? true) {
                    OTPreferenceKeys.GitHubReleasesJsonKey.set(networkBody)
                    OTPreferenceKeys.GitHubReleasesFingerprintKey.set(newFingerprint)
                }
                lastCheckTime = now
                return .success(releases)
            } else if networkResult.status == 403 || networkResult.status == 429 {
                // HttpStatusCode.Forbidden || 429
                if forceRefresh {
                    throw OTUtilsUpdaterError(
                        message: "Codeberg API request limit exceeded. Please try again later.")
                }
                guard let cachedReleases else {
                    throw OTUtilsUpdaterError(
                        message: "Codeberg API request limit exceeded")
                }
                return .success(cachedReleases)
            } else {
                if forceRefresh {
                    throw OTUtilsUpdaterError(
                        message: "Failed to fetch releases: HTTP \(networkResult.status)")
                }
                if let fallback = cachedReleases {
                    lastCheckTime = now
                    return .success(fallback)
                } else {
                    throw OTUtilsUpdaterError(
                        message: "Failed to fetch releases: HTTP \(networkResult.status)")
                }
            }
        } catch { return .failure(error) }
    }
}

// MARK: - utils/YTPlayerUtils.kt (821 lines)
// OpenTune Project Original (2026), Arturo254, GPL-3.0.
// Stream resolution ported exactly: quality attempts (HIGHEST->[HIGHEST,
// HIGH], AUTO->[AUTO, HIGH]), preferred-client attempts [preferred,
// ANDROID_VR, IOS, ANDROID_MUSIC, TVHTML5], MAIN_CLIENT=WEB_REMIX for
// metadata, STREAM_FALLBACK_CLIENTS order preserved (non-web clients
// first, web clients last), 10-minute 403 client backoff, stream-URL
// cache keyed "videoId:itag", preview/ciphered-web candidate skips,
// Range bytes=0-0 validation probe, bot/login-recovery classification,
// resolveVideoStream parallel search + VISIONOS fallback.
// Dependencies mapped to existing iOS ports: YouTube -> OTYouTube,
// YouTubeClient -> OTYouTubeClient, PlayerResponse -> OTPlayerResponse,
// NewPipeUtils -> OTNewPipeUtils, AudioQuality -> OTAudioQuality,
// PlayerStreamClient -> OTPlayerStreamClient, ConnectivityManager metered
// -> caller Bool / NetworkMeteredKey pref, Timber -> print, OkHttp ->
// URLSession, ConcurrentHashMap -> lock-guarded dictionaries,
// StreamClientUtils helpers inlined below (that file is another part).
//
// iOS / AVPlayer RULE (the one deliberate deviation, captioned at the
// site): Android ranking prefers opus (codecRank opus=3 > mp4a=2) and
// ExoPlayer plays audio/webm; AVPlayer cannot play opus/webm at all.
// selectAudioFormatCandidates therefore keeps the exact Android ranking
// (selectAudioFormatCandidatesAndroidRanked) and then filters to
// AVPlayer-playable audio/mp4 (mp4a) for the playable pick. Same filter
// for the separate audio track in resolveVideoStream.

/// YTPlayerUtils.kt:44-821 `object YTPlayerUtils`.
enum OTYTPlayerUtils {
    private static let logTag = "YTPlayerUtils"
    private static let FAILED_CLIENT_BACKOFF_MS: Int64 = 10 * 60 * 1000

    private static func log(_ level: String, _ message: String) {
        print("[\(logTag)] \(level): \(message)") // Timber.tag(logTag)
    }

    /// YTPlayerUtils.kt:48-52 LoginRequiredForPlaybackException.
    struct LoginRequiredForPlaybackException: LocalizedError {
        var videoId: String
        var targetUrl: String
        var reason: String?
        var errorDescription: String? { reason }
    }

    /// YTPlayerUtils.kt:54-58 PlaybackGateFailure.
    private struct PlaybackGateFailure {
        var clientName: String
        var status: String
        var reason: String?
    }

    /// Media3 PlaybackException equivalent (message + ERROR_CODE_REMOTE_ERROR).
    struct PlaybackException: LocalizedError {
        static let ERROR_CODE_REMOTE_ERROR = 2001 // Media3 value
        var message: String?
        var errorCode: Int = PlaybackException.ERROR_CODE_REMOTE_ERROR
        var cause: Error?
        var errorDescription: String? { message }
    }

    /// Generic Kotlin Exception(message) / IllegalStateException(message).
    struct StreamException: LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    // YTPlayerUtils.kt:60-73 streamClientPair / currentStreamClient():
    // OkHttpClient rebuilt when YouTube.streamProxy changes. URLSession
    // proxy config is per-configuration; rebuild the session the same way.
    private static let stateLock = NSLock()
    private static var streamClientPair: (proxy: OTProxyConfig?, session: URLSession)?

    private static func currentStreamClient() -> URLSession {
        let current = OTYouTube.streamProxy
        stateLock.lock()
        defer { stateLock.unlock() }
        if let pair = streamClientPair, pair.proxy == current {
            return pair.session
        }
        let configuration = URLSessionConfiguration.default
        if let current {
            // OTProxyConfig -> connectionProxyDictionary (host/port/type).
            configuration.connectionProxyDictionary = [
                "HTTPEnable": 1,
                "HTTPProxy": current.host,
                "HTTPPort": current.port,
                "HTTPSEnable": 1,
                "HTTPSProxy": current.host,
                "HTTPSPort": current.port,
            ]
        }
        let session = URLSession(configuration: configuration)
        streamClientPair = (current, session)
        return session
    }

    /// YTPlayerUtils.kt:74-83 MAIN_CLIENT (see Android doc comment:
    /// WEB_REMIX for correct metadata/loudnessDb + premium formats).
    private static let MAIN_CLIENT = OTYouTubeClient.WEB_REMIX

    /// YTPlayerUtils.kt:84-104 STREAM_FALLBACK_CLIENTS, order preserved.
    private static let STREAM_FALLBACK_CLIENTS: [OTYouTubeClient] = [
        .IOS,
        .MOBILE,
        .ANDROID_MUSIC,
        .IOS_MUSIC,
        .ANDROID_VR_NO_AUTH,
        .ANDROID_VR_1_61_48,
        .ANDROID_VR_1_43_32,
        .ANDROID_CREATOR,
        .ANDROID_TESTSUITE,
        .ANDROID_UNPLUGGED,
        .IPADOS,
        .VISIONOS,
        .TVHTML5,
        .TVHTML5_SIMPLY_EMBEDDED_PLAYER,
        .WEB,
        .WEB_CREATOR,
        .WEB_REMIX,
    ]

    /// YTPlayerUtils.kt:105-108 CachedStreamUrl.
    private struct CachedStreamUrl {
        var url: String
        var expiresAtMs: Int64
    }

    // YTPlayerUtils.kt:110-111 ConcurrentHashMaps.
    private static var streamUrlCache: [String: CachedStreamUrl] = [:]
    private static var failedStreamClientsUntil: [String: Int64] = [:]

    private static func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    /// YTPlayerUtils.kt:113-116 `invalidateCachedStreamUrls`.
    static func invalidateCachedStreamUrls(videoId: String) {
        let prefix = "\(videoId):"
        stateLock.lock()
        streamUrlCache = streamUrlCache.filter { !$0.key.hasPrefix(prefix) }
        stateLock.unlock()
    }

    /// YTPlayerUtils.kt:118-124 `markStreamClientFailed` (403 only).
    static func markStreamClientFailed(videoId: String, clientKey: String?,
                                       httpStatusCode: Int?) {
        if httpStatusCode != 403 { return }
        let normalizedClientKey = normalizeStreamClientKey(clientKey)
        if normalizedClientKey.isEmpty { return }
        stateLock.lock()
        failedStreamClientsUntil[buildFailedClientKey(videoId: videoId,
                                                      clientKey: normalizedClientKey)]
            = nowMs() + FAILED_CLIENT_BACKOFF_MS
        stateLock.unlock()
    }

    /// YTPlayerUtils.kt:126-128 `markPreferredClientFailed`.
    static func markPreferredClientFailed(videoId: String,
                                          client: OTPlayerStreamClient,
                                          httpStatusCode: Int?) {
        markStreamClientFailed(videoId: videoId, clientKey: client.rawValue,
                               httpStatusCode: httpStatusCode)
    }

    /// YTPlayerUtils.kt:130-140 `isStreamClientTemporarilyBlocked`.
    private static func isStreamClientTemporarilyBlocked(videoId: String,
                                                         clientKey: String?) -> Bool {
        let normalizedClientKey = normalizeStreamClientKey(clientKey)
        if normalizedClientKey.isEmpty { return false }
        let key = buildFailedClientKey(videoId: videoId, clientKey: normalizedClientKey)
        stateLock.lock()
        defer { stateLock.unlock() }
        guard let until = failedStreamClientsUntil[key] else { return false }
        if until <= nowMs() {
            failedStreamClientsUntil.removeValue(forKey: key)
            return false
        }
        return true
    }

    /// YTPlayerUtils.kt:142-146 InvalidPlaybackLoginContextException.
    struct InvalidPlaybackLoginContextException: LocalizedError {
        var videoId: String
        var targetUrl: String
        var cause: Error
        var errorDescription: String? { "Invalid YouTube Music playback login context" }
    }

    /// YTPlayerUtils.kt:148-150 `normalizeStreamClientKey`.
    private static func normalizeStreamClientKey(_ clientKey: String?) -> String {
        guard let trimmed = clientKey?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return "" }
        return trimmed.uppercased()
    }

    /// YTPlayerUtils.kt:152-154 `buildFailedClientKey`.
    private static func buildFailedClientKey(videoId: String, clientKey: String) -> String {
        "\(videoId):\(normalizeStreamClientKey(clientKey))"
    }

    /// YTPlayerUtils.kt:156-163 `data class PlaybackData`.
    struct PlaybackData {
        var audioConfig: OTPlayerResponse.PlayerConfig.AudioConfig?
        var videoDetails: OTPlayerResponse.VideoDetails?
        var playbackTracking: OTPlayerResponse.PlaybackTracking?
        var format: OTPlayerResponse.StreamingData.Format
        var streamUrl: String
        var streamExpiresInSeconds: Int
    }

    /// YTPlayerUtils.kt:164-216 `playerResponseForPlayback`.
    /// Custom player response intended to use for playback. Metadata like
    /// audioConfig and videoDetails are from MAIN_CLIENT; format & stream
    /// can be from MAIN_CLIENT or STREAM_FALLBACK_CLIENTS.
    /// ConnectivityManager param -> networkMetered override; when nil the
    /// NetworkMeteredKey pref stands in for isActiveNetworkMetered.
    static func playerResponseForPlayback(
        videoId: String,
        playlistId: String? = nil,
        audioQuality: OTAudioQuality,
        preferredStreamClient: OTPlayerStreamClient = .androidVr,
        networkMetered: Bool? = nil,
        avoidCodecs: Set<String> = []
    ) async -> Result<PlaybackData, Error> {
        let attempts: [OTAudioQuality] = {
            let list: [OTAudioQuality]
            switch audioQuality {
            case .highest: list = [.highest, .high]
            case .auto: list = [.auto, .high]
            default: list = [audioQuality]
            }
            var seen: [OTAudioQuality] = []
            for item in list where !seen.contains(item) { seen.append(item) }
            return seen // .distinct()
        }()

        let clientAttempts: [OTPlayerStreamClient] = {
            let list: [OTPlayerStreamClient] = [
                preferredStreamClient, .androidVr, .ios, .androidMusic, .tvhtml5,
            ]
            var seen: [OTPlayerStreamClient] = []
            for item in list where !seen.contains(item) { seen.append(item) }
            return seen // .distinct()
        }()

        var lastError: Error?
        for clientAttempt in clientAttempts {
            let useAvoidCodecs = clientAttempt == preferredStreamClient ? avoidCodecs : []
            for attempt in attempts {
                do {
                    return .success(try await playerResponseForPlaybackOnce(
                        videoId: videoId,
                        playlistId: playlistId,
                        audioQuality: attempt,
                        preferredStreamClient: clientAttempt,
                        networkMetered: networkMetered,
                        avoidCodecs: useAvoidCodecs))
                } catch {
                    lastError = error
                    // Only keep trying alternate clients for
                    // reload/source/remote/format errors.
                    let msg = (error as? LocalizedError)?.errorDescription
                        ?? String(describing: error)
                    if error is LoginRequiredForPlaybackException
                        && clientAttempt == clientAttempts.last {
                        return .failure(error)
                    }
                    if msg.range(of: "reloaded", options: .caseInsensitive) == nil
                        && msg.range(of: "bot", options: .caseInsensitive) == nil
                        && msg.range(of: "Bad stream", options: .caseInsensitive) == nil
                        && msg.range(of: "Could not find", options: .caseInsensitive) == nil
                        && !(error is PlaybackException) {
                        // Continue anyway for transient client failures
                        // (Android's branch is intentionally empty too.)
                    }
                }
            }
        }
        return .failure(lastError ?? StreamException(message: "Failed to resolve stream"))
    }

    /// YTPlayerUtils.kt:218-474 `playerResponseForPlaybackOnce`.
    private static func playerResponseForPlaybackOnce(
        videoId: String,
        playlistId: String?,
        audioQuality: OTAudioQuality,
        preferredStreamClient: OTPlayerStreamClient,
        networkMetered: Bool?,
        avoidCodecs: Set<String>
    ) async throws -> PlaybackData {
        log("i", "Fetching player response for videoId: \(videoId), playlistId: \(playlistId ?? "null")")
        let signatureTimestamp = getSignatureTimestampOrNull(videoId: videoId)
        log("v", "Signature timestamp: \(signatureTimestamp.map(String.init) ?? "null")")

        let isLoggedIn = OTYouTube.cookie != nil
        // Android logs sessionId (dataSyncId/visitorData) verbatim; iOS
        // redacts the value, keeping only the logged-in status.
        log("v", "Session authentication status: \(isLoggedIn ? "Logged in" : "Not logged in")")

        var format: OTPlayerResponse.StreamingData.Format?
        var streamUrl: String?
        var streamExpiresInSeconds: Int?
        var streamPlayerResponse: OTPlayerResponse?

        // Non-web fallback clients first, web clients last (.distinct()).
        let orderedFallbackClients: [OTYouTubeClient] = {
            let combined = STREAM_FALLBACK_CLIENTS.filter { !isWebClient($0.clientName) }
                + STREAM_FALLBACK_CLIENTS.filter { isWebClient($0.clientName) }
            var seen: [OTYouTubeClient] = []
            for client in combined where !seen.contains(client) { seen.append(client) }
            return seen
        }()

        let preferredYouTubeClient: OTYouTubeClient
        switch preferredStreamClient {
        case .androidVr: preferredYouTubeClient = .ANDROID_VR_NO_AUTH
        case .webRemix: preferredYouTubeClient = .WEB_REMIX
        case .ios: preferredYouTubeClient = .IOS
        case .tvhtml5: preferredYouTubeClient = .TVHTML5
        case .androidMusic: preferredYouTubeClient = .ANDROID_MUSIC
        }

        let metadataClient = preferredStreamClient == .androidVr
            ? preferredYouTubeClient : MAIN_CLIENT

        log("i", "Fetching metadata response using client: \(metadataClient.clientName)")
        var metadataPlayerResponse: OTPlayerResponse?
        metadataPlayerResponse = try? await OTYouTube.player(
            videoId: videoId, playlistId: playlistId, client: metadataClient,
            signatureTimestamp: signatureTimestamp).get()
        if metadataPlayerResponse == nil {
            metadataPlayerResponse = try? await OTYouTube.player(
                videoId: videoId, playlistId: playlistId, client: .ANDROID_VR_NO_AUTH,
                signatureTimestamp: signatureTimestamp).get()
        }
        if metadataPlayerResponse == nil {
            metadataPlayerResponse = try? await OTYouTube.player(
                videoId: videoId, playlistId: playlistId, client: .IOS,
                signatureTimestamp: signatureTimestamp).get()
        }
        let audioConfig = metadataPlayerResponse?.playerConfig?.audioConfig
        let videoDetails = metadataPlayerResponse?.videoDetails
        let playbackTracking = metadataPlayerResponse?.playbackTracking
        let expectedDurationMs: Int64? = videoDetails
            .flatMap { Int64($0.lengthSeconds) }
            .flatMap { $0 > 0 ? $0 * 1000 : nil }

        let streamClients: [OTYouTubeClient] = {
            var list: [OTYouTubeClient] = [preferredYouTubeClient]
            list += orderedFallbackClients
            if preferredYouTubeClient != MAIN_CLIENT { list.append(MAIN_CLIENT) }
            var distinct: [OTYouTubeClient] = []
            for client in list where !distinct.contains(client) { distinct.append(client) }
            return distinct.filter { client in
                let blocked = isStreamClientTemporarilyBlocked(
                    videoId: videoId, clientKey: client.clientName)
                if blocked {
                    log("w", "Temporarily blocked stream client for \(videoId): \(client.clientName)")
                }
                return !blocked
            }
        }()

        var botDetectedClients: Set<String> = []
        var gateFailure: PlaybackGateFailure?

        for (index, client) in streamClients.enumerated() {
            format = nil
            streamUrl = nil
            streamExpiresInSeconds = nil
            streamPlayerResponse = nil

            log("v", "Trying \(client == MAIN_CLIENT ? "MAIN_CLIENT" : "fallback client") "
                + "\(index + 1)/\(streamClients.count): \(client.clientName)")

            if client != MAIN_CLIENT && client.loginRequired && !isLoggedIn {
                log("w", "Skipping client \(client.clientName) - requires login but user is not logged in")
                continue
            }

            if client == metadataClient, let metadataPlayerResponse {
                streamPlayerResponse = metadataPlayerResponse
            } else {
                log("i", "Fetching player response for fallback client: \(client.clientName)")
                streamPlayerResponse = try? await OTYouTube.player(
                    videoId: videoId, playlistId: playlistId, client: client,
                    signatureTimestamp: signatureTimestamp).get()
            }

            guard let currentResponse = streamPlayerResponse else { continue }

            if currentResponse.playabilityStatus.status != "OK" {
                let reason = currentResponse.playabilityStatus.reason ?? ""
                let loginRecovery = isLoginRecoveryError(reason)
                let botDetection = isBotDetectionError(reason)
                log("w", "Player response status not OK: "
                    + "\(currentResponse.playabilityStatus.status), reason: \(reason), "
                    + "loginRecovery: \(loginRecovery), botDetection: \(botDetection)")
                if loginRecovery {
                    gateFailure = PlaybackGateFailure(
                        clientName: client.clientName,
                        status: currentResponse.playabilityStatus.status,
                        reason: currentResponse.playabilityStatus.reason)
                } else if botDetection {
                    botDetectedClients.insert(client.clientName)
                }
                streamPlayerResponse = nil
                continue
            }

            let isMetered = networkMetered
                ?? OTPreferenceKeys.NetworkMeteredKey.get(false)
            let candidates = selectAudioFormatCandidates(
                currentResponse, audioQuality: audioQuality,
                networkMetered: isMetered, avoidCodecs: avoidCodecs)

            if candidates.isEmpty { continue }

            var selectedFormat: OTPlayerResponse.StreamingData.Format?
            var selectedUrl: String?

            for candidate in candidates.prefix(6) {
                if isLoggedIn, let expectedDurationMs,
                   isLikelyPreview(candidate, expectedDurationMs: expectedDurationMs) {
                    continue
                }
                if shouldSkipCipheredWebCandidate(client: client, format: candidate) {
                    continue
                }
                let cacheKey = buildCacheKey(videoId: videoId, itag: candidate.itag)
                stateLock.lock()
                let cached = streamUrlCache[cacheKey]
                stateLock.unlock()
                let candidateUrl: String?
                if let cached, cached.expiresAtMs > nowMs() {
                    candidateUrl = cached.url
                } else {
                    candidateUrl = findUrlOrNull(candidate, videoId: videoId, client: client)
                }
                guard let candidateUrl else { continue }
                selectedFormat = candidate
                selectedUrl = candidateUrl
                break
            }

            guard let selectedFormat, let selectedUrl else { continue }

            format = selectedFormat
            streamUrl = selectedUrl
            streamExpiresInSeconds = currentResponse.streamingData?.expiresInSeconds

            if streamExpiresInSeconds == nil { continue }

            log("i", "Format found: \(selectedFormat.mimeType), bitrate: \(selectedFormat.bitrate)")
            log("v", "Stream expires in: \(streamExpiresInSeconds!) seconds")

            let valid = await validateStatus(url: selectedUrl, userAgent: client.userAgent)
            if valid {
                log("i", "Stream validated successfully with client: \(client.clientName)")
                break
            }

            log("w", "Stream validation failed with client: \(client.clientName), trying next fallback")
            format = nil
            streamUrl = nil
            streamExpiresInSeconds = nil
            streamPlayerResponse = nil
        }

        guard let finalResponse = streamPlayerResponse else {
            if let failure = gateFailure {
                log("w", "Playback requires login recovery for \(videoId) via "
                    + "\(failure.clientName) (\(failure.status)): \(failure.reason ?? "")")
                throw LoginRequiredForPlaybackException(
                    videoId: videoId,
                    targetUrl: "https://music.youtube.com/watch?v=\(videoId)",
                    reason: failure.reason)
            }
            if !botDetectedClients.isEmpty {
                log("e", "Bot detection triggered on clients: \(botDetectedClients) - all clients failed")
                throw PlaybackException(
                    message: "Sign in to confirm you're not a bot",
                    errorCode: PlaybackException.ERROR_CODE_REMOTE_ERROR, cause: nil)
            }
            log("e", "Bad stream player response - all clients failed")
            throw StreamException(message: "Bad stream player response")
        }

        if finalResponse.playabilityStatus.status != "OK" {
            let errorReason = finalResponse.playabilityStatus.reason
            if isLoginRecoveryError(errorReason ?? "") {
                log("w", "Playback requires login recovery for \(videoId): \(errorReason ?? "")")
                throw LoginRequiredForPlaybackException(
                    videoId: videoId,
                    targetUrl: "https://music.youtube.com/watch?v=\(videoId)",
                    reason: errorReason)
            }
            log("e", "Playability status not OK: \(errorReason ?? "")")
            throw PlaybackException(
                message: errorReason,
                errorCode: PlaybackException.ERROR_CODE_REMOTE_ERROR, cause: nil)
        }

        guard let expires = streamExpiresInSeconds else {
            log("e", "Missing stream expire time")
            throw StreamException(message: "Missing stream expire time")
        }

        guard let finalFormat = format else {
            let available = finalResponse.streamingData?.adaptiveFormats
                .filter { $0.isAudio }
                .map { "\($0.mimeType) @ \($0.bitrate)bps (itag: \($0.itag))" }
            log("e", "Could not find suitable format for quality: \(audioQuality.rawValue). "
                + "Available formats from last client: \(String(describing: available))")
            throw StreamException(
                message: "Could not find format for quality: \(audioQuality.rawValue)")
        }

        guard let finalUrl = streamUrl else {
            log("e", "Could not find stream url for format: \(finalFormat.mimeType), itag: \(finalFormat.itag)")
            throw StreamException(message: "Could not find stream url")
        }

        log("i", "Successfully obtained playback data with format: \(finalFormat.mimeType), bitrate: \(finalFormat.bitrate)")

        stateLock.lock()
        streamUrlCache[buildCacheKey(videoId: videoId, itag: finalFormat.itag)] =
            CachedStreamUrl(url: finalUrl, expiresAtMs: nowMs() + Int64(expires) * 1000)
        stateLock.unlock()

        return PlaybackData(
            audioConfig: audioConfig,
            videoDetails: videoDetails,
            playbackTracking: playbackTracking,
            format: finalFormat,
            streamUrl: finalUrl,
            streamExpiresInSeconds: expires)
    }

    /// YTPlayerUtils.kt:475-489 `playerResponseForMetadata`.
    /// Simple player response intended to use for metadata only.
    /// Stream URLs of this response might not work so don't use them.
    static func playerResponseForMetadata(
        videoId: String,
        playlistId: String? = nil
    ) async -> Result<OTPlayerResponse, Error> {
        log("i", "Fetching metadata-only player response for videoId: \(videoId) "
            + "using MAIN_CLIENT: \(MAIN_CLIENT.clientName)")
        let result = await OTYouTube.player(
            videoId: videoId, playlistId: playlistId, client: MAIN_CLIENT)
        switch result {
        case .success: log("d", "Successfully fetched metadata")
        case .failure(let error): log("e", "Failed to fetch metadata: \(error)")
        }
        return result
    }

    // MARK: Format selection (YTPlayerUtils.kt:491-600)

    /// YTPlayerUtils.kt:491-505 `findFormat`.
    private static func findFormat(
        _ playerResponse: OTPlayerResponse,
        audioQuality: OTAudioQuality,
        networkMetered: Bool? = nil,
        avoidCodecs: Set<String> = []
    ) -> OTPlayerResponse.StreamingData.Format? {
        let isMetered = networkMetered ?? OTPreferenceKeys.NetworkMeteredKey.get(false)
        return selectAudioFormatCandidates(
            playerResponse, audioQuality: audioQuality,
            networkMetered: isMetered, avoidCodecs: avoidCodecs).first
    }

    /// YTPlayerUtils.kt:507-575 `selectAudioFormatCandidates`, iOS wrapper:
    /// exact Android ranking first, then the AVPlayer filter.
    /// AVPlayer cannot play opus/webm (itag 251 etc. that Android ranks
    /// first via codecRank opus=3), so the playable pick keeps only
    /// audio/mp4 (mp4a) candidates, in Android-ranked order. If a client
    /// returns only opus/webm, this returns [] and the caller falls
    /// through to the next fallback client, exactly like an empty
    /// candidate list on Android.
    private static func selectAudioFormatCandidates(
        _ playerResponse: OTPlayerResponse,
        audioQuality: OTAudioQuality,
        networkMetered: Bool,
        avoidCodecs: Set<String> = []
    ) -> [OTPlayerResponse.StreamingData.Format] {
        let ranked = selectAudioFormatCandidatesAndroidRanked(
            playerResponse, audioQuality: audioQuality,
            networkMetered: networkMetered, avoidCodecs: avoidCodecs)
        let playable = ranked.filter { isAVPlayerPlayableAudio($0) }
        if playable.count != ranked.count {
            log("v", "AVPlayer filter: kept \(playable.count)/\(ranked.count) "
                + "audio/mp4 (mp4a) candidates; opus/webm dropped")
        }
        return playable
    }

    /// AVPlayer-playable audio: audio/mp4 container or mp4a codec.
    static func isAVPlayerPlayableAudio(
        _ format: OTPlayerResponse.StreamingData.Format
    ) -> Bool {
        if format.mimeType.lowercased().hasPrefix("audio/mp4") { return true }
        if let codec = extractCodec(format.mimeType),
           codec.lowercased().contains("mp4a") { return true }
        return false
    }

    /// The unfiltered Android ranking, verbatim (YTPlayerUtils.kt:507-575).
    /// Kept for fidelity/reporting; playback uses the filtered wrapper.
    static func selectAudioFormatCandidatesAndroidRanked(
        _ playerResponse: OTPlayerResponse,
        audioQuality: OTAudioQuality,
        networkMetered: Bool,
        avoidCodecs: Set<String> = []
    ) -> [OTPlayerResponse.StreamingData.Format] {
        log("i", "Finding format with audioQuality: \(audioQuality.rawValue), network metered: \(networkMetered)")

        let audioFormats: [OTPlayerResponse.StreamingData.Format] =
            (playerResponse.streamingData?.adaptiveFormats ?? [])
                .filter { $0.isAudio && $0.bitrate > 0 }
                .filter { $0.url != nil || $0.signatureCipher != nil || $0.cipher != nil }
                .filter { format in
                    let codec = extractCodec(format.mimeType)?.lowercased()
                    return codec == nil || !avoidCodecs.contains(codec!)
                }

        if audioFormats.isEmpty { return [] }

        let effectiveQuality: OTAudioQuality = audioQuality == .auto
            ? (networkMetered ? .high : .highest)
            : audioQuality

        let targetBitrateBps: Int?
        switch effectiveQuality {
        case .low: targetBitrateBps = 70_000
        case .high: targetBitrateBps = 160_000
        case .highest: targetBitrateBps = 320_000
        case .auto: targetBitrateBps = nil
        }

        // preferHigher: direct URL, then bitrate desc, codecRank desc,
        // audioSampleRate desc. Kotlin sortedWith is stable; Swift
        // sorted(by:) is stable too, so ties keep server order.
        func preferHigher(_ a: OTPlayerResponse.StreamingData.Format,
                          _ b: OTPlayerResponse.StreamingData.Format) -> Bool {
            if (a.url != nil) != (b.url != nil) { return a.url != nil }
            if a.bitrate != b.bitrate { return a.bitrate > b.bitrate }
            let rankA = codecRank(extractCodec(a.mimeType))
            let rankB = codecRank(extractCodec(b.mimeType))
            if rankA != rankB { return rankA > rankB }
            return (a.audioSampleRate ?? 0) > (b.audioSampleRate ?? 0)
        }
        // preferLowerAboveTarget: direct URL, bitrate ASC, then as above.
        func preferLowerAboveTarget(_ a: OTPlayerResponse.StreamingData.Format,
                                    _ b: OTPlayerResponse.StreamingData.Format) -> Bool {
            if (a.url != nil) != (b.url != nil) { return a.url != nil }
            if a.bitrate != b.bitrate { return a.bitrate < b.bitrate }
            let rankA = codecRank(extractCodec(a.mimeType))
            let rankB = codecRank(extractCodec(b.mimeType))
            if rankA != rankB { return rankA > rankB }
            return (a.audioSampleRate ?? 0) > (b.audioSampleRate ?? 0)
        }

        let candidates: [OTPlayerResponse.StreamingData.Format]
        if let targetBitrateBps {
            let belowOrEqual = audioFormats.filter { $0.bitrate <= targetBitrateBps }
            if !belowOrEqual.isEmpty {
                candidates = belowOrEqual.sorted(by: preferHigher)
            } else {
                let aboveOrEqual = audioFormats.filter { $0.bitrate >= targetBitrateBps }
                candidates = !aboveOrEqual.isEmpty
                    ? aboveOrEqual.sorted(by: preferLowerAboveTarget)
                    : audioFormats.sorted(by: preferHigher)
            }
        } else {
            candidates = audioFormats.sorted(by: preferHigher)
        }

        let formatDescriptions = candidates.prefix(12).map { format -> String in
            let codec = extractCodec(format.mimeType)
            let direct = format.url != nil ? "direct" : "cipher"
            return "\(format.mimeType) (\(direct), codec=\(codec ?? "unknown")) @ \(format.bitrate)bps"
        }
        log("v", "Available audio formats: \(formatDescriptions)")

        return candidates
    }

    /// YTPlayerUtils.kt:577-580 `extractCodec`.
    private static func extractCodec(_ mimeType: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"codecs="([^"]+)""#),
              let match = regex.firstMatch(
                in: mimeType, range: NSRange(mimeType.startIndex..., in: mimeType)),
              let range = Range(match.range(at: 1), in: mimeType) else { return nil }
        return String(mimeType[range])
            .split(separator: ",").first
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// YTPlayerUtils.kt:582-584 `isCipheredFormat`.
    private static func isCipheredFormat(
        _ format: OTPlayerResponse.StreamingData.Format
    ) -> Bool {
        format.url == nil && (format.signatureCipher != nil || format.cipher != nil)
    }

    /// YTPlayerUtils.kt:586-598 `shouldSkipCipheredWebCandidate`.
    private static func shouldSkipCipheredWebCandidate(
        client: OTYouTubeClient,
        format: OTPlayerResponse.StreamingData.Format
    ) -> Bool {
        if !OTYouTube.webClientPoTokenEnabled { return false }
        if !isWebClient(client.clientName) { return false }
        if !isCipheredFormat(format) { return false }
        log("w", "Skipping ciphered \(client.clientName) stream candidate while "
            + "Web PoToken is enabled; using a direct URL or fallback client instead")
        return true
    }

    /// YTPlayerUtils.kt:600-606 `codecRank` (opus 3 > mp4a 2 > other 1;
    /// Android ranking kept even though iOS then filters opus out).
    private static func codecRank(_ codec: String?) -> Int {
        guard let codec, !codec.trimmingCharacters(in: .whitespaces).isEmpty else { return 0 }
        if codec.range(of: "opus", options: .caseInsensitive) != nil { return 3 }
        if codec.range(of: "mp4a", options: .caseInsensitive) != nil { return 2 }
        return 1
    }

    /// YTPlayerUtils.kt:607-612 `isLikelyPreview`.
    private static func isLikelyPreview(
        _ format: OTPlayerResponse.StreamingData.Format,
        expectedDurationMs: Int64
    ) -> Bool {
        guard let approx = format.approxDurationMs.flatMap({ Int64($0) }) else { return false }
        if expectedDurationMs < 90_000 { return false }
        return approx >= 1 && approx <= min(90_000, (expectedDurationMs * 9) / 10)
    }

    // MARK: StreamClientUtils helpers inlined (StreamClientUtils.kt is a
    // sibling part; only the three functions YTPlayerUtils calls, with
    // the same client-resolution table, so this file is self-contained)

    private static func resolveStreamClient(clientParam: String,
                                            clientVersion: String = "") -> OTYouTubeClient {
        let clientName = clientParam.trimmingCharacters(in: .whitespaces).uppercased()
        switch true {
        case clientName == "WEB_REMIX": return .WEB_REMIX
        case clientName == "WEB": return .WEB
        case clientName == "WEB_CREATOR": return .WEB_CREATOR
        case clientName == "TVHTML5": return .TVHTML5
        case clientName == "TVHTML5_SIMPLY_EMBEDDED_PLAYER" || clientName == "TVHTML5_SIMPLY":
            return .TVHTML5_SIMPLY_EMBEDDED_PLAYER
        case clientName == "IOS_MUSIC": return .IOS_MUSIC
        case clientName.hasPrefix("IOS"):
            return clientVersion == OTYouTubeClient.IPADOS.clientVersion ? .IPADOS : .IOS
        case clientName == "ANDROID_MUSIC": return .ANDROID_MUSIC
        case clientName == "ANDROID_TESTSUITE": return .ANDROID_TESTSUITE
        case clientName == "ANDROID_UNPLUGGED": return .ANDROID_UNPLUGGED
        case clientName.hasPrefix("ANDROID_CREATOR"): return .ANDROID_CREATOR
        case clientName.hasPrefix("ANDROID_VR"):
            switch clientVersion {
            case OTYouTubeClient.ANDROID_VR_1_61_48.clientVersion: return .ANDROID_VR_1_61_48
            case OTYouTubeClient.ANDROID_VR_1_43_32.clientVersion: return .ANDROID_VR_1_43_32
            default: return .ANDROID_VR_NO_AUTH
            }
        case clientName.hasPrefix("ANDROID"): return .MOBILE
        case clientName.hasPrefix("VISIONOS"): return .VISIONOS
        default: return .ANDROID_VR_NO_AUTH
        }
    }

    /// StreamClientUtils.isWebClient: TV or web-music client family.
    private static func isWebClient(_ clientParam: String) -> Bool {
        let name = resolveStreamClient(clientParam: clientParam).clientName.uppercased()
        return name == "TVHTML5"
            || name == "TVHTML5_SIMPLY_EMBEDDED_PLAYER"
            || name == "TVHTML5_SIMPLY"
            || name == "WEB" || name == "WEB_REMIX" || name == "WEB_CREATOR"
            || name == "MWEB" || name == "WEB_EMBEDDED_PLAYER"
    }

    /// StreamClientUtils.resolveUserAgent / resolveOriginReferer.
    private static func resolveUserAgent(clientParam: String) -> String {
        resolveStreamClient(clientParam: clientParam).userAgent
    }

    private static func resolveOriginReferer(
        clientParam: String
    ) -> (origin: String?, referer: String?) {
        let client = resolveStreamClient(clientParam: clientParam)
        let name = client.clientName.uppercased()
        if name == "TVHTML5" || name == "TVHTML5_SIMPLY_EMBEDDED_PLAYER"
            || name == "TVHTML5_SIMPLY" {
            return (OTYouTubeClient.ORIGIN_YOUTUBE, OTYouTubeClient.REFERER_YOUTUBE_TV)
        }
        if name == "WEB" || name == "WEB_REMIX" || name == "WEB_CREATOR"
            || name == "MWEB" || name == "WEB_EMBEDDED_PLAYER" {
            return (OTYouTubeClient.ORIGIN_YOUTUBE_MUSIC,
                    OTYouTubeClient.REFERER_YOUTUBE_MUSIC)
        }
        return (nil, nil)
    }

    /// StreamClientUtils.patchClientVersion.
    private static func patchClientVersion(url: String, clientVersion: String) -> String {
        if !url.contains("cver=") { return url }
        guard let regex = try? NSRegularExpression(pattern: "cver=[^&]+") else { return url }
        return regex.stringByReplacingMatches(
            in: url, range: NSRange(url.startIndex..., in: url),
            withTemplate: "cver=\(clientVersion)")
    }

    /// YTPlayerUtils.kt:613-646 `validateStatus`.
    /// Checks if the stream url returns a successful status. If this
    /// returns true the url is likely to work; if false it might cause
    /// an error during playback. (Kotlin blocks on OkHttp; Swift async,
    /// reading only the first byte of the Range probe then cancelling.)
    private static func validateStatus(url: String, userAgent: String) async -> Bool {
        log("v", "Validating stream URL status")
        do {
            guard let parsed = URL(string: url) else { return false }
            let clientParam = URLComponents(url: parsed, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "c" }?.value?
                .trimmingCharacters(in: .whitespaces) ?? ""

            let resolved = resolveUserAgent(clientParam: clientParam)
            let resolvedUserAgent = resolved.isEmpty ? userAgent : resolved
            let originReferer = resolveOriginReferer(clientParam: clientParam)

            let probeRanges = ["bytes=0-0"]
            for range in probeRanges {
                var request = URLRequest(url: parsed)
                request.httpMethod = "GET"
                request.setValue(resolvedUserAgent, forHTTPHeaderField: "User-Agent")
                request.setValue(range, forHTTPHeaderField: "Range")
                if let origin = originReferer.origin {
                    request.setValue(origin, forHTTPHeaderField: "Origin")
                }
                if let referer = originReferer.referer {
                    request.setValue(referer, forHTTPHeaderField: "Referer")
                }
                let (bytes, response) = try await currentStreamClient().bytes(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? -1
                // Drain one byte so the probe actually reaches the CDN,
                // then abandon the stream (Android closes the response).
                for try await _ in bytes { break }
                if code == 403 { return false }
                if !(200...399).contains(code) && code != 416 { return false }
            }
            return true
        } catch {
            log("w", "Stream URL validation failed with exception: \(error)")
        }
        return false
    }

    /// YTPlayerUtils.kt:647-659 `getSignatureTimestampOrNull`.
    /// Wrapper around NewPipeUtils.getSignatureTimestamp which reports
    /// exceptions. (iOS OTNewPipeUtils returns the Android stub 0.)
    private static func getSignatureTimestampOrNull(videoId: String) -> Int? {
        log("i", "Getting signature timestamp for videoId: \(videoId)")
        switch OTNewPipeUtils.getSignatureTimestamp(videoId: videoId) {
        case .success(let value):
            log("i", "Signature timestamp obtained: \(value)")
            return value
        case .failure(let error):
            log("e", "Failed to get signature timestamp: \(error)")
            OTUtils.reportException(error)
            return nil
        }
    }

    /// YTPlayerUtils.kt:660-680 `findUrlOrNull`.
    /// Wrapper around NewPipeUtils.getStreamUrl which reports exceptions.
    /// Also patches cver to match the client version.
    /// iOS OTNewPipeUtils takes the format as a JSON dictionary and an
    /// appendGvsPoToken closure (YouTube.appendGvsPoToken).
    private static func findUrlOrNull(
        _ format: OTPlayerResponse.StreamingData.Format,
        videoId: String,
        client: OTYouTubeClient? = nil
    ) -> String? {
        log("i", "Finding stream URL for format: \(format.mimeType), videoId: \(videoId)")
        var formatJson: JSON = [:]
        if let url = format.url { formatJson["url"] = url }
        if let cipher = format.signatureCipher { formatJson["signatureCipher"] = cipher }
        if let cipher = format.cipher { formatJson["cipher"] = cipher }
        var url: String
        switch OTNewPipeUtils.getStreamUrl(
            format: formatJson, videoId: videoId,
            appendGvsPoToken: { OTYouTube.appendGvsPoToken(url: $0, client: client) }) {
        case .success(let value):
            log("i", "Stream URL obtained successfully")
            url = value
        case .failure(let error):
            log("e", "Failed to get stream URL: \(error)")
            OTUtils.reportException(error)
            return nil
        }
        // Patch cver in the URL to match the client we actually used
        if let client {
            url = patchClientVersion(url: url, clientVersion: client.clientVersion)
        }
        return url
    }

    /// YTPlayerUtils.kt:682-684 `buildCacheKey`.
    private static func buildCacheKey(videoId: String, itag: Int) -> String {
        "\(videoId):\(itag)"
    }

    /// YTPlayerUtils.kt:686-694 `isBotDetectionError`
    /// (Kotlin && binds tighter than ||; preserved).
    private static func isBotDetectionError(_ reason: String) -> Bool {
        let lower = reason.lowercased()
        return lower.contains("bot")
            || lower.contains("unusual traffic")
            || lower.contains("automated")
            || (lower.contains("confirm") && lower.contains("not a"))
            || lower.contains("not a robot")
            || (lower.contains("verify") && lower.contains("human"))
    }

    /// YTPlayerUtils.kt:696-705 `isLoginRecoveryError`.
    private static func isLoginRecoveryError(_ reason: String) -> Bool {
        let lower = reason.lowercased()
        return lower.contains("confirm your age")
            || lower.contains("age-restricted")
            || lower.contains("age restricted")
            || lower.contains("inappropriate for some users")
            || lower.contains("mature audiences")
            || (lower.contains("adult") && lower.contains("sign in"))
            || (lower.contains("allow") && lower.contains("youtube music"))
    }

    // MARK: Video stream (YTPlayerUtils.kt:707-821)

    /// YTPlayerUtils.kt:707-711 `data class ResolvedVideoStream`.
    struct ResolvedVideoStream: Equatable, Hashable {
        var videoId: String
        var videoUrl: String
        var audioUrl: String? = nil
    }

    /// YTPlayerUtils.kt:713-716 CachedVideoStreamEntry.
    private struct CachedVideoStreamEntry {
        var stream: ResolvedVideoStream
        var expireAtMs: Int64
    }

    private static var videoStreamCache: [String: CachedVideoStreamEntry] = [:]

    /// YTPlayerUtils.kt:720-804 `resolveVideoStream`.
    /// coroutineScope + two async{} -> async let (official-video search
    /// and direct VISIONOS fallback fetch in parallel, same as Android).
    /// iOS captions: the separate audioUrl track cannot be muxed by
    /// AVPlayer with videoUrl (Android ExoPlayer merging source can);
    /// callers should prefer the muxed result or play videoUrl only.
    /// Audio pick keeps Android's max-bitrate rule but restricted to
    /// audio/mp4 when present (AVPlayer cannot play opus/webm).
    static func resolveVideoStream(
        title: String,
        artist: String,
        fallbackVideoId: String
    ) async -> ResolvedVideoStream? {
        let cacheKey = "\(fallbackVideoId.trimmingCharacters(in: .whitespaces))"
            + "|\(title.trimmingCharacters(in: .whitespaces).lowercased())"
            + "|\(artist.trimmingCharacters(in: .whitespaces).lowercased())"
        let now = nowMs()
        stateLock.lock()
        let hit = videoStreamCache[cacheKey]
        stateLock.unlock()
        if let hit, hit.expireAtMs > now { return hit.stream }

        // Run official video search and direct fallback VISIONOS fetch
        // in parallel (matches Desktop main.js speed!)
        func searchOfficialVideoIds() async -> [String] {
            var ids: [String] = []
            if !title.trimmingCharacters(in: .whitespaces).isEmpty {
                let q = "\(title) \(artist) official music video"
                    .trimmingCharacters(in: .whitespaces)
                let result = await OTYouTube.search(
                    query: q, filter: OTYouTube.SearchFilter.FILTER_VIDEO)
                let items = (try? result.get())?.items ?? []
                // filterIsInstance<SongItem>() -> OTPageItem.song cases
                let songIds: [String] = items.compactMap { item in
                    if case .song(let song) = item { return song.id }
                    return nil
                }
                for id in songIds.prefix(2)
                where !id.trimmingCharacters(in: .whitespaces).isEmpty && !ids.contains(id) {
                    ids.append(id)
                }
            }
            return ids
        }
        func fetchFallbackResponse() async -> OTPlayerResponse? {
            if fallbackVideoId.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
            return try? await OTYouTube.player(
                videoId: fallbackVideoId, client: .VISIONOS).get()
        }
        async let searchedIds = searchOfficialVideoIds()
        async let fallbackResponse = fetchFallbackResponse()

        var candidateIds: [String] = []
        for id in (await searchedIds) + [fallbackVideoId]
        where !id.trimmingCharacters(in: .whitespaces).isEmpty
            && !candidateIds.contains(id) {
            candidateIds.append(id)
        }
        let clients: [OTYouTubeClient] = [
            .VISIONOS, .ANDROID_VR_NO_AUTH, .ANDROID_VR_1_61_48,
            .IOS, .TVHTML5_SIMPLY_EMBEDDED_PLAYER, .WEB_REMIX,
        ]

        for targetId in candidateIds {
            for client in clients {
                let resp: OTPlayerResponse?
                if targetId == fallbackVideoId && client == OTYouTubeClient.VISIONOS {
                    resp = await fallbackResponse
                } else {
                    resp = try? await OTYouTube.player(
                        videoId: targetId, client: client).get()
                }
                guard let resp else { continue }
                if resp.playabilityStatus.status != "OK" { continue }
                guard let sd = resp.streamingData else { continue }

                let adaptiveVideos = sd.adaptiveFormats
                    .filter { $0.mimeType.hasPrefix("video/mp4")
                        && (1...720).contains($0.height ?? 0) }
                    .sorted { a, b in
                        let avcA = a.mimeType.range(of: "avc1", options: .caseInsensitive) != nil
                        let avcB = b.mimeType.range(of: "avc1", options: .caseInsensitive) != nil
                        if avcA != avcB { return avcA }
                        return (a.height ?? 0) > (b.height ?? 0)
                    }
                // Android: audio/mp4 || audio/ (second subsumes first),
                // max bitrate. iOS: audio/mp4 subset first (AVPlayer).
                let allAudio = sd.adaptiveFormats.filter {
                    $0.mimeType.hasPrefix("audio/mp4") || $0.mimeType.hasPrefix("audio/")
                }
                let mp4Audio = allAudio.filter { isAVPlayerPlayableAudio($0) }
                let aFmt = (mp4Audio.isEmpty ? allAudio : mp4Audio)
                    .max { $0.bitrate < $1.bitrate }
                if !adaptiveVideos.isEmpty, let aFmt {
                    let aUrl = findUrlOrNull(aFmt, videoId: targetId, client: client)
                    if let aUrl, !aUrl.trimmingCharacters(in: .whitespaces).isEmpty {
                        for vFmt in adaptiveVideos {
                            let vUrl = findUrlOrNull(vFmt, videoId: targetId, client: client)
                            if let vUrl, !vUrl.trimmingCharacters(in: .whitespaces).isEmpty {
                                let resolved = ResolvedVideoStream(
                                    videoId: targetId, videoUrl: vUrl, audioUrl: aUrl)
                                stateLock.lock()
                                videoStreamCache[cacheKey] = CachedVideoStreamEntry(
                                    stream: resolved,
                                    expireAtMs: nowMs() + 45 * 60 * 1000)
                                stateLock.unlock()
                                return resolved
                            }
                        }
                    }
                }

                // Muxed formats: Android takes any video/ by height desc;
                // iOS keeps that ranking then keeps video/mp4 (AVPlayer
                // cannot play webm/vp9 muxed either).
                let muxed = (sd.formats ?? [])
                    .filter { $0.mimeType.hasPrefix("video/") }
                    .sorted { ($0.height ?? 0) > ($1.height ?? 0) }
                    .filter { $0.mimeType.hasPrefix("video/mp4") }
                for fmt in muxed {
                    let url = findUrlOrNull(fmt, videoId: targetId, client: client)
                    if let url, !url.trimmingCharacters(in: .whitespaces).isEmpty {
                        let resolved = ResolvedVideoStream(
                            videoId: targetId, videoUrl: url)
                        stateLock.lock()
                        videoStreamCache[cacheKey] = CachedVideoStreamEntry(
                            stream: resolved, expireAtMs: nowMs() + 45 * 60 * 1000)
                        stateLock.unlock()
                        return resolved
                    }
                }
            }
        }
        return nil
    }

    /// YTPlayerUtils.kt:806-819 `isBotDetectionException`: walks the
    /// cause chain. Swift errors have no standard cause chain; the
    /// PlaybackException.cause link is walked the same way.
    static func isBotDetectionException(_ error: PlaybackException) -> Bool {
        if isBotDetectionError(error.message ?? "") { return true }
        var cause: Error? = error.cause
        while let current = cause {
            let message = (current as? LocalizedError)?.errorDescription
                ?? String(describing: current)
            if isBotDetectionError(message) { return true }
            cause = (current as? PlaybackException)?.cause
        }
        return false
    }
}

// MARK: - utils/ComposeToImage.kt (1074 lines)
// OpenTune Project Original (2026), Arturo254, GPL-3.0.
// Lyrics share-card rendering: Android draws with Canvas/Paint/
// StaticLayout into a Bitmap; iOS equivalent is a SwiftUI view tree with
// the same proportional layout numbers, rasterised by ImageRenderer
// (iOS 16+). Compose-specific pieces captioned at their sites:
// PixelCopy window capture -> UIView snapshot, Coil cover loading ->
// URLSession + UIImage, Palette glass tint -> caller-supplied colors,
// MediaStore save -> Documents/OpenTune file (Photos needs PhotoKit +
// permission, captioned), R.drawable.opentune logo -> SF Symbol mark,
// R.string.app_name -> "OpenTune".
// Config types (ui/component/LyricsCardConfig.kt + LyricsGlassStyle.kt)
// are not yet ported elsewhere, so OTUtilsLyrics* replicas live here
// with the same fields/defaults/presets.
// NOTE for parent header: this section uses UIImage/UIView/UIFont
// (UIKit, re-exported by SwiftUI on iOS; add `import UIKit` to be safe).

/// LyricsCardConfig.kt:21-43 `enum class LyricsLayoutStyle`.
enum OTUtilsLyricsLayoutStyle: String, CaseIterable, Codable {
    case glassCard = "GlassCard"
    case minimal = "Minimal"
    case coverFocused = "CoverFocused"
    case centered = "Centered"
    case blurWash = "BlurWash"
    case streamingModern = "StreamingModern"

    var displayName: String {
        switch self {
        case .glassCard: return "Glass Card"
        case .minimal: return "Minimal"
        case .coverFocused: return "Cover Focus"
        case .centered: return "Centered"
        case .blurWash: return "Blur Wash"
        case .streamingModern: return "Streaming"
        }
    }

    var description: String {
        switch self {
        case .glassCard: return "Liquid glass panel"
        case .minimal: return "Clean and distraction-free"
        case .coverFocused: return "Featured album cover"
        case .centered: return "Lyrics take center stage"
        case .blurWash: return "Ultra-blurred background"
        case .streamingModern: return "Modern music app style"
        }
    }
}

/// LyricsCardConfig.kt:48-53 `enum class LyricsBackgroundType`.
enum OTUtilsLyricsBackgroundType: String, CaseIterable, Codable {
    case albumArt = "AlbumArt"
    case solidDark = "SolidDark"
    case solidLight = "SolidLight"
    case gradient = "Gradient"

    var displayName: String {
        switch self {
        case .albumArt: return "Cover art"
        case .solidDark: return "Dark"
        case .solidLight: return "Light"
        case .gradient: return "Gradient"
        }
    }
}

/// LyricsGlassStyle.kt:9-28 `data class LyricsGlassStyle`
/// (Compose Color -> SwiftUI Color, same field order/defaults).
struct OTUtilsLyricsGlassStyle {
    var name: String
    var surfaceTint: Color
    var surfaceAlpha: Float
    var cloudyRadius: Int
    var refraction: Float
    var curve: Float
    var dispersion: Float
    var glassSaturation: Float
    var glassContrast: Float
    var glassEdge: Float
    var glassCornerRadius: Float
    var glassTint: Color
    var textColor: Color
    var secondaryTextColor: Color
    var overlayColor: Color
    var overlayAlpha: Float
    var isDark: Bool
    var backgroundDimAlpha: Float = 0.3

    // LyricsGlassStyle.kt:30-132 presets, values verbatim.
    static let frostedDark = OTUtilsLyricsGlassStyle(
        name: "Frosted Dark", surfaceTint: .black, surfaceAlpha: 0.35,
        cloudyRadius: 15, refraction: 0.20, curve: 0.20, dispersion: 0.0,
        glassSaturation: 1.10, glassContrast: 1.0, glassEdge: 0.2,
        glassCornerRadius: 40, glassTint: Color.black.opacity(0.35),
        textColor: .white, secondaryTextColor: Color.white.opacity(0.7),
        overlayColor: .black, overlayAlpha: 0.25, isDark: true,
        backgroundDimAlpha: 0.35)
    static let frostedLight = OTUtilsLyricsGlassStyle(
        name: "Frosted Light", surfaceTint: .white, surfaceAlpha: 0.45,
        cloudyRadius: 15, refraction: 0.18, curve: 0.18, dispersion: 0.0,
        glassSaturation: 1.05, glassContrast: 1.0, glassEdge: 0.25,
        glassCornerRadius: 40, glassTint: Color.white.opacity(0.15),
        textColor: Color(otUtilsARGB: 0xFF1A1A1A),
        secondaryTextColor: Color(otUtilsARGB: 0xFF1A1A1A).opacity(0.65),
        overlayColor: .white, overlayAlpha: 0.35, isDark: false,
        backgroundDimAlpha: 0.15)
    static let clearGlass = OTUtilsLyricsGlassStyle(
        name: "Clear Glass", surfaceTint: .white, surfaceAlpha: 0.15,
        cloudyRadius: 12, refraction: 0.25, curve: 0.25, dispersion: 0.0,
        glassSaturation: 1.15, glassContrast: 1.05, glassEdge: 0.2,
        glassCornerRadius: 40, glassTint: Color.white.opacity(0.08),
        textColor: .white, secondaryTextColor: Color.white.opacity(0.75),
        overlayColor: .white, overlayAlpha: 0.08, isDark: true,
        backgroundDimAlpha: 0.2)
    static let deepBlur = OTUtilsLyricsGlassStyle(
        name: "Deep Blur", surfaceTint: Color(otUtilsARGB: 0xFF0A0A14),
        surfaceAlpha: 0.55, cloudyRadius: 25, refraction: 0.15, curve: 0.15,
        dispersion: 0.0, glassSaturation: 0.95, glassContrast: 1.0,
        glassEdge: 0.15, glassCornerRadius: 40,
        glassTint: Color(otUtilsARGB: 0xFF0A0A14).opacity(0.50),
        textColor: .white, secondaryTextColor: Color.white.opacity(0.6),
        overlayColor: Color(otUtilsARGB: 0xFF0A0A14), overlayAlpha: 0.4,
        isDark: true, backgroundDimAlpha: 0.5)
    static let vividGlow = OTUtilsLyricsGlassStyle(
        name: "Vivid Glow", surfaceTint: Color(otUtilsARGB: 0xFFFF6B9D),
        surfaceAlpha: 0.2, cloudyRadius: 18, refraction: 0.22, curve: 0.22,
        dispersion: 0.02, glassSaturation: 1.20, glassContrast: 1.05,
        glassEdge: 0.2, glassCornerRadius: 40,
        glassTint: Color(otUtilsARGB: 0xFFFF6B9D).opacity(0.12),
        textColor: .white, secondaryTextColor: Color.white.opacity(0.8),
        overlayColor: Color(otUtilsARGB: 0xFFFF6B9D), overlayAlpha: 0.12,
        isDark: true, backgroundDimAlpha: 0.25)

    static let allPresets: [OTUtilsLyricsGlassStyle] = [
        .frostedDark, .frostedLight, .clearGlass, .deepBlur, .vividGlow,
    ]

    /// LyricsGlassStyle.kt:134-172 `fromPalette(palette)`.
    /// Android Palette swatch extraction has no iOS twin in this part;
    /// caller supplies vibrant/dominant colors (nil -> same fallbacks:
    /// tint 0xFF6366F1, dominant black), HSV value < 0.5 decides dark.
    static func fromPalette(vibrant: Color?, dominant: Color?) -> OTUtilsLyricsGlassStyle {
        let tintColor = vibrant ?? Color(otUtilsARGB: 0xFF6366F1)
        let bgDominant = dominant ?? .black
        let isDarkBackground = bgDominant.otUtilsHSVValue < 0.5
        return OTUtilsLyricsGlassStyle(
            name: "Album Tint",
            surfaceTint: tintColor.opacity(0.6),
            surfaceAlpha: isDarkBackground ? 0.25 : 0.3,
            cloudyRadius: 15, refraction: 0.20, curve: 0.20, dispersion: 0.0,
            glassSaturation: 1.10, glassContrast: 1.0, glassEdge: 0.2,
            glassCornerRadius: 40, glassTint: tintColor.opacity(0.15),
            textColor: isDarkBackground ? .white : Color(otUtilsARGB: 0xFF1A1A1A),
            secondaryTextColor: isDarkBackground
                ? Color.white.opacity(0.7)
                : Color(otUtilsARGB: 0xFF1A1A1A).opacity(0.65),
            overlayColor: tintColor.opacity(0.3), overlayAlpha: 0.15,
            isDark: isDarkBackground,
            backgroundDimAlpha: isDarkBackground ? 0.3 : 0.15)
    }
}

/// LyricsCardConfig.kt:74-110 `data class LyricsCardConfig`
/// (TextAlign -> TextAlignment, Dp cardPadding -> CGFloat points).
struct OTUtilsLyricsCardConfig {
    var layoutStyle: OTUtilsLyricsLayoutStyle = .glassCard
    var glassStyle: OTUtilsLyricsGlassStyle = .frostedDark
    /// Recommended range 0.6-1.5 (Android doc).
    var textSizeMultiplier: Float = 1
    var textAlign: TextAlignment = .center
    var showTitle: Bool = true
    var showArtist: Bool = true
    var showCoverArt: Bool = true
    var showBranding: Bool = true
    var backgroundType: OTUtilsLyricsBackgroundType = .albumArt
    /// Recommended range 12-36 (Android doc, dp -> pt).
    var cardPadding: CGFloat = 24
}

extension Color {
    /// ComposeToImage.kt:1013-1018 Color.toArgb() inverse: build a
    /// SwiftUI Color from an Android 0xAARRGGBB literal.
    init(otUtilsARGB argb: UInt32) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            opacity: Double((argb >> 24) & 0xFF) / 255)
    }

    /// HSV value component (Android Color.colorToHSV hsv[2]).
    var otUtilsHSVValue: Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return Double(max(r, g, b))
    }

    /// Compose Color.copy(alpha:) equivalent.
    func otUtilsWithAlpha(_ alpha: Double) -> Color { opacity(alpha) }
}

extension Color {
    var otUtilsComponents: (r: Double, g: Double, b: Double, a: Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b), Double(a))
    }
    /// Compose Color.Black / Color.White equality used for accent fallback.
    var otUtilsIsBlackOrWhite: Bool {
        let c = otUtilsComponents
        return (c.r == 0 && c.g == 0 && c.b == 0)
            || (c.r == 1 && c.g == 1 && c.b == 1)
    }
    /// Compose copy(alpha = 1f).
    var otUtilsOpaque: Color {
        let c = otUtilsComponents
        return Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: 1)
    }
    /// Android `(argb and 0x00FFFFFF) or alphaBits`: same RGB, new alpha.
    func otUtilsReplacingAlpha(_ alpha: Double) -> Color {
        let c = otUtilsComponents
        return Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: alpha)
    }
}

/// ComposeToImage.kt:50-1074 `object ComposeToImage`.
enum OTComposeToImage {
    // MARK: Internal utilities (ComposeToImage.kt:55-86)

    /// ComposeToImage.kt:57-61 Context.findActivity() tailrec.
    /// iOS: walk the responder chain from a view to its view controller.
    @MainActor
    private static func findViewController(from view: UIView) -> UIViewController? {
        var responder: UIResponder? = view
        while let current = responder {
            if let controller = current as? UIViewController { return controller }
            responder = current.next
        }
        return nil
    }

    /// ComposeToImage.kt:63-67 ensureSoftwareBitmap: HARDWARE bitmaps
    /// copied to ARGB_8888. UIImage has no hardware config; redrawing
    /// into a UIGraphicsImageRenderer gives the same software bitmap.
    private static func ensureSoftwareBitmap(_ bitmap: UIImage) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = bitmap.scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: bitmap.size, format: format).image { _ in
            bitmap.draw(at: .zero)
        }
    }

    /// ComposeToImage.kt:69-86 pixelCopyViewBitmap (PixelCopy of the
    /// activity window rect). iOS has no PixelCopy; drawHierarchy
    /// afterScreenUpdates is the window-snapshot equivalent.
    @MainActor
    private static func pixelCopyViewBitmap(_ view: UIView) -> UIImage? {
        guard view.window != nil, view.bounds.width > 0, view.bounds.height > 0,
              findViewController(from: view) != nil else { return nil }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = view.window?.screen.scale ?? UIScreen.main.scale
        format.opaque = false
        return UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
    }

    // MARK: View capture API (ComposeToImage.kt:88-150)

    /// ComposeToImage.kt:92-126 `captureViewBitmap`.
    @MainActor
    static func captureViewBitmap(
        view: UIView,
        targetWidth: Int? = nil,
        targetHeight: Int? = nil,
        backgroundColor: Color? = nil
    ) async -> UIImage {
        // view.drawToBitmap() fallback, else blank bitmap + background.
        let fallbackBitmap: UIImage = {
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = view.window?.screen.scale ?? UIScreen.main.scale
            format.opaque = false
            let size = CGSize(width: max(view.bounds.width, 1),
                              height: max(view.bounds.height, 1))
            return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
                if let backgroundColor {
                    UIColor(backgroundColor).setFill()
                    ctx.fill(CGRect(origin: .zero, size: size))
                }
                view.layer.render(in: ctx.cgContext)
            }
        }()
        // PixelCopy on API 26+, else fallback (iOS always snapshot path).
        let original = pixelCopyViewBitmap(view) ?? fallbackBitmap

        let pixelWidth = Int(original.size.width * original.scale)
        let pixelHeight = Int(original.size.height * original.scale)
        let needsScale = (targetWidth != nil && targetWidth! > 0 && targetWidth! != pixelWidth)
            || (targetHeight != nil && targetHeight! > 0 && targetHeight! != pixelHeight)
        let base: UIImage
        if needsScale {
            let safeOriginal = ensureSoftwareBitmap(original)
            let tw = targetWidth ?? pixelWidth
            let th = targetHeight ?? (pixelHeight * tw / max(pixelWidth, 1))
            base = ensureSoftwareBitmap(scaled(safeOriginal, to: CGSize(
                width: CGFloat(tw), height: CGFloat(th))))
        } else {
            base = ensureSoftwareBitmap(original)
        }

        if let backgroundColor {
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = base.scale
            format.opaque = false
            return UIGraphicsImageRenderer(size: base.size, format: format).image { ctx in
                UIColor(backgroundColor).setFill()
                ctx.fill(CGRect(origin: .zero, size: base.size))
                base.draw(at: .zero)
            }
        }
        return base
    }

    /// Bitmap.createScaledBitmap(source, w, h, filter=true) in pixels.
    private static func scaled(_ bitmap: UIImage, to pixelSize: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: pixelSize, format: format).image { _ in
            bitmap.draw(in: CGRect(origin: .zero, size: pixelSize))
        }
    }

    private static func pixelSize(of bitmap: UIImage) -> CGSize {
        CGSize(width: bitmap.size.width * bitmap.scale,
               height: bitmap.size.height * bitmap.scale)
    }

    /// ComposeToImage.kt:128-137 `cropBitmap` (clamped rect).
    static func cropBitmap(source: UIImage, left: Int, top: Int,
                           width: Int, height: Int) -> UIImage {
        let safeSource = ensureSoftwareBitmap(source)
        let size = pixelSize(of: safeSource)
        let safeLeft = min(max(left, 0), max(Int(size.width), 1) - 1)
        let safeTop = min(max(top, 0), max(Int(size.height), 1) - 1)
        let safeWidth = min(max(width, 1), Int(size.width) - safeLeft)
        let safeHeight = min(max(height, 1), Int(size.height) - safeTop)
        guard let cgImage = safeSource.cgImage?.cropping(to: CGRect(
            x: safeLeft, y: safeTop, width: safeWidth, height: safeHeight)) else {
            return safeSource
        }
        return ensureSoftwareBitmap(UIImage(cgImage: cgImage, scale: 1, orientation: .up))
    }

    /// ComposeToImage.kt:139-156 `fitBitmap` (letterbox into target).
    static func fitBitmap(source: UIImage, targetWidth: Int, targetHeight: Int,
                          backgroundColor: Color) -> UIImage {
        let safeSource = ensureSoftwareBitmap(source)
        let sourceSize = pixelSize(of: safeSource)
        let scale = min(CGFloat(targetWidth) / max(sourceSize.width, 1),
                        CGFloat(targetHeight) / max(sourceSize.height, 1))
        let scaledW = max(Int(sourceSize.width * scale), 1)
        let scaledH = max(Int(sourceSize.height * scale), 1)
        let scaledImage = (scaledW != Int(sourceSize.width)
            || scaledH != Int(sourceSize.height))
            ? ensureSoftwareBitmap(scaled(safeSource, to: CGSize(
                width: CGFloat(scaledW), height: CGFloat(scaledH))))
            : safeSource
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(
            size: CGSize(width: targetWidth, height: targetHeight),
            format: format).image { ctx in
            UIColor(backgroundColor).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
            scaledImage.draw(at: CGPoint(
                x: (CGFloat(targetWidth) - CGFloat(scaledW)) / 2,
                y: (CGFloat(targetHeight) - CGFloat(scaledH)) / 2))
        }
    }

    // MARK: Cover art loading (ComposeToImage.kt:158-173)

    /// ComposeToImage.kt:164-172 `loadCoverArt`: Coil size(512),
    /// allowHardware(false) -> URLSession download, downscale to 512px.
    private static func loadCoverArt(url: String?) async -> UIImage? {
        guard let url, let remote = URL(string: url) else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: remote)
            guard let image = UIImage(data: data) else { return nil }
            let size = pixelSize(of: image)
            let longest = max(size.width, size.height)
            if longest > 512 {
                let ratio = 512 / longest
                return ensureSoftwareBitmap(scaled(image, to: CGSize(
                    width: size.width * ratio, height: size.height * ratio)))
            }
            return ensureSoftwareBitmap(image)
        } catch {
            return nil // runCatching{}.getOrNull()
        }
    }

    // MARK: Blur helpers (ComposeToImage.kt:175-247, 985-1000)

    /// ComposeToImage.kt:213-233 `scaleBlurQuality`.
    private static func scaleBlurQuality(source: UIImage, strength: Int) -> UIImage {
        _ = strength // Android ignores it beyond the call-site choice
        let safe = ensureSoftwareBitmap(source)
        let size = pixelSize(of: safe)
        // Si la imagen ya es pequeña, no la reduzcas
        if size.width <= 400 || size.height <= 400 { return safe }
        // Reducción más suave: máximo reducción a 1/4, mínimo 200.
        let targetSize = max(size.width / 4, 200)
        let smallW = targetSize
        let smallH = max(size.height * targetSize / size.width, 100)
        let small = scaled(safe, to: CGSize(width: smallW, height: smallH))
        return scaled(small, to: size)
    }

    /// ComposeToImage.kt:989-1000 `scaleBlur`.
    private static func scaleBlur(source: UIImage, strength: Int) -> UIImage {
        let safe = ensureSoftwareBitmap(source)
        let size = pixelSize(of: safe)
        // Reduce menos agresivamente para mejor calidad
        let factor = min(max(1 / max(CGFloat(strength) / 2, 1), 0.3), 1)
        let smallW = max(size.width * factor, 100)
        let smallH = max(size.height * factor, 100)
        let small = scaled(safe, to: CGSize(width: smallW, height: smallH))
        return scaled(small, to: size)
    }

    /// SwiftUI blur radius approximating Android's downscale-blur strength
    /// (the card views blur the cover image directly instead of
    /// pre-rendering a blurred bitmap per panel).
    private static func blurRadius(strength: Int, cardSize: CGFloat) -> CGFloat {
        CGFloat(strength) * cardSize / 1080
    }

    // MARK: Fitted lyrics text (ComposeToImage.kt:274-296)

    /// ComposeToImage.kt:280-296 `buildFittedLyricsLayout`: shrink by 2
    /// until the StaticLayout (lineSpacing 8, multiplier 1.35,
    /// maxLines 12) fits availableHeight, floor minTextSize.
    /// Returns the fitted font size for the SwiftUI Text.
    private static func fittedLyricsFontSize(
        lyrics: String,
        maxWidth: CGFloat,
        availableHeight: CGFloat,
        initialTextSize: CGFloat,
        minTextSize: CGFloat = 22
    ) -> CGFloat {
        var textSize = initialTextSize
        // Android do/while: last layout built is the smallest tested
        // size still above minTextSize (or initial if already below).
        while lyricsTextHeight(lyrics, fontSize: textSize, maxWidth: maxWidth)
                > availableHeight && textSize - 2 > minTextSize {
            textSize -= 2
        }
        return textSize
    }

    private static func lyricsTextHeight(_ lyrics: String, fontSize: CGFloat,
                                         maxWidth: CGFloat) -> CGFloat {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = 1.35
        paragraph.lineSpacing = 8
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: fontSize),
            .paragraphStyle: paragraph,
        ]
        let rect = (lyrics as NSString).boundingRect(
            with: CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes, context: nil)
        // StaticLayout maxLines = 12.
        let maxHeight = (fontSize * 1.35 + 8) * 12
        return min(ceil(rect.height), maxHeight)
    }

    // MARK: Shared card pieces (ComposeToImage.kt:175-399)

    /// ComposeToImage.kt:181-211 `drawAlbumBackground`: blurred cover
    /// (strength 12 if cover wider than 2x card, else 18) or #0F0F0F,
    /// then black scrim at dimAlpha, rounded-corner clip.
    @ViewBuilder
    fileprivate static func albumBackground(
        coverArt: UIImage?, cardSize: CGFloat,
        dimAlpha: Float, cornerRadius: CGFloat
    ) -> some View {
        ZStack {
            if let coverArt {
                Image(uiImage: coverArt)
                    .resizable()
                    .scaledToFill()
                    .frame(width: cardSize, height: cardSize)
                    .blur(radius: blurRadius(
                        strength: pixelSize(of: coverArt).width > cardSize * 2 ? 12 : 18,
                        cardSize: cardSize))
                    .clipped()
            } else {
                Color(otUtilsARGB: 0xFF0F0F0F)
            }
            Color.black.opacity(Double(dimAlpha)) // scrim
        }
        .frame(width: cardSize, height: cardSize)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }

    /// ComposeToImage.kt:238-271 `drawFrostedPanel`: blurred cover crop
    /// (strength 12; SwiftUI approximation blurs the full cover behind
    /// the panel instead of cropping the exact panel rect), surfaceTint
    /// at surfaceAlpha, overlayColor at overlayAlpha, 1.5pt white
    /// stroke at alpha 25/255.
    @ViewBuilder
    fileprivate static func frostedPanel(
        coverArt: UIImage?, cardSize: CGFloat,
        style: OTUtilsLyricsGlassStyle, cornerRadius: CGFloat
    ) -> some View {
        ZStack {
            if let coverArt {
                Image(uiImage: coverArt)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: blurRadius(strength: 12, cardSize: cardSize))
                    .clipped()
            }
            style.surfaceTint.opacity(Double(style.surfaceAlpha))
            style.overlayColor.opacity(Double(style.overlayAlpha))
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius)
                .stroke(Color.white.opacity(25.0 / 255.0), lineWidth: 1.5))
    }

    /// ComposeToImage.kt:301-358 `drawMetadataRow`.
    @ViewBuilder
    fileprivate static func metadataRow(
        coverArt: UIImage?, songTitle: String, artistName: String,
        cardSize: CGFloat, contentWidth: CGFloat,
        showCover: Bool, showTitle: Bool, showArtist: Bool,
        mainTextColor: Color, secondaryTextColor: Color
    ) -> some View {
        let coverSize = cardSize * 0.16
        HStack(alignment: .center, spacing: cardSize * 0.04) {
            if showCover, let coverArt {
                Image(uiImage: coverArt)
                    .resizable()
                    .scaledToFill()
                    .frame(width: coverSize, height: coverSize)
                    .clipShape(RoundedRectangle(cornerRadius: cardSize * 0.035))
                    .overlay(
                        RoundedRectangle(cornerRadius: cardSize * 0.035)
                            .stroke(Color.white.opacity(38.0 / 255.0), lineWidth: 1))
            }
            if showTitle {
                VStack(alignment: .leading, spacing: 6) {
                    Text(songTitle)
                        .font(.system(size: cardSize * 0.038, weight: .bold))
                        .tracking(-0.02 * cardSize * 0.038)
                        .foregroundColor(mainTextColor)
                        .lineLimit(1)
                    if showArtist {
                        Text(artistName)
                            .font(.system(size: cardSize * 0.028))
                            .foregroundColor(secondaryTextColor)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: contentWidth, alignment: .leading)
    }

    /// ComposeToImage.kt:364-399 `drawBranding`: circle + tinted logo +
    /// app name. R.drawable.opentune has no iOS asset in this part, so
    /// an SF Symbol music note stands in (captioned); text is
    /// R.string.app_name == "OpenTune", sans-serif-medium, tracking 0.02em.
    @ViewBuilder
    fileprivate static func branding(
        cardSize: CGFloat, circleColor: Color, logoTint: Color, textColor: Color
    ) -> some View {
        let logoSize = cardSize * 0.045
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(circleColor)
                Image(systemName: "music.note")
                    .font(.system(size: logoSize * 0.8, weight: .bold))
                    .foregroundColor(logoTint)
            }
            .frame(width: logoSize * 1.1, height: logoSize * 1.1)
            Text("OpenTune")
                .font(.system(size: cardSize * 0.028, weight: .medium))
                .tracking(0.02 * cardSize * 0.028)
                .foregroundColor(textColor)
        }
    }

    /// Fitted lyrics Text (buildFittedLyricsLayout + draw at offset).
    @ViewBuilder
    fileprivate static func lyricsText(
        _ lyrics: String, color: Color, maxWidth: CGFloat,
        availableHeight: CGFloat, alignment: TextAlignment,
        initialTextSize: CGFloat, minTextSize: CGFloat = 22,
        trackingEm: CGFloat = -0.01
    ) -> some View {
        let size = fittedLyricsFontSize(
            lyrics: lyrics, maxWidth: maxWidth,
            availableHeight: availableHeight,
            initialTextSize: initialTextSize, minTextSize: minTextSize)
        Text(lyrics)
            .font(.system(size: size, weight: .bold))
            .tracking(trackingEm * size)
            .foregroundColor(color)
            .multilineTextAlignment(alignment)
            .lineLimit(12)
            .lineSpacing(size * 0.35 + 8) // StaticLayout (8, 1.35)
            .frame(width: maxWidth,
                   alignment: alignment == .leading ? .leading
                       : alignment == .trailing ? .trailing : .center)
    }

    /// ComposeToImage.kt:1002-1011 TextAlign.toLayoutAlignment():
    /// Start/Left -> leading, End/Right -> trailing, else center.
    /// SwiftUI TextAlignment already is that mapping.
    fileprivate static func layoutAlignment(
        _ alignment: TextAlignment
    ) -> TextAlignment { alignment }

    // MARK: Public create API (ComposeToImage.kt:401-460)

    /// ComposeToImage.kt:408-427 `createLyricsImageWithConfig`:
    /// load cover, dispatch on config.layoutStyle. ImageRenderer is
    /// @MainActor (Android used Dispatchers.Default + Canvas).
    @MainActor
    static func createLyricsImageWithConfig(
        coverArtUrl: String?,
        songTitle: String,
        artistName: String,
        lyrics: String,
        config: OTUtilsLyricsCardConfig,
        outputSize: Int = 1080
    ) async -> UIImage {
        let coverArt = await loadCoverArt(url: coverArtUrl)
        let card = OTUtilsLyricsCardView(
            coverArt: coverArt, songTitle: songTitle, artistName: artistName,
            lyrics: lyrics, config: config, cardSize: CGFloat(outputSize))
        let renderer = ImageRenderer(content: card)
        renderer.scale = 1 // view is already laid out at outputSize points
        return renderer.uiImage ?? ensureSoftwareBitmap(UIImage())
    }

    /// ComposeToImage.kt:433-460 `createLyricsImage` (legacy API).
    /// Android ignores width/height beyond min(), and ignores
    /// backgroundColor/textColor/secondaryTextColor entirely; only
    /// glassStyle (default FrostedDark) is forwarded. Preserved.
    @MainActor
    static func createLyricsImage(
        coverArtUrl: String?,
        songTitle: String,
        artistName: String,
        lyrics: String,
        width: Int,
        height: Int,
        backgroundColor: Color? = nil,
        textColor: Color? = nil,
        secondaryTextColor: Color? = nil,
        glassStyle: OTUtilsLyricsGlassStyle? = nil
    ) async -> UIImage {
        _ = backgroundColor; _ = textColor; _ = secondaryTextColor
        return await createLyricsImageWithConfig(
            coverArtUrl: coverArtUrl, songTitle: songTitle,
            artistName: artistName, lyrics: lyrics,
            config: OTUtilsLyricsCardConfig(glassStyle: glassStyle ?? .frostedDark),
            outputSize: min(width, height))
    }

    // MARK: Save (ComposeToImage.kt:1020-1074)

    /// ComposeToImage.kt:1027-1052 `saveBitmapAsFile`.
    /// Android Q+: MediaStore Pictures/OpenTune/<fileName>.png; older:
    /// cacheDir/images + FileProvider Uri. iOS equivalent: write PNG to
    /// Documents/OpenTune/<fileName>.png and return the file URL (share
    /// sheet / Files). Saving into Photos would need PhotoKit +
    /// NSPhotoLibraryAddUsageDescription permission, captioned here.
    @discardableResult
    static func saveBitmapAsFile(bitmap: UIImage, fileName: String) throws -> URL {
        let safeBitmap = ensureSoftwareBitmap(bitmap)
        guard let png = safeBitmap.pngData() else {
            throw OTUtilsUpdaterError(message: "Failed to encode PNG")
        }
        let directory = FileManager.default.urls(
            for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OpenTune", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("\(fileName).png")
        try png.write(to: file, options: .atomic)
        return file
    }
}

/// The share card itself: dispatches to the six renderers exactly like
/// createLyricsImageWithConfig's `when (config.layoutStyle)`.
/// (ComposeToImage.kt:462-983; each renderer's numbers are inline.)
struct OTUtilsLyricsCardView: View {
    var coverArt: UIImage?
    var songTitle: String
    var artistName: String
    var lyrics: String
    var config: OTUtilsLyricsCardConfig
    var cardSize: CGFloat

    var body: some View {
        Group {
            switch config.layoutStyle {
            case .glassCard: glassCard
            case .minimal: minimal
            case .coverFocused: coverFocused
            case .centered: centered
            case .blurWash: blurWash
            case .streamingModern: streamingModern
            }
        }
        .frame(width: cardSize, height: cardSize)
        .clipShape(RoundedRectangle(cornerRadius: cardSize * 0.06))
    }

    private var padding: CGFloat { (config.cardPadding / 340) * cardSize }
    private var style: OTUtilsLyricsGlassStyle { config.glassStyle }
    private var mainColor: Color { style.textColor }
    private var secColor: Color { style.secondaryTextColor }
    private var brandingHeight: CGFloat { cardSize * 0.045 * 1.1 }

    @ViewBuilder
    private func brandingRow(circle: Color, tint: Color, text: Color) -> some View {
        OTComposeToImage.branding(cardSize: cardSize, circleColor: circle,
                                  logoTint: tint, textColor: text)
    }

    private var darkLogoTint: Color { Color(otUtilsARGB: 0xDD000000) }
    private var lightLogoTint: Color { Color(otUtilsARGB: 0xE6FFFFFF) }

    // MARK: Renderer 1 Glass Card (ComposeToImage.kt:466-533)
    private var glassCard: some View {
        let margin = cardSize * 0.04
        let panelSize = cardSize - margin * 2
        let contentPad = padding
        let lyricsMaxWidth = panelSize * 0.85
        let logoH = panelSize * 0.09
        let lyricsTop = margin + panelSize * 0.24
        let lyricsBottom = cardSize - margin - (logoH + contentPad)
        return ZStack(alignment: .topLeading) {
            OTComposeToImage.albumBackground(
                coverArt: coverArt, cardSize: cardSize,
                dimAlpha: style.backgroundDimAlpha, cornerRadius: cardSize * 0.06)
            OTComposeToImage.frostedPanel(
                coverArt: coverArt, cardSize: cardSize, style: style,
                cornerRadius: cardSize * 0.05)
                .frame(width: panelSize, height: panelSize)
                .offset(x: margin, y: margin)
            if config.showTitle || config.showCoverArt || config.showArtist {
                OTComposeToImage.metadataRow(
                    coverArt: coverArt, songTitle: songTitle, artistName: artistName,
                    cardSize: cardSize, contentWidth: panelSize - contentPad * 2,
                    showCover: config.showCoverArt, showTitle: config.showTitle,
                    showArtist: config.showArtist,
                    mainTextColor: mainColor, secondaryTextColor: secColor)
                    .offset(x: margin + contentPad, y: margin + contentPad)
            }
            OTComposeToImage.lyricsText(
                lyrics, color: mainColor, maxWidth: lyricsMaxWidth,
                availableHeight: lyricsBottom - lyricsTop,
                alignment: config.textAlign,
                initialTextSize: cardSize * 0.055 * CGFloat(config.textSizeMultiplier))
                .frame(height: lyricsBottom - lyricsTop, alignment: .center)
                .offset(x: margin + (panelSize - lyricsMaxWidth) / 2, y: lyricsTop)
            if config.showBranding {
                brandingRow(circle: secColor,
                            tint: style.isDark ? darkLogoTint : lightLogoTint,
                            text: secColor)
                    .offset(x: margin + contentPad,
                            y: cardSize - margin - contentPad * 0.4 - brandingHeight)
            }
        }
    }

    // MARK: Renderer 2 Minimal (ComposeToImage.kt:535-618)
    private var minimal: some View {
        let isDark = style.isDark
        let bgColor = isDark ? Color(otUtilsARGB: 0xFF0F0F0F)
            : Color(otUtilsARGB: 0xFFF5F5F5)
        let main = isDark ? Color.white : Color(otUtilsARGB: 0xFF1A1A1A)
        let secondary = isDark ? Color(otUtilsARGB: 0x80FFFFFF)
            : Color(otUtilsARGB: 0x801A1A1A)
        let accent = style.surfaceTint.otUtilsIsBlackOrWhite
            ? Color(otUtilsARGB: 0xFF6366F1) : style.surfaceTint.otUtilsOpaque
        let lyricsMaxWidth = cardSize - padding * 2
        let quoteSpaceUsed = cardSize * 0.18
        let bottomReserved = cardSize * 0.25
        let lyricsAreaTop = padding + quoteSpaceUsed
        let lyricsAreaH = cardSize - lyricsAreaTop - bottomReserved
        let metaTop = cardSize - bottomReserved + padding * 0.5
        let metaY = metaTop + padding * 0.8
        return ZStack(alignment: .topLeading) {
            bgColor
            // Accent line: LinearGradient accent -> transparent, 4pt, top.
            LinearGradient(colors: [accent, .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: cardSize * 0.5, height: 4)
            Text("\u{201C}")
                .font(.system(size: cardSize * 0.23, weight: .bold))
                .foregroundColor(accent.otUtilsReplacingAlpha(0x3F / 255.0))
                .offset(x: padding, y: padding)
            OTComposeToImage.lyricsText(
                lyrics, color: main, maxWidth: lyricsMaxWidth,
                availableHeight: lyricsAreaH, alignment: config.textAlign,
                initialTextSize: cardSize * 0.065 * CGFloat(config.textSizeMultiplier),
                minTextSize: 24, trackingEm: -0.02)
                .frame(height: lyricsAreaH, alignment: .center)
                .offset(x: padding, y: lyricsAreaTop)
            Rectangle()
                .fill(main.otUtilsReplacingAlpha(0x1A / 255.0))
                .frame(width: cardSize - padding * 2, height: 1.5)
                .offset(x: padding, y: metaTop)
            VStack(alignment: .leading, spacing: cardSize * 0.044 - cardSize * 0.036) {
                if config.showTitle {
                    Text(songTitle)
                        .font(.system(size: cardSize * 0.036, weight: .bold))
                        .foregroundColor(main).lineLimit(1)
                }
                if config.showArtist {
                    Text(artistName)
                        .font(.system(size: cardSize * 0.028))
                        .foregroundColor(secondary).lineLimit(1)
                }
            }
            .offset(x: padding, y: metaY - cardSize * 0.036)
            if config.showBranding {
                brandingRow(circle: secondary,
                            tint: isDark ? darkLogoTint : lightLogoTint,
                            text: secondary)
                    .offset(x: padding, y: cardSize - padding * 0.2 - brandingHeight)
            }
        }
    }

    // MARK: Renderer 3 Cover Focused (ComposeToImage.kt:620-702)
    private var coverFocused: some View {
        let artSize = cardSize * 0.4
        let artBottom = padding + artSize + padding * 0.5
        let divY = artBottom + cardSize * 0.09
        let lyricsMaxWidth = cardSize * 0.82
        let logoH = cardSize * 0.09
        let lyricsTop = divY + padding * 0.8
        let lyricsBottom = cardSize - (config.showBranding ? logoH : padding)
        return ZStack(alignment: .topLeading) {
            OTComposeToImage.albumBackground(
                coverArt: coverArt, cardSize: cardSize,
                dimAlpha: 0.55, cornerRadius: cardSize * 0.06)
            if config.showCoverArt, let coverArt {
                Image(uiImage: coverArt)
                    .resizable().scaledToFill()
                    .frame(width: artSize, height: artSize)
                    .clipShape(RoundedRectangle(cornerRadius: cardSize * 0.04))
                    .overlay(RoundedRectangle(cornerRadius: cardSize * 0.04)
                        .stroke(Color.white.opacity(51.0 / 255.0), lineWidth: 2))
                    .offset(x: (cardSize - artSize) / 2, y: padding)
            }
            VStack(spacing: cardSize * 0.05 - cardSize * 0.042) {
                if config.showTitle {
                    Text(songTitle)
                        .font(.system(size: cardSize * 0.042, weight: .bold))
                        .tracking(-0.02 * cardSize * 0.042)
                        .foregroundColor(mainColor).lineLimit(1)
                }
                if config.showArtist {
                    Text(artistName)
                        .font(.system(size: cardSize * 0.030))
                        .foregroundColor(secColor).lineLimit(1)
                }
            }
            .frame(width: cardSize, alignment: .center)
            .offset(y: artBottom - cardSize * 0.042)
            Rectangle()
                .fill(Color.white.opacity(38.0 / 255.0))
                .frame(width: cardSize - padding * 4, height: 1.5)
                .offset(x: padding * 2, y: divY)
            OTComposeToImage.lyricsText(
                lyrics, color: mainColor, maxWidth: lyricsMaxWidth,
                availableHeight: lyricsBottom - lyricsTop,
                alignment: config.textAlign,
                initialTextSize: cardSize * 0.048 * CGFloat(config.textSizeMultiplier),
                minTextSize: 20)
                .frame(height: lyricsBottom - lyricsTop, alignment: .center)
                .offset(x: (cardSize - lyricsMaxWidth) / 2, y: lyricsTop)
            if config.showBranding {
                brandingRow(circle: secColor,
                            tint: style.isDark ? darkLogoTint : lightLogoTint,
                            text: secColor)
                    .offset(x: padding, y: cardSize - padding * 0.2 - brandingHeight)
            }
        }
    }

    // MARK: Renderer 4 Centered (ComposeToImage.kt:704-781)
    private var centered: some View {
        let headerBottom: CGFloat = {
            var bottom = padding
            if config.showTitle { bottom = padding + cardSize * 0.07 }
            if config.showArtist { bottom += cardSize * 0.05 }
            return bottom
        }()
        let lyricsMaxWidth = cardSize * 0.82
        let logoH = config.showBranding ? cardSize * 0.09 : 0
        let lyricsAreaTop = headerBottom + padding * 0.5
        let lyricsAreaBottom = cardSize - logoH - padding
        return ZStack(alignment: .topLeading) {
            OTComposeToImage.albumBackground(
                coverArt: coverArt, cardSize: cardSize,
                dimAlpha: 0.60, cornerRadius: cardSize * 0.06)
            // Extra radial edge scrim: transparent -> black alpha 100.
            RadialGradient(
                colors: [.clear, Color.black.opacity(100.0 / 255.0)],
                center: .center, startRadius: cardSize * 0.25,
                endRadius: cardSize * 0.5)
                .frame(width: cardSize, height: cardSize)
            VStack(spacing: cardSize * 0.04) {
                if config.showTitle {
                    Text(songTitle)
                        .font(.system(size: cardSize * 0.038, weight: .bold))
                        .tracking(0.01 * cardSize * 0.038)
                        .foregroundColor(mainColor).lineLimit(1)
                }
                if config.showArtist {
                    Text(artistName)
                        .font(.system(size: cardSize * 0.028))
                        .tracking(0.04 * cardSize * 0.028)
                        .foregroundColor(secColor).lineLimit(1)
                }
            }
            .frame(width: cardSize, alignment: .center)
            .offset(y: padding)
            OTComposeToImage.lyricsText(
                lyrics, color: mainColor, maxWidth: lyricsMaxWidth,
                availableHeight: lyricsAreaBottom - lyricsAreaTop,
                alignment: .center, // Android hard-codes ALIGN_CENTER here
                initialTextSize: cardSize * 0.068 * CGFloat(config.textSizeMultiplier),
                minTextSize: 22, trackingEm: -0.02)
                .frame(height: lyricsAreaBottom - lyricsAreaTop, alignment: .center)
                .offset(x: (cardSize - lyricsMaxWidth) / 2, y: lyricsAreaTop)
            if config.showBranding {
                brandingRow(circle: secColor,
                            tint: style.isDark ? darkLogoTint : lightLogoTint,
                            text: secColor)
                    .offset(x: padding, y: cardSize - padding * 0.2 - brandingHeight)
            }
        }
    }

    // MARK: Renderer 5 Blur Wash (ComposeToImage.kt:783-864)
    private var blurWash: some View {
        let metaBottom = (config.showTitle || config.showCoverArt || config.showArtist)
            ? padding + cardSize * 0.20 : padding
        let panelPad = padding * 0.5
        let logoH = config.showBranding ? cardSize * 0.10 : 0
        let panelTop = metaBottom + panelPad
        let panelBottom = cardSize - logoH - panelPad
        let panelWidth = cardSize - panelPad * 2
        let panelHeight = panelBottom - panelTop
        let innerPad = panelWidth * 0.06
        let lyricsMaxWidth = panelWidth - innerPad * 2
        return ZStack(alignment: .topLeading) {
            // Fondo con blur máximo (30) or #121232, scrim alpha 96.
            ZStack {
                if let coverArt {
                    Image(uiImage: coverArt)
                        .resizable().scaledToFill()
                        .frame(width: cardSize, height: cardSize)
                        .blur(radius: OTComposeToImage.blurRadiusPublic(
                            strength: 30, cardSize: cardSize))
                        .clipped()
                } else {
                    Color(otUtilsARGB: 0xFF121232)
                }
                Color.black.opacity(96.0 / 255.0)
            }
            .frame(width: cardSize, height: cardSize)
            if config.showTitle || config.showCoverArt || config.showArtist {
                OTComposeToImage.metadataRow(
                    coverArt: coverArt, songTitle: songTitle, artistName: artistName,
                    cardSize: cardSize, contentWidth: cardSize - padding * 2,
                    showCover: config.showCoverArt, showTitle: config.showTitle,
                    showArtist: config.showArtist,
                    mainTextColor: mainColor, secondaryTextColor: secColor)
                    .offset(x: padding, y: padding)
            }
            OTComposeToImage.frostedPanel(
                coverArt: coverArt, cardSize: cardSize, style: style,
                cornerRadius: cardSize * 0.04)
                .frame(width: panelWidth, height: panelHeight)
                .offset(x: panelPad, y: panelTop)
            OTComposeToImage.lyricsText(
                lyrics, color: mainColor, maxWidth: lyricsMaxWidth,
                availableHeight: panelHeight - innerPad * 2,
                alignment: config.textAlign,
                initialTextSize: cardSize * 0.052 * CGFloat(config.textSizeMultiplier),
                minTextSize: 20)
                .frame(height: panelHeight, alignment: .center)
                .offset(x: panelPad + innerPad, y: panelTop)
            if config.showBranding {
                brandingRow(circle: secColor,
                            tint: style.isDark ? darkLogoTint : lightLogoTint,
                            text: secColor)
                    .offset(x: padding, y: cardSize - padding * 0.2 - brandingHeight)
            }
        }
    }

    // MARK: Renderer 6 Streaming Modern (ComposeToImage.kt:866-983)
    private var streamingModern: some View {
        let accent = style.surfaceTint.otUtilsIsBlackOrWhite
            ? Color(otUtilsARGB: 0xFF6366F1) : style.surfaceTint.otUtilsOpaque
        let main = Color.white
        let secondary = Color(otUtilsARGB: 0x8CFFFFFF)
        let artSize = cardSize * 0.13
        let headerY: CGFloat = {
            if config.showCoverArt && coverArt != nil {
                return padding + artSize + padding * 0.6
            }
            var y = padding
            if config.showTitle { y = padding + cardSize * 0.07 }
            if config.showArtist { y += cardSize * 0.05 }
            return y
        }()
        let quoteSize = cardSize * 0.10
        let quoteH = quoteSize * 0.75
        let logoH = config.showBranding ? cardSize * 0.09 : 0
        let lyricsMaxWidth = cardSize - padding * 2
        let lyricsAreaTop = headerY + padding * 0.6 + quoteH + padding * 0.3
        let lyricsAreaBottom = cardSize - logoH - padding
        return ZStack(alignment: .topLeading) {
            // Dark diagonal gradient #0D0D1A -> #191928.
            LinearGradient(
                colors: [Color(otUtilsARGB: 0xFF0D0D1A),
                         Color(otUtilsARGB: 0xFF191928)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            // Accent glow, top-right corner.
            RadialGradient(
                colors: [accent.otUtilsReplacingAlpha(0x38 / 255.0), .clear],
                center: UnitPoint(x: 0.85, y: -0.12),
                startRadius: 0, endRadius: cardSize * 0.55)
            if config.showCoverArt, let coverArt {
                Image(uiImage: coverArt)
                    .resizable().scaledToFill()
                    .frame(width: artSize, height: artSize)
                    .clipShape(RoundedRectangle(cornerRadius: cardSize * 0.025))
                    .overlay(RoundedRectangle(cornerRadius: cardSize * 0.025)
                        .stroke(LinearGradient(
                            colors: [accent.otUtilsReplacingAlpha(0x66 / 255.0), .clear],
                            startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1.5))
                    .offset(x: padding, y: padding)
                VStack(alignment: .leading, spacing: cardSize * 0.04 - cardSize * 0.036) {
                    if config.showTitle {
                        Text(songTitle)
                            .font(.system(size: cardSize * 0.036, weight: .bold))
                            .tracking(-0.02 * cardSize * 0.036)
                            .foregroundColor(main).lineLimit(1)
                    }
                    if config.showArtist {
                        Text(artistName)
                            .font(.system(size: cardSize * 0.026))
                            .tracking(0.01 * cardSize * 0.026)
                            .foregroundColor(secondary).lineLimit(1)
                    }
                }
                .offset(x: padding + artSize + cardSize * 0.035,
                        y: padding + artSize / 2 - cardSize * 0.036)
            } else {
                VStack(alignment: .leading, spacing: cardSize * 0.04) {
                    if config.showTitle {
                        Text(songTitle)
                            .font(.system(size: cardSize * 0.036, weight: .bold))
                            .tracking(-0.02 * cardSize * 0.036)
                            .foregroundColor(main).lineLimit(1)
                    }
                    if config.showArtist {
                        Text(artistName)
                            .font(.system(size: cardSize * 0.026))
                            .foregroundColor(secondary).lineLimit(1)
                    }
                }
                .offset(x: padding, y: padding)
            }
            // Accent separator: gradient line to 60% width.
            LinearGradient(colors: [accent, .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: cardSize * 0.6 - padding, height: 1.5)
                .offset(x: padding, y: headerY)
            Text("\u{201C}")
                .font(.system(size: quoteSize, weight: .bold))
                .foregroundColor(accent.otUtilsReplacingAlpha(0x8C / 255.0))
                .offset(x: padding, y: headerY + padding * 0.6)
            OTComposeToImage.lyricsText(
                lyrics, color: main, maxWidth: lyricsMaxWidth,
                availableHeight: lyricsAreaBottom - lyricsAreaTop,
                alignment: config.textAlign,
                initialTextSize: cardSize * 0.058 * CGFloat(config.textSizeMultiplier),
                minTextSize: 22, trackingEm: -0.02)
                .frame(height: lyricsAreaBottom - lyricsAreaTop, alignment: .center)
                .offset(x: padding, y: lyricsAreaTop)
            if config.showBranding {
                brandingRow(circle: secondary, tint: darkLogoTint, text: secondary)
                    .offset(x: padding, y: cardSize - padding * 0.2 - brandingHeight)
            }
        }
    }
}

extension OTComposeToImage {
    /// Internal blur-radius mapping, exposed for the card view above.
    fileprivate static func blurRadiusPublic(strength: Int, cardSize: CGFloat) -> CGFloat {
        blurRadius(strength: strength, cardSize: cardSize)
    }
}
