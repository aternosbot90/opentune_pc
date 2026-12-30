import AppIntents
import Foundation
import SwiftUI
import UIKit
import WidgetKit

// Port of the Android home-screen widgets (Glance) to iOS WidgetKit.
//
// Android sources (android-src/src/main/kotlin/com/arturo254/opentune/widget/):
//   OpenTunePlayerWidget.kt   -> OpenTuneWidget (systemMedium) + background modes
//   OpenTuneCompactWidget.kt  -> systemSmall layout
//   OpenTuneLargeWidget.kt / OpenTuneVinylWidget.kt -> not ported as separate
//                                families (task scope: small + medium)
//   PlayerWidgetState.kt      -> NowPlayingSnapshot + NowPlayingSharedStore
//                                (same preference key names as
//                                PlayerWidgetStateKeys)
//   PlayerWidgetActions.kt    -> PlayPause/Next/Previous AppIntents writing a
//                                command to the shared App Group defaults
//   WidgetPreferences.kt      -> WidgetUiSettings (widget_background_mode,
//                                widget_scrim_opacity, widget_corner_radius,
//                                widget_show_progress_bar)
//   ui/component/WidgetSettings.kt + existing Swift WidgetSettingsView
//                             -> settings are read from the App Group; the
//                                app should mirror them via
//                                NowPlayingSharedStore.saveSettings(...)
//                                (the existing view stores camelCase keys in
//                                standard defaults, so both spellings are read)
//
// Integration notes for the parent / project.yml:
//   * Add this file to BOTH the app target and the widget extension target
//     so the app can call NowPlayingSharedStore. The @main WidgetBundle is
//     guarded by WIDGET_EXTENSION, which must be defined ONLY for the
//     extension target (SWIFT_ACTIVE_COMPILATION_CONDITIONS), otherwise the
//     app target would get a second @main.
//   * Both targets need the App Group entitlement
//     "group.com.throttlekillz.opentune.pc".
//   * iOS limitation vs Android: a widget intent cannot start the app's
//     playback service the way PlayerWidgetActions starts MusicService.
//     The intents therefore enqueue a command in the shared defaults; the
//     app must drain it with NowPlayingSharedStore.consumePendingCommand()
//     (e.g. on a short timer while playing / on scenePhase changes). The
//     play/pause state is flipped optimistically so the widget reacts
//     instantly, matching the Android tap feedback.

// MARK: - Theme (App/Theme.swift tokens, duplicated: extension can't see OTTheme)

private enum WidgetTheme {
    static let accent = Color(red: 0xED / 255, green: 0x55 / 255, blue: 0x64 / 255) // #ED5564
    static let background = Color(red: 0x05 / 255, green: 0x05 / 255, blue: 0x07 / 255) // #050507
    static let surfaceContainerHigh = Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x18 / 255)
    static let onSurfaceVariant = Color.white.opacity(0.82)
    static let thumbnailCornerRadius: CGFloat = 18 // ArtworkBox cornerRadius(18.dp)
}

/// Poppins if the font is bundled into the extension, system font otherwise
/// (Font.custom silently falls back when the name is unknown).
private func otFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
    .custom("Poppins", size: size).weight(weight)
}

// MARK: - Shared store (PlayerWidgetState.kt + PlayerWidgetUpdater.kt)

/// Command written by the widget intents, drained by the app.
/// Raw values mirror PlayerWidgetActions action suffixes.
enum WidgetPlaybackCommand: String {
    case playPause = "PLAY_PAUSE"
    case next = "NEXT"
    case previous = "PREVIOUS"
}

/// Snapshot of what the widget renders. Field-for-field port of
/// PlayerWidgetState (durations kept in seconds here; stored as ms).
struct NowPlayingSnapshot: Equatable {
    var title: String = ""
    var artist: String = ""
    var thumbnailURL: String?
    var artworkData: Data?
    var dominantColorARGB: Int?
    var isPlaying: Bool = false
    var hasPrevious: Bool = false
    var hasNext: Bool = false
    var duration: TimeInterval = 0
    var position: TimeInterval = 0
    /// When `position` was sampled; lets the widget estimate progress
    /// between timeline reloads while playing.
    var updatedAt: Date = .distantPast

    var hasMedia: Bool { !title.isEmpty || !artist.isEmpty }

    func estimatedPosition(at date: Date) -> TimeInterval {
        guard isPlaying, updatedAt != .distantPast else { return position }
        let advanced = position + max(0, date.timeIntervalSince(updatedAt))
        return duration > 0 ? min(advanced, duration) : advanced
    }

    func progress(at date: Date) -> Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, estimatedPosition(at: date) / duration))
    }

    var positionText: String { Self.formatTime(position) }
    var durationText: String { Self.formatTime(duration) }

    /// PlayerWidgetState.formatTime
    static func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds > 0 else { return "0:00" }
        let total = Int(seconds)
        if total >= 3600 {
            return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
        }
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    static let placeholder = NowPlayingSnapshot(
        title: "OpenTune", artist: "Now playing",
        isPlaying: false, hasPrevious: true, hasNext: true,
        duration: 214, position: 42, updatedAt: Date())
}

/// Visual widget settings. Port of WidgetPreferences.kt /
/// WidgetUiPrefs, with the same defaults (BLUR, scrim 0.32, radius 24,
/// progress bar on).
struct WidgetUiSettings: Equatable {
    enum BackgroundMode: String {
        case blur, dominant, solid

        init(storedValue: String?) {
            switch storedValue?.lowercased() {
            case "dominant", "dominant_color": self = .dominant
            case "solid": self = .solid
            default: self = .blur // "blur" / "BLUR" / nil
            }
        }
    }

    var backgroundMode: BackgroundMode = .blur
    var scrimOpacity: Double = 0.32
    var cornerRadius: Double = 24
    var showProgressBar: Bool = true
}

/// App Group backed store shared by the app and the widget extension.
/// The app calls `save(...)` whenever playback state changes (the role of
/// PlayerWidgetUpdater.kt) and `consumePendingCommand()` to receive taps.
enum NowPlayingSharedStore {
    static let appGroupID = "group.com.throttlekillz.opentune.pc"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    // PlayerWidgetStateKeys names, unchanged from Android.
    private enum Key {
        static let title = "title"
        static let artist = "artist"
        static let thumbnailURL = "thumbnail_url"
        static let isPlaying = "is_playing"
        static let hasPrevious = "has_previous"
        static let hasNext = "has_next"
        static let durationMs = "duration_ms"
        static let positionMs = "position_ms"
        static let artworkBytes = "artwork_bytes"
        static let dominantColor = "dominant_color"
        static let updatedAt = "updated_at"
        static let command = "widget_command"
        static let commandID = "widget_command_id"
        // WidgetPreferences keys (Android) + camelCase keys already used by
        // the existing Swift WidgetSettingsView.
        static let backgroundMode = "widget_background_mode"
        static let backgroundModeAlt = "widgetBackground"
        static let scrimOpacity = "widget_scrim_opacity"
        static let scrimOpacityAlt = "widgetScrimIntensity"
        static let cornerRadius = "widget_corner_radius"
        static let cornerRadiusAlt = "widgetCornerRadius"
        static let showProgressBar = "widget_show_progress_bar"
        static let showProgressBarAlt = "widgetShowProgressBar"
    }

    // MARK: Writing (app side)

    static func save(title: String,
                     artist: String,
                     thumbnailURL: String? = nil,
                     artworkData: Data? = nil,
                     dominantColorARGB: Int? = nil,
                     isPlaying: Bool,
                     hasPrevious: Bool,
                     hasNext: Bool,
                     duration: TimeInterval,
                     position: TimeInterval) {
        let store = defaults
        store.set(title, forKey: Key.title)
        store.set(artist, forKey: Key.artist)
        store.set(thumbnailURL, forKey: Key.thumbnailURL)
        // Keep the previous artwork if the caller has none yet, so the
        // widget doesn't flash the placeholder between songs.
        if let artworkData { store.set(artworkData, forKey: Key.artworkBytes) }
        store.set(dominantColorARGB, forKey: Key.dominantColor)
        store.set(isPlaying, forKey: Key.isPlaying)
        store.set(hasPrevious, forKey: Key.hasPrevious)
        store.set(hasNext, forKey: Key.hasNext)
        store.set(Int64(duration * 1000), forKey: Key.durationMs)
        store.set(Int64(max(0, position) * 1000), forKey: Key.positionMs)
        store.set(Date().timeIntervalSince1970, forKey: Key.updatedAt)
        reloadWidgets()
    }

    /// Lightweight position/state tick (call every few seconds while
    /// playing, and on play/pause/seek).
    static func updatePlayback(isPlaying: Bool,
                               position: TimeInterval,
                               duration: TimeInterval? = nil) {
        let store = defaults
        store.set(isPlaying, forKey: Key.isPlaying)
        store.set(Int64(max(0, position) * 1000), forKey: Key.positionMs)
        if let duration { store.set(Int64(duration * 1000), forKey: Key.durationMs) }
        store.set(Date().timeIntervalSince1970, forKey: Key.updatedAt)
        reloadWidgets()
    }

    static func clear() {
        let store = defaults
        for key in [Key.title, Key.artist, Key.thumbnailURL, Key.artworkBytes,
                    Key.dominantColor, Key.durationMs, Key.positionMs] {
            store.removeObject(forKey: key)
        }
        store.set(false, forKey: Key.isPlaying)
        store.set(Date().timeIntervalSince1970, forKey: Key.updatedAt)
        reloadWidgets()
    }

    /// Mirror WidgetSettingsView values into the App Group so the
    /// extension (which cannot read the app's standard defaults) sees them.
    static func saveSettings(backgroundMode: String,
                             scrimOpacity: Double,
                             cornerRadius: Double,
                             showProgressBar: Bool) {
        let store = defaults
        store.set(backgroundMode, forKey: Key.backgroundMode)
        store.set(scrimOpacity, forKey: Key.scrimOpacity)
        store.set(cornerRadius, forKey: Key.cornerRadius)
        store.set(showProgressBar, forKey: Key.showProgressBar)
        reloadWidgets()
    }

    // MARK: Reading (widget side, also usable by the app)

    static func load() -> NowPlayingSnapshot {
        let store = defaults
        let updated = store.double(forKey: Key.updatedAt)
        return NowPlayingSnapshot(
            title: store.string(forKey: Key.title) ?? "",
            artist: store.string(forKey: Key.artist) ?? "",
            thumbnailURL: store.string(forKey: Key.thumbnailURL),
            artworkData: store.data(forKey: Key.artworkBytes),
            dominantColorARGB: store.object(forKey: Key.dominantColor) as? Int,
            isPlaying: store.bool(forKey: Key.isPlaying),
            hasPrevious: store.bool(forKey: Key.hasPrevious),
            hasNext: store.bool(forKey: Key.hasNext),
            duration: TimeInterval(store.integer(forKey: Key.durationMs)) / 1000,
            position: TimeInterval(store.integer(forKey: Key.positionMs)) / 1000,
            updatedAt: updated > 0 ? Date(timeIntervalSince1970: updated) : .distantPast)
    }

    static func loadSettings() -> WidgetUiSettings {
        let store = defaults
        var settings = WidgetUiSettings()
        settings.backgroundMode = .init(storedValue:
            store.string(forKey: Key.backgroundMode) ?? store.string(forKey: Key.backgroundModeAlt))
        if let scrim = store.object(forKey: Key.scrimOpacity) as? Double
            ?? store.object(forKey: Key.scrimOpacityAlt) as? Double {
            settings.scrimOpacity = min(1, max(0, scrim))
        }
        if let radius = store.object(forKey: Key.cornerRadius) as? Double
            ?? store.object(forKey: Key.cornerRadiusAlt) as? Double {
            settings.cornerRadius = radius
        }
        if let show = store.object(forKey: Key.showProgressBar) as? Bool
            ?? store.object(forKey: Key.showProgressBarAlt) as? Bool {
            settings.showProgressBar = show
        }
        return settings
    }

    // MARK: Commands (widget intents -> app)

    static func enqueueCommand(_ command: WidgetPlaybackCommand) {
        let store = defaults
        store.set(command.rawValue, forKey: Key.command)
        store.set(UUID().uuidString, forKey: Key.commandID)
        if command == .playPause {
            // Optimistic flip so the button reacts before the app drains it.
            store.set(!store.bool(forKey: Key.isPlaying), forKey: Key.isPlaying)
            store.set(Date().timeIntervalSince1970, forKey: Key.updatedAt)
        }
        reloadWidgets()
    }

    static func pendingCommand() -> WidgetPlaybackCommand? {
        defaults.string(forKey: Key.command).flatMap(WidgetPlaybackCommand.init(rawValue:))
    }

    /// Returns and clears the pending command. The app should call this on
    /// a short timer while running and whenever it becomes active.
    @discardableResult
    static func consumePendingCommand() -> WidgetPlaybackCommand? {
        guard let command = pendingCommand() else { return nil }
        defaults.removeObject(forKey: Key.command)
        defaults.removeObject(forKey: Key.commandID)
        return command
    }

    static func reloadWidgets() {
        WidgetCenter.shared.reloadTimelines(ofKind: OpenTuneWidget.kind)
    }
}

// MARK: - AppIntents (PlayerWidgetActions.kt)

struct PlayPauseWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Play/Pause"
    static var description = IntentDescription("Toggle OpenTune playback.")

    func perform() async throws -> some IntentResult {
        NowPlayingSharedStore.enqueueCommand(.playPause)
        return .result()
    }
}

struct NextWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Next"
    static var description = IntentDescription("Skip to the next song in OpenTune.")

    func perform() async throws -> some IntentResult {
        NowPlayingSharedStore.enqueueCommand(.next)
        return .result()
    }
}

struct PreviousWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous"
    static var description = IntentDescription("Go to the previous song in OpenTune.")

    func perform() async throws -> some IntentResult {
        NowPlayingSharedStore.enqueueCommand(.previous)
        return .result()
    }
}

// MARK: - Timeline

struct OpenTuneWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: NowPlayingSnapshot
    let settings: WidgetUiSettings
}

struct OpenTuneWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> OpenTuneWidgetEntry {
        OpenTuneWidgetEntry(date: Date(), snapshot: .placeholder, settings: WidgetUiSettings())
    }

    func getSnapshot(in context: Context,
                     completion: @escaping (OpenTuneWidgetEntry) -> Void) {
        let snapshot = context.isPreview ? NowPlayingSnapshot.placeholder
                                         : NowPlayingSharedStore.load()
        completion(OpenTuneWidgetEntry(date: Date(),
                                       snapshot: snapshot,
                                       settings: NowPlayingSharedStore.loadSettings()))
    }

    func getTimeline(in context: Context,
                     completion: @escaping (Timeline<OpenTuneWidgetEntry>) -> Void) {
        let now = Date()
        let snapshot = NowPlayingSharedStore.load()
        let settings = NowPlayingSharedStore.loadSettings()

        guard snapshot.isPlaying, snapshot.duration > 0 else {
            // Paused/idle: one entry, refresh in 15 minutes or on the next
            // save()/intent (which reloads timelines explicitly).
            let entry = OpenTuneWidgetEntry(date: now, snapshot: snapshot, settings: settings)
            completion(Timeline(entries: [entry],
                                policy: .after(now.addingTimeInterval(15 * 60))))
            return
        }

        // Playing: tick the progress bar every 15s until the song ends
        // (capped), then ask for a fresh timeline. estimatedPosition(at:)
        // extrapolates from the sampled position, so entries stay accurate
        // even if the app stops ticking.
        let remaining = max(0, snapshot.duration - snapshot.estimatedPosition(at: now))
        let tickCount = min(40, max(1, Int(remaining / 15)))
        let entries = (0...tickCount).map { tick in
            OpenTuneWidgetEntry(date: now.addingTimeInterval(TimeInterval(tick * 15)),
                                snapshot: snapshot,
                                settings: settings)
        }
        completion(Timeline(entries: entries,
                            policy: .after(now.addingTimeInterval(remaining + 5))))
    }
}

// MARK: - Views

private struct WidgetArtworkView: View {
    let snapshot: NowPlayingSnapshot
    var size: CGFloat = 64

    var body: some View {
        Group {
            if let data = snapshot.artworkData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                // ic_music_placeholder equivalent
                ZStack {
                    Color.white.opacity(0.16)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.45))
                        .foregroundStyle(WidgetTheme.accent)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: WidgetTheme.thumbnailCornerRadius))
    }
}

/// WidgetBackground + scrim layers from OpenTunePlayerWidget.kt, with the
/// same fallback cascade: BLUR -> dominant colour -> surface.
private struct WidgetBackgroundView: View {
    let snapshot: NowPlayingSnapshot
    let settings: WidgetUiSettings

    var body: some View {
        ZStack {
            switch settings.backgroundMode {
            case .blur:
                if let data = snapshot.artworkData, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 28)
                        .scaleEffect(1.4) // hide blur edge falloff
                } else {
                    dominantOrSurface
                }
            case .dominant:
                dominantOrSurface
            case .solid:
                WidgetTheme.background
            }
            Color.black.opacity(settings.scrimOpacity)
        }
    }

    @ViewBuilder
    private var dominantOrSurface: some View {
        if let argb = snapshot.dominantColorARGB {
            Color(argb: argb)
        } else {
            WidgetTheme.background
        }
    }
}

private extension Color {
    /// Android Color(Int) ARGB -> SwiftUI Color.
    init(argb: Int) {
        let a = Double((argb >> 24) & 0xFF) / 255
        let r = Double((argb >> 16) & 0xFF) / 255
        let g = Double((argb >> 8) & 0xFF) / 255
        let b = Double(argb & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a == 0 ? 1 : a)
    }
}

/// Non-interactive progress bar (Glance ProgressBar: 4pt, white fill on
/// white 28% track), plus position/duration labels on medium.
private struct WidgetProgressView: View {
    let snapshot: NowPlayingSnapshot
    let date: Date
    var showTimes: Bool = false

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.28))
                    Capsule().fill(WidgetTheme.accent)
                        .frame(width: geometry.size.width * snapshot.progress(at: date))
                }
            }
            .frame(height: 4)

            if showTimes {
                HStack {
                    Text(NowPlayingSnapshot.formatTime(snapshot.estimatedPosition(at: date)))
                    Spacer()
                    Text(snapshot.durationText)
                }
                .font(otFont(10))
                .foregroundStyle(Color.white.opacity(0.65))
            }
        }
    }
}

/// ControlButton (44pt, white 16% circle) / PlayPauseButton (52pt white
/// circle, black icon) from OpenTunePlayerWidget.kt.
private struct WidgetControlsView: View {
    let snapshot: NowPlayingSnapshot
    var showPrevious: Bool = true
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 8 : 18) {
            if showPrevious {
                Button(intent: PreviousWidgetIntent()) {
                    controlIcon("backward.fill", enabled: snapshot.hasPrevious)
                }
                .buttonStyle(.plain)
                .disabled(!snapshot.hasPrevious)
            }

            Button(intent: PlayPauseWidgetIntent()) {
                ZStack {
                    Circle().fill(Color.white)
                    Image(systemName: snapshot.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: compact ? 18 : 22, weight: .semibold))
                        .foregroundStyle(.black)
                        .offset(x: snapshot.isPlaying ? 0 : 1.5)
                }
                .frame(width: compact ? 44 : 52, height: compact ? 44 : 52)
            }
            .buttonStyle(.plain)

            Button(intent: NextWidgetIntent()) {
                controlIcon("forward.fill", enabled: snapshot.hasNext)
            }
            .buttonStyle(.plain)
            .disabled(!snapshot.hasNext)
        }
    }

    private func controlIcon(_ systemName: String, enabled: Bool) -> some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.16))
            Image(systemName: systemName)
                .font(.system(size: compact ? 14 : 17, weight: .semibold))
                .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.35))
        }
        .frame(width: compact ? 36 : 44, height: compact ? 36 : 44)
    }
}

struct OpenTuneWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: OpenTuneWidgetEntry

    private var snapshot: NowPlayingSnapshot { entry.snapshot }
    private var title: String { snapshot.title.isEmpty ? "OpenTune PC" : snapshot.title }
    private var artist: String { snapshot.artist.isEmpty ? "OpenTune" : snapshot.artist }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
            default:
                mediumView
            }
        }
        .widgetURL(URL(string: "opentune://nowplaying"))
        .containerBackground(for: .widget) {
            WidgetBackgroundView(snapshot: snapshot, settings: entry.settings)
        }
    }

    /// OpenTuneCompactWidget, adapted to the square small family:
    /// artwork + title/artist stacked, play/next controls.
    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetArtworkView(snapshot: snapshot, size: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(otFont(14, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(artist)
                    .font(otFont(12))
                    .foregroundStyle(Color.white.opacity(0.78))
                    .lineLimit(1)
            }
            if entry.settings.showProgressBar {
                WidgetProgressView(snapshot: snapshot, date: entry.date)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                WidgetControlsView(snapshot: snapshot, showPrevious: false, compact: true)
                Spacer()
            }
        }
        .padding(12)
    }

    /// OpenTunePlayerWidgetContent: artwork row, progress, centred controls.
    private var mediumView: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                WidgetArtworkView(snapshot: snapshot, size: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(otFont(16, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(artist)
                        .font(otFont(13))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            if entry.settings.showProgressBar {
                WidgetProgressView(snapshot: snapshot, date: entry.date, showTimes: true)
            }

            WidgetControlsView(snapshot: snapshot)
        }
        .padding(14)
    }
}

// MARK: - Widget definition

struct OpenTuneWidget: Widget {
    static let kind = "OpenTunePlayerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: OpenTuneWidgetProvider()) { entry in
            OpenTuneWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("OpenTune Player")
        .description("Now playing with play, pause and skip controls.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

#if WIDGET_EXTENSION
@main
struct OpenTuneWidgetBundle: WidgetBundle {
    var body: some Widget {
        OpenTuneWidget()
    }
}
#endif
