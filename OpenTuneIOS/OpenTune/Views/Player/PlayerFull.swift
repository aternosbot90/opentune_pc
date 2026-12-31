import SwiftUI
import SwiftData
import AVFoundation
import AVKit
import MediaPlayer
import CoreImage
import UIKit

// MARK: - Android -> iOS mapping (this file)
//
// ui/player/Player.kt          BottomSheetPlayer: design-style switch
//                              (V1..V8, SPOTIFY; default V4), V7PlayerBackdrop
//                              (blur height fraction 0.54, white/black),
//                              LittlePlayerContent (V5), edge-to-edge layout
//                              -> PlayerFullView + variant layouts below.
// ui/player/PlayerComponents.kt PlayerTitleSection, PlayerTopActions,
//                              StyledPlaybackSlider, PlayerTimeLabel,
//                              PlayerPlaybackControls, PlayerBackground
//                              (DEFAULT/GRADIENT/CUSTOM/BLUR/COLORING/
//                              BLUR_GRADIENT/GLOW/GLOW_ANIMATED/SPOTIFY),
//                              V8PlayerBackdrop/V8PlayerControlsContent/
//                              V8VolumeSlider, QueueCollapsedContentV8,
//                              GlassTrack, SpotifyCollapsedHeader
//                              -> OTPlayerBackdropView, OTTitleSectionView,
//                              OTTopActionsView, OTPlaybackControlsView,
//                              OTQueuePeekView.
// ui/player/Thumbnail.kt       swipe-to-change-song pager (SwipeThumbnailKey),
//                              artwork shrink while paused
//                              -> OTSwipeThumbnailView (DragGesture).
// ui/player/CanvasArtworkPlayer.kt looping muted canvas video over artwork
//                              -> OTCanvasArtworkView (AVPlayerLooper; still
//                              artwork + slow zoom when no canvas video).
// ui/player/Queue.kt           queue list, reorder, swipe-remove, tap-to-play
//                              -> OTQueueSheetView.
// ui/player/QueueComponents.kt CurrentSongHeader, SleepTimerDialog,
//                              CodecInfoRow, QueueCollapsedContentV1..V7
//                              -> OTQueuePeekView, OTSleepTimerSheet.
// ui/player/LyricsScreen.kt + ui/component/Lyrics.kt + LyricsV2.kt
//                              synced lyrics, synthesized word timings for
//                              LRC lines (word weight = length), word
//                              highlight, tap-to-seek
//                              -> OTLyricsV2View.
// ui/component/BigSeekBar.kt   10dp track, no thumb, 19 steps, 50dp height
// ui/component/PlayerSlider.kt PlayerSliderTrack / PlayerSliderColors
//                              -> OTBigSeekBarView (+ scrub time bubble).
// ui/menu/PlayerMenu.kt        radio, view artist/album, download, share/copy
//                              link, details, equalizer, tempo & pitch
//                              (presets, semitone/multiplier pitch modes),
//                              volume -> OTPlayerMenuSheet, OTTempoPitchSheet.
// playback/SleepTimer.kt       minute presets + pause-when-song-ends
//                              -> OTSleepTimerSheet (engine.setSleepTimer).
// playback/CrossfadeAudio.kt   dual-player crossfade/automix handoff:
//                              NOT possible on plain AVPlayer — needs an
//                              AVAudioEngine graph with two player nodes.
//                              Duration pref is stored + captioned in the
//                              menu (same for EQ: see EqualizerView).
//
// Look: edge-to-edge (ignoresSafeArea), PlayerHorizontalPadding 32,
// accent #ED5564, Poppins, dark #050507 — via OTTheme (App/Theme.swift).
// Everything is wired to PlayerEngine.shared; no engine changes needed.

// MARK: - Design / background styles (constants/PreferenceKeys.kt)

enum OTPlayerDesignStyle: String, CaseIterable, Identifiable {
    case v1 = "V1", v2 = "V2", v3 = "V3", v4 = "V4", v5 = "V5"
    case v6 = "V6", v7 = "V7", v8 = "V8", spotify = "SPOTIFY"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .v5: return "V5 (Little)"
        case .v7: return "V7 (Light blur)"
        case .v8: return "V8 (Apple Music)"
        case .spotify: return "Spotify"
        default: return rawValue
        }
    }
}

enum OTPlayerBackgroundStyle: String, CaseIterable, Identifiable {
    case `default` = "DEFAULT", gradient = "GRADIENT", custom = "CUSTOM"
    case blur = "BLUR", coloring = "COLORING", blurGradient = "BLUR_GRADIENT"
    case glow = "GLOW", glowAnimated = "GLOW_ANIMATED", spotify = "SPOTIFY"
    var id: String { rawValue }
    var label: String { rawValue.replacingOccurrences(of: "_", with: " ").capitalized }
}

// MARK: - Dominant colour (PlayerBackground COLORING/GRADIENT/GLOW)

/// Android extracts a palette from the artwork (Coil + Palette). iOS
/// equivalent: CIAreaAverage over the artwork bitmap.
enum OTDominantColor {
    private static var cache: [String: Color] = [:]
    private static let context = CIContext(options: [.workingColorSpace: NSNull()])

    static func color(for url: URL?) async -> Color {
        guard let url else { return OTTheme.accent }
        if let cached = cache[url.absoluteString] { return cached }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data),
              let ciImage = CIImage(image: image),
              let filter = CIFilter(name: "CIAreaAverage", parameters: [
                  kCIInputImageKey: ciImage,
                  kCIInputExtentKey: CIVector(cgRect: ciImage.extent),
              ]),
              let output = filter.outputImage else { return OTTheme.accent }
        var bitmap = [UInt8](repeating: 0, count: 4)
        context.render(output, toBitmap: &bitmap, rowBytes: 4,
                       bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)
        let color = Color(red: Double(bitmap[0]) / 255,
                          green: Double(bitmap[1]) / 255,
                          blue: Double(bitmap[2]) / 255)
        cache[url.absoluteString] = color
        return color
    }
}

// MARK: - Backdrop (PlayerBackground / V7PlayerBackdrop / V8PlayerBackdrop)

struct OTPlayerBackdropView: View {
    var song: SongItem?
    var design: OTPlayerDesignStyle
    @AppStorage("playerBackgroundStyle") private var backgroundRaw = "BLUR_GRADIENT"
    @AppStorage(PrefKey.disableBlur) private var disableBlur = false
    @AppStorage(PrefKey.blurRadius) private var blurRadius = 60.0
    @State private var dominant: Color = OTTheme.accent
    @State private var glowPhase = false

    private var style: OTPlayerBackgroundStyle {
        if design == .spotify { return .spotify }
        return OTPlayerBackgroundStyle(rawValue: backgroundRaw) ?? .blurGradient
    }

    var body: some View {
        ZStack {
            OTTheme.background
            switch style {
            case .default:
                OTTheme.background
            case .custom:
                // Android CUSTOM uses a user-picked image (playerCustomImageUri);
                // no picker is wired on iOS yet, so fall back to blurred artwork.
                blurredArtwork
            case .blur:
                blurredArtwork
            case .gradient, .spotify:
                LinearGradient(colors: [dominant.opacity(0.85), OTTheme.background],
                               startPoint: .top, endPoint: .bottom)
            case .coloring:
                dominant.opacity(0.55)
                LinearGradient(colors: [.clear, OTTheme.background],
                               startPoint: .center, endPoint: .bottom)
            case .blurGradient:
                blurredArtwork
                LinearGradient(colors: [dominant.opacity(0.35), OTTheme.background.opacity(0.92)],
                               startPoint: .top, endPoint: .bottom)
            case .glow, .glowAnimated:
                RadialGradient(
                    colors: [dominant.opacity(glowPhase && style == .glowAnimated ? 0.75 : 0.5),
                             OTTheme.background],
                    center: .top,
                    startRadius: 40,
                    endRadius: glowPhase && style == .glowAnimated ? 560 : 440)
            }
            if design == .v7 {
                // V7PlayerBackdrop: white sheet, blur over top 54% of height.
                GeometryReader { geo in
                    VStack(spacing: 0) {
                        ZStack {
                            Color.white
                            blurredArtwork
                                .opacity(0.55)
                        }
                        .frame(height: geo.size.height * 0.54)
                        Color.white
                    }
                }
            }
        }
        .ignoresSafeArea()
        .task(id: song?.thumbnailURL?.absoluteString) {
            dominant = await OTDominantColor.color(for: song?.thumbnailURL)
        }
        .onAppear {
            if style == .glowAnimated {
                withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) {
                    glowPhase = true
                }
            }
        }
    }

    private var blurredArtwork: some View {
        Color.clear
            .overlay(
                AsyncImage(url: song?.thumbnailURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        OTTheme.surfaceContainer
                    }
                }
            )
            .blur(radius: disableBlur ? 0 : max(blurRadius, 24))
            .scaleEffect(1.25)   // hide blur edge falloff, edge-to-edge
            .clipped()
    }
}

// MARK: - Canvas artwork (CanvasArtworkPlayer.kt)

/// Looping, muted canvas video (Apple Music motion artwork / Tidal canvas
/// mp4 or m3u8). When no canvas video URL is known, falls back to the still
/// artwork with a slow zoom so the Spotify-style layout still moves.
struct OTCanvasArtworkView: View {
    var song: SongItem?
    var canvasVideoURL: URL?
    var cornerRadius: CGFloat = 12
    @State private var zoomed = false

    var body: some View {
        ZStack {
            if let canvasVideoURL {
                OTLoopingVideoView(url: canvasVideoURL)
            } else {
                AsyncImage(url: song?.thumbnailURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        ZStack {
                            OTTheme.surfaceContainer
                            Image(systemName: "music.note")
                                .font(.system(size: 64))
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                        }
                    }
                }
                .scaleEffect(zoomed ? 1.08 : 1.0)
                .onAppear {
                    withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) {
                        zoomed = true
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

struct OTLoopingVideoView: UIViewRepresentable {
    var url: URL

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let item = AVPlayerItem(url: url)
        let queuePlayer = AVQueuePlayer(playerItem: item)
        queuePlayer.isMuted = true
        let looper = AVPlayerLooper(player: queuePlayer, templateItem: item)
        context.coordinator.looper = looper
        context.coordinator.player = queuePlayer
        let layer = AVPlayerLayer(player: queuePlayer)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        queuePlayer.play()
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        uiView.layer.sublayers?.first?.frame = uiView.bounds
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var player: AVQueuePlayer?
        var looper: AVPlayerLooper?
    }
}

// MARK: - Swipe thumbnail (Thumbnail.kt)

/// Horizontal pager over prev/current/next artwork. Dragging past the
/// threshold changes track (SwipeThumbnailKey, default on); the artwork
/// shrinks slightly while paused, like the Android thumbnail.
struct OTSwipeThumbnailView: View {
    @ObservedObject var player = PlayerEngine.shared
    @AppStorage("SwipeToSong") private var swipeToSong = true
    @AppStorage(PrefKey.hidePlayerThumbnail) private var hideThumbnail = false
    @AppStorage(PrefKey.thumbnailCornerRadius) private var cornerRadius = 12.0
    @AppStorage("OpenTuneCanvas") private var canvasEnabled = false
    @State private var dragOffset: CGFloat = 0

    private var previousSong: SongItem? {
        player.queue.indices.contains(player.currentIndex - 1)
            ? player.queue[player.currentIndex - 1] : nil
    }
    private var nextSong: SongItem? {
        player.queue.indices.contains(player.currentIndex + 1)
            ? player.queue[player.currentIndex + 1] : nil
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                if let previousSong {
                    artwork(previousSong, side: side)
                        .offset(x: -geo.size.width + dragOffset)
                        .opacity(0.6)
                }
                if let nextSong {
                    artwork(nextSong, side: side)
                        .offset(x: geo.size.width + dragOffset)
                        .opacity(0.6)
                }
                if let song = player.currentSong {
                    artwork(song, side: side)
                        .offset(x: dragOffset)
                        .scaleEffect(player.isPlaying ? 1.0 : 0.92)
                        .animation(.spring(response: 0.45, dampingFraction: 0.85),
                                   value: player.isPlaying)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        guard swipeToSong else { return }
                        dragOffset = value.translation.width
                    }
                    .onEnded { value in
                        guard swipeToSong else { dragOffset = 0; return }
                        let threshold: CGFloat = 64
                        if value.translation.width < -threshold, nextSong != nil {
                            Task { await player.next() }
                        } else if value.translation.width > threshold, previousSong != nil {
                            Task { await player.previous() }
                        }
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
                            dragOffset = 0
                        }
                    }
            )
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @ViewBuilder private func artwork(_ song: SongItem, side: CGFloat) -> some View {
        if hideThumbnail {
            RoundedRectangle(cornerRadius: cornerRadius)
                .fill(OTTheme.surfaceContainer)
                .frame(width: side, height: side)
                .overlay {
                    Image(systemName: "music.note")
                        .font(.system(size: min(72, side * 0.25)))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
        } else if canvasEnabled {
            OTCanvasArtworkView(song: song, cornerRadius: cornerRadius)
                .frame(width: side, height: side)
        } else {
            ArtworkView(url: song.thumbnailURL, size: side, cornerRadius: cornerRadius)
                // Soft, tight shadow only — the old radius-24/y-12 shadow
                // read as a dark box around the artwork on the blur backdrop.
                .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
        }
    }
}

// MARK: - Big seek bar (BigSeekBar.kt + PlayerSlider.kt + PlayerTimeLabel)

/// Solid 8pt track + accent fill, no thumb, 44pt touch height. While scrubbing,
/// a bubble above the track shows the target time and the ± delta, matching
/// the Android scrub readout.
struct OTBigSeekBarView: View {
    @ObservedObject var player = PlayerEngine.shared
    @State private var scrubFraction: Double?
    @State private var showRemaining = false

    private var fraction: Double {
        if let scrubFraction { return scrubFraction }
        guard player.duration > 0 else { return 0 }
        return min(max(player.currentTime / player.duration, 0), 1)
    }
    private var displayTime: TimeInterval {
        scrubFraction.map { $0 * player.duration } ?? player.currentTime
    }

    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { geo in
                let width = geo.size.width
                let filled = width * CGFloat(fraction)
                ZStack(alignment: .leading) {
                    // Solid track + solid fill. (The Android 19 step ticks
                    // rendered as a dotted line at this size, so they are
                    // intentionally not drawn.)
                    Capsule()
                        .fill(Color.white.opacity(0.22))
                        .frame(height: 8)
                    Capsule()
                        .fill(OTTheme.accent)
                        .frame(width: max(filled, 8), height: 8)
                    if scrubFraction != nil {
                        Circle()
                            .fill(OTTheme.accent)
                            .frame(width: 18, height: 18)
                            .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
                            .offset(x: filled - 9)
                        scrubBubble
                            .offset(x: min(max(filled - 44, 0), max(width - 88, 0)),
                                    y: -46)
                    }
                }
                .frame(height: 44)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            scrubFraction = min(max(value.location.x / width, 0), 1)
                        }
                        .onEnded { _ in
                            if let scrubFraction {
                                player.seek(to: scrubFraction * player.duration)
                            }
                            scrubFraction = nil
                        }
                )
            }
            .frame(height: 44)

            // PlayerTimeLabel: elapsed left, total / -remaining right (tap toggles)
            HStack {
                Text(Self.format(displayTime)).fixedSize()
                Spacer(minLength: 8)
                if let end = player.sleepTimerEnd {
                    Text(end, style: .timer).lineLimit(1)
                    Spacer(minLength: 8)
                }
                Button {
                    showRemaining.toggle()
                } label: {
                    Text(showRemaining
                         ? "-" + Self.format(max(player.duration - displayTime, 0))
                         : Self.format(player.duration))
                        .frame(minWidth: 44, minHeight: 28, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .font(.poppinsScaled(12, weight: .regular))
            .foregroundStyle(OTTheme.onSurfaceVariant)
        }
    }

    private var scrubBubble: some View {
        let delta = displayTime - player.currentTime
        return VStack(spacing: 0) {
            Text(Self.format(displayTime))
                .font(.poppinsScaled(14, weight: .semibold))
            Text((delta >= 0 ? "+" : "-") + Self.format(abs(delta)))
                .font(.poppinsScaled(11, weight: .regular))
                .foregroundStyle(OTTheme.onSurfaceVariant)
        }
        .foregroundStyle(.white)
        .frame(width: 88)
        .padding(.vertical, 6)
        .background(OTTheme.surfaceContainerHigh.opacity(0.95))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .stroke(OTTheme.outline.opacity(0.5), lineWidth: 0.5))
    }

    static func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Title section (PlayerTitleSection)

struct OTTitleSectionView: View {
    var song: SongItem?
    var darkText: Bool = false   // V7 light backdrop
    @Environment(\.modelContext) private var context
    @State private var liked = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(song?.title ?? "Nothing playing")
                        .font(.poppinsScaled(20, weight: .semibold))
                        .foregroundStyle(darkText ? .black : .white)
                        .lineLimit(1).minimumScaleFactor(0.85)
                    if song?.explicit == true {
                        Text("E")
                            .font(.poppinsScaled(10, weight: .bold))
                            .padding(.horizontal, 4)
                            .background(Color.white.opacity(0.25))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .fixedSize()
                    }
                }
                Text(song?.artistNames ?? "")
                    .font(.poppinsScaled(15, weight: .regular))
                    .foregroundStyle(darkText ? Color.black.opacity(0.65)
                                              : OTTheme.onSurfaceVariant)
                    .lineLimit(1)
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            if let song {
                Button {
                    LibraryStore.toggleLike(song: song, context: context)
                    liked.toggle()
                } label: {
                    Image(systemName: liked ? "heart.fill" : "heart")
                        .font(.system(size: 22))
                        .foregroundStyle(liked ? OTTheme.accent
                                               : (darkText ? .black : .white))
                        .otMinTapTarget()
                }
                .buttonStyle(.plain)
            }
        }
        .onChange(of: song?.id) { _, _ in liked = false }
    }
}

// MARK: - Playback controls (PlayerPlaybackControls / V8PlaybackControls)

struct OTPlaybackControlsView: View {
    @ObservedObject var player = PlayerEngine.shared
    var design: OTPlayerDesignStyle = .v4
    var darkText: Bool = false
    /// Width the row may occupy; spacing shrinks on SE instead of the
    /// 72pt play button + four 44pt targets overflowing.
    var availableWidth: CGFloat = 335

    private var foreground: Color { darkText ? .black : .white }
    private var glass: Bool { design == .v8 }
    private var spacing: CGFloat {
        let usable = availableWidth - (glass ? 36 : 0)
        return min(glass ? 18 : 26, max(6, (usable - 248) / 4))
    }

    var body: some View {
        HStack(spacing: spacing) {
            Button { player.shuffleEnabled.toggle() } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 19))
                    .foregroundStyle(player.shuffleEnabled ? OTTheme.accent
                                                           : foreground.opacity(0.75))
                    .otMinTapTarget()
            }
            Button { Task { await player.previous() } } label: {
                Image(systemName: "backward.fill").font(.system(size: 30))
                    .otMinTapTarget()
            }
            Button { player.togglePlayPause() } label: {
                ZStack {
                    Circle()
                        .fill(glass ? Color.white.opacity(0.18) : OTTheme.accent)
                        .frame(width: 72, height: 72)
                        .overlay(Circle().stroke(
                            glass ? Color.white.opacity(0.35) : .clear, lineWidth: 0.5))
                    if player.isBuffering {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(.white)
                            .offset(x: player.isPlaying ? 0 : 2)
                    }
                }
            }
            Button { Task { await player.next() } } label: {
                Image(systemName: "forward.fill").font(.system(size: 30))
                    .otMinTapTarget()
            }
            Button {
                player.repeatMode = RepeatMode(
                    rawValue: (player.repeatMode.rawValue + 1) % 3) ?? .off
            } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                    .font(.system(size: 19))
                    .foregroundStyle(player.repeatMode == .off
                                     ? foreground.opacity(0.75) : OTTheme.accent)
                    .otMinTapTarget()
            }
        }
        .foregroundStyle(foreground)
        .buttonStyle(.plain)
        .padding(.horizontal, glass ? 18 : 0)
        .padding(.vertical, glass ? 10 : 0)
        .background(glass ? AnyShapeStyle(Material.ultraThinMaterial)
                          : AnyShapeStyle(Color.clear))
        .clipShape(Capsule())
    }
}

// MARK: - Volume (V8VolumeSlider / PlayerMenu volume row)

struct OTVolumeSliderView: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: .zero)
        view.showsRouteButton = true
        view.tintColor = UIColor(red: 0xED / 255, green: 0x55 / 255,
                                 blue: 0x64 / 255, alpha: 1)
        return view
    }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}

// MARK: - Lyrics V2 (LyricsScreen.kt + LyricsV2.kt word highlight)

/// Word-level karaoke approximation: Android synthesizes word timings for
/// plain LRC lines by weighting each word by its length across the line's
/// duration (TTML lines carry real timings). Same synthesis here.
struct OTLyricsV2View: View {
    @ObservedObject var player = PlayerEngine.shared
    var horizontalPadding: CGFloat = 20
    @State private var lines: [LyricsLine] = []
    @State private var loading = false
    @State private var hinglish = false

    var body: some View {
        VStack(spacing: 8) {
            if lines.contains(where: { HinglishTransliterator.containsDevanagari($0.text) }) {
                Toggle("Hinglish", isOn: $hinglish)
                    .font(.poppinsScaled(14, weight: .regular))
                    .tint(OTTheme.accent)
                    .frame(minHeight: 44)
                    .padding(.horizontal, horizontalPadding)
            }
            if loading {
                ProgressView().tint(.white).frame(maxHeight: .infinity)
            } else if lines.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "text.quote")
                        .font(.system(size: 40))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    Text("No lyrics found")
                        .font(.poppinsScaled(16, weight: .medium))
                        .foregroundStyle(.white)
                }
                .frame(maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 18) {
                            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                                lineView(index: index, line: line)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 2)
                                    .contentShape(Rectangle())
                                    .id(line.id)
                                    .onTapGesture {
                                        if let time = line.time { player.seek(to: time) }
                                    }
                            }
                        }
                        .padding(.horizontal, horizontalPadding)
                        .padding(.vertical, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onChange(of: currentLineIndex) { _, index in
                        guard lines.indices.contains(index) else { return }
                        withAnimation(.easeInOut(duration: 0.35)) {
                            proxy.scrollTo(lines[index].id, anchor: .center)
                        }
                    }
                }
            }
        }
        .task(id: player.currentSong?.id) { await load() }
    }

    private var currentLineIndex: Int {
        var result = -1
        for (index, line) in lines.enumerated() {
            if let time = line.time, time <= player.currentTime { result = index }
        }
        return result
    }

    @ViewBuilder private func lineView(index: Int, line: LyricsLine) -> some View {
        let isCurrent = index == currentLineIndex
        let text = hinglish ? HinglishTransliterator.transliterate(line.text) : line.text
        if isCurrent, let start = line.time {
            // Word highlight: progress through the line, words weighted by length.
            let end = lines.indices.contains(index + 1)
                ? (lines[index + 1].time ?? start + 4) : start + 4
            let words = text.split(separator: " ").map(String.init)
            let totalWeight = max(words.reduce(0) { $0 + $1.count + 1 }, 1)
            let elapsed = min(max(player.currentTime - start, 0), max(end - start, 0.1))
            let sungWeight = elapsed / max(end - start, 0.1) * Double(totalWeight)
            var accumulated = 0
            let attributed = words.enumerated().reduce(into: AttributedString()) { result, pair in
                let (wordIndex, word) = pair
                var piece = AttributedString(word + (wordIndex < words.count - 1 ? " " : ""))
                let sung = Double(accumulated) < sungWeight
                piece.foregroundColor = sung ? OTTheme.accent : .white
                piece.font = .poppinsScaled(24, weight: .bold)
                result += piece
                accumulated += word.count + 1
            }
            Text(attributed)
                .lineSpacing(4)
        } else {
            Text(text.isEmpty ? "♪" : text)
                .font(.poppinsScaled(isCurrent ? 24 : 20, weight: isCurrent ? .bold : .semibold))
                .foregroundStyle(index < currentLineIndex
                                 ? Color.white.opacity(0.45) : Color.white.opacity(0.72))
                .lineSpacing(4)
        }
    }

    private func load() async {
        guard let song = player.currentSong else { lines = []; return }
        loading = true
        lines = await LyricsHelper.fetch(for: song)
        loading = false
    }
}

// MARK: - Queue peek + sheet (Queue.kt / QueueCollapsedContentV1..V8)

/// Collapsed "Up next" bar shown under the controls; tapping expands the
/// full queue sheet (Android bottom-sheet queue peek).
struct OTQueuePeekView: View {
    @ObservedObject var player = PlayerEngine.shared
    var onExpand: () -> Void

    private var nextSong: SongItem? {
        player.queue.indices.contains(player.currentIndex + 1)
            ? player.queue[player.currentIndex + 1] : nil
    }

    var body: some View {
        Button(action: onExpand) {
            HStack(spacing: 12) {
                Image(systemName: "list.bullet")
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Up next")
                        .font(.poppinsScaled(11, weight: .semibold))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    Text(nextSong.map { "\($0.title) — \($0.artistNames)" } ?? "Queue is empty")
                        .font(.poppinsScaled(13, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .layoutPriority(1)
                Spacer(minLength: 8)
                Text("\(player.queue.count)")
                    .font(.poppinsScaled(12, weight: .regular))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .fixedSize()
                Image(systemName: "chevron.up")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .fixedSize()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 56)
            .background(.ultraThinMaterial.opacity(0.7))
            .background(OTTheme.surfaceContainer.opacity(0.72))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18)
                .stroke(OTTheme.outline.opacity(0.45), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}

/// Full queue: CurrentSongHeader, reorder (drag), swipe-to-remove,
/// tap-to-play, clear, shuffle state, codec caption row.
struct OTQueueSheetView: View {
    @ObservedObject var player = PlayerEngine.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showSleepTimer = false

    var body: some View {
        NavigationStack {
            List {
                if let song = player.currentSong {
                    Section("Now playing") {
                        HStack(spacing: 12) {
                            ArtworkView(url: song.thumbnailURL, size: 56,
                                        cornerRadius: OTTheme.thumbnailCornerRadius)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title)
                                    .font(.poppinsScaled(15, weight: .semibold))
                                    .foregroundStyle(OTTheme.accent)
                                    .lineLimit(1)
                                Text(song.artistNames)
                                    .font(.poppinsScaled(13, weight: .regular))
                                    .foregroundStyle(OTTheme.onSurfaceVariant)
                                    .lineLimit(1)
                                // CodecInfoRow equivalent (format details need
                                // the stream format, not exposed by the engine)
                                Text("Queue \(player.currentIndex + 1) of \(player.queue.count)")
                                    .font(.poppinsScaled(11, weight: .regular))
                                    .foregroundStyle(OTTheme.onSurfaceVariant)
                                    .lineLimit(1)
                            }
                            .layoutPriority(1)
                            Spacer(minLength: 8)
                            Image(systemName: player.isPlaying
                                  ? "waveform" : "pause.circle")
                                .foregroundStyle(OTTheme.accent)
                        }
                        .listRowBackground(OTTheme.surfaceContainer)
                    }
                }
                Section("Up next") {
                    ForEach(Array(player.queue.enumerated()), id: \.offset) { index, song in
                        HStack(spacing: 12) {
                            ArtworkView(url: song.thumbnailURL, size: 48,
                                        cornerRadius: OTTheme.thumbnailCornerRadius)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title)
                                    .font(.poppinsScaled(14, weight: .medium))
                                    .foregroundStyle(index == player.currentIndex
                                                     ? OTTheme.accent : .white)
                                    .lineLimit(1)
                                Text(song.artistNames)
                                    .font(.poppinsScaled(12, weight: .regular))
                                    .foregroundStyle(OTTheme.onSurfaceVariant)
                                    .lineLimit(1)
                            }
                            .layoutPriority(1)
                            Spacer(minLength: 8)
                            if !song.durationText.isEmpty {
                                Text(song.durationText)
                                    .font(.poppinsScaled(12, weight: .regular))
                                    .foregroundStyle(OTTheme.onSurfaceVariant)
                                    .fixedSize()
                            }
                            Image(systemName: "line.3.horizontal")
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                                .fixedSize()
                        }
                        .padding(.vertical, 4)
                        .frame(minHeight: 56)
                        .listRowBackground(OTTheme.background)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            Task { await player.play(songs: player.queue, startIndex: index) }
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { player.removeFromQueue(at: index) }
                    }
                    .onMove { source, destination in
                        guard let from = source.first else { return }
                        player.moveInQueue(
                            from: from,
                            to: destination > from ? destination - 1 : destination)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            player.shuffleEnabled.toggle()
                        } label: {
                            Label(player.shuffleEnabled ? "Shuffle on" : "Shuffle off",
                                  systemImage: "shuffle")
                        }
                        Button { showSleepTimer = true } label: {
                            Label("Sleep timer", systemImage: "moon.zzz")
                        }
                        Button(role: .destructive) {
                            player.clearQueue()
                            dismiss()
                        } label: {
                            Label("Clear queue", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
            .sheet(isPresented: $showSleepTimer) { OTSleepTimerSheet() }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Sleep timer (SleepTimer.kt + SleepTimerDialog)

struct OTSleepTimerSheet: View {
    @ObservedObject var player = PlayerEngine.shared
    @Environment(\.dismiss) private var dismiss
    @State private var customMinutes = 30
    private let presets = [5, 10, 15, 20, 30, 45, 60, 90]

    var body: some View {
        NavigationStack {
            Form {
                if let end = player.sleepTimerEnd {
                    Section {
                        LabeledContent("Pauses in") {
                            Text(end, style: .timer)
                        }
                        Button("Cancel timer", role: .destructive) {
                            player.setSleepTimer(minutes: nil)
                            dismiss()
                        }
                    }
                }
                Section("Pause after") {
                    ForEach(presets, id: \.self) { minutes in
                        Button("\(minutes) minutes") {
                            player.setSleepTimer(minutes: minutes)
                            dismiss()
                        }
                    }
                    Stepper("Custom: \(customMinutes) min",
                            value: $customMinutes, in: 1...240)
                    Button("Set custom timer") {
                        player.setSleepTimer(minutes: customMinutes)
                        dismiss()
                    }
                }
                Section {
                    Button("End of current song") {
                        // SleepTimer.pauseWhenSongEnd: approximated by timing
                        // the pause to the remaining track length.
                        let remaining = max(player.duration - player.currentTime, 1)
                        player.setSleepTimer(
                            minutes: max(Int(ceil(remaining / 60)), 1))
                        dismiss()
                    }
                } footer: {
                    Text("End-of-song pauses when this track finishes (rounded up to the nearest minute on iOS).")
                }
            }
            .scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .navigationTitle("Sleep timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Tempo & pitch (PlayerMenu.kt tempo/pitch dialog)

struct OTTempoPitchSheet: View {
    @ObservedObject var player = PlayerEngine.shared
    @Environment(\.dismiss) private var dismiss
    @AppStorage("playerPitchSemitones") private var pitchSemitones = 0.0
    @AppStorage("playerPitchMode") private var pitchMode = "semitones"
    @State private var tempo: Double = 1.0
    private let tempoPresets: [Double] = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]
    private let pitchPresets: [Double] = [-6, -3, -1, 0, 1, 3, 6]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Tempo").font(.poppinsScaled(15, weight: .medium))
                        Spacer()
                        Text(String(format: "x%.2f", tempo))
                            .font(.poppinsScaled(15, weight: .semibold))
                    }
                    Slider(value: $tempo, in: 0.25...2.0, step: 0.05) { editing in
                        if !editing { player.setRate(Float(tempo)) }
                    }
                    .tint(OTTheme.accent)
                    .onChange(of: tempo) { _, value in
                        player.setRate(Float(value))
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(tempoPresets, id: \.self) { preset in
                                chip(String(format: "x%.2f", preset),
                                     selected: abs(tempo - preset) < 0.001) {
                                    tempo = preset
                                }
                            }
                        }
                    }
                }
                Section {
                    HStack {
                        Text("Pitch").font(.poppinsScaled(15, weight: .medium))
                        Spacer()
                        Text(pitchMode == "semitones"
                             ? String(format: "%+.0f st", pitchSemitones)
                             : String(format: "x%.3f", pow(2.0, pitchSemitones / 12)))
                            .font(.poppinsScaled(15, weight: .semibold))
                    }
                    Picker("Pitch mode", selection: $pitchMode) {
                        Text("Semitones").tag("semitones")
                        Text("Multiplier").tag("multiplier")
                    }
                    .pickerStyle(.segmented)
                    Slider(value: $pitchSemitones, in: -12...12, step: 1)
                        .tint(OTTheme.accent)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(pitchPresets, id: \.self) { preset in
                                chip(String(format: "%+.0f", preset),
                                     selected: pitchSemitones == preset) {
                                    pitchSemitones = preset
                                }
                            }
                        }
                    }
                } footer: {
                    Text("Tempo is live (AVPlayer rate). Independent pitch shift needs an AVAudioEngine time-pitch node, so the pitch value is stored but not yet audible — same limitation as crossfade/EQ.")
                }
                Section {
                    Button("Reset") {
                        tempo = 1.0
                        pitchSemitones = 0
                        player.setRate(1.0)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .navigationTitle("Tempo & pitch")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { tempo = Double(player.playbackRate) }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
    }

    private func chip(_ title: String, selected: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.poppinsScaled(13, weight: .medium))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .background(selected ? OTTheme.accent : OTTheme.surfaceContainerHigh)
                .foregroundStyle(.white)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Player menu (ui/menu/PlayerMenu.kt)

struct OTPlayerMenuSheet: View {
    var song: SongItem
    @ObservedObject var player = PlayerEngine.shared
    @ObservedObject private var downloads = DownloadManager.shared
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PrefKey.audioCrossfadeDuration) private var crossfadeSeconds = 0
    @State private var showTempoPitch = false
    @State private var showSleepTimer = false
    @State private var showAddToPlaylist = false
    @State private var showSongMenu = false
    @State private var copied = false

    private var youtubeURL: URL {
        URL(string: "https://music.youtube.com/watch?v=\(song.id)")!
    }
    private var isDownloaded: Bool { downloads.downloadedIds.contains(song.id) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        ArtworkView(url: song.thumbnailURL, size: 56,
                                    cornerRadius: OTTheme.thumbnailCornerRadius)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title)
                                .font(.poppinsScaled(16, weight: .semibold))
                                .foregroundStyle(.white).lineLimit(2)
                            Text(song.artistNames)
                                .font(.poppinsScaled(13, weight: .regular))
                                .foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
                        }
                        .layoutPriority(1)
                        Spacer(minLength: 8)
                        Button {
                            LibraryStore.toggleLike(song: song, context: context)
                        } label: {
                            Image(systemName: "heart").otMinTapTarget()
                        }
                    }
                    .listRowBackground(OTTheme.surfaceContainer)
                }
                Section {
                    Button {
                        Task { await player.playRadio(from: song) }
                        dismiss()
                    } label: { Label("Start radio", systemImage: "dot.radiowaves.left.and.right") }
                    Button { showAddToPlaylist = true } label: {
                        Label("Add to playlist", systemImage: "music.note.list")
                    }
                    if let artist = song.artists.first, let artistId = artist.id {
                        NavigationLink {
                            ArtistView(browseId: artistId, name: artist.name)
                        } label: { Label("View artist", systemImage: "person") }
                    }
                    if let album = song.album, let albumId = album.id {
                        NavigationLink {
                            AlbumView(browseId: albumId, title: album.name)
                        } label: { Label("View album", systemImage: "opticaldisc") }
                    }
                    if isDownloaded {
                        Button(role: .destructive) {
                            downloads.delete(song.id)
                        } label: { Label("Remove download", systemImage: "trash") }
                    } else if downloads.downloading[song.id] != nil {
                        Label("Downloading…", systemImage: "arrow.down.circle")
                    } else {
                        Button {
                            Task { await downloads.download(song) }
                        } label: { Label("Download", systemImage: "arrow.down.circle") }
                    }
                    ShareLink(item: youtubeURL) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        UIPasteboard.general.url = youtubeURL
                        copied = true
                    } label: {
                        Label(copied ? "Link copied" : "Copy link",
                              systemImage: "doc.on.doc")
                    }
                    Button { showSongMenu = true } label: {
                        Label("Details & more", systemImage: "info.circle")
                    }
                }
                .listRowBackground(OTTheme.background)
                Section("Playback") {
                    NavigationLink {
                        EqualizerView()
                            .background(OTTheme.background)
                    } label: { Label("Equalizer", systemImage: "slider.vertical.3") }
                    Button { showTempoPitch = true } label: {
                        HStack {
                            Label("Tempo & pitch", systemImage: "gauge.with.needle")
                            Spacer()
                            Text(String(format: "x%.2f", player.playbackRate))
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                        }
                    }
                    Button { showSleepTimer = true } label: {
                        HStack {
                            Label("Sleep timer", systemImage: "moon.zzz")
                            Spacer()
                            if let end = player.sleepTimerEnd {
                                Text(end, style: .timer)
                                    .foregroundStyle(OTTheme.onSurfaceVariant)
                            }
                        }
                    }
                    Stepper("Crossfade: \(crossfadeSeconds)s",
                            value: $crossfadeSeconds, in: 0...12)
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Volume", systemImage: "speaker.wave.2")
                        OTVolumeSliderView().frame(height: 32)
                    }
                }
                .listRowBackground(OTTheme.background)
                Section {
                    Text("Crossfade/automix (CrossfadeAudio.kt) and the equalizer need an AVAudioEngine graph with two player nodes; plain AVPlayer cannot overlap tracks. The crossfade duration is stored and will apply once the engine graph lands.")
                        .font(.poppinsScaled(12, weight: .regular))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
                .listRowBackground(OTTheme.background)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .foregroundStyle(.white)
            .navigationTitle("Now playing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .sheet(isPresented: $showTempoPitch) { OTTempoPitchSheet() }
            .sheet(isPresented: $showSleepTimer) { OTSleepTimerSheet() }
            .sheet(isPresented: $showAddToPlaylist) { AddToPlaylistView(song: song) }
            .sheet(isPresented: $showSongMenu) { SongMenuView(song: song) }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Top actions (PlayerTopActions)

struct OTTopActionsView: View {
    var design: OTPlayerDesignStyle
    var darkText: Bool = false
    var onDismiss: () -> Void
    var onMenu: () -> Void
    @AppStorage(PrefKey.playerDesignStyle) private var designRaw = "V4"
    @AppStorage("playerBackgroundStyle") private var backgroundRaw = "BLUR_GRADIENT"
    @ObservedObject var player = PlayerEngine.shared

    private var foreground: Color { darkText ? .black : .white }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onDismiss) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 18, weight: .semibold))
                    .otMinTapTarget()
            }
            Spacer(minLength: 4)
            VStack(spacing: 1) {
                Text("PLAYING FROM")
                    .font(.poppinsScaled(10, weight: .semibold))
                    .foregroundStyle(foreground.opacity(0.65))
                    .lineLimit(1)
                Text(player.currentSong?.album?.name ?? "OpenTune")
                    .font(.poppinsScaled(13, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(foreground)
            .layoutPriority(1)
            Spacer(minLength: 4)
            Menu {
                Menu("Player design") {
                    ForEach(OTPlayerDesignStyle.allCases) { style in
                        Button {
                            designRaw = style.rawValue
                        } label: {
                            Label(style.label,
                                  systemImage: design == style ? "checkmark" : "")
                        }
                    }
                }
                Menu("Background") {
                    ForEach(OTPlayerBackgroundStyle.allCases) { style in
                        Button {
                            backgroundRaw = style.rawValue
                        } label: {
                            Label(style.label,
                                  systemImage: backgroundRaw == style.rawValue
                                      ? "checkmark" : "")
                        }
                    }
                }
            } label: {
                Image(systemName: "paintpalette")
                    .font(.system(size: 17))
                    .otMinTapTarget()
            }
            Button(action: onMenu) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .otMinTapTarget()
            }
        }
        .foregroundStyle(foreground)
        .buttonStyle(.plain)
    }
}

// MARK: - Full player (BottomSheetPlayer, all design variants)

/// Edge-to-edge full player. Layout switches on the Android
/// PlayerDesignStyle preference (default V4):
/// V1-V4/V6 classic, V5 Little, V7 light blur, V8 Apple Music glass,
/// SPOTIFY canvas full-bleed. Lyrics and queue expand over the player,
/// matching the Android bottom-sheet states.
struct PlayerFullView: View {
    @ObservedObject var player = PlayerEngine.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(PrefKey.playerDesignStyle) private var designRaw = "V4"
    @State private var showLyrics = false
    @State private var showQueue = false
    @State private var showMenu = false

    private var design: OTPlayerDesignStyle {
        OTPlayerDesignStyle(rawValue: designRaw) ?? .v4
    }
    private var darkText: Bool { design == .v7 }

    var body: some View {
        // GeometryReader sits inside the safe area (only the backdrop /
        // canvas ignore it), so geo.size is the height actually available
        // for artwork + title + seek + controls. Artwork is sized from
        // that budget — previously it was width-driven (screen - 64) with
        // fixed 54/28 padding, so on SE-height phones the column overflowed
        // and title/artist/controls were clipped off the bottom.
        GeometryReader { geo in
            ZStack {
                OTPlayerBackdropView(song: player.currentSong, design: design)
                if design == .spotify {
                    spotifyLayout(geo).frame(width: geo.size.width, height: geo.size.height)
                } else if design == .v5 {
                    littleLayout(geo).frame(width: geo.size.width, height: geo.size.height)
                } else {
                    classicLayout(geo).frame(width: geo.size.width, height: geo.size.height)
                }
                if showLyrics {
                    lyricsOverlay(geo)
                }
            }
        }
        .preferredColorScheme(darkText ? .light : .dark)
        .sheet(isPresented: $showQueue) { OTQueueSheetView() }
        .sheet(isPresented: $showMenu) {
            if let song = player.currentSong {
                OTPlayerMenuSheet(song: song)
            }
        }
    }

    /// Height reserved for everything except artwork in the classic column:
    /// top actions 44 + title 52 + seek 74 + controls 72 + bottom actions
    /// 44 + queue peek 56 + spacings + top/bottom padding. Accessibility
    /// text sizes reserve more (and the ScrollView below is the backstop).
    private func classicArtworkSide(_ geo: GeometryProxy, pad: CGFloat,
                                    spacing: CGFloat) -> CGFloat {
        var reserved: CGFloat = 44 + 52 + 74 + 72 + 44 + 56 + spacing * 6 + 24
        if design == .v8 { reserved += 40 }                 // volume row
        if player.errorMessage != nil { reserved += 32 }
        if dynamicTypeSize >= .accessibility1 { reserved += 72 }
        return max(140, min(geo.size.width - pad * 2, geo.size.height - reserved))
    }

    // V1-V4, V6, V7, V8 share the classic column; V7/V8 restyle via
    // backdrop + glass controls + volume row. Landscape: artwork left,
    // title/seek/controls right.
    @ViewBuilder private func classicLayout(_ geo: GeometryProxy) -> some View {
        let landscape = geo.size.width > geo.size.height
        let pad = OTResponsive.playerPadding(width: geo.size.width,
                                             landscape: landscape)
        let spacing: CGFloat = geo.size.height < 720 ? 10 : 14
        ScrollView(showsIndicators: false) {
            VStack(spacing: spacing) {
                OTTopActionsView(design: design, darkText: darkText,
                                 onDismiss: { dismiss() },
                                 onMenu: { showMenu = true })
                if landscape {
                    HStack(alignment: .center, spacing: 20) {
                        let side = max(140, min(geo.size.height - 44 - spacing - 24,
                                                geo.size.width * 0.38))
                        OTSwipeThumbnailView()
                            .frame(width: side, height: side)
                        // Queue peek hidden in landscape (Queue button in
                        // bottomActions remains) so controls fit the height.
                        classicControls(availableWidth: geo.size.width - side - pad * 2 - 20,
                                        spacing: spacing, includeQueuePeek: false)
                    }
                } else {
                    Spacer(minLength: 0)
                    OTSwipeThumbnailView()
                        .frame(width: classicArtworkSide(geo, pad: pad, spacing: spacing),
                               height: classicArtworkSide(geo, pad: pad, spacing: spacing))
                        .padding(.horizontal, design == .v8 ? 8 : 0)
                    Spacer(minLength: 0)
                    classicControls(availableWidth: geo.size.width - pad * 2,
                                    spacing: spacing)
                }
            }
            .padding(.horizontal, pad)
            .padding(.top, 12)
            .padding(.bottom, 12)
            .frame(width: geo.size.width)
            .frame(minHeight: geo.size.height)
        }
    }

    @ViewBuilder private func classicControls(availableWidth: CGFloat,
                                              spacing: CGFloat,
                                              includeQueuePeek: Bool = true) -> some View {
        VStack(spacing: spacing) {
            OTTitleSectionView(song: player.currentSong, darkText: darkText)
            if let error = player.errorMessage {
                Text(error)
                    .font(.poppinsScaled(12, weight: .regular))
                    .foregroundStyle(OTTheme.accent)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            OTBigSeekBarView()
            OTPlaybackControlsView(design: design, darkText: darkText,
                                   availableWidth: availableWidth)
            if design == .v8 {
                HStack(spacing: 10) {
                    Image(systemName: "speaker.fill")
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    OTVolumeSliderView().frame(height: 28)
                    Image(systemName: "speaker.wave.3.fill")
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
                .frame(minHeight: 36)
            }
            bottomActions
            if includeQueuePeek {
                OTQueuePeekView { showQueue = true }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // V5 LittlePlayerContent: compact artwork row, controls below.
    @ViewBuilder private func littleLayout(_ geo: GeometryProxy) -> some View {
        let landscape = geo.size.width > geo.size.height
        let pad = OTResponsive.playerPadding(width: geo.size.width,
                                             landscape: landscape)
        let artworkSide: CGFloat = landscape ? 72 : 96
        ScrollView(showsIndicators: false) {
            VStack(spacing: landscape ? 12 : 20) {
                OTTopActionsView(design: design,
                                 onDismiss: { dismiss() },
                                 onMenu: { showMenu = true })
                Spacer(minLength: 0)
                HStack(spacing: 16) {
                    ArtworkView(url: player.currentSong?.thumbnailURL,
                                size: artworkSide,
                                cornerRadius: OTTheme.thumbnailCornerRadius)
                    OTTitleSectionView(song: player.currentSong)
                }
                OTBigSeekBarView()
                OTPlaybackControlsView(design: design,
                                       availableWidth: geo.size.width - pad * 2)
                bottomActions
                if !landscape {
                    OTQueuePeekView { showQueue = true }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, pad)
            .padding(.top, 12)
            .padding(.bottom, 12)
            .frame(width: geo.size.width)
            .frame(minHeight: geo.size.height)
        }
    }

    // SPOTIFY: canvas artwork full-bleed, gradient scrim, bottom controls.
    @ViewBuilder private func spotifyLayout(_ geo: GeometryProxy) -> some View {
        let landscape = geo.size.width > geo.size.height
        let pad = OTResponsive.playerPadding(width: geo.size.width,
                                             landscape: landscape)
        ZStack(alignment: .bottom) {
            OTCanvasArtworkView(song: player.currentSong, cornerRadius: 0)
                .ignoresSafeArea()
            LinearGradient(colors: [.clear, .black.opacity(0.55), OTTheme.background],
                           startPoint: .center, endPoint: .bottom)
                .ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: landscape ? 10 : 16) {
                    OTTopActionsView(design: design,
                                     onDismiss: { dismiss() },
                                     onMenu: { showMenu = true })
                    Spacer(minLength: 12)
                    OTTitleSectionView(song: player.currentSong)
                    OTBigSeekBarView()
                    OTPlaybackControlsView(design: design,
                                           availableWidth: geo.size.width - pad * 2)
                    bottomActions
                    if !landscape {
                        OTQueuePeekView { showQueue = true }
                    }
                }
                .padding(.horizontal, pad)
                .padding(.top, 12)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity)
                .frame(minHeight: geo.size.height)
            }
        }
    }

    private var bottomActions: some View {
        HStack(spacing: 12) {
            Button { withAnimation { showLyrics = true } } label: {
                Label("Lyrics", systemImage: "quote.bubble")
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            Button { showQueue = true } label: {
                Label("Queue", systemImage: "list.bullet")
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            Spacer(minLength: 8)
            if let song = player.currentSong {
                ShareLink(item: URL(string:
                    "https://music.youtube.com/watch?v=\(song.id)")!) {
                    Image(systemName: "square.and.arrow.up").otMinTapTarget()
                }
            }
            Button { showMenu = true } label: {
                Image(systemName: "ellipsis.circle").otMinTapTarget()
            }
        }
        .font(.poppinsScaled(13, weight: .medium))
        .foregroundStyle(darkText ? .black : .white)
        .buttonStyle(.plain)
    }

    @ViewBuilder private func lyricsOverlay(_ geo: GeometryProxy) -> some View {
        let landscape = geo.size.width > geo.size.height
        let pad = OTResponsive.playerPadding(width: geo.size.width,
                                             landscape: landscape)
        ZStack {
            OTPlayerBackdropView(song: player.currentSong, design: design)
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(player.currentSong?.title ?? "")
                            .font(.poppinsScaled(16, weight: .semibold))
                            .foregroundStyle(.white).lineLimit(1)
                        Text(player.currentSong?.artistNames ?? "")
                            .font(.poppinsScaled(13, weight: .regular))
                            .foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
                    }
                    .layoutPriority(1)
                    Spacer(minLength: 8)
                    Button { withAnimation { showLyrics = false } } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .otMinTapTarget()
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, pad)
                // Lyrics scroll takes whatever height is left; seek and
                // controls below stay pinned and visible in landscape too.
                OTLyricsV2View(horizontalPadding: pad)
                    .frame(maxHeight: .infinity)
                VStack(spacing: 8) {
                    OTBigSeekBarView()
                    OTPlaybackControlsView(design: design,
                                           availableWidth: geo.size.width - pad * 2)
                }
                .padding(.horizontal, pad)
            }
            .padding(.top, 12)
            .padding(.bottom, 12)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
