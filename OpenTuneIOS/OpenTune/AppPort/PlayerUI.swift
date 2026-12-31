// PlayerUI.swift — Batch 7A line-by-line port of ui/player/ (12 files, 12176 Kotlin lines)
//   CanvasArtworkPlayer.kt (231)   CanvasArtworkResolver.kt (172)
//   LyricsScreen.kt (901)          MiniPlayer.kt (122)
//   MiniPlayerComponents.kt (649)  PlaybackError.kt (230)
//   PlaybackErrorInfo.kt (98)      Player.kt (2348)
//   PlayerComponents.kt (4208)     Queue.kt (1014)
//   QueueComponents.kt (1309)      Thumbnail.kt (894)
// Literal replica: dp->pt 1:1, OTTheme colors (#ED5564/#050507), Poppins,
// exact alphas/timings/springs/text. Dependencies (player engine, DB, nav,
// menus, canvas providers) injected as closures/bindings/config with defaults.
// iOS-impossible items captioned inline, nothing silently skipped.
// Not compile-verified (no Xcode on this VM).

import SwiftUI
import Foundation
import AVFoundation
import AVKit
import UIKit

// MARK: - ui/player/PlayerComponents.kt (4208 lines)
// Line-by-line SwiftUI port. dp->pt 1:1, sp->pt 1:1. No imports here (parent adds
// Foundation/SwiftUI; AVFoundation allowed if canvas video is wired by parent).
// Dependencies (PlayerConnection, NavController, BottomSheetState, MenuState,
// BottomSheetPageState, ClipboardManager, Context, LocalDatabase, YouTube) are
// injected closures/config with working no-op defaults, captioned at each use site.
// Material3 typography mapped: titleLarge 22, titleMedium 16, headlineSmall 24,
// headlineMedium 28, bodyLarge 16, bodyMedium 14, labelMedium 12 medium,
// labelSmall 11 medium (explicit .copy(fontSize:) in Kotlin overrides these).
// MaterialTheme.colorScheme.error (dark) ~= #FFB4AB; secondaryContainer /
// onSecondaryContainer / tertiaryContainer / onTertiaryContainer are dynamic-color
// on Android -> OTTheme.primaryContainer / white / accent-tinted approximations.
// Media3 constants: STATE_ENDED=4, REPEAT_MODE_OFF=0, REPEAT_MODE_ONE=1,
// REPEAT_MODE_ALL=2, C.TIME_UNSET = Long.MIN_VALUE+1.

// MARK: - Injected models (models/MediaMetadata.kt, db entities, constants)

struct OTPCArtist: Identifiable, Equatable {
    var id: String? = nil
    var name: String = ""
    var thumbnailUrl: String? = nil
    var stableID: String { (id ?? "") + "|" + name }
}

struct OTPCAlbum: Equatable {
    var id: String = ""
    var title: String = ""
}

struct OTPCMedia: Equatable {
    var id: String = ""
    var title: String = ""
    var artists: [OTPCArtist] = []
    var album: OTPCAlbum? = nil
    var thumbnailUrl: String? = nil
    var duration: Int64 = 0 // seconds, as in MediaMetadata.duration
}

struct OTPCFormat: Equatable {
    var mimeType: String = ""
}

struct OTPCCanvasArtwork: Equatable {
    var animated: String? = nil
    var videoUrl: String? = nil
    var preferredAnimationUrl: String? = nil
}

/// constants/PreferenceKeys.kt PlayerDesignStyle (V1...V8, SPOTIFY).
enum OTPCPlayerDesignStyle: String, CaseIterable {
    case v1 = "V1", v2 = "V2", v3 = "V3", v4 = "V4"
    case v5 = "V5", v6 = "V6", v7 = "V7", v8 = "V8", spotify = "SPOTIFY"
}

/// constants/PreferenceKeys.kt PlayerBackgroundStyle.
enum OTPCPlayerBackgroundStyle: String, CaseIterable {
    case `default` = "DEFAULT", gradient = "GRADIENT", custom = "CUSTOM"
    case blur = "BLUR", coloring = "COLORING", blurGradient = "BLUR_GRADIENT"
    case glow = "GLOW", glowAnimated = "GLOW_ANIMATED", spotify = "SPOTIFY"
}

/// constants/PreferenceKeys.kt SliderStyle.
enum OTPCSliderStyle: String, CaseIterable {
    case standard = "Standard", wavy = "Wavy", thick = "Thick"
    case circular = "Circular", simple = "Simple"
}

/// All PlayerConnection / NavController / sheet / menu / clipboard / share effects.
struct OTPCActions {
    var togglePlayPause: () -> Void = {}
    var seekToStartAndPlay: () -> Void = {} // player.seekTo(0,0); playWhenReady=true
    var seekToPrevious: () -> Void = {}
    var seekToNext: () -> Void = {}
    var toggleLike: () -> Void = {}
    var toggleShuffle: () -> Void = {} // player.shuffleModeEnabled = !shuffleModeEnabled
    var toggleRepeatMode: () -> Void = {}
    var navigateAlbum: (String) -> Void = { _ in } // navController.navigate("album/<id>") + state.snapTo(collapsedBound)
    var navigateArtist: (String) -> Void = { _ in } // navController.navigate("artist/<id>") + state.collapseSoft()
    var showPlayerMenu: () -> Void = {} // menuState.show { PlayerMenu(...) }
    var showMediaInfo: (String) -> Void = { _ in } // bottomSheetPageState.show { ShowMediaInfo(id) }
    var shareText: (String) -> Void = { _ in } // Intent.ACTION_SEND text/plain chooser
    var copyText: (String, String) -> Void = { _, _ in } // ClipData.newPlainText(label, text); parent wires UIPasteboard
    var fetchArtistAvatar: (String, String?) async -> String? = { _, current in current } // DB artist() then YouTube.artist() + DB update
    init() {}
}

// MARK: - Small utilities (utils/StringUtils.kt makeTimeString, ui/utils/highRes)

enum OTPCUtils {
    static let timeUnset: Int64 = Int64.min + 1 // C.TIME_UNSET
    static let stateEnded = 4 // Player.STATE_ENDED
    static let repeatOff = 0, repeatOne = 1, repeatAll = 2

    /// makeTimeString verbatim, incl. epoch-millis heuristic (>1e12 -> date).
    static func makeTimeString(_ duration: Int64?) -> String {
        guard let duration, duration >= 0 else { return "" }
        if duration > 1_000_000_000_000 {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd HH:mm:ss"
            f.timeZone = .current
            return f.string(from: Date(timeIntervalSince1970: Double(duration) / 1000))
        }
        var sec = duration / 1000
        let day = sec / 86400; sec %= 86400
        let hour = sec / 3600; sec %= 3600
        let minute = sec / 60; sec %= 60
        if day > 0 { return "\(day)d \(hour)h \(minute)m \(sec)s" }
        if hour > 0 { return "\(hour)h \(minute)m \(sec)s" }
        return String(format: "%d:%02d", minute, sec) // minute>0 and else branch identical in Kotlin
    }

    /// String.highRes(): request a larger YouTube thumbnail. Approximation:
    /// rewrites =wNNN-hNNN / =sNNN sizing suffixes to 1200px; other URLs unchanged.
    static func highRes(_ url: String?) -> String? {
        guard var url else { return nil }
        if let r = url.range(of: #"=w\d+-h\d+[^/]*$"#, options: .regularExpression) {
            url.replaceSubrange(r, with: "=w1200-h1200-l90-rj")
        } else if let r = url.range(of: #"=s\d+[^/]*$"#, options: .regularExpression) {
            url.replaceSubrange(r, with: "=s1200")
        }
        return url
    }

    /// ResponsiveLayoutUtils.calculateControlButtonSize: (width/6).coerceIn(48, 80).
    static func controlButtonSize(_ width: CGFloat) -> CGFloat {
        min(max(width / 6, 48), 80)
    }

    /// FormatEntity codec label used by V7/V8 centerContent.
    static func codecLabel(_ mimeType: String) -> String {
        let codec = (mimeType.split(separator: "/").last.map(String.init) ?? mimeType).uppercased()
        if codec.contains("FLAC") || codec.contains("ALAC") { return "Lossless" }
        if codec.contains("OPUS") { return codec }
        if codec.contains("AAC") { return codec }
        if codec.contains("MP4A") { return "AAC" }
        if codec.contains("VORBIS") { return "Vorbis" }
        return codec
    }
}

/// ui/theme/PlayerBackgroundColorUtils.kt (HSV comfort/darken + gradient stops).
enum OTPCColorUtils {
    static func rgba(_ c: Color) -> (r: Double, g: Double, b: Double, a: Double) {
        let r = c.resolve(in: EnvironmentValues())
        return (Double(r.red), Double(r.green), Double(r.blue), Double(r.opacity))
    }
    static func hsv(_ c: Color) -> (h: Double, s: Double, v: Double, a: Double) {
        let (r, g, b, a) = rgba(c)
        let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
        var h = 0.0
        if d > 0 {
            if mx == r { h = (g - b) / d + (g < b ? 6 : 0) }
            else if mx == g { h = (b - r) / d + 2 }
            else { h = (r - g) / d + 4 }
            h /= 6
        }
        return (h, mx == 0 ? 0 : d / mx, mx, a)
    }
    static func fromHSV(h: Double, s: Double, v: Double, a: Double = 1) -> Color {
        Color(hue: h, saturation: s, brightness: v, opacity: a)
    }
    static func alpha(_ c: Color, _ a: Double) -> Color { // Color.copy(alpha:)
        let (r, g, b, _) = rgba(c)
        return Color(red: r, green: g, blue: b, opacity: a)
    }
    static func lerp(_ x: Color, _ y: Color, _ f: Double) -> Color {
        let a = rgba(x), b = rgba(y)
        return Color(red: a.r + (b.r - a.r) * f, green: a.g + (b.g - a.g) * f,
                     blue: a.b + (b.b - a.b) * f, opacity: a.a + (b.a - a.a) * f)
    }
    static func ensureComfortable(_ c: Color, minBrightness: Double = 0.15,
                                  maxBrightness: Double = 0.58, minSaturation: Double = 0.32) -> Color {
        var t = hsv(c)
        t.s = max(t.s, minSaturation)
        t.v = min(max(t.v, minBrightness), maxBrightness)
        return fromHSV(h: t.h, s: t.s, v: t.v, a: t.a)
    }
    static func darken(_ c: Color, _ factor: Double) -> Color {
        var t = hsv(c); t.v = max(t.v * factor, 0)
        return fromHSV(h: t.h, s: t.s, v: t.v, a: t.a)
    }
    static func stops(_ pairs: [(Double, Color)]) -> [Gradient.Stop] {
        pairs.map { Gradient.Stop(color: $0.1, location: $0.0) }
    }
    static func coloringStops(_ base: Color) -> [Gradient.Stop] {
        let comfortable = ensureComfortable(base, minBrightness: 0.18, maxBrightness: 0.5)
        return stops([(0, alpha(comfortable, 0.97)), (0.4, alpha(darken(comfortable, 0.82), 0.94)),
                      (0.75, alpha(darken(comfortable, 0.6), 0.92)), (1, Color.black.opacity(0.88))])
    }
    static func blurOverlayStops(_ colors: [Color]) -> [Gradient.Stop] {
        if colors.isEmpty { // defaultBlurOverlayStops()
            return stops([(0, Color.black.opacity(0.35)), (0.5, Color.black.opacity(0.25)),
                          (1, Color.black.opacity(0.45))])
        }
        let c = colors.map { ensureComfortable($0) }
        let first = c[0], second = c.count > 1 ? c[1] : first, third = c.count > 2 ? c[2] : second
        return stops([(0, alpha(first, 0.45)), (0.4, alpha(lerp(first, second, 0.5), 0.38)),
                      (0.75, alpha(lerp(second, third, 0.55), 0.35)), (1, alpha(third, 0.50))])
    }
    static func blurGradientStops(_ colors: [Color]) -> [Gradient.Stop] {
        if colors.isEmpty { return stops([(0, .clear), (1, .clear)]) }
        let c = colors.map { ensureComfortable($0) }
        let first = c[0], second = c.count > 1 ? c[1] : first, third = c.count > 2 ? c[2] : second
        return stops([(0, alpha(first, 0.55)), (0.2, alpha(lerp(first, second, 0.3), 0.48)),
                      (0.5, alpha(second, 0.42)), (0.8, alpha(lerp(second, third, 0.6), 0.38)),
                      (1, alpha(third, 0.35))])
    }
    static let error = Color(red: 1, green: 0xB4 / 255, blue: 0xAB / 255) // colorScheme.error
    static let spotifyGreen = Color(red: 0x1D / 255, green: 0xB9 / 255, blue: 0x54 / 255) // 0xFF1DB954
}

// MARK: - Primitives: icon, press (collectIsPressedAsState), marquee, artwork, toast

/// SF Symbol closest to each R.drawable (drawable name kept in call-site comments).
struct OTPCIcon: View {
    var systemName: String
    var size: CGFloat
    var color: Color
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.82, weight: .medium))
            .foregroundStyle(color)
            .frame(width: size, height: size)
    }
}

/// clickable(interactionSource, indication=null) + collectIsPressedAsState().
/// Content receives pressed; caller applies the Kotlin spring/scale/size targets.
struct OTPCPress<Content: View>: View {
    var enabled: Bool = true
    var action: () -> Void
    @ViewBuilder var content: (Bool) -> Content
    @State private var pressed = false
    var body: some View {
        content(pressed)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if enabled { pressed = true } }
                .onEnded { _ in
                    let was = pressed; pressed = false
                    if enabled && was { action() }
                })
    }
}

struct OTPCWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Modifier.basicMarquee(): scrolls only when text overflows, else static ellipsis-free.
struct OTPCMarqueeText: View {
    var text: String
    var font: Font
    var color: Color
    var height: CGFloat
    @State private var textWidth: CGFloat = 0
    @State private var animate = false
    var body: some View {
        GeometryReader { geo in
            let overflow = textWidth > geo.size.width && geo.size.width > 0
            HStack(spacing: 32) {
                label
                if overflow { label }
            }
            .offset(x: overflow && animate ? -(textWidth + 32) : 0)
            .frame(width: geo.size.width, height: height, alignment: .leading)
            .clipped()
            .onAppear { restart(overflow) }
            .onChange(of: overflow) { _, v in restart(v) }
            .onChange(of: text) { _, _ in restart(overflow) }
        }
        .frame(height: height)
    }
    private var label: some View {
        Text(text).font(font).foregroundStyle(color).lineLimit(1).fixedSize()
            .background(GeometryReader { g in
                Color.clear.preference(key: OTPCWidthKey.self, value: g.size.width)
            })
            .onPreferenceChange(OTPCWidthKey.self) { textWidth = $0 }
    }
    private func restart(_ overflow: Bool) {
        animate = false
        guard overflow else { return }
        // basicMarquee default velocity ~30dp/s after initial delay.
        let duration = Double(textWidth + 32) / 30
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation(.linear(duration: duration).repeatForever(autoreverses: false)) { animate = true }
        }
    }
}

/// coil AsyncImage(contentScale=Crop). Placeholder = surfaceContainer + note.
struct OTPCArtwork: View {
    var url: String?
    var cornerRadius: CGFloat = 0
    var body: some View {
        GeometryReader { geo in
            Group {
                if let s = url, let u = URL(string: s) {
                    AsyncImage(url: u) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else { placeholder }
                    }
                } else { placeholder }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
    private var placeholder: some View {
        ZStack {
            OTTheme.surfaceContainer
            Image(systemName: "music.note").foregroundStyle(OTTheme.onSurfaceVariant)
        }
    }
}

/// Toast.makeText(..., LENGTH_SHORT) approximation: bottom capsule, auto-dismiss.
struct OTPCToast: ViewModifier {
    @Binding var message: String?
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let message {
                Text(message).font(.poppins(13)).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.black.opacity(0.85), in: Capsule())
                    .padding(.bottom, 48)
                    .transition(.opacity)
                    .task(id: message) {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        self.message = nil
                    }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: message)
    }
}

/// CircularWavyProgressIndicator (Material3 Expressive) -> wavy ring approximation.
struct OTPCWavyProgress: View {
    var size: CGFloat
    var color: Color
    @State private var spin = false
    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.25), lineWidth: 3)
            Circle().trim(from: 0, to: 0.72)
                .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(spin ? 360 : 0))
        }
        .frame(width: size, height: size)
        .onAppear { withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { spin = true } }
    }
}

/// Asymmetric RoundedCornerShape(topStart/bottomStart/topEnd/bottomEnd).
struct OTPCUnevenRounded: Shape {
    var topStart: CGFloat, bottomStart: CGFloat, topEnd: CGFloat, bottomEnd: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + topStart, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - topEnd, y: rect.minY))
        p.addArc(center: CGPoint(x: rect.maxX - topEnd, y: rect.minY + topEnd),
                 radius: topEnd, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - bottomEnd))
        p.addArc(center: CGPoint(x: rect.maxX - bottomEnd, y: rect.maxY - bottomEnd),
                 radius: bottomEnd, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + bottomStart, y: rect.maxY))
        p.addArc(center: CGPoint(x: rect.minX + bottomStart, y: rect.maxY - bottomStart),
                 radius: bottomStart, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + topStart))
        p.addArc(center: CGPoint(x: rect.minX + topStart, y: rect.minY + topStart),
                 radius: topStart, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

// MARK: - PlayerTitleSection (lines 150-261)

struct OTPCPlayerTitleSection: View {
    var mediaMetadata: OTPCMedia
    var textBackgroundColor: Color
    var actions: OTPCActions = OTPCActions()
    @State private var toast: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // AnimatedContent(title, fadeIn togetherWith fadeOut) + basicMarquee +
            // combinedClickable: click -> album, long-press -> copy "Copied Title".
            OTPCMarqueeText(text: mediaMetadata.title,
                            font: .poppins(22, weight: .bold), // titleLarge + Bold
                            color: textBackgroundColor, height: 28)
                .id(mediaMetadata.title)
                .transition(.opacity)
                .animation(.easeInOut, value: mediaMetadata.title)
                .contentShape(Rectangle())
                .onTapGesture {
                    if let album = mediaMetadata.album {
                        actions.navigateAlbum(album.id) // state.snapTo(collapsedBound) inside
                    }
                }
                .onLongPressGesture {
                    actions.copyText("Copied Title", mediaMetadata.title)
                    toast = "Copied Title"
                }

            Spacer().frame(height: 6)

            // Annotated artist string: each artist span 16sp, ", " separators,
            // tap resolved by TextLayoutResult.getOffsetForPosition -> artist id.
            // iOS: per-artist tap targets give the same routing; long-press copies
            // the full annotated string ("Copied Artist").
            HStack(spacing: 0) {
                ForEach(Array(mediaMetadata.artists.enumerated()), id: \.offset) { index, artist in
                    Text(artist.name + (index != mediaMetadata.artists.count - 1 ? ", " : ""))
                        .font(.poppins(16)) // SpanStyle fontSize 16.sp over titleMedium
                        .foregroundStyle(textBackgroundColor)
                        .lineLimit(1)
                        .onTapGesture {
                            if let id = artist.id, !id.isEmpty { actions.navigateArtist(id) }
                        }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 12)
            .clipped() // basicMarquee container (Box fillMaxWidth, end padding 12)
            .contentShape(Rectangle())
            .onLongPressGesture {
                actions.copyText("Copied Artist",
                                 mediaMetadata.artists.map(\.name).joined(separator: ", "))
                toast = "Copied Artist"
            }
        }
        .modifier(OTPCToast(message: $toast))
    }
}

// MARK: - PlayerTopActions (lines 263-786): V1-V8, else -> {} (SPOTIFY empty)

struct OTPCPlayerTopActions: View {
    var mediaMetadata: OTPCMedia
    var playerDesignStyle: OTPCPlayerDesignStyle
    var textButtonColor: Color
    var iconButtonColor: Color
    var textBackgroundColor: Color
    var actions: OTPCActions = OTPCActions()
    var currentSongLiked: Bool
    var isLocalSong: Bool = false

    private func share() { // Intent ACTION_SEND, chooser
        actions.shareText("https://music.youtube.com/watch?v=\(mediaMetadata.id)")
    }
    private func menu() { actions.showPlayerMenu() } // PlayerMenu + ShowMediaInfo wired by parent

    var body: some View {
        switch playerDesignStyle {
        case .v2: v2
        case .v3, .v5: v3v5
        case .v4: v4
        case .v1: v1
        case .v6: v6
        case .v7: v7v8(filled: "heart.fill", outline: "heart") // favorite / favorite_border
        case .v8: v7v8(filled: "heart.fill", outline: "heart") // favorite_filled / favorite_outline
        case .spotify: EmptyView() // else -> {}
        }
    }

    // V2: 42dp asymmetric pills (share 50/50/10/10, fav 10/10/50/50), gap 12, icon 24.
    private var v2: some View {
        HStack(spacing: 12) {
            if !isLocalSong {
                Button(action: share) {
                    OTPCIcon(systemName: "square.and.arrow.up", size: 24, color: iconButtonColor) // R.drawable.share
                        .frame(width: 42, height: 42)
                        .background(textButtonColor)
                        .clipShape(OTPCUnevenRounded(topStart: 50, bottomStart: 50, topEnd: 10, bottomEnd: 10))
                }.buttonStyle(.plain)
            }
            Button(action: actions.toggleLike) {
                OTPCIcon(systemName: currentSongLiked ? "heart.fill" : "heart", size: 24, color: iconButtonColor) // favorite[_border]
                    .frame(width: 42, height: 42)
                    .background(textButtonColor)
                    .clipShape(OTPCUnevenRounded(topStart: 10, bottomStart: 10, topEnd: 50, bottomEnd: 50))
            }.buttonStyle(.plain)
        }
    }

    // V3/V5: 36dp, radius 12, no background, gap 6, icon 20, tint alpha 0.7 / error 0.9.
    private var v3v5: some View {
        HStack(spacing: 6) {
            if !isLocalSong {
                Button(action: share) {
                    OTPCIcon(systemName: "square.and.arrow.up", size: 20,
                             color: textBackgroundColor.opacity(0.7)) // R.drawable.share
                        .frame(width: 36, height: 36)
                }.buttonStyle(.plain)
            }
            Button(action: actions.toggleLike) {
                OTPCIcon(systemName: currentSongLiked ? "heart.fill" : "heart", size: 20,
                         color: currentSongLiked ? OTPCColorUtils.error.opacity(0.9)
                                                  : textBackgroundColor.opacity(0.7))
                    .frame(width: 36, height: 36)
            }.buttonStyle(.plain)
        }
    }

    // V4: 44dp glass cards radius 14, bg alpha 0.12 (liked error 0.25), gap 10, icon 22.
    private var v4: some View {
        HStack(spacing: 10) {
            if !isLocalSong {
                v4Card(icon: "square.and.arrow.up", tint: textBackgroundColor, // share
                       bg: textBackgroundColor.opacity(0.12), action: share)
            }
            v4Card(icon: currentSongLiked ? "heart.fill" : "heart",
                   tint: currentSongLiked ? OTPCColorUtils.error : textBackgroundColor,
                   bg: currentSongLiked ? OTPCColorUtils.error.opacity(0.25)
                                         : textBackgroundColor.opacity(0.12),
                   action: actions.toggleLike)
            v4Card(icon: "ellipsis", tint: textBackgroundColor, // R.drawable.more_horiz
                   bg: textBackgroundColor.opacity(0.12), action: menu)
        }
    }
    private func v4Card(icon: String, tint: Color, bg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            OTPCIcon(systemName: icon, size: 22, color: tint)
                .frame(width: 44, height: 44)
                .background(bg, in: RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain)
    }

    // V1: share + menu only (no like), 40dp radius 24 textButtonColor, Spacer 12.
    // Quirk: Spacer(12) renders even when isLocalSong hides share.
    private var v1: some View {
        HStack(spacing: 0) {
            if !isLocalSong {
                Button(action: share) {
                    OTPCIcon(systemName: "square.and.arrow.up", size: 24, color: iconButtonColor) // share
                        .frame(width: 40, height: 40)
                        .background(textButtonColor, in: RoundedRectangle(cornerRadius: 24))
                }.buttonStyle(.plain)
            }
            Spacer().frame(width: 12)
            Button(action: menu) {
                // more_horiz Image has no explicit size in Kotlin (intrinsic 24).
                OTPCIcon(systemName: "ellipsis", size: 24, color: iconButtonColor)
                    .frame(width: 40, height: 40)
                    .background(textButtonColor, in: RoundedRectangle(cornerRadius: 24))
            }.buttonStyle(.plain)
        }
    }

    // V6: 42dp, share 50/50/6/6, like circle, menu 6/6/50/50, bg 0.12 (liked error 0.18), gap 8, icon 20.
    private var v6: some View {
        HStack(spacing: 8) {
            if !isLocalSong {
                Button(action: share) {
                    OTPCIcon(systemName: "square.and.arrow.up", size: 20, color: textBackgroundColor) // share
                        .frame(width: 42, height: 42)
                        .background(textBackgroundColor.opacity(0.12))
                        .clipShape(OTPCUnevenRounded(topStart: 50, bottomStart: 50, topEnd: 6, bottomEnd: 6))
                }.buttonStyle(.plain)
            }
            Button(action: actions.toggleLike) {
                OTPCIcon(systemName: currentSongLiked ? "heart.fill" : "heart", size: 20,
                         color: currentSongLiked ? OTPCColorUtils.error : textBackgroundColor)
                    .frame(width: 42, height: 42)
                    .background(currentSongLiked ? OTPCColorUtils.error.opacity(0.18)
                                                  : textBackgroundColor.opacity(0.12), in: Circle())
            }.buttonStyle(.plain)
            Button(action: menu) {
                OTPCIcon(systemName: "ellipsis", size: 20, color: textBackgroundColor) // more_horiz
                    .frame(width: 42, height: 42)
                    .background(textBackgroundColor.opacity(0.12))
                    .clipShape(OTPCUnevenRounded(topStart: 6, bottomStart: 6, topEnd: 50, bottomEnd: 50))
            }.buttonStyle(.plain)
        }
    }

    // V7/V8: like + menu circles 42dp, gap 10; liked bg alpha 0.2, icon 22 alpha 1/0.7;
    // menu icon 24 alpha 0.7. No share button in either style.
    private func v7v8(filled: String, outline: String) -> some View {
        HStack(spacing: 10) {
            Button(action: actions.toggleLike) {
                OTPCIcon(systemName: currentSongLiked ? filled : outline, size: 22,
                         color: textBackgroundColor.opacity(currentSongLiked ? 1 : 0.7))
                    .frame(width: 42, height: 42)
                    .background(currentSongLiked ? textBackgroundColor.opacity(0.2) : Color.clear,
                                in: Circle())
            }.buttonStyle(.plain)
            Button(action: menu) {
                OTPCIcon(systemName: "ellipsis", size: 24, color: textBackgroundColor.opacity(0.7)) // more_horiz
                    .frame(width: 42, height: 42)
            }.buttonStyle(.plain)
        }
    }
}

// MARK: - PlayerSlider / StyledPlaybackSlider (lines 788-907)
// PlayerSliderColors: active=activeColor, inactive=white alpha (Config alphas
// approximated 0.15 standard/wavy/circular/simple, 0.20 thick), wavy thumb transparent.

struct OTPCPlayerSlider: View {
    var sliderStyle: OTPCSliderStyle
    var sliderPosition: Int64?
    var position: Int64
    var duration: Int64
    var isPlaying: Bool
    var textButtonColor: Color
    var onValueChange: (Int64) -> Void
    var onValueChangeFinished: () -> Void

    var body: some View {
        let safeDuration = duration <= 0 ? Float(0) : Float(duration)
        let safeValue = min(max(Float(sliderPosition ?? position), 0), max(0, safeDuration))
        OTPCStyledPlaybackSlider(
            sliderStyle: sliderStyle, value: safeValue,
            valueRange: 0...max(1, safeDuration),
            onValueChange: { onValueChange(Int64($0)) },
            onValueChangeFinished: onValueChangeFinished,
            activeColor: textButtonColor, isPlaying: isPlaying)
            .padding(.horizontal, OTTheme.playerHorizontalPadding) // PlayerHorizontalPadding 32
    }
}

struct OTPCStyledPlaybackSlider: View {
    var sliderStyle: OTPCSliderStyle
    var value: Float
    var valueRange: ClosedRange<Float>
    var onValueChange: (Float) -> Void
    var onValueChangeFinished: () -> Void
    var activeColor: Color
    var isPlaying: Bool
    @State private var dragging = false

    private var fraction: CGFloat {
        let span = valueRange.upperBound - valueRange.lowerBound
        guard span > 0 else { return 0 }
        return CGFloat(min(max((value - valueRange.lowerBound) / span, 0), 1))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                track(width: geo.size.width)
                thumb(width: geo.size.width)
            }
            .frame(width: geo.size.width, height: 48)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    dragging = true
                    let f = min(max(g.location.x / max(geo.size.width, 1), 0), 1)
                    onValueChange(valueRange.lowerBound + Float(f) * (valueRange.upperBound - valueRange.lowerBound))
                }
                .onEnded { _ in dragging = false; onValueChangeFinished() })
        }
        .frame(height: 48) // Material3 Slider touch height
    }

    @ViewBuilder private func track(width: CGFloat) -> some View {
        switch sliderStyle {
        case .standard:
            // M3 Slider default track 4dp, thumb visible.
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.15)).frame(height: 4)
                Capsule().fill(activeColor).frame(width: width * fraction, height: 4)
            }
        case .wavy, .circular:
            // SquigglySlider: amplitude 2dp playing / 0 paused, strokeWidth 6dp.
            // Quirk: Circular is literally the same SquigglySlider as Wavy.
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.15)).frame(height: 4)
                OTPCWavyPath(fraction: fraction, amplitude: isPlaying ? 2 : 0)
                    .stroke(activeColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(height: 12)
                    .animation(.easeInOut(duration: 0.3), value: isPlaying)
            }
        case .thick:
            // PlayerSliderTrack trackHeight 12dp, thumb Spacer(0dp).
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.20)).frame(height: 12)
                Capsule().fill(activeColor).frame(width: width * fraction, height: 12)
            }
        case .simple:
            // PlayerSliderTrack trackHeight 3dp, thumb Spacer(0dp).
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.15)).frame(height: 3)
                Capsule().fill(activeColor).frame(width: width * fraction, height: 3)
            }
        }
    }

    @ViewBuilder private func thumb(width: CGFloat) -> some View {
        switch sliderStyle {
        case .standard:
            Circle().fill(activeColor).frame(width: 20, height: 20)
                .offset(x: width * fraction - 10)
        case .wavy, .circular:
            Color.clear.frame(width: 0, height: 0) // thumbColor Transparent
        case .thick, .simple:
            Color.clear.frame(width: 0, height: 0) // thumb = Spacer(0.dp)
        }
    }
}

/// Squiggly active track: sine wave, wavelength ~28pt (SquigglySlider default).
struct OTPCWavyPath: Shape {
    var fraction: CGFloat
    var amplitude: CGFloat
    var animatableData: CGFloat {
        get { amplitude } set { amplitude = newValue }
    }
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let endX = rect.width * fraction
        let midY = rect.midY
        p.move(to: CGPoint(x: 0, y: midY))
        var x: CGFloat = 0
        while x <= endX {
            let y = midY + amplitude * sin(x / 28 * 2 * .pi)
            p.addLine(to: CGPoint(x: x, y: y))
            x += 2
        }
        return p
    }
}

// MARK: - PlayerTimeLabel (lines 909-958)

struct OTPCPlayerTimeLabel<Center: View>: View {
    var sliderPosition: Int64?
    var position: Int64
    var duration: Int64
    var textBackgroundColor: Color
    var showRemainingTime: Bool = false
    var centerContent: (() -> Center)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(OTPCUtils.makeTimeString(sliderPosition ?? position))
                .font(.poppins(12, weight: .medium)) // labelMedium
                .foregroundStyle(textBackgroundColor).lineLimit(1)
            Spacer()
            if let centerContent { centerContent() }
            Spacer()
            Text(duration != OTPCUtils.timeUnset
                 ? (showRemainingTime
                    ? "-\(OTPCUtils.makeTimeString(max(duration - (sliderPosition ?? position), 0)))"
                    : OTPCUtils.makeTimeString(duration))
                 : "")
                .font(.poppins(12, weight: .medium))
                .foregroundStyle(textBackgroundColor).lineLimit(1)
        }
        .padding(.horizontal, OTTheme.playerHorizontalPadding + 4)
    }
}

extension OTPCPlayerTimeLabel where Center == EmptyView {
    init(sliderPosition: Int64?, position: Int64, duration: Int64,
         textBackgroundColor: Color, showRemainingTime: Bool = false) {
        self.init(sliderPosition: sliderPosition, position: position, duration: duration,
                  textBackgroundColor: textBackgroundColor,
                  showRemainingTime: showRemainingTime, centerContent: nil)
    }
}

/// V7/V8 format badge (graphic_eq 14dp, labelSmall, surface alpha 0.12, radius 4,
/// padding h8 v3, gap 4, tint alpha 0.8).
struct OTPCFormatBadge: View {
    var format: OTPCFormat
    var textBackgroundColor: Color
    var body: some View {
        HStack(spacing: 4) {
            OTPCIcon(systemName: "waveform", size: 14, color: textBackgroundColor.opacity(0.8)) // R.drawable.graphic_eq
            Text(OTPCUtils.codecLabel(format.mimeType))
                .font(.poppins(11, weight: .medium)) // labelSmall
                .foregroundStyle(textBackgroundColor.opacity(0.8))
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(textBackgroundColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
    }
}

// MARK: - PlayerPlaybackControls (lines 960-2161): V1-V8 + else fallback
// Springs: DampingRatioLowBouncy=0.75/StiffnessLow=200, MediumBouncy=0.5/StiffnessMedium=1500
// -> SwiftUI spring(response:dampingFraction:) approximations noted per style.

struct OTPCPlayerPlaybackControls: View {
    var playerDesignStyle: OTPCPlayerDesignStyle
    var playbackState: Int
    var isPlaying: Bool
    var isLoading: Bool
    var repeatMode: Int
    var canSkipPrevious: Bool
    var canSkipNext: Bool
    var textButtonColor: Color
    var iconButtonColor: Color
    var textBackgroundColor: Color
    var icBackgroundColor: Color
    var playPauseRoundness: CGFloat
    var actions: OTPCActions = OTPCActions()
    var shuffleModeEnabled: Bool = false // playerConnection.shuffleModeEnabled StateFlow
    var currentSongLiked: Bool

    private var ended: Bool { playbackState == OTPCUtils.stateEnded }
    private var playIcon: String { ended ? "arrow.counterclockwise" : (isPlaying ? "pause.fill" : "play.fill") } // replay/pause/play
    private func playPause() { ended ? actions.seekToStartAndPlay() : actions.togglePlayPause() }
    private var repeatIcon: String { repeatMode == OTPCUtils.repeatOne ? "repeat.1" : "repeat" } // repeat_one/repeat

    var body: some View {
        switch playerDesignStyle {
        case .v2: v2
        case .v3: v3
        case .v4: v4
        case .v1, .v5: v1v5
        case .v6: v6
        case .v7: v7
        default: fallback // V8 + SPOTIFY: "Default/fallback para V8 y futuros estilos"
        }
    }

    // V2: weighted pills, radius 32, gaps 16, max width 540. Press grows weight:
    // play 1.2->1.6, side 0.7->0.9, spring LowBouncy/StiffnessLow.
    private var v2: some View {
        GeometryReader { geo in
            let playH = OTPCUtils.controlButtonSize(geo.size.width)
            let sideH = playH * 0.8
            OTPCV2Row(playH: playH, sideH: sideH,
                      canSkipPrevious: canSkipPrevious, canSkipNext: canSkipNext,
                      textButtonColor: textButtonColor, iconButtonColor: iconButtonColor,
                      isLoading: isLoading, playIcon: playIcon,
                      onPrevious: actions.seekToPrevious, onPlayPause: playPause,
                      onNext: actions.seekToNext)
                .frame(width: min(geo.size.width, 540))
                .frame(maxWidth: .infinity)
        }
        .frame(height: 80)
    }

    // V3: shuffle 40/r10, skip 52/r14 bg 0.08, play 70->76 circle, repeat 40/r10;
    // SpaceEvenly, h-padding 32, press scale 0.92 MediumBouncy/StiffnessMedium.
    private var v3: some View {
        HStack(alignment: .center, spacing: 0) {
            Spacer()
            OTPCPress(action: actions.toggleShuffle) { pressed in
                OTPCIcon(systemName: "shuffle", size: 22,
                         color: textBackgroundColor.opacity(shuffleModeEnabled ? 1 : 0.4)) // R.drawable.shuffle
                    .frame(width: 40, height: 40)
                    .scaleEffect(pressed ? 0.92 : 1)
                    .animation(.spring(response: 0.3, dampingFraction: 0.5), value: pressed)
            }
            Spacer()
            v3Skip(icon: "backward.fill", enabled: canSkipPrevious, action: actions.seekToPrevious) // skip_previous
            Spacer()
            OTPCPress(action: playPause) { pressed in
                ZStack {
                    Circle().fill(textBackgroundColor)
                    if isLoading { OTPCWavyProgress(size: 32, color: icBackgroundColor) }
                    else { OTPCIcon(systemName: playIcon, size: 34, color: icBackgroundColor) }
                }
                .frame(width: pressed ? 76 : 70, height: pressed ? 76 : 70) // RoundedCornerShape(50)
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: pressed)
            }
            Spacer()
            v3Skip(icon: "forward.fill", enabled: canSkipNext, action: actions.seekToNext) // skip_next
            Group { // ViewBuilder 10-child limit (iOS 17 SDK)
            Spacer()
            OTPCPress(action: actions.toggleRepeatMode) { pressed in
                OTPCIcon(systemName: repeatIcon, size: 22,
                         color: textBackgroundColor.opacity(repeatMode == OTPCUtils.repeatOff ? 0.4 : 1))
                    .frame(width: 40, height: 40)
                    .scaleEffect(pressed ? 0.92 : 1)
                    .animation(.spring(response: 0.3, dampingFraction: 0.5), value: pressed)
            }
            Spacer()
            }
        }
        .padding(.horizontal, OTTheme.playerHorizontalPadding)
        .frame(height: 76)
    }
    private func v3Skip(icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        OTPCPress(enabled: enabled, action: action) { pressed in
            OTPCIcon(systemName: icon, size: 26, color: textBackgroundColor.opacity(enabled ? 0.9 : 0.4))
                .frame(width: 52, height: 52)
                .background(textBackgroundColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                .scaleEffect(pressed ? 0.92 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: pressed)
        }
    }

    // V4: responsive scale = ((maxW-88-40)/2 - 12)/(56+46) coerced 0.6...1.
    // small 46/r16/icon22 bg 0.08 (active 0.2), large 56/r18/icon28 bg 0.15,
    // center 88 r28 textButtonColor h-padding 20, icon 44 / loading 40.
    private var v4: some View {
        GeometryReader { geo in
            let maxW = geo.size.width - OTTheme.playerHorizontalPadding * 2
            let sideTotal = (maxW - 88 - 40) / 2
            let scale = min(max((sideTotal - 12) / (56 + 46), 0.6), 1)
            HStack(spacing: 0) {
                HStack(spacing: 12 * scale) {
                    Spacer()
                    v4Small(icon: "shuffle", active: shuffleModeEnabled,
                            tintAlpha: shuffleModeEnabled ? 1 : 0.6, scale: scale,
                            action: actions.toggleShuffle) // shuffle
                    v4Large(icon: "backward.fill", enabled: canSkipPrevious, scale: scale,
                            action: actions.seekToPrevious) // skip_previous
                }
                .frame(maxWidth: .infinity)
                OTPCPress(action: playPause) { pressed in
                    ZStack {
                        RoundedRectangle(cornerRadius: 28).fill(textButtonColor)
                        if isLoading { OTPCWavyProgress(size: 40, color: icBackgroundColor) }
                        else { OTPCIcon(systemName: playIcon, size: 44, color: icBackgroundColor) }
                    }
                    .frame(width: 88, height: 88)
                    .scaleEffect(pressed ? 0.92 : 1)
                    .animation(.spring(response: 0.3, dampingFraction: 0.5), value: pressed)
                }
                .padding(.horizontal, 20)
                HStack(spacing: 12 * scale) {
                    v4Large(icon: "forward.fill", enabled: canSkipNext, scale: scale,
                            action: actions.seekToNext) // skip_next
                    v4Small(icon: repeatIcon, active: repeatMode != OTPCUtils.repeatOff,
                            tintAlpha: repeatMode == OTPCUtils.repeatOff ? 0.6 : 1, scale: scale,
                            action: actions.toggleRepeatMode)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, OTTheme.playerHorizontalPadding)
        }
        .frame(height: 88)
    }
    private func v4Small(icon: String, active: Bool, tintAlpha: Double, scale: CGFloat,
                         action: @escaping () -> Void) -> some View {
        OTPCPress(action: action) { pressed in
            OTPCIcon(systemName: icon, size: 22 * scale, color: textBackgroundColor.opacity(tintAlpha))
                .frame(width: 46 * scale, height: 46 * scale)
                .background(textBackgroundColor.opacity(active ? 0.2 : 0.08),
                            in: RoundedRectangle(cornerRadius: 16 * scale))
                .scaleEffect(pressed ? 0.92 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: pressed)
        }
    }
    private func v4Large(icon: String, enabled: Bool, scale: CGFloat,
                         action: @escaping () -> Void) -> some View {
        OTPCPress(enabled: enabled, action: action) { pressed in
            OTPCIcon(systemName: icon, size: 28 * scale,
                     color: textBackgroundColor.opacity(enabled ? 1 : 0.4))
                .frame(width: 56 * scale, height: 56 * scale)
                .background(textBackgroundColor.opacity(0.15),
                            in: RoundedRectangle(cornerRadius: 18 * scale))
                .scaleEffect(pressed ? 0.92 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: pressed)
        }
    }

    // V1/V5: repeat | prev | play 72->76 (roundness param, alpha 0.9 pressed) | next | like.
    // ResizableIconButton 32dp (repeat/like padding 4), spacers 8, press scale 0.9.
    // Quirk: repeat when-branch throws IllegalStateException for unknown modes;
    // iOS falls back to "repeat" instead of crashing.
    private var v1v5: some View {
        HStack(alignment: .center, spacing: 0) {
            v1v5Side(icon: repeatIcon, color: textBackgroundColor,
                     alpha: repeatMode == OTPCUtils.repeatOff ? 0.5 : 1, padded: true,
                     action: actions.toggleRepeatMode)
            v1v5Side(icon: "backward.fill", color: textBackgroundColor, alpha: 1, padded: false,
                     enabled: canSkipPrevious, action: actions.seekToPrevious) // skip_previous
            Spacer().frame(width: 8)
            OTPCPress(action: playPause) { pressed in
                ZStack {
                    RoundedRectangle(cornerRadius: playPauseRoundness).fill(textButtonColor)
                    if isLoading { OTPCWavyProgress(size: 36, color: iconButtonColor) }
                    else { OTPCIcon(systemName: playIcon, size: 36, color: iconButtonColor) }
                }
                .frame(width: pressed ? 76 : 72, height: pressed ? 76 : 72)
                .opacity(pressed ? 0.9 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: pressed)
            }
            Spacer().frame(width: 8)
            v1v5Side(icon: "forward.fill", color: textBackgroundColor, alpha: 1, padded: false,
                     enabled: canSkipNext, action: actions.seekToNext) // skip_next
            v1v5Side(icon: currentSongLiked ? "heart.fill" : "heart",
                     color: currentSongLiked ? OTPCColorUtils.error : textBackgroundColor,
                     alpha: 1, padded: true, action: actions.toggleLike) // favorite[_border]
        }
        .padding(.horizontal, OTTheme.playerHorizontalPadding)
        .frame(height: 76)
    }
    private func v1v5Side(icon: String, color: Color, alpha: Double, padded: Bool,
                          enabled: Bool = true, action: @escaping () -> Void) -> some View {
        OTPCPress(enabled: enabled, action: action) { pressed in
            OTPCIcon(systemName: icon, size: padded ? 24 : 32, color: color.opacity(alpha))
                .frame(width: 32, height: 32)
                .scaleEffect(pressed ? 0.9 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: pressed)
                .frame(maxWidth: .infinity)
        }
    }

    // V6: glass panel r28 bg 0.08 padding 6: prev/next weight1 h56 secondaryContainer
    // (22/22/8/8 mirrored), play 88x80 -> 92x84 r28, gaps 6; below spacer 12,
    // shuffle/repeat 40 circles gap 16, active tertiaryContainer.
    private var v6: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                v6Skip(icon: "backward.fill", enabled: canSkipPrevious, leading: true,
                       action: actions.seekToPrevious) // skip_previous
                OTPCPress(action: playPause) { pressed in
                    ZStack {
                        RoundedRectangle(cornerRadius: 28).fill(textButtonColor)
                        if isLoading { OTPCWavyProgress(size: 40, color: iconButtonColor) }
                        else { OTPCIcon(systemName: playIcon, size: 44, color: iconButtonColor) }
                    }
                    // Kotlin also graphicsLayer-scales by playSize/88, playHeight/80 (double-scale quirk kept).
                    .frame(width: pressed ? 92 : 88, height: pressed ? 84 : 80)
                    .scaleEffect(x: (pressed ? 92 : 88) / 88, y: (pressed ? 84 : 80) / 80)
                    .animation(.spring(response: 0.3, dampingFraction: 0.5), value: pressed)
                }
                v6Skip(icon: "forward.fill", enabled: canSkipNext, leading: false,
                       action: actions.seekToNext) // skip_next
            }
            .padding(6)
            .background(textBackgroundColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 28))

            Spacer().frame(height: 12)

            HStack(spacing: 16) {
                v6Extra(icon: "shuffle", active: shuffleModeEnabled, action: actions.toggleShuffle)
                v6Extra(icon: repeatIcon, active: repeatMode != OTPCUtils.repeatOff,
                        action: actions.toggleRepeatMode)
            }
        }
        .padding(.horizontal, OTTheme.playerHorizontalPadding)
    }
    private func v6Skip(icon: String, enabled: Bool, leading: Bool,
                        action: @escaping () -> Void) -> some View {
        OTPCPress(enabled: enabled, action: action) { pressed in
            OTPCIcon(systemName: icon, size: 28, color: Color.white.opacity(enabled ? 1 : 0.4)) // onSecondaryContainer
                .frame(maxWidth: .infinity).frame(height: 56)
                .background(OTTheme.primaryContainer) // secondaryContainer
                .clipShape(leading
                           ? OTPCUnevenRounded(topStart: 22, bottomStart: 22, topEnd: 8, bottomEnd: 8)
                           : OTPCUnevenRounded(topStart: 8, bottomStart: 8, topEnd: 22, bottomEnd: 22))
                .scaleEffect(pressed ? 0.95 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: pressed)
        }
    }
    private func v6Extra(icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        OTPCPress(action: action) { pressed in
            OTPCIcon(systemName: icon, size: 20,
                     color: active ? Color.white : textBackgroundColor.opacity(0.5)) // onTertiaryContainer
                .frame(width: 40, height: 40)
                .background(active ? OTTheme.accent.opacity(0.55) : textBackgroundColor.opacity(0.08),
                            in: Circle()) // tertiaryContainer
                .scaleEffect(pressed ? 0.92 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: pressed)
        }
    }

    // V7: NO spring animations (comment in Kotlin). Transparent circles:
    // skip 64/icon44, play 72/icon52 (loading 44), SpaceEvenly, h-padding 32.
    private var v7: some View {
        HStack(alignment: .center, spacing: 0) {
            Spacer()
            Button(action: actions.seekToPrevious) {
                OTPCIcon(systemName: "backward.fill", size: 44,
                         color: textBackgroundColor.opacity(canSkipPrevious ? 1 : 0.4))
                    .frame(width: 64, height: 64)
            }.buttonStyle(.plain).disabled(!canSkipPrevious)
            Spacer()
            Button(action: playPause) {
                Group {
                    if isLoading { OTPCWavyProgress(size: 44, color: textBackgroundColor) }
                    else { OTPCIcon(systemName: playIcon, size: 52, color: textBackgroundColor) }
                }
                .frame(width: 72, height: 72)
            }.buttonStyle(.plain)
            Spacer()
            Button(action: actions.seekToNext) {
                OTPCIcon(systemName: "forward.fill", size: 44,
                         color: textBackgroundColor.opacity(canSkipNext ? 1 : 0.4))
                    .frame(width: 64, height: 64)
            }.buttonStyle(.plain).disabled(!canSkipNext)
            Spacer()
        }
        .padding(.horizontal, OTTheme.playerHorizontalPadding)
    }

    // else fallback: skip 48/icon32 transparent, play 64 circle textBackgroundColor
    // with black icon 32 (loading 36 black), SpaceEvenly, h-padding 32.
    private var fallback: some View {
        HStack(alignment: .center, spacing: 0) {
            Spacer()
            Button(action: actions.seekToPrevious) {
                OTPCIcon(systemName: "backward.fill", size: 32,
                         color: textBackgroundColor.opacity(canSkipPrevious ? 1 : 0.4))
                    .frame(width: 48, height: 48)
            }.buttonStyle(.plain).disabled(!canSkipPrevious)
            Spacer()
            Button(action: playPause) {
                ZStack {
                    Circle().fill(textBackgroundColor)
                    if isLoading { OTPCWavyProgress(size: 36, color: .black) }
                    else { OTPCIcon(systemName: playIcon, size: 32, color: .black) }
                }
                .frame(width: 64, height: 64)
            }.buttonStyle(.plain)
            Spacer()
            Button(action: actions.seekToNext) {
                OTPCIcon(systemName: "forward.fill", size: 32,
                         color: textBackgroundColor.opacity(canSkipNext ? 1 : 0.4))
                    .frame(width: 48, height: 48)
            }.buttonStyle(.plain).disabled(!canSkipNext)
            Spacer()
        }
        .padding(.horizontal, OTTheme.playerHorizontalPadding)
    }
}

/// V2 weighted row (weights animate; widths derived from total like Compose weight()).
struct OTPCV2Row: View {
    var playH: CGFloat, sideH: CGFloat
    var canSkipPrevious: Bool, canSkipNext: Bool
    var textButtonColor: Color, iconButtonColor: Color
    var isLoading: Bool
    var playIcon: String
    var onPrevious: () -> Void, onPlayPause: () -> Void, onNext: () -> Void
    @State private var backPressed = false
    @State private var playPressed = false
    @State private var nextPressed = false

    var body: some View {
        GeometryReader { geo in
            let playWeight: CGFloat = playPressed ? 1.6 : 1.2
            let sideWeight: CGFloat = (backPressed || nextPressed) ? 0.9 : 0.7
            let total = playWeight + sideWeight * 2
            let avail = geo.size.width - 32 // two Spacer(16)
            HStack(spacing: 16) {
                pill(icon: "backward.fill", iconSize: 32, height: sideH, // skip_previous
                     width: avail * sideWeight / total, enabled: canSkipPrevious,
                     pressed: $backPressed, action: onPrevious)
                OTPCPress(action: onPlayPause) { _ in
                    ZStack {
                        RoundedRectangle(cornerRadius: 32).fill(textButtonColor)
                        if isLoading { OTPCWavyProgress(size: 42, color: iconButtonColor) }
                        else { OTPCIcon(systemName: playIcon, size: 42, color: iconButtonColor) }
                    }
                    .frame(width: avail * playWeight / total, height: playH)
                }
                .simultaneousGesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in playPressed = true }
                    .onEnded { _ in playPressed = false })
                pill(icon: "forward.fill", iconSize: 32, height: sideH, // skip_next
                     width: avail * sideWeight / total, enabled: canSkipNext,
                     pressed: $nextPressed, action: onNext)
            }
            .animation(.spring(response: 0.55, dampingFraction: 0.75), value: playPressed) // LowBouncy/StiffnessLow
            .animation(.spring(response: 0.55, dampingFraction: 0.75), value: backPressed)
            .animation(.spring(response: 0.55, dampingFraction: 0.75), value: nextPressed)
        }
        .frame(height: playH)
    }
    private func pill(icon: String, iconSize: CGFloat, height: CGFloat, width: CGFloat,
                      enabled: Bool, pressed: Binding<Bool>, action: @escaping () -> Void) -> some View {
        // FilledTonalIconButton container textButtonColor / content iconButtonColor.
        // Kotlin also .size(sideButtonWidth=sideH*1.3) under weight() (weight wins).
        Button(action: action) {
            OTPCIcon(systemName: icon, size: iconSize,
                     color: iconButtonColor.opacity(enabled ? 1 : 0.38))
                .frame(width: width, height: height)
                .background(textButtonColor, in: RoundedRectangle(cornerRadius: 32))
        }
        .buttonStyle(.plain).disabled(!enabled)
        .simultaneousGesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in pressed.wrappedValue = true }
            .onEnded { _ in pressed.wrappedValue = false })
    }
}

// MARK: - PlayerControlsContent (lines 2163-2315)

struct OTPCPlayerControlsContent: View {
    var mediaMetadata: OTPCMedia
    var playerDesignStyle: OTPCPlayerDesignStyle
    var sliderStyle: OTPCSliderStyle
    var playbackState: Int
    var isPlaying: Bool
    var isLoading: Bool
    var repeatMode: Int
    var canSkipPrevious: Bool
    var canSkipNext: Bool
    var textButtonColor: Color
    var iconButtonColor: Color
    var textBackgroundColor: Color
    var icBackgroundColor: Color
    var sliderPosition: Int64?
    var position: Int64
    var duration: Int64
    var actions: OTPCActions = OTPCActions()
    var shuffleModeEnabled: Bool = false
    var onSliderValueChange: (Int64) -> Void = { _ in }
    var onSliderValueChangeFinished: () -> Void = {}
    var currentSongLiked: Bool = false // playerConnection.currentSong.song.liked
    var isLocalSong: Bool = false // currentSong.song.isLocal
    var currentFormat: OTPCFormat? = nil
    var onResetTimer: () -> Void = {} // unused in Kotlin body (quirk preserved)

    var body: some View {
        // playPauseRoundness: playing 24 / paused 36, tween 90ms LinearEasing.
        let roundness: CGFloat = isPlaying ? 24 : 36
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                OTPCPlayerTitleSection(mediaMetadata: mediaMetadata,
                                       textBackgroundColor: textBackgroundColor, actions: actions)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 12)
                OTPCPlayerTopActions(mediaMetadata: mediaMetadata,
                                     playerDesignStyle: playerDesignStyle,
                                     textButtonColor: textButtonColor,
                                     iconButtonColor: iconButtonColor,
                                     textBackgroundColor: textBackgroundColor,
                                     actions: actions,
                                     currentSongLiked: currentSongLiked,
                                     isLocalSong: isLocalSong)
            }
            .padding(.horizontal, OTTheme.playerHorizontalPadding)
            .animation(.linear(duration: 0.09), value: isPlaying)

            Spacer().frame(height: 12)

            OTPCPlayerSlider(sliderStyle: sliderStyle, sliderPosition: sliderPosition,
                             position: position, duration: duration, isPlaying: isPlaying,
                             textButtonColor: textButtonColor,
                             onValueChange: onSliderValueChange,
                             onValueChangeFinished: onSliderValueChangeFinished)

            Spacer().frame(height: 4)

            if playerDesignStyle == .v7, let currentFormat {
                OTPCPlayerTimeLabel(sliderPosition: sliderPosition, position: position,
                                    duration: duration, textBackgroundColor: textBackgroundColor,
                                    showRemainingTime: true) {
                    OTPCFormatBadge(format: currentFormat, textBackgroundColor: textBackgroundColor)
                }
            } else {
                OTPCPlayerTimeLabel(sliderPosition: sliderPosition, position: position,
                                    duration: duration, textBackgroundColor: textBackgroundColor,
                                    showRemainingTime: playerDesignStyle == .v7)
            }

            Spacer().frame(height: 12)

            OTPCPlayerPlaybackControls(playerDesignStyle: playerDesignStyle,
                                       playbackState: playbackState, isPlaying: isPlaying,
                                       isLoading: isLoading, repeatMode: repeatMode,
                                       canSkipPrevious: canSkipPrevious, canSkipNext: canSkipNext,
                                       textButtonColor: textButtonColor,
                                       iconButtonColor: iconButtonColor,
                                       textBackgroundColor: textBackgroundColor,
                                       icBackgroundColor: icBackgroundColor,
                                       playPauseRoundness: roundness, actions: actions,
                                       shuffleModeEnabled: shuffleModeEnabled,
                                       currentSongLiked: currentSongLiked)
        }
    }
}

// MARK: - PlayerBackground (lines 2317-2841)
// AnimatedContent crossfades: 1000ms (GLOW/GLOW_ANIMATED 1200ms). Pre-Android-12
// StackBlurTransformation fallbacks are moot on iOS (native blur always available);
// radius formulas kept in comments. CUSTOM ColorMatrix kept as contrast/brightness.

struct OTPCPlayerBackground: View {
    var playerBackground: OTPCPlayerBackgroundStyle
    var mediaMetadata: OTPCMedia?
    var gradientColors: [Color]
    var disableBlur: Bool
    var blurRadius: Float
    var playerCustomImageUri: String = ""
    var playerCustomBlur: Float = 0
    var playerCustomContrast: Float = 1
    var playerCustomBrightness: Float = 1
    // @AppStorage mirrors of DataStore keys, for callers that prefer prefs-driven use:
    // "playerCustomImageUri" / "playerCustomBlur" / "playerCustomContrast" / brightness.

    private var effectiveBlur: CGFloat { CGFloat(min(max(blurRadius, 0), 48)) }
    private var shouldBlur: Bool { !disableBlur && effectiveBlur > 0 }

    var body: some View {
        ZStack {
            switch playerBackground {
            case .blur: blurStyle(gradient: false)
            case .blurGradient: blurStyle(gradient: true)
            case .gradient: gradientStyle
            case .coloring: coloringStyle
            case .custom: customStyle
            case .glow: glowStyle(animated: false)
            case .glowAnimated: glowStyle(animated: true)
            case .spotify:
                OTPCSpotifyPlayerBackdrop(thumbnailUrl: mediaMetadata?.thumbnailUrl,
                                          accentColor: gradientColors.first ?? OTTheme.surfaceContainer)
            case .default:
                Color.clear // DEFAULT or other modes - no background
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .ignoresSafeArea()
    }

    // BLUR: highRes artwork blurred, blur-overlay stops, black 0.08.
    // BLUR_GRADIENT: same, blur-gradient stops, black 0.05.
    @ViewBuilder private func blurStyle(gradient: Bool) -> some View {
        if let url = mediaMetadata?.thumbnailUrl {
            ZStack {
                OTPCArtwork(url: OTPCUtils.highRes(url))
                    .scaleEffect(1.15) // hide blur edge bleed (Android blur clips similarly)
                    .blur(radius: shouldBlur ? effectiveBlur : 0)
                LinearGradient(stops: gradient
                               ? OTPCColorUtils.blurGradientStops(gradientColors)
                               : OTPCColorUtils.blurOverlayStops(gradientColors),
                               startPoint: .top, endPoint: .bottom)
                Color.black.opacity(gradient ? 0.05 : 0.08)
            }
            .id(url)
            .transition(.opacity)
            .animation(.easeInOut(duration: 1), value: url)
        }
    }

    // GRADIENT: >=3 colors 0.92/0.75/0.65 at 0/0.5/1; else 0.9/0.55/black0.7
    // at 0/0.6/1; plus black 0.18 overlay.
    @ViewBuilder private var gradientStyle: some View {
        if !gradientColors.isEmpty {
            let stops: [Gradient.Stop] = gradientColors.count >= 3
                ? OTPCColorUtils.stops([(0, OTPCColorUtils.alpha(gradientColors[0], 0.92)),
                                        (0.5, OTPCColorUtils.alpha(gradientColors[1], 0.75)),
                                        (1, OTPCColorUtils.alpha(gradientColors[2], 0.65))])
                : OTPCColorUtils.stops([(0, OTPCColorUtils.alpha(gradientColors[0], 0.9)),
                                        (0.6, OTPCColorUtils.alpha(gradientColors[0], 0.55)),
                                        (1, Color.black.opacity(0.7))])
            ZStack {
                LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
                Color.black.opacity(0.18)
            }
            .transition(.opacity)
            .animation(.easeInOut(duration: 1), value: gradientColors.count)
        }
    }

    // COLORING: comfortable base + coloring stops + black 0.25.
    @ViewBuilder private var coloringStyle: some View {
        if let first = gradientColors.first {
            let base = OTPCColorUtils.ensureComfortable(first)
            ZStack {
                base
                LinearGradient(stops: OTPCColorUtils.coloringStops(base),
                               startPoint: .top, endPoint: .bottom)
                Color.black.opacity(0.25)
            }
            .transition(.opacity)
            .animation(.easeInOut(duration: 1), value: gradientColors.count)
        }
    }

    // CUSTOM: uri image, blur px, ColorMatrix(contrast, t=(1-c)*128+(b-1)*255),
    // black 0.4 overlay. iOS: .contrast(c).brightness(b-1) is the same affine map.
    @ViewBuilder private var customStyle: some View {
        if !playerCustomImageUri.isEmpty {
            ZStack {
                OTPCArtwork(url: playerCustomImageUri)
                    .scaleEffect(1.15)
                    .contrast(Double(playerCustomContrast))
                    .brightness(Double(playerCustomBrightness - 1))
                    .blur(radius: disableBlur ? 0 : CGFloat(playerCustomBlur))
                Color.black.opacity(0.4)
            }
            .id(playerCustomImageUri)
            .transition(.opacity)
            .animation(.easeInOut(duration: 1), value: playerCustomImageUri)
        }
    }

    // GLOW / GLOW_ANIMATED: base #050505 + 6 radial brushes (see OTPCGlowCanvas).
    @ViewBuilder private func glowStyle(animated: Bool) -> some View {
        if !gradientColors.isEmpty {
            OTPCGlowCanvas(colors: gradientColors, animated: animated)
                .transition(.opacity)
                .animation(.easeInOut(duration: 1.2), value: gradientColors.count)
        }
    }
}

/// drawWithCache radial-gradient brushes for GLOW (static centers/alphas/radii)
/// and GLOW_ANIMATED (20s linear infinite progress, rotated lerped colors,
/// sine-oscillated centers/radii with the exact Kotlin phases/speeds).
struct OTPCGlowCanvas: View {
    var colors: [Color]
    var animated: Bool

    var body: some View {
        if animated {
            TimelineView(.animation) { timeline in
                let progress = Float(timeline.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: 20) / 20)
                canvas(progress: progress)
            }
        } else {
            canvas(progress: nil)
        }
    }

    private func colorAt(_ index: Int) -> Color {
        // getOrElse chain: 0 DarkGray, 1->0, 2->1, 3->0, 4->1, 5->2 (static GLOW).
        if index < colors.count { return colors[index] }
        switch index {
        case 0: return Color(white: 0.33) // Color.DarkGray
        case 1, 3: return colorAt(0)
        case 2, 4: return colorAt(1)
        default: return colorAt(2)
        }
    }
    private func rotatedColorAt(_ index: Int, progress: Float) -> Color {
        let size = colors.count
        guard size > 0 else { return Color(white: 0.33) }
        let idx = Float(index) + progress * Float(size)
        let a = Int(floor(idx)) % size
        let b = (a + 1) % size
        let frac = Double(idx - floor(idx))
        return OTPCColorUtils.lerp(colors[a], colors[b], frac)
    }
    private func oscillate(_ minV: Float, _ maxV: Float, _ phase: Float,
                           _ progress: Float, speed: Float = 1) -> CGFloat {
        let v = sin(2 * Float.pi * (progress * speed + phase))
        return CGFloat(minV + (maxV - minV) * ((v + 1) * 0.5))
    }

    @ViewBuilder private func canvas(progress: Float?) -> some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Color(red: 0x05 / 255, green: 0x05 / 255, blue: 0x05 / 255) // 0xFF050505
                if let p = progress {
                    brush(color: rotatedColorAt(0, progress: p), a1: 0.85, a2: 0.5,
                          cx: w * oscillate(0, 1, 0.00, p), cy: h * oscillate(0, 0.5, 0.07, p),
                          r: w * oscillate(0.8, 1.6, 0.12, p), w: w, h: h)
                    brush(color: rotatedColorAt(1, progress: p), a1: 0.8, a2: 0.45,
                          cx: w * oscillate(1, 0, 0.2, p), cy: h * oscillate(0.5, 1, 0.25, p),
                          r: w * oscillate(0.7, 1.5, 0.18, p), w: w, h: h)
                    brush(color: rotatedColorAt(2, progress: p), a1: 0.75, a2: 0.4,
                          cx: w * oscillate(0.2, 0.8, 0.33, p), cy: h * oscillate(0.8, 0.2, 0.36, p),
                          r: w * oscillate(0.6, 1.4, 0.29, p), w: w, h: h)
                    brush(color: rotatedColorAt(3, progress: p), a1: 0.7, a2: 0.35,
                          cx: w * oscillate(0.3, 0.7, 0.44, p), cy: h * oscillate(0.2, 0.8, 0.41, p),
                          r: w * oscillate(0.9, 1.7, 0.47, p), w: w, h: h)
                    brush(color: rotatedColorAt(4, progress: p), a1: 0.65, a2: 0.3,
                          cx: w * oscillate(0.4, 0.6, 0.55, p), cy: h * oscillate(0, 1, 0.51, p),
                          r: w * oscillate(0.7, 1.5, 0.58, p), w: w, h: h)
                    brush(color: rotatedColorAt(5, progress: p), a1: 0.6, a2: 0.25,
                          cx: w * oscillate(0, 1, 0.66, p), cy: h * oscillate(0.5, 0.7, 0.62, p),
                          r: w * oscillate(0.8, 1.8, 0.69, p), w: w, h: h)
                } else {
                    brush(color: colorAt(0), a1: 0.8, a2: 0.5, cx: w * 0.2, cy: h * 0.25, r: w * 1.2, w: w, h: h)
                    brush(color: colorAt(1), a1: 0.75, a2: 0.45, cx: w * 0.85, cy: h * 0.8, r: w * 1.1, w: w, h: h)
                    brush(color: colorAt(2), a1: 0.7, a2: 0.4, cx: w * 0.9, cy: h * 0.15, r: w * 1.0, w: w, h: h)
                    brush(color: colorAt(3), a1: 0.65, a2: 0.35, cx: w * 0.1, cy: h * 0.9, r: w * 1.0, w: w, h: h)
                    brush(color: colorAt(4), a1: 0.6, a2: 0.3, cx: w * 0.5, cy: h * 0.1, r: w * 0.9, w: w, h: h)
                    brush(color: colorAt(5), a1: 0.6, a2: 0.3, cx: w * 0.5, cy: h * 0.95, r: w * 0.9, w: w, h: h)
                }
            }
        }
    }

    private func brush(color: Color, a1: Double, a2: Double,
                       cx: CGFloat, cy: CGFloat, r: CGFloat, w: CGFloat, h: CGFloat) -> some View {
        RadialGradient(stops: OTPCColorUtils.stops([(0, OTPCColorUtils.alpha(color, a1)),
                                                    (0.5, OTPCColorUtils.alpha(color, a2)),
                                                    (1, Color.clear)]),
                       center: UnitPoint(x: w > 0 ? cx / w : 0.5, y: h > 0 ? cy / h : 0.5),
                       startRadius: 0, endRadius: max(r, 1))
    }
}

// MARK: - V8 Apple Music style (lines 2843-3532)

/// V8PlayerBackdrop: canvas video (RESIZE_MODE_ZOOM) or static artwork scale
/// 1.05/alpha 0.75 (blur on) or 1.02/0.65 (off) + cloudy(100) masked layer
/// (DstIn gradient 0/0.42 clear, 0.55 black0.5, 0.72 black, 1 black) +
/// always-on gradient 0/0.20 clear, 0.50 black0.15, 0.75 black0.35, 1 black0.70.
/// CanvasArtworkPlayer (ExoPlayer) is injected; default falls back to artwork.
struct OTPCV8PlayerBackdrop: View {
    var thumbnailUrl: String?
    var canvasArtwork: OTPCCanvasArtwork? = nil
    var isPlaying: Bool = false
    var disableBlur: Bool
    var label: String = "v8_backdrop"
    var canvasPlayer: ((String?, String?, Bool) -> AnyView)? = nil

    var body: some View {
        ZStack {
            if let thumbnailUrl {
                if let canvas = canvasArtwork,
                   let preferred = canvas.preferredAnimationUrl, !preferred.isEmpty {
                    if let canvasPlayer {
                        canvasPlayer(canvas.animated, canvas.videoUrl, isPlaying)
                    } else {
                        // iOS-impossible without parent AVPlayer wiring: artwork stands in.
                        OTPCArtwork(url: OTPCUtils.highRes(thumbnailUrl))
                    }
                    LinearGradient(stops: OTPCColorUtils.stops([
                        (0, Color.clear), (0.15, Color.black.opacity(0.05)),
                        (0.45, Color.black.opacity(0.25)), (0.70, Color.black.opacity(0.50)),
                        (1, Color.black.opacity(0.85))]),
                        startPoint: .top, endPoint: .bottom)
                } else {
                    OTPCArtwork(url: OTPCUtils.highRes(thumbnailUrl))
                        .scaleEffect(disableBlur ? 1.02 : 1.05)
                        .opacity(disableBlur ? 0.65 : 0.75)
                    if !disableBlur {
                        // cloudy(radius=100) ~= blur 50; contentScale aspect branch
                        // (>1.35 FillHeight, <0.75 FillWidth, else Crop) ~= scaledToFill.
                        OTPCArtwork(url: OTPCUtils.highRes(thumbnailUrl))
                            .blur(radius: 50)
                            .mask(LinearGradient(stops: OTPCColorUtils.stops([
                                (0, Color.clear), (0.42, Color.clear),
                                (0.55, Color.black.opacity(0.5)), (0.72, Color.black),
                                (1, Color.black)]),
                                startPoint: .top, endPoint: .bottom))
                    }
                }
            } else {
                Color.black
            }
            LinearGradient(stops: OTPCColorUtils.stops([
                (0, Color.clear), (0.20, Color.clear), (0.50, Color.black.opacity(0.15)),
                (0.75, Color.black.opacity(0.35)), (1, Color.black.opacity(0.70))]),
                startPoint: .top, endPoint: .bottom)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .ignoresSafeArea()
        .id(thumbnailUrl ?? "none")
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.8), value: thumbnailUrl)
    }
}

/// V8PlayerControlsContent. Unused-in-body Kotlin params preserved: playerDesignStyle,
/// sliderStyle, repeatMode, textButtonColor, iconButtonColor, icBackgroundColor,
/// onResetTimer, onShowLyrics (lyrics button lives in QueueCollapsedContentV8).
struct OTPCV8PlayerControlsContent: View {
    var mediaMetadata: OTPCMedia
    var playerDesignStyle: OTPCPlayerDesignStyle = .v8
    var sliderStyle: OTPCSliderStyle = .thick
    var playbackState: Int
    var isPlaying: Bool
    var isLoading: Bool
    var repeatMode: Int = 0
    var canSkipPrevious: Bool
    var canSkipNext: Bool
    var textButtonColor: Color = .white
    var iconButtonColor: Color = .black
    var textBackgroundColor: Color
    var icBackgroundColor: Color = .black
    var sliderPosition: Int64?
    var position: Int64
    var duration: Int64
    var actions: OTPCActions = OTPCActions()
    var shuffleModeEnabled: Bool = false
    var onSliderValueChange: (Int64) -> Void = { _ in }
    var onSliderValueChangeFinished: () -> Void = {}
    var currentSongLiked: Bool = false
    var currentFormat: OTPCFormat? = nil
    var onResetTimer: () -> Void = {}
    var nextUpMetadata: OTPCMedia? = nil
    var onExpandQueue: () -> Void = {}
    var onShowLyrics: () -> Void = {}
    var playerVolume: Float
    var onVolumeChange: (Float) -> Void

    var body: some View {
        VStack(alignment: .center, spacing: 0) {
            // Top row: title/artist (fade 300ms) + like 48/icon30 + menu 38/icon22, gap 8.
            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    OTPCMarqueeText(text: mediaMetadata.title,
                                    font: .poppins(22, weight: .bold),
                                    color: textBackgroundColor, height: 28)
                        .animation(.easeInOut(duration: 0.3), value: mediaMetadata.title)
                    Spacer().frame(height: 6)
                    OTPCMarqueeText(text: mediaMetadata.artists.map(\.name).joined(separator: ", "),
                                    font: .poppins(16),
                                    color: textBackgroundColor.opacity(0.7), height: 22)
                        .animation(.easeInOut(duration: 0.3), value: mediaMetadata.artists.map(\.name))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 12)
                HStack(spacing: 8) {
                    Button(action: actions.toggleLike) {
                        OTPCIcon(systemName: currentSongLiked ? "heart.fill" : "heart", size: 30,
                                 color: textBackgroundColor.opacity(currentSongLiked ? 1 : 0.7)) // favorite_filled/outline
                            .frame(width: 48, height: 48)
                            .background(currentSongLiked ? textBackgroundColor.opacity(0.2) : Color.clear,
                                        in: Circle())
                    }.buttonStyle(.plain)
                    Button(action: actions.showPlayerMenu) {
                        OTPCIcon(systemName: "ellipsis", size: 22,
                                 color: textBackgroundColor.opacity(0.7)) // more_horiz
                            .frame(width: 38, height: 38)
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, OTTheme.playerHorizontalPadding)

            Spacer().frame(height: 10)

            // Thick slider, no thumb, GlassTrack height 10, h-padding 32.
            let safeDuration = duration <= 0 ? Float(0) : Float(duration)
            let safeValue = min(max(Float(sliderPosition ?? position), 0), max(0, safeDuration))
            OTPCGlassSlider(value: safeValue, valueRange: 0...max(1, safeDuration),
                            tint: textBackgroundColor,
                            onValueChange: { onSliderValueChange(Int64($0)) },
                            onValueChangeFinished: onSliderValueChangeFinished)
                .padding(.horizontal, OTTheme.playerHorizontalPadding)

            Spacer().frame(height: 4)

            if let currentFormat {
                OTPCPlayerTimeLabel(sliderPosition: sliderPosition, position: position,
                                    duration: duration, textBackgroundColor: textBackgroundColor,
                                    showRemainingTime: true) {
                    OTPCFormatBadge(format: currentFormat, textBackgroundColor: textBackgroundColor)
                }
            } else {
                OTPCPlayerTimeLabel(sliderPosition: sliderPosition, position: position,
                                    duration: duration, textBackgroundColor: textBackgroundColor,
                                    showRemainingTime: true)
            }

            // Up next preview: thumb 18 r4, "Up next: %1$s" labelSmall alpha 0.55.
            if let nextUpMetadata {
                Spacer().frame(height: 6)
                Button(action: onExpandQueue) {
                    HStack(spacing: 8) {
                        OTPCArtwork(url: OTPCUtils.highRes(nextUpMetadata.thumbnailUrl), cornerRadius: 4)
                            .frame(width: 18, height: 18)
                        Text("Up next: \(nextUpMetadata.title)") // R.string.up_next_prefix
                            .font(.poppins(11, weight: .medium))
                            .foregroundStyle(textBackgroundColor.opacity(0.55))
                            .lineLimit(1).truncationMode(.tail)
                        Spacer()
                    }
                    .padding(.horizontal, OTTheme.playerHorizontalPadding)
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }

            Spacer().frame(height: 14)

            OTPCV8PlaybackControls(playbackState: playbackState, isPlaying: isPlaying,
                                   isLoading: isLoading, repeatMode: repeatMode,
                                   canSkipPrevious: canSkipPrevious, canSkipNext: canSkipNext,
                                   textBackgroundColor: textBackgroundColor, actions: actions,
                                   shuffleModeEnabled: shuffleModeEnabled)

            Spacer().frame(height: 14)

            OTPCV8VolumeSlider(volume: playerVolume, onVolumeChange: onVolumeChange,
                               activeColor: textBackgroundColor)
                .padding(.horizontal, OTTheme.playerHorizontalPadding + 8)
        }
    }
}

/// Slider with GlassTrack(10dp) and 0dp thumb (V8 seek + volume).
struct OTPCGlassSlider: View {
    var value: Float
    var valueRange: ClosedRange<Float>
    var tint: Color
    var onValueChange: (Float) -> Void
    var onValueChangeFinished: () -> Void = {}

    var body: some View {
        GeometryReader { geo in
            let span = valueRange.upperBound - valueRange.lowerBound
            let fraction = span > 0 ? CGFloat(min(max((value - valueRange.lowerBound) / span, 0), 1)) : 0
            OTPCGlassTrack(fraction: fraction, trackHeight: 10, tint: tint)
                .frame(width: geo.size.width, height: 48)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        let f = min(max(g.location.x / max(geo.size.width, 1), 0), 1)
                        onValueChange(valueRange.lowerBound + Float(f) * span)
                    }
                    .onEnded { _ in onValueChangeFinished() })
        }
        .frame(height: 48)
    }
}

/// V8VolumeSlider: volume_off 16 alpha 0.6, glass slider weight 1, volume_up 22, gap 10.
struct OTPCV8VolumeSlider: View {
    var volume: Float
    var onVolumeChange: (Float) -> Void
    var activeColor: Color
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            OTPCIcon(systemName: "speaker.slash.fill", size: 16, color: activeColor.opacity(0.6)) // R.drawable.volume_off
            OTPCGlassSlider(value: volume, valueRange: 0...1, tint: activeColor,
                            onValueChange: onVolumeChange)
            OTPCIcon(systemName: "speaker.wave.3.fill", size: 22, color: activeColor.opacity(0.6)) // R.drawable.volume_up
        }
    }
}

/// V8PlaybackControls: skip 56/icon38, play 72/icon48 no background, SpaceEvenly.
/// repeatMode/shuffleModeEnabled params unused in Kotlin body (quirk preserved).
struct OTPCV8PlaybackControls: View {
    var playbackState: Int
    var isPlaying: Bool
    var isLoading: Bool
    var repeatMode: Int = 0
    var canSkipPrevious: Bool
    var canSkipNext: Bool
    var textBackgroundColor: Color
    var actions: OTPCActions = OTPCActions()
    var shuffleModeEnabled: Bool = false

    var body: some View {
        let ended = playbackState == OTPCUtils.stateEnded
        HStack(alignment: .center, spacing: 0) {
            Spacer()
            Button(action: actions.seekToPrevious) {
                OTPCIcon(systemName: "backward.fill", size: 38,
                         color: textBackgroundColor.opacity(canSkipPrevious ? 1 : 0.4)) // skip_previous
                    .frame(width: 56, height: 56)
            }.buttonStyle(.plain).disabled(!canSkipPrevious)
            Spacer()
            Button { ended ? actions.seekToStartAndPlay() : actions.togglePlayPause() } label: {
                Group {
                    if isLoading { OTPCWavyProgress(size: 36, color: textBackgroundColor) }
                    else {
                        OTPCIcon(systemName: ended ? "arrow.counterclockwise"
                                             : (isPlaying ? "pause.fill" : "play.fill"),
                                 size: 48, color: textBackgroundColor) // replay/pause/play
                    }
                }
                .frame(width: 72, height: 72)
            }.buttonStyle(.plain)
            Spacer()
            Button(action: actions.seekToNext) {
                OTPCIcon(systemName: "forward.fill", size: 38,
                         color: textBackgroundColor.opacity(canSkipNext ? 1 : 0.4)) // skip_next
                    .frame(width: 56, height: 56)
            }.buttonStyle(.plain).disabled(!canSkipNext)
            Spacer()
        }
        .padding(.horizontal, OTTheme.playerHorizontalPadding)
    }
}

/// QueueCollapsedContentV8: lyrics 36/icon20 alpha0.7 | V8DeviceSelector 36 | queue 36/icon20.
/// showCodecOnPlayer/currentFormat unused in Kotlin body (quirk preserved).
struct OTPCQueueCollapsedContentV8: View {
    var showCodecOnPlayer: Bool = false
    var currentFormat: OTPCFormat? = nil
    var textBackgroundColor: Color
    var onShowLyrics: () -> Void = {}
    var onExpandQueue: () -> Void = {}
    var deviceSelector: (() -> AnyView)? = nil // ui/component/V8DeviceSelector

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Button(action: onShowLyrics) {
                OTPCIcon(systemName: "quote.bubble", size: 20,
                         color: textBackgroundColor.opacity(0.7)) // R.drawable.lyrics_apple
                    .frame(width: 36, height: 36)
            }.buttonStyle(.plain)
            Spacer()
            Group {
                if let deviceSelector { deviceSelector() }
                else {
                    OTPCIcon(systemName: "airplayaudio", size: 20,
                             color: textBackgroundColor.opacity(0.7))
                        .frame(width: 36, height: 36)
                }
            }
            Spacer()
            Button(action: onExpandQueue) {
                OTPCIcon(systemName: "list.bullet", size: 20,
                         color: textBackgroundColor.opacity(0.7)) // R.drawable.queue_music
                    .frame(width: 36, height: 36)
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, OTTheme.playerHorizontalPadding)
    }
}

/// GlassTrack: base tint 0.16 blurred 6 + border 0.75 tint 0.3 + progress fill
/// vertical gradient tint 0.95 -> 0.75, shape RoundedCornerShape(50).
struct OTPCGlassTrack: View {
    var fraction: CGFloat
    var trackHeight: CGFloat
    var tint: Color
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(tint.opacity(0.16)).blur(radius: 6)
                Capsule().stroke(tint.opacity(0.3), lineWidth: 0.75)
                Capsule()
                    .fill(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.75)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
            .frame(width: geo.size.width, height: trackHeight)
            .clipShape(Capsule())
        }
        .frame(height: trackHeight)
    }
}

// MARK: - Spotify style (lines 3534-4208)

/// SpotifyCollapsedHeader: surface 0.96, top safe-area inset, padding h20 v8,
/// thumb 45 r8, title 14 SemiBold marquee, artists 13 white0.68 tappable,
/// like (green 0xFF1DB954 when liked) + more_vert round buttons, gaps 12/16/12.
struct OTPCSpotifyCollapsedHeader: View {
    var mediaMetadata: OTPCMedia
    var surfaceColor: Color = OTTheme.surfaceContainer
    var isLiked: Bool
    var onLike: () -> Void = {}
    var onOpenMenu: () -> Void = {}
    var onOpenArtist: (String) -> Void = { _ in }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            OTPCArtwork(url: mediaMetadata.thumbnailUrl, cornerRadius: 8)
                .frame(width: 45, height: 45)
            Spacer().frame(width: 12)
            VStack(alignment: .leading, spacing: 2) {
                OTPCMarqueeText(text: mediaMetadata.title,
                                font: .poppins(14, weight: .semibold),
                                color: .white, height: 18)
                HStack(spacing: 0) {
                    ForEach(Array(mediaMetadata.artists.enumerated()), id: \.offset) { index, artist in
                        Text(artist.name + (index < mediaMetadata.artists.count - 1 ? ", " : ""))
                            .font(.poppins(13))
                            .foregroundStyle(Color.white.opacity(0.68))
                            .lineLimit(1)
                            .onTapGesture {
                                if let id = artist.id, !id.isEmpty { onOpenArtist(id) }
                            }
                    }
                }
                .clipped()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(width: 16)
            OTPCSpotifyRoundIconButton(icon: isLiked ? "heart.fill" : "heart", // favorite[_border]
                                       transparent: true,
                                       tint: isLiked ? OTPCColorUtils.spotifyGreen : .white,
                                       action: onLike)
            Spacer().frame(width: 12)
            OTPCSpotifyRoundIconButton(icon: "ellipsis", transparent: true, action: onOpenMenu) // more_vert
        }
        .padding(.horizontal, 20).padding(.vertical, 8)
        .background(surfaceColor.opacity(0.96))
    }
}

/// SpotifyPlayerBackdrop: black base, artwork blur 110 alpha 0.55 scale 1.25,
/// gradient accent0.55 -> black0.65 at 0.45 -> black; accent animates 800ms.
/// Pre-Android-12 StackBlur(40, 0.2) fallback moot on iOS.
struct OTPCSpotifyPlayerBackdrop: View {
    var thumbnailUrl: String?
    var accentColor: Color = .black
    var body: some View {
        ZStack {
            Color.black
            if let thumbnailUrl {
                OTPCArtwork(url: thumbnailUrl)
                    .scaleEffect(1.25)
                    .blur(radius: 55) // blur(110.dp) ~= half in SwiftUI gaussian terms
                    .opacity(0.55)
            }
            LinearGradient(stops: OTPCColorUtils.stops([
                (0, OTPCColorUtils.alpha(accentColor, 0.55)),
                (0.45, Color.black.opacity(0.65)), (1, Color.black)]),
                startPoint: .top, endPoint: .bottom)
            .animation(.easeInOut(duration: 0.8), value: accentColor)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .ignoresSafeArea()
    }
}

/// SpotifyPlayerContent. Quirk: Kotlin Column(top10/bottom18) closes after the
/// header row; everything below is sibling content in the caller's column.
/// This port keeps one VStack with the same spacers (32/36/18/12/22/26/12...).
struct OTPCSpotifyPlayerContent: View {
    var mediaMetadata: OTPCMedia
    var position: Int64
    var duration: Int64
    var isPlaying: Bool
    var isLoading: Bool
    var canSkipPrevious: Bool
    var canSkipNext: Bool
    var repeatMode: Int
    var sliderStyle: OTPCSliderStyle
    var lyricsPreview: String? = nil
    var onSeek: (Int64) -> Void = { _ in }
    var onSeekFinished: () -> Void = {}
    var onPlayPause: () -> Void = {}
    var onPrevious: () -> Void = {}
    var onNext: () -> Void = {}
    var onShuffle: () -> Void = {}
    var onRepeat: () -> Void = {}
    var onOpenLyrics: () -> Void = {}
    var onOpenQueue: () -> Void = {}
    var onCollapse: () -> Void = {}
    var onOpenArtist: (String) -> Void = { _ in }
    var onOpenMenu: () -> Void = {}
    var isLiked: Bool
    var onLike: () -> Void = {}
    var onAddToPlaylist: () -> Void = {}
    var onShowDetails: () -> Void = {}
    var shuffleModeEnabled: Bool
    var currentSongArtists: [OTPCArtist] = []
    var surfaceColor: Color = OTTheme.surfaceContainer
    var actions: OTPCActions = OTPCActions()

    var body: some View {
        let safeDuration: Int64 = duration > 0 ? duration : 0
        let sliderValue: Float = safeDuration > 0
            ? Float(min(max(position, 0), safeDuration)) : 0
        let artists = mediaMetadata.artists.map(\.name).joined(separator: ", ")

        VStack(alignment: .center, spacing: 0) {
            // Header: expand_more | "NOW PLAYING" 14 SemiBold + "\"title\"" 20 Bold | more_vert
            HStack(alignment: .center, spacing: 0) {
                OTPCSpotifyRoundIconButton(icon: "chevron.down", transparent: true, action: onCollapse) // expand_more
                VStack(alignment: .center, spacing: 0) {
                    Text("Now Playing".uppercased()) // R.string.now_playing
                        .font(.poppins(14, weight: .semibold)).foregroundStyle(.white)
                    OTPCMarqueeText(text: "\"\(mediaMetadata.title)\"",
                                    font: .poppins(20, weight: .bold),
                                    color: .white, height: 26)
                }
                .frame(maxWidth: .infinity)
                OTPCSpotifyRoundIconButton(icon: "ellipsis", transparent: true, action: onOpenMenu) // more_vert
            }
            .padding(.top, 10).padding(.bottom, 18)

            Spacer().frame(height: 32)

            GeometryReader { geo in
                OTPCArtwork(url: mediaMetadata.thumbnailUrl, cornerRadius: 8)
                    .frame(width: geo.size.width * 0.94, height: geo.size.width * 0.94)
                    .frame(maxWidth: .infinity)
            }
            .aspectRatio(1, contentMode: .fit)

            Spacer().frame(height: 36)

            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    OTPCMarqueeText(text: mediaMetadata.title,
                                    font: .poppins(25, weight: .bold),
                                    color: .white, height: 32)
                    HStack(spacing: 0) {
                        ForEach(Array(mediaMetadata.artists.enumerated()), id: \.offset) { index, artist in
                            Text(artist.name + (index < mediaMetadata.artists.count - 1 ? ", " : ""))
                                .font(.poppins(18))
                                .foregroundStyle(Color.white.opacity(0.68))
                                .lineLimit(1)
                                .onTapGesture {
                                    if let id = artist.id, !id.isEmpty { onOpenArtist(id) }
                                }
                        }
                    }
                    .clipped()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                OTPCSpotifyRoundIconButton(icon: isLiked ? "heart.fill" : "heart",
                                           transparent: true,
                                           tint: isLiked ? OTPCColorUtils.spotifyGreen : .white,
                                           action: onLike)
            }

            Spacer().frame(height: 18)

            OTPCSpotifyStyledSlider(value: sliderValue, duration: safeDuration,
                                    sliderStyle: sliderStyle, isPlaying: isPlaying,
                                    onSeek: onSeek, onSeekFinished: onSeekFinished)

            HStack(spacing: 0) {
                Text(OTPCUtils.makeTimeString(max(position, 0)))
                    .font(.poppins(12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.68))
                Spacer()
                Text(OTPCUtils.makeTimeString(safeDuration))
                    .font(.poppins(12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.68))
            }

            Spacer().frame(height: 12)

            // shuffle_on/shuffle | skip_previous | white circle 74 play/pause 38 black |
            // skip_next | repeat_one/repeat. Disabled skip alpha 0.32; active green.
            Group { // ViewBuilder 10-child limit (iOS 17 SDK)
            HStack(alignment: .center, spacing: 0) {
                OTPCSpotifyPlainIconButton(
                    icon: shuffleModeEnabled ? "shuffle" : "shuffle", // shuffle_on / shuffle
                    tint: shuffleModeEnabled ? OTPCColorUtils.spotifyGreen : .white,
                    action: onShuffle)
                Spacer()
                OTPCSpotifyPlainIconButton(icon: "backward.fill", // skip_previous
                                           tint: canSkipPrevious ? .white : Color.white.opacity(0.32),
                                           action: onPrevious)
                Spacer()
                Button(action: onPlayPause) {
                    ZStack {
                        Circle().fill(Color.white)
                        // Quirk: loading shows play icon (isPlaying && !isLoading -> pause).
                        OTPCIcon(systemName: (isPlaying && !isLoading) ? "pause.fill" : "play.fill",
                                 size: 38, color: .black) // pause / play
                    }
                    .frame(width: 74, height: 74)
                }.buttonStyle(.plain)
                Spacer()
                OTPCSpotifyPlainIconButton(icon: "forward.fill", // skip_next
                                           tint: canSkipNext ? .white : Color.white.opacity(0.32),
                                           action: onNext)
                Spacer()
                OTPCSpotifyPlainIconButton(
                    icon: repeatMode == OTPCUtils.repeatOne ? "repeat.1" : "repeat",
                    tint: repeatMode == OTPCUtils.repeatOff ? .white : OTPCColorUtils.spotifyGreen,
                    action: onRepeat)
            }

            Spacer().frame(height: 22)

            HStack(alignment: .center, spacing: 0) {
                OTPCSpotifyRoundIconButton(icon: "info.circle", transparent: true, action: onShowDetails) // info
                Spacer()
                HStack(spacing: 24) {
                    OTPCSpotifyRoundIconButton(icon: "text.badge.plus", transparent: true, action: onAddToPlaylist) // playlist_add
                    OTPCSpotifyRoundIconButton(icon: "list.bullet", transparent: true, action: onOpenQueue) // queue_music
                }
            }

            Spacer().frame(height: 26)

            OTPCSpotifyLyricsPreviewCard(lyrics: lyricsPreview, position: position,
                                         surfaceColor: surfaceColor, action: onOpenLyrics)

            Spacer().frame(height: 12)

            ForEach(Array(mediaMetadata.artists.enumerated()), id: \.offset) { _, artist in
                let entity = currentSongArtists.first { $0.id == artist.id }
                let thumb = (entity?.thumbnailUrl?.isEmpty == false)
                    ? entity?.thumbnailUrl : mediaMetadata.thumbnailUrl
                OTPCSpotifyArtistCard(artist: artist.name, artistId: artist.id,
                                      thumbnailUrl: thumb, actions: actions) {
                    if let id = artist.id { onOpenArtist(id) }
                }
                Spacer().frame(height: 12)
            }

            Spacer().frame(height: 12)

            OTPCSpotifyDetailsCard(mediaMetadata: mediaMetadata, artists: artists,
                                   surfaceColor: surfaceColor, action: onOpenMenu)
            }
        }
    }
}

/// SpotifyStyledSlider: StyledPlaybackSlider with activeColor White.
struct OTPCSpotifyStyledSlider: View {
    var value: Float
    var duration: Int64
    var sliderStyle: OTPCSliderStyle
    var isPlaying: Bool
    var onSeek: (Int64) -> Void
    var onSeekFinished: () -> Void
    var body: some View {
        OTPCStyledPlaybackSlider(sliderStyle: sliderStyle, value: value,
                                 valueRange: 0...Float(max(duration, 1)),
                                 onValueChange: { onSeek(Int64($0)) },
                                 onValueChangeFinished: onSeekFinished,
                                 activeColor: .white, isPlaying: isPlaying)
    }
}

struct OTPCLyricEntry: Identifiable {
    var time: Int64
    var text: String
    var id: Int64 { time }
}

/// SpotifyLyricsPreviewCard: surface 0.9 r8 padding 15, "Lyrics" 16 Bold + "Show",
/// spacer 26, synced lines 20 Bold (current white / past 0.5 / future 0.25) in
/// 200dp non-scrollable auto-scrolling list, spacing 16, tail spacer 150,
/// footer "Line Synced\nLyrics provided by LRCLIB" 13 white0.68 end-aligned.
/// Plain lyrics get fake timestamps index*2500ms; LYRICS_NOT_FOUND sentinel = empty.
struct OTPCSpotifyLyricsPreviewCard: View {
    var lyrics: String?
    var position: Int64
    var surfaceColor: Color
    var action: () -> Void

    private var entries: [OTPCLyricEntry] {
        guard let lyrics, !lyrics.trimmingCharacters(in: .whitespaces).isEmpty,
              lyrics != "LYRICS_NOT_FOUND" else { return [] } // LyricsEntity.LYRICS_NOT_FOUND
        if lyrics.hasPrefix("[") { return Self.parseLRC(lyrics) } // LyricsUtils.parseLyrics
        return lyrics.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .enumerated()
            .map { OTPCLyricEntry(time: Int64($0.offset) * 2500, text: $0.element) }
    }
    private var activeIndex: Int {
        max(entries.lastIndex { $0.time <= position } ?? 0, 0)
    }
    static func parseLRC(_ raw: String) -> [OTPCLyricEntry] {
        var out: [OTPCLyricEntry] = []
        for line in raw.split(separator: "\n") {
            var rest = Substring(line)
            var times: [Int64] = []
            while rest.hasPrefix("["),
                  let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                let parts = tag.split(separator: ":")
                if parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) {
                    times.append(Int64((m * 60 + s) * 1000))
                }
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            if !text.isEmpty {
                for t in times { out.append(OTPCLyricEntry(time: t, text: text)) }
            }
        }
        return out.sorted { $0.time < $1.time }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 0) {
                    Text("Lyrics") // R.string.lyrics
                        .font(.poppins(16, weight: .bold)).foregroundStyle(.white)
                    Spacer()
                    Text("Show")
                        .font(.poppins(16, weight: .bold)) // titleMedium + Bold
                        .foregroundStyle(Color.white.opacity(0.72))
                }
                Spacer().frame(height: 26)
                if entries.isEmpty {
                    Text("Lyrics not found") // R.string.lyrics_not_found
                        .font(.poppins(24, weight: .heavy)) // headlineSmall ExtraBold
                        .foregroundStyle(Color.white.opacity(0.45))
                        .lineLimit(2)
                        .padding(.bottom, 20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 16) {
                                ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                                    Text(entry.text)
                                        .font(.poppins(20, weight: .bold))
                                        .foregroundStyle(index == activeIndex ? Color.white
                                            : Color.white.opacity(index < activeIndex ? 0.5 : 0.25))
                                        .lineLimit(2)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id(index)
                                }
                                Spacer().frame(height: 150)
                            }
                        }
                        .scrollDisabled(true) // userScrollEnabled = false
                        .frame(height: 200)
                        .onChange(of: activeIndex) { _, v in
                            withAnimation { proxy.scrollTo(min(v, entries.count - 1), anchor: .top) }
                        }
                    }
                }
                Spacer().frame(height: 18)
                Text(entries.isEmpty ? "" : "Line Synced\nLyrics provided by LRCLIB")
                    .font(.poppins(13))
                    .foregroundStyle(Color.white.opacity(0.68))
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(15)
            .background(surfaceColor.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// SpotifyArtistCard: 250dp r8, artwork alpha 0.82, gradient black0.1->0.66,
/// "Artists" headlineSmall ExtraBold top-start padding 28, name + "Artist"
/// bottom-start padding 28. Avatar: DB first, then YouTube.artist + DB update
/// (injected fetchArtistAvatar).
struct OTPCSpotifyArtistCard: View {
    var artist: String
    var artistId: String? = nil
    var thumbnailUrl: String?
    var actions: OTPCActions = OTPCActions()
    var action: () -> Void
    @State private var avatarUrl: String? = nil

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topLeading) {
                OTPCArtwork(url: avatarUrl ?? thumbnailUrl)
                    .opacity(0.82)
                LinearGradient(colors: [Color.black.opacity(0.1), Color.black.opacity(0.66)],
                               startPoint: .top, endPoint: .bottom)
                Text("Artists") // R.string.artists
                    .font(.poppins(24, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(28)
                VStack(alignment: .leading, spacing: 0) {
                    Spacer()
                    Text(artist)
                        .font(.poppins(24, weight: .heavy)).foregroundStyle(.white)
                    Text("Artist")
                        .font(.poppins(16)).foregroundStyle(Color.white.opacity(0.7))
                }
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
            .frame(height: 250)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .task(id: artistId) {
            avatarUrl = thumbnailUrl
            if let artistId, !artistId.isEmpty {
                if let fetched = await actions.fetchArtistAvatar(artistId, thumbnailUrl),
                   !fetched.isEmpty {
                    avatarUrl = fetched
                }
            }
        }
    }
}

/// SpotifyDetailsCard: surface 0.9 r8 padding 28; album-or-title, duration
/// (duration seconds * 1000), artists, "Description", "title • artists", "More".
struct OTPCSpotifyDetailsCard: View {
    var mediaMetadata: OTPCMedia
    var artists: String
    var surfaceColor: Color
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Text((mediaMetadata.album?.title.isEmpty == false)
                     ? (mediaMetadata.album?.title ?? mediaMetadata.title)
                     : mediaMetadata.title)
                    .font(.poppins(24, weight: .heavy)).foregroundStyle(.white)
                Spacer().frame(height: 16)
                Text(OTPCUtils.makeTimeString(mediaMetadata.duration * 1000))
                    .font(.poppins(24, weight: .heavy)).foregroundStyle(.white)
                Spacer().frame(height: 16)
                Text(artists)
                    .font(.poppins(16, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.62))
                Spacer().frame(height: 22)
                Text("Description")
                    .font(.poppins(20, weight: .bold)).foregroundStyle(.white)
                Spacer().frame(height: 12)
                Text([mediaMetadata.title, artists].joined(separator: " • "))
                    .font(.poppins(16))
                    .foregroundStyle(Color.white.opacity(0.62))
                Group { // ViewBuilder 10-child limit (iOS 17 SDK)
                Spacer().frame(height: 18)
                Text("More")
                    .font(.poppins(20, weight: .bold)).foregroundStyle(.white)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(28)
            .background(surfaceColor.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// SpotifyRoundIconButton: 42dp circle, transparent or white0.12, icon 23.
struct OTPCSpotifyRoundIconButton: View {
    var icon: String
    var transparent: Bool = false
    var tint: Color = .white
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            OTPCIcon(systemName: icon, size: 23, color: tint)
                .frame(width: 42, height: 42)
                .background(transparent ? Color.clear : Color.white.opacity(0.12), in: Circle())
        }.buttonStyle(.plain)
    }
}

/// SpotifyPlainIconButton: 48dp circle, icon 30.
struct OTPCSpotifyPlainIconButton: View {
    var icon: String
    var tint: Color
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            OTPCIcon(systemName: icon, size: 30, color: tint)
                .frame(width: 48, height: 48)
        }.buttonStyle(.plain)
    }
}

// MARK: - ui/player/Player.kt (2348 lines)
// Line-by-line SwiftUI port of BottomSheetPlayer + V7PlayerBackdrop +
// LittlePlayerContent + LandscapeLikeBox + Modifier.littlePlayerOverlayGestures.
// dp -> pt 1:1, sp -> pt 1:1. Dependencies that live in other Kotlin files
// (MiniPlayer, PlayerControlsContent, V8PlayerControlsContent,
// SpotifyPlayerContent/Header/Backdrop, V8PlayerBackdrop, PlayerBackground,
// Thumbnail, Queue, LyricsScreen, PlayerMenu, ShowMediaInfo) are injected
// @ViewBuilder-equivalent AnyView slots with defaults, exactly as
// BottomSheetPlayer receives them from composition. Player/DB/nav/menu/prefs
// are injected values + closures with defaults. Parent adds imports
// (SwiftUI/Foundation). Existing OTTheme / OTPlayerDesignStyle /
// OTPlayerBackgroundStyle (already in project) are reused, not redeclared.

// private const val SeekbarSettleToleranceMs = 1_500L
// private const val V7BackdropBlurHeightFraction = 0.54f
enum OTPPlayerConstants {
    static let seekbarSettleToleranceMs: Int64 = 1_500
    static let v7BackdropBlurHeightFraction: CGFloat = 0.54
    static let queuePeekHeight: CGFloat = 64 // constants/Dimensions.kt QueuePeekHeight = 64.dp
    static let timeUnset: Int64 = Int64.min + 1 // media3 C.TIME_UNSET
}

// constants/PreferenceKeys.kt PlayerButtonsStyle / SliderStyle (raw = Kotlin name)
enum OTPPlayerButtonsStyle: String, CaseIterable, Identifiable {
    case `default` = "DEFAULT"
    case secondary = "SECONDARY"
    var id: String { rawValue }
}

enum OTPPlayerSliderStyle: String, CaseIterable, Identifiable {
    case standard = "Standard"
    case wavy = "Wavy"
    case thick = "Thick"
    case circular = "Circular"
    case simple = "Simple"
    var id: String { rawValue }
}

// media3 Player.STATE_* subset used in this file
enum OTPPlaybackStateKind: Int, Equatable {
    case idle = 1       // STATE_IDLE
    case buffering = 2  // STATE_BUFFERING
    case ready = 3      // STATE_READY
    case ended = 4      // STATE_ENDED
}

// models/MediaMetadata.kt (fields read in Player.kt only)
struct OTPArtistRef: Identifiable, Equatable, Hashable {
    var id: String = ""
    var name: String
}

struct OTPAlbumRef: Equatable, Hashable {
    var id: String
    var title: String
}

struct OTPPlayerMetadata: Identifiable, Equatable {
    var id: String
    var title: String
    var artists: [OTPArtistRef] = []
    var album: OTPAlbumRef? = nil
    var thumbnailUrl: String? = nil
    var duration: Int = 0 // seconds, as MediaMetadata.duration
    var explicit: Bool = false
}

// utils.makeTimeString(ms): m:ss, h:mm:ss past an hour.
enum OTPPlayerTime {
    static func makeTimeString(_ millis: Int64) -> String {
        let totalSeconds = max(0, millis / 1000)
        let h = totalSeconds / 3600
        let m = (totalSeconds % 3600) / 60
        let s = totalSeconds % 60
        if h > 0 { return String(format: "%lld:%02lld:%02lld", h, m, s) }
        return String(format: "%lld:%02lld", m, s)
    }
}

// Material3 colorScheme roles read in this file, mapped to OTTheme tokens:
// primary=accent #ED5564, surface/background #050507, surfaceContainer
// #0D0D10, surfaceContainerHigh #141418, primaryContainer #222228,
// secondary=accent (DefaultThemeColor), onSurface/onBackground=white,
// onSurfaceVariant=white 0.82, error=system red (liked heart).
enum OTPPlayerSheetColors {
    static let primary = OTTheme.accent
    static let onPrimary = Color.white
    static let secondary = OTTheme.accent
    static let onSecondary = Color.white
    static let secondaryContainer = OTTheme.primaryContainer
    static let surface = OTTheme.background
    static let surfaceVariant = OTTheme.surfaceContainerHigh
    static let surfaceContainer = OTTheme.surfaceContainer
    static let surfaceContainerHigh = OTTheme.surfaceContainerHigh
    static let onSurface = Color.white
    static let onBackground = Color.white
    static let primaryContainer = OTTheme.primaryContainer
    static let onPrimaryContainer = Color.white
    static let error = Color.red
}

// MARK: - BottomSheetPlayer(state, navController, lyricsSyncOffset, modifier, pureBlack)

struct OTPBottomSheetPlayer: View {
    // state: BottomSheetState -> sheetProgress 0 = collapsed (MiniPlayer),
    // 1 = expanded; dismissedBound/collapsedBound/expandedBound in pt.
    // iOS-impossible: Compose BottomSheet anchor physics/nested-scroll
    // connection; replicated with DragGesture + snap animation below.
    @Binding var sheetProgress: Double
    var collapsedBound: CGFloat = OTTheme.miniPlayerHeight // 64
    var expandedBound: CGFloat = 800
    var lyricsSyncOffset: Int = 0
    var pureBlack: Bool = false

    // playerConnection flows (collectAsState) as injected values.
    var mediaMetadata: OTPPlayerMetadata? = nil
    var nextUpMetadata: OTPPlayerMetadata? = nil // queueWindows[current+1]
    var currentSongLiked: Bool = false
    var currentSongAlbum: OTPAlbumRef? = nil     // currentSong?.album
    var currentSongAlbumId: String? = nil        // currentSong?.song?.albumId
    var currentSongAlbumName: String = ""        // currentSong?.song?.albumName
    var currentSongArtists: [OTPArtistRef] = []
    var playbackState: OTPPlaybackStateKind = .idle
    var isPlaying: Bool = false
    var repeatMode: Int = 0 // media3 REPEAT_MODE_OFF=0/ONE=1/ALL=2
    var shuffleModeEnabled: Bool = false
    var canSkipPrevious: Bool = false
    var canSkipNext: Bool = false
    var playerVolume: Float = 1
    var currentFormatLabel: String? = nil // currentFormat (codec), V7/V8 only
    var currentLyricsText: String? = nil  // currentLyrics?.lyrics
    var downloadStateLabel: String? = nil // LocalDownloadUtil.getDownload(id)
    var sleepTimerEnabled: Bool = false
    var sleepTimerPauseWhenSongEnd: Bool = false
    var sleepTimerTriggerTimeMs: Int64 = 0
    var wakeWordEnabled: Bool = false     // GlobalWakeWordController.isEnabled
    var canvasAnimationUrl: String? = nil // canvasArtwork?.preferredAnimationUrl

    // playerConnection.player / service actions.
    var currentPositionMs: () -> Int64 = { 0 }
    var currentDurationMs: () -> Int64 = { 0 }
    var currentMediaId: () -> String? = { nil }
    var onSeekTo: (Int64) -> Void = { _ in }
    var onSeekToNext: () -> Void = {}
    var onSeekToPrevious: () -> Void = {}
    var onTogglePlayPause: () -> Void = {}
    var onPlay: () -> Void = {}
    var onPause: () -> Void = {}
    var onToggleLike: () -> Void = {}
    var onToggleShuffle: () -> Void = {}
    var onToggleRepeatMode: () -> Void = {}
    var onVolumeChange: (Float) -> Void = { _ in }
    var onStopAndClearPlayback: () -> Void = {} // BottomSheet onDismiss
    var onSleepTimerStart: (Int) -> Void = { _ in } // -1 = end of song
    var onNavigate: (String) -> Void = { _ in }     // navController.navigate(route)
    var onShowPlayerMenu: (OTPPlayerMetadata) -> Void = { _ in } // menuState.show { PlayerMenu }
    var onShowDetails: (String) -> Void = { _ in }  // bottomSheetPageState.show { ShowMediaInfo(id) }
    var onCopyToClipboard: (String) -> Void = { _ in } // ClipboardManager (passed to controls)
    var onToggleWakeWord: () -> Void = {} // mic permission + GlobalWakeWordController start/stop
    // fetchCanvasArtworkForPlayback(title, artist, album, CanvasSource.AUTO)
    var fetchCanvasArtwork: (String, String, String?) async -> String? = { _, _, _ in nil }
    // Coil + Palette + PlayerColorExtractor.extractGradientColors
    var extractGradientColors: (String) async -> [Color] = { _ in [] }
    // YTPlayerUtils.resolveVideoStream(...) -> videoUrl or nil (inline video)
    var resolveVideoStream: (String, String, String) async -> String? = { _, _, _ in nil }

    // Injected composables from sibling files (defaults keep this file standalone).
    var miniPlayer: () -> AnyView = { AnyView(EmptyView()) }
    var playerBackground: ([Color]) -> AnyView = { _ in AnyView(EmptyView()) }
    var thumbnail: (Bool) -> AnyView = { _ in AnyView(EmptyView()) } // Thumbnail(isPlayerExpanded)
    var controlsContent: (OTPPlayerMetadata) -> AnyView = { _ in AnyView(EmptyView()) }
    var v8ControlsContent: (OTPPlayerMetadata) -> AnyView = { _ in AnyView(EmptyView()) }
    var v8Backdrop: (String?, String?, Bool) -> AnyView = { _, _, _ in AnyView(EmptyView()) }
    var spotifyBackdrop: (String?, Color) -> AnyView = { _, _ in AnyView(EmptyView()) }
    var spotifyContent: (OTPPlayerMetadata) -> AnyView = { _ in AnyView(EmptyView()) }
    var spotifyCollapsedHeader: (OTPPlayerMetadata) -> AnyView = { _ in AnyView(EmptyView()) }
    var queueContent: () -> AnyView = { AnyView(EmptyView()) }
    var lyricsContent: (OTPPlayerMetadata) -> AnyView = { _ in AnyView(EmptyView()) }
    var choosePlaylistDialog: () -> AnyView = { AnyView(EmptyView()) }
    var inlineVideoContent: (String) -> AnyView = { _ in AnyView(EmptyView()) }
    var animatedAiBotIcon: () -> AnyView = { AnyView(Image(systemName: "sparkles")) } // AnimatedAiBotIcon(18.dp)

    // rememberEnumPreference / rememberPreference, same DataStore key strings.
    @AppStorage("playerDesignStyle") private var playerDesignStyleRaw = OTPlayerDesignStyle.v4.rawValue
    @AppStorage("playerBackgroundStyle") private var playerBackgroundRaw = OTPlayerBackgroundStyle.default.rawValue
    @AppStorage("playerCustomImageUri") private var playerCustomImageUri = ""
    @AppStorage("playerCustomBlur") private var playerCustomBlur: Double = 0
    @AppStorage("playerCustomContrast") private var playerCustomContrast: Double = 1
    @AppStorage("playerCustomBrightness") private var playerCustomBrightness: Double = 1
    @AppStorage("disableBlur") private var disableBlur = false
    @AppStorage("blurRadius") private var blurRadius: Double = 36
    @AppStorage("show_codec_on_player") private var showCodecOnPlayer = false
    @AppStorage("seekExtraSeconds") private var incrementalSeekSkipEnabled = false
    @AppStorage("player_fullscreen") private var playerFullscreen = false
    @AppStorage("aod_auto_activation_seconds") private var aodAutoTimeoutSeconds = 0
    @AppStorage("player_buttons_style") private var playerButtonsStyleRaw = OTPPlayerButtonsStyle.default.rawValue
    @AppStorage("darkMode") private var darkModeRaw = "AUTO" // DarkMode.AUTO/ON/OFF
    @AppStorage("sliderStyle") private var sliderStyleRaw = OTPPlayerSliderStyle.standard.rawValue
    @AppStorage("enableLiquidGlass") private var enableLiquidGlassPref = false

    @Environment(\.colorScheme) private var colorScheme

    @State private var keyboardSkipMultiplier = 1
    @State private var lastKeyboardTapTime: Int64 = 0
    @State private var canvasArtworkUrl: String? = nil
    @State private var canvasFetchInFlight = false
    @State private var lastInteractionTimeMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    @State private var isAodActive = false
    @State private var position: Int64 = 0       // rememberSaveable(mediaMetadata?.id)
    @State private var duration: Int64 = 0
    @State private var sliderPosition: Int64? = nil
    @State private var isUserSeeking = false
    @State private var gradientColors: [Color] = []
    @State private var previousThumbnailUrl: String? = nil
    @State private var previousGradientColors: [Color] = []
    @State private var gradientColorsCache: [String: [Color]] = [:]
    @State private var sleepTimerTimeLeft: Int64 = 0
    @State private var showSleepTimerDialog = false
    @State private var sleepTimerValue: Float = 30
    @State private var showChoosePlaylistDialog = false // rememberSaveable
    @State private var queueProgress: Double = 0  // queueSheetState: 0 = collapsed(peek), 1 = expanded
    @State private var lyricsProgress: Double = 0 // lyricsSheetState: 0 = collapsed(hidden), 1 = expanded
    @State private var sheetDragStart: Double? = nil
    @State private var queueDragStart: Double? = nil
    @State private var lyricsDragStart: Double? = nil
    @State private var spotifyScrollOffset: CGFloat = 0
    @FocusState private var sheetFocused: Bool // FocusRequester + focusable()

    private var playerDesignStyle: OTPlayerDesignStyle {
        OTPlayerDesignStyle(rawValue: playerDesignStyleRaw) ?? .v4
    }
    private var playerBackgroundStyle: OTPlayerBackgroundStyle {
        OTPlayerBackgroundStyle(rawValue: playerBackgroundRaw) ?? .default
    }
    private var playerButtonsStyle: OTPPlayerButtonsStyle {
        OTPPlayerButtonsStyle(rawValue: playerButtonsStyleRaw) ?? .default
    }
    private var sliderStyle: OTPPlayerSliderStyle {
        OTPPlayerSliderStyle(rawValue: sliderStyleRaw) ?? .standard
    }
    // LocalFrostedGlass.current.isEnabled (EnableLiquidGlassKey)
    private var enableLiquidGlass: Bool { enableLiquidGlassPref }
    private var isSystemInDarkTheme: Bool { colorScheme == .dark }
    private var useDarkTheme: Bool {
        darkModeRaw == "AUTO" ? isSystemInDarkTheme : darkModeRaw == "ON"
    }
    private var useBlackBackground: Bool { useDarkTheme && pureBlack }
    private var isExpanded: Bool { sheetProgress >= 0.999 }
    private var isCollapsed: Bool { sheetProgress <= 0.001 }
    private var isLoading: Bool { playbackState == .buffering || sliderPosition != nil }
    private var seekEnabled: Bool { duration > 0 && duration != OTPPlayerConstants.timeUnset }
    private var changeBound: CGFloat { expandedBound / 3 } // state.expandedBound / 3 (kept, as in Kotlin)

    private var onBackgroundColor: Color {
        // DEFAULT -> secondary, else onSurface (dark) / onPrimary (light)
        if playerBackgroundStyle == .default { return OTPPlayerSheetColors.secondary }
        return useDarkTheme ? OTPPlayerSheetColors.onSurface : OTPPlayerSheetColors.onPrimary
    }

    // TextBackgroundColor / icBackgroundColor when-branches, verbatim.
    private var textBackgroundColor: Color {
        if playerDesignStyle == .v7 { return .white }
        switch playerBackgroundStyle {
        case .default: return OTPPlayerSheetColors.onBackground
        case .blur, .gradient, .coloring, .blurGradient, .glow, .glowAnimated, .custom, .spotify:
            return .white
        }
    }
    private var icBackgroundColor: Color {
        if playerDesignStyle == .v7 { return .black }
        switch playerBackgroundStyle {
        case .default: return OTPPlayerSheetColors.surface
        case .blur, .gradient, .coloring, .blurGradient, .glow, .glowAnimated, .custom, .spotify:
            return .black
        }
    }
    // (textButtonColor, iconButtonColor) by PlayerButtonsStyle, V7 forces white/black.
    private var textButtonColor: Color {
        if playerDesignStyle == .v7 { return .white }
        return playerButtonsStyle == .default ? textBackgroundColor : OTPPlayerSheetColors.secondary
    }
    private var iconButtonColor: Color {
        if playerDesignStyle == .v7 { return .black }
        return playerButtonsStyle == .default ? icBackgroundColor : OTPPlayerSheetColors.onSecondary
    }

    // dynamicQueuePeekHeight: V5 -> 0, codec shown -> 88, else QueuePeekHeight(64).
    private var dynamicQueuePeekHeight: CGFloat {
        if playerDesignStyle == .v5 { return 0 }
        if showCodecOnPlayer { return 88 }
        return OTPPlayerConstants.queuePeekHeight
    }

    private func resetAodTimer() {
        lastInteractionTimeMs = Int64(Date().timeIntervalSince1970 * 1000)
        if isAodActive { isAodActive = false }
    }
    private func collapseSoft() {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.92)) { sheetProgress = 0 }
    }
    private func expandSoft() {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.92)) { sheetProgress = 1 }
    }
    private func expandQueueSoft() {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.92)) { queueProgress = 1 }
    }
    private func collapseQueueSoft() {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.92)) { queueProgress = 0 }
    }
    private func expandLyricsSoft() {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.92)) { lyricsProgress = 1 }
    }
    private func collapseLyricsSoft() {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.92)) { lyricsProgress = 0 }
    }

    // onSliderValueChange / onSliderValueChangeFinished (rememberUpdatedState
    // in Kotlin; SwiftUI closures capture current state equivalently).
    private func onSliderValueChange(_ value: Int64) {
        isUserSeeking = true
        sliderPosition = value
    }
    private func onSliderValueChangeFinished() {
        if let target = sliderPosition {
            let isTransitioning = currentMediaId() != mediaMetadata?.id
            if isTransitioning {
                // During crossfade, seek in the NEXT song (the one UI shows):
                // skip to it and then seek.
                onSeekToNext()
                onSeekTo(target)
            } else {
                onSeekTo(target)
            }
            position = target
        }
        isUserSeeking = false
    }

    // enrichedMetadata: fill album from DB when metadata has none.
    private var enrichedMetadata: OTPPlayerMetadata? {
        guard var meta = mediaMetadata else { return nil }
        if meta.album != nil { return meta }
        if let dbAlbum = currentSongAlbum {
            meta.album = OTPAlbumRef(id: dbAlbum.id, title: dbAlbum.title)
        } else if let dbAlbumId = currentSongAlbumId {
            meta.album = OTPAlbumRef(id: dbAlbumId, title: currentSongAlbumName)
        }
        return meta
    }

    // BottomSheet backgroundColor: fade out over the first 20% of expansion
    // (progress < 0.2 -> alpha 1 - (0.2-progress)/0.2) in every branch.
    private var sheetBackgroundColor: Color {
        let progress = min(max(sheetProgress, 0), 1)
        let fadeProgress = progress < 0.2 ? min(max((0.2 - progress) / 0.2, 0), 1) : 0
        let alpha = 1 - fadeProgress
        if enableLiquidGlass {
            let base = useBlackBackground ? Color.black : OTPPlayerSheetColors.surface
            return base.opacity(alpha)
        }
        if playerDesignStyle == .v7 {
            return Color.black.opacity(alpha)
        }
        switch playerBackgroundStyle {
        case .blur, .gradient:
            return OTPPlayerSheetColors.surface.opacity(alpha)
        default:
            return (useBlackBackground ? Color.black : OTPPlayerSheetColors.surface).opacity(alpha)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let safeBottom = geo.safeAreaInsets.bottom
            // dismissedBound = dynamicQueuePeekHeight + systemBars bottom padding
            let queueCollapsedBound = dynamicQueuePeekHeight + safeBottom
            ZStack(alignment: .bottom) {
                sheetBackgroundColor.ignoresSafeArea()

                if isCollapsed {
                    // collapsedContent = { MiniPlayer(...) }
                    miniPlayer()
                        .frame(height: collapsedBound)
                        .contentShape(Rectangle())
                        .onTapGesture { expandSoft() }
                        .gesture(sheetDragGesture(height: geo.size.height))
                } else {
                    expandedContent(size: geo.size, queueCollapsedBound: queueCollapsedBound)
                        .opacity(min(max(sheetProgress * 1.25, 0), 1))
                        .offset(y: (1 - sheetProgress) * geo.size.height * 0.35)
                }

                // Queue sheet (peek = queueCollapsedBound when collapsed).
                if !isCollapsed {
                    queueSheet(size: geo.size, collapsedBound: queueCollapsedBound)
                    lyricsSheet(size: geo.size)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .focusable()
        .focused($sheetFocused)
        // player_fullscreen: hide system bars while expanded.
        // iOS-impossible: WindowInsetsController transient-bars-by-swipe;
        // nearest equivalent is statusBarHidden + home-indicator auto-hide.
        .statusBarHidden(isExpanded && playerFullscreen)
        .persistentSystemOverlays(isExpanded && playerFullscreen ? .hidden : .automatic)
        // BackHandler: lyrics -> queue -> player, collapseSoft in that order.
        // iOS has no hardware back; Escape key + swipe-down replicate it.
        .onKeyPress(.escape) {
            if lyricsProgress > 0.001 { collapseLyricsSoft(); return .handled }
            if queueProgress > 0.001 { collapseQueueSoft(); return .handled }
            if !isCollapsed { collapseSoft(); return .handled }
            return .ignored
        }
        .onKeyPress(phases: .down) { press in handleKey(press) }
        .sheet(isPresented: $showSleepTimerDialog) { sleepTimerDialog }
        .sheet(isPresented: $showChoosePlaylistDialog) { choosePlaylistDialog() }
        .task(id: mediaMetadata?.id) { await fetchCanvas() }
        .task(id: "\(mediaMetadata?.id ?? "")|\(playerBackgroundRaw)|\(playerDesignStyleRaw)") {
            await extractGradients()
        }
        .task(id: "\(mediaMetadata?.id ?? "")|\(playbackState.rawValue)") { await pollPosition() }
        .task(id: sleepTimerEnabled) { await pollSleepTimer() }
        .task(id: "\(aodAutoTimeoutSeconds)|\(isExpanded)|\(lastInteractionTimeMs)|\(isAodActive)") {
            await runAodTimer()
        }
        .onChange(of: isExpanded) { _, expanded in
            if expanded {
                lastInteractionTimeMs = Int64(Date().timeIntervalSince1970 * 1000)
                isAodActive = false
                sheetFocused = true
            }
        }
        .onChange(of: mediaMetadata?.id) { _, _ in
            // rememberSaveable(mediaMetadata?.id) position/duration/slider reset
            position = currentPositionMs()
            duration = currentDurationMs()
            sliderPosition = nil
            isUserSeeking = false
            let currentThumbnail = mediaMetadata?.thumbnailUrl
            if currentThumbnail != previousThumbnailUrl {
                previousThumbnailUrl = currentThumbnail
                previousGradientColors = gradientColors
            }
        }
    }

    // Modifier.onKeyEvent: only KeyDown, only when not collapsed; any
    // KeyDown resets the AOD timer. iOS: hardware keyboard only.
    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        resetAodTimer()
        if isCollapsed { return .ignored }
        let now = Int64(ProcessInfo.processInfo.systemUptime * 1000) // SystemClock.uptimeMillis()
        switch press.key {
        case .leftArrow:
            if incrementalSeekSkipEnabled && now - lastKeyboardTapTime < 1000 {
                keyboardSkipMultiplier += 1
            } else {
                keyboardSkipMultiplier = 1
            }
            lastKeyboardTapTime = now
            let skipAmount = 5000 * Int64(keyboardSkipMultiplier)
            onSeekTo(max(currentPositionMs() - skipAmount, 0))
            return .handled
        case .rightArrow:
            if incrementalSeekSkipEnabled && now - lastKeyboardTapTime < 1000 {
                keyboardSkipMultiplier += 1
            } else {
                keyboardSkipMultiplier = 1
            }
            lastKeyboardTapTime = now
            let skipAmount = 5000 * Int64(keyboardSkipMultiplier)
            onSeekTo(min(currentPositionMs() + skipAmount, currentDurationMs()))
            return .handled
        case .upArrow:
            onVolumeChange(min(playerVolume + 0.05, 1))
            return .handled
        case .downArrow:
            onVolumeChange(max(playerVolume - 0.05, 0))
            return .handled
        case .space:
            onTogglePlayPause()
            return .handled
        case KeyEquivalent("n"), KeyEquivalent("N"):
            if press.modifiers.contains(.shift) { onSeekToNext(); return .handled }
            return .ignored
        case KeyEquivalent("p"), KeyEquivalent("P"):
            if press.modifiers.contains(.shift) { onSeekToPrevious(); return .handled }
            return .ignored
        case KeyEquivalent("l"), KeyEquivalent("L"):
            onToggleLike()
            return .handled
        default:
            return .ignored
        }
    }

    // LaunchedEffect(mediaMetadata?.id) canvas fetch, CanvasSource.AUTO.
    private func fetchCanvas() async {
        guard let metadata = mediaMetadata else { return }
        let songTitle = metadata.title
        if songTitle.trimmingCharacters(in: .whitespaces).isEmpty { return }
        let artistName = metadata.artists.map(\.name).joined(separator: ", ")
        if artistName.trimmingCharacters(in: .whitespaces).isEmpty { return }
        if canvasFetchInFlight { return }
        canvasFetchInFlight = true
        let fetched = await fetchCanvasArtwork(songTitle, artistName, metadata.album?.title)
        // Timber.d("🎵 Player - Canvas cargado: ...") — logging only, no UI.
        canvasArtworkUrl = fetched ?? canvasAnimationUrl
        canvasFetchInFlight = false
    }

    // LaunchedEffect gradient extraction for SPOTIFY design or
    // SPOTIFY/GRADIENT/COLORING/BLUR_GRADIENT/GLOW/GLOW_ANIMATED background,
    // with per-song cache; fallback [surface, surfaceVariant].
    private func extractGradients() async {
        let needsGradient = playerDesignStyle == .spotify
            || playerBackgroundStyle == .spotify
            || playerBackgroundStyle == .gradient
            || playerBackgroundStyle == .coloring
            || playerBackgroundStyle == .blurGradient
            || playerBackgroundStyle == .glow
            || playerBackgroundStyle == .glowAnimated
        guard needsGradient, let metadata = mediaMetadata,
              let thumbnailUrl = metadata.thumbnailUrl else {
            gradientColors = []
            return
        }
        if let cached = gradientColorsCache[metadata.id] {
            gradientColors = cached
            return
        }
        // ImageRequest size PlayerColorExtractor.Config.IMAGE_SIZE,
        // Palette maximumColorCount/resizeBitmapArea — inside injected extractor.
        let extracted = await extractGradientColors(thumbnailUrl)
        if extracted.isEmpty {
            gradientColors = [OTPPlayerSheetColors.surface, OTPPlayerSheetColors.surfaceVariant]
        } else {
            gradientColorsCache[metadata.id] = extracted
            gradientColors = extracted
        }
    }

    // LaunchedEffect(mediaMetadata?.id, playbackState) 100ms position poll,
    // incl. crossfade-transition position and seekbar settle tolerance.
    private func pollPosition() async {
        let startTime = ProcessInfo.processInfo.systemUptime // elapsedRealtime
        if playbackState == .ready {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000) // delay(100)
                let isTransitioning = currentMediaId() != mediaMetadata?.id
                let currentPlayerPosition = currentPositionMs()
                let currentPlayerDuration = currentDurationMs()
                if isTransitioning {
                    let elapsedSinceStart = Int64((ProcessInfo.processInfo.systemUptime - startTime) * 1000)
                    position = elapsedSinceStart
                    if let meta = mediaMetadata {
                        let metaDuration = Int64(meta.duration) * 1000
                        duration = metaDuration > 0 ? metaDuration : 0
                    }
                } else {
                    position = currentPlayerPosition
                    duration = currentPlayerDuration
                    if !isUserSeeking, let targetPosition = sliderPosition {
                        let clampedTargetPosition: Int64
                        if currentPlayerDuration > 0
                            && currentPlayerDuration != OTPPlayerConstants.timeUnset {
                            clampedTargetPosition = min(max(targetPosition, 0), currentPlayerDuration)
                        } else {
                            clampedTargetPosition = max(targetPosition, 0)
                        }
                        if abs(currentPlayerPosition - clampedTargetPosition)
                            <= OTPPlayerConstants.seekbarSettleToleranceMs {
                            sliderPosition = nil
                        }
                    }
                }
            }
        } else {
            if let meta = mediaMetadata {
                let metaDuration = Int64(meta.duration) * 1000
                duration = metaDuration > 0 ? metaDuration : 0
            }
            let currentPlayerPosition = currentPositionMs()
            if sliderPosition == nil && currentPlayerPosition > 0 {
                position = currentPlayerPosition
            }
        }
    }

    // LaunchedEffect(sleepTimerEnabled) 1s countdown.
    private func pollSleepTimer() async {
        guard sleepTimerEnabled else { return }
        while !Task.isCancelled {
            if sleepTimerPauseWhenSongEnd {
                sleepTimerTimeLeft = currentDurationMs() - currentPositionMs()
            } else {
                sleepTimerTimeLeft = sleepTimerTriggerTimeMs
                    - Int64(Date().timeIntervalSince1970 * 1000)
            }
            try? await Task.sleep(nanoseconds: 1_000_000_000) // delay(1000L)
        }
    }

    // AOD auto-activation: delay(100) loop, navigate("always_on_display").
    private func runAodTimer() async {
        guard aodAutoTimeoutSeconds > 0, isExpanded, !isAodActive else { return }
        try? await Task.sleep(nanoseconds: 100_000_000)
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 100_000_000)
            let elapsedSeconds = Float(Int64(Date().timeIntervalSince1970 * 1000)
                - lastInteractionTimeMs) / 1000
            if elapsedSeconds >= Float(aodAutoTimeoutSeconds) {
                isAodActive = true
                onNavigate("always_on_display")
                break
            }
        }
    }

    // Sheet drag: swipe up expands, swipe down collapses; a hard swipe down
    // from collapsed dismisses -> onDismiss stopAndClearPlayback().
    private func sheetDragGesture(height: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                resetAodTimer()
                if sheetDragStart == nil { sheetDragStart = sheetProgress }
                let start = sheetDragStart ?? sheetProgress
                sheetProgress = min(max(start - Double(value.translation.height / max(height, 1)), 0), 1)
            }
            .onEnded { value in
                let start = sheetDragStart ?? sheetProgress
                sheetDragStart = nil
                if start <= 0.001 && value.translation.height > 80 {
                    onStopAndClearPlayback() // onDismiss
                    return
                }
                if sheetProgress > 0.35 || value.predictedEndTranslation.height < -120 {
                    expandSoft()
                } else {
                    collapseSoft()
                }
            }
    }

    // AlertDialog sleep timer (usePlatformDefaultWidth = false).
    // iOS: sheet; ToggleButton group -> pill buttons, same text/icons.
    private var sleepTimerDialog: some View {
        VStack(spacing: 0) {
            // icon: Surface(secondaryContainer, CircleShape) bedtime 28, padding 16
            Image(systemName: "moon.zzz.fill") // R.drawable.bedtime
                .font(.system(size: 28))
                .foregroundStyle(OTPPlayerSheetColors.onSurface)
                .padding(16)
                .background(OTPPlayerSheetColors.secondaryContainer)
                .clipShape(Circle())
                .padding(.top, 24)
            // title headlineSmallEmphasized, R.string.sleep_timer = "Sleep timer"
            Text("Sleep timer")
                .font(.poppins(24, weight: .semibold))
                .foregroundStyle(OTPPlayerSheetColors.onSurface)
                .padding(.top, 16)
            VStack(spacing: 0) {
                // displayMediumEmphasized primary, rounded minutes
                Text("\(Int(sleepTimerValue.rounded()))")
                    .font(.poppins(45, weight: .semibold))
                    .foregroundStyle(OTPPlayerSheetColors.primary)
                // R.plurals.minute one="1 minute" other="%d minutes", titleMedium
                Text(Int(sleepTimerValue.rounded()) == 1
                     ? "1 minute" : "\(Int(sleepTimerValue.rounded())) minutes")
                    .font(.poppins(16, weight: .medium))
                    .foregroundStyle(OTPPlayerSheetColors.onSurface)
                Spacer().frame(height: 20)
                // Slider 5f..120f, steps = (120-5)/5 - 1 = 22 (5-minute steps)
                Slider(value: $sleepTimerValue, in: 5...120, step: 5)
                    .tint(OTPPlayerSheetColors.primary)
                    .frame(maxWidth: .infinity)
                Spacer().frame(height: 20)
                // ToggleButton music_note + R.string.end_of_song = "End of song"
                Button {
                    showSleepTimerDialog = false
                    onSleepTimerStart(-1)
                } label: {
                    HStack(spacing: 8) { // ToggleButtonDefaults.IconSpacing
                        Image(systemName: "music.note") // R.drawable.music_note
                        Text("End of song").font(.poppins(14, weight: .medium))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(OTPPlayerSheetColors.surfaceContainerHigh)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(OTPPlayerSheetColors.onSurface)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 16)
            // dismissButton: connected Cancel / OK ToggleButtons
            // (ButtonGroupDefaults.ConnectedSpaceBetween = 2, leading/trailing shapes)
            HStack(spacing: 2) {
                Button {
                    showSleepTimerDialog = false
                } label: {
                    Text("Cancel") // android.R.string.cancel
                        .font(.poppins(14, weight: .medium))
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(OTPPlayerSheetColors.surfaceContainerHigh)
                        .clipShape(UnevenRoundedRectangle(
                            topLeadingRadius: 999, bottomLeadingRadius: 999,
                            bottomTrailingRadius: 4, topTrailingRadius: 4))
                }
                .buttonStyle(.plain)
                Button {
                    showSleepTimerDialog = false
                    onSleepTimerStart(Int(sleepTimerValue.rounded()))
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill") // R.drawable.play
                        Text("OK").font(.poppins(14, weight: .medium)) // android.R.string.ok
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(OTPPlayerSheetColors.primary)
                    .clipShape(UnevenRoundedRectangle(
                        topLeadingRadius: 4, bottomLeadingRadius: 4,
                        bottomTrailingRadius: 999, topTrailingRadius: 999))
                }
                .buttonStyle(.plain)
                .foregroundStyle(OTPPlayerSheetColors.onPrimary)
            }
            .foregroundStyle(OTPPlayerSheetColors.onSurface)
            .padding(.top, 24)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .presentationDetents([.medium])
        .presentationBackground(OTPPlayerSheetColors.surfaceContainer)
    }

    // MARK: Expanded content: PlayerBackground + orientation/design branches

    @ViewBuilder
    private func expandedContent(size: CGSize, queueCollapsedBound: CGFloat) -> some View {
        let isLandscape = size.width > size.height // Configuration.ORIENTATION_LANDSCAPE
        ZStack {
            // if (!state.isCollapsed && design != V5 && design != V7) PlayerBackground(...)
            if playerDesignStyle != .v5 && playerDesignStyle != .v7 {
                playerBackground(gradientColors)
                    .ignoresSafeArea()
            }
            if isLandscape {
                landscapeContent(size: size, queueCollapsedBound: queueCollapsedBound)
            } else {
                portraitContent(size: size, queueCollapsedBound: queueCollapsedBound)
            }
        }
        .frame(width: size.width, height: size.height)
        // Swipe-down to collapse (BottomSheet drag / nested scroll equivalent).
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    if value.translation.height > 110
                        && abs(value.translation.height) > abs(value.translation.width) {
                        collapseSoft()
                    }
                }
        )
    }

    // V5 "Little" player, shared by landscape (direct) and portrait
    // (wrapped in LandscapeLikeBox). primaryContainer bg, primary 0.28
    // progress overlay from top, overlay gestures, systemBars padding.
    @ViewBuilder
    private func littlePlayer(size: CGSize, rotated: Bool) -> some View {
        let littleBackground = OTPPlayerSheetColors.primaryContainer
        let littleTextColor = OTPPlayerSheetColors.onPrimaryContainer
        let displayPositionMs = sliderPosition ?? position
        let progressFraction: CGFloat = (duration <= 0
            || duration == OTPPlayerConstants.timeUnset)
            ? 0 : min(max(CGFloat(displayPositionMs) / CGFloat(duration), 0), 1)
        ZStack(alignment: .topLeading) {
            littleBackground.ignoresSafeArea()
            // fillMaxWidth + fillMaxHeight(progressFraction), TopStart
            OTPPlayerSheetColors.primary.opacity(0.28)
                .frame(width: size.width, height: size.height * progressFraction)
            Group {
                if let metadata = enrichedMetadata {
                    let content = OTPLittlePlayerContent(
                        mediaMetadata: metadata,
                        sliderPosition: sliderPosition,
                        positionMs: position,
                        durationMs: duration,
                        textColor: littleTextColor,
                        liked: currentSongLiked,
                        onCollapse: { collapseSoft() },
                        onToggleLike: onToggleLike,
                        onExpandQueue: { expandQueueSoft() },
                        onMenuClick: { onShowPlayerMenu(metadata) }
                    )
                    if rotated {
                        OTPLandscapeLikeBox { content }
                    } else {
                        content
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            .modifier(OTPLittlePlayerOverlayGestures(
                seekEnabled: seekEnabled,
                durationMs: duration,
                progressFraction: progressFraction,
                canSkipPrevious: canSkipPrevious,
                canSkipNext: canSkipNext,
                onSeekToPositionMs: { onSliderValueChange($0) },
                onSeekFinished: { onSliderValueChangeFinished() },
                onSkipPrevious: onSeekToPrevious,
                onSkipNext: onSeekToNext
            ))
        }
        .frame(width: size.width, height: size.height)
    }

    @ViewBuilder
    private func landscapeContent(size: CGSize, queueCollapsedBound: CGFloat) -> some View {
        if playerDesignStyle == .v5 {
            littlePlayer(size: size, rotated: false)
        } else if playerDesignStyle == .v7 {
            ZStack(alignment: .bottom) {
                OTPV7PlayerBackdrop(
                    thumbnailUrl: mediaMetadata?.thumbnailUrl,
                    disableBlur: disableBlur,
                    label: "v7BackdropLandscape"
                )
                VStack(spacing: 0) {
                    if let metadata = enrichedMetadata {
                        controlsContent(metadata)
                    }
                    Spacer().frame(height: 16)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, queueCollapsedBound)
            }
        } else if playerDesignStyle == .v8 {
            ZStack(alignment: .bottom) {
                // label in Kotlin landscape branch is literally "v8BackdropPortrait"
                v8Backdrop(mediaMetadata?.thumbnailUrl,
                           canvasArtworkUrl ?? canvasAnimationUrl, isPlaying)
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    if let metadata = enrichedMetadata {
                        // SliderStyle.Thick, white/black colors, currentFormat,
                        // nextUpMetadata, queue expand, volume — inside slot.
                        v8ControlsContent(metadata)
                    }
                    Spacer().frame(height: 16)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, queueCollapsedBound)
            }
        } else if playerDesignStyle == .spotify {
            spotifyContentView(size: size, queueCollapsedBound: queueCollapsedBound)
        } else {
            // Default landscape: Row, thumbnail weight 1 (screenWidth * 0.4),
            // controls weight 1, bottom padding queueCollapsedBound + 48.
            HStack(spacing: 0) {
                ZStack {
                    thumbnail(isExpanded)
                        .frame(width: size.width * 0.4, height: size.width * 0.4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    if let metadata = enrichedMetadata {
                        controlsContent(metadata)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.bottom, queueCollapsedBound + 48)
        }
    }

    @ViewBuilder
    private func portraitContent(size: CGSize, queueCollapsedBound: CGFloat) -> some View {
        if playerDesignStyle == .v5 {
            littlePlayer(size: size, rotated: true)
        } else if playerDesignStyle == .v7 {
            ZStack(alignment: .bottom) {
                OTPV7PlayerBackdrop(
                    thumbnailUrl: mediaMetadata?.thumbnailUrl,
                    disableBlur: disableBlur,
                    label: "v7BackdropPortrait"
                )
                VStack(spacing: 0) {
                    if let metadata = enrichedMetadata {
                        controlsContent(metadata)
                    }
                    Spacer().frame(height: 24)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, queueCollapsedBound)
            }
        } else if playerDesignStyle == .v8 {
            // V8 - Apple Music Style (Portrait)
            ZStack(alignment: .bottom) {
                v8Backdrop(mediaMetadata?.thumbnailUrl,
                           canvasArtworkUrl ?? canvasAnimationUrl, isPlaying)
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    if let metadata = enrichedMetadata {
                        v8ControlsContent(metadata)
                    }
                    Spacer().frame(height: 24)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, queueCollapsedBound)
            }
        } else if playerDesignStyle == .spotify {
            spotifyContentView(size: size, queueCollapsedBound: queueCollapsedBound)
        } else {
            defaultPortraitContent(size: size, queueCollapsedBound: queueCollapsedBound)
        }
    }

    // SPOTIFY branch (identical landscape/portrait in Kotlin): black bg,
    // backdrop accent = gradientColors.firstOrNull() ?: surfaceContainer,
    // scroll column padding horizontal 24, bottom queueCollapsedBound + 28,
    // Spacer 22, collapsed header fades in (180ms) when scroll > 400.
    @ViewBuilder
    private func spotifyContentView(size: CGSize, queueCollapsedBound: CGFloat) -> some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            spotifyBackdrop(mediaMetadata?.thumbnailUrl,
                            gradientColors.first ?? OTPPlayerSheetColors.surfaceContainer)
                .ignoresSafeArea()
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    Spacer().frame(height: 22)
                    if let metadata = mediaMetadata {
                        // SpotifyPlayerContent(position = sliderPosition ?: position,
                        // isLoading = playbackState != READY && != ENDED, lyricsPreview,
                        // seek/play/prev/next/shuffle/repeat/lyrics/queue/collapse/
                        // artist/menu/like/addToPlaylist/details callbacks — slot).
                        spotifyContent(metadata)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, queueCollapsedBound + 28)
                .background(
                    GeometryReader { inner in
                        Color.clear.preference(
                            key: OTPPlayerScrollOffsetKey.self,
                            value: -inner.frame(in: .named("otpSpotifyScroll")).minY)
                    }
                )
            }
            .coordinateSpace(name: "otpSpotifyScroll")
            .onPreferenceChange(OTPPlayerScrollOffsetKey.self) { spotifyScrollOffset = $0 }

            if let metadata = mediaMetadata, spotifyScrollOffset > 400 {
                spotifyCollapsedHeader(metadata)
                    .transition(.opacity.animation(.easeInOut(duration: 0.18))) // fadeIn/fadeOut tween(180)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: spotifyScrollOffset > 400)
    }

    @ViewBuilder
    private func defaultPortraitContent(size: CGSize, queueCollapsedBound: CGFloat) -> some View {
        OTPDefaultPortraitContent(
            mediaMetadata: mediaMetadata,
            enrichedMetadata: enrichedMetadata,
            isExpanded: isExpanded,
            wakeWordEnabled: wakeWordEnabled,
            currentPositionMs: currentPositionMs,
            onSeekTo: onSeekTo,
            onPlay: onPlay,
            onPause: onPause,
            onCollapse: { collapseSoft() },
            onNavigate: onNavigate,
            onToggleWakeWord: onToggleWakeWord,
            resolveVideoStream: resolveVideoStream,
            thumbnail: thumbnail,
            controlsContent: controlsContent,
            inlineVideoContent: inlineVideoContent,
            animatedAiBotIcon: animatedAiBotIcon
        )
        .padding(.bottom, queueCollapsedBound)
    }

    // MARK: Queue + Lyrics sheets (peek logic)

    // Queue(state = queueSheetState, backgroundColor = black if pureBlack
    // else surfaceContainer, onBackgroundColor, TextBackgroundColor,
    // text/icon button colors, onShowLyrics = lyrics expand, pureBlack).
    // Collapsed bound = dynamicQueuePeekHeight + systemBars bottom; drag up
    // expands, drag down collapses back to the peek.
    @ViewBuilder
    private func queueSheet(size: CGSize, collapsedBound: CGFloat) -> some View {
        let queueOnBackgroundColor = useBlackBackground
            ? Color.white : OTPPlayerSheetColors.onSurface
        let queueSurfaceColor = useBlackBackground
            ? Color.black : OTPPlayerSheetColors.surface
        // (queueTextButtonColor, queueIconButtonColor) — computed in Kotlin
        // but the Queue call passes textButtonColor/iconButtonColor; kept here.
        let queueTextButtonColor = playerButtonsStyle == .default
            ? queueOnBackgroundColor : OTPPlayerSheetColors.secondary
        let queueIconButtonColor = playerButtonsStyle == .default
            ? queueSurfaceColor : OTPPlayerSheetColors.onSecondary
        let _ = (queueTextButtonColor, queueIconButtonColor, onBackgroundColor,
                 textButtonColor, iconButtonColor, textBackgroundColor,
                 downloadStateLabel, sleepTimerTimeLeft, changeBound,
                 previousGradientColors, playerCustomImageUri, playerCustomBlur,
                 playerCustomContrast, playerCustomBrightness, blurRadius,
                 sliderStyle, repeatMode, shuffleModeEnabled, canSkipPrevious,
                 canSkipNext, playerVolume, currentFormatLabel, currentLyricsText,
                 nextUpMetadata, currentSongArtists, lyricsSyncOffset)
        let visibleHeight = collapsedBound
            + (size.height - collapsedBound) * CGFloat(queueProgress)
        VStack(spacing: 0) {
            // Peek handle area (Queue collapsed content lives in slot below).
            Capsule()
                .fill(queueOnBackgroundColor.opacity(0.35))
                .frame(width: 36, height: 4)
                .padding(.top, 8)
                .padding(.bottom, 4)
            queueContent()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: size.width, height: max(visibleHeight, 0))
        .background(useBlackBackground ? Color.black : OTPPlayerSheetColors.surfaceContainer)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 24))
        .gesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in
                    if queueDragStart == nil { queueDragStart = queueProgress }
                    let start = queueDragStart ?? queueProgress
                    queueProgress = min(max(
                        start - Double(value.translation.height / max(size.height, 1)), 0), 1)
                }
                .onEnded { value in
                    queueDragStart = nil
                    if queueProgress > 0.35 || value.predictedEndTranslation.height < -120 {
                        expandQueueSoft()
                    } else {
                        collapseQueueSoft()
                    }
                }
        )
        .opacity(dynamicQueuePeekHeight == 0 && queueProgress <= 0.001 ? 0 : 1)
    }

    // Lyrics BottomSheet: collapsed bound 0 (fully hidden), background
    // surface/black at alpha = lyricsSheetState.progress; liquid-glass
    // blurred artwork (cloudy radius 90, alpha 0.42 * progress);
    // LyricsScreen(onBackClick = collapseSoft, lyricsSyncOffset).
    @ViewBuilder
    private func lyricsSheet(size: CGSize) -> some View {
        if let metadata = mediaMetadata, lyricsProgress > 0.001 {
            ZStack {
                (useBlackBackground ? Color.black : OTPPlayerSheetColors.surface)
                    .opacity(lyricsProgress)
                    .ignoresSafeArea()
                if enableLiquidGlass && !disableBlur,
                   let thumb = metadata.thumbnailUrl, !thumb.isEmpty,
                   let url = URL(string: thumb) {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color.clear
                    }
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .blur(radius: 90) // cloudy(radius = 90)
                    .opacity(0.42 * lyricsProgress)
                    .ignoresSafeArea()
                }
                lyricsContent(metadata)
                    .frame(width: size.width, height: size.height)
            }
            .offset(y: (1 - lyricsProgress) * size.height)
            .gesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        if lyricsDragStart == nil { lyricsDragStart = lyricsProgress }
                        let start = lyricsDragStart ?? lyricsProgress
                        lyricsProgress = min(max(
                            start - Double(value.translation.height / max(size.height, 1)), 0), 1)
                    }
                    .onEnded { value in
                        lyricsDragStart = nil
                        if lyricsProgress > 0.35
                            || value.predictedEndTranslation.height < -120 {
                            expandLyricsSoft()
                        } else {
                            collapseLyricsSoft() // onDismiss: no-op in Kotlin
                        }
                    }
            )
        }
    }
}

private struct OTPPlayerScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// MARK: - Default portrait column (Song/Video pill, thumbnail/video, controls, quick pills)

struct OTPDefaultPortraitContent: View {
    var mediaMetadata: OTPPlayerMetadata?
    var enrichedMetadata: OTPPlayerMetadata?
    var isExpanded: Bool
    var wakeWordEnabled: Bool
    var currentPositionMs: () -> Int64
    var onSeekTo: (Int64) -> Void
    var onPlay: () -> Void
    var onPause: () -> Void
    var onCollapse: () -> Void
    var onNavigate: (String) -> Void
    var onToggleWakeWord: () -> Void
    var resolveVideoStream: (String, String, String) async -> String?
    var thumbnail: (Bool) -> AnyView
    var controlsContent: (OTPPlayerMetadata) -> AnyView
    var inlineVideoContent: (String) -> AnyView
    var animatedAiBotIcon: () -> AnyView

    // remember(mediaMetadata?.id) inline video state
    @State private var inlineVideoMode = false
    @State private var videoStartSec: Int64 = 0
    @State private var videoOpenedAtMs: Int64 = 0
    @State private var resolvedStreamUrl: String? = nil
    @State private var videoError: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            songVideoPill
            ZStack {
                if inlineVideoMode, let vidId = mediaMetadata?.id, !vidId.isEmpty {
                    inlineVideoBox(vidId: vidId)
                } else {
                    thumbnail(isExpanded)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let metadata = enrichedMetadata {
                controlsContent(metadata)
            }
            quickPills
            Spacer().frame(height: 22)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: mediaMetadata?.id) { _, _ in
            inlineVideoMode = false
            videoStartSec = 0
            videoOpenedAtMs = 0
            resolvedStreamUrl = nil
            videoError = nil
        }
    }

    // Song / Video switch pill directly above cover (synced playback):
    // white 0.14 capsule, padding 3, spacedBy 4, top 10 bottom 6;
    // selected = primary/onPrimary, labelLarge SemiBold, padding 18x7.
    private var songVideoPill: some View {
        HStack(spacing: 4) {
            ForEach([false, true], id: \.self) { isVid in
                let selected = inlineVideoMode == isVid
                Button {
                    if isVid && !inlineVideoMode {
                        videoStartSec = max(currentPositionMs() / 1000, 0)
                        videoOpenedAtMs = Int64(Date().timeIntervalSince1970 * 1000)
                        onPause()
                        inlineVideoMode = true
                    } else if !isVid && inlineVideoMode {
                        let elapsedMs = max(
                            Int64(Date().timeIntervalSince1970 * 1000) - videoOpenedAtMs, 0)
                        onSeekTo(videoStartSec * 1000 + elapsedMs)
                        onPlay()
                        inlineVideoMode = false
                    }
                } label: {
                    Text(isVid ? "Video" : "Song")
                        .font(.poppins(14, weight: .semibold)) // labelLarge
                        .foregroundStyle(selected
                            ? OTPPlayerSheetColors.onPrimary
                            : Color.white.opacity(0.9))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 7)
                        .background(selected ? OTPPlayerSheetColors.primary : Color.clear)
                        .clipShape(Capsule()) // RoundedCornerShape(999.dp)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color.white.opacity(0.14))
        .clipShape(Capsule())
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    // Inline video: resolve stream, 16:9 black box, padding horizontal 24,
    // radius 20; spinner 32 primary; error bodySmall white 0.8.
    // iOS-impossible: ExoPlayer MergingMediaSource(video+audio) + PlayerView
    // controller; injected inlineVideoContent (AVPlayer) plays resolved URL
    // from videoStartSec. DisposableEffect stop/release = slot teardown.
    @ViewBuilder
    private func inlineVideoBox(vidId: String) -> some View {
        ZStack {
            Color.black
            if let url = resolvedStreamUrl {
                inlineVideoContent(url)
            } else if let error = videoError {
                Text(error)
                    .font(.poppins(12)) // bodySmall
                    .foregroundStyle(Color.white.opacity(0.8))
            } else {
                ProgressView() // CircularProgressIndicator 32, primary
                    .controlSize(.large)
                    .tint(OTPPlayerSheetColors.primary)
                    .frame(width: 32, height: 32)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .task(id: vidId) {
            videoError = nil
            resolvedStreamUrl = nil
            let stream = await resolveVideoStream(
                mediaMetadata?.title ?? "",
                mediaMetadata?.artists.map(\.name).joined(separator: ", ") ?? "",
                vidId)
            if let stream {
                resolvedStreamUrl = stream
            } else {
                videoError = "Video stream unavailable for this track"
            }
        }
    }

    // Quick Song/Video switch + Ask AI + Wake Word pills:
    // fillMaxWidth, padding horizontal 24 vertical 10, spacedBy 8 centered,
    // FilledTonalButton x3. Wake toggle needs RECORD_AUDIO permission +
    // always-on wake word: iOS-impossible in background; injected closure
    // handles foreground speech recognition / permission prompt.
    private var quickPills: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            tonalButton {
                onCollapse()
                onNavigate("music_video")
            } label: {
                Text("Video").lineLimit(1)
            }
            tonalButton {
                onCollapse()
                onNavigate("ai_assistant")
            } label: {
                HStack(spacing: 6) {
                    animatedAiBotIcon().frame(width: 18, height: 18)
                    Text("Ask AI").lineLimit(1)
                }
            }
            tonalButton {
                onToggleWakeWord()
            } label: {
                Text(wakeWordEnabled ? "Wake On" : "Wake Off").lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
    }

    private func tonalButton<Label: View>(
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) -> some View {
        Button(action: action) {
            label()
                .font(.poppins(14, weight: .medium))
                .foregroundStyle(OTPPlayerSheetColors.onSurface)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(OTPPlayerSheetColors.secondaryContainer)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - V7PlayerBackdrop(thumbnailUrl, disableBlur, label, modifier)

struct OTPV7PlayerBackdrop: View {
    var thumbnailUrl: String?
    var disableBlur: Bool
    var label: String

    var body: some View {
        let cloudyRadius: CGFloat = 100
        let blurMaskStart = min(max(1 - OTPPlayerConstants.v7BackdropBlurHeightFraction, 0), 0.85)
        let blurMaskMid = min(max(blurMaskStart + 0.12, blurMaskStart), 0.95)
        let blurMaskSolid = min(max(blurMaskStart + 0.22, blurMaskMid), 1)
        let baseArtworkScale: CGFloat = disableBlur ? 1.03 : 1.06
        let baseArtworkAlpha: Double = disableBlur ? 0.72 : 0.82
        let surfaceTint = OTPPlayerSheetColors.surface

        GeometryReader { geo in
        ZStack {
            // AnimatedContent(thumbnailUrl, fadeIn(tween(900)) togetherWith fadeOut(tween(900)))
            Group {
                if let thumbnailUrl, let url = URL(string: thumbnailUrl) {
                    ZStack {
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFill() // ContentScale.Crop
                        } placeholder: {
                            Color.black
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .scaleEffect(baseArtworkScale)
                        .opacity(baseArtworkAlpha)

                        if !disableBlur {
                            // cloudy(100) + DstIn vertical mask:
                            // 0/blurMaskStart transparent, blurMaskMid black 0.6,
                            // blurMaskSolid/1 black. iOS: blur + gradient mask.
                            AsyncImage(url: url) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Color.clear
                            }
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .blur(radius: cloudyRadius)
                            .mask(
                                LinearGradient(
                                    stops: [
                                        .init(color: .clear, location: 0),
                                        .init(color: .clear, location: blurMaskStart),
                                        .init(color: .black.opacity(0.6), location: blurMaskMid),
                                        .init(color: .black, location: blurMaskSolid),
                                        .init(color: .black, location: 1),
                                    ],
                                    startPoint: .top, endPoint: .bottom)
                            )
                        }
                    }
                } else {
                    Color.black
                }
            }
            .id(thumbnailUrl ?? "otp-v7-none-\(label)")
            .transition(.opacity.animation(.easeInOut(duration: 0.9))) // tween(900)
            .animation(.easeInOut(duration: 0.9), value: thumbnailUrl)

            Color.black.opacity(0.08)

            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.18), location: 0),
                    .init(color: .clear, location: 0.34),
                    .init(color: .black.opacity(0.22), location: 0.64),
                    .init(color: .black.opacity(0.82), location: 1),
                ],
                startPoint: .top, endPoint: .bottom)

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .clear, location: 0.56),
                    .init(color: surfaceTint.opacity(0.16), location: 0.8),
                    .init(color: surfaceTint.opacity(0.3), location: 1),
                ],
                startPoint: .top, endPoint: .bottom)
        }
        .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
    }
}

// MARK: - LittlePlayerContent (V5)

struct OTPLittlePlayerContent: View {
    var mediaMetadata: OTPPlayerMetadata
    var sliderPosition: Int64?
    var positionMs: Int64
    var durationMs: Int64
    var textColor: Color
    var liked: Bool
    var onCollapse: () -> Void
    var onToggleLike: () -> Void
    var onExpandQueue: () -> Void
    var onMenuClick: () -> Void

    var body: some View {
        // BoxWithConstraints(fillMaxSize)
        GeometryReader { geo in
            let titleColor = textColor.opacity(0.95)
            let secondaryColor = textColor.opacity(0.6)
            let timeColor = textColor.opacity(0.85)
            let scale = min(max(min(geo.size.width / 420, geo.size.height / 260), 0.78), 1.15)
            let titleSize = 56 * scale
            let timeSize = 44 * scale
            let iconSize = 26 * scale
            let collapseIconSize = 28 * scale
            let horizontalPadding = 18 * scale
            let verticalPadding = 10 * scale
            let displayPositionMs = sliderPosition ?? positionMs
            let positionText = OTPPlayerTime.makeTimeString(displayPositionMs)
            let durationText = durationMs != OTPPlayerConstants.timeUnset
                ? OTPPlayerTime.makeTimeString(durationMs) : ""
            let timeText = durationText.isEmpty
                ? positionText : "\(positionText)/\(durationText)"
            let artistsText = mediaMetadata.artists.map(\.name).joined(separator: ", ")

            VStack(spacing: 0) {
                Spacer(minLength: 0) // Spacer(Modifier.weight(1f))
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        // AnimatedContent(title, fade) + basicMarquee.
                        // iOS-impossible: basicMarquee; ellipsis + fade on change.
                        Text(mediaMetadata.title)
                            .font(.poppins(titleSize, weight: .bold))
                            .foregroundStyle(titleColor)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .id(mediaMetadata.title)
                            .transition(.opacity)
                        Spacer().frame(height: 10 * scale)
                        if let albumTitle = mediaMetadata.album?.title,
                           !albumTitle.trimmingCharacters(in: .whitespaces).isEmpty {
                            Text(albumTitle)
                                .font(.poppins(14)) // bodyMedium
                                .foregroundStyle(secondaryColor)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .id(albumTitle)
                                .transition(.opacity)
                        }
                        if !artistsText.trimmingCharacters(in: .whitespaces).isEmpty {
                            Text("by - \(artistsText)")
                                .font(.poppins(14)) // bodyMedium
                                .foregroundStyle(secondaryColor)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .id(artistsText)
                                .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(.easeInOut(duration: 0.3), value: mediaMetadata.title)

                    Spacer().frame(width: 16 * scale)

                    Text(timeText)
                        .font(.poppins(timeSize, weight: .medium))
                        .foregroundStyle(timeColor)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(1)
                        .frame(minWidth: 140 * scale, alignment: .trailing)
                }
                .frame(maxWidth: .infinity)

                Spacer().frame(height: 14 * scale)
                Spacer().frame(height: 6 * scale)

                HStack(spacing: 0) {
                    // R.drawable.expand_more, tint textColor 0.8, no indication
                    Button(action: onCollapse) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: collapseIconSize))
                            .foregroundStyle(textColor.opacity(0.8))
                            .frame(width: collapseIconSize, height: collapseIconSize)
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)

                    // favorite / favorite_border, error 0.9 when liked else textColor 0.78
                    Button(action: onToggleLike) {
                        Image(systemName: liked ? "heart.fill" : "heart")
                            .font(.system(size: iconSize))
                            .foregroundStyle(liked
                                ? OTPPlayerSheetColors.error.opacity(0.9)
                                : textColor.opacity(0.78))
                            .frame(width: iconSize, height: iconSize)
                    }
                    .buttonStyle(.plain)

                    Spacer().frame(width: 18 * scale)

                    // R.drawable.queue_music
                    Button(action: onExpandQueue) {
                        Image(systemName: "list.bullet")
                            .font(.system(size: iconSize))
                            .foregroundStyle(textColor.opacity(0.78))
                            .frame(width: iconSize, height: iconSize)
                    }
                    .buttonStyle(.plain)

                    Spacer().frame(width: 18 * scale)

                    // R.drawable.more_vert
                    Button(action: onMenuClick) {
                        Image(systemName: "ellipsis")
                            .font(.system(size: iconSize))
                            .foregroundStyle(textColor.opacity(0.78))
                            .frame(width: iconSize, height: iconSize)
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
        }
    }
}

// MARK: - LandscapeLikeBox (measure swapped, rotate 90 degrees, clip)

struct OTPLandscapeLikeBox<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        GeometryReader { geo in
            // swappedConstraints: min/max width <-> height; placeWithLayer
            // transformOrigin (0,0), rotationZ 90, translationX = height.
            content()
                .frame(width: geo.size.height, height: geo.size.width)
                .rotationEffect(.degrees(90))
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped() // graphicsLayer { clip = true }
        }
    }
}

// MARK: - Modifier.littlePlayerOverlayGestures

struct OTPLittlePlayerOverlayGestures: ViewModifier {
    var seekEnabled: Bool
    var durationMs: Int64
    var progressFraction: CGFloat
    var canSkipPrevious: Bool
    var canSkipNext: Bool
    var onSeekToPositionMs: (Int64) -> Void
    var onSeekFinished: () -> Void
    var onSkipPrevious: () -> Void
    var onSkipNext: () -> Void

    @State private var lastTapUptimeMs: Int64 = 0
    @State private var lastTapPosition: CGPoint? = nil
    @State private var isSeeking = false
    @State private var seekAllowedFromDown = false

    // viewConfiguration.doubleTapTimeoutMillis / touchSlop (Android defaults)
    let doubleTapTimeoutMs: Int64 = 300 // not private: memberwise init access
    let touchSlop: CGFloat = 18

    func body(content: Content) -> some View {
        GeometryReader { geo in
            content
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            // awaitFirstDown: seek only if down inside the
                            // progress overlay (min height 24) and seekable.
                            if value.translation == .zero {
                                let minOverlayHeight: CGFloat = 24
                                let overlayHeight = max(
                                    progressFraction * geo.size.height, minOverlayHeight)
                                seekAllowedFromDown = seekEnabled
                                    && durationMs > 0
                                    && durationMs != OTPPlayerConstants.timeUnset
                                    && value.startLocation.y <= overlayHeight
                                isSeeking = false
                            }
                            if !isSeeking && seekAllowedFromDown {
                                let distance = hypot(value.translation.width,
                                                     value.translation.height)
                                if distance > touchSlop { isSeeking = true }
                            }
                            if isSeeking {
                                let fraction = geo.size.height > 0
                                    ? value.location.y / geo.size.height : 0
                                let clamped = min(max(fraction, 0), 1)
                                let targetMs = min(max(
                                    Int64((Double(durationMs) * Double(clamped)).rounded()),
                                    0), durationMs)
                                onSeekToPositionMs(targetMs)
                            }
                        }
                        .onEnded { value in
                            if isSeeking {
                                onSeekFinished()
                                lastTapUptimeMs = 0
                                lastTapPosition = nil
                            } else {
                                // Double tap: top half = previous, bottom = next.
                                let now = Int64(ProcessInfo.processInfo.systemUptime * 1000)
                                let upPosition = value.location
                                var isDoubleTap = false
                                if let previous = lastTapPosition {
                                    let distance = hypot(upPosition.x - previous.x,
                                                         upPosition.y - previous.y)
                                    isDoubleTap = (now - lastTapUptimeMs) <= doubleTapTimeoutMs
                                        && distance <= touchSlop * 2
                                }
                                if isDoubleTap {
                                    if upPosition.y < geo.size.height / 2 {
                                        if canSkipPrevious { onSkipPrevious() }
                                    } else {
                                        if canSkipNext { onSkipNext() }
                                    }
                                    lastTapUptimeMs = 0
                                    lastTapPosition = nil
                                } else {
                                    lastTapUptimeMs = now
                                    lastTapPosition = upPosition
                                }
                            }
                            isSeeking = false
                            seekAllowedFromDown = false
                        }
                )
        }
    }
}

// MARK: - ui/player/Queue.kt (1014 lines)
// Line-by-line SwiftUI port. dp -> pt 1:1. No imports here (parent adds SwiftUI/Foundation).
// Android BottomSheet(state, collapsedContent:) { expanded } -> isExpanded binding:
// collapsed branch renders the per-PlayerDesignStyle collapsed content, expanded
// branch renders CurrentSongHeader + reorderable LazyColumn. The custom
// BottomSheet drag/nested-scroll physics (state.preUpPostDownNestedScrollConnection,
// bottomSheetDraggable, expandSoft) have no SwiftUI equivalent: parent owns the
// sheet gesture and flips isExpanded; expandSoft() == onExpandQueue closure.
// NOTE: QueueCollapsedContentV8 is NOT defined in QueueComponents.kt; it lives in
// PlayerComponents.kt (another batch) -> injected as config.collapsedV8 closure.
// PlayerDesignStyle.SPOTIFY collapsed content is intentionally empty in source.
// There is no automix section in either file; "infinite queue" is only the
// all_inclusive toggle in CurrentSongHeader (AutoLoadMoreKey) + service callbacks.

// MARK: - ui/player/QueueComponents.kt (1309 lines)
// Composables: CurrentSongHeader, SleepTimerDialog, CodecInfoRow,
// QueueCollapsedContentV2/V3/V1/V4/V7 (V5 reuses V3, V6 reuses V4 in Queue.kt).
// Material3 typography -> Poppins pt: titleLarge 22, titleMedium 16,
// bodyMedium 14, bodySmall 12, labelLarge 14, labelMedium 12, labelSmall 11,
// headlineMediumEmphasized 28 semibold, displaySmall 36.
// basicMarquee() has no SwiftUI stdlib equivalent -> lineLimit(1)+truncation (captioned at sites).

/// MediaMetadata + Timeline.Window flattened (uid = Window.uid, firstPeriodIndex).
struct OTQSong: Identifiable, Hashable {
    var uid: Int64
    var id: String                 // MediaMetadata.id / mediaId
    var title: String
    var artists: [String] = []     // artists.joinToString(", ") { it.name }
    var thumbnailURL: URL? = nil   // thumbnailUrl (Coil AsyncImage)
    var duration: Int = 0          // seconds; queueLength sums metadata.duration
    var liked: Bool = false
    var firstPeriodIndex: Int = 0
    var artistsText: String { artists.joined(separator: ", ") }
}

/// db.entities.FormatEntity fields read by the codec rows.
struct OTQFormat: Hashable {
    var codecs: String = ""
    var mimeType: String = ""
    var bitrate: Int = 0           // bps; shown as bitrate/1000 kbps
    var sampleRate: Int? = nil
    var contentLength: Int64 = 0   // bytes; shown rounded MB
}

/// Media3 Player repeat constants: REPEAT_MODE_OFF=0, ONE=1, ALL=2.
enum OTQRepeat {
    static let off = 0
    static let one = 1
    static let all = 2
}

/// utils.makeTimeString(ms): "m:ss" / "h:mm:ss".
func OTQMakeTimeString(_ ms: Int64) -> String {
    let totalSeconds = max(0, ms / 1000)
    let h = totalSeconds / 3600, m = (totalSeconds % 3600) / 60, s = totalSeconds % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s)
                 : String(format: "%d:%02d", m, s)
}

/// Injected player/queue-engine/DB/menu/prefs dependencies (defaults = no-op).
struct OTQConfig {
    var isPlaying: Bool = false
    var repeatMode: Int = OTQRepeat.off
    var shuffleModeEnabled: Bool = false
    var currentWindowIndex: Int = -1
    var currentSong: OTQSong? = nil        // mediaMetadata
    var currentFormat: OTQFormat? = nil
    var queueTitle: String? = nil          // collected in source, never rendered
    var queueWindows: [OTQSong] = []
    var pureBlack: Bool = false
    var backgroundColor: Color = OTTheme.background
    var onBackgroundColor: Color = .white
    var textBackgroundColor: Color = .white
    var textButtonColor: Color = .white
    var iconButtonColor: Color = .black
    /// state.value > state.collapsedBound + 80.dp (shouldLoadImages).
    var shouldLoadImages: Bool = true
    // Together session
    var togetherIsGuest: Bool = false      // Joined && role is Guest -> forces lock
    var allowGuestsToControlPlayback: Bool = false
    // Sleep timer service state
    var sleepTimerActive: Bool = false
    var sleepPauseWhenSongEnd: Bool = false
    var sleepTriggerTimeMs: Int64 = 0
    var playerDurationMs: Int64 = 0
    var playerPositionMs: Int64 = 0
    // V7 active output device (AudioManager bluetooth productName ?: "Speaker").
    // iOS: no public API for the bluetooth output name / Bluetooth settings page.
    var deviceName: String = "Speaker"
    // Actions
    var onExpandQueue: () -> Void = {}                 // state.expandSoft()
    var onShowLyrics: () -> Void = {}
    var onTogglePlayPause: () -> Void = {}             // player.togglePlayPause()
    var onToggleRepeatMode: () -> Void = {}            // player.toggleRepeatMode()
    var onToggleShuffle: () -> Void = {}
    var onToggleLike: () -> Void = {}                  // service.toggleLike()
    var onSeekToWindow: (OTQSong) -> Void = { _ in }   // seekToDefaultPosition(firstPeriodIndex); playWhenReady=true
    var onRequestTogetherSeek: (String) -> Void = { _ in } // ControlAction.SeekToTrack(trackId, 0)
    var onPlayerMenu: (OTQSong?) -> Void = { _ in }    // menuState.show { PlayerMenu(...) }
    var onRowMenu: (OTQSong) -> Void = { _ in }        // PlayerMenu(isQueueTrigger = true)
    var onShowDetails: (String) -> Void = { _ in }     // bottomSheetPageState.show { ShowMediaInfo(id) }
    var onSelectionMenu: ([OTQSong]) -> Void = { _ in } // SelectionMediaMetadataMenu
    var onRemoveWindow: (OTQSong) -> Void = { _ in }   // player.removeMediaItem(firstPeriodIndex)
    var onUndoRemove: (OTQSong) -> Void = { _ in }     // addMediaItem + moveMediaItem(size, firstPeriodIndex)
    /// Drag end commit: shuffle off -> moveMediaItem(from,to); shuffle on ->
    /// setShuffleOrder(DefaultShuffleOrder(firstPeriodIndices.move(from,to), now)).
    var onMoveCommitted: (_ from: Int, _ to: Int, _ shuffleEnabled: Bool) -> Void = { _, _, _ in }
    var onInfiniteQueueEnabled: () -> Void = {}        // service.onInfiniteQueueEnabled()
    var onInfiniteQueueDisabled: () -> Void = {}
    var onSleepTimerStart: (Int) -> Void = { _ in }    // service.sleepTimer.start(minutes); -1 = end of song
    var onSleepTimerClear: () -> Void = {}
    var onDeviceClick: () -> Void = {}                 // Android: Settings.ACTION_BLUETOOTH_SETTINGS (iOS-impossible)
    var collapsedV8: (() -> AnyView)? = nil            // QueueCollapsedContentV8 (PlayerComponents.kt batch)
}

/// R.drawable.* -> SF Symbol (drawable name kept in comment at each site).
func OTQIcon(_ systemName: String, size: CGFloat, color: Color) -> some View {
    Image(systemName: systemName)
        .font(.system(size: size * 0.92, weight: .regular))
        .foregroundStyle(color)
        .frame(width: size, height: size)
}

// MARK: CurrentSongHeader (QueueComponents.kt:95-348)

struct OTQCurrentSongHeader: View {
    var mediaMetadata: OTQSong?
    var isPlaying: Bool = false           // accepted in source, unused in body
    var repeatMode: Int = OTQRepeat.off
    var shuffleModeEnabled: Bool = false
    var locked: Bool = true
    var songCount: Int = 0
    var queueDuration: Int = 0            // seconds
    var infiniteQueueEnabled: Bool = true
    var backgroundColor: Color = OTTheme.background
    var onBackgroundColor: Color = .white
    var onToggleLike: () -> Void = {}
    var onMenuClick: () -> Void = {}
    var onRepeatClick: () -> Void = {}
    var onShuffleClick: () -> Void = {}
    var onLockClick: () -> Void = {}
    var onInfiniteQueueClick: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            // Drag handle: 48x5, RoundedCornerShape(2.5), onBackground 0.4, padding bottom 16.
            // bottomSheetDraggable(sheetState) on the whole header: parent sheet gesture (caption).
            Capsule()
                .fill(onBackgroundColor.opacity(0.4))
                .frame(width: 48, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 16)

            HStack(alignment: .center, spacing: 14) {
                AsyncImage(url: mediaMetadata?.thumbnailURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()   // ContentScale.Crop
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 64, height: 64)
                .background(onBackgroundColor.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 2) {
                    Text(mediaMetadata?.title ?? "")
                        .font(.poppins(22, weight: .bold))       // titleLarge + Bold
                        .foregroundStyle(onBackgroundColor)
                        .lineLimit(1).truncationMode(.tail)
                    Text(mediaMetadata?.artistsText ?? "")
                        .font(.poppins(14))                      // bodyMedium
                        .foregroundStyle(onBackgroundColor.opacity(0.6))
                        .lineLimit(1).truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: onToggleLike) {
                    // R.drawable.favorite / favorite_border; liked -> colorScheme.primary (accent)
                    OTQIcon(mediaMetadata?.liked == true ? "heart.fill" : "heart",
                            size: 26,
                            color: mediaMetadata?.liked == true ? OTTheme.accent : onBackgroundColor)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Like")   // R.string.action_like
            }

            Spacer().frame(height: 14)

            HStack(alignment: .center, spacing: 0) {
                HStack(spacing: 0) {
                    Button(action: onLockClick) {
                        // R.drawable.lock / lock_open
                        OTQIcon(locked ? "lock.fill" : "lock.open.fill", size: 20,
                                color: onBackgroundColor.opacity(0.7))
                            .frame(width: 40, height: 40)
                    }.buttonStyle(.plain)
                    Button(action: onMenuClick) {
                        // R.drawable.more_vert
                        OTQIcon("ellipsis", size: 20, color: onBackgroundColor.opacity(0.7))
                            .frame(width: 40, height: 40)
                            .rotationEffect(.degrees(90))
                    }.buttonStyle(.plain)
                }
                Spacer()
                // R.plurals.n_song + "  •  " + makeTimeString(queueDuration * 1000)
                Text("\(songCount) \(songCount == 1 ? "song" : "songs")  •  \(OTQMakeTimeString(Int64(queueDuration) * 1000))")
                    .font(.poppins(12))   // labelMedium
                    .foregroundStyle(onBackgroundColor.opacity(0.55))
                    .padding(.trailing, 14)
            }
            .padding(.horizontal, 6).padding(.vertical, 4)
            .background(onBackgroundColor.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 24))

            Spacer().frame(height: 14)

            // Material3Expressive connected ToggleButton group, each weight(1) height 48,
            // ConnectedSpaceBetween = 2dp gap; unchecked container onBg 0.12,
            // checked onBg 0.22; infinite checked = primary/onPrimary, unchecked content 0.5.
            HStack(spacing: 2) {
                OTQToggleSegment(checked: shuffleModeEnabled,
                                 container: onBackgroundColor.opacity(shuffleModeEnabled ? 0.22 : 0.12),
                                 content: onBackgroundColor,
                                 corners: OTQCorners(leading: 24, trailing: 4),
                                 action: onShuffleClick) {
                    // R.drawable.shuffle, R.string.action_shuffle_on
                    OTQIcon("shuffle", size: 22, color: onBackgroundColor)
                }
                OTQToggleSegment(checked: repeatMode != OTQRepeat.off,
                                 container: onBackgroundColor.opacity(repeatMode != OTQRepeat.off ? 0.22 : 0.12),
                                 content: onBackgroundColor,
                                 corners: OTQCorners(leading: 4, trailing: 4),
                                 action: onRepeatClick) {
                    // R.drawable.repeat_one_on / repeat_on / repeat
                    OTQIcon(repeatMode == OTQRepeat.one ? "repeat.1" : "repeat",
                            size: 22, color: onBackgroundColor)
                }
                OTQToggleSegment(checked: infiniteQueueEnabled,
                                 container: infiniteQueueEnabled ? OTTheme.accent
                                                                 : onBackgroundColor.opacity(0.12),
                                 content: infiniteQueueEnabled ? .white
                                                               : onBackgroundColor.opacity(0.5),
                                 corners: OTQCorners(leading: 4, trailing: 24),
                                 action: onInfiniteQueueClick) {
                    // R.drawable.all_inclusive, R.string.similar_content
                    OTQIcon("infinity", size: 22,
                            color: infiniteQueueEnabled ? .white : onBackgroundColor.opacity(0.5))
                }
            }

            Spacer().frame(height: 14)
            Text("Continue Playing")   // R.string.queue_continue_playing
                .font(.poppins(16, weight: .semibold))   // titleMedium + SemiBold
                .foregroundStyle(onBackgroundColor)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(height: 2)
            Group { // ViewBuilder 10-child limit (iOS 17 SDK)
            Text("Autoplaying similar music")   // R.string.queue_autoplaying_similar
                .font(.poppins(12))   // bodySmall
                .foregroundStyle(onBackgroundColor.opacity(0.5))
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(height: 12)
            Rectangle().fill(onBackgroundColor.opacity(0.08)).frame(height: 1)   // HorizontalDivider
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 20).padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(backgroundColor)
        // windowInsetsPadding(systemBars top+horizontal): SwiftUI safe area does this.
    }
}

struct OTQCorners {
    var leading: CGFloat
    var trailing: CGFloat
    var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
            topLeading: leading, bottomLeading: leading,
            bottomTrailing: trailing, topTrailing: trailing))
    }
}

struct OTQToggleSegment<Content: View>: View {
    var checked: Bool
    var container: Color
    var content: Color
    var corners: OTQCorners
    var action: () -> Void
    @ViewBuilder var label: () -> Content
    var body: some View {
        Button(action: action) {
            label()
                .frame(maxWidth: .infinity).frame(height: 48)
                .background(container, in: corners.shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(checked ? [.isSelected] : [])
    }
}

// MARK: SleepTimerDialog (QueueComponents.kt:355-475)

struct OTQSleepTimerDialog: View {
    var onDismiss: () -> Void = {}
    var onConfirm: (Int) -> Void = { _ in }
    var onEndOfSong: () -> Void = {}
    var initialValue: Float = 30
    @State private var sleepTimerValue: Float = 30

    var body: some View {
        // ActionPromptDialog: dimmed scrim + centered card; onReset sets 30f.
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
                .onTapGesture { onDismiss() }
            VStack(spacing: 0) {
                // titleBar: secondaryContainer circle, R.drawable.bedtime 28 + padding 14
                OTQIcon("moon.zzz.fill", size: 28, color: .white)
                    .padding(14)
                    .background(OTTheme.primaryContainer, in: Circle())
                Spacer().frame(height: 12)
                Text("Sleep timer")   // R.string.sleep_timer, headlineMediumEmphasized
                    .font(.poppins(28, weight: .semibold))
                    .foregroundStyle(.white)

                Spacer().frame(height: 20)
                // secondaryContainer pill RoundedCornerShape(28), displaySmall, pad 24x12
                Text("\(Int(sleepTimerValue.rounded())) \(Int(sleepTimerValue.rounded()) == 1 ? "minute" : "minutes")")
                    .font(.poppins(36))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24).padding(.vertical, 12)
                    .background(OTTheme.primaryContainer,
                                in: RoundedRectangle(cornerRadius: 28))
                Spacer().frame(height: 24)
                // Slider 5f..120f, steps = (120-5)/5 - 1 = 22 -> step 5
                Slider(value: $sleepTimerValue, in: 5...120, step: 5)
                    .tint(OTTheme.accent)
                Spacer().frame(height: 20)
                // FilledTonalButton fillMaxWidth: R.drawable.music_note + 8 + end_of_song titleMedium
                Button(action: onEndOfSong) {
                    HStack(spacing: 8) {
                        OTQIcon("music.note", size: 24, color: .white)
                        Text("End of song").font(.poppins(16))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 48)
                    .background(OTTheme.primaryContainer, in: Capsule())
                }.buttonStyle(.plain)

                Group { // ViewBuilder 10-child limit (iOS 17 SDK)
                Spacer().frame(height: 16)
                // confirmButton ButtonGroup: Cancel | OK (android.R.string.cancel/ok);
                // ActionPromptDialog also exposes onReset -> "Reset" (30f).
                HStack(spacing: 8) {
                    Button("Reset") { sleepTimerValue = 30 }
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    Spacer()
                    Button("Cancel", action: onDismiss)
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).frame(height: 40)
                        .background(Color.white.opacity(0.12), in: Capsule())
                    Button("OK") { onConfirm(Int(sleepTimerValue.rounded())) }
                        .font(.poppins(14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20).frame(height: 40)
                        .background(OTTheme.accent, in: Capsule())
                }
                }
            }
            .padding(24)
            .frame(maxWidth: 360)
            .background(OTTheme.surfaceContainerHigh,
                        in: RoundedRectangle(cornerRadius: 28))
            .padding(.horizontal, 24)
        }
        .onAppear { sleepTimerValue = initialValue }
    }
}

// MARK: CodecInfoRow (QueueComponents.kt:482-514)

struct OTQCodecInfoRow: View {
    var codec: String
    var bitrate: String
    var fileSize: String
    var textColor: Color
    var body: some View {
        // Row center, fillMaxWidth, padding start/end 30 top 6 bottom 2;
        // labelSmall monospace, maxLines 1 ellipsis.
        Text(codec
             + (bitrate != "Unknown" ? " • " + bitrate : "")
             + (!fileSize.isEmpty ? " • " + fileSize : ""))
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(textColor)
            .lineLimit(1).truncationMode(.tail)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 30).padding(.top, 6).padding(.bottom, 2)
    }
}

/// V2 codec label: codecs ?: mime subtype upper; "codec (CONTAINER)" if different;
/// bitrate kbps or "Unknown"; extra = sampleRate kHz • file MB.
func OTQCodecRowV2(_ format: OTQFormat, textColor: Color) -> OTQCodecInfoRow {
    let subtype = format.mimeType.split(separator: "/").last.map(String.init) ?? format.mimeType
    let codec = format.codecs.trimmingCharacters(in: .whitespaces).isEmpty
        ? subtype.uppercased() : format.codecs
    let container = subtype.uppercased()
    let label = (!container.isEmpty && codec.lowercased() != container.lowercased())
        ? "\(codec) (\(container))" : codec
    let bitrate = format.bitrate > 0 ? "\(format.bitrate / 1000) kbps" : "Unknown"
    let sampleRateText = format.sampleRate.flatMap { $0 > 0 ? "\((Double($0) / 100).rounded() / 10) kHz" : nil }
    let fileSizeText = format.contentLength > 0
        ? "\(Int((Double(format.contentLength) / 1024 / 1024).rounded())) MB" : ""
    let extra = [sampleRateText, fileSizeText.isEmpty ? nil : fileSizeText]
        .compactMap { $0 }.joined(separator: " • ")
    return OTQCodecInfoRow(codec: label, bitrate: bitrate, fileSize: extra, textColor: textColor)
}

/// V1/V3/V4/V7 codec label: mime subtype upper, bitrate/1000 kbps (no Unknown guard).
func OTQCodecRowSimple(_ format: OTQFormat, textColor: Color,
                       includeFileSize: Bool) -> OTQCodecInfoRow {
    let subtype = format.mimeType.split(separator: "/").last.map(String.init) ?? format.mimeType
    let fileSize = (includeFileSize && format.contentLength > 0)
        ? "\(Int((Double(format.contentLength) / 1024 / 1024).rounded())) MB" : ""
    return OTQCodecInfoRow(codec: subtype.uppercased(),
                           bitrate: "\(format.bitrate / 1000) kbps",
                           fileSize: fileSize, textColor: textColor)
}

// MARK: QueueCollapsedContentV2 (QueueComponents.kt:521-749)

struct OTQCollapsedV2: View {
    var showCodecOnPlayer: Bool = false
    var currentFormat: OTQFormat? = nil
    var textBackgroundColor: Color = .white
    var textButtonColor: Color = .white
    var iconButtonColor: Color = .black
    var sleepTimerEnabled: Bool = false
    var sleepTimerTimeLeft: Int64 = 0
    var repeatMode: Int = OTQRepeat.off
    var mediaMetadata: OTQSong? = nil   // accepted, unused in body
    var onExpandQueue: () -> Void = {}
    var onSleepTimerClick: () -> Void = {}
    var onShowLyrics: () -> Void = {}
    var onRepeatModeClick: () -> Void = {}
    var onMenuClick: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            if showCodecOnPlayer, let format = currentFormat {
                OTQCodecRowV2(format, textColor: textBackgroundColor.opacity(0.7))
            }
            // Row spacedBy(12), padding horizontal 30 vertical 10 (+ bottom system inset)
            HStack(alignment: .center, spacing: 12) {
                let borderColor = textBackgroundColor.opacity(0.35)
                // Queue: 42, corners (50,50,10,10), border 1, R.drawable.queue_music 24
                OTQBorderBox(size: 42, border: borderColor,
                             corners: OTQAsymCorners(leading: 50, trailing: 10),
                             action: onExpandQueue) {
                    OTQIcon("list.bullet", size: 24, color: textBackgroundColor)
                }
                // Sleep: 42, RoundedCornerShape(10), AnimatedContent bedtime <-> time 10sp marquee
                OTQBorderBox(size: 42, border: borderColor,
                             corners: OTQAsymCorners(leading: 10, trailing: 10),
                             action: onSleepTimerClick) {
                    if sleepTimerEnabled {
                        Text(OTQMakeTimeString(sleepTimerTimeLeft))
                            .font(.poppins(10)).foregroundStyle(textBackgroundColor)
                            .lineLimit(1).truncationMode(.tail)   // basicMarquee: no iOS equiv
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    } else {
                        OTQIcon("moon.zzz.fill", size: 24, color: textBackgroundColor)   // R.drawable.bedtime
                    }
                }
                // Lyrics: 42, RoundedCornerShape(10), R.drawable.lyrics
                OTQBorderBox(size: 42, border: borderColor,
                             corners: OTQAsymCorners(leading: 10, trailing: 10),
                             action: onShowLyrics) {
                    OTQIcon("quote.bubble", size: 24, color: textBackgroundColor)
                }
                // Repeat: 42, corners (10,10,50,50), alpha 0.5 when OFF,
                // R.drawable.repeat / repeat_one (ALL also shows repeat)
                OTQBorderBox(size: 42, border: borderColor,
                             corners: OTQAsymCorners(leading: 10, trailing: 50),
                             action: onRepeatModeClick) {
                    OTQIcon(repeatMode == OTQRepeat.one ? "repeat.1" : "repeat",
                            size: 24, color: textBackgroundColor)
                        .opacity(repeatMode == OTQRepeat.off ? 0.5 : 1)
                }
                Spacer()   // weight(1f)
                // Menu: 42 CircleShape background textButtonColor, more_vert iconButtonColor
                Button(action: onMenuClick) {
                    OTQIcon("ellipsis", size: 24, color: iconButtonColor)
                        .rotationEffect(.degrees(90))
                        .frame(width: 42, height: 42)
                        .background(textButtonColor, in: Circle())
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 30).padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity)
    }
}

struct OTQAsymCorners {
    var leading: CGFloat
    var trailing: CGFloat
    var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
            topLeading: leading, bottomLeading: leading,
            bottomTrailing: trailing, topTrailing: trailing))
    }
}

struct OTQBorderBox<Content: View>: View {
    var size: CGFloat
    var border: Color
    var corners: OTQAsymCorners
    var action: () -> Void
    @ViewBuilder var content: () -> Content
    var body: some View {
        Button(action: action) {
            content()
                .frame(width: size, height: size)
                .clipShape(corners.shape)
                .overlay(corners.shape.stroke(border, lineWidth: 1))
        }.buttonStyle(.plain)
    }
}

// MARK: QueueCollapsedContentV3 (QueueComponents.kt:756-893; also used for V5)

struct OTQCollapsedV3: View {
    var showCodecOnPlayer: Bool = false
    var currentFormat: OTQFormat? = nil
    var textBackgroundColor: Color = .white
    var sleepTimerEnabled: Bool = false
    var sleepTimerTimeLeft: Int64 = 0
    var onExpandQueue: () -> Void = {}
    var onSleepTimerClick: () -> Void = {}
    var onShowLyrics: () -> Void = {}
    var onMenuClick: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            if showCodecOnPlayer, let format = currentFormat {
                OTQCodecRowSimple(format, textColor: textBackgroundColor.opacity(0.5),
                                  includeFileSize: false)
            }
            // Row SpaceEvenly, padding horizontal 24 vertical 10
            HStack(alignment: .center, spacing: 0) {
                Spacer()
                OTQV3Chip(action: onExpandQueue) {
                    HStack(spacing: 6) {
                        OTQIcon("list.bullet", size: 18, color: textBackgroundColor.opacity(0.7))  // queue_music
                        Text("Queue").font(.poppins(12))   // R.string.queue labelMedium
                            .foregroundStyle(textBackgroundColor.opacity(0.7)).lineLimit(1)
                    }
                }
                Spacer()
                OTQV3Chip(action: onSleepTimerClick) {
                    if sleepTimerEnabled {
                        Text(OTQMakeTimeString(sleepTimerTimeLeft))
                            .font(.poppins(12))
                            .foregroundStyle(textBackgroundColor.opacity(0.85)).lineLimit(1)
                    } else {
                        OTQIcon("moon.zzz.fill", size: 18, color: textBackgroundColor.opacity(0.7))  // bedtime
                    }
                }
                Spacer()
                OTQV3Chip(action: onShowLyrics) {
                    HStack(spacing: 6) {
                        OTQIcon("quote.bubble", size: 18, color: textBackgroundColor.opacity(0.7))  // lyrics
                        Text("Lyrics").font(.poppins(12))   // R.string.lyrics
                            .foregroundStyle(textBackgroundColor.opacity(0.7)).lineLimit(1)
                    }
                }
                Spacer()
                Button(action: onMenuClick) {
                    OTQIcon("ellipsis", size: 18, color: textBackgroundColor.opacity(0.7))  // more_vert
                        .rotationEffect(.degrees(90))
                        .frame(width: 36, height: 36)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }.buttonStyle(.plain)
                Spacer()
            }
            .padding(.horizontal, 24).padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity)
    }
}

struct OTQV3Chip<Content: View>: View {
    var action: () -> Void
    @ViewBuilder var content: () -> Content
    var body: some View {
        // Box clip RoundedCornerShape(8) clickable padding horizontal 12 vertical 8
        Button(action: action) {
            content()
                .padding(.horizontal, 12).padding(.vertical, 8)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain)
    }
}

// MARK: QueueCollapsedContentV1 (QueueComponents.kt:900-1038, text buttons)

struct OTQCollapsedV1: View {
    var showCodecOnPlayer: Bool = false
    var currentFormat: OTQFormat? = nil
    var textBackgroundColor: Color = .white
    var sleepTimerEnabled: Bool = false
    var sleepTimerTimeLeft: Int64 = 0
    var onExpandQueue: () -> Void = {}
    var onSleepTimerClick: () -> Void = {}
    var onShowLyrics: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            if showCodecOnPlayer, let format = currentFormat {
                OTQCodecRowSimple(format, textColor: textBackgroundColor.opacity(0.7),
                                  includeFileSize: true)
            }
            // Row SpaceBetween, padding horizontal 30 vertical 12;
            // TextButtons weight 1 / 1.2 / 1, icon 20 + spacer 6 + marquee text
            HStack(alignment: .center, spacing: 0) {
                OTQV1Button(icon: "list.bullet", text: "Queue",   // queue_music / R.string.queue
                            color: textBackgroundColor, action: onExpandQueue)
                    .frame(maxWidth: .infinity)
                OTQV1Button(icon: "moon.zzz.fill",               // bedtime
                            text: sleepTimerEnabled ? OTQMakeTimeString(sleepTimerTimeLeft)
                                                    : "Sleep timer",  // R.string.sleep_timer
                            color: textBackgroundColor, action: onSleepTimerClick)
                    .frame(maxWidth: .infinity)
                    .layoutPriority(1.2)   // weight(1.2f) approximated
                OTQV1Button(icon: "quote.bubble", text: "Lyrics",  // lyrics / R.string.lyrics
                            color: textBackgroundColor, action: onShowLyrics)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 30).padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity)
    }
}

struct OTQV1Button: View {
    var icon: String
    var text: String
    var color: Color
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                OTQIcon(icon, size: 20, color: color)
                Spacer().frame(width: 6)
                Text(text).font(.poppins(14)).foregroundStyle(color)
                    .lineLimit(1).truncationMode(.tail)   // basicMarquee: no iOS equiv
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).frame(height: 40)   // TextButton min height
        }.buttonStyle(.plain)
    }
}

// MARK: QueueCollapsedContentV4 (QueueComponents.kt:1045-1192; also used for V6)

struct OTQCollapsedV4: View {
    var showCodecOnPlayer: Bool = false
    var currentFormat: OTQFormat? = nil
    var textBackgroundColor: Color = .white
    var textButtonColor: Color = .white   // accepted, unused in body
    var iconButtonColor: Color = .black   // accepted, unused in body
    var sleepTimerEnabled: Bool = false
    var sleepTimerTimeLeft: Int64 = 0
    var mediaMetadata: OTQSong? = nil     // accepted, unused in body
    var onExpandQueue: () -> Void = {}
    var onSleepTimerClick: () -> Void = {}
    var onShowLyrics: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            if showCodecOnPlayer, let format = currentFormat {
                OTQCodecRowSimple(format, textColor: textBackgroundColor.opacity(0.6),
                                  includeFileSize: true)
            }
            // Row SpaceBetween, padding horizontal 20 vertical 8; buttonSize 48 iconSize 22
            HStack(alignment: .center, spacing: 0) {
                OTQV4Pill(icon: "list.bullet", text: "Queue", color: textBackgroundColor,
                          action: onExpandQueue)
                Spacer().frame(width: 10)
                // Sleep circle 48, bg 0.2 enabled / 0.1 disabled, bedtime <-> time labelSmall
                Button(action: onSleepTimerClick) {
                    Group {
                        if sleepTimerEnabled {
                            Text(OTQMakeTimeString(sleepTimerTimeLeft))
                                .font(.poppins(11)).foregroundStyle(textBackgroundColor)
                                .lineLimit(1).truncationMode(.tail)   // basicMarquee
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity)
                        } else {
                            OTQIcon("moon.zzz.fill", size: 22, color: textBackgroundColor)
                        }
                    }
                    .frame(width: 48, height: 48)
                    .background(textBackgroundColor.opacity(sleepTimerEnabled ? 0.2 : 0.1),
                                in: Circle())
                }.buttonStyle(.plain)
                Spacer().frame(width: 10)
                OTQV4Pill(icon: "quote.bubble", text: "Lyrics", color: textBackgroundColor,
                          action: onShowLyrics)
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity)
    }
}

struct OTQV4Pill: View {
    var icon: String
    var text: String
    var color: Color
    var action: () -> Void
    var body: some View {
        // Box height 48 weight(1) clip RoundedCornerShape(16) bg textBg 0.1
        Button(action: action) {
            HStack(spacing: 0) {
                OTQIcon(icon, size: 22, color: color)
                Spacer().frame(width: 8)
                Text(text).font(.poppins(14, weight: .medium))   // labelLarge
                    .foregroundStyle(color).lineLimit(1)
            }
            .frame(maxWidth: .infinity).frame(height: 48)
            .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain)
    }
}

// MARK: QueueCollapsedContentV7 (QueueComponents.kt:1199-1309)

struct OTQCollapsedV7: View {
    var showCodecOnPlayer: Bool = false
    var currentFormat: OTQFormat? = nil
    var textBackgroundColor: Color = .white
    var onExpandQueue: () -> Void = {}
    var onShowLyrics: () -> Void = {}
    var onDeviceClick: () -> Void = {}
    var deviceName: String = "Speaker"

    var body: some View {
        VStack(spacing: 0) {
            if showCodecOnPlayer, let format = currentFormat {
                OTQCodecRowSimple(format, textColor: textBackgroundColor.opacity(0.6),
                                  includeFileSize: true)
            }
            // Row SpaceBetween, padding horizontal 20 vertical 8; iconSize 22
            HStack(alignment: .center, spacing: 0) {
                HStack(spacing: 4) {
                    OTQV7Circle(icon: "list.bullet", color: textBackgroundColor,
                                action: onExpandQueue)   // queue_music
                    OTQV7Circle(icon: "quote.bubble", color: textBackgroundColor,
                                action: onShowLyrics)    // lyrics
                }
                Spacer()
                // Surface RoundedCornerShape(20) bg 0.08 height 36, padding 12x6:
                // R.drawable.bluetooth 16 tint primary + 6 + deviceName labelMedium
                Button(action: onDeviceClick) {
                    HStack(spacing: 0) {
                        OTQIcon("antenna.radiowaves.left.and.right", size: 16,
                                color: OTTheme.accent)
                        Spacer().frame(width: 6)
                        Text(deviceName).font(.poppins(12))
                            .foregroundStyle(textBackgroundColor)
                            .lineLimit(1).truncationMode(.tail)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .frame(height: 36)
                    .background(textBackgroundColor.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: 20))
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity)
    }
}

struct OTQV7Circle: View {
    var icon: String
    var color: Color
    var action: () -> Void
    var body: some View {
        // Surface CircleShape color textBg 0.08 size 42
        Button(action: action) {
            OTQIcon(icon, size: 22, color: color)
                .frame(width: 42, height: 42)
                .background(color.opacity(0.08), in: Circle())
        }.buttonStyle(.plain)
    }
}

// MARK: Queue row (MediaMetadataListItem as used in Queue.kt:672-808)

struct OTQQueueRow: View {
    var song: OTQSong
    var isSelected: Bool = false
    var isActive: Bool = false
    var isPlaying: Bool = false        // isPlaying && isActive
    var shouldLoadImage: Bool = true
    var backgroundColor: Color = OTTheme.background
    var showDragHandle: Bool = false   // !effectiveLocked
    var onMenuClick: () -> Void = {}
    var dragHandleGesture: AnyGesture<DragGesture.Value>? = nil

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                if shouldLoadImage {
                    AsyncImage(url: song.thumbnailURL) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else { Color.clear }
                    }
                }
                if isSelected {
                    Color.black.opacity(0.45)
                    OTQIcon("checkmark", size: 24, color: .white)
                } else if isActive {
                    Color.black.opacity(0.35)
                    // Playing indicator over active thumbnail
                    OTQIcon(isPlaying ? "pause.fill" : "play.fill", size: 20,
                            color: OTTheme.accent)
                }
            }
            .frame(width: OTTheme.listThumbnailSize, height: OTTheme.listThumbnailSize)
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: OTTheme.thumbnailCornerRadius))

            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.poppins(16, weight: .medium))
                    .foregroundStyle(isActive ? OTTheme.accent : .white)
                    .lineLimit(1).truncationMode(.tail)
                Text(song.artistsText)
                    .font(.poppins(14))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .lineLimit(1).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // trailingContent: more_vert IconButton, then drag_handle if unlocked
            Button(action: onMenuClick) {
                OTQIcon("ellipsis", size: 24, color: OTTheme.onSurfaceVariant)
                    .rotationEffect(.degrees(90))
                    .frame(width: 40, height: 40)
            }.buttonStyle(.plain)
            if showDragHandle {
                // R.drawable.drag_handle, Modifier.draggableHandle() graphicsLayer alpha 0.99
                OTQIcon("line.3.horizontal", size: 24, color: OTTheme.onSurfaceVariant)
                    .frame(width: 40, height: 40)
                    .opacity(0.99)
                    .contentShape(Rectangle())
                    .gesture(dragHandleGesture)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: OTTheme.listItemHeight)   // ListItemHeight 64
        .frame(maxWidth: .infinity)
        .background(isSelected ? OTTheme.primaryContainer : backgroundColor)
        .contentShape(Rectangle())
    }
}

// MARK: Queue (Queue.kt:118-1014)

struct OTQQueueScreen: View {
    @Binding var isExpanded: Bool          // BottomSheetState collapsed/expanded
    var config: OTQConfig = OTQConfig()

    // rememberPreference(QueueEditLockKey, true) / (AutoLoadMoreKey, true) /
    // booleanPreferencesKey("show_codec_on_player") false /
    // rememberEnumPreference(PlayerDesignStyleKey, V4)
    @AppStorage("queueEditLock") private var locked: Bool = true
    @AppStorage("autoLoadMore") private var infiniteQueueEnabled: Bool = true
    @AppStorage("show_codec_on_player") private var showCodecOnPlayer: Bool = false
    @AppStorage("playerDesignStyle") private var designRaw: String = "V4"
    private var design: OTPlayerDesignStyle { OTPlayerDesignStyle(rawValue: designRaw) ?? .v4 }

    @State private var selectedSongs: [OTQSong] = []        // mutableStateListOf<MediaMetadata>
    @State private var selectedItems: [OTQSong] = []        // mutableStateListOf<Timeline.Window>
    @State private var selection: Bool = false               // BackHandler clears it (Android back; iOS: close button)
    @State private var showSleepTimerDialog: Bool = false
    @State private var sleepTimerValue: Float = 30
    @State private var sleepTimerTimeLeft: Int64 = 0
    @State private var mutableQueueWindows: [OTQSong] = []
    @State private var dragInfo: (from: Int, to: Int)? = nil   // list indices incl. headerItems
    @State private var shouldScrollToCurrent: Bool = false
    @State private var lastScrolledUid: Int64? = nil        // declared in source, never read
    @State private var draggingUid: Int64? = nil
    @State private var dragStartIndex: Int = 0
    @State private var dragTranslationY: CGFloat = 0
    @State private var swipeUid: Int64? = nil
    @State private var swipeOffsetX: CGFloat = 0
    @State private var processedDismissUid: Int64? = nil
    @State private var snackbar: OTQSnackbar? = nil
    @State private var snackbarGeneration: Int = 0
    @State private var toast: String? = nil
    @State private var toastGeneration: Int = 0
    @State private var hapticTrigger: Int = 0
    @State private var listFrame: CGRect = .zero
    @State private var lastAutoScroll: Date = .distantPast

    let headerItems = 1 // not private: memberwise init access
    private var effectiveLocked: Bool { locked || config.togetherIsGuest }
    private var queueLength: Int { config.queueWindows.reduce(0) { $0 + $1.duration } }
    private var currentPlayingUid: Int64? {
        config.queueWindows.indices.contains(config.currentWindowIndex)
            ? config.queueWindows[config.currentWindowIndex].uid : nil
    }
    private var sleepTimerEnabled: Bool { config.sleepTimerActive }

    var body: some View {
        ZStack {
            if isExpanded {
                expandedContent
            } else {
                collapsedContent
            }
            // SleepTimerDialog lives inside collapsedContent in source.
            if showSleepTimerDialog {
                OTQSleepTimerDialog(
                    onDismiss: { showSleepTimerDialog = false },
                    onConfirm: { minutes in
                        showSleepTimerDialog = false
                        config.onSleepTimerStart(minutes)
                    },
                    onEndOfSong: {
                        showSleepTimerDialog = false
                        config.onSleepTimerStart(-1)
                    },
                    initialValue: sleepTimerValue)
            }
            if let toast {
                VStack {
                    Spacer()
                    Text(toast).font(.poppins(14)).foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color.black.opacity(0.85),
                                    in: RoundedRectangle(cornerRadius: 8))
                        .padding(.bottom, OTTheme.listItemHeight + 16)
                }
                .allowsHitTesting(false)
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTrigger)  // HapticFeedbackType.LongPress
        .task(id: sleepTimerEnabled) {
            // LaunchedEffect(sleepTimerEnabled): tick every 1000ms while active
            guard sleepTimerEnabled else { return }
            while !Task.isCancelled {
                sleepTimerTimeLeft = config.sleepPauseWhenSongEnd
                    ? config.playerDurationMs - config.playerPositionMs
                    : config.sleepTriggerTimeMs - Int64(Date().timeIntervalSince1970 * 1000)
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        .onAppear { mutableQueueWindows = config.queueWindows }
        .onChange(of: config.queueWindows) { _, windows in
            // LaunchedEffect(queueWindows): clear + addAll
            mutableQueueWindows = windows
        }
    }

    private func showToast(_ message: String) {   // Toast.LENGTH_SHORT
        toast = message
        toastGeneration += 1
        let generation = toastGeneration
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if toastGeneration == generation { toast = nil }
        }
    }

    private func onSleepTimerClick() {
        if sleepTimerEnabled { config.onSleepTimerClear() }
        else { showSleepTimerDialog = true }
    }

    // MARK: collapsedContent dispatch (Queue.kt:206-460)
    @ViewBuilder private var collapsedContent: some View {
        switch design {
        case .v2:
            OTQCollapsedV2(showCodecOnPlayer: showCodecOnPlayer,
                           currentFormat: config.currentFormat,
                           textBackgroundColor: config.textBackgroundColor,
                           textButtonColor: config.textButtonColor,
                           iconButtonColor: config.iconButtonColor,
                           sleepTimerEnabled: sleepTimerEnabled,
                           sleepTimerTimeLeft: sleepTimerTimeLeft,
                           repeatMode: config.repeatMode,
                           mediaMetadata: config.currentSong,
                           onExpandQueue: config.onExpandQueue,
                           onSleepTimerClick: onSleepTimerClick,
                           onShowLyrics: config.onShowLyrics,
                           onRepeatModeClick: config.onToggleRepeatMode,
                           onMenuClick: { config.onPlayerMenu(config.currentSong) })
        case .v3, .v5:
            OTQCollapsedV3(showCodecOnPlayer: showCodecOnPlayer,
                           currentFormat: config.currentFormat,
                           textBackgroundColor: config.textBackgroundColor,
                           sleepTimerEnabled: sleepTimerEnabled,
                           sleepTimerTimeLeft: sleepTimerTimeLeft,
                           onExpandQueue: config.onExpandQueue,
                           onSleepTimerClick: onSleepTimerClick,
                           onShowLyrics: config.onShowLyrics,
                           onMenuClick: { config.onPlayerMenu(config.currentSong) })
        case .v4, .v6:
            OTQCollapsedV4(showCodecOnPlayer: showCodecOnPlayer,
                           currentFormat: config.currentFormat,
                           textBackgroundColor: config.textBackgroundColor,
                           textButtonColor: config.textButtonColor,
                           iconButtonColor: config.iconButtonColor,
                           sleepTimerEnabled: sleepTimerEnabled,
                           sleepTimerTimeLeft: sleepTimerTimeLeft,
                           mediaMetadata: config.currentSong,
                           onExpandQueue: config.onExpandQueue,
                           onSleepTimerClick: onSleepTimerClick,
                           onShowLyrics: config.onShowLyrics)
        case .v1:
            OTQCollapsedV1(showCodecOnPlayer: showCodecOnPlayer,
                           currentFormat: config.currentFormat,
                           textBackgroundColor: config.textBackgroundColor,
                           sleepTimerEnabled: sleepTimerEnabled,
                           sleepTimerTimeLeft: sleepTimerTimeLeft,
                           onExpandQueue: config.onExpandQueue,
                           onSleepTimerClick: onSleepTimerClick,
                           onShowLyrics: config.onShowLyrics)
        case .v7:
            // Android reads AudioManager bluetooth device; button opens Bluetooth
            // settings. iOS-impossible -> config.deviceName / onDeviceClick.
            OTQCollapsedV7(showCodecOnPlayer: showCodecOnPlayer,
                           currentFormat: config.currentFormat,
                           textBackgroundColor: config.textBackgroundColor,
                           onExpandQueue: config.onExpandQueue,
                           onShowLyrics: config.onShowLyrics,
                           onDeviceClick: config.onDeviceClick,
                           deviceName: config.deviceName)
        case .v8:
            // QueueCollapsedContentV8 defined in PlayerComponents.kt (other batch)
            if let collapsedV8 = config.collapsedV8 { collapsedV8() }
        case .spotify:
            EmptyView()   // "Spotify style uses its own inline action buttons"
        }
    }

    // MARK: expanded content (Queue.kt:462-1014)
    private var expandedContent: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                OTQCurrentSongHeader(
                    mediaMetadata: config.currentSong,
                    isPlaying: config.isPlaying,
                    repeatMode: config.repeatMode,
                    shuffleModeEnabled: config.shuffleModeEnabled,
                    locked: effectiveLocked,
                    songCount: config.queueWindows.count,
                    queueDuration: queueLength,
                    infiniteQueueEnabled: infiniteQueueEnabled,
                    backgroundColor: config.backgroundColor,
                    onBackgroundColor: config.onBackgroundColor,
                    onToggleLike: config.onToggleLike,
                    onMenuClick: { config.onPlayerMenu(config.currentSong) },
                    onRepeatClick: config.onToggleRepeatMode,
                    onShuffleClick: config.onToggleShuffle,
                    onLockClick: {
                        if config.togetherIsGuest {
                            showToast("Not allowed")   // R.string.not_allowed
                        } else {
                            locked.toggle()
                        }
                    },
                    onInfiniteQueueClick: {
                        let next = !infiniteQueueEnabled
                        infiniteQueueEnabled = next
                        if next { config.onInfiniteQueueEnabled() }
                        else { config.onInfiniteQueueDisabled() }
                    })

                queueList
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(config.backgroundColor)

            // SnackbarHost: padding bottom = ListItemHeight + systemBars bottom, BottomCenter
            if let snackbar {
                HStack(spacing: 16) {
                    Text(snackbar.message).font(.poppins(14)).foregroundStyle(.white)
                        .lineLimit(2)
                    Button("Undo") {   // R.string.undo
                        config.onUndoRemove(snackbar.song)
                        self.snackbar = nil
                    }
                    .font(.poppins(14, weight: .semibold))
                    .foregroundStyle(OTTheme.accent)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(OTTheme.surfaceContainerHigh,
                            in: RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 16)
                .padding(.bottom, OTTheme.listItemHeight + 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: snackbar?.id)
    }

    private var queueList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    // item { Spacer(animateContentSize, height selection ? 48 : 0) }
                    // Selection bar (source wraps it in height(0.dp) Column = clipped
                    // dead UI; iOS renders it in this reserved 48pt spacer, same layout).
                    ZStack {
                        Color.clear.frame(height: selection ? 48 : 0)
                        if selection { selectionBar }
                    }
                    .id("OTQHeaderSpacer")
                    .animation(.easeInOut(duration: 0.25), value: selection)

                    ForEach(Array(mutableQueueWindows.enumerated()), id: \.element.uid) { index, window in
                        queueRow(index: index, window: window, proxy: proxy)
                    }
                }
                // contentPadding bottom = systemBars + ListItemHeight + 8
                .padding(.bottom, OTTheme.listItemHeight + 8)
            }
            .background(GeometryReader { geo in
                Color.clear
                    .onAppear { listFrame = geo.frame(in: .global) }
                    .onChange(of: geo.frame(in: .global)) { _, frame in listFrame = frame }
            })
            .onAppear {
                if !mutableQueueWindows.isEmpty { shouldScrollToCurrent = true }
                scrollToCurrent(proxy, animated: false)
            }
            .onChange(of: mutableQueueWindows.isEmpty) { _, isEmpty in
                if !isEmpty && !shouldScrollToCurrent { shouldScrollToCurrent = true }
            }
            .onChange(of: currentPlayingUid) { _, _ in
                if shouldScrollToCurrent { scrollToCurrent(proxy, animated: false) }
            }
            .onChange(of: isExpanded) { _, expanded in
                // LaunchedEffect(state.isCollapsed): scroll to current on expand
                if expanded { scrollToCurrent(proxy, animated: false) }
            }
        }
    }

    private func scrollToCurrent(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let uid = currentPlayingUid,
              let index = mutableQueueWindows.firstIndex(where: { $0.uid == uid })
        else { return }
        // lazyListState.scrollToItem(indexInMutableList + 1) (header spacer at 0)
        if animated {
            withAnimation { proxy.scrollTo(uid, anchor: .top) }
        } else {
            proxy.scrollTo(uid, anchor: .top)
        }
        _ = index
    }

    // MARK: selection bar (Queue.kt:838-912, AnimatedVisibility fade+expand)
    private var selectionBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { selection = false } label: {
                    OTQIcon("xmark", size: 24, color: .white)   // R.drawable.close
                        .frame(width: 48, height: 48)
                }.buttonStyle(.plain)
                // R.string.elements_selected "%1$d songs selected"
                Text("\(selectedSongs.count) songs selected")
                    .font(.poppins(16)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    if selectedSongs.count == mutableQueueWindows.count {
                        selectedSongs.removeAll()
                        selectedItems.removeAll()
                    } else {
                        for window in config.queueWindows
                        where !selectedSongs.contains(where: { $0.id == window.id }) {
                            selectedSongs.append(window)
                            selectedItems.append(window)
                        }
                    }
                } label: {
                    // R.drawable.deselect / select_all
                    OTQIcon(selectedSongs.count == mutableQueueWindows.count
                                ? "checkmark.circle" : "checklist",
                            size: 24, color: .white)
                        .frame(width: 48, height: 48)
                }.buttonStyle(.plain)
                Button {
                    config.onSelectionMenu(selectedSongs)
                } label: {
                    OTQIcon("ellipsis", size: 24, color: .white)   // more_vert
                        .rotationEffect(.degrees(90))
                        .frame(width: 48, height: 48)
                }.buttonStyle(.plain)
            }
            .frame(height: 48)
            if config.pureBlack {
                Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
            }
        }
        .background(config.backgroundColor)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    // MARK: one reorderable + swipeable row (Queue.kt:631-824)
    @ViewBuilder
    private func queueRow(index: Int, window: OTQSong, proxy: ScrollViewProxy) -> some View {
        let isActive = window.uid == currentPlayingUid
        let isDragging = draggingUid == window.uid
        // Finger-follow offset: translation minus slots already moved live.
        let dragOffsetY: CGFloat = isDragging
            ? dragTranslationY - CGFloat(index - dragStartIndex) * OTTheme.listItemHeight
            : 0
        let isSelectedRow: Bool = selection && selectedSongs.contains(where: { $0.id == window.id })
        let rowDragGesture: AnyGesture<DragGesture.Value>? = effectiveLocked
            ? nil
            : dragGesture(index: index, window: window, proxy: proxy)
        OTQQueueRow(song: window,
                    isSelected: isSelectedRow,
                    isActive: isActive,
                    isPlaying: config.isPlaying && isActive,
                    shouldLoadImage: config.shouldLoadImages,
                    backgroundColor: config.backgroundColor,
                    showDragHandle: !effectiveLocked,
                    onMenuClick: { config.onRowMenu(window) },
                    dragHandleGesture: rowDragGesture)
            .id(window.uid)
            .offset(x: swipeUid == window.uid ? swipeOffsetX : 0, y: dragOffsetY)
            .zIndex(isDragging ? 1 : 0)
            .shadow(color: isDragging ? .black.opacity(0.4) : .clear,
                    radius: isDragging ? 8 : 0, y: isDragging ? 4 : 0)
            .onTapGesture { onRowClick(index: index, window: window) }
            .onLongPressGesture(minimumDuration: 0.5) {
                hapticTrigger += 1
                if !selection { selection = true }
                selectedSongs.removeAll()   // source clears songs only, not selectedItems
                selectedSongs.append(window)
            }
            .simultaneousGesture(effectiveLocked ? nil : AnyGesture(swipeGesture(window: window)))
    }

    private func onRowClick(index: Int, window: OTQSong) {
        if selection {
            if let i = selectedSongs.firstIndex(where: { $0.id == window.id }) {
                selectedSongs.remove(at: i)
                selectedItems.removeAll { $0.uid == window.uid }
            } else {
                selectedSongs.append(window)
                selectedItems.append(window)
            }
            return
        }
        if index == config.currentWindowIndex {
            config.onTogglePlayPause()
            return
        }
        if config.togetherIsGuest {
            guard config.allowGuestsToControlPlayback else {
                showToast("Not allowed")
                return
            }
            let trackId = window.id.trimmingCharacters(in: .whitespaces)
            guard !trackId.isEmpty else { return }
            showToast("Requesting host to change the song…")  // together_requesting_song_change
            config.onRequestTogetherSeek(trackId)
            shouldScrollToCurrent = false
        } else {
            config.onSeekToWindow(window)   // seekToDefaultPosition + playWhenReady = true
            shouldScrollToCurrent = false
        }
    }

    /// sh.calvin.reorderable: live move when dragged center crosses neighbor
    /// midpoint (steps = round(translation / ListItemHeight)), clamped to
    /// [0, lastIndex]; auto-scroll inside scrollThresholdPadding
    /// (systemBars + ListItemHeight top/bottom). Commit on drag end.
    private func dragGesture(index: Int, window: OTQSong,
                             proxy: ScrollViewProxy) -> AnyGesture<DragGesture.Value> {
        AnyGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if draggingUid == nil {
                    draggingUid = window.uid
                    dragStartIndex = index
                    dragInfo = nil
                }
                dragTranslationY = value.translation.height
                guard let currentIndex = mutableQueueWindows.firstIndex(where: { $0.uid == window.uid })
                else { return }
                let steps = Int((value.translation.height / OTTheme.listItemHeight).rounded())
                let target = min(max(dragStartIndex + steps, 0),
                                 max(mutableQueueWindows.count - 1, 0))
                if target != currentIndex {
                    // reorderable onMove(from,to): dragInfo keeps first from, latest to
                    let fromList = currentIndex + headerItems
                    let toList = target + headerItems
                    dragInfo = (dragInfo?.from ?? fromList, toList)
                    withAnimation(.easeInOut(duration: 0.2)) {
                        let item = mutableQueueWindows.remove(at: currentIndex)
                        mutableQueueWindows.insert(item, at: target)
                    }
                    // Selection fix-up when the dragged item is the current one
                    if selection, let uid = currentPlayingUid, uid == window.uid {
                        selectedSongs.removeAll()
                        selectedItems.removeAll()
                        if let moved = mutableQueueWindows.first(where: { $0.uid == uid }) {
                            selectedSongs.append(moved)
                            selectedItems.append(moved)
                        }
                    }
                }
                // Auto-scroll: pointer within ListItemHeight of viewport edges
                let now = Date()
                if now.timeIntervalSince(lastAutoScroll) > 0.25, listFrame.height > 0 {
                    if value.location.y < listFrame.minY + OTTheme.listItemHeight,
                       target > 0 {
                        lastAutoScroll = now
                        withAnimation { proxy.scrollTo(mutableQueueWindows[target - 1].uid, anchor: .top) }
                    } else if value.location.y > listFrame.maxY - OTTheme.listItemHeight,
                              target < mutableQueueWindows.count - 1 {
                        lastAutoScroll = now
                        withAnimation { proxy.scrollTo(mutableQueueWindows[target + 1].uid, anchor: .bottom) }
                    }
                }
            }
            .onEnded { _ in
                // LaunchedEffect(isAnyItemDragging == false): commit dragInfo
                if let info = dragInfo, !config.queueWindows.isEmpty {
                    let safeFrom = min(max(info.from - headerItems, 0),
                                       config.queueWindows.count - 1)
                    let safeTo = min(max(info.to - headerItems, 0),
                                     config.queueWindows.count - 1)
                    config.onMoveCommitted(safeFrom, safeTo, config.shuffleModeEnabled)
                }
                dragInfo = nil
                draggingUid = nil
                dragTranslationY = 0
            }
        )
    }

    /// SwipeToDismissBox positionalThreshold = { totalDistance -> totalDistance }
    /// (full-width swipe, either direction), backgroundContent = {} (empty).
    /// Only present when !effectiveLocked; locked rows render content() directly.
    private func swipeGesture(window: OTQSong) -> some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .local)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                swipeUid = window.uid
                swipeOffsetX = value.translation.width
            }
            .onEnded { value in
                let width = max(listFrame.width, 1)
                if abs(value.translation.width) >= width,
                   processedDismissUid != window.uid {
                    processedDismissUid = window.uid
                    config.onRemoveWindow(window)
                    // Snackbar: removed_song_from_playlist + Undo, SnackbarDuration.Short (~4s);
                    // a new dismiss cancels the previous dismissJob.
                    snackbarGeneration += 1
                    let generation = snackbarGeneration
                    snackbar = OTQSnackbar(
                        id: generation,
                        message: "Removed \"\(window.title)\" from playlist",
                        song: window)
                    Task {
                        try? await Task.sleep(nanoseconds: 4_000_000_000)
                        if snackbarGeneration == generation { snackbar = nil }
                    }
                }
                withAnimation(.easeOut(duration: 0.2)) {
                    swipeUid = nil
                    swipeOffsetX = 0
                }
                processedDismissUid = nil   // Settled resets processedDismiss
            }
    }
}

struct OTQSnackbar: Identifiable {
    var id: Int
    var message: String
    var song: OTQSong
}

// MARK: Hidden bottom bar (Queue.kt:918-969)
// Source renders it inside Box(height = 0.dp) at BottomCenter: shuffle button
// (animateScrollToItem(current or 0) then toggle shuffle, alpha 1/0.5),
// expand_more center icon, repeat button (alpha 0.5 when OFF, repeat_one for ONE;
// source throws IllegalStateException on unknown mode). Kept as a zero-height
// view for literal parity; header toggles are the live controls.
struct OTQHiddenBottomBar: View {
    var shuffleModeEnabled: Bool = false
    var repeatMode: Int = OTQRepeat.off
    var onShuffleClick: () -> Void = {}
    var onRepeatClick: () -> Void = {}
    var body: some View {
        ZStack {
            HStack {
                Button(action: onShuffleClick) {
                    OTQIcon("shuffle", size: 24, color: .white)
                        .opacity(shuffleModeEnabled ? 1 : 0.5)
                }.buttonStyle(.plain)
                Spacer()
                Button(action: onRepeatClick) {
                    OTQIcon(repeatMode == OTQRepeat.one ? "repeat.1" : "repeat",
                            size: 24, color: .white)
                        .opacity(repeatMode == OTQRepeat.off ? 0.5 : 1)
                }.buttonStyle(.plain)
            }
            OTQIcon("chevron.down", size: 24, color: .white)   // R.drawable.expand_more
        }
        .frame(height: 0)
        .clipped()
        .allowsHitTesting(false)
    }
}

// Batch 7A part 4 of 4 — ui/player: CanvasArtworkPlayer, CanvasArtworkResolver,
// LyricsScreen, MiniPlayer, MiniPlayerComponents, PlaybackError,
// PlaybackErrorInfo, Thumbnail. Line-by-line Android (Compose) -> iOS SwiftUI.
// Parent must add imports: SwiftUI, Foundation, AVFoundation, AVKit, UIKit.
// Conventions: dp -> pt 1:1, OTTheme tokens, Font.poppins(size, weight:),
// every new top-level type prefixed OTMP (grep-verified: no OTMP* existed).
// Dependencies (player connection, DB, nav, Discord, Together) are injected
// closures/config with defaults; @AppStorage uses the exact Android pref keys.
// iOS-impossible items are captioned inline, never silently skipped.

// MARK: - ui/player/CanvasArtworkPlayer.kt (231 lines)

// AspectRatioFrameLayout.RESIZE_MODE_* (default in Kotlin: RESIZE_MODE_ZOOM).
enum OTMPResizeMode: Int {
    case fit = 0    // RESIZE_MODE_FIT
    case fixedWidth = 1
    case fixedHeight = 2
    case fill = 3   // RESIZE_MODE_FILL
    case zoom = 4   // RESIZE_MODE_ZOOM
    var videoGravity: AVLayerVideoGravity {
        switch self {
        case .fit, .fixedWidth, .fixedHeight: return .resizeAspect
        case .fill: return .resizeAspectFill
        case .zoom: return .resizeAspectFill
        }
    }
}

/// TextureView + AVPlayerLayer host (AndroidView(factory/update) equivalent).
final class OTMPVideoLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct OTMPVideoLayerRepresentable: UIViewRepresentable {
    let player: AVPlayer
    let resizeMode: OTMPResizeMode
    func makeUIView(context: Context) -> OTMPVideoLayerView {
        let view = OTMPVideoLayerView() // MATCH_PARENT x MATCH_PARENT
        view.backgroundColor = .clear
        view.playerLayer.player = player
        view.playerLayer.videoGravity = resizeMode.videoGravity
        return view
    }
    func updateUIView(_ view: OTMPVideoLayerView, context: Context) {
        // exoPlayer.setVideoTextureView(view) on every update.
        if view.playerLayer.player !== player { view.playerLayer.player = player }
        view.playerLayer.videoGravity = resizeMode.videoGravity
    }
}

/// CanvasArtworkPlayer(primaryUrl, fallbackUrl, isPlaying, modifier, resizeMode).
/// ExoPlayer -> AVPlayer: volume = 0, REPEAT_MODE_ONE, playWhenReady = isPlaying,
/// onPlayerError -> primary falls back to fallback, onRenderedFirstFrame ->
/// alpha tween(300ms) 0 -> 1. OkHttp interceptor headers are reproduced on the
/// AVURLAsset; YouTube.proxy (OkHttp proxy) is iOS-impossible for AVPlayer
/// (no per-asset proxy API) — captioned, not applied.
struct OTMPCanvasArtworkPlayer: View {
    var primaryUrl: String?
    var fallbackUrl: String?
    var isPlaying: Bool
    var resizeMode: OTMPResizeMode = .zoom

    @State private var currentUrl: String?
    @State private var isVideoReady = false
    @State private var localFilePath: String?
    @State private var isLocalFile = false
    @State private var player = AVPlayer()
    @State private var statusObservation: NSKeyValueObservation?
    @State private var endObserver: NSObjectProtocol?

    private var primary: String? { primaryUrl.flatMap { $0.isBlankOTMP ? nil : $0 } }
    private var fallback: String? { fallbackUrl.flatMap { $0.isBlankOTMP ? nil : $0 } }
    private var initial: String? { primary ?? fallback }
    // ✅ Usar archivo local si existe, sino la URL
    private var finalUri: String? {
        if isLocalFile, let localFilePath { return localFilePath }
        return currentUrl ?? initial
    }

    var body: some View {
        Group {
            if let finalUri {
                OTMPVideoLayerRepresentable(player: player, resizeMode: resizeMode)
                    .opacity(isVideoReady ? 1 : 0) // animateFloatAsState tween(300)
                    .animation(.linear(duration: 0.3), value: isVideoReady)
                    .task(id: finalUri) { load(uri: finalUri) }
            }
        }
        .task(id: primaryUrl) {
            // LaunchedEffect(primaryUrl): CanvasCacheManager.getCachedCanvasByUrl
            currentUrl = initial
            isVideoReady = false
            if let primaryUrl, let cached = await OTCanvasCacheManager.getCachedCanvasByUrl(primaryUrl) {
                localFilePath = cached.filePath
                isLocalFile = true
                // Timber.d("🎵 CanvasArtworkPlayer - Usando caché local: \(cached.filePath)")
            } else {
                localFilePath = nil
                isLocalFile = false
            }
        }
        .onChange(of: isPlaying) { _, playing in
            // LaunchedEffect(isPlaying): playWhenReady sync.
            if playing { player.play() } else { player.pause() }
        }
        .onDisappear {
            // DisposableEffect(exoPlayer) { onDispose { exoPlayer.release() } }
            player.pause()
            player.replaceCurrentItem(with: nil)
            statusObservation?.invalidate()
            if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        }
    }

    /// OkHttp interceptor: only YouTube media hosts get the client User-Agent
    /// (+ Origin/Referer for WEB clients).
    static func headers(for url: URL) -> [String: String] {
        let host = url.host?.lowercased() ?? ""
        let isYouTubeMediaHost = host.hasSuffix("googlevideo.com")
            || host.hasSuffix("googleusercontent.com")
            || host.hasSuffix("youtube.com")
            || host.hasSuffix("youtube-nocookie.com")
            || host.hasSuffix("ytimg.com")
        guard isYouTubeMediaHost else { return [:] }
        let clientParam = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "c" })?.value?
            .trimmingCharacters(in: .whitespaces) ?? ""
        let upper = clientParam.uppercased()
        let isWeb = upper.hasPrefix("WEB") || upper.hasPrefix("WEB_REMIX")
            || url.absoluteString.uppercased().contains("C=WEB")
        let userAgent: String
        if upper.hasPrefix("WEB") || upper.hasPrefix("WEB_REMIX") {
            userAgent = OTYouTubeClient.USER_AGENT_WEB
        } else if upper.hasPrefix("IOS") {
            userAgent = OTYouTubeClient.IOS.userAgent
        } else if upper.hasPrefix("ANDROID_VR") {
            userAgent = OTYouTubeClient.ANDROID_VR_NO_AUTH.userAgent
        } else if upper.hasPrefix("ANDROID") {
            userAgent = OTYouTubeClient.MOBILE.userAgent
        } else {
            userAgent = OTYouTubeClient.USER_AGENT_WEB
        }
        var headers = ["User-Agent": userAgent]
        if isWeb {
            headers["Origin"] = OTYouTubeClient.ORIGIN_YOUTUBE_MUSIC
            headers["Referer"] = OTYouTubeClient.REFERER_YOUTUBE_MUSIC
        }
        return headers
    }

    /// MimeTypes selection from Kotlin. AVFoundation infers HLS (.m3u8) vs MP4
    /// from the asset itself, so this is kept for parity/logging only.
    func mimeType(for uri: String) -> String {
        let lowercaseUrl = uri.lowercased()
        if lowercaseUrl.contains("m3u8") { return "application/x-mpegURL" } // APPLICATION_M3U8
        if lowercaseUrl.contains("mp4") { return "video/mp4" } // VIDEO_MP4
        if let primary, uri == primary { return "application/x-mpegURL" }
        if let fallback, uri == fallback { return "video/mp4" }
        return "application/x-mpegURL"
    }

    private func load(uri: String) {
        // LaunchedEffect(currentUrl, exoPlayer): stop, setMediaItem, prepare,
        // playWhenReady = isPlaying. AudioAttributes(USAGE_MEDIA/MOVIE,
        // handleAudioFocus=false) + volume=0 -> muted, no session change.
        let normalized = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = mimeType(for: normalized)
        let url: URL?
        if normalized.hasPrefix("/") { url = URL(fileURLWithPath: normalized) }
        else { url = URL(string: normalized) }
        guard let url else { handleError(); return }
        let asset = AVURLAsset(url: url, options: [
            "AVURLAssetHTTPHeaderFieldsKey": Self.headers(for: url),
        ])
        let item = AVPlayerItem(asset: asset)
        player.isMuted = true
        player.volume = 0
        player.actionAtItemEnd = .none // REPEAT_MODE_ONE handled below
        statusObservation?.invalidate()
        statusObservation = item.observe(\.status, options: [.new]) { observed, _ in
            DispatchQueue.main.async {
                switch observed.status {
                case .readyToPlay:
                    isVideoReady = true // onRenderedFirstFrame (closest AVPlayer signal)
                case .failed:
                    handleError() // onPlayerError
                default:
                    break
                }
            }
        }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { _ in
            player.seek(to: .zero) // REPEAT_MODE_ONE
            if isPlaying { player.play() }
        }
        player.replaceCurrentItem(with: item)
        if isPlaying { player.play() } else { player.pause() }
    }

    private func handleError() {
        // onPlayerError: primary -> fallback, else give up (stays invisible).
        let next = (currentUrl ?? initial) == primary ? fallback : nil
        if let next, !next.isBlankOTMP {
            currentUrl = next
            isVideoReady = false
            isLocalFile = false
        }
    }
}

// String.isBlank() helper without polluting String's namespace with a
// non-OTMP name (extension member itself is OTMP-suffixed).
extension String {
    var isBlankOTMP: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

// MARK: - ui/player/CanvasArtworkResolver.kt (172 lines)

// Orquestador de proveedores de canvas.
// Usa Apple Music Artwork Provider como fuente principal.
// Orden: Apple Music → Custom Canvas → Tidal (fallback)
enum OTMPCanvasArtworkResolver {
    /// fetchCanvasArtworkForPlayback(songTitleRaw, artistNameRaw, albumName, source)
    static func fetchCanvasArtworkForPlayback(
        songTitleRaw: String,
        artistNameRaw: String,
        albumName: String? = nil,
        source: OTCanvasSource = .auto
    ) async -> OTCanvasArtworkModel? {
        let songTitle = normalizeCanvasSongTitle(songTitleRaw)
        let artistName = normalizeCanvasArtistName(artistNameRaw)
        // Timber.d("🎵 Canvas Resolver - Buscando: \(songTitle) - \(artistName) (album=\(albumName))")

        // Genera combinaciones (normalizado + raw) para mayor cobertura
        var candidates: [(song: String, artist: String, album: String?)] = []
        func addCandidate(_ song: String, _ artist: String, _ album: String?) {
            // linkedSetOf: insertion-ordered, de-duplicated.
            if !candidates.contains(where: { $0.song == song && $0.artist == artist && $0.album == album }) {
                candidates.append((song, artist, album))
            }
        }
        addCandidate(songTitle, artistName, albumName)
        addCandidate(songTitleRaw, artistName, albumName)
        addCandidate(songTitle, artistNameRaw, albumName)
        addCandidate(songTitleRaw, artistNameRaw, albumName)

        // 🔧 Fix: además del artista primario, probar cada artista individual
        // (feat., colabs, "x", "&", etc.) porque el canvas puede estar guardado
        // solo con el artista secundario (ej: "Tito Double P, Peso Pluma" ->
        // el canvas está indexado únicamente como "Peso Pluma").
        for singleArtist in splitAndNormalizeArtists(artistNameRaw) {
            addCandidate(songTitle, singleArtist, albumName)
            addCandidate(songTitleRaw, singleArtist, albumName)
        }

        let filteredCandidates = candidates.filter { !$0.song.isBlankOTMP && !$0.artist.isBlankOTMP }

        // firstNotNullOfOrNull { fetchFromSource(...)?.takeIf { preferred not blank } }
        for candidate in filteredCandidates {
            if let result = await fetchFromSource(
                song: candidate.song, artist: candidate.artist,
                album: candidate.album, source: source),
               let preferred = result.preferredAnimationUrl, !preferred.isBlankOTMP {
                return result
            }
        }
        return nil
    }

    private static func fetchFromSource(
        song: String, artist: String, album: String?, source: OTCanvasSource
    ) async -> OTCanvasArtworkModel? {
        let result: OTCanvasArtworkModel?
        switch source {
        case .auto:
            // 🔥 NUEVO ORDEN: Apple Music → Custom Canvas → Tidal (fallback)
            if let apple = await OTAppleMusicArtworkProvider.getBySongArtist(
                song: song, artist: artist, album: album) {
                result = apple
            } else if let custom = await OTCustomCanvasProvider.getBySongArtist(
                song: song, artist: artist,
                // 🔧 Fix: NO inventar el álbum con el título de la canción.
                album: album ?? "") {
                result = custom
            } else {
                result = await OTTidalCanvasProvider.getBySongArtist(
                    song: song, artist: artist, album: album)
            }
        case .appleMusic:
            result = await OTAppleMusicArtworkProvider.getBySongArtist(
                song: song, artist: artist, album: album)
        case .custom:
            result = await OTCustomCanvasProvider.getBySongArtist(
                song: song, artist: artist, album: album ?? "")
        case .tidal:
            result = await OTTidalCanvasProvider.getBySongArtist(
                song: song, artist: artist, album: album)
        }
        // Timber.d(result != nil ? "🎵 Canvas Resolver - ✅ Encontrado en
        //   \(source.rawValue): \(result!.preferredAnimationUrl ?? "")"
        //   : "🎵 Canvas Resolver - ❌ No encontrado para: \(song) - \(artist)")
        return result
    }

    // -----------------------------------------------------------------------
    // Funciones de normalización
    // -----------------------------------------------------------------------

    private static func regexReplace(_ value: String, _ pattern: String,
                                     caseInsensitive: Bool = false) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : [])
        else { return value }
        return regex.stringByReplacingMatches(
            in: value, range: NSRange(value.startIndex..., in: value), withTemplate: "")
    }

    static func normalizeCanvasSongTitle(_ raw: String) -> String {
        var value = raw
        // Eliminar corchetes: [Official Video], [Remastered], etc.
        value = regexReplace(value, #"\s*\[[^]]*]"#)
        // Eliminar feat. / ft. / featuring entre paréntesis
        value = regexReplace(value, #"\s*\((?:feat\.?|ft\.?|featuring|with)\b[^)]*\)"#,
                             caseInsensitive: true)
        // Eliminar sufijos de tipo de contenido entre paréntesis
        value = regexReplace(
            value,
            #"\s*\((?:official\s*)?(?:music\s*)?(?:video|mv|lyrics?|audio|visualizer|live|remaster(?:ed)?|version|edit|mix|remix)[^)]*\)"#,
            caseInsensitive: true)
        // Eliminar sufijos separados por guion
        value = regexReplace(
            value,
            #"\s*-\s*(?:official\s*)?(?:music\s*)?(?:video|mv|lyrics?|audio|visualizer|live|remaster(?:ed)?|version|edit|mix|remix)\b.*$"#,
            caseInsensitive: true)
        value = collapseWhitespace(raw: value) // .replace(Regex("\\s+"), " ")
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        value = collapseWhitespace(raw: value)
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func collapseWhitespace(raw: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"\s+"#) else { return raw }
        return regex.stringByReplacingMatches(
            in: raw, range: NSRange(raw.startIndex..., in: raw), withTemplate: " ")
    }

    private static let artistSplitPattern =
        #"(?:\s*,\s*|\s*&\s*|\s+×\s+|\s+x\s+|\bfeat\.?\b|\bft\.?\b|\bfeaturing\b|\bwith\b)"#

    private static func splitArtists(_ raw: String, limit: Int? = nil) -> [String] {
        guard let regex = try? NSRegularExpression(
            pattern: artistSplitPattern, options: [.caseInsensitive])
        else { return [raw] }
        let matches = regex.matches(in: raw, range: NSRange(raw.startIndex..., in: raw))
        var parts: [String] = []
        var lastEnd = raw.startIndex
        for match in matches {
            if let limit, parts.count >= limit - 1 { break }
            guard let range = Range(match.range, in: raw) else { continue }
            parts.append(String(raw[lastEnd..<range.lowerBound]))
            lastEnd = range.upperBound
        }
        parts.append(String(raw[lastEnd...]))
        return parts
    }

    static func normalizeCanvasArtistName(_ raw: String) -> String {
        let first = splitArtists(raw, limit: 2).first ?? ""
        return collapseWhitespace(raw: first).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func splitAndNormalizeArtists(_ raw: String) -> [String] {
        splitArtists(raw)
            .map { collapseWhitespace(raw: $0).trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isBlankOTMP }
    }
}

// MARK: - ui/player/LyricsScreen.kt (901 lines)

// Player.REPEAT_MODE_* / STATE_* and SliderStyle / PlayerBackgroundStyle enums.
enum OTMPRepeatMode: Int { case off = 0, one = 1, all = 2 } // OFF/ONE/ALL
enum OTMPPlaybackState: Int { case idle = 1, buffering = 2, ready = 3, ended = 4 }
enum OTMPSliderStyle: String { case standard = "Standard", wavy = "Wavy"
    case thick = "Thick", circular = "Circular", simple = "Simple" }
enum OTMPPlayerBackgroundStyle: String {
    case `default` = "DEFAULT", blur = "BLUR", gradient = "GRADIENT"
    case coloring = "COLORING", blurGradient = "BLUR_GRADIENT", glow = "GLOW"
    case glowAnimated = "GLOW_ANIMATED", custom = "CUSTOM", spotify = "SPOTIFY"
    /// textBackgroundColor / icBackgroundColor when-branches in LyricsScreen
    /// and Thumbnail: DEFAULT -> onBackground/surface, everything else
    /// White/Black.
    var textColor: Color { .white } // onBackground is white in the dark scheme
    var iconBackgroundColor: Color {
        self == .default ? OTTheme.surface : .black
    }
}

/// makeTimeString (utils): ms -> "m:ss" / "h:mm:ss".
enum OTMPTimeString {
    static func make(_ ms: Int64) -> String {
        let totalSeconds = max(0, ms / 1000)
        let hours = totalSeconds / 3600, minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, seconds) }
        return String(format: "%d:%02d", minutes, seconds)
    }
}

/// StyledPlaybackSlider (ui/component, used by LyricsScreen): value in ms.
/// Track height by SliderStyle; active = textBackgroundColor.
struct OTMPStyledPlaybackSlider: View {
    var style: OTMPSliderStyle = .standard
    @Binding var value: Float
    var valueRange: ClosedRange<Float>
    var onValueChange: (Float) -> Void = { _ in }
    var onValueChangeFinished: () -> Void = {}
    var activeColor: Color = .white
    var isPlaying: Bool = false

    @State private var dragging = false
    private var fraction: CGFloat {
        let span = valueRange.upperBound - valueRange.lowerBound
        guard span > 0 else { return 0 }
        return CGFloat(min(max((value - valueRange.lowerBound) / span, 0), 1))
    }
    private var trackHeight: CGFloat {
        switch style {
        case .standard, .simple: return 4
        case .wavy: return 6
        case .thick: return 10
        case .circular: return 4
        }
    }
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(activeColor.opacity(0.24)).frame(height: trackHeight)
                if style == .wavy && isPlaying {
                    // Wavy active track (Material3 expressive) approximated
                    // with a sine path; exact wave phase is iOS-impossible
                    // to match frame-for-frame.
                    OTMPWavyLine(fraction: fraction)
                        .stroke(activeColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .frame(height: 12)
                } else {
                    Capsule().fill(activeColor)
                        .frame(width: geo.size.width * fraction, height: trackHeight)
                }
                Circle().fill(activeColor)
                    .frame(width: style == .circular ? 16 : 12,
                           height: style == .circular ? 16 : 12)
                    .offset(x: geo.size.width * fraction - 6)
            }
            .frame(height: 24)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    dragging = true
                    let f = min(max(drag.location.x / max(geo.size.width, 1), 0), 1)
                    let newValue = valueRange.lowerBound
                        + Float(f) * (valueRange.upperBound - valueRange.lowerBound)
                    value = newValue
                    onValueChange(newValue)
                }
                .onEnded { _ in dragging = false; onValueChangeFinished() })
        }
        .frame(height: 24)
        .accessibilityValue(Text(OTMPTimeString.make(Int64(value))))
    }
}

struct OTMPWavyLine: Shape {
    var fraction: CGFloat
    var animatableData: CGFloat {
        get { fraction } set { fraction = newValue }
    }
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width * fraction
        guard width > 0 else { return path }
        let midY = rect.midY, amplitude: CGFloat = 3, wavelength: CGFloat = 18
        path.move(to: CGPoint(x: 0, y: midY))
        var x: CGFloat = 0
        while x <= width {
            path.addLine(to: CGPoint(
                x: x, y: midY + amplitude * sin(x / wavelength * 2 * .pi)))
            x += 2
        }
        return path
    }
}

/// BigSeekBar (ui/component): no-thumb volume bar, progress 0...1.
struct OTMPBigSeekBar: View {
    @Binding var progress: Float
    var onProgressChange: (Float) -> Void = { _ in }
    var color: Color = .white
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.24)).frame(height: 6)
                Capsule().fill(color)
                    .frame(width: geo.size.width * CGFloat(min(max(progress, 0), 1)),
                           height: 6)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    let f = Float(min(max(drag.location.x / max(geo.size.width, 1), 0), 1))
                    progress = f
                    onProgressChange(f)
                })
        }
    }
}

/// PlayerBackground (ui/player): DEFAULT surface; BLUR artwork blur;
/// GRADIENT/COLORING/BLUR_GRADIENT/GLOW/GLOW_ANIMATED/SPOTIFY extracted
/// gradient; CUSTOM user image with blur/contrast/brightness prefs.
/// Palette extraction is injected (extractGradientColors) — Android Palette
/// has no exact iOS equivalent, captioned in LyricsScreen below.
struct OTMPPlayerBackground: View {
    var style: OTMPPlayerBackgroundStyle
    var thumbnailUrl: String?
    var gradientColors: [Color] = []
    var disableBlur: Bool = true
    var blurRadius: Double = 36
    var customImageUri: String = ""
    var customBlur: Double = 0
    var customContrast: Double = 1
    var customBrightness: Double = 1

    private var defaultGradient: [Color] {
        [OTTheme.surface, Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)]
    } // surface -> surfaceVariant (#1C1C1E)
    var body: some View {
        ZStack {
            OTTheme.background
            switch style {
            case .default:
                OTTheme.surface
            case .blur, .blurGradient:
                artwork(blur: disableBlur ? 0 : blurRadius)
                if style == .blurGradient {
                    LinearGradient(colors: (gradientColors.isEmpty
                        ? defaultGradient : gradientColors)
                        .map { $0.opacity(0.55) },
                        startPoint: .top, endPoint: .bottom)
                }
            case .gradient, .coloring, .spotify:
                LinearGradient(colors: gradientColors.isEmpty
                    ? defaultGradient : gradientColors,
                    startPoint: .top, endPoint: .bottom)
            case .glow, .glowAnimated:
                LinearGradient(colors: gradientColors.isEmpty
                    ? defaultGradient : gradientColors,
                    startPoint: .top, endPoint: .bottom)
                artwork(blur: 60).opacity(0.45) // glow halo behind content
            case .custom:
                if !customImageUri.isEmpty {
                    customImage
                        .blur(radius: customBlur)
                        .contrast(customContrast)
                        .brightness(customBrightness - 1)
                }
            }
        }
        .ignoresSafeArea()
    }
    private func artwork(blur: Double) -> some View {
        AsyncImage(url: thumbnailUrl.flatMap(URL.init(string:))) { image in
            image.resizable().scaledToFill()
        } placeholder: { OTTheme.surfaceContainer }
        .blur(radius: blur)
        .clipped()
    }
    @ViewBuilder private var customImage: some View {
        if customImageUri.hasPrefix("/") || customImageUri.hasPrefix("file://"),
           let uiImage = UIImage(contentsOfFile:
               customImageUri.replacingOccurrences(of: "file://", with: "")) {
            Image(uiImage: uiImage).resizable().scaledToFill().clipped()
        } else {
            AsyncImage(url: URL(string: customImageUri)) { image in
                image.resizable().scaledToFill()
            } placeholder: { OTTheme.surfaceContainer }
            .clipped()
        }
    }
}

/// Injected dependencies for LyricsScreen (playerConnection/database/nav).
struct OTMPLyricsScreenConfig {
    var title: String = ""
    var mediaId: String = ""
    var thumbnailUrl: String? = nil
    var lyricsSyncOffset: Int = 0
    var isPlaying: Bool = false
    var playbackState: OTMPPlaybackState = .ready
    var repeatMode: OTMPRepeatMode = .off
    var shuffleModeEnabled: Bool = false
    var currentLyrics: String? = nil
    var positionProvider: () -> Int64 = { 0 }       // player.currentPosition
    var durationProvider: () -> Int64 = { Int64.min } // C.TIME_UNSET
    var onBackClick: () -> Void = {}
    var onSeek: (Int64) -> Void = { _ in }          // player.seekTo
    var onTogglePlayPause: () -> Void = {}
    var onSeekPrevious: () -> Void = {}
    var onSeekNext: () -> Void = {}
    var onToggleRepeatMode: () -> Void = {}
    var onToggleShuffle: () -> Void = {}
    /// LyricsHelper.getLyrics + database upsert(LyricsEntity) (Hilt entry point).
    var fetchAndSaveLyrics: () async -> Void = {}
    /// Palette + PlayerColorExtractor.extractGradientColors.
    var extractGradientColors: () async -> [Color] = { [] }
    /// Lyrics / LyricsV2 component (sliderPositionProvider, lyricsSyncOffset).
    var lyricsContent: (_ useV2: Bool, _ sliderPositionMs: Int64?,
                        _ syncOffset: Int) -> AnyView = { _, _, _ in AnyView(EmptyView()) }
    /// LyricsMenu dialog content (lyricsProvider, mediaMetadataProvider).
    var lyricsMenuContent: (_ onDismiss: @escaping () -> Void) -> AnyView = {
        _ in AnyView(EmptyView())
    }
}

/// LyricsScreen(mediaMetadata, navController, onBackClick, lyricsSyncOffset).
/// Portrait + landscape layouts reproduced with the exact paddings/sizes;
/// control rows are factored into helpers shared by both orientations
/// (Kotlin duplicates them verbatim — same numbers either way).
struct OTMPLyricsScreen: View {
    var config: OTMPLyricsScreenConfig
    @Binding var volume: Float // playerConnection.service.playerVolume

    @State private var showLyricsMenu = false
    @State private var position: Int64 = 0
    @State private var duration: Int64 = Int64.min // C.TIME_UNSET
    @State private var sliderPosition: Int64? = nil
    @State private var gradientColors: [Color] = []
    @State private var gradientColorsCache: [String: [Color]] = [:]

    @AppStorage("sliderStyle") private var sliderStyleRaw = "Standard"
    @AppStorage("useLyricsV2") private var useLyricsV2 = false
    @AppStorage("playerBackgroundStyle") private var playerBackgroundRaw = "DEFAULT"
    @AppStorage("disableBlur") private var disableBlur = true
    @AppStorage("blurRadius") private var blurRadius = 36.0
    @AppStorage("playerCustomImageUri") private var playerCustomImageUri = ""
    @AppStorage("playerCustomBlur") private var playerCustomBlur = 0.0
    @AppStorage("playerCustomContrast") private var playerCustomContrast = 1.0
    @AppStorage("playerCustomBrightness") private var playerCustomBrightness = 1.0

    private var sliderStyle: OTMPSliderStyle {
        OTMPSliderStyle(rawValue: sliderStyleRaw) ?? .standard
    }
    private var playerBackground: OTMPPlayerBackgroundStyle {
        OTMPPlayerBackgroundStyle(rawValue: playerBackgroundRaw) ?? .default
    }
    private var isLoading: Bool {
        config.playbackState == .buffering || sliderPosition != nil
    }
    private var textBackgroundColor: Color { playerBackground.textColor }
    // icBackgroundColor is computed in Kotlin but unused in this file.
    private var icBackgroundColor: Color { playerBackground.iconBackgroundColor }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                OTMPPlayerBackground(
                    style: playerBackground,
                    thumbnailUrl: config.thumbnailUrl,
                    gradientColors: gradientColors,
                    disableBlur: disableBlur,
                    blurRadius: blurRadius,
                    customImageUri: playerCustomImageUri,
                    customBlur: playerCustomBlur,
                    customContrast: playerCustomContrast,
                    customBrightness: playerCustomBrightness)
                if geo.size.width > geo.size.height {
                    landscapeLayout // ORIENTATION_LANDSCAPE split screen
                } else {
                    portraitLayout
                }
            }
        }
        .task(id: config.mediaId) {
            // Auto-fetch lyrics when no lyrics found (delay 500ms, IO,
            // errors swallowed silently — user can manually refetch).
            if config.currentLyrics == nil {
                try? await Task.sleep(nanoseconds: 500_000_000)
                await config.fetchAndSaveLyrics()
            }
        }
        .task(id: "\(config.mediaId)|\(playerBackgroundRaw)") {
            // Gradient extraction for SPOTIFY/GRADIENT/COLORING/
            // BLUR_GRADIENT/GLOW/GLOW_ANIMATED (Palette, cached per id).
            let needsGradient: [OTMPPlayerBackgroundStyle] =
                [.spotify, .gradient, .coloring, .blurGradient, .glow, .glowAnimated]
            guard needsGradient.contains(playerBackground) else {
                gradientColors = []
                return
            }
            guard config.thumbnailUrl != nil else { gradientColors = []; return }
            if let cached = gradientColorsCache[config.mediaId] {
                gradientColors = cached
            } else {
                let extracted = await config.extractGradientColors()
                let colors = extracted.isEmpty
                    ? [OTTheme.surface,
                       Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)]
                    : extracted // defaultGradientColors fallback
                gradientColorsCache[config.mediaId] = colors
                gradientColors = colors
            }
        }
        .task(id: config.playbackState) {
            // LaunchedEffect(playbackState): while READY, poll every 100ms.
            guard config.playbackState == .ready else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                position = config.positionProvider()
                duration = config.durationProvider()
            }
        }
        // BackHandler(onBack = onBackClick): iOS has no hardware back;
        // the expand_more button + sheet swipe-dismiss call onBackClick.
        .fullScreenCover(isPresented: $showLyricsMenu) {
            // Dialog(usePlatformDefaultWidth=false, decorFitsSystemWindows=false)
            config.lyricsMenuContent { showLyricsMenu = false }
                .ignoresSafeArea()
        }
    }

    // MARK: Header (identical in both orientations)
    private var header: some View {
        HStack {
            // Down arrow button (left), 32pt, ripple radius 16
            Button { config.onBackClick() } label: {
                Image(systemName: "chevron.down") // R.drawable.expand_more
                    .font(.system(size: 24))
                    .foregroundStyle(textBackgroundColor)
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel("Close") // R.string.close
            Spacer()
            VStack {
                Text("Now Playing") // R.string.now_playing, titleMedium
                    .font(.poppins(16, weight: .medium))
                    .foregroundStyle(textBackgroundColor)
                Text(config.title) // bodyMedium, alpha 0.8, 1 line ellipsis
                    .font(.poppins(14))
                    .foregroundStyle(textBackgroundColor.opacity(0.8))
                    .lineLimit(1).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity)
            Spacer()
            // More button (right), 32pt, icon 20pt
            Button { showLyricsMenu = true } label: {
                Image(systemName: "ellipsis") // R.drawable.more_horiz
                    .font(.system(size: 20))
                    .foregroundStyle(textBackgroundColor)
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel("More options") // R.string.more_options
        }
        .padding(.horizontal, 24).padding(.vertical, 16)
        .zIndex(1)
    }

    private var lyricsBox: some View {
        config.lyricsContent(useLyricsV2, sliderPosition, config.lyricsSyncOffset)
    }

    private var sliderAndTimes: some View {
        VStack(spacing: 0) {
            OTMPStyledPlaybackSlider(
                style: sliderStyle,
                value: Binding(
                    get: { Float(sliderPosition ?? position) },
                    set: { sliderPosition = Int64($0) }),
                valueRange: 0...(duration == Int64.min ? 0 : Float(duration)),
                onValueChange: { sliderPosition = Int64($0) },
                onValueChangeFinished: {
                    if let target = sliderPosition {
                        config.onSeek(target)
                        position = target
                    }
                    sliderPosition = nil
                },
                activeColor: textBackgroundColor,
                isPlaying: config.isPlaying)
            HStack {
                Text(OTMPTimeString.make(sliderPosition ?? position))
                Spacer()
                Text(duration != Int64.min ? OTMPTimeString.make(duration) : "")
            }
            .font(.poppins(12)) // bodySmall, alpha 0.7
            .foregroundStyle(textBackgroundColor.opacity(0.7))
            .padding(.horizontal, 16)
        }
    }

    private var controlRow: some View {
        HStack {
            Spacer()
            // Repeat 40pt, icon 20pt, off = alpha 0.4
            Button { config.onToggleRepeatMode() } label: {
                Image(systemName: config.repeatMode == .one
                      ? "repeat.1" : "repeat") // repeat_one / repeat
                    .font(.system(size: 20))
                    .foregroundStyle(config.repeatMode == .off
                        ? textBackgroundColor.opacity(0.4) : textBackgroundColor)
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel(config.repeatMode == .off ? "Repeat Off"
                : config.repeatMode == .all ? "Repeat All" : "Repeat One")
            Spacer()
            Button { config.onSeekPrevious() } label: {
                Image(systemName: "backward.end.fill") // skip_previous
                    .font(.system(size: 24))
                    .foregroundStyle(textBackgroundColor)
                    .frame(width: 40, height: 40)
            }
            Spacer()
            // Play/Pause 56pt, icon/spinner 36pt, strokeWidth 3
            Button { config.onTogglePlayPause() } label: {
                Group {
                    if isLoading {
                        ProgressView().controlSize(.large)
                            .tint(textBackgroundColor)
                            .frame(width: 36, height: 36)
                    } else {
                        Image(systemName: config.isPlaying
                              ? "pause.fill" : "play.fill") // pause / play
                            .font(.system(size: 36))
                            .foregroundStyle(textBackgroundColor)
                    }
                }
                .frame(width: 56, height: 56)
            }
            .accessibilityLabel(config.isPlaying ? "Pause" : "Play") // R.string.play
            Spacer()
            Button { config.onSeekNext() } label: {
                Image(systemName: "forward.end.fill") // skip_next
                    .font(.system(size: 24))
                    .foregroundStyle(textBackgroundColor)
                    .frame(width: 40, height: 40)
            }
            Group { // ViewBuilder 10-child limit (iOS 17 SDK)
            Spacer()
            // Shuffle 40pt, icon 20pt, off = alpha 0.4
            Button { config.onToggleShuffle() } label: {
                Image(systemName: "shuffle") // R.drawable.shuffle
                    .font(.system(size: 20))
                    .foregroundStyle(config.shuffleModeEnabled
                        ? textBackgroundColor : textBackgroundColor.opacity(0.4))
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel("Shuffle") // R.string.shuffle
            Spacer()
            }
        }
        .padding(.horizontal, 8) // Arrangement.SpaceEvenly
    }

    private func volumeRow(barHeight: CGFloat) -> some View {
        HStack(spacing: 0) {
            Image(systemName: "speaker.slash.fill") // volume_off, 20pt
                .font(.system(size: 20)).foregroundStyle(textBackgroundColor)
                .accessibilityLabel("Minimum Volume")
            OTMPBigSeekBar(progress: $volume,
                           onProgressChange: { volume = $0 },
                           color: textBackgroundColor)
                .frame(height: barHeight)
                .padding(.horizontal, 16)
            Image(systemName: "speaker.wave.3.fill") // volume_up, 20pt
                .font(.system(size: 20)).foregroundStyle(textBackgroundColor)
                .accessibilityLabel("Maximum Volume")
        }
        .padding(.horizontal, 48)
    }

    private var landscapeLayout: some View {
        VStack(spacing: 0) {
            header // unified header across full width
            HStack(spacing: 0) {
                // Lyrics side (Kotlin comment says "Right", code places it
                // first/left; literal code order kept), centered.
                VStack {
                    lyricsBox
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, 16)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Controls side, horizontal 48, vertically centered.
                VStack(spacing: 0) {
                    sliderAndTimes
                    Spacer().frame(height: 24)
                    controlRow
                    Spacer().frame(height: 24)
                    volumeRow(barHeight: 24) // landscape BigSeekBar 24dp
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 48)
            }
        }
    }

    private var portraitLayout: some View {
        VStack(spacing: 0) {
            header
            lyricsBox
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, 16)
            VStack(spacing: 0) {
                sliderAndTimes
                Spacer().frame(height: 24)
                controlRow
                Spacer().frame(height: 24)
                volumeRow(barHeight: 20) // portrait BigSeekBar 20dp
                Spacer().frame(height: 8)
            }
            .padding(.horizontal, 48).padding(.vertical, 16)
        }
    }
}

// MARK: - ui/player/MiniPlayer.kt (122 lines)

/// MiniPlayer(position, duration, modifier, pureBlack, navController, state)
/// -> NewMiniPlayer. NavController/BottomSheetState become injected callbacks
/// in OTMPMiniPlayerConfig; LocalFrostedGlass.isEnabled -> enableLiquidGlass.
struct OTMPMiniPlayer: View {
    var position: Int64
    var duration: Int64
    var pureBlack: Bool
    var config: OTMPMiniPlayerConfig = OTMPMiniPlayerConfig()

    @AppStorage("swipeSensitivity") private var swipeSensitivity = 0.73
    @AppStorage("swipeThumbnail") private var swipeThumbnail = true
    @AppStorage("enableLiquidGlass") private var enableLiquidGlass = false
    // luminanceAnimation = Animatable(0.3f), never animated in this file.
    let luminance: Double = 0.3 // not private: memberwise init access

    var body: some View {
        OTMPSwipeableMiniPlayerBox(
            swipeSensitivity: Float(swipeSensitivity),
            swipeThumbnail: swipeThumbnail,
            canSkipPrevious: config.canSkipPrevious,
            canSkipNext: config.canSkipNext,
            pureBlack: pureBlack,
            useLegacyBackground: false,
            onSeekPrevious: config.onSeekPrevious,
            onSeekNext: config.onSeekNext,
            onSongChanged: config.onSongChanged
        ) { offsetX in
            OTMPNewMiniPlayerContent(
                pureBlack: pureBlack, position: position, duration: duration,
                config: config)
            .frame(maxWidth: .infinity)
            .frame(minHeight: OTTheme.miniPlayerHeight) // heightIn(min=64dp)
            .offset(x: offsetX)
            .background {
                if enableLiquidGlass {
                    // frostedGlassSurface(RoundedCornerShape(32dp), luminance)
                    // iOS: ultraThinMaterial + luminance white overlay.
                    RoundedRectangle(cornerRadius: 32)
                        .fill(.ultraThinMaterial)
                        .overlay(RoundedRectangle(cornerRadius: 32)
                            .fill(Color.white.opacity(luminance * 0.18)))
                        .overlay(RoundedRectangle(cornerRadius: 32)
                            .stroke(Color.white.opacity(0.14), lineWidth: 0.5))
                } else {
                    RoundedRectangle(cornerRadius: 32)
                        .fill(OTTheme.surfaceContainer) // clip(32dp)+background
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 32))
        }
    }
}

// MARK: - ui/player/MiniPlayerComponents.kt (649 lines)

struct OTMPArtist: Equatable, Hashable {
    var id: String? = nil
    var name: String
}

/// MediaMetadata subset used by the mini player / thumbnail.
struct OTMPMediaMetadata: Equatable {
    var id: String = ""
    var title: String = ""
    var artists: [OTMPArtist] = []
    var albumTitle: String? = nil
    var thumbnailUrl: String? = nil
}

/// PlayerConnection + nav + Together + Discord, injected.
struct OTMPMiniPlayerConfig {
    var mediaMetadata: OTMPMediaMetadata? = nil
    var isPlaying: Bool = false
    var playbackState: OTMPPlaybackState = .ready
    var canSkipPrevious: Bool = false
    var canSkipNext: Bool = false
    var isLiked: Bool = false
    var togetherActive: Bool = false // togetherSessionState !is Idle
    var onSeekPrevious: () -> Void = {}
    var onSeekNext: () -> Void = {}
    var onTogglePlayPause: () -> Void = {}
    var onReplayFromStart: () -> Void = {} // seekTo(0,0); playWhenReady=true
    var onToggleLike: () -> Void = {}
    var onOpenArtist: (String) -> Void = { _ in } // navigate("artist/$id"); collapseSoft()
    /// DiscordPresenceManager.restart() if running (Android-only service;
    /// injected so the parent can no-op / bridge it on iOS).
    var onSongChanged: () -> Void = {}
}

/// SwipeableMiniPlayerBox: horizontal drag to skip, exact threshold math.
/// Content receives offsetX (Animatable, spring NoBouncy/StiffnessLow).
struct OTMPSwipeableMiniPlayerBox<Content: View>: View {
    var swipeSensitivity: Float
    var swipeThumbnail: Bool
    var canSkipPrevious: Bool
    var canSkipNext: Bool
    var pureBlack: Bool = false
    var useLegacyBackground: Bool = false
    var onSeekPrevious: () -> Void = {}
    var onSeekNext: () -> Void = {}
    var onSongChanged: () -> Void = {}
    @ViewBuilder var content: (CGFloat) -> Content

    @Environment(\.layoutDirection) private var layoutDirection
    @State private var offsetX: CGFloat = 0
    @State private var dragStartTime: Date? = nil
    @State private var totalDragDistance: CGFloat = 0
    @State private var lastTranslation: CGFloat = 0

    // calculateAutoSwipeThreshold(swipeSensitivity)
    private var autoSwipeThreshold: Int {
        Int((600 / (1 + exp(-(-11.44748 * Double(swipeSensitivity) + 9.04945)))).rounded())
    }

    var body: some View {
        ZStack {
            content(offsetX)
            // Visual indicator: |offset| > 50, icon 24dp, alpha ramps to 1.
            if abs(offsetX) > 50 {
                HStack {
                    if offsetX > 0 {
                        indicator(systemName: "backward.end.fill") // skip_previous
                        Spacer()
                    } else {
                        Spacer()
                        indicator(systemName: "forward.end.fill") // skip_next
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: OTTheme.miniPlayerHeight) // 64dp
        .background(useLegacyBackground
            ? (pureBlack ? Color.black : OTTheme.surfaceContainer)
            : Color.clear)
        .padding(.horizontal, useLegacyBackground ? 0 : 12)
        .simultaneousGesture(dragGesture, including: swipeThumbnail ? .all : .none)
    }

    private func indicator(systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 24))
            .foregroundStyle(OTTheme.accent.opacity(
                min(max(abs(offsetX) / CGFloat(max(autoSwipeThreshold, 1)), 0), 1)))
    } // tint = primary.copy(alpha = |offset|/threshold coerceIn 0..1)

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                if dragStartTime == nil {
                    dragStartTime = Date() // onDragStart
                    totalDragDistance = 0
                    lastTranslation = 0
                }
                var dragAmount = value.translation.width - lastTranslation
                lastTranslation = value.translation.width
                if layoutDirection == .rightToLeft { dragAmount = -dragAmount }
                let allowLeft = dragAmount < 0 && canSkipNext
                let allowRight = dragAmount > 0 && canSkipPrevious
                if allowLeft || allowRight {
                    totalDragDistance += abs(dragAmount)
                    offsetX += dragAmount // snapTo(value + dragAmount)
                }
            }
            .onEnded { _ in
                let dragDuration = dragStartTime.map {
                    Date().timeIntervalSince($0) * 1000
                } ?? 0
                let velocity = dragDuration > 0
                    ? totalDragDistance / CGFloat(dragDuration) : 0
                let currentOffset = offsetX
                let minDistanceThreshold: CGFloat = 50
                let velocityThreshold = CGFloat(swipeSensitivity * -8.25 + 8.5)
                let shouldChangeSong =
                    (abs(currentOffset) > minDistanceThreshold
                        && velocity > velocityThreshold)
                    || abs(currentOffset) > CGFloat(autoSwipeThreshold)
                if shouldChangeSong {
                    if currentOffset > 0 && canSkipPrevious {
                        onSeekPrevious() // seekToPreviousMediaItem()
                        onSongChanged()  // DiscordPresenceManager.restart()
                    } else if currentOffset <= 0 && canSkipNext {
                        onSeekNext()     // seekToNext()
                        onSongChanged()
                    }
                }
                dragStartTime = nil
                // animateTo(0, spring(NoBouncy, StiffnessLow)) — also onDragCancel.
                withAnimation(.spring(response: 0.55, dampingFraction: 1.0)) {
                    offsetX = 0
                }
            }
    }
}

/// basicMarquee approximation: scrolls horizontally when text overflows.
struct OTMPMarqueeText: View {
    var text: String
    var font: Font
    var color: Color
    @State private var textWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    var body: some View {
        GeometryReader { geo in
            Text(text)
                .font(font).foregroundStyle(color)
                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                .background(GeometryReader { textGeo in
                    Color.clear.onAppear { textWidth = textGeo.size.width }
                })
                .offset(x: offset)
                .onAppear { containerWidth = geo.size.width; startIfNeeded() }
                .onChange(of: text) { _, _ in offset = 0; startIfNeeded() }
        }
        .frame(height: 20)
        .clipped()
    }
    private func startIfNeeded() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            guard textWidth > containerWidth, containerWidth > 0 else { return }
            let distance = textWidth - containerWidth + 24
            withAnimation(.linear(duration: Double(distance) / 30)
                .delay(1).repeatForever(autoreverses: false)) {
                offset = -distance
            }
        }
    }
}

/// RowScope.MiniPlayerInfo: title (titleMedium/onSurface) + artists
/// (bodySmall/onSurfaceVariant), AnimatedContent fade, marquee, weight(1f),
/// horizontal padding 8 (4 when fontScale > 1.25).
struct OTMPMiniPlayerInfo: View {
    var mediaMetadata: OTMPMediaMetadata
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var horizontalPadding: CGFloat {
        dynamicTypeSize >= .accessibility1 ? 4 : 8 // fontScale > 1.25 approx
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OTMPMarqueeText(text: mediaMetadata.title,
                            font: .poppins(16, weight: .medium),
                            color: .white) // onSurface
                .id(mediaMetadata.title)
                .transition(.opacity)
            OTMPMarqueeText(
                text: mediaMetadata.artists.map(\.name).joined(separator: ", "),
                font: .poppins(12), color: OTTheme.onSurfaceVariant)
                .id(mediaMetadata.artists.map(\.name).joined())
                .transition(.opacity)
        }
        .padding(.horizontal, horizontalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.25), value: mediaMetadata.title)
        .animation(.easeInOut(duration: 0.25), value: mediaMetadata.artists)
    }
}

/// CircularWavyProgressIndicator ring around the 36dp circular artwork.
struct OTMPWavyProgressRing: View {
    var progress: CGFloat? // nil = indeterminate (loading)
    @State private var rotation: Double = -90
    var body: some View {
        ZStack {
            OTMPWavyCircle(fraction: 1)
                .stroke(OTTheme.outline.opacity(0.18), lineWidth: 3)
            OTMPWavyCircle(fraction: progress ?? 0.75)
                .stroke(OTTheme.accent,
                        style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(progress == nil ? rotation : -90))
        }
        .onAppear {
            if progress == nil {
                withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
                    rotation = 270 // indeterminate spin (starts at -90)
                }
            }
        }
    }
}

struct OTMPWavyCircle: Shape {
    var fraction: CGFloat
    var animatableData: CGFloat { get { fraction } set { fraction = newValue } }
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 - 3
        let steps = max(2, Int(120 * fraction))
        for step in 0...steps {
            let angle = CGFloat(step) / 120 * 2 * .pi
            let wave = 1.6 * sin(angle * 9) // Material3 wavy amplitude approx
            let point = CGPoint(
                x: center.x + (radius + wave) * cos(angle),
                y: center.y + (radius + wave) * sin(angle))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

/// MiniPlayerArtwork: 44dp box, wavy progress, 36dp circle artwork,
/// surfaceVariant bg, 1dp outline alpha 0.2 border, fallback opentune 22dp.
struct OTMPMiniPlayerArtwork: View {
    var mediaMetadata: OTMPMediaMetadata?
    var position: Int64
    var duration: Int64
    var isLoading: Bool
    var body: some View {
        ZStack {
            OTMPWavyProgressRing(progress: isLoading ? nil
                : (duration > 0
                    ? CGFloat(min(max(Float(position) / Float(duration), 0), 1))
                    : 0))
            ZStack {
                Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)
                if let thumbnailUrl = mediaMetadata?.thumbnailUrl,
                   let url = URL(string: thumbnailUrl) {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: { Color.clear }
                } else {
                    Image(systemName: "music.note") // R.drawable.opentune
                        .font(.system(size: 22))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
            }
            .frame(width: 36, height: 36)
            .clipShape(Circle())
            .overlay(Circle().stroke(OTTheme.outline.opacity(0.2), lineWidth: 1))
        }
        .frame(width: 44, height: 44)
    }
}

/// MiniPlayerTransportButton: 36dp (40 primary), circle, 1dp outline border
/// alpha 0.3 enabled / 0.12 disabled, icon 18 (22 primary), tint onSurface
/// alpha 0.38 when disabled, primary container = surface.
struct OTMPMiniPlayerTransportButton: View {
    var systemName: String // drawable noted at call site
    var contentDescription: String? = nil
    var onClick: () -> Void = {}
    var enabled: Bool = true
    var isPrimary: Bool = false
    var body: some View {
        Button(action: onClick) {
            Image(systemName: systemName)
                .font(.system(size: isPrimary ? 22 : 18))
                .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.38))
                .frame(width: isPrimary ? 40 : 36, height: isPrimary ? 40 : 36)
                .background(isPrimary ? OTTheme.surface : Color.clear)
                .clipShape(Circle())
                .overlay(Circle().stroke(
                    OTTheme.outline.opacity(enabled ? 0.3 : 0.12), lineWidth: 1))
        }
        .disabled(!enabled)
        .accessibilityLabel(contentDescription ?? "")
    }
}

/// MiniPlayerTransportControls (@RequiresApi UPSIDE_DOWN_CAKE in Kotlin;
/// no iOS version gate needed): prev / play-pause-replay / next, 8dp gaps.
struct OTMPMiniPlayerTransportControls: View {
    var isPlaying: Bool
    var playbackState: OTMPPlaybackState
    var isLoading: Bool
    var canSkipPrevious: Bool
    var canSkipNext: Bool
    var config: OTMPMiniPlayerConfig
    @AppStorage("enableHapticFeedback") private var enableHaptic = true
    var body: some View {
        HStack(spacing: 8) {
            OTMPMiniPlayerTransportButton(
                systemName: "backward.end.fill", // R.drawable.skip_previous
                onClick: config.onSeekPrevious, enabled: canSkipPrevious)
            ZStack {
                OTMPMiniPlayerTransportButton(
                    systemName: playbackState == .ended ? "arrow.counterclockwise"
                        : isPlaying ? "pause.fill" : "play.fill",
                    // replay / pause / play; Kotlin label logic always
                    // resolves to "Pause" while playing, else R.string.play.
                    contentDescription: (isPlaying && playbackState != .ended)
                        ? "Pause" : "Play",
                    onClick: {
                        if enableHaptic {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } // haptic.click()
                        if playbackState == .ended {
                            config.onReplayFromStart()
                        } else {
                            config.onTogglePlayPause()
                        }
                    },
                    isPrimary: true)
            }
            .frame(width: 40, height: 40)
            OTMPMiniPlayerTransportButton(
                systemName: "forward.end.fill", // R.drawable.skip_next
                onClick: config.onSeekNext, enabled: canSkipNext)
        }
    }
}

/// NewMiniPlayerContent: artwork, info, Together pill, person, heart,
/// Cookie9Sided play/pause. Row padding 8/8, spacers per narrow layout.
struct OTMPNewMiniPlayerContent: View {
    var pureBlack: Bool
    var position: Int64
    var duration: Int64
    var config: OTMPMiniPlayerConfig
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isLoading: Bool { config.playbackState == .buffering }
    // ResponsiveLayoutUtils.isNarrowOrLargeFont(screenWidthDp, fontScale)
    private var isNarrowOrLargeFont: Bool {
        UIScreen.main.bounds.width < 360 || dynamicTypeSize >= .accessibility1
    }

    var body: some View {
        HStack(spacing: 0) {
            OTMPMiniPlayerArtwork(mediaMetadata: config.mediaMetadata,
                                  position: position, duration: duration,
                                  isLoading: isLoading)
            Spacer().frame(width: isNarrowOrLargeFont ? 6 : 12)
            if let mediaMetadata = config.mediaMetadata {
                OTMPMiniPlayerInfo(mediaMetadata: mediaMetadata)
            } else {
                Spacer()
            }
            if config.togetherActive {
                Spacer().frame(width: isNarrowOrLargeFont ? 4 : 8)
                // Surface(RoundedCornerShape(999dp), primaryContainer)
                HStack {
                    Image(systemName: "infinity") // R.drawable.all_inclusive
                        .font(.system(size: 14))
                        .foregroundStyle(Color.white) // onPrimaryContainer
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(OTTheme.primaryContainer)
                .clipShape(RoundedRectangle(cornerRadius: 999))
                .accessibilityLabel("OpenTune Music Together") // music_together
            }
            Spacer().frame(width: isNarrowOrLargeFont ? 2 : 4)
            // ── Ícono de Persona (acceso al perfil del artista) ──
            if !isNarrowOrLargeFont {
                Button {
                    if let artistId = config.mediaMetadata?.artists.first?.id,
                       !artistId.isBlankOTMP {
                        config.onOpenArtist(artistId)
                    }
                } label: {
                    Image(systemName: "person.fill") // R.drawable.person
                        .font(.system(size: 20))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .frame(width: 40, height: 40)
                }
                .accessibilityLabel("Artists") // R.string.artists
            }
            // ── Ícono de Corazón (guardar en favoritos) ──
            Button { config.onToggleLike() } label: {
                Image(systemName: config.isLiked ? "heart.fill" : "heart")
                    // favorite / favorite_border
                    .font(.system(size: 20))
                    .foregroundStyle(config.isLiked
                        ? OTTheme.accent : OTTheme.onSurfaceVariant)
                    // error color when liked (accent #ED5564 family)
                    .scaleEffect(config.isLiked ? 1.25 : 1)
                    .animation(.spring(response: 0.4, dampingFraction: 0.55),
                               value: config.isLiked)
                    // spring(MediumBouncy, StiffnessMedium) heartScale
                    .frame(width: 40, height: 40)
            }
            Spacer().frame(width: 4)
            // ── Botón Play/Pause principal (Cookie6Sided comment; code: 9) ──
            OTMPMiniPlayerPlayPauseButton(
                isPlaying: config.isPlaying, isLoading: isLoading,
                onToggle: config.onTogglePlayPause)
            Spacer().frame(width: 4)
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// MaterialShapes.Cookie9Sided.toShape() approximation: 9-lobed scallop.
struct OTMPCookie9SidedShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let baseRadius = min(rect.width, rect.height) / 2
        let steps = 180
        for step in 0...steps {
            let angle = CGFloat(step) / CGFloat(steps) * 2 * .pi
            let radius = baseRadius * (0.92 + 0.08 * cos(angle * 9))
            let point = CGPoint(x: center.x + radius * cos(angle),
                                y: center.y + radius * sin(angle))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// MiniPlayerPlayPauseButton: 48dp FilledIconButton, Cookie9Sided, primary
/// container / onPrimary content, disabled surfaceVariant/onSurfaceVariant,
/// spinner 20dp stroke 2 while loading, icon 22dp with scale/fade swap
/// (in: fade 150 + scale 0.4 spring LowBouncy; out: fade 100 + scale 1.6).
struct OTMPMiniPlayerPlayPauseButton: View {
    var isPlaying: Bool
    var isLoading: Bool
    var onToggle: () -> Void = {}
    @AppStorage("enableHapticFeedback") private var enableHaptic = true
    var body: some View {
        Button {
            if enableHaptic {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } // haptic.click()
            if !isLoading { onToggle() } // togglePlayPause()
        } label: {
            ZStack {
                OTMPCookie9SidedShape()
                    .fill(isLoading
                        ? Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)
                        : OTTheme.accent) // surfaceVariant / primary
                if isLoading {
                    ProgressView()
                        .tint(.white) // onPrimary
                        .frame(width: 20, height: 20)
                } else {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.white) // onPrimary
                        .id(isPlaying)
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.4).combined(with: .opacity),
                            removal: .scale(scale: 1.6).combined(with: .opacity)))
                }
            }
            .frame(width: 48, height: 48)
            // buttonScale Animatable stays 1f in Kotlin (spring defined,
            // target never changes) — no scale applied.
        }
        .disabled(isLoading)
        .animation(.spring(response: 0.45, dampingFraction: 0.6), value: isPlaying)
    }
}

// MARK: - ui/player/PlaybackError.kt (230 lines)

/// PlaybackError(error, mediaId, retry): errorContainer alpha 0.86 surface,
/// extraLarge shape, tonalElevation 2, padding 16, spacedBy 12.
struct OTMPPlaybackError: View {
    var error: OTMPPlaybackException
    var mediaId: String?
    var retry: () -> Void
    /// opentune://login?url= deep link first, browser fallback second.
    var onOpenLogin: (String) -> Void = { targetUrl in
        let encoded = targetUrl.addingPercentEncoding(
            withAllowedCharacters: .alphanumerics) ?? targetUrl
        if let deepLink = URL(string: "opentune://login?url=\(encoded)"),
           UIApplication.shared.canOpenURL(deepLink) {
            UIApplication.shared.open(deepLink)
        } else if let fallback = URL(string: targetUrl) {
            UIApplication.shared.open(fallback)
        }
    }
    @State private var showCopiedToast = false

    // Material3 dark errorContainer/onErrorContainer (dynamic scheme in
    // Android; fixed dark values here, alpha applied exactly as Kotlin).
    let errorContainer = // not private: memberwise init access
         Color(red: 0x93 / 255, green: 0x00 / 255, blue: 0x0A / 255)
    let onErrorContainer = Color(red: 0xFF / 255, green: 0xDA / 255, blue: 0xD6 / 255)

    private var errorInfo: OTMPPlaybackErrorInfo {
        error.toPlaybackErrorInfo(currentMediaId: mediaId)
    }
    private var title: String {
        switch errorInfo.kind {
        case .loginRefreshRequired:
            return "Refresh YouTube Music login" // playback_login_refresh_required
        case .confirmationRequired:
            return "Playback confirmation required" // playback_confirmation_required
        default:
            return "Unknown error" // error_unknown
        }
    }
    private var reason: String {
        switch errorInfo.kind {
        case .loginRefreshRequired:
            return "Refresh your YouTube Music login, then return to OpenTune."
        case .confirmationRequired:
            return "Confirm playback in YouTube Music, then return to OpenTune."
        case .noInternet: return "No network connection" // error_no_internet
        case .timeout: return "Timeout" // error_timeout
        case .noStream: return "No stream available" // error_no_stream
        case .malformedStream: return "Source error" // error_malformed_stream
        case .decoder: return "Unknown error (code \(error.errorCode))"
        case .http: return "Unknown error (HTTP \(errorInfo.httpCode ?? 0))"
        case .unknown:
            if let causeMessage = error.causes.first?.message,
               !causeMessage.isBlankOTMP { return causeMessage }
            if let message = error.message, !message.isBlankOTMP { return message }
            return "Unknown error"
        }
    }
    private var details: String {
        var lines: [String] = [reason, "Code: \(error.errorCode)"]
        if let httpCode = errorInfo.httpCode { lines.append("HTTP: \(httpCode)") }
        let rootMessage = error.message?.trimmingCharacters(in: .whitespaces) ?? ""
        if !rootMessage.isEmpty && rootMessage != reason {
            lines.append("")
            lines.append("Message: \(rootMessage)")
        }
        var depth = 0
        for cause in error.causes where depth < 6 {
            let name = cause.name.isEmpty ? cause.fullName : cause.name
            let msg = cause.message?.trimmingCharacters(in: .whitespaces) ?? ""
            lines.append("")
            lines.append("Cause: \(name)\(msg.isEmpty ? "" : ": \(msg)")")
            depth += 1
        }
        return lines.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "info.circle") // R.drawable.info
                    .foregroundStyle(onErrorContainer)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title) // titleMedium SemiBold, 1 line ellipsis
                        .font(.poppins(16, weight: .semibold))
                        .foregroundStyle(onErrorContainer)
                        .lineLimit(1).truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Details: large shape, onErrorContainer alpha 0.06, padding 12,
            // bodySmall alpha 0.92, maxLines 12 clip.
            Text(details)
                .font(.poppins(12))
                .foregroundStyle(onErrorContainer.opacity(0.92))
                .lineLimit(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(onErrorContainer.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 16)) // shapes.large
            if let targetUrl = errorInfo.loginRecoveryUrl {
                Button { onOpenLogin(targetUrl) } label: {
                    Text("Open YouTube Music") // open_youtube_music
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(errorContainer)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(onErrorContainer)
                        .clipShape(Capsule()) // ButtonDefaults.shapes()
                }
            }
            HStack(spacing: 12) {
                Spacer() // Arrangement.spacedBy(12, Alignment.End)
                Button { retry() } label: {
                    Text("Retry") // R.string.retry, OutlinedButton
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(onErrorContainer)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .overlay(Capsule().stroke(onErrorContainer.opacity(0.5),
                                                  lineWidth: 1))
                }
                Button {
                    UIPasteboard.general.string = details
                    showCopiedToast = true // Toast "Copied to clipboard"
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.on.doc") // R.drawable.select_all
                        Text("Copy") // R.string.copy
                            .font(.poppins(14, weight: .medium))
                    }
                    .foregroundStyle(onErrorContainer)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(errorContainer)
                    .clipShape(Capsule())
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(errorContainer.opacity(0.86))
        .clipShape(RoundedRectangle(cornerRadius: 28)) // shapes.extraLarge
        .shadow(color: .black.opacity(0.25), radius: 2, y: 1) // tonalElevation 2dp
        .overlay(alignment: .bottom) {
            if showCopiedToast {
                Text("Copied to clipboard") // R.string.copied, LENGTH_SHORT
                    .font(.poppins(13)).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Color.black.opacity(0.85))
                    .clipShape(Capsule())
                    .offset(y: 44)
                    .transition(.opacity)
            }
        }
        .task(id: showCopiedToast) {
            if showCopiedToast {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                withAnimation { showCopiedToast = false }
            }
        }
    }
}

// MARK: - ui/player/PlaybackErrorInfo.kt (98 lines)

enum OTMPPlaybackErrorKind {
    case loginRefreshRequired, confirmationRequired, noInternet, timeout
    case noStream, malformedStream, decoder, http, unknown
}

struct OTMPPlaybackErrorInfo {
    var kind: OTMPPlaybackErrorKind
    var httpCode: Int?
    var loginRecoveryUrl: String?
}

/// One link in the Throwable cause chain. httpCode = HttpDataSource
/// .InvalidResponseCodeException.responseCode; the login fields mirror
/// YTPlayerUtils.InvalidPlaybackLoginContextException.targetUrl,
/// LoginRequiredForPlaybackException.targetUrl and isBotDetectionException.
struct OTMPThrowableCause {
    var name: String = ""       // javaClass.simpleName
    var fullName: String = ""   // javaClass.name fallback
    var message: String? = nil
    var httpCode: Int? = nil
    var invalidPlaybackLoginContextUrl: String? = nil
    var loginRequiredUrl: String? = nil
    var isBotDetection: Bool = false
}

/// PlaybackException stand-in (Media3 error codes kept numerically exact).
struct OTMPPlaybackException {
    var errorCode: Int
    var message: String? = nil
    var causes: [OTMPThrowableCause] = []
    var isBotDetection: Bool = false // YTPlayerUtils.isBotDetectionException(this)

    // Media3 PlaybackException.ERROR_CODE_*
    static let errorCodeIoNetworkConnectionFailed = 2001
    static let errorCodeIoNetworkConnectionTimeout = 2002
    static let errorCodeParsingContainerMalformed = 3001
    static let errorCodeParsingContainerUnsupported = 3003
    static let errorCodeDecodingFailed = 4002
    static let errorCodeDecodingFormatUnsupported = 4004

    /// findCause<T>(): first cause matching the predicate.
    func findCause(_ predicate: (OTMPThrowableCause) -> Bool) -> OTMPThrowableCause? {
        causes.first(where: predicate)
    }
    /// httpStatusCodeOrNull(): walk causes for InvalidResponseCodeException.
    func httpStatusCodeOrNull() -> Int? {
        findCause { $0.httpCode != nil }?.httpCode
    }
    func invalidPlaybackLoginContextUrl() -> String? {
        findCause { $0.invalidPlaybackLoginContextUrl != nil }?
            .invalidPlaybackLoginContextUrl
    }
    func loginRecoveryUrl(currentMediaId: String? = nil) -> String? {
        if let url = findCause({ $0.loginRequiredUrl != nil })?.loginRequiredUrl {
            return url
        }
        if isBotDetection || causes.contains(where: \.isBotDetection) {
            let mediaId = currentMediaId?.trimmingCharacters(in: .whitespaces) ?? ""
            return mediaId.isEmpty
                ? "https://music.youtube.com"
                : "https://music.youtube.com/watch?v=\(mediaId)"
        }
        return nil
    }

    /// toPlaybackErrorInfo(currentMediaId): classification order is exact.
    func toPlaybackErrorInfo(currentMediaId: String? = nil) -> OTMPPlaybackErrorInfo {
        let httpCode = httpStatusCodeOrNull()
        let invalidUrl = invalidPlaybackLoginContextUrl()
        let recoveryUrl = invalidUrl ?? loginRecoveryUrl(currentMediaId: currentMediaId)
        let kind: OTMPPlaybackErrorKind
        if invalidUrl != nil {
            kind = .loginRefreshRequired
        } else if recoveryUrl != nil {
            kind = .confirmationRequired
        } else if errorCode == Self.errorCodeIoNetworkConnectionFailed {
            kind = .noInternet
        } else if errorCode == Self.errorCodeIoNetworkConnectionTimeout {
            kind = .timeout
        } else if let httpCode, [403, 404, 410, 416].contains(httpCode) {
            kind = .noStream
        } else if errorCode == Self.errorCodeParsingContainerMalformed {
            kind = .malformedStream
        } else if [Self.errorCodeParsingContainerUnsupported,
                   Self.errorCodeDecodingFailed,
                   Self.errorCodeDecodingFormatUnsupported].contains(errorCode) {
            kind = .decoder
        } else if httpCode != nil {
            kind = .http
        } else {
            kind = .unknown
        }
        return OTMPPlaybackErrorInfo(kind: kind, httpCode: httpCode,
                                     loginRecoveryUrl: recoveryUrl)
    }

    /// Bridge from AVFoundation/URLSession errors to Media3 codes so the
    /// parent can classify real iOS playback failures with the same rules.
    static func from(_ error: Error, httpCode: Int? = nil) -> OTMPPlaybackException {
        let nsError = error as NSError
        let code: Int
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut: code = errorCodeIoNetworkConnectionTimeout
            case .notConnectedToInternet, .networkConnectionLost,
                 .cannotConnectToHost, .dnsLookupFailed:
                code = errorCodeIoNetworkConnectionFailed
            default: code = 2000 // ERROR_CODE_IO_UNSPECIFIED
            }
        } else if nsError.domain == AVFoundationErrorDomain {
            switch AVError.Code(rawValue: nsError.code) {
            case .decodeFailed, .mediaServicesWereReset:
                code = errorCodeDecodingFailed
            case .fileFormatNotRecognized, .incompatibleAsset:
                code = errorCodeParsingContainerUnsupported
            default: code = 1000 // ERROR_CODE_UNSPECIFIED
            }
        } else {
            code = 1000
        }
        var causes = [OTMPThrowableCause(
            name: String(describing: type(of: error)),
            fullName: nsError.domain,
            message: nsError.localizedDescription,
            httpCode: httpCode)]
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
            causes.append(OTMPThrowableCause(
                name: underlying.domain, fullName: underlying.domain,
                message: underlying.localizedDescription))
        }
        return OTMPPlaybackException(errorCode: code,
                                     message: nsError.localizedDescription,
                                     causes: causes)
    }
}

// MARK: - ui/player/Thumbnail.kt (894 lines)

/// CanvasArtworkPlaybackCache: access-ordered LRU (defaultMaxSize 256),
/// persisted to canvas_artwork_cache.json with a 2s debounce. Android
/// filesDir -> Application Support; kotlinx.serialization -> Codable JSON.
final class OTMPCanvasArtworkPlaybackCache {
    static let shared = OTMPCanvasArtworkPlaybackCache()
    private let defaultMaxSize = 256
    private let persistFileName = "canvas_artwork_cache.json"
    private let persistDebounceMs: UInt64 = 2_000
    private var map: [String: OTCanvasArtworkModel] = [:]
    private var order: [String] = [] // LinkedHashMap accessOrder=true
    private var maxSize = 256
    private var cacheFile: URL?
    private var persistTask: Task<Void, Never>?
    private let lock = NSLock()

    private init() {}

    /// init(context): resolve file + loadFromDisk().
    func initialize() {
        lock.lock(); defer { lock.unlock() }
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask)[0]
        cacheFile = base.appendingPathComponent(persistFileName)
        loadFromDiskLocked()
    }

    func get(_ mediaId: String) -> OTCanvasArtworkModel? {
        lock.lock(); defer { lock.unlock() }
        if maxSize <= 0 { return nil }
        guard let value = map[mediaId] else { return nil }
        order.removeAll { $0 == mediaId }; order.append(mediaId) // access order
        return value
    }

    func put(_ mediaId: String, _ artwork: OTCanvasArtworkModel) {
        lock.lock(); defer { lock.unlock() }
        let limit = maxSize
        if limit <= 0 || mediaId.isBlankOTMP { return }
        map[mediaId] = artwork
        order.removeAll { $0 == mediaId }; order.append(mediaId)
        while map.count > limit, let eldest = order.first {
            order.removeFirst(); map.removeValue(forKey: eldest)
        }
        schedulePersistLocked()
    }

    func size() -> Int { lock.lock(); defer { lock.unlock() }; return map.count }

    func clear() {
        lock.lock(); defer { lock.unlock() }
        map.removeAll(); order.removeAll()
        schedulePersistLocked()
    }

    func setMaxSize(_ value: Int) {
        lock.lock(); defer { lock.unlock() }
        maxSize = max(value, 0)
        if maxSize == 0 {
            map.removeAll(); order.removeAll()
            schedulePersistLocked()
            return
        }
        var evicted = false
        while map.count > maxSize, let eldest = order.first {
            order.removeFirst(); map.removeValue(forKey: eldest)
            evicted = true
        }
        if evicted { schedulePersistLocked() }
    }

    private func loadFromDiskLocked() {
        guard let cacheFile, FileManager.default.fileExists(atPath: cacheFile.path),
              let raw = try? String(contentsOf: cacheFile, encoding: .utf8),
              !raw.isBlankOTMP else { return }
        do {
            let restored = try JSONDecoder().decode(
                [String: OTCanvasArtworkModel].self, from: Data(raw.utf8))
            map = restored
            order = Array(restored.keys)
            while maxSize > 0 && map.count > maxSize, let eldest = order.first {
                order.removeFirst(); map.removeValue(forKey: eldest)
            }
            // Timber.d("Canvas cache restored: \(map.count) entries from disk")
        } catch {
            // Timber.e(error, "Failed to restore canvas cache from disk")
            try? FileManager.default.removeItem(at: cacheFile)
        }
    }

    private func schedulePersistLocked() {
        persistTask?.cancel()
        let debounce = persistDebounceMs
        persistTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: debounce * 1_000_000)
            guard !Task.isCancelled else { return }
            self?.writeToDisk()
        }
    }

    private func writeToDisk() {
        lock.lock()
        let snapshot = map
        let file = cacheFile
        lock.unlock()
        guard let file,
              let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: file, options: .atomic)
    }
}

/// ThumbnailPage(slotKey, windowIndex, mediaItem) — MediaItem reduced to
/// the fields Thumbnail reads (mediaId + metadata + artworkUri fallback).
struct OTMPThumbnailPage: Identifiable, Equatable {
    var slotKey: String // "previous" / "current" / "next"
    var windowIndex: Int
    var mediaId: String
    var metadata: OTMPMediaMetadata?
    var artworkUri: String? = nil // mediaMetadata.artworkUri
    var fallbackTitle: String? = nil // mediaMetadata.title
    var fallbackArtist: String? = nil // mediaMetadata.artist ?: subtitle
    var fallbackAlbum: String? = nil // mediaMetadata.albumTitle
    var id: String { "\(slotKey):\(windowIndex):\(mediaId.isEmpty ? "unknown" : mediaId)" }
}

/// Injected player-connection surface for Thumbnail.
struct OTMPThumbnailConfig {
    var mediaMetadata: OTMPMediaMetadata? = nil
    var isPlaying: Bool = false
    var error: OTMPPlaybackException? = nil
    var queueTitle: String? = nil
    var currentMediaId: String? = nil
    var previousPage: OTMPThumbnailPage? = nil
    var currentPage: OTMPThumbnailPage? = nil
    var nextPage: OTMPThumbnailPage? = nil
    var canSkipPrevious: Bool = false
    var canSkipNext: Bool = false
    var currentPositionMs: () -> Int64 = { 0 }
    var durationMs: () -> Int64 = { 0 }
    var onSeekTo: (Int64) -> Void = { _ in }
    var onSeekNext: () -> Void = {}
    var onSeekPrevious: () -> Void = {}
    var onRetry: () -> Void = {} // player.prepare(); player.play()
    /// DiscordPresenceManager.restart() if running (Android-only, injected).
    var onSongChanged: () -> Void = {}
    var fetchCanvas: (_ title: String, _ artist: String,
                      _ album: String?) async -> OTCanvasArtworkModel? = {
        await OTMPCanvasArtworkResolver.fetchCanvasArtworkForPlayback(
            songTitleRaw: $0, artistNameRaw: $1, albumName: $2, source: .auto)
    }
}

/// Thumbnail(sliderPositionProvider, modifier, isPlayerExpanded=true).
/// LazyHorizontalGrid(1 row, snap fling) -> paging ScrollView; swipe to a
/// neighbouring page seeks next/previous exactly like the LaunchedEffect on
/// firstVisibleItemIndex/ScrollOffset==0.
struct OTMPThumbnail: View {
    var sliderPositionProvider: () -> Int64? = { nil }
    var isPlayerExpanded: Bool = true
    var config: OTMPThumbnailConfig = OTMPThumbnailConfig()

    @AppStorage("swipeThumbnail") private var swipeThumbnail = true
    @AppStorage("hidePlayerThumbnail") private var hidePlayerThumbnail = false
    @AppStorage("OpenTuneCanvas") private var openTuneCanvasEnabled = true
    @AppStorage("playerDesignStyle") private var playerDesignStyle = "V4"
    @AppStorage("maxCanvasCacheSize") private var maxCanvasCacheSize = 256
    @AppStorage("thumbnailCornerRadius") private var rawCornerRadius = 26.0
    @AppStorage("cropThumbnailToSquare") private var cropThumbnailToSquare = false
    @AppStorage("playerBackgroundStyle") private var playerBackgroundRaw = "DEFAULT"

    @State private var selectedPageId: String? = nil
    @State private var suppressSwipeSeek = false
    @State private var showSeekEffect = false
    @State private var seekDirection = ""

    private var thumbnailCornerRadius: Double {
        rawCornerRadius < 20 ? 26 : rawCornerRadius
    }
    private var playerBackground: OTMPPlayerBackgroundStyle {
        OTMPPlayerBackgroundStyle(rawValue: playerBackgroundRaw) ?? .default
    }
    private var textBackgroundColor: Color { playerBackground.textColor }
    private var pages: [OTMPThumbnailPage] {
        [config.previousPage, config.currentPage, config.nextPage]
            .compactMap { $0 }
    }
    private var currentMediaIndex: Int {
        pages.firstIndex(where: { $0.slotKey == "current" }) ?? -1
    }
    let horizontalLazyGridItemWidthFactor: CGFloat = 1 // not private: memberwise init access

    var body: some View {
        ZStack {
            // Error view: AnimatedVisibility fade, padding 32, centered.
            if let error = config.error {
                OTMPPlaybackError(error: error,
                                  mediaId: config.currentPage?.mediaId,
                                  retry: config.onRetry)
                    .padding(32)
                    .transition(.opacity)
            } else {
                mainView.transition(.opacity)
            }
            // Seek effect overlay: white bold 16sp on black alpha 0.7,
            // RoundedCornerShape(8dp), padding 8, auto-hide after 1000ms.
            if showSeekEffect {
                Text(seekDirection)
                    .font(.poppins(16, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(8)
                    .background(Color.black.opacity(0.7))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: config.error == nil)
        .animation(.easeInOut(duration: 0.25), value: showSeekEffect)
        .onChange(of: maxCanvasCacheSize) { _, value in
            OTMPCanvasArtworkPlaybackCache.shared.setMaxSize(value)
        }
        .onAppear {
            OTMPCanvasArtworkPlaybackCache.shared.setMaxSize(maxCanvasCacheSize)
            selectedPageId = config.currentPage?.id
        }
        .onChange(of: config.currentPage?.id) { _, _ in
            // Song changed: animateScrollToItem(currentMediaIndex).
            suppressSwipeSeek = true
            withAnimation { selectedPageId = config.currentPage?.id }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                suppressSwipeSeek = false
            }
        }
        .task(id: showSeekEffect) {
            if showSeekEffect {
                try? await Task.sleep(nanoseconds: 1_000_000_000) // delay(1000)
                showSeekEffect = false
            }
        }
    }

    private var mainView: some View {
        VStack(spacing: 0) {
            // Now Playing header: padding horizontal 32, vertical 16.
            VStack(spacing: 0) {
                Text("Now Playing") // R.string.now_playing, titleMedium
                    .font(.poppins(16, weight: .medium))
                    .foregroundStyle(textBackgroundColor)
                // queueTitle ?: album.title, alpha 0.8, marquee, spacer 4.
                if let playingFrom = config.queueTitle
                    ?? config.mediaMetadata?.albumTitle,
                   !playingFrom.isBlankOTMP {
                    Spacer().frame(height: 4)
                    OTMPMarqueeText(text: playingFrom,
                                    font: .poppins(16, weight: .medium),
                                    color: textBackgroundColor.opacity(0.8))
                        .frame(maxWidth: 320)
                }
            }
            .padding(.horizontal, 32).padding(.vertical, 16)

            // BoxWithConstraints + LazyHorizontalGrid(rows=Fixed(1), snap).
            GeometryReader { geo in
                let itemWidth = geo.size.width * horizontalLazyGridItemWidthFactor
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(pages) { page in
                            OTMPThumbnailPageView(
                                page: page,
                                containerWidth: geo.size.width,
                                containerHeight: geo.size.height,
                                isCurrent: page.mediaId == config.currentPage?.mediaId,
                                isPlaying: config.isPlaying,
                                hidePlayerThumbnail: hidePlayerThumbnail,
                                openTuneCanvasEnabled: openTuneCanvasEnabled,
                                playerDesignStyle: playerDesignStyle,
                                cropThumbnailToSquare: cropThumbnailToSquare,
                                cornerRadius: thumbnailCornerRadius,
                                textBackgroundColor: textBackgroundColor,
                                config: config,
                                onSeekEffect: { text in
                                    seekDirection = text
                                    showSeekEffect = true
                                })
                            .frame(width: itemWidth)
                            .id(page.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging) // rememberSnapFlingBehavior
                .scrollPosition(id: $selectedPageId)
                .scrollDisabled(!(swipeThumbnail && isPlayerExpanded))
                .onChange(of: selectedPageId) { _, newId in
                    handleSwipeSettled(to: newId)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// LaunchedEffect(itemScrollOffset): when scroll settles (offset 0) on a
    /// page past current -> seekToNext; before current ->
    /// seekToPreviousMediaItem; Discord restart after either.
    private func handleSwipeSettled(to newId: String?) {
        guard !suppressSwipeSeek, swipeThumbnail, currentMediaIndex >= 0,
              let newId,
              let settledIndex = pages.firstIndex(where: { $0.id == newId })
        else { return }
        if settledIndex > currentMediaIndex && config.canSkipNext {
            config.onSeekNext()
            config.onSongChanged()
        } else if settledIndex < currentMediaIndex && config.canSkipPrevious {
            config.onSeekPrevious()
            config.onSongChanged()
        }
    }
}

/// One carousel page: square artwork (PlayerHorizontalPadding 32), double-tap
/// seek ±5s×multiplier, canvas fetch/cache, V7/V8 blurred backdrop.
struct OTMPThumbnailPageView: View {
    var page: OTMPThumbnailPage
    var containerWidth: CGFloat
    var containerHeight: CGFloat
    var isCurrent: Bool
    var isPlaying: Bool
    var hidePlayerThumbnail: Bool
    var openTuneCanvasEnabled: Bool
    var playerDesignStyle: String
    var cropThumbnailToSquare: Bool
    var cornerRadius: Double
    var textBackgroundColor: Color
    var config: OTMPThumbnailConfig
    var onSeekEffect: (String) -> Void = { _ in }

    @Environment(\.layoutDirection) private var layoutDirection
    @AppStorage("seekExtraSeconds") private var incrementalSeekSkipEnabled = false
    @State private var skipMultiplier = 1
    @State private var lastTapTime: Date? = nil
    @State private var canvasArtwork: OTCanvasArtworkModel? = nil
    @State private var canvasFetchedAtMs: Int64 = 0
    @State private var canvasFetchInFlight = false

    private var shouldAnimateCanvas: Bool {
        openTuneCanvasEnabled
            && (playerDesignStyle == "V7" || playerDesignStyle == "V8"
                || playerDesignStyle != "V6") // literal Kotlin condition
            && !page.mediaId.isEmpty
            && isCurrent
    }
    private var artworkModel: String? {
        if let thumbnail = page.metadata?.thumbnailUrl {
            return OTYouTubeUtilsFull.highRes(thumbnail) // .highRes()
        }
        return page.artworkUri
    }
    private var squareSize: CGFloat {
        min(containerWidth - OTTheme.playerHorizontalPadding * 2, containerHeight)
    }

    var body: some View {
        ZStack {
            artworkBox
                .frame(width: squareSize, height: squareSize)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, OTTheme.playerHorizontalPadding)
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture(count: 2).onEnded { value in
            handleDoubleTap(x: value.location.x, width: containerWidth)
        })
        .task(id: "\(shouldAnimateCanvas)|\(page.mediaId)") {
            await fetchCanvasIfNeeded()
        }
    }

    @ViewBuilder private var artworkBox: some View {
        if hidePlayerThumbnail {
            ZStack {
                Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)
                Image(systemName: "music.note") // R.drawable.opentune, 120dp
                    .font(.system(size: 120))
                    .foregroundStyle(textBackgroundColor.opacity(0.7))
                    .accessibilityLabel("Hide Player Thumbnail")
            }
        } else {
            ZStack {
                // FONDO BLUR (V7/V8): BlurEffect(60,60), alpha 0.7.
                if playerDesignStyle == "V7" || playerDesignStyle == "V8" {
                    AsyncImage(url: artworkModel.flatMap(URL.init(string:))) {
                        image in image.resizable().scaledToFill()
                    } placeholder: { OTTheme.surfaceContainer }
                    .blur(radius: 30) // 60px render effect ≈ 30pt
                    .opacity(0.7)
                    .clipped()
                }
                // PORTADA PRINCIPAL. Kotlin computes adaptiveScale from the
                // intrinsic ratio (>1.35 FillHeight, <0.75 FillWidth, else
                // Crop) but then always passes ContentScale.Crop; also
                // shouldCropArtwork is computed and unused. Literal: Crop.
                AsyncImage(url: artworkModel.flatMap(URL.init(string:))) {
                    image in image.resizable().scaledToFill()
                } placeholder: { OTTheme.surfaceContainer }
                .clipped()
                // Canvas video over artwork (RESIZE_MODE_ZOOM).
                let primaryCanvasUrl = canvasArtwork?.animated
                let fallbackCanvasUrl = canvasArtwork?.videoUrl
                if shouldAnimateCanvas,
                   (!(primaryCanvasUrl ?? "").isBlankOTMP
                    || !(fallbackCanvasUrl ?? "").isBlankOTMP) {
                    OTMPCanvasArtworkPlayer(
                        primaryUrl: primaryCanvasUrl,
                        fallbackUrl: fallbackCanvasUrl,
                        isPlaying: isPlaying,
                        resizeMode: .zoom)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                }
            }
        }
    }

    /// detectTapGestures(onDoubleTap): left half = -5s×mult, right = +5s×mult
    /// (mirrored in RTL); incremental multiplier when taps < 1000ms apart
    /// and seekExtraSeconds is on; label from seek_*_dynamic strings.
    private func handleDoubleTap(x: CGFloat, width: CGFloat) {
        let currentPosition = config.currentPositionMs()
        let duration = config.durationMs()
        let now = Date()
        if incrementalSeekSkipEnabled, let lastTapTime,
           now.timeIntervalSince(lastTapTime) < 1.0 {
            skipMultiplier += 1
        } else {
            skipMultiplier = 1
        }
        lastTapTime = now
        let skipAmount = Int64(5000 * skipMultiplier)
        let isLeftHalf = (layoutDirection == .leftToRight && x < width / 2)
            || (layoutDirection == .rightToLeft && x > width / 2)
        if isLeftHalf {
            config.onSeekTo(max(currentPosition - skipAmount, 0))
            onSeekEffect("-\(skipAmount / 1000) seconds backwards")
        } else {
            config.onSeekTo(min(currentPosition + skipAmount, duration))
            onSeekEffect("+\(skipAmount / 1000) seconds forwards")
        }
        config.onSongChanged() // DiscordPresenceManager.restart()
    }

    private func fetchCanvasIfNeeded() async {
        guard shouldAnimateCanvas else {
            canvasArtwork = nil
            canvasFetchedAtMs = 0
            canvasFetchInFlight = false
            return
        }
        if let cached = OTMPCanvasArtworkPlaybackCache.shared.get(page.mediaId) {
            canvasArtwork = cached
            canvasFetchedAtMs = Int64(Date().timeIntervalSince1970 * 1000)
            canvasFetchInFlight = false
            return
        }
        let rawTitle = page.metadata?.title
        guard let songTitleRaw = (rawTitle?.isBlankOTMP == false ? rawTitle : nil) ?? page.fallbackTitle
        else { return }
        let rawArtist = page.metadata?.artists.first?.name
        let artistNameRaw = (rawArtist?.isBlankOTMP == false ? rawArtist : nil) ?? page.fallbackArtist ?? ""
        // ✅ CORREGIDO: álbum desde metadata, luego mediaMetadata.albumTitle.
        let albumName = page.metadata?.albumTitle ?? page.fallbackAlbum
        // storefront computed in Kotlin (Locale country, lowercase, else
        // "us") but never passed on — kept for parity:
        _ = Locale.current.region?.identifier.lowercased() ?? "us"
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        if canvasFetchInFlight { return }
        canvasFetchInFlight = true
        let fetched = await config.fetchCanvas(songTitleRaw, artistNameRaw, albumName)
        canvasArtwork = fetched
        canvasFetchedAtMs = now
        if let fetched {
            OTMPCanvasArtworkPlaybackCache.shared.put(page.mediaId, fetched)
        }
        canvasFetchInFlight = false
    }
}

/*
 * Copyright (C) OuterTune Project
 * Custom SnapLayoutInfoProvider idea belongs to OuterTune
 */

/// SnapLayoutInfoProvider(lazyGridState, positionInLayout, velocityThreshold)
/// ported as pure math; the live snapping is ScrollView paging (above).
/// calculateApproachOffset always 0; snap offset picks the bound nearest
/// zero below the velocity threshold, else by velocity sign.
struct OTMPThumbnailSnapLayout {
    var velocityThreshold: Float = 1000 // Thumbnail passes 500f
    /// positionInLayout default: layoutSize/2 - itemSize/2 (Thumbnail uses
    /// layoutSize * 1f / 2 - itemSize / 2 — identical).
    var positionInLayout: (_ layoutSize: Float, _ itemSize: Float) -> Float = {
        $0 / 2 - $1 / 2
    }

    func calculateApproachOffset(velocity: Float, decayOffset: Float) -> Float { 0 }

    func calculateSnapOffset(velocity: Float,
                             bounds: ClosedRange<Float>) -> Float {
        if abs(velocity) < velocityThreshold {
            return abs(bounds.lowerBound) < abs(bounds.upperBound)
                ? bounds.lowerBound : bounds.upperBound
        }
        if velocity < 0 { return bounds.lowerBound }
        if velocity > 0 { return bounds.upperBound }
        return 0
    }

    /// calculateSnappingOffsetBounds over visible item offsets.
    func calculateSnappingOffsetBounds(itemOffsets: [Float]) -> ClosedRange<Float> {
        var lowerBoundOffset = -Float.infinity
        var upperBoundOffset = Float.infinity
        for offset in itemOffsets {
            if offset <= 0 && offset > lowerBoundOffset { lowerBoundOffset = offset }
            if offset >= 0 && offset < upperBoundOffset { upperBoundOffset = offset }
        }
        return lowerBoundOffset...upperBoundOffset
    }

    /// calculateDistanceToDesiredSnapPosition: itemOffset.x - desired,
    /// container = singleAxisViewportSize - before/after content padding.
    func distanceToDesiredSnapPosition(
        viewportWidth: Int, beforeContentPadding: Int = 0,
        afterContentPadding: Int = 0, itemWidth: Int, itemOffsetX: Int
    ) -> Float {
        let containerSize = viewportWidth - beforeContentPadding - afterContentPadding
        let desired = positionInLayout(Float(containerSize), Float(itemWidth))
        return Float(itemOffsetX) - desired
    }
}
