// MenuTheme.swift — Batch 6C line-by-line port (OpenTune Android -> iOS SwiftUI)
// Source: ui/menu/ (15 files, 8,898 lines), ui/theme/ (5 files, 1,504 lines),
//         ui/utils/ (12 files, 1,370 lines). Total: 32 Kotlin files, 11,772 lines.
// Menus keep exact Kotlin item order/titles/visibility conditions; actions are
// injected closures named after the Kotlin action (DB/queue/YouTube calls in
// comments). Theme keeps every exact hex override per design style; typography
// exact sizes/weights. Android-only bits captioned inline, nothing silently
// skipped. Not compile-verified (no Xcode on this VM).
//
// ui/menu/AddToPlaylistDialog.kt (498)        ui/menu/PlaylistMenu.kt (669)
// ui/menu/AddToPlaylistDialogOnline.kt (359)  ui/menu/SelectionSongsMenu.kt (824)
// ui/menu/AlbumMenu.kt (585)                  ui/menu/SongMenu.kt (960)
// ui/menu/ArtistMenu.kt (209)                 ui/menu/YouTubeAlbumMenu.kt (539)
// ui/menu/ImportPlaylistDialog.kt (291)       ui/menu/YouTubeArtistMenu.kt (193)
// ui/menu/LoadingScreen.kt (110)              ui/menu/YouTubePlaylistMenu.kt (803)
// ui/menu/LyricsMenu.kt (891)                 ui/menu/YouTubeSongMenu.kt (578)
// ui/menu/PlayerMenu.kt (1389)
// ui/theme/Theme.kt (863)  ui/theme/Type.kt (140)
// ui/theme/PlayerBackgroundColorUtils.kt (100)
// ui/theme/PlayerColorExtractor.kt (276)  ui/theme/PlayerSliderColors.kt (125)
// ui/utils/AppBar.kt (135)  ui/utils/FadingEdge.kt (149)
// ui/utils/ItemWrapper.kt (23)  ui/utils/KeyUtils.kt (57)
// ui/utils/LazyGridSnapLayoutInfoProvider.kt (74)
// ui/utils/NavControllerUtils.kt (22)  ui/utils/ResponsiveLayoutUtils.kt (42)
// ui/utils/ScrollUtils.kt (82)  ui/utils/ShowMediaInfo.kt (377)
// ui/utils/StackBlurTransformation.kt (271)  ui/utils/StringUtils.kt (64)
// ui/utils/YouTubeUtils.kt (74)

import SwiftUI
import Foundation
import UIKit

// MARK: - Shared menu primitives (ui/component/BottomSheetMenu.kt equivalents)

/// One menu row: exact Kotlin title/order/icon; androidIcon = R.drawable name.
struct OTMenuThemeItem: Identifiable {
    let id: String
    var title: String
    var subtitle: String? = nil
    var systemImage: String
    var androidIcon: String = ""
    var isDestructive: Bool = false
    var isEnabled: Bool = true
    var showsCheckmark: Bool = false
    var action: () -> Void = {}
}

/// BottomSheetMenuItem row: 24pt icon, title, optional subtitle, checkmark.
struct OTMenuThemeRow: View {
    let item: OTMenuThemeItem

    var body: some View {
        Button {
            item.action()
        } label: {
            HStack(spacing: 16) {
                Image(systemName: item.systemImage)
                    .font(.system(size: 20))
                    .frame(width: 24, height: 24)
                    .foregroundStyle(item.isDestructive ? Color.red : Color.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.poppins(15))
                        .foregroundStyle(item.isDestructive ? Color.red : Color.primary)
                        .lineLimit(1)
                    if let subtitle = item.subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.poppins(13))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                if item.showsCheckmark {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .semibold))
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
            .opacity(item.isEnabled ? 1 : 0.38)
        }
        .buttonStyle(.plain)
        .disabled(!item.isEnabled)
    }
}

/// Menu header: thumbnail (48pt, round for artists) + title + subtitle.
struct OTMenuThemeHeader: View {
    var title: String
    var subtitle: String? = nil
    var thumbnailURL: URL? = nil
    var isRoundThumbnail: Bool = false

    var body: some View {
        HStack(spacing: 16) {
            AsyncImage(url: thumbnailURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color.secondary.opacity(0.2)
            }
            .frame(width: 48, height: 48)
            .clipShape(isRoundThumbnail
                ? AnyShape(Circle())
                : AnyShape(RoundedRectangle(cornerRadius: 6)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.poppins(16, weight: .semibold))
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.poppins(13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - ui/theme/Theme.kt (863 lines)
// Port notes: Compose MaterialExpressiveTheme/CompositionLocal -> SwiftUI
// EnvironmentValues; Material You dynamicDark/LightColorScheme (Android 12+,
// wallpaper-derived) has no iOS equivalent, so it is an injectable optional
// scheme (systemDynamicScheme) and otherwise falls back to the app scheme,
// exactly the branch Kotlin takes below API 31. The com.kyant.m3color
// HCT SchemeTonalSpot/Neutral/Monochrome generators are reimplemented from
// the Material Color Utilities tone/chroma spec over CIE LCh (HCT hue/chroma
// approximated by LCh hue/chroma; tone = L*), so generated roles match the
// spec but may differ from HCT by a few RGB units in saturated seeds.
// Existing OTTheme (App/Theme.swift) and OTUiDesignStyle are reused, not
// redefined. All new types are OT-prefixed and checked against
// /tmp/existing_types.txt.

/// Kotlin: `enum` implied by darkTheme:Boolean + pureBlack; explicit mode.
enum OTThemeModeFull: String, CaseIterable, Codable {
    case system, light, dark
}

/// Kotlin: `val DefaultThemeColor = Color(0xFFED5564)`.
enum OTFullThemeDefaults {
    static let defaultThemeColor = Color(red: 0xED / 255, green: 0x55 / 255, blue: 0x64 / 255)
}

/// Kotlin: `data class ThemeSeedPalette(primary, secondary, tertiary, neutral)`.
struct OTThemeSeedPaletteFull: Equatable {
    var primary: Color
    var secondary: Color
    var tertiary: Color
    var neutral: Color
}

/// Kotlin: `data class FrostedGlassTokens(...)` — BorderStroke(1.dp,
/// verticalGradient(White 0.22 -> White 0.05)) becomes borderGradient.
struct OTFrostedGlassTokensFull: Equatable {
    var isEnabled: Bool
    /// Kotlin: Build.VERSION.SDK_INT >= O (26) && !disableBlur. On iOS blur
    /// (Material) is always available, so sdkInt is kept only for parity.
    var isBlurSupported: Bool
    var surfaceAlpha: Double = 0.82
    var borderStrokeWidthDp: Double = 1.0
    var borderTopAlpha: Double = 0.22
    var borderBottomAlpha: Double = 0.05
    var fallbackSurfaceColor: Color = Color(red: 0x12 / 255, green: 0x12 / 255, blue: 0x12 / 255)
    var borderGradient: LinearGradient {
        LinearGradient(colors: [.white.opacity(borderTopAlpha), .white.opacity(borderBottomAlpha)],
                       startPoint: .top, endPoint: .bottom)
    }
    /// Kotlin: LocalFrostedGlass default (disabled, alpha 0.82, #121212).
    static let `default` = OTFrostedGlassTokensFull(isEnabled: false, isBlurSupported: false,
                                                     surfaceAlpha: 0.82,
                                                     fallbackSurfaceColor: Color(red: 0x12 / 255, green: 0x12 / 255, blue: 0x12 / 255))
}

/// Kotlin: resolveFrostedGlassTokens(isEnabled, sdkInt, disableBlur, fallback).
func otResolveFrostedGlassTokensFull(isEnabled: Bool, sdkInt: Int = 26, disableBlur: Bool = false,
                                     fallbackColor: Color = Color(red: 0x12 / 255, green: 0x12 / 255, blue: 0x12 / 255)) -> OTFrostedGlassTokensFull {
    // Build.VERSION_CODES.O == 26.
    let blurSupported = isEnabled && sdkInt >= 26 && !disableBlur
    return OTFrostedGlassTokensFull(isEnabled: isEnabled, isBlurSupported: blurSupported,
                                    surfaceAlpha: 0.82, fallbackSurfaceColor: fallbackColor)
}

/// Kotlin overload taking fallbackColor: Long (ARGB).
func otResolveFrostedGlassTokensFull(isEnabled: Bool, sdkInt: Int, disableBlur: Bool,
                                     fallbackColorArgb: Int64) -> OTFrostedGlassTokensFull {
    otResolveFrostedGlassTokensFull(isEnabled: isEnabled, sdkInt: sdkInt, disableBlur: disableBlur,
                                    fallbackColor: OTFullColorMath.color(argb: UInt32(truncatingIfNeeded: fallbackColorArgb)))
}

// MARK: Color math helpers (Compose Color / android.graphics.Color equivalents)

enum OTFullColorMath {
    static func color(argb: UInt32) -> Color {
        Color(red: Double((argb >> 16) & 0xFF) / 255, green: Double((argb >> 8) & 0xFF) / 255,
              blue: Double(argb & 0xFF) / 255, opacity: Double((argb >> 24) & 0xFF) / 255)
    }
    /// Kotlin Color(0xAARRGGBB) literal.
    static func hex(_ argb: UInt32) -> Color { color(argb: argb) }
    static func components(_ c: Color) -> (r: Double, g: Double, b: Double, a: Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b), Double(a))
    }
    /// Kotlin Color.toArgb().
    static func argb(_ c: Color) -> UInt32 {
        let v = components(c)
        func byte(_ x: Double) -> UInt32 { UInt32((min(max(x, 0), 1) * 255).rounded()) }
        return (byte(v.a) << 24) | (byte(v.r) << 16) | (byte(v.g) << 8) | byte(v.b)
    }
    /// android.graphics.Color.colorToHSV: h 0..<360, s/v 0...1.
    static func hsv(_ c: Color) -> (h: Double, s: Double, v: Double) {
        let v = components(c)
        let mx = max(v.r, v.g, v.b), mn = min(v.r, v.g, v.b), d = mx - mn
        var h = 0.0
        if d > 0 {
            if mx == v.r { h = 60 * ((v.g - v.b) / d).truncatingRemainder(dividingBy: 6) }
            else if mx == v.g { h = 60 * ((v.b - v.r) / d + 2) }
            else { h = 60 * ((v.r - v.g) / d + 4) }
            if h < 0 { h += 360 }
        }
        return (h, mx == 0 ? 0 : d / mx, mx)
    }
    /// android.graphics.Color.HSVToColor (alpha FF unless given).
    static func color(h: Double, s: Double, v: Double, a: Double = 1) -> Color {
        let hh = ((h.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        let c = v * s, x = c * (1 - abs((hh / 60).truncatingRemainder(dividingBy: 2) - 1)), m = v - c
        let rgb: (Double, Double, Double)
        switch hh {
        case ..<60: rgb = (c, x, 0)
        case ..<120: rgb = (x, c, 0)
        case ..<180: rgb = (0, c, x)
        case ..<240: rgb = (0, x, c)
        case ..<300: rgb = (x, 0, c)
        default: rgb = (c, 0, x)
        }
        return Color(red: rgb.0 + m, green: rgb.1 + m, blue: rgb.2 + m, opacity: a)
    }
    /// Compose Color.luminance() (relative luminance, sRGB).
    static func luminance(_ c: Color) -> Double {
        let v = components(c)
        func lin(_ x: Double) -> Double { x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(v.r) + 0.7152 * lin(v.g) + 0.0722 * lin(v.b)
    }
    /// Compose lerp(start, stop, fraction).
    static func lerp(_ a: Color, _ b: Color, _ f: Double) -> Color {
        let x = components(a), y = components(b)
        return Color(red: x.r + (y.r - x.r) * f, green: x.g + (y.g - x.g) * f,
                     blue: x.b + (y.b - x.b) * f, opacity: x.a + (y.a - x.a) * f)
    }
    static func withAlpha(_ c: Color, _ a: Double) -> Color { c.opacity(a) }
}

// MARK: M3 tonal scheme generation (m3color Scheme* equivalents)

enum OTM3SchemeKindFull { case monochrome, neutral, tonalSpot }

/// CIE LCh approximation of HCT (hue degrees, chroma, tone = L* 0...100).
struct OTLChColorFull {
    var hue: Double
    var chroma: Double
    var tone: Double

    init(hue: Double, chroma: Double, tone: Double) { self.hue = hue; self.chroma = chroma; self.tone = tone }
    init(color: Color) {
        let v = OTFullColorMath.components(color)
        func lin(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        let r = lin(v.r), g = lin(v.g), b = lin(v.b)
        // sRGB D65 -> XYZ (scaled 0...100)
        let x = (r * 0.4124 + g * 0.3576 + b * 0.1805) * 100
        let y = (r * 0.2126 + g * 0.7152 + b * 0.0722) * 100
        let z = (r * 0.0193 + g * 0.1192 + b * 0.9505) * 100
        func f(_ t: Double) -> Double { t > 0.008856 ? pow(t, 1.0 / 3.0) : 7.787 * t + 16.0 / 116.0 }
        let fx = f(x / 95.047), fy = f(y / 100), fz = f(z / 108.883)
        let l = 116 * fy - 16, aa = 500 * (fx - fy), bb = 200 * (fy - fz)
        tone = l
        chroma = sqrt(aa * aa + bb * bb)
        var h = atan2(bb, aa) * 180 / .pi
        if h < 0 { h += 360 }
        hue = h
    }

    /// LCh -> sRGB, reducing chroma until in gamut (HCT gamut mapping analogue).
    func toColor() -> Color {
        var c = chroma
        while c > 0 {
            if let col = rawColor(chroma: c) { return col }
            c -= 1
        }
        return rawColor(chroma: 0) ?? Color(white: tone / 100)
    }

    private func rawColor(chroma: Double) -> Color? {
        let hr = hue * .pi / 180
        let aa = chroma * cos(hr), bb = chroma * sin(hr)
        let fy = (tone + 16) / 116, fx = fy + aa / 500, fz = fy - bb / 200
        func inv(_ t: Double) -> Double { let t3 = t * t * t; return t3 > 0.008856 ? t3 : (t - 16.0 / 116.0) / 7.787 }
        let x = inv(fx) * 95.047 / 100, y = inv(fy), z = inv(fz) * 108.883 / 100
        var r = x * 3.2406 + y * -1.5372 + z * -0.4986
        var g = x * -0.9689 + y * 1.8758 + z * 0.0415
        var b = x * 0.0557 + y * -0.2040 + z * 1.0570
        func enc(_ t: Double) -> Double { t <= 0.0031308 ? 12.92 * t : 1.055 * pow(t, 1.0 / 2.4) - 0.055 }
        r = enc(r); g = enc(g); b = enc(b)
        let eps = 0.001
        guard r >= -eps, r <= 1 + eps, g >= -eps, g <= 1 + eps, b >= -eps, b <= 1 + eps else { return nil }
        return Color(red: min(max(r, 0), 1), green: min(max(g, 0), 1), blue: min(max(b, 0), 1))
    }
}

/// One tonal palette: fixed hue/chroma, color at a tone (M3 TonalPalette).
struct OTTonalPaletteFull {
    var hue: Double
    var chroma: Double
    func tone(_ t: Double) -> Color { OTLChColorFull(hue: hue, chroma: chroma, tone: t).toColor() }
}

/// Kotlin private fun m3Scheme(seed, isDark, contrastLevel): chroma < 4 ->
/// SchemeMonochrome, < 12 -> SchemeNeutral, else SchemeTonalSpot.
/// contrastLevel is only ever 0.0 in Kotlin call sites; non-zero values are
/// accepted for parity but do not shift tones (captioned, not silent).
struct OTM3SchemeFull {
    var kind: OTM3SchemeKindFull
    var isDark: Bool
    var primaryPalette: OTTonalPaletteFull
    var secondaryPalette: OTTonalPaletteFull
    var tertiaryPalette: OTTonalPaletteFull
    var neutralPalette: OTTonalPaletteFull
    var neutralVariantPalette: OTTonalPaletteFull
    var errorPalette: OTTonalPaletteFull

    init(seed: Color, isDark: Bool, contrastLevel: Double = 0.0) {
        _ = contrastLevel
        let hct = OTLChColorFull(color: seed)
        self.isDark = isDark
        if hct.chroma < 4.0 {
            kind = .monochrome
            primaryPalette = OTTonalPaletteFull(hue: hct.hue, chroma: 0)
            secondaryPalette = primaryPalette
            tertiaryPalette = primaryPalette
            neutralPalette = primaryPalette
            neutralVariantPalette = primaryPalette
        } else if hct.chroma < 12.0 {
            kind = .neutral
            primaryPalette = OTTonalPaletteFull(hue: hct.hue, chroma: 12)
            secondaryPalette = OTTonalPaletteFull(hue: hct.hue, chroma: 8)
            tertiaryPalette = OTTonalPaletteFull(hue: hct.hue + 60, chroma: 16)
            neutralPalette = OTTonalPaletteFull(hue: hct.hue, chroma: 2)
            neutralVariantPalette = OTTonalPaletteFull(hue: hct.hue, chroma: 2)
        } else {
            kind = .tonalSpot
            primaryPalette = OTTonalPaletteFull(hue: hct.hue, chroma: 36)
            secondaryPalette = OTTonalPaletteFull(hue: hct.hue, chroma: 16)
            tertiaryPalette = OTTonalPaletteFull(hue: hct.hue + 60, chroma: 24)
            neutralPalette = OTTonalPaletteFull(hue: hct.hue, chroma: 6)
            neutralVariantPalette = OTTonalPaletteFull(hue: hct.hue, chroma: 8)
        }
        errorPalette = OTTonalPaletteFull(hue: 25, chroma: 84)
    }

    // M3 role tones (light / dark), Material Color Utilities spec.
    private func t(_ light: Double, _ dark: Double) -> Double { isDark ? dark : light }
    var primary: Color { primaryPalette.tone(t(40, 80)) }
    var onPrimary: Color { primaryPalette.tone(t(100, 20)) }
    var primaryContainer: Color { primaryPalette.tone(t(90, 30)) }
    var onPrimaryContainer: Color { primaryPalette.tone(t(30, 90)) }
    var inversePrimary: Color { primaryPalette.tone(t(80, 40)) }
    var secondary: Color { secondaryPalette.tone(t(40, 80)) }
    var onSecondary: Color { secondaryPalette.tone(t(100, 20)) }
    var secondaryContainer: Color { secondaryPalette.tone(t(90, 30)) }
    var onSecondaryContainer: Color { secondaryPalette.tone(t(30, 90)) }
    var tertiary: Color { tertiaryPalette.tone(t(40, 80)) }
    var onTertiary: Color { tertiaryPalette.tone(t(100, 20)) }
    var tertiaryContainer: Color { tertiaryPalette.tone(t(90, 30)) }
    var onTertiaryContainer: Color { tertiaryPalette.tone(t(30, 90)) }
    var background: Color { neutralPalette.tone(t(98, 6)) }
    var onBackground: Color { neutralPalette.tone(t(10, 90)) }
    var surface: Color { neutralPalette.tone(t(98, 6)) }
    var onSurface: Color { neutralPalette.tone(t(10, 90)) }
    var surfaceVariant: Color { neutralVariantPalette.tone(t(90, 30)) }
    var onSurfaceVariant: Color { neutralVariantPalette.tone(t(30, 80)) }
    var surfaceTint: Color { primaryPalette.tone(t(40, 80)) }
    var inverseSurface: Color { neutralPalette.tone(t(20, 90)) }
    var inverseOnSurface: Color { neutralPalette.tone(t(95, 20)) }
    var error: Color { errorPalette.tone(t(40, 80)) }
    var onError: Color { errorPalette.tone(t(100, 20)) }
    var errorContainer: Color { errorPalette.tone(t(90, 30)) }
    var onErrorContainer: Color { errorPalette.tone(t(30, 90)) }
    var outline: Color { neutralVariantPalette.tone(t(50, 60)) }
    var outlineVariant: Color { neutralVariantPalette.tone(t(80, 30)) }
    var scrim: Color { neutralPalette.tone(0) }
    var surfaceBright: Color { neutralPalette.tone(t(98, 24)) }
    var surfaceDim: Color { neutralPalette.tone(t(87, 6)) }
    var surfaceContainer: Color { neutralPalette.tone(t(94, 12)) }
    var surfaceContainerHigh: Color { neutralPalette.tone(t(92, 17)) }
    var surfaceContainerHighest: Color { neutralPalette.tone(t(90, 22)) }
    var surfaceContainerLow: Color { neutralPalette.tone(t(96, 10)) }
    var surfaceContainerLowest: Color { neutralPalette.tone(t(100, 4)) }
}

/// Kotlin: androidx.compose.material3.ColorScheme — every role, same names.
struct OTFullColorScheme: Equatable {
    var primary: Color
    var onPrimary: Color
    var primaryContainer: Color
    var onPrimaryContainer: Color
    var inversePrimary: Color
    var secondary: Color
    var onSecondary: Color
    var secondaryContainer: Color
    var onSecondaryContainer: Color
    var tertiary: Color
    var onTertiary: Color
    var tertiaryContainer: Color
    var onTertiaryContainer: Color
    var background: Color
    var onBackground: Color
    var surface: Color
    var onSurface: Color
    var surfaceVariant: Color
    var onSurfaceVariant: Color
    var surfaceTint: Color
    var inverseSurface: Color
    var inverseOnSurface: Color
    var error: Color
    var onError: Color
    var errorContainer: Color
    var onErrorContainer: Color
    var outline: Color
    var outlineVariant: Color
    var scrim: Color
    var surfaceBright: Color
    var surfaceDim: Color
    var surfaceContainer: Color
    var surfaceContainerHigh: Color
    var surfaceContainerHighest: Color
    var surfaceContainerLow: Color
    var surfaceContainerLowest: Color

    /// Compose ColorScheme.copy(...) analogue: mutate a copy in a closure.
    func copy(_ mutate: (inout OTFullColorScheme) -> Void) -> OTFullColorScheme {
        var s = self; mutate(&s); return s
    }

    /// Kotlin: fun ColorScheme.pureBlack(apply) — surface/background = Black.
    func pureBlack(_ apply: Bool) -> OTFullColorScheme {
        apply ? copy { $0.surface = .black; $0.background = .black } : self
    }

    // Kotlin private fun exactPaletteColorScheme(palette, isDark): primary
    // roles from primary seed scheme, secondary roles from secondary seed's
    // *primary* roles, tertiary likewise, neutral roles from neutral seed,
    // surfaceTint + error roles from primary scheme. Contrast 0.0.
    static func exactPalette(_ palette: OTThemeSeedPaletteFull, isDark: Bool) -> OTFullColorScheme {
        let p = OTM3SchemeFull(seed: palette.primary, isDark: isDark, contrastLevel: 0.0)
        let s = OTM3SchemeFull(seed: palette.secondary, isDark: isDark, contrastLevel: 0.0)
        let t = OTM3SchemeFull(seed: palette.tertiary, isDark: isDark, contrastLevel: 0.0)
        let n = OTM3SchemeFull(seed: palette.neutral, isDark: isDark, contrastLevel: 0.0)
        return OTFullColorScheme(
            primary: p.primary, onPrimary: p.onPrimary, primaryContainer: p.primaryContainer,
            onPrimaryContainer: p.onPrimaryContainer, inversePrimary: p.inversePrimary,
            secondary: s.primary, onSecondary: s.onPrimary, secondaryContainer: s.primaryContainer,
            onSecondaryContainer: s.onPrimaryContainer,
            tertiary: t.primary, onTertiary: t.onPrimary, tertiaryContainer: t.primaryContainer,
            onTertiaryContainer: t.onPrimaryContainer,
            background: n.background, onBackground: n.onBackground, surface: n.surface,
            onSurface: n.onSurface, surfaceVariant: n.surfaceVariant,
            onSurfaceVariant: n.onSurfaceVariant, surfaceTint: p.surfaceTint,
            inverseSurface: n.inverseSurface, inverseOnSurface: n.inverseOnSurface,
            error: p.error, onError: p.onError, errorContainer: p.errorContainer,
            onErrorContainer: p.onErrorContainer, outline: n.outline,
            outlineVariant: n.outlineVariant, scrim: n.scrim, surfaceBright: n.surfaceBright,
            surfaceDim: n.surfaceDim, surfaceContainer: n.surfaceContainer,
            surfaceContainerHigh: n.surfaceContainerHigh,
            surfaceContainerHighest: n.surfaceContainerHighest,
            surfaceContainerLow: n.surfaceContainerLow,
            surfaceContainerLowest: n.surfaceContainerLowest)
    }

    // Kotlin private fun m3DynamicColorScheme(seedPalette, keyColor, isDark,
    // contrastLevel = 0.0): each seed defaults to keyColor/primarySeed.
    static func m3Dynamic(seedPalette: OTThemeSeedPaletteFull?, keyColor: Color,
                          isDark: Bool, contrastLevel: Double = 0.0) -> OTFullColorScheme {
        let primarySeed = seedPalette?.primary ?? keyColor
        let palette = OTThemeSeedPaletteFull(
            primary: primarySeed,
            secondary: seedPalette?.secondary ?? primarySeed,
            tertiary: seedPalette?.tertiary ?? primarySeed,
            neutral: seedPalette?.neutral ?? primarySeed)
        // exactPalette uses contrast 0.0; Kotlin passes contrastLevel through
        // to each m3Scheme — only 0.0 is used at call sites (see OTM3SchemeFull).
        _ = contrastLevel
        return exactPalette(palette, isDark: isDark)
    }

    /// Kotlin OpenTuneTheme styledBaseScheme: UiDesignStyle overrides with
    /// exact hex values. DEFAULT / LIQUID_GLASS keep baseColorScheme.
    func styled(designStyle: OTUiDesignStyle, isDark: Bool) -> OTFullColorScheme {
        func hex(_ v: UInt32) -> Color { OTFullColorMath.hex(v) }
        switch designStyle {
        case .hairline:
            // Dark only; light returns baseColorScheme unchanged.
            return isDark ? copy {
                $0.primary = .white
                $0.onPrimary = hex(0xFF050507)
                $0.primaryContainer = hex(0xFF222228)
                $0.onPrimaryContainer = .white
                $0.background = hex(0xFF050507)
                $0.surface = hex(0xFF050507)
                $0.surfaceContainer = hex(0xFF0D0D10)
                $0.surfaceContainerHigh = hex(0xFF141418)
                $0.outline = hex(0x44FFFFFF)
                $0.outlineVariant = hex(0x28FFFFFF)
            } : self
        case .spectral:
            return isDark ? copy {
                $0.primary = hex(0xFFFF4D8D)
                $0.onPrimary = .white
                $0.primaryContainer = hex(0xFF3E184A)
                $0.onPrimaryContainer = hex(0xFFFFD8E6)
                $0.secondary = hex(0xFF6366F1)
                $0.tertiary = hex(0xFF2DD4BF)
                $0.background = hex(0xFF070714)
                $0.surface = hex(0xFF0B0B1B)
                $0.surfaceContainer = hex(0xFF15132B)
                $0.surfaceContainerHigh = hex(0xFF1E1A3D)
            } : self
        case .impeccable:
            return isDark ? copy {
                $0.background = hex(0xFF141316)
                $0.surface = hex(0xFF141316)
                $0.surfaceContainer = hex(0xFF1D1B20)
                $0.surfaceContainerHigh = hex(0xFF26232B)
            } : self
        case .bitchord:
            return isDark ? copy {
                $0.primary = hex(0xFFFA2D48)
                $0.onPrimary = .white
                $0.primaryContainer = hex(0xFF331118)
                $0.onPrimaryContainer = hex(0xFFFFD9DF)
                $0.secondary = hex(0xFFFA586A)
                $0.background = hex(0xFF000000)
                $0.onBackground = .white
                $0.surface = hex(0xFF0D0D0F)
                $0.onSurface = .white
                $0.surfaceVariant = hex(0xFF1C1C1E)
                $0.onSurfaceVariant = hex(0xFF8E8E93)
                $0.surfaceContainerLowest = hex(0xFF000000)
                $0.surfaceContainerLow = hex(0xFF0D0D0F)
                $0.surfaceContainer = hex(0xFF141416)
                $0.surfaceContainerHigh = hex(0xFF1C1C1E)
                $0.surfaceContainerHighest = hex(0xFF2C2C2E)
                $0.outline = hex(0xFF2C2C2E)
                $0.outlineVariant = hex(0x33FFFFFF)
            } : copy {
                $0.primary = hex(0xFFD60017)
                $0.onPrimary = .white
                $0.primaryContainer = hex(0xFFFFDADF)
                $0.onPrimaryContainer = hex(0xFF410006)
                $0.background = hex(0xFFFFFFFF)
                $0.onBackground = .black
                $0.surface = hex(0xFFF7F7F9)
                $0.onSurface = .black
                $0.surfaceVariant = hex(0xFFF2F2F7)
                $0.onSurfaceVariant = hex(0xFF6E6E73)
                $0.surfaceContainerLowest = hex(0xFFFFFFFF)
                $0.surfaceContainerLow = hex(0xFFF7F7F9)
                $0.surfaceContainer = hex(0xFFF2F2F7)
                $0.surfaceContainerHigh = hex(0xFFE5E5EA)
                $0.surfaceContainerHighest = hex(0xFFD1D1D6)
                $0.outline = hex(0xFFE5E5EA)
                $0.outlineVariant = hex(0x1F000000)
            }
        case .studio:
            return isDark ? copy {
                $0.primary = hex(0xFFFF5A1F)
                $0.onPrimary = .white
                $0.primaryContainer = hex(0xFF3D1A0B)
                $0.onPrimaryContainer = hex(0xFFFFD8C9)
                $0.secondary = hex(0xFFFF7A45)
                $0.background = hex(0xFF0C0C0E)
                $0.onBackground = hex(0xFFF4F4F5)
                $0.surface = hex(0xFF141417)
                $0.onSurface = hex(0xFFF4F4F5)
                $0.surfaceVariant = hex(0xFF18181B)
                $0.onSurfaceVariant = hex(0xFFA1A1AA)
                $0.surfaceContainerLowest = hex(0xFF09090B)
                $0.surfaceContainerLow = hex(0xFF121215)
                $0.surfaceContainer = hex(0xFF18181B)
                $0.surfaceContainerHigh = hex(0xFF222226)
                $0.surfaceContainerHighest = hex(0xFF2C2C32)
                $0.outline = hex(0xFF2C2C32)
                $0.outlineVariant = hex(0x1FFFFFFF)
            } : copy {
                $0.primary = hex(0xFFFF5A1F)
                $0.onPrimary = .white
                $0.primaryContainer = hex(0xFFFFE5DC)
                $0.onPrimaryContainer = hex(0xFF4A1604)
                $0.secondary = hex(0xFF111114)
                $0.background = hex(0xFFF3F3F1)
                $0.onBackground = hex(0xFF111114)
                $0.surface = hex(0xFFF3F3F1)
                $0.onSurface = hex(0xFF111114)
                $0.surfaceVariant = hex(0xFFFFFFFF)
                $0.onSurfaceVariant = hex(0xFF71717A)
                $0.surfaceContainerLowest = hex(0xFFFFFFFF)
                $0.surfaceContainerLow = hex(0xFFF7F7F5)
                $0.surfaceContainer = hex(0xFFFFFFFF)
                $0.surfaceContainerHigh = hex(0xFFECECE9)
                $0.surfaceContainerHighest = hex(0xFFE4E4E0)
                $0.outline = hex(0x14111114)
                $0.outlineVariant = hex(0x14111114)
            }
        case .`default`, .liquidGlass:
            return self
        }
    }

    /// Full OpenTuneTheme resolution: app scheme -> (system dynamic if
    /// seedPalette == nil && themeColor == DefaultThemeColor && API >= S,
    /// represented by injected systemDynamicScheme) -> styled -> pureBlack.
    static func resolve(darkTheme: Bool, pureBlack: Bool = false,
                        themeColor: Color = OTFullThemeDefaults.defaultThemeColor,
                        seedPalette: OTThemeSeedPaletteFull? = nil,
                        designStyle: OTUiDesignStyle = .`default`,
                        systemDynamicScheme: OTFullColorScheme? = nil) -> OTFullColorScheme {
        let appScheme = seedPalette != nil
            ? exactPalette(seedPalette!, isDark: darkTheme)
            : m3Dynamic(seedPalette: nil, keyColor: themeColor, isDark: darkTheme)
        let useSystemDynamic = seedPalette == nil
            && OTFullColorMath.argb(themeColor) == OTFullColorMath.argb(OTFullThemeDefaults.defaultThemeColor)
            && systemDynamicScheme != nil
        let base = useSystemDynamic ? systemDynamicScheme! : appScheme
        let styled = base.styled(designStyle: designStyle, isDark: darkTheme)
        return (darkTheme && pureBlack) ? styled.pureBlack(true) : styled
    }

    static func dark(themeColor: Color = OTFullThemeDefaults.defaultThemeColor) -> OTFullColorScheme {
        resolve(darkTheme: true, themeColor: themeColor)
    }
    static func light(themeColor: Color = OTFullThemeDefaults.defaultThemeColor) -> OTFullColorScheme {
        resolve(darkTheme: false, themeColor: themeColor)
    }
}

/// Kotlin styledShapes: Shapes(extraSmall, small, medium, large, extraLarge)
/// corner radii in dp. Default Shapes() = 4/8/12/16/28.
struct OTFullShapes: Equatable {
    var extraSmall: CGFloat
    var small: CGFloat
    var medium: CGFloat
    var large: CGFloat
    var extraLarge: CGFloat
    static func forStyle(_ style: OTUiDesignStyle) -> OTFullShapes {
        switch style {
        case .hairline: return OTFullShapes(extraSmall: 4, small: 6, medium: 8, large: 10, extraLarge: 12)
        case .bitchord: return OTFullShapes(extraSmall: 5, small: 7, medium: 10, large: 14, extraLarge: 20)
        case .studio: return OTFullShapes(extraSmall: 10, small: 14, medium: 20, large: 22, extraLarge: 28)
        case .impeccable, .liquidGlass:
            return OTFullShapes(extraSmall: 10, small: 14, medium: 22, large: 28, extraLarge: 32)
        case .`default`, .spectral: return OTFullShapes(extraSmall: 4, small: 8, medium: 12, large: 16, extraLarge: 28)
        }
    }
}

// MARK: Environment (CompositionLocalProvider / LocalFrostedGlass / LocalUiDesignStyle)

private struct OTFullColorSchemeKeyFull: EnvironmentKey {
    static let defaultValue = OTFullColorScheme.dark()
}
private struct OTFrostedGlassKeyFull: EnvironmentKey {
    static let defaultValue = OTFrostedGlassTokensFull.default
}
private struct OTUiDesignStyleKeyFull: EnvironmentKey {
    static let defaultValue = OTUiDesignStyle.`default`
}
private struct OTFullShapesKeyFull: EnvironmentKey {
    static let defaultValue = OTFullShapes.forStyle(.`default`)
}
private struct OTFullTypographyKeyFull: EnvironmentKey {
    static let defaultValue = OTFullTypography.app
}
extension EnvironmentValues {
    var otFullColorScheme: OTFullColorScheme {
        get { self[OTFullColorSchemeKeyFull.self] }
        set { self[OTFullColorSchemeKeyFull.self] = newValue }
    }
    var otFrostedGlass: OTFrostedGlassTokensFull {
        get { self[OTFrostedGlassKeyFull.self] }
        set { self[OTFrostedGlassKeyFull.self] = newValue }
    }
    var otUiDesignStyle: OTUiDesignStyle {
        get { self[OTUiDesignStyleKeyFull.self] }
        set { self[OTUiDesignStyleKeyFull.self] = newValue }
    }
    var otFullShapes: OTFullShapes {
        get { self[OTFullShapesKeyFull.self] }
        set { self[OTFullShapesKeyFull.self] = newValue }
    }
    var otFullTypography: OTFullTypography {
        get { self[OTFullTypographyKeyFull.self] }
        set { self[OTFullTypographyKeyFull.self] = newValue }
    }
}

/// Kotlin @Composable OpenTuneTheme(...). motionScheme = MotionScheme
/// .expressive() has no iOS analogue; color changes animate with a low-
/// stiffness spring, mirroring updateTransition's spring(Spring.StiffnessLow)
/// applied per role via animateColorAsState (SwiftUI animates Color-valued
/// environment changes under withAnimation; per-role labels are dropped).
/// uiDesignStyle comes from rememberEnumPreference(UiDesignStyleKey, DEFAULT)
/// in Kotlin; here it is a parameter defaulting to .default.
struct OTFullThemeView<Content: View>: View {
    var darkTheme: Bool
    var pureBlack: Bool = false
    var themeColor: Color = OTFullThemeDefaults.defaultThemeColor
    var seedPalette: OTThemeSeedPaletteFull? = nil
    var useSystemFont: Bool = false
    var enableFrostedGlass: Bool = false
    var disableBlur: Bool = false
    var designStyle: OTUiDesignStyle = .`default`
    var systemDynamicScheme: OTFullColorScheme? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        let scheme = OTFullColorScheme.resolve(
            darkTheme: darkTheme, pureBlack: pureBlack, themeColor: themeColor,
            seedPalette: seedPalette, designStyle: designStyle,
            systemDynamicScheme: systemDynamicScheme)
        let frosted = otResolveFrostedGlassTokensFull(
            isEnabled: enableFrostedGlass || designStyle == .liquidGlass || designStyle == .bitchord,
            disableBlur: disableBlur, fallbackColor: scheme.surfaceContainer)
        content()
            .environment(\.otFullColorScheme, scheme)
            .environment(\.otFrostedGlass, frosted)
            .environment(\.otUiDesignStyle, designStyle)
            .environment(\.otFullShapes, OTFullShapes.forStyle(designStyle))
            .environment(\.otFullTypography, useSystemFont ? .system : .app)
            .environment(\.colorScheme, darkTheme ? .dark : .light)
            .animation(.spring(response: 0.9, dampingFraction: 1.0), value: scheme)
    }
}

/// Kotlin: val ColorSaver = Saver<Color, Int> (restore/save via ARGB int).
enum OTColorSaverFull {
    static func restore(_ value: Int32) -> Color {
        OTFullColorMath.color(argb: UInt32(bitPattern: value))
    }
    static func save(_ value: Color) -> Int32 {
        Int32(bitPattern: OTFullColorMath.argb(value))
    }
}

// MARK: Theme export codec (ThemeExportV1 / ThemeSeedPaletteCodec)

/// Kotlin @Serializable data class ThemeExportV1(version=1, name, primary,
/// secondary, tertiary, neutral) — colors as "#AARRGGBB".
struct OTThemeExportV1Full: Codable, Equatable {
    var version: Int = 1
    var name: String? = nil
    var primary: String
    var secondary: String
    var tertiary: String
    var neutral: String
}

enum OTThemeSeedPaletteCodecFull {
    private static let preferencePrefix = "seedPalette:"

    // Kotlin Json { prettyPrint; ignoreUnknownKeys; encodeDefaults; isLenient }
    private static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    static func encodeForPreference(_ palette: OTThemeSeedPaletteFull, name: String? = nil) -> String {
        let payload = encodeAsJson(palette, name: name)
        // Base64.URL_SAFE or NO_WRAP
        let b64 = Data(payload.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return preferencePrefix + b64
    }

    static func decodeFromPreference(_ value: String) -> OTThemeSeedPaletteFull? {
        guard value.hasPrefix(preferencePrefix) else { return nil }
        guard let decoded = decodeBase64Url(String(value.dropFirst(preferencePrefix.count))) else { return nil }
        return decodeFromJson(decoded)
    }

    static func encodeAsJson(_ palette: OTThemeSeedPaletteFull, name: String? = nil) -> String {
        let payload = OTThemeExportV1Full(
            name: name,
            primary: hexArgbString(palette.primary),
            secondary: hexArgbString(palette.secondary),
            tertiary: hexArgbString(palette.tertiary),
            neutral: hexArgbString(palette.neutral))
        guard let data = try? encoder().encode(payload) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    static func decodeFromJson(_ text: String) -> OTThemeSeedPaletteFull? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if let obj = jsonObject(trimmed) {
            let version = (obj["version"] as? NSNumber)?.intValue
                ?? (obj["version"] as? String).flatMap(Int.init) ?? 1
            if version != 1 { return decodeFromLegacyObject(trimmed) }
            guard let primary = (obj["primary"] as? String).flatMap(colorOrNull) else {
                return decodeFromLegacyObject(trimmed)
            }
            return OTThemeSeedPaletteFull(
                primary: primary,
                secondary: (obj["secondary"] as? String).flatMap(colorOrNull) ?? primary,
                tertiary: (obj["tertiary"] as? String).flatMap(colorOrNull) ?? primary,
                neutral: (obj["neutral"] as? String).flatMap(colorOrNull) ?? primary)
        }
        return decodeFromLegacyObject(trimmed)
    }

    static func extractNameFromJsonOrNull(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        guard let name = jsonObject(trimmed)?["name"] as? String,
              !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return name
    }

    static func extractNameFromPreference(_ value: String) -> String? {
        guard value.hasPrefix(preferencePrefix) else { return nil }
        guard let decoded = decodeBase64Url(String(value.dropFirst(preferencePrefix.count))) else { return nil }
        return extractNameFromJsonOrNull(decoded)
    }

    private static func decodeFromLegacyObject(_ text: String) -> OTThemeSeedPaletteFull? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"), let obj = jsonObject(trimmed) else { return nil }
        func getHex(_ key: String) -> String? {
            guard let s = obj[key] as? String,
                  !s.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return s
        }
        guard let primary = getHex("primary").flatMap(colorOrNull) else { return nil }
        return OTThemeSeedPaletteFull(
            primary: primary,
            secondary: getHex("secondary").flatMap(colorOrNull) ?? primary,
            tertiary: getHex("tertiary").flatMap(colorOrNull) ?? primary,
            neutral: getHex("neutral").flatMap(colorOrNull) ?? primary)
    }

    private static func jsonObject(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return obj
    }

    private static func decodeBase64Url(_ b64: String) -> String? {
        var s = b64.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        guard let data = Data(base64Encoded: s) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Kotlin Color.toHexArgbString(): String.format("#%08X", toArgb()).
    static func hexArgbString(_ c: Color) -> String {
        String(format: "#%08X", OTFullColorMath.argb(c))
    }

    /// Kotlin String.toColorOrNull(): prepend "#" if missing, parseColor
    /// (#RRGGBB or #AARRGGBB; named colors unsupported on iOS — captioned).
    static func colorOrNull(_ s: String) -> Color? {
        let normalized = s.trimmingCharacters(in: .whitespaces)
        if normalized.isEmpty { return nil }
        let withHash = normalized.hasPrefix("#") ? normalized : "#" + normalized
        let hexPart = String(withHash.dropFirst())
        guard let value = UInt32(hexPart, radix: 16) else { return nil }
        switch hexPart.count {
        case 6: return OTFullColorMath.color(argb: 0xFF000000 | value)
        case 8: return OTFullColorMath.color(argb: value)
        default: return nil
        }
    }
}

// MARK: Palette extraction (androidx.palette.graphics.Palette equivalent)
// Android Palette quantizes to maximumColorCount swatches and classifies
// vibrant/muted targets by HSL saturation/lightness. Reimplemented here:
// downscale, 5-bit/channel histogram, population-weighted average per bucket,
// keep top maximumColorCount, classify with Palette's target ranges:
// vibrant S[.35,1] L[.3,.7], lightVibrant L[.55,1], darkVibrant L[0,.45],
// muted S[0,.4] L[.3,.7], lightMuted L[.55,1], darkMuted L[0,.45].

struct OTPaletteSwatchFull: Equatable {
    var color: Color
    var population: Int
    var rgb: UInt32 { OTFullColorMath.argb(color) }
}

struct OTPaletteFull {
    var swatches: [OTPaletteSwatchFull]
    var vibrantSwatch: OTPaletteSwatchFull?
    var lightVibrantSwatch: OTPaletteSwatchFull?
    var darkVibrantSwatch: OTPaletteSwatchFull?
    var mutedSwatch: OTPaletteSwatchFull?
    var lightMutedSwatch: OTPaletteSwatchFull?
    var darkMutedSwatch: OTPaletteSwatchFull?
    var dominantSwatch: OTPaletteSwatchFull? { swatches.max(by: { $0.population < $1.population }) }

    static func generate(from image: UIImage, maximumColorCount: Int) -> OTPaletteFull {
        let pixels = OTPixelBufferFull.rgbaPixels(of: image, maxDimension: 200)
        var buckets: [Int: (r: Int, g: Int, b: Int, count: Int)] = [:]
        for px in pixels where px.a > 125 { // Palette ignores mostly-transparent pixels
            let key = (Int(px.r) >> 3) << 10 | (Int(px.g) >> 3) << 5 | (Int(px.b) >> 3)
            var e = buckets[key] ?? (0, 0, 0, 0)
            e.r += Int(px.r); e.g += Int(px.g); e.b += Int(px.b); e.count += 1
            buckets[key] = e
        }
        let swatches = buckets.values
            .map { e in OTPaletteSwatchFull(
                color: Color(red: Double(e.r / e.count) / 255, green: Double(e.g / e.count) / 255,
                             blue: Double(e.b / e.count) / 255),
                population: e.count) }
            .sorted { $0.population > $1.population }
            .prefix(max(1, maximumColorCount))
        let list = Array(swatches)
        func hsl(_ c: Color) -> (s: Double, l: Double) {
            let v = OTFullColorMath.components(c)
            let mx = max(v.r, v.g, v.b), mn = min(v.r, v.g, v.b)
            let l = (mx + mn) / 2
            if mx == mn { return (0, l) }
            let d = mx - mn
            return (l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn), l)
        }
        func pick(sRange: ClosedRange<Double>, lRange: ClosedRange<Double>,
                  sTarget: Double, lTarget: Double, excluding: [OTPaletteSwatchFull?]) -> OTPaletteSwatchFull? {
            let maxPop = Double(list.first?.population ?? 1)
            return list
                .filter { sw in
                    let h = hsl(sw.color)
                    return sRange.contains(h.s) && lRange.contains(h.l)
                        && !excluding.contains(where: { $0?.rgb == sw.rgb })
                }
                .max(by: { a, b in
                    func score(_ sw: OTPaletteSwatchFull) -> Double {
                        let h = hsl(sw.color)
                        // Palette scoring weights: sat .24, lightness .52, population .24.
                        return 0.24 * (1 - abs(h.s - sTarget)) + 0.52 * (1 - abs(h.l - lTarget))
                            + 0.24 * (Double(sw.population) / maxPop)
                    }
                    return score(a) < score(b)
                })
        }
        let vibrant = pick(sRange: 0.35...1, lRange: 0.3...0.7, sTarget: 1, lTarget: 0.5, excluding: [])
        let lightVibrant = pick(sRange: 0.35...1, lRange: 0.55...1, sTarget: 1, lTarget: 0.74, excluding: [vibrant])
        let darkVibrant = pick(sRange: 0.35...1, lRange: 0...0.45, sTarget: 1, lTarget: 0.26, excluding: [vibrant, lightVibrant])
        let muted = pick(sRange: 0...0.4, lRange: 0.3...0.7, sTarget: 0.3, lTarget: 0.5, excluding: [vibrant, lightVibrant, darkVibrant])
        let lightMuted = pick(sRange: 0...0.4, lRange: 0.55...1, sTarget: 0.3, lTarget: 0.74, excluding: [vibrant, lightVibrant, darkVibrant, muted])
        let darkMuted = pick(sRange: 0...0.4, lRange: 0...0.45, sTarget: 0.3, lTarget: 0.26, excluding: [vibrant, lightVibrant, darkVibrant, muted, lightMuted])
        return OTPaletteFull(swatches: list, vibrantSwatch: vibrant, lightVibrantSwatch: lightVibrant,
                             darkVibrantSwatch: darkVibrant, mutedSwatch: muted,
                             lightMutedSwatch: lightMuted, darkMutedSwatch: darkMuted)
    }
}

/// Shared CGContext pixel access (Bitmap.getPixels equivalent).
enum OTPixelBufferFull {
    struct Pixel { var r: UInt8; var g: UInt8; var b: UInt8; var a: UInt8 }

    static func rgbaPixels(of image: UIImage, maxDimension: Int? = nil) -> [Pixel] {
        guard let cg = image.cgImage else { return [] }
        var w = cg.width, h = cg.height
        if let maxDimension, max(w, h) > maxDimension {
            let scale = Double(maxDimension) / Double(max(w, h))
            w = max(1, Int(Double(w) * scale)); h = max(1, Int(Double(h) * scale))
        }
        var raw = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &raw, width: w, height: h, bitsPerComponent: 8,
                                  bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return stride(from: 0, to: raw.count, by: 4).map {
            Pixel(r: raw[$0], g: raw[$0 + 1], b: raw[$0 + 2], a: raw[$0 + 3])
        }
    }
}

/// Kotlin: fun Bitmap.extractThemeColor() — Palette maximumColorCount(16),
/// vibrant ?: dominant ?: muted ?: lightVibrant ?: darkVibrant ?: lightMuted
/// ?: darkMuted, else DefaultThemeColor.
func otExtractThemeColorFull(_ image: UIImage) -> Color {
    let palette = OTPaletteFull.generate(from: image, maximumColorCount: 16)
    let swatch = palette.vibrantSwatch ?? palette.dominantSwatch ?? palette.mutedSwatch
        ?? palette.lightVibrantSwatch ?? palette.darkVibrantSwatch
        ?? palette.lightMutedSwatch ?? palette.darkMutedSwatch
    return swatch?.color ?? OTFullThemeDefaults.defaultThemeColor
}

/// Kotlin: fun Bitmap.extractGradientColors() — Palette maximumColorCount(48),
/// population-sorted swatches, second = max HSV distance
/// (hueDiff*0.65 + satDiff*0.2 + valueDiff*0.15), sorted by luminance desc.
func otExtractGradientColorsFull(_ image: UIImage) -> [Color] {
    let palette = OTPaletteFull.generate(from: image, maximumColorCount: 48)
    let swatches = palette.swatches.filter { $0.population > 0 }
        .sorted { $0.population > $1.population }
    if swatches.isEmpty {
        return [OTFullColorMath.hex(0xFF595959), OTFullColorMath.hex(0xFF0D0D0D)]
    }
    let first = swatches[0]
    let firstHsv = OTFullColorMath.hsv(first.color)
    let second = swatches.dropFirst().max(by: { a, b in
        func score(_ sw: OTPaletteSwatchFull) -> Double {
            let hsv = OTFullColorMath.hsv(sw.color)
            let hueDiffRaw = abs(hsv.h - firstHsv.h)
            let hueDiff = min(hueDiffRaw, 360 - hueDiffRaw) / 180
            return hueDiff * 0.65 + abs(hsv.s - firstHsv.s) * 0.2 + abs(hsv.v - firstHsv.v) * 0.15
        }
        return score(a) < score(b)
    }) ?? first
    return [first.color, second.color]
        .sorted { OTFullColorMath.luminance($0) > OTFullColorMath.luminance($1) }
}

// MARK: - ui/theme/Type.kt (140 lines)
// PoppinsFontFamily: bundled poppins.ttf at Normal/Medium/SemiBold/Bold.
// Font.custom("Poppins", size:) + weight; SystemTypography = FontFamily.Default.

struct OTFullTextStyle: Equatable {
    var fontSize: CGFloat
    var fontWeight: Font.Weight
    var lineHeight: CGFloat
    var letterSpacing: CGFloat
    var useSystemFont: Bool = false

    var font: Font {
        useSystemFont
            ? Font.system(size: fontSize, weight: fontWeight)
            : Font.custom("Poppins", size: fontSize).weight(fontWeight)
    }
    /// SwiftUI lineSpacing = lineHeight - fontSize (Compose lineHeight is absolute).
    var lineSpacing: CGFloat { lineHeight - fontSize }
}

struct OTFullTypography: Equatable {
    var displayLarge: OTFullTextStyle
    var displayMedium: OTFullTextStyle
    var displaySmall: OTFullTextStyle
    var headlineLarge: OTFullTextStyle
    var headlineMedium: OTFullTextStyle
    var headlineSmall: OTFullTextStyle
    var titleLarge: OTFullTextStyle
    var titleMedium: OTFullTextStyle
    var titleSmall: OTFullTextStyle
    var bodyLarge: OTFullTextStyle
    var bodyMedium: OTFullTextStyle
    var bodySmall: OTFullTextStyle
    var labelLarge: OTFullTextStyle
    var labelMedium: OTFullTextStyle
    var labelSmall: OTFullTextStyle

    /// Kotlin buildTypography(fontFamily) — exact sp sizes/weights/lineHeights.
    static func build(useSystemFont: Bool) -> OTFullTypography {
        func s(_ size: CGFloat, _ weight: Font.Weight, _ line: CGFloat, _ spacing: CGFloat) -> OTFullTextStyle {
            OTFullTextStyle(fontSize: size, fontWeight: weight, lineHeight: line,
                            letterSpacing: spacing, useSystemFont: useSystemFont)
        }
        return OTFullTypography(
            displayLarge: s(57, .regular, 64, -0.25),
            displayMedium: s(45, .regular, 52, 0),
            displaySmall: s(36, .regular, 44, 0),
            headlineLarge: s(32, .semibold, 40, 0),
            headlineMedium: s(28, .semibold, 36, 0),
            headlineSmall: s(24, .semibold, 32, 0),
            titleLarge: s(22, .semibold, 28, 0),
            titleMedium: s(16, .medium, 24, 0.15),
            titleSmall: s(14, .medium, 20, 0.1),
            bodyLarge: s(16, .regular, 24, 0.5),
            bodyMedium: s(14, .regular, 20, 0.25),
            bodySmall: s(12, .regular, 16, 0.4),
            labelLarge: s(14, .semibold, 20, 0.1),
            labelMedium: s(12, .medium, 16, 0.5),
            labelSmall: s(11, .medium, 16, 0.5))
    }

    /// Kotlin AppTypography = buildTypography(PoppinsFontFamily).
    static let app = build(useSystemFont: false)
    /// Kotlin SystemTypography = buildTypography(FontFamily.Default).
    static let system = build(useSystemFont: true)
}

struct OTTextStyleModifierFull: ViewModifier {
    var style: OTFullTextStyle
    func body(content: Content) -> some View {
        content.font(style.font)
            .tracking(style.letterSpacing)
            .lineSpacing(style.lineSpacing)
    }
}
extension View {
    func otFullTextStyle(_ style: OTFullTextStyle) -> some View {
        modifier(OTTextStyleModifierFull(style: style))
    }
}

// MARK: - ui/theme/PlayerBackgroundColorUtils.kt (100 lines)

enum OTPlayerBackgroundColorUtilsFull {
    static let defaultMinBrightness = 0.15
    static let defaultMaxBrightness = 0.58
    static let defaultMinSaturation = 0.32

    static func ensureComfortableColor(_ color: Color,
                                       minBrightness: Double = defaultMinBrightness,
                                       maxBrightness: Double = defaultMaxBrightness,
                                       minSaturation: Double = defaultMinSaturation) -> Color {
        var hsv = OTFullColorMath.hsv(color)
        hsv.s = max(hsv.s, minSaturation)
        hsv.v = min(max(hsv.v, minBrightness), maxBrightness)
        return OTFullColorMath.color(h: hsv.h, s: hsv.s, v: hsv.v)
    }

    static func darkenColor(_ color: Color, factor: Double) -> Color {
        var hsv = OTFullColorMath.hsv(color)
        hsv.v = max(hsv.v * factor, 0)
        return OTFullColorMath.color(h: hsv.h, s: hsv.s, v: hsv.v)
    }

    /// Array<Pair<Float, Color>> -> [(location, color)] gradient stops.
    static func buildColoringStops(_ baseColor: Color) -> [(location: Double, color: Color)] {
        let comfortable = ensureComfortableColor(baseColor, minBrightness: 0.18, maxBrightness: 0.5)
        let mid = darkenColor(comfortable, factor: 0.82)
        let deep = darkenColor(comfortable, factor: 0.6)
        return [
            (0, comfortable.opacity(0.97)),
            (0.4, mid.opacity(0.94)),
            (0.75, deep.opacity(0.92)),
            (1, Color.black.opacity(0.88)),
        ]
    }

    static func buildBlurOverlayStops(_ colors: [Color]) -> [(location: Double, color: Color)] {
        if colors.isEmpty { return defaultBlurOverlayStops() }
        let comfortable = colors.map { ensureComfortableColor($0) }
        let first = comfortable[0]
        let second = comfortable.count > 1 ? comfortable[1] : first
        let third = comfortable.count > 2 ? comfortable[2] : second
        return [
            (0, first.opacity(0.45)),
            (0.4, OTFullColorMath.lerp(first, second, 0.5).opacity(0.38)),
            (0.75, OTFullColorMath.lerp(second, third, 0.55).opacity(0.35)),
            (1, third.opacity(0.50)),
        ]
    }

    static func buildBlurGradientStops(_ colors: [Color]) -> [(location: Double, color: Color)] {
        if colors.isEmpty {
            return [(0, Color.clear), (1, Color.clear)]
        }
        let comfortable = colors.map { ensureComfortableColor($0) }
        let first = comfortable[0]
        let second = comfortable.count > 1 ? comfortable[1] : first
        let third = comfortable.count > 2 ? comfortable[2] : second
        return [
            (0, first.opacity(0.55)),
            (0.2, OTFullColorMath.lerp(first, second, 0.3).opacity(0.48)),
            (0.5, second.opacity(0.42)),
            (0.8, OTFullColorMath.lerp(second, third, 0.6).opacity(0.38)),
            (1, third.opacity(0.35)),
        ]
    }

    private static func defaultBlurOverlayStops() -> [(location: Double, color: Color)] {
        [(0, Color.black.opacity(0.35)), (1, Color.black.opacity(0.45))]
    }

    /// Convenience: stops as SwiftUI Gradient.
    static func gradient(_ stops: [(location: Double, color: Color)]) -> Gradient {
        Gradient(stops: stops.map { Gradient.Stop(color: $0.color, location: CGFloat($0.location)) })
    }
}

// MARK: - ui/theme/PlayerColorExtractor.kt (276 lines)
// suspend/withContext(Dispatchers.Default) -> async on a detached task is
// unnecessary for this pure math; sync core + async wrapper provided.

enum OTPlayerColorExtractorFull {
    enum Config {
        static let maxColorCount = 32
        static let bitmapArea = 8000
        static let imageSize = 200
        static let vibrantSaturationThreshold = 0.25
        static let vibrantBrightnessMin = 0.2
        static let vibrantBrightnessMax = 0.9
        static let populationWeightMultiplier = 2.0
        static let vibrancyThresholdSaturation = 0.3
        static let vibrancyThresholdBrightness = 0.3
        static let vibrancyBonus = 1.5
        static let defaultSaturationFactor = 1.4
        static let vibrantSaturationFactor = 1.3
        static let fallbackSaturationFactor = 1.1
        static let brightnessMultiplier = 0.92
        static let brightnessMin = 0.32
        static let brightnessMax = 0.88
        static let darkerVariantFactor = 0.5
    }

    /// Kotlin suspend extractGradientColors(palette, fallbackColor: Int).
    static func extractGradientColors(palette: OTPaletteFull, fallbackColorArgb: UInt32) async -> [Color] {
        extractGradientColorsSync(palette: palette, fallbackColorArgb: fallbackColorArgb)
    }

    /// iOS convenience: build the Palette (maximumColorCount = Config 32)
    /// from artwork, as callers do on Android before invoking the extractor.
    static func extractGradientColors(image: UIImage, fallbackColorArgb: UInt32) async -> [Color] {
        let palette = OTPaletteFull.generate(from: image, maximumColorCount: Config.maxColorCount)
        return extractGradientColorsSync(palette: palette, fallbackColorArgb: fallbackColorArgb)
    }

    static func extractGradientColorsSync(palette: OTPaletteFull, fallbackColorArgb: UInt32) -> [Color] {
        let vibrantColor = palette.vibrantSwatch?.color
        let darkVibrantColor = palette.darkVibrantSwatch?.color
        let lightVibrantColor = palette.lightVibrantSwatch?.color
        let dominantColor = palette.dominantSwatch?.color
        let mutedColor = palette.mutedSwatch?.color
        let darkMutedColor = palette.darkMutedSwatch?.color
        let lightMutedColor = palette.lightMutedSwatch?.color

        var availableColors: [Color] = []
        func addIfUnique(_ color: Color?, _ enhancement: Double) {
            if let color, !isSimilarToAny(color, availableColors) {
                availableColors.append(enhanceColorVividness(color, saturationFactor: enhancement))
            }
        }
        // Priority order, aiming for up to 6 distinct colors.
        addIfUnique(vibrantColor, 1.3)
        addIfUnique(lightVibrantColor, 1.25)
        addIfUnique(darkVibrantColor, 1.2)
        addIfUnique(dominantColor, 1.1)
        addIfUnique(mutedColor, 1.0)
        addIfUnique(darkMutedColor, 0.9)
        addIfUnique(lightMutedColor, 1.0)

        let fallback = OTFullColorMath.color(argb: fallbackColorArgb)
        let fallbackSeed = isNearGray(fallback) ? OTFullThemeDefaults.defaultThemeColor : fallback
        let seed = availableColors.first ?? fallbackSeed
        let targets: [Double] = [25, -25, 55, -55, 120, -120, 180, 150, -150]
        let valueTargets: [Double] = [0.82, 0.74, 0.68, 0.6, 0.86, 0.7]

        // Kotlin run { } mesh-derivation loop.
        var baseCandidates = availableColors + [seed]
        // distinct() by ARGB
        var seen = Set<UInt32>()
        baseCandidates = baseCandidates.filter { seen.insert(OTFullColorMath.argb($0)).inserted }
        var baseIndex = 0
        var targetIndex = 0
        while availableColors.count < 6 {
            let baseColor = baseCandidates[baseIndex % baseCandidates.count]
            let hueShiftDegrees = targets[targetIndex % targets.count]
            let valueTarget = valueTargets[availableColors.count % valueTargets.count]
            let derived = tuneColorForMesh(
                hueShift(baseColor, degrees: hueShiftDegrees),
                saturationMin: 0.62, saturationBoost: 1.08,
                valueTarget: valueTarget, valueMin: 0.38, valueMax: 0.9)
            if !isSimilarToAny(derived, availableColors) {
                availableColors.append(derived)
            }
            baseIndex += 1
            targetIndex += 1
            if baseIndex > 40 { break }
        }

        if availableColors.isEmpty {
            availableColors.append(tuneColorForMesh(fallbackSeed, saturationMin: 0.62,
                                                    saturationBoost: 1.08, valueTarget: 0.75,
                                                    valueMin: 0.38, valueMax: 0.9))
        }
        return availableColors
    }

    static func isColorVibrant(_ color: Color) -> Bool {
        let hsv = OTFullColorMath.hsv(color)
        return hsv.s > 0.25 && hsv.v > 0.2 && hsv.v < 0.82
    }

    static func enhanceColorVividness(_ color: Color, saturationFactor: Double = 1.4) -> Color {
        var hsv = OTFullColorMath.hsv(color)
        hsv.s = min(hsv.s * saturationFactor, 1.0)
        hsv.s = max(hsv.s, 0.55)
        hsv.v = min(max(hsv.v * 1.02, 0.32), 0.88)
        return OTFullColorMath.color(h: hsv.h, s: hsv.s, v: hsv.v)
    }

    static func darkenIfTooBright(_ color: Color, maxAllowedBrightness: Double = 0.78) -> Color {
        var hsv = OTFullColorMath.hsv(color)
        if hsv.v > maxAllowedBrightness {
            hsv.v = maxAllowedBrightness
            return OTFullColorMath.color(h: hsv.h, s: hsv.s, v: hsv.v)
        }
        return color
    }

    static func calculateColorWeight(_ swatch: OTPaletteSwatchFull?) -> Double {
        guard let swatch else { return 0 }
        let population = Double(swatch.population)
        let hsv = OTFullColorMath.hsv(swatch.color)
        let populationWeight = population * 2 // Double dominance weight
        let vibrancyBonus = (hsv.s > 0.3 && hsv.v > 0.3) ? 1.5 : 1.0
        return populationWeight * vibrancyBonus * (hsv.s + hsv.v) / 2
    }

    static func isSimilarColor(_ color1: Color?, _ color2: Color?) -> Bool {
        guard let color1, let color2 else { return false }
        let hsv1 = OTFullColorMath.hsv(color1)
        let hsv2 = OTFullColorMath.hsv(color2)
        let hueDiffRaw = abs(hsv1.h - hsv2.h)
        let hueDiff = min(hueDiffRaw, 360 - hueDiffRaw)
        if hueDiff < 12 && abs(hsv1.s - hsv2.s) < 0.12 && abs(hsv1.v - hsv2.v) < 0.12 { return true }
        let threshold = 28
        let a = OTFullColorMath.components(color1), b = OTFullColorMath.components(color2)
        return abs(Int(a.r * 255) - Int(b.r * 255)) < threshold
            && abs(Int(a.g * 255) - Int(b.g * 255)) < threshold
            && abs(Int(a.b * 255) - Int(b.b * 255)) < threshold
    }

    static func isSimilarToAny(_ color: Color, _ colors: [Color]) -> Bool {
        colors.contains { isSimilarColor(color, $0) }
    }

    /// RGB-multiply darken (distinct from PlayerBackgroundColorUtils HSV one).
    static func darkenColor(_ color: Color, factor: Double) -> Color {
        let v = OTFullColorMath.components(color)
        return Color(red: max(v.r * factor, 0), green: max(v.g * factor, 0),
                     blue: max(v.b * factor, 0), opacity: v.a)
    }

    static func hueShift(_ color: Color, degrees: Double) -> Color {
        var hsv = OTFullColorMath.hsv(color)
        hsv.h = ((hsv.h + degrees).truncatingRemainder(dividingBy: 360) + 360)
            .truncatingRemainder(dividingBy: 360)
        return OTFullColorMath.color(h: hsv.h, s: hsv.s, v: hsv.v)
    }

    static func tuneColorForMesh(_ color: Color, saturationMin: Double, saturationBoost: Double,
                                 valueTarget: Double, valueMin: Double, valueMax: Double) -> Color {
        var hsv = OTFullColorMath.hsv(color)
        hsv.s = min(max(max(hsv.s, saturationMin) * saturationBoost, 0), 1)
        hsv.v = min(max(hsv.v * 0.85 + valueTarget * 0.15, valueMin), valueMax)
        return OTFullColorMath.color(h: hsv.h, s: hsv.s, v: hsv.v)
    }

    static func isNearGray(_ color: Color) -> Bool {
        let hsv = OTFullColorMath.hsv(color)
        return hsv.s < 0.08 || hsv.v < 0.08
    }
}

// MARK: - ui/theme/PlayerSliderColors.kt (125 lines)
// Material3 SliderColors -> plain struct; unspecified SliderDefaults roles
// (disabled*, inactiveTick where not passed) keep Material defaults noted
// per factory. Existing OTSliderStyle is a different type, not reused.

struct OTPlayerSliderColorsFull: Equatable {
    var activeTrackColor: Color
    var activeTickColor: Color
    var thumbColor: Color
    var inactiveTrackColor: Color
    var inactiveTickColor: Color

    enum Config {
        static let inactiveTrackAlpha = 0.15
        static let thickInactiveTrackAlpha = 0.2
        static let simpleActiveTrackAlpha = 0.8
        static let simpleInactiveTrackAlpha = 0.1
        static let inactiveTickAlpha = 0.2
        static let defaultActiveColor = OTFullColorMath.hex(0xFF1976D2)
        static var defaultInactiveColor: Color { Color.white.opacity(inactiveTrackAlpha) }
    }

    static func getSliderColors(activeColor: Color, inactiveAlpha: Double = 0.15) -> OTPlayerSliderColorsFull {
        OTPlayerSliderColorsFull(
            activeTrackColor: activeColor,
            activeTickColor: activeColor,
            thumbColor: activeColor,
            inactiveTrackColor: Color.white.opacity(inactiveAlpha),
            inactiveTickColor: Color.white.opacity(Config.inactiveTickAlpha))
    }

    static func standardSliderColors(buttonColor: Color) -> OTPlayerSliderColorsFull {
        getSliderColors(activeColor: buttonColor, inactiveAlpha: Config.inactiveTrackAlpha)
    }

    static func wavySliderColors(buttonColor: Color) -> OTPlayerSliderColorsFull {
        OTPlayerSliderColorsFull(
            activeTrackColor: buttonColor,
            activeTickColor: buttonColor,
            thumbColor: .clear,
            inactiveTrackColor: Color.white.opacity(Config.inactiveTrackAlpha),
            inactiveTickColor: Color.white.opacity(Config.inactiveTickAlpha))
    }

    static func thickSliderColors(buttonColor: Color) -> OTPlayerSliderColorsFull {
        getSliderColors(activeColor: buttonColor, inactiveAlpha: Config.thickInactiveTrackAlpha)
    }

    static func circularSliderColors(buttonColor: Color) -> OTPlayerSliderColorsFull {
        OTPlayerSliderColorsFull(
            activeTrackColor: buttonColor,
            activeTickColor: buttonColor,
            thumbColor: buttonColor,
            inactiveTrackColor: Color.white.opacity(Config.inactiveTrackAlpha),
            inactiveTickColor: Color.white.opacity(Config.inactiveTickAlpha))
    }

    static func simpleSliderColors(buttonColor: Color) -> OTPlayerSliderColorsFull {
        OTPlayerSliderColorsFull(
            activeTrackColor: buttonColor.opacity(Config.simpleActiveTrackAlpha),
            activeTickColor: buttonColor.opacity(Config.simpleActiveTrackAlpha),
            thumbColor: .clear,
            inactiveTrackColor: Color.white.opacity(Config.simpleInactiveTrackAlpha),
            inactiveTickColor: Color.white.opacity(Config.simpleInactiveTrackAlpha))
    }
}

// MARK: - ui/utils/AppBar.kt (135 lines)
// TopAppBarState/ScrollBehavior (nested-scroll) -> ObservableObject state
// fed from SwiftUI scroll offset; isPinned = true as in Kotlin.

final class OTAppBarStateFull: ObservableObject {
    @Published var heightOffset: Double = 0
    @Published var contentOffset: Double = 0
    /// TopAppBarState.heightOffsetLimit (negative collapse range, set by bar height).
    var heightOffsetLimit: Double = 0
    init(heightOffsetLimit: Double = 0) { self.heightOffsetLimit = heightOffsetLimit }

    /// Kotlin suspend TopAppBarState.resetHeightOffset(): animate to 0.
    func resetHeightOffset() {
        if heightOffset != 0 {
            withAnimation(.spring(response: 0.45, dampingFraction: 1.0)) { heightOffset = 0 }
        }
    }
}

final class OTAppBarScrollBehaviorFull: ObservableObject {
    let state: OTAppBarStateFull
    let canScroll: () -> Bool
    let isPinned = true
    // snapAnimationSpec = spring(stiffness = Spring.StiffnessMediumLow);
    // flingAnimationSpec = rememberSplineBasedDecay() — SwiftUI ScrollView
    // owns fling/decay, so only the snap spring is represented.
    let snapAnimation: Animation = .spring(response: 0.5, dampingFraction: 1.0)

    init(state: OTAppBarStateFull = OTAppBarStateFull(), canScroll: @escaping () -> Bool = { true }) {
        self.state = state
        self.canScroll = canScroll
    }

    /// NestedScrollConnection.onPostScroll(consumed, available, source):
    /// returns Offset.Zero always. Call with per-frame scroll deltas.
    @discardableResult
    func onPostScroll(consumedY: Double, availableY: Double) -> Double {
        if !canScroll() { return 0 }
        state.contentOffset += consumedY
        if state.heightOffset == 0 || state.heightOffset == state.heightOffsetLimit {
            if consumedY == 0 && availableY > 0 {
                // Reset total content offset when scrolling all the way down.
                state.contentOffset = 0
            }
        }
        state.heightOffset = min(max(state.heightOffset + consumedY, state.heightOffsetLimit), 0)
        return 0
    }
}

/// Kotlin appBarScrollBehavior(state, canScroll, snap, fling) factory.
func otAppBarScrollBehaviorFull(state: OTAppBarStateFull = OTAppBarStateFull(),
                                canScroll: @escaping () -> Bool = { true }) -> OTAppBarScrollBehaviorFull {
    OTAppBarScrollBehaviorFull(state: state, canScroll: canScroll)
}

/// Kotlin TopAppBarColors from transparentTopAppBarColors(contentColor).
struct OTAppBarColorsFull: Equatable {
    var containerColor: Color
    var scrolledContainerColor: Color
    var titleContentColor: Color
    var navigationIconContentColor: Color
    var actionIconContentColor: Color

    static func transparent(contentColor: Color) -> OTAppBarColorsFull {
        OTAppBarColorsFull(containerColor: .clear, scrolledContainerColor: .clear,
                           titleContentColor: contentColor,
                           navigationIconContentColor: contentColor,
                           actionIconContentColor: contentColor)
    }
}

/// Kotlin appBarContentColor() = MaterialTheme.colorScheme.onSurface.
/// SwiftUI: read @Environment(\.otFullColorScheme).onSurface, or this helper.
func otAppBarContentColorFull(_ scheme: OTFullColorScheme) -> Color { scheme.onSurface }

/// Kotlin Modifier.appBarScrim(): verticalGradient Black .45 -> .18 @0.6 ->
/// Transparent, drawn under bar content.
struct OTAppBarScrimModifierFull: ViewModifier {
    func body(content: Content) -> some View {
        content.background(
            LinearGradient(stops: [
                .init(color: .black.opacity(0.45), location: 0),
                .init(color: .black.opacity(0.18), location: 0.6),
                .init(color: .clear, location: 1),
            ], startPoint: .top, endPoint: .bottom))
    }
}
extension View {
    func otAppBarScrimFull() -> some View { modifier(OTAppBarScrimModifierFull()) }
}

/// Transparent top app bar view using OTAppBarColorsFull + scrim.
struct OTAppBarViewFull<Title: View, Navigation: View, Actions: View>: View {
    var colors: OTAppBarColorsFull
    var applyScrim: Bool = true
    @ViewBuilder var title: () -> Title
    @ViewBuilder var navigation: () -> Navigation
    @ViewBuilder var actions: () -> Actions
    var body: some View {
        HStack(spacing: 8) {
            navigation().foregroundStyle(colors.navigationIconContentColor)
            title().foregroundStyle(colors.titleContentColor)
            Spacer()
            actions().foregroundStyle(colors.actionIconContentColor)
        }
        .padding(.horizontal, 16)
        .frame(height: 64)
        .background(colors.containerColor)
        .background {
            if applyScrim {
                LinearGradient(stops: [
                    .init(color: .black.opacity(0.45), location: 0),
                    .init(color: .black.opacity(0.18), location: 0.6),
                    .init(color: .clear, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

// MARK: - ui/utils/FadingEdge.kt (149 lines)
// graphicsLayer(alpha=0.99) + drawWithContent DstIn gradients -> SwiftUI mask
// with the same gradient stops. Note Kotlin left/right gradients are
// reversed vs top/bottom (left: Black->Transparent from x=0, right:
// Transparent->Black ending at width) — preserved as written; in mask terms
// both fade the named edge. Horizontal/vertical overloads included.

struct OTFadingEdgeModifierFull: ViewModifier {
    var left: CGFloat?
    var top: CGFloat?
    var right: CGFloat?
    var bottom: CGFloat?

    func body(content: Content) -> some View {
        content.mask(maskContent)
    }

    @ViewBuilder private var maskContent: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let top {
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: top)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .blendMode(.destinationOut)
                }
                if let bottom {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: bottom)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .blendMode(.destinationOut)
                }
                if let left {
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: left)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .blendMode(.destinationOut)
                }
                if let right {
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: right)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .blendMode(.destinationOut)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .compositingGroup()
        }
    }
}

struct OTSmoothFadingEdgeModifierFull: ViewModifier {
    var top: CGFloat?
    var bottom: CGFloat?

    func body(content: Content) -> some View {
        content.mask(maskContent)
    }

    @ViewBuilder private var maskContent: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let top {
                    LinearGradient(stops: [
                        .init(color: .black, location: 0.0),
                        .init(color: .black.opacity(0.85), location: 0.3),
                        .init(color: .black.opacity(0.6), location: 0.5),
                        .init(color: .black.opacity(0.3), location: 0.7),
                        .init(color: .black.opacity(0.1), location: 0.85),
                        .init(color: .clear, location: 1.0),
                    ], startPoint: .top, endPoint: .bottom)
                    .frame(height: top)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .blendMode(.destinationOut)
                }
                if let bottom {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black.opacity(0.1), location: 0.15),
                        .init(color: .black.opacity(0.3), location: 0.3),
                        .init(color: .black.opacity(0.6), location: 0.5),
                        .init(color: .black.opacity(0.85), location: 0.7),
                        .init(color: .black, location: 1.0),
                    ], startPoint: .top, endPoint: .bottom)
                    .frame(height: bottom)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .blendMode(.destinationOut)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .compositingGroup()
        }
    }
}

extension View {
    func otFadingEdgeFull(left: CGFloat? = nil, top: CGFloat? = nil,
                          right: CGFloat? = nil, bottom: CGFloat? = nil) -> some View {
        modifier(OTFadingEdgeModifierFull(left: left, top: top, right: right, bottom: bottom))
    }
    func otFadingEdgeFull(horizontal: CGFloat? = nil, vertical: CGFloat? = nil) -> some View {
        otFadingEdgeFull(left: horizontal, top: vertical, right: horizontal, bottom: vertical)
    }
    func otSmoothFadingEdgeFull(top: CGFloat? = nil, bottom: CGFloat? = nil) -> some View {
        modifier(OTSmoothFadingEdgeModifierFull(top: top, bottom: bottom))
    }
    func otSmoothFadingEdgeFull(vertical: CGFloat) -> some View {
        otSmoothFadingEdgeFull(top: vertical, bottom: vertical)
    }
}

// MARK: - ui/utils/ItemWrapper.kt (23 lines)
// mutableStateOf(true) selection flag -> @Published, default true.

final class OTItemWrapperFull<T>: ObservableObject {
    let item: T
    @Published var isSelected: Bool = true
    init(_ item: T) { self.item = item }
}
extension OTItemWrapperFull: Identifiable where T: Identifiable {
    var id: T.ID { item.id }
}

// MARK: - ui/utils/KeyUtils.kt (57 lines)
// AtomicLong counter -> NSLock-guarded counter, same key formats.

enum OTKeyUtilsFull {
    private static let lock = NSLock()
    private static var counter: Int64 = 0
    private static func incrementAndGet() -> Int64 {
        lock.lock(); defer { lock.unlock() }
        counter += 1
        return counter
    }

    static func generateUniqueKey(baseId: String, prefix: String = "") -> String {
        let uniqueId = incrementAndGet()
        return prefix.isEmpty ? "\(baseId)_\(uniqueId)" : "\(prefix)_\(baseId)_\(uniqueId)"
    }

    static func generateIndexedKey(baseId: String, index: Int, prefix: String = "") -> String {
        let uniqueId = incrementAndGet()
        return prefix.isEmpty ? "\(baseId)_\(index)_\(uniqueId)"
            : "\(prefix)_\(baseId)_\(index)_\(uniqueId)"
    }

    static func generateTimestampKey(baseId: String, prefix: String = "") -> String {
        let timestamp = Int64(Date().timeIntervalSince1970 * 1000)
        let uniqueId = incrementAndGet()
        return prefix.isEmpty ? "\(baseId)_\(timestamp)_\(uniqueId)"
            : "\(prefix)_\(baseId)_\(timestamp)_\(uniqueId)"
    }
}

// MARK: - ui/utils/LazyGridSnapLayoutInfoProvider.kt (74 lines)
// SnapLayoutInfoProvider over LazyGridState.layoutInfo. SwiftUI has
// scrollTargetBehavior(.paging/.viewAligned) on iOS 17, but the exact
// offset math is ported for custom ScrollView snapping.

struct OTGridItemInfoFull: Equatable {
    var offsetX: Double
    var offsetY: Double
    var width: Double
    var height: Double
}

struct OTGridLayoutInfoFull: Equatable {
    var visibleItemsInfo: [OTGridItemInfoFull]
    var viewportWidth: Double
    var viewportHeight: Double
    var beforeContentPadding: Double
    var afterContentPadding: Double
    var isVerticalOrientation: Bool

    /// Kotlin private val singleAxisViewportSize.
    var singleAxisViewportSize: Double { isVerticalOrientation ? viewportHeight : viewportWidth }
}

struct OTLazyGridSnapProviderFull {
    var layoutInfo: () -> OTGridLayoutInfoFull
    var positionInLayout: (Double, Double) -> Double = { layoutSize, itemSize in
        layoutSize / 2 - itemSize / 2
    }

    func calculateApproachOffset(velocity: Double, decayOffset: Double) -> Double { 0 }

    func calculateSnapOffset(velocity: Double) -> Double {
        let bounds = calculateSnappingOffsetBounds()
        if velocity < 0 { return bounds.lowerBound }
        if velocity > 0 { return bounds.upperBound }
        return 0
    }

    func calculateSnappingOffsetBounds() -> ClosedRange<Double> {
        var lowerBoundOffset = -Double.infinity
        var upperBoundOffset = Double.infinity
        let info = layoutInfo()
        for item in info.visibleItemsInfo {
            let offset = Self.calculateDistanceToDesiredSnapPosition(
                layoutInfo: info, item: item, positionInLayout: positionInLayout)
            if offset <= 0 && offset > lowerBoundOffset { lowerBoundOffset = offset }
            if offset >= 0 && offset < upperBoundOffset { upperBoundOffset = offset }
        }
        // Kotlin ClosedFloatingPointRange may be -inf..inf when empty;
        // ClosedRange requires lower <= upper, which holds here.
        return lowerBoundOffset...upperBoundOffset
    }

    static func calculateDistanceToDesiredSnapPosition(
        layoutInfo: OTGridLayoutInfoFull, item: OTGridItemInfoFull,
        positionInLayout: (Double, Double) -> Double) -> Double {
        let containerSize = layoutInfo.singleAxisViewportSize
            - layoutInfo.beforeContentPadding - layoutInfo.afterContentPadding
        let desiredDistance = positionInLayout(containerSize, item.width)
        let itemCurrentPosition = item.offsetX
        return itemCurrentPosition - desiredDistance
    }
}

// MARK: - ui/utils/NavControllerUtils.kt (22 lines)
// NavController.backToMain(): pop while previous entry exists and current
// route not in Screens.MainScreens (Home, Search, MoodAndGenres, Library).

enum OTNavControllerUtilsFull {
    static let mainRoutes = ["home", "search", "mood_and_genres", "library"]

    /// Route-stack version (exact Kotlin loop).
    static func backToMain(routes: inout [String]) {
        while routes.count > 1, let current = routes.last, !mainRoutes.contains(current) {
            routes.removeLast()
        }
    }

    /// NavigationStack/NavigationPath version: path holds pushed routes
    /// above the main root, so popping to main clears it. currentRoute is
    /// the visible route; if already a main route nothing is popped.
    static func backToMain(path: inout NavigationPath, currentRoute: String?) {
        if let currentRoute, mainRoutes.contains(currentRoute) { return }
        if !path.isEmpty { path.removeLast(path.count) }
    }
}

// MARK: - ui/utils/ResponsiveLayoutUtils.kt (42 lines)

enum OTResponsiveLayoutUtilsFull {
    static func calculateScaledItemHeight(baseHeight: CGFloat, fontScale: Double) -> CGFloat {
        let effectiveScale = max(fontScale, 1)
        return baseHeight * CGFloat(effectiveScale)
    }

    static func calculateAdaptiveColumns(availableWidth: CGFloat, minColumnWidth: CGFloat = 88,
                                         minColumns: Int = 2, maxColumns: Int = 6,
                                         explicitColumns: Int? = nil) -> Int {
        if let explicitColumns { return explicitColumns }
        return min(max(Int(availableWidth / minColumnWidth), minColumns), maxColumns)
    }

    static func isNarrowOrLargeFont(screenWidthDp: Int, fontScale: Double) -> Bool {
        screenWidthDp < 360 || fontScale > 1.25
    }

    static func calculateControlButtonSize(availableWidth: CGFloat, minSize: CGFloat = 48,
                                           maxSize: CGFloat = 80) -> CGFloat {
        let effectiveMin = min(minSize, maxSize)
        let effectiveMax = max(minSize, maxSize)
        return min(max(availableWidth / 6, effectiveMin), effectiveMax)
    }
}

// MARK: - ui/utils/ScrollUtils.kt (82 lines)
// LazyListState/LazyGridState/ScrollState.isScrollingUp() with snapshotFlow
// -> tracker objects fed by scroll callbacks (SwiftUI iOS 17 has no
// firstVisibleItemIndex; callers report index/offset or content offset).
// Initial value true, same comparison logic in all three variants.

final class OTScrollDirectionTrackerFull: ObservableObject {
    @Published private(set) var isScrollingUp: Bool = true
    private var previousIndex: Int
    private var previousScrollOffset: Int

    /// LazyListState / LazyGridState variant (identical Kotlin bodies).
    init(firstVisibleItemIndex: Int = 0, firstVisibleItemScrollOffset: Int = 0) {
        previousIndex = firstVisibleItemIndex
        previousScrollOffset = firstVisibleItemScrollOffset
    }

    func update(currentIndex: Int, currentOffset: Int) {
        if previousIndex != currentIndex {
            isScrollingUp = previousIndex > currentIndex
            previousIndex = currentIndex
            previousScrollOffset = currentOffset
        } else if previousScrollOffset != currentOffset {
            isScrollingUp = previousScrollOffset > currentOffset
            previousScrollOffset = currentOffset
        }
    }

    /// ScrollState variant: single value stream.
    func update(scrollValue: Int) {
        if previousScrollOffset != scrollValue {
            isScrollingUp = previousScrollOffset > scrollValue
            previousScrollOffset = scrollValue
        }
    }
}

// MARK: - ui/utils/ShowMediaInfo.kt (377 lines)
// Data sources (YouTube.getMediaInfo, LocalDatabase song/format flows,
// LocalPlayerConnection volume) are injected as async loaders/values;
// field order, labels, icons (SF Symbol equivalents), spacing and the
// copy-on-tap + "Copied" toast behaviour match Kotlin. R.string values are
// the English resources: details/song_title/song_artists/media_id/mime_type/
// codecs/bitrate/sample_rate/volume/file_size/information/artists/
// description/subscribers/views/likes/dislikes/unknown/copied.

/// Kotlin db.entities.Song fields used here (title, artists[].name, id).
struct OTMediaInfoSongFull: Equatable {
    var id: String
    var title: String?
    var artistNames: [String]?
}

/// Kotlin db.entities.FormatEntity fields used here.
struct OTMediaInfoFormatFull: Equatable {
    var itag: Int?
    var mimeType: String?
    var codecs: String?
    var bitrate: Int?
    var sampleRate: Int?
    var contentLength: Int64?
}

struct OTShowMediaInfoViewFull: View {
    var videoId: String
    var loadInfo: (String) async -> OTMediaInfo?
    var loadSong: (String) async -> OTMediaInfoSongFull?
    var loadFormat: (String) async -> OTMediaInfoFormatFull?
    /// playerConnection?.player?.volume (0...1), nil if no connection.
    var playerVolume: Double? = nil

    @Environment(\.otFullColorScheme) private var scheme
    @State private var info: OTMediaInfo?
    @State private var song: OTMediaInfoSongFull?
    @State private var currentFormat: OTMediaInfoFormatFull?
    @State private var showCopiedToast = false

    var body: some View {
        Group {
            if videoId.trimmingCharacters(in: .whitespaces).isEmpty {
                EmptyView() // Kotlin: if (videoId.isBlank()) return
            } else {
                content
            }
        }
        .task(id: videoId) { info = await loadInfo(videoId) }
        .task(id: videoId) { song = await loadSong(videoId) }
        .task(id: videoId) { currentFormat = await loadFormat(videoId) }
        .overlay(alignment: .bottom) {
            if showCopiedToast {
                Text("Copied")
                    .otFullTextStyle(OTFullTypography.app.labelLarge)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(scheme.inverseSurface)
                    .foregroundStyle(scheme.inverseOnSurface)
                    .clipShape(Capsule())
                    .padding(.bottom, 32)
                    .transition(.opacity)
            }
        }
    }

    private func copy(_ text: String) {
        UIPasteboard.general.string = text
        withAnimation { showCopiedToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation { showCopiedToast = false }
        }
    }

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let song {
                    OTMediaInfoSectionTitleFull(icon: "info.circle", title: "Details")
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(detailRows(song: song), id: \.label) { row in
                            OTMediaInfoMediaRowFull(icon: row.icon, label: row.label,
                                                    value: row.value ?? "Unknown") {
                                copy(row.value ?? "Unknown")
                            }
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(scheme.surfaceContainerLow)
                    .clipShape(RoundedRectangle(cornerRadius: 28)) // shapes.extraLarge (default)
                    .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
                }

                Spacer().frame(height: 24)
                OTMediaInfoSectionTitleFull(icon: "doc.text", title: "Information")

                if let info {
                    if song == nil {
                        OTMediaInfoInfoBlockFull(icon: "music.note", label: "", text: info.title ?? "")
                    }
                    OTMediaInfoInfoBlockFull(icon: "person", label: "Artists", text: info.author ?? "")
                    OTMediaInfoInfoBlockFull(icon: "doc.text", label: "Description",
                                             text: info.description ?? "")
                    HStack {
                        OTMediaInfoStatColumnFull(icon: "person.2", label: "Subscribers",
                                                  value: info.subscribers ?? "")
                        Spacer()
                        OTMediaInfoStatColumnFull(icon: "eye", label: "Views",
                                                  value: info.viewCount.map { OTStringUtilsFull.numberFormatter($0) } ?? "")
                        Spacer()
                        OTMediaInfoStatColumnFull(icon: "hand.thumbsup", label: "Likes",
                                                  value: info.like.map { OTStringUtilsFull.numberFormatter($0) } ?? "")
                        Spacer()
                        OTMediaInfoStatColumnFull(icon: "hand.thumbsdown", label: "Dislikes",
                                                  value: info.dislike.map { OTStringUtilsFull.numberFormatter($0) } ?? "")
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(scheme.surfaceContainerLow)
                    .clipShape(RoundedRectangle(cornerRadius: 28))
                    .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
                    .padding(.vertical, 12)
                } else {
                    // ShimmerHost { Row(Center, padding 24) { TextPlaceholder() } }
                    HStack {
                        Spacer()
                        RoundedRectangle(cornerRadius: 6)
                            .fill(scheme.surfaceContainerHigh)
                            .frame(width: 180, height: 20)
                            .opacity(0.6)
                        Spacer()
                    }
                    .padding(24)
                }
            }
            .padding(.horizontal, 16)
        }
        .background(scheme.background)
    }

    private struct DetailRow { var icon: String; var label: String; var value: String? }

    private func detailRows(song: OTMediaInfoSongFull) -> [DetailRow] {
        var rows = [
            DetailRow(icon: "music.note", label: "Song title", value: song.title),
            DetailRow(icon: "person", label: "Song artists",
                      value: song.artistNames?.joined(separator: ", ")),
            DetailRow(icon: "tag", label: "Media ID", value: song.id),
        ]
        if let f = currentFormat {
            rows += [
                DetailRow(icon: "chevron.left.forwardslash.chevron.right", label: "Itag",
                          value: f.itag.map(String.init)),
                DetailRow(icon: "memorychip", label: "Mime type", value: f.mimeType),
                DetailRow(icon: "slider.horizontal.3", label: "Codecs", value: f.codecs),
                DetailRow(icon: "waveform", label: "Bitrate",
                          value: f.bitrate.map { "\($0 / 1000) Kbps" }),
                DetailRow(icon: "slider.horizontal.below.rectangle", label: "Sample rate",
                          value: f.sampleRate.map { "\($0) Hz" }),
                DetailRow(icon: "speaker.wave.2", label: "Volume",
                          value: playerVolume.map { "\(Int($0 * 100))%" } ?? "null%"), // Kotlin prints "null%" when no connection
                DetailRow(icon: "folder", label: "File size",
                          value: f.contentLength.map { OTStringUtilsFull.formatShortFileSize($0) }),
            ]
        }
        return rows
    }
}

struct OTMediaInfoSectionTitleFull: View {
    var icon: String
    var title: String
    @Environment(\.otFullColorScheme) private var scheme
    var body: some View {
        HStack(spacing: 8) {
            Spacer()
            Image(systemName: icon).foregroundStyle(scheme.primary)
            Text(title).otFullTextStyle(OTFullTypography.app.titleMedium)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }
}

struct OTMediaInfoMediaRowFull: View {
    var icon: String
    var label: String
    var value: String
    var onClick: () -> Void
    @Environment(\.otFullColorScheme) private var scheme
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(scheme.onSurfaceVariant)
                Text(label).otFullTextStyle(OTFullTypography.app.labelMedium)
            }
            Text(value)
                .otFullTextStyle(OTFullTypography.app.titleMedium)
                .padding(.leading, 24)
                .padding(.top, 4)
                .onTapGesture(perform: onClick) // indication = null
        }
        .padding(.vertical, 6)
    }
}

struct OTMediaInfoInfoBlockFull: View {
    var icon: String
    var label: String
    var text: String
    @Environment(\.otFullColorScheme) private var scheme
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundStyle(scheme.primary)
                if !label.isEmpty {
                    Text(label).otFullTextStyle(OTFullTypography.app.labelMedium)
                }
            }
            Text(text)
                .otFullTextStyle(OTFullTypography.app.titleMedium)
                .foregroundStyle(scheme.onBackground)
                .padding(.leading, 28)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
    }
}

struct OTMediaInfoStatColumnFull: View {
    var icon: String
    var label: String
    var value: String
    @Environment(\.otFullColorScheme) private var scheme
    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: icon).foregroundStyle(scheme.primary)
            Spacer().frame(height: 6)
            Text(label).otFullTextStyle(OTFullTypography.app.labelMedium)
            Spacer().frame(height: 4)
            Text(value).otFullTextStyle(OTFullTypography.app.titleSmall)
        }
    }
}

// MARK: - ui/utils/StackBlurTransformation.kt (271 lines)
// Coil Transformation -> UIImage transform; exact stack-blur algorithm
// (horizontal then vertical pass, triangular kernel, dv division table),
// radius coerced 1...60, downscale factor 0.25, min dimension 16.

struct OTStackBlurTransformationFull {
    var radius: Int = 25
    var scale: Double = 0.25

    /// Kotlin cacheKey = "${javaClass.name}-$radius-$scale".
    var cacheKey: String { "OTStackBlurTransformationFull-\(radius)-\(scale)" }

    func transform(_ input: UIImage) -> UIImage? {
        guard let cg = input.cgImage else { return nil }
        let clampedRadius = min(max(radius, 1), 60)
        let scaledWidth = max(16, Int(Double(cg.width) * scale))
        let scaledHeight = max(16, Int(Double(cg.height) * scale))
        guard var pixels = Self.rgbaBuffer(cg, width: scaledWidth, height: scaledHeight) else { return nil }
        Self.stackBlurInPlace(pixels: &pixels, width: scaledWidth, height: scaledHeight,
                              radius: clampedRadius)
        return Self.image(from: pixels, width: scaledWidth, height: scaledHeight)
    }

    private static func rgbaBuffer(_ cg: CGImage, width: Int, height: Int) -> [UInt8]? {
        var raw = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(data: &raw, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high // createScaledBitmap(filter = true)
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        return raw
    }

    private static func image(from pixels: [UInt8], width: Int, height: Int) -> UIImage? {
        var copy = pixels
        guard let ctx = CGContext(data: &copy, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let cg = ctx.makeImage() else { return nil }
        return UIImage(cgImage: cg)
    }

    // pix[] holds ARGB ints in Kotlin; here RGBA bytes, alpha preserved.
    private static func stackBlurInPlace(pixels: inout [UInt8], width w: Int, height h: Int, radius: Int) {
        func px(_ i: Int) -> (r: Int, g: Int, b: Int) {
            (Int(pixels[i * 4]), Int(pixels[i * 4 + 1]), Int(pixels[i * 4 + 2]))
        }
        let wm = w - 1
        let hm = h - 1
        let wh = w * h
        let div = radius + radius + 1
        var r = [Int](repeating: 0, count: wh)
        var g = [Int](repeating: 0, count: wh)
        var b = [Int](repeating: 0, count: wh)
        var rsum = 0, gsum = 0, bsum = 0
        var x = 0, y = 0, i = 0, p = 0, yp = 0, yi = 0, yw = 0
        var vmin = [Int](repeating: 0, count: max(w, h))
        var divsum = (div + 1) >> 1
        divsum *= divsum
        var dv = [Int](repeating: 0, count: 256 * divsum)
        i = 0
        while i < 256 * divsum { dv[i] = i / divsum; i += 1 }
        yi = 0
        yw = 0
        var stack = [[Int]](repeating: [0, 0, 0], count: div)
        var stackpointer = 0, stackstart = 0, rbs = 0
        let r1 = radius + 1
        var routsum = 0, goutsum = 0, boutsum = 0
        var rinsum = 0, ginsum = 0, binsum = 0

        y = 0
        while y < h {
            bsum = 0; gsum = 0; rsum = 0
            boutsum = 0; goutsum = 0; routsum = 0
            binsum = 0; ginsum = 0; rinsum = 0
            i = -radius
            while i <= radius {
                let c = px(yi + min(wm, max(i, 0)))
                stack[i + radius] = [c.r, c.g, c.b]
                rbs = r1 - abs(i)
                rsum += c.r * rbs; gsum += c.g * rbs; bsum += c.b * rbs
                if i > 0 { rinsum += c.r; ginsum += c.g; binsum += c.b }
                else { routsum += c.r; goutsum += c.g; boutsum += c.b }
                i += 1
            }
            stackpointer = radius
            x = 0
            while x < w {
                r[yi] = dv[rsum]; g[yi] = dv[gsum]; b[yi] = dv[bsum]
                rsum -= routsum; gsum -= goutsum; bsum -= boutsum
                stackstart = stackpointer - radius + div
                var sir = stack[stackstart % div]
                routsum -= sir[0]; goutsum -= sir[1]; boutsum -= sir[2]
                if y == 0 { vmin[x] = min(x + radius + 1, wm) }
                p = yw + vmin[x]
                let c = px(p)
                sir = [c.r, c.g, c.b]
                stack[stackstart % div] = sir
                rinsum += sir[0]; ginsum += sir[1]; binsum += sir[2]
                rsum += rinsum; gsum += ginsum; bsum += binsum
                stackpointer = (stackpointer + 1) % div
                sir = stack[stackpointer % div]
                routsum += sir[0]; goutsum += sir[1]; boutsum += sir[2]
                rinsum -= sir[0]; ginsum -= sir[1]; binsum -= sir[2]
                yi += 1
                x += 1
            }
            yw += w
            y += 1
        }

        x = 0
        while x < w {
            bsum = 0; gsum = 0; rsum = 0
            boutsum = 0; goutsum = 0; routsum = 0
            binsum = 0; ginsum = 0; rinsum = 0
            yp = -radius * w
            i = -radius
            while i <= radius {
                yi = max(0, yp) + x
                stack[i + radius] = [r[yi], g[yi], b[yi]]
                rbs = r1 - abs(i)
                rsum += r[yi] * rbs; gsum += g[yi] * rbs; bsum += b[yi] * rbs
                if i > 0 { rinsum += r[yi]; ginsum += g[yi]; binsum += b[yi] }
                else { routsum += r[yi]; goutsum += g[yi]; boutsum += b[yi] }
                if i < hm { yp += w }
                i += 1
            }
            yi = x
            stackpointer = radius
            y = 0
            while y < h {
                // pix[yi] = (0xff000000 & pix[yi]) | dv[rsum]<<16 | dv[gsum]<<8 | dv[bsum]
                pixels[yi * 4] = UInt8(dv[rsum])
                pixels[yi * 4 + 1] = UInt8(dv[gsum])
                pixels[yi * 4 + 2] = UInt8(dv[bsum])
                rsum -= routsum; gsum -= goutsum; bsum -= boutsum
                stackstart = stackpointer - radius + div
                var sir = stack[stackstart % div]
                routsum -= sir[0]; goutsum -= sir[1]; boutsum -= sir[2]
                if x == 0 { vmin[y] = min(y + r1, hm) * w }
                p = x + vmin[y]
                sir = [r[p], g[p], b[p]]
                stack[stackstart % div] = sir
                rinsum += sir[0]; ginsum += sir[1]; binsum += sir[2]
                rsum += rinsum; gsum += ginsum; bsum += binsum
                stackpointer = (stackpointer + 1) % div
                sir = stack[stackpointer]
                routsum += sir[0]; goutsum += sir[1]; boutsum += sir[2]
                rinsum -= sir[0]; ginsum -= sir[1]; binsum -= sir[2]
                yi += w
                y += 1
            }
            x += 1
        }
    }
}

// MARK: - ui/utils/StringUtils.kt (64 lines)

enum OTStringUtilsFull {
    /// DecimalFormat("#.#") / ("#.##") / ("#,###") equivalents (half-even
    /// rounding like Java DecimalFormat default).
    private static func decimal(_ value: Double, maxFraction: Int, grouping: Bool = false) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = maxFraction
        f.usesGroupingSeparator = grouping
        f.groupingSeparator = ","
        f.decimalSeparator = "."
        f.roundingMode = .halfEven
        return f.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func formatFileSize(_ sizeBytes: Int64) -> String {
        let prefix = sizeBytes < 0 ? "-" : ""
        let absBytes = Double(sizeBytes.magnitude)
        switch absBytes {
        case ..<1024:
            return "\(prefix)\(Int64(absBytes)) B"
        case ..<(1024 * 1024):
            return "\(prefix)\(decimal(absBytes / 1024, maxFraction: 1)) KB"
        case ..<(1024 * 1024 * 1024):
            return "\(prefix)\(decimal(absBytes / (1024 * 1024), maxFraction: 1)) MB"
        case ..<Double(1024 * 1024 * 1024 * 1024):
            return "\(prefix)\(decimal(absBytes / (1024 * 1024 * 1024), maxFraction: 2)) GB"
        default:
            return "\(prefix)\(decimal(absBytes / Double(1024 * 1024 * 1024 * 1024), maxFraction: 2)) TB"
        }
    }

    /// android.text.format.Formatter.formatShortFileSize equivalent used by
    /// ShowMediaInfo (1000-based, 1 decimal / integer above 100).
    static func formatShortFileSize(_ sizeBytes: Int64) -> String {
        let units = ["B", "kB", "MB", "GB", "TB", "PB"]
        var value = Double(sizeBytes)
        var unit = 0
        while abs(value) >= 1000, unit < units.count - 1 { value /= 1000; unit += 1 }
        if unit == 0 { return "\(sizeBytes) B" }
        let text = abs(value) >= 100 ? decimal(value, maxFraction: 0)
            : decimal(value, maxFraction: 1)
        return "\(text) \(units[unit])"
    }

    static func numberFormatter(_ n: Int) -> String {
        decimal(Double(n), maxFraction: 0, grouping: true)
            .replacingOccurrences(of: ",", with: ".")
    }

    static func formatCompactCount(_ count: Int64) -> String {
        let abs = count.magnitude
        let prefix = count < 0 ? "-" : ""
        func compactOneDecimal(_ divisor: Int64) -> String {
            let value = floor(Double(abs) / (Double(divisor) / 10.0)) / 10.0
            let text = decimal(value, maxFraction: 1).replacingOccurrences(of: ",", with: ".")
            return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
        }
        switch abs {
        case ..<1_000: return "\(count)"
        case ..<10_000: return prefix + compactOneDecimal(1_000) + "K"
        case ..<1_000_000: return prefix + "\(abs / 1_000)K"
        case ..<10_000_000: return prefix + compactOneDecimal(1_000_000) + "M"
        case ..<1_000_000_000: return prefix + "\(abs / 1_000_000)M"
        case ..<10_000_000_000: return prefix + compactOneDecimal(1_000_000_000) + "B"
        default: return prefix + "\(abs / 1_000_000_000)B"
        }
    }
}

// MARK: - ui/utils/YouTubeUtils.kt (74 lines)

enum OTYtimgResizePolicyFull {
    case preserveOriginal
    case matchSourceAspect
    case allowAnyAspect
}

enum OTYouTubeUtilsFull {
    static let playerArtworkHighResPx = 1080

    static func resize(_ url: String, width: Int? = nil, height: Int? = nil,
                       ytimgResizePolicy: OTYtimgResizePolicyFull = .allowAnyAspect) -> String {
        _ = ytimgResizePolicy // Kotlin parameter is accepted but unused in body
        if width == nil && height == nil { return url }

        // Support for various Google CDN domains (lh3-6, yt3, etc.)
        let isGoogleCdn = url.contains("googleusercontent.com") || url.contains("ggpht.com")
        let isYtimg = url.contains("i.ytimg.com")

        if isGoogleCdn {
            let w = width ?? height!
            let h = height ?? width!

            // Handle wNNN-hNNN pattern often used in path segments
            if url.range(of: #"w\d+-h\d+"#, options: .regularExpression) != nil {
                return url.replacingOccurrences(of: #"w\d+-h\d+"#, with: "w\(w)-h\(h)",
                                                options: .regularExpression)
            }
            // Handle =wNNN-hNNN query-param style
            if url.range(of: #"=w(\d+)-h(\d+)"#, options: .regularExpression) != nil {
                let head = url.components(separatedBy: "=w")[0]
                return "\(head)=w\(w)-h\(h)-p-l90-rj"
            }
            // Handle =sNNN (square) style used by yt3.ggpht.com
            if url.range(of: #"^https://yt3\.ggpht\.com/.*=s(\d+)$"#, options: .regularExpression) != nil {
                let head = url.components(separatedBy: "=s")[0]
                return "\(head)=s\(max(w, h))"
            }
            return url
        }

        if isYtimg {
            // Replace any known resolution token with maxresdefault
            let resTokens = ["maxresdefault", "sddefault", "hqdefault", "mqdefault", "default",
                             "sd1", "sd2", "sd3", "hq1", "hq2", "hq3", "mq1", "mq2", "mq3"]
            for token in resTokens where url.contains("\(token).jpg") {
                return url.replacingOccurrences(of: "\(token).jpg", with: "maxresdefault.jpg")
            }
            return url
        }
        return url
    }

    /// High-resolution (1080 px) cover-art URL.
    static func highRes(_ url: String) -> String {
        resize(url, width: playerArtworkHighResPx, height: playerArtworkHighResPx)
    }
}

extension String {
    func otResizeFull(width: Int? = nil, height: Int? = nil,
                      ytimgResizePolicy: OTYtimgResizePolicyFull = .allowAnyAspect) -> String {
        OTYouTubeUtilsFull.resize(self, width: width, height: height, ytimgResizePolicy: ytimgResizePolicy)
    }
    func otHighResFull() -> String { OTYouTubeUtilsFull.highRes(self) }
}

// MARK: - ui/menu/LoadingScreen.kt (110 lines)
// Kotlin: LoadingScreen(isVisible, value, title = nil, stepText = nil,
// indeterminate = false). Non-dismissible Dialog (onDismissRequest = {});
// iOS: parent presents this as an overlay / non-interactive sheet —
// caption: SwiftUI has no non-dismissible dialog primitive in a plain View.
struct OTLoadingScreenView: View {
    var isVisible: Bool
    var value: Int
    var title: String? = nil
    var stepText: String? = nil
    var indeterminate: Bool = false

    var body: some View {
        if isVisible {
            let percent = min(max(value, 0), 100) // value.coerceIn(0, 100)
            // Card: widthIn(280...380), padding 16, shapes.extraLarge,
            // surfaceContainerHigh, elevation 0.
            VStack(alignment: .leading, spacing: 16) { // padding h24 v22, spacedBy 16
                if let title, !title.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(title) // typography.titleLarge, maxLines 1, ellipsis
                        .font(.title2)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                VStack(alignment: .leading, spacing: 8) {
                    if let stepText, !stepText.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text(stepText) // bodyMedium, onSurfaceVariant, maxLines 2
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.tail)
                    }
                    if indeterminate {
                        ProgressView() // LinearProgressIndicator, height 6, primary/surfaceVariant
                            .progressViewStyle(.linear)
                            .frame(height: 6)
                    } else {
                        ProgressView(value: Double(percent) / 100.0)
                            .progressViewStyle(.linear)
                            .frame(height: 6)
                    }
                }
                HStack { // fillMaxWidth, SpaceBetween (only child in Kotlin)
                    Text("\(percent)%") // typography.titleMedium
                        .font(.headline)
                    Spacer()
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 22)
            .frame(minWidth: 280, maxWidth: 380)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28))
            .padding(16)
        }
    }
}

// MARK: - ui/menu/ArtistMenu.kt (209 lines)
// Kotlin: ArtistMenu(originalArtist, coroutineScope, onDismiss); artist
// re-collected from DB (database.artist(id), initial = originalArtist) —
// iOS: parent passes the live ArtistItem + songCount/bookmarked state.
// Header = ArtistListItem(badges: {}, trailingContent: {}), divider,
// 12pt spacer, LazyColumn(bottom = 8 + systemBars bottom inset).
struct OTArtistMenuView: View {
    var artist: ArtistItem
    var songCount: Int = 0 // artist.songCount
    var isYouTubeArtist: Bool = false // artist.artist.isYouTubeArtist
    var isBookmarked: Bool = false // artist.artist.bookmarkedAt != nil
    var onPlay: () -> Void = {} // artistSongs(CREATE_DATE, asc).first() -> ListQueue(title: name)
    var onShuffle: () -> Void = {} // same, .shuffled()
    var onShare: (String) -> Void = { _ in } // ACTION_SEND text/plain chooser
    var onToggleSubscribe: () -> Void = {} // database.transaction { update(artist.toggleLike()) }
    var onDismiss: () -> Void = {}

    @State private var bookmarkedOverride: Bool? = nil
    private var bookmarked: Bool { bookmarkedOverride ?? isBookmarked }

    // NewActionGrid actions, exact Kotlin order/conditions.
    private var gridItems: [OTMenuThemeItem] {
        var items: [OTMenuThemeItem] = []
        if songCount > 0 {
            items.append(OTMenuThemeItem(
                id: "play", title: "Play", // R.string.play
                systemImage: "play.fill", androidIcon: "play",
                action: { onPlay(); onDismiss() }))
            items.append(OTMenuThemeItem(
                id: "shuffle", title: "Shuffle", // R.string.shuffle
                systemImage: "shuffle", androidIcon: "shuffle",
                action: { onShuffle(); onDismiss() }))
        }
        if isYouTubeArtist {
            items.append(OTMenuThemeItem(
                id: "share", title: "Share", // R.string.share
                systemImage: "square.and.arrow.up", androidIcon: "share",
                action: {
                    onDismiss()
                    onShare("https://music.youtube.com/channel/\(artist.id)")
                }))
        }
        return items
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                OTMenuThemeHeader(title: artist.name,
                                  subtitle: artist.subscriberCountText,
                                  thumbnailURL: artist.thumbnailURL,
                                  isRoundThumbnail: true)
                Divider()
                Spacer().frame(height: 12)
                // NewActionGrid, padding h16 v12, icons 28pt onSurfaceVariant.
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3),
                          spacing: 12) {
                    ForEach(gridItems) { item in
                        Button { item.action() } label: {
                            VStack(spacing: 6) {
                                Image(systemName: item.systemImage)
                                    .font(.system(size: 28))
                                    .foregroundStyle(.secondary)
                                Text(item.title).font(.caption).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .disabled(!item.isEnabled)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                // MenuSurfaceSection(padding vertical 4) { NewMenuItem(subscribe) }
                // NOTE: Kotlin does NOT dismiss on subscribe toggle.
                OTMenuThemeRow(item: OTMenuThemeItem(
                    id: "subscribe",
                    title: bookmarked ? "Subscribed" : "Subscribe", // R.string.subscribed / R.string.subscribe
                    systemImage: bookmarked ? "checkmark.circle.fill" : "person.badge.plus",
                    androidIcon: bookmarked ? "subscribed" : "subscribe",
                    showsCheckmark: bookmarked,
                    action: {
                        bookmarkedOverride = !bookmarked
                        onToggleSubscribe()
                    }))
                .padding(.vertical, 4)
            }
            .padding(.bottom, 8) // + system-bars inset (safe area handles it)
        }
    }
}

// MARK: - ui/menu/AlbumMenu.kt (585 lines)
// Kotlin: AlbumMenu(originalAlbum, navController, onDismiss); album +
// songs re-collected from DB, downloadState derived from all songs
// (all COMPLETED -> completed; all QUEUED/DOWNLOADING/COMPLETED ->
// downloading; else stopped). iOS: parent passes live values.
enum OTAlbumMenuViewDownloadState {
    case stopped, queued, downloading, completed // ExoPlayer Download.STATE_*
}

struct OTAlbumMenuViewSplitArtist: Identifiable {
    var name: String
    var originalArtist: ArtistRef? // nil for split-off parts after the first
    var thumbnailURL: URL? = nil
    var id: String { name }
}

struct OTAlbumMenuView: View {
    var album: AlbumItem
    var songs: [SongItem] = []
    var playlistId: String? = nil // album.album.playlistId
    var isBookmarked: Bool = false // album.album.bookmarkedAt != nil
    var downloadState: OTAlbumMenuViewDownloadState = .stopped
    var artistSeparators: String = ",;/&" // ArtistSeparatorsKey default
    var artistThumbnailURLs: [String: URL] = [:] // by artist id, select-artist dialog
    var addToPlaylistPlaylists: [OTAddToPlaylistDialogViewPlaylist] = []
    var notAddedSongs: [SongItem] = [] // notAddedList (error dialog; never populated in Kotlin — dead path kept)
    var onToggleLike: () -> Void = {} // database.query { update(album.toggleLike()) }
    var onPlay: () -> Void = {} // playQueue(ListQueue(title: album.title, songs))
    var onShuffle: () -> Void = {} // getAutomix(playlistId) + playQueue(shuffled)
    var onShare: (String) -> Void = { _ in } // ACTION_SEND chooser
    var onPlayNext: () -> Void = {} // playerConnection.playNext(songs)
    var onAddToQueue: () -> Void = {} // playerConnection.addToQueue(songs)
    var onDownload: () -> Void = {} // DownloadService.sendAddDownload per song (customCacheKey = id, data = title bytes)
    var onRemoveDownload: () -> Void = {} // sendRemoveDownload per song; also the tap action while downloading
    var onViewArtist: (String) -> Void = { _ in } // navController.navigate("artist/<id>")
    var onRefetch: () -> Void = {} // YouTube.album(id) -> database.transaction { update(album, page, artists) }
    var onGetSongForPlaylist: (OTAddToPlaylistDialogViewPlaylist) async -> [String] = { _ in [] }
    var onAddComplete: (Int, [String]) -> Void = { _, _ in } // Toast message built in addCompleteMessage below
    var onMessage: (String) -> Void = { _ in } // Toast
    var onDismiss: () -> Void = {}

    @State private var bookmarkedOverride: Bool? = nil
    @State private var showChoosePlaylistDialog = false
    @State private var showSelectArtistDialog = false
    @State private var showErrorPlaylistAddDialog = false
    @State private var refetchIconDegree: Double = 0 // -= 360 per tap, tween 800ms
    private var bookmarked: Bool { bookmarkedOverride ?? isBookmarked }

    // Split artists by configured separators (exact Kotlin logic).
    private var splitArtists: [OTAlbumMenuViewSplitArtist] {
        if artistSeparators.isEmpty {
            return album.artists.map {
                OTAlbumMenuViewSplitArtist(name: $0.name, originalArtist: $0,
                                           thumbnailURL: $0.id.flatMap { artistThumbnailURLs[$0] })
            }
        }
        let separators = CharacterSet(charactersIn: artistSeparators)
        return album.artists.flatMap { artist -> [OTAlbumMenuViewSplitArtist] in
            let parts = artist.name.components(separatedBy: separators)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            if parts.count > 1 {
                return parts.enumerated().map { index, name in
                    OTAlbumMenuViewSplitArtist(
                        name: name,
                        originalArtist: index == 0 ? artist : nil,
                        thumbnailURL: index == 0 ? artist.id.flatMap { artistThumbnailURLs[$0] } : nil)
                }
            }
            return [OTAlbumMenuViewSplitArtist(name: artist.name, originalArtist: artist,
                                                thumbnailURL: artist.id.flatMap { artistThumbnailURLs[$0] })]
        }
    }

    // onAddComplete Toast text (exact Kotlin when-branches).
    static func addCompleteMessage(songCount: Int, playlistNames: [String]) -> String {
        switch (songCount, playlistNames.count) {
        case (1, 1): return "Added to \(playlistNames[0])" // R.string.added_to_playlist
        case (_, 1) where songCount > 1: return "Added \(songCount) songs to \(playlistNames[0])" // R.string.added_n_songs_to_playlist
        case (1, _): return "Added to \(playlistNames.count) playlists" // R.string.added_to_n_playlists
        default: return "Added \(songCount) songs to \(playlistNames.count) playlists" // R.string.added_n_songs_to_n_playlists
        }
    }

    private var gridItems: [OTMenuThemeItem] {
        [
            OTMenuThemeItem(id: "play", title: "Play", // R.string.play
                            systemImage: "play.fill", androidIcon: "play",
                            action: { onDismiss(); if !songs.isEmpty { onPlay() } }),
            OTMenuThemeItem(id: "shuffle", title: "Shuffle", // R.string.shuffle
                            systemImage: "shuffle", androidIcon: "shuffle",
                            action: { onDismiss(); if !songs.isEmpty { onShuffle() } }),
            OTMenuThemeItem(id: "share", title: "Share", // R.string.share
                            systemImage: "square.and.arrow.up", androidIcon: "share",
                            action: {
                                onDismiss()
                                // Kotlin interpolates playlistId even when null ("list=null").
                                onShare("https://music.youtube.com/playlist?list=\(playlistId ?? "null")")
                            }),
        ]
    }

    private var menuItems: [OTMenuThemeItem] {
        var items: [OTMenuThemeItem] = [
            OTMenuThemeItem(id: "play_next", title: "Play next", // R.string.play_next
                            systemImage: "text.line.first.and.arrowtriangle.forward",
                            androidIcon: "playlist_play",
                            action: { onDismiss(); onPlayNext() }),
            OTMenuThemeItem(id: "add_to_queue", title: "Add to queue", // R.string.add_to_queue
                            systemImage: "text.append", androidIcon: "queue_music",
                            action: { onDismiss(); onAddToQueue() }),
            OTMenuThemeItem(id: "add_to_playlist", title: "Add to playlist", // R.string.add_to_playlist
                            systemImage: "text.badge.plus", androidIcon: "playlist_add",
                            action: { showChoosePlaylistDialog = true }),
        ]
        switch downloadState {
        case .completed:
            items.append(OTMenuThemeItem(
                id: "remove_download", title: "Remove download", // R.string.remove_download, error color
                systemImage: "arrow.down.circle.fill", androidIcon: "offline",
                isDestructive: true, action: { onRemoveDownload() }))
        case .queued, .downloading:
            // Kotlin leading = CircularProgressIndicator(24dp, stroke 2);
            // caption: OTMenuThemeRow has no spinner slot, SF symbol used.
            items.append(OTMenuThemeItem(
                id: "downloading", title: "Downloading", // R.string.downloading
                systemImage: "arrow.down.circle.dotted", androidIcon: "offline",
                action: { onRemoveDownload() }))
        case .stopped:
            items.append(OTMenuThemeItem(
                id: "download", title: "Download", // R.string.action_download
                systemImage: "arrow.down.circle", androidIcon: "download",
                action: { onDownload() }))
        }
        items.append(OTMenuThemeItem(
            id: "view_artist", title: "View artist", // R.string.view_artist
            systemImage: "music.mic", androidIcon: "artist",
            action: {
                let split = splitArtists
                if split.count == 1, let artist = split[0].originalArtist, let id = artist.id {
                    onViewArtist(id); onDismiss()
                } else {
                    showSelectArtistDialog = true
                }
            }))
        items.append(OTMenuThemeItem(
            id: "refetch", title: "Refetch", // R.string.refetch; icon rotates -360°/tap (graphicsLayer rotationZ)
            systemImage: "arrow.triangle.2.circlepath", androidIcon: "sync",
            action: {
                withAnimation(.easeInOut(duration: 0.8)) { refetchIconDegree -= 360 }
                onRefetch()
            }))
        return items
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // AlbumListItem(showLikedIcon: false, badges: {}, trailing: like IconButton)
                HStack(spacing: 0) {
                    OTMenuThemeHeader(
                        title: album.title,
                        subtitle: [album.artists.map(\.name).joined(separator: ", "),
                                   album.year.map(String.init)].compactMap { $0 }
                            .filter { !$0.isEmpty }.joined(separator: " • "),
                        thumbnailURL: album.thumbnailURL)
                    Button {
                        bookmarkedOverride = !bookmarked
                        onToggleLike()
                    } label: {
                        Image(systemName: bookmarked ? "heart.fill" : "heart")
                            .foregroundStyle(bookmarked ? Color.red : Color.primary)
                    }
                    .accessibilityLabel(bookmarked ? "favorite" : "favorite_border") // R.drawable.favorite(_border), tint error when bookmarked
                    .padding(.trailing, 16)
                }
                Divider()
                Spacer().frame(height: 12)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3),
                          spacing: 12) {
                    ForEach(gridItems) { item in
                        Button { item.action() } label: {
                            VStack(spacing: 6) {
                                Image(systemName: item.systemImage)
                                    .font(.system(size: 28))
                                    .foregroundStyle(.secondary)
                                Text(item.title).font(.caption).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                // MenuSurfaceSection { NewMenuGroup { items + MenuDivider between } }
                VStack(spacing: 0) {
                    ForEach(Array(menuItems.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider().padding(.leading, 56) }
                        Button { item.action() } label: { OTMenuThemeRow(item: item) }
                            .buttonStyle(.plain)
                            .disabled(!item.isEnabled)
                    }
                }
                .padding(.vertical, 4)
            }
            .padding(.bottom, 8)
        }
        .sheet(isPresented: $showChoosePlaylistDialog) {
            OTAddToPlaylistDialogView(
                playlists: addToPlaylistPlaylists,
                onGetSong: { playlist in
                    // Kotlin side effect: playlist.browseId + album.playlistId
                    // -> YouTube.addPlaylistToPlaylist(...); then songs.map { it.id }.
                    let ids = await onGetSongForPlaylist(playlist)
                    return ids.isEmpty ? songs.map(\.id) : ids
                },
                onDismiss: { showChoosePlaylistDialog = false },
                onAddComplete: { songCount, names in
                    onMessage(Self.addCompleteMessage(songCount: songCount, playlistNames: names))
                    onAddComplete(songCount, names)
                })
        }
        .sheet(isPresented: $showSelectArtistDialog) {
            // ListDialog of splitArtists.distinctBy { name }; row height
            // ListItemHeight, circle thumbnail, 18sp bold name. Tapping a
            // split-off part (originalArtist == nil) does nothing.
            List {
                ForEach(splitArtists) { splitArtist in
                    Button {
                        if let artist = splitArtist.originalArtist, let id = artist.id {
                            onViewArtist(id)
                            showSelectArtistDialog = false
                            onDismiss()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            AsyncImage(url: splitArtist.thumbnailURL) { image in
                                image.resizable().scaledToFill()
                            } placeholder: { Color.secondary.opacity(0.2) }
                            .frame(width: 48, height: 48) // ListThumbnailSize
                            .clipShape(Circle())
                            Text(splitArtist.name)
                                .font(.system(size: 18, weight: .bold))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .padding(.horizontal, 12)
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.plain)
        }
        .sheet(isPresented: $showErrorPlaylistAddDialog) {
            // ListDialog: header row R.string.already_in_playlist (R.drawable.close)
            // tapping it closes only the dialog; dismissing the dialog also
            // calls onDismiss(). Then SongListItem per notAddedList song.
            List {
                Button { showErrorPlaylistAddDialog = false } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "xmark") // R.drawable.close
                            .frame(width: 48, height: 48)
                        Text("Already in playlist:") // R.string.already_in_playlist
                    }
                }
                .buttonStyle(.plain)
                ForEach(notAddedSongs) { song in
                    OTMenuThemeHeader(title: song.title, subtitle: song.artistNames,
                                      thumbnailURL: song.thumbnailURL)
                }
            }
            .listStyle(.plain)
            .onDisappear { onDismiss() }
        }
    }
}

// MARK: - ui/menu/AddToPlaylistDialog.kt (498 lines)
// Kotlin: AddToPlaylistDialog(isVisible, allowSyncing = true,
// initialTextFieldValue = nil, onGetSong, onDismiss, onAddComplete = nil).
// NOTE: no search field in Kotlin — create-playlist row + multi-select list.
// playlistsForAddToPlaylist = filter { isEditable || browseId != null },
// shown reversed (playlistsByCreateDateAsc().asReversed()).
// isLoggedIn = "SAPISID" in parseCookieString(InnerTubeCookieKey).
struct OTAddToPlaylistDialogViewPlaylist: Identifiable {
    var playlist: PlaylistItem
    var browseId: String? = nil
    var existingSongIds: Set<String> = [] // database.playlistDuplicates(playlistId, ids)
    var id: String { playlist.id }
}

struct OTAddToPlaylistDialogView: View {
    var playlists: [OTAddToPlaylistDialogViewPlaylist] = [] // create-date ascending, as from DB
    var allowSyncing: Bool = true
    var initialTextFieldValue: String? = nil
    var isLoggedIn: Bool = false
    var isSignedIn: Bool = false // CreatePlaylistDialog: cookie not empty
    var isSyncEnabled: Bool = false // CreatePlaylistDialog: context.isSyncEnabled()
    var onGetSong: (OTAddToPlaylistDialogViewPlaylist) async -> [String] = { _ in [] }
    var onAddToRemotePlaylist: ((String, String) async -> Bool)? = nil // YouTube.addToPlaylist(browseId, songId).isSuccess
    var onInsertSongsLocal: (OTAddToPlaylistDialogViewPlaylist, [String]) async -> Void = { _, _ in } // database.addSongToPlaylist
    var onCreatePlaylist: (String, Bool) -> Void = { _, _ in } // (name, syncedPlaylist)
    var onDismiss: () -> Void = {}
    var onAddComplete: ((Int, [String]) -> Void)? = nil

    @State private var showCreatePlaylistDialog = false
    @State private var showDuplicateDialog = false
    @State private var playlistsWithDuplicates: [OTAddToPlaylistDialogViewPlaylist] = []
    @State private var duplicateSongsMap: [String: [String]] = [:]
    @State private var songIds: [String]? = nil
    @State private var selectedPlaylistIds: Set<String> = []
    @State private var isAddingToPlaylist = false

    private var visiblePlaylists: [OTAddToPlaylistDialogViewPlaylist] {
        playlists.filter { $0.playlist.isEditable || $0.browseId != nil }.reversed()
    }

    // addSongsToPlaylistSafely (exact Kotlin logic incl. 3 attempts, 250ms).
    private func addSongsToPlaylistSafely(_ playlist: OTAddToPlaylistDialogViewPlaylist,
                                          _ requestedSongIds: [String]) async -> Int {
        if requestedSongIds.isEmpty { return 0 }
        if isLoggedIn, let browseId = playlist.browseId, let onAddToRemotePlaylist {
            var acceptedSongIds: [String] = []
            for songId in requestedSongIds {
                var wasAdded = false
                for attempt in 0..<3 {
                    if await onAddToRemotePlaylist(browseId, songId) {
                        wasAdded = true
                        break
                    }
                    if attempt < 2 {
                        try? await Task.sleep(nanoseconds: 250_000_000) // delay(250)
                    }
                }
                if wasAdded { acceptedSongIds.append(songId) }
            }
            if !acceptedSongIds.isEmpty {
                await onInsertSongsLocal(playlist, acceptedSongIds)
            }
            return acceptedSongIds.count
        }
        await onInsertSongsLocal(playlist, requestedSongIds)
        return requestedSongIds.count
    }

    var body: some View {
        // Dialog(usePlatformDefaultWidth: false), Surface RoundedCornerShape(28),
        // padding horizontal 24.
        VStack(spacing: 0) {
            HStack(spacing: 12) { // padding start/end 24, top 24, bottom 16
                ZStack {
                    Circle().fill(Color.accentColor.opacity(0.25)) // secondaryContainer, 40dp
                    Image(systemName: "text.badge.plus") // R.drawable.playlist_add, 22dp
                        .font(.system(size: 22))
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add to playlist") // hardcoded in Kotlin (not R.string.add_to_playlist)
                        .font(.title2.weight(.semibold))
                    if !selectedPlaylistIds.isEmpty {
                        Text("\(selectedPlaylistIds.count) selected") // hardcoded, bodySmall, primary
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)
            Divider().opacity(0.5)
            // Create-playlist row: 44dp rounded-12 primaryContainer box + R.drawable.add
            Button { showCreatePlaylistDialog = true } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.accentColor.opacity(0.25))
                        Image(systemName: "plus") // R.drawable.add, 20dp
                            .font(.system(size: 20))
                    }
                    .frame(width: 44, height: 44)
                    Text("Create playlist") // R.string.create_playlist, bodyLarge Medium
                        .font(.body.weight(.medium))
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !visiblePlaylists.isEmpty {
                Divider().padding(.horizontal, 20).opacity(0.4)
                ScrollView { // LazyColumn heightIn(max: 360)
                    VStack(spacing: 0) {
                        ForEach(visiblePlaylists) { playlist in
                            let isSelected = selectedPlaylistIds.contains(playlist.id)
                            Button {
                                if isSelected { selectedPlaylistIds.remove(playlist.id) }
                                else { selectedPlaylistIds.insert(playlist.id) }
                            } label: {
                                HStack(spacing: 0) {
                                    OTMenuThemeHeader(
                                        title: playlist.playlist.title,
                                        subtitle: playlist.playlist.songCountText,
                                        thumbnailURL: playlist.playlist.thumbnailURL)
                                    ZStack { // 28dp circle, primary / surfaceVariant, tween 180 row bg
                                        Circle().fill(isSelected ? Color.accentColor : Color.secondary.opacity(0.25))
                                        if isSelected {
                                            Image(systemName: "checkmark") // R.drawable.done, 16dp
                                                .font(.system(size: 16, weight: .bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .frame(width: 28, height: 28)
                                    .padding(.trailing, 16)
                                }
                                .background(isSelected ? Color.accentColor.opacity(0.35) : Color.clear)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 360)
            } else {
                Text("No playlists yet") // hardcoded, bodyMedium, onSurfaceVariant, height 96
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 96)
            }
            Divider().opacity(0.5)
            HStack(spacing: 8) { // padding h16 v12, Arrangement.End
                Spacer()
                Button("Cancel") { onDismiss() } // android.R.string.cancel
                Button {
                    isAddingToPlaylist = true
                    Task { await addSelected() }
                } label: {
                    if isAddingToPlaylist {
                        ProgressView().controlSize(.small) // 16dp, stroke 2, onPrimary
                    } else {
                        Label(selectedPlaylistIds.count > 1
                              ? "Add to \(selectedPlaylistIds.count)" : "Add", // hardcoded
                              systemImage: "checkmark") // R.drawable.done
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedPlaylistIds.isEmpty || isAddingToPlaylist)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 24)
        .onAppear { // LaunchedEffect(isVisible) reset
            songIds = nil
            selectedPlaylistIds = []
            isAddingToPlaylist = false
            showDuplicateDialog = false
            playlistsWithDuplicates = []
            duplicateSongsMap = [:]
        }
        .sheet(isPresented: $showCreatePlaylistDialog) {
            OTAddToPlaylistDialogViewCreatePlaylistSheet(
                initialTextFieldValue: initialTextFieldValue,
                allowSyncing: allowSyncing,
                isSignedIn: isSignedIn,
                isSyncEnabled: isSyncEnabled,
                onCreatePlaylist: onCreatePlaylist,
                onDismiss: { showCreatePlaylistDialog = false })
        }
        .alert("Duplicates", isPresented: $showDuplicateDialog) { // R.string.duplicates
            Button("Skip duplicates") { // R.string.skip_duplicates
                Task { await resolveDuplicates(skipDuplicates: true) }
                showDuplicateDialog = false
                onDismiss()
            }
            Button("Add anyway") { // R.string.add_anyway
                Task { await resolveDuplicates(skipDuplicates: false) }
                showDuplicateDialog = false
                onDismiss()
            }
            Button("Cancel", role: .cancel) { showDuplicateDialog = false } // android.R.string.cancel; dialog stays dismissed, menu already dismissed in Kotlin
        } message: {
            let totalDuplicates = Set(duplicateSongsMap.values.flatMap { $0 }).count
            Text(totalDuplicates == 1
                 ? "The song is already in your playlist" // R.string.duplicates_description_single
                 : "\(totalDuplicates) songs are already in your playlist") // R.string.duplicates_description_multiple
        }
    }

    private func addSelected() async {
        let currentSongIds: [String]?
        if let songIds {
            currentSongIds = songIds
        } else if let first = visiblePlaylists.first {
            currentSongIds = await onGetSong(first) // Kotlin: onGetSong(playlists.first())
        } else {
            currentSongIds = nil
        }
        guard let currentSongIds, !currentSongIds.isEmpty else {
            isAddingToPlaylist = false
            onDismiss()
            return
        }
        songIds = currentSongIds
        let selectedPlaylists = visiblePlaylists.filter { selectedPlaylistIds.contains($0.id) }
        var tempDuplicatesMap: [String: [String]] = [:]
        var withDuplicates: [OTAddToPlaylistDialogViewPlaylist] = []
        var withoutDuplicates: [OTAddToPlaylistDialogViewPlaylist] = []
        for playlist in selectedPlaylists { // partition by playlistDuplicates
            let dups = currentSongIds.filter { playlist.existingSongIds.contains($0) }
            if !dups.isEmpty {
                tempDuplicatesMap[playlist.id] = dups
                withDuplicates.append(playlist)
            } else {
                withoutDuplicates.append(playlist)
            }
        }
        var addedPlaylistIds: Set<String> = []
        for playlist in withoutDuplicates {
            let addedCount = await addSongsToPlaylistSafely(playlist, currentSongIds)
            if addedCount > 0 { addedPlaylistIds.insert(playlist.id) }
        }
        isAddingToPlaylist = false
        let addedPlaylistNames = selectedPlaylists
            .filter { addedPlaylistIds.contains($0.id) }
            .map(\.playlist.title)
        if !addedPlaylistNames.isEmpty {
            onAddComplete?(currentSongIds.count, addedPlaylistNames)
        }
        if !withDuplicates.isEmpty {
            playlistsWithDuplicates = withDuplicates
            duplicateSongsMap = tempDuplicatesMap
            showDuplicateDialog = true
        }
        onDismiss() // Kotlin dismisses immediately, duplicate dialog lives on in composition; caption: parent must keep this view alive for the alert
    }

    private func resolveDuplicates(skipDuplicates: Bool) async {
        guard let songIds else { return }
        var totalAdded = 0
        var names: [String] = []
        for playlist in playlistsWithDuplicates {
            let songsToAdd = skipDuplicates
                ? songIds.filter { !(duplicateSongsMap[playlist.id] ?? []).contains($0) }
                : songIds
            let addedCount = await addSongsToPlaylistSafely(playlist, songsToAdd)
            if addedCount > 0 {
                totalAdded += addedCount
                names.append(playlist.playlist.title)
            }
        }
        if totalAdded > 0 { onAddComplete?(totalAdded, names) }
    }
}

// Nested CreatePlaylistDialog (ui/component, shared): TextFieldDialog
// icon playlist_add, title R.string.create_playlist, placeholder
// R.string.playlist_name, isInputValid { it.trim().isNotEmpty() }, plus
// allowSyncing sync row (R.drawable.sync, R.string.sync_playlist).
struct OTAddToPlaylistDialogViewCreatePlaylistSheet: View {
    var initialTextFieldValue: String? = nil
    var allowSyncing: Bool = true
    var isSignedIn: Bool = false
    var isSyncEnabled: Bool = false
    var onCreatePlaylist: (String, Bool) -> Void = { _, _ in }
    var onDismiss: () -> Void = {}

    @State private var name = ""
    @State private var syncedPlaylist = false

    private var syncDescription: String {
        if !isSignedIn { return "Not logged in to YouTube" } // R.string.not_logged_in_youtube (caption: exact EN not in values/)
        if !isSyncEnabled { return "Sync disabled" } // R.string.sync_disabled (caption: exact EN not in values/)
        return "Allows for sync with YouTube" // R.string.allows_for_sync_witch_youtube (caption: exact EN not in values/)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Create playlist", systemImage: "text.badge.plus") // R.string.create_playlist / R.drawable.playlist_add
                .font(.title2.weight(.semibold))
            TextField("Playlist name", text: $name) // R.string.playlist_name
                .textFieldStyle(.roundedBorder)
                .onAppear { name = initialTextFieldValue ?? "" }
            if allowSyncing {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.triangle.2.circlepath") // R.drawable.sync
                        .foregroundStyle(syncedPlaylist ? Color.accentColor : Color.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sync playlist") // R.string.sync_playlist (caption: exact EN not in values/)
                            .font(.headline)
                        Text(syncDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: $syncedPlaylist)
                        .labelsHidden()
                        // Kotlin: enabling while signed out is blocked with a
                        // message in the component; caption: parent validates.
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(Color.secondary.opacity(0.15),
                            in: RoundedRectangle(cornerRadius: 16))
            }
            HStack {
                Spacer()
                Button("Cancel") { onDismiss() } // android.R.string.cancel
                Button("OK") { // android.R.string.ok; TextFieldDialog then calls onDismiss
                    onCreatePlaylist(name, syncedPlaylist)
                    onDismiss()
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(24)
    }
}

// MARK: - ui/menu/AddToPlaylistDialogOnline.kt (359 lines)
// Kotlin: AddToPlaylistDialogOnline(isVisible, allowSyncing = true,
// initialTextFieldValue = nil, songs: SnapshotStateList<Song>, onDismiss,
// onProgressStart, onPercentageChange, onStatusChange = {}).
// ListDialog: create-playlist row, playlists (reversed, editable/browseId),
// Liked songs row, local-to-synced note. Tapping a row immediately runs
// processSongs: per song YouTube.search("<title> - <artists>", FILTER_SONG),
// first distinct SongItem inserted + added/liked; Semaphore(5).
struct OTAddToPlaylistOnlineDialogViewProcessingSummary {
    var total: Int
    var success: Int
    var failed: Int
    var failedItems: [String]
}

struct OTAddToPlaylistOnlineDialogView: View {
    var playlists: [OTAddToPlaylistDialogViewPlaylist] = []
    var allowSyncing: Bool = true
    var initialTextFieldValue: String? = nil
    var songs: [SongItem] = [] // songs to match online; inserted by this flow
    var isSignedIn: Bool = false
    var isSyncEnabled: Bool = false
    var onSearchSong: (String) async -> SongItem? = { _ in nil } // YouTube.search(query, FILTER_SONG) first distinct SongItem
    var onInsertSong: (SongItem) async throws -> Void = { _ in } // database.insert(mediaMetadata)
    var onAddSongToPlaylist: (OTAddToPlaylistDialogViewPlaylist, String) async throws -> Void = { _, _ in }
    var onToggleLikeSong: (SongItem) async throws -> Void = { _ in } // update(entity.toggleLike())
    var onCreatePlaylist: (String, Bool) -> Void = { _, _ in }
    var onDismiss: () -> Void = {}
    var onProgressStart: (Bool) -> Void = { _ in }
    var onPercentageChange: (Int) -> Void = { _ in }
    var onStatusChange: (String) -> Void = { _ in }

    @State private var showCreatePlaylistDialog = false
    @State private var selectedPlaylist: OTAddToPlaylistDialogViewPlaylist? = nil
    @State private var showResultDialog = false
    @State private var processingSummary: OTAddToPlaylistOnlineDialogViewProcessingSummary? = nil

    private var visiblePlaylists: [OTAddToPlaylistDialogViewPlaylist] {
        playlists.filter { $0.playlist.isEditable || $0.browseId != nil }.reversed()
    }

    var body: some View {
        List {
            Button { showCreatePlaylistDialog = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "text.badge.plus") // R.drawable.playlist_add, ListThumbnailSize
                        .frame(width: 48, height: 48)
                    Text("Create playlist") // R.string.create_playlist
                }
            }
            .buttonStyle(.plain)
            ForEach(visiblePlaylists) { playlist in
                Button {
                    selectedPlaylist = playlist
                    processSongs(targetPlaylist: playlist, addToLiked: false)
                } label: {
                    OTMenuThemeHeader(title: playlist.playlist.title,
                                      subtitle: playlist.playlist.songCountText,
                                      thumbnailURL: playlist.playlist.thumbnailURL)
                }
                .buttonStyle(.plain)
            }
            Button {
                processSongs(targetPlaylist: nil, addToLiked: true)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "heart.fill") // R.drawable.favorite, 40dp
                        .frame(width: 40, height: 40)
                    Text("Liked songs") // R.string.liked_songs
                }
            }
            .buttonStyle(.plain)
            Text("Note: Adding local songs to synced/remote playlists is not supported. Any other combination is valid.") // R.string.playlist_add_local_to_synced_note, 12sp, padding h20 (EN caption: not in values/)
                .font(.system(size: 12))
                .padding(.horizontal, 20)
        }
        .listStyle(.plain)
        .sheet(isPresented: $showCreatePlaylistDialog) {
            OTAddToPlaylistDialogViewCreatePlaylistSheet(
                initialTextFieldValue: initialTextFieldValue,
                allowSyncing: allowSyncing,
                isSignedIn: isSignedIn,
                isSyncEnabled: isSyncEnabled,
                onCreatePlaylist: onCreatePlaylist,
                onDismiss: { showCreatePlaylistDialog = false })
        }
        .sheet(isPresented: $showResultDialog) {
            if let summary = processingSummary {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Import complete") // R.string.import_complete (caption: EN not in values/)
                        .font(.title2.weight(.semibold))
                    Text("Total processed: \(summary.total)") // R.string.total_processed (caption: EN not in values/)
                    Text("Successfully imported: \(summary.success)") // R.string.successfully_imported, primary bold (caption: EN not in values/)
                        .foregroundStyle(Color.accentColor)
                        .fontWeight(.bold)
                    if summary.failed > 0 {
                        Text("Failed: \(summary.failed)") // R.string.failed_count, error bold (caption: EN not in values/)
                            .foregroundStyle(.red)
                            .fontWeight(.bold)
                        Divider().padding(.vertical, 8)
                        Text("Failed items") // R.string.failed_items, labelLarge (caption: EN not in values/)
                            .font(.caption.weight(.semibold))
                        ScrollView { // LazyColumn height 150
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(summary.failedItems, id: \.self) { title in
                                    Text("• \(title)") // bodySmall, padding vertical 2
                                        .font(.caption)
                                        .padding(.vertical, 2)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(height: 150)
                    }
                    HStack {
                        Spacer()
                        Button("OK") { showResultDialog = false } // android.R.string.ok
                    }
                }
                .padding(24)
            }
        }
    }

    // processSongs (exact Kotlin flow; Semaphore(5) -> max 5 in flight).
    private func processSongs(targetPlaylist: OTAddToPlaylistDialogViewPlaylist?,
                              addToLiked: Bool) {
        let snapshotSongs = songs
        let total = snapshotSongs.count
        Task {
            if total == 0 {
                onProgressStart(false)
                onPercentageChange(0)
                onDismiss()
                return
            }
            onProgressStart(true)
            onPercentageChange(0)
            onStatusChange("Preparing import…") // R.string.preparing_import (caption: EN not in values/)
            onDismiss()
            var processed = 0
            var successCount = 0
            var failCount = 0
            var failedSongs: [String] = []
            var index = 0
            while index < snapshotSongs.count {
                let batch = Array(snapshotSongs[index..<min(index + 5, snapshotSongs.count)])
                let results = await withTaskGroup(of: (String, Bool).self) { group in
                    for song in batch {
                        group.addTask {
                            let allArtists = song.artists
                                .map { $0.name.removingPercentEncoding ?? $0.name } // URLDecoder.decode UTF-8, fallback raw
                                .joined(separator: " ")
                                .trimmingCharacters(in: .whitespaces)
                            let query = allArtists.isEmpty
                                ? song.title
                                : "\(song.title) - \(allArtists)"
                            var success = false
                            if let firstSong = await onSearchSong(query) {
                                do {
                                    try await onInsertSong(firstSong)
                                    if let targetPlaylist {
                                        try await onAddSongToPlaylist(targetPlaylist, firstSong.id)
                                    }
                                    if addToLiked {
                                        try await onToggleLikeSong(firstSong)
                                    }
                                    success = true
                                } catch {
                                    // Timber.e(e, "Error inserting/adding song")
                                }
                            }
                            return (song.title, success)
                        }
                    }
                    var collected: [(String, Bool)] = []
                    for await result in group { collected.append(result) }
                    return collected
                }
                for (title, success) in results {
                    if success { successCount += 1 }
                    else { failCount += 1; failedSongs.append(title) }
                    processed += 1
                    let percent = min(max(Int(Double(processed) / Double(total) * 100), 0), 100)
                    onPercentageChange(percent)
                    onStatusChange("Importing \(processed)/\(total) (\(failCount) failed)") // R.string.importing_progress(processed, total, failed) (caption: EN not in values/)
                }
                index += batch.count
            }
            onPercentageChange(100)
            processingSummary = OTAddToPlaylistOnlineDialogViewProcessingSummary(
                total: total, success: successCount, failed: failCount,
                failedItems: failedSongs)
            showResultDialog = true
            onProgressStart(false) // finally
        }
    }
}

// MARK: - ui/menu/ImportPlaylistDialog.kt (291 lines)
// Kotlin: ImportPlaylistDialog(isVisible, onGetSong, playlistTitle,
// browseId = nil, snackbarHostState = nil, onDismiss).
// NOTE: no URL field in Kotlin — a playlist-NAME TextFieldDialog
// (icon R.drawable.add, title R.string.import_playlist, initial value =
// playlistTitle, autoFocus = false, isInputValid default { isNotEmpty() },
// spinner extraContent while importing). TextFieldDialog calls onDone
// then onDismiss immediately; the composable stays alive for the
// duplicate dialog — replicated by hiding the form, not dismissing.
struct OTImportPlaylistDialogView: View {
    var isVisible: Bool = true
    var playlistTitle: String
    var browseId: String? = nil
    var onGetSong: () async throws -> [String] = { [] }
    var onExistingPlaylistId: (String) async -> String? = { _ in nil } // database.playlistByBrowseId(browseId).firstOrNull()?.playlist.id
    var onCreatePlaylist: (String, String?, [String]) async throws -> Bool = { _, _, _ in true } // insert PlaylistEntity(name, browseId) + addSongToPlaylist; false = playlist row missing
    var onUpdateExistingPlaylist: (String, [String]) async throws -> Bool = { _, _ in true } // append only new ids at position songCount++; false = playlist missing
    var onMessage: (String) -> Void = { _ in } // snackbarHostState.showSnackbar else Toast.LENGTH_SHORT
    var onDismiss: () -> Void = {}

    @State private var nameField = ""
    @State private var currentPlaylistName = ""
    @State private var songIds: [String]? = nil
    @State private var isImporting = false
    @State private var showDuplicateDialog = false
    @State private var existingPlaylistId: String? = nil
    @State private var isProcessingDuplicate = false
    @State private var formDismissed = false

    private func resetState() {
        songIds = nil
        isImporting = false
        showDuplicateDialog = false
        existingPlaylistId = nil
        isProcessingDuplicate = false
    }

    var body: some View {
        Group {
            if isVisible && !formDismissed {
                VStack(alignment: .leading, spacing: 16) {
                    Label("Import playlist", systemImage: "plus") // R.string.import_playlist / R.drawable.add
                        .font(.title2.weight(.semibold))
                    TextField("", text: $nameField)
                        .textFieldStyle(.roundedBorder)
                        .onAppear {
                            nameField = playlistTitle
                            currentPlaylistName = playlistTitle // remember(playlistTitle)
                        }
                    if isImporting {
                        ProgressView() // extraContent CircularProgressIndicator
                    }
                    HStack {
                        Spacer()
                        Button("Cancel") { // android.R.string.cancel
                            resetState()
                            onDismiss()
                        }
                        Button("OK") { // android.R.string.ok, enabled = isNotEmpty()
                            let finalName = nameField
                            currentPlaylistName = finalName
                            isImporting = true
                            formDismissed = true // TextFieldDialog onDone -> onDismiss()
                            Task { await runImport(finalName: finalName) }
                        }
                        .disabled(nameField.isEmpty)
                    }
                }
                .padding(24)
            } else {
                Color.clear.frame(width: 1, height: 1) // importing / duplicate phase
            }
        }
        .alert("Import playlist", isPresented: $showDuplicateDialog) { // R.string.import_playlist
            Button("Cancel", role: .cancel) { // android.R.string.cancel, enabled !isProcessingDuplicate
                resetState()
                onDismiss()
            }
            .disabled(isProcessingDuplicate)
            Button("Update") { // R.string.update_button: append non-duplicate ids to existing
                isProcessingDuplicate = true
                Task { await resolveDuplicate(updateExisting: true) }
            }
            .disabled(isProcessingDuplicate)
            Button("Import playlist") { // R.string.import_playlist: new playlist, browseId = nil
                isProcessingDuplicate = true
                Task { await resolveDuplicate(updateExisting: false) }
            }
            .disabled(isProcessingDuplicate)
        } message: {
            // Column(CenterHorizontally): already_in_playlist + spinner if processing.
            // Caption: alert message cannot host the spinner; state still tracked.
            Text("Already in playlist:") // R.string.already_in_playlist (EN caption: not in values/)
        }
        // Kotlin duplicate-dialog outside-dismiss: resetState() only (no
        // onDismiss) and only when !isProcessingDuplicate — caption: iOS
        // alert has no outside-tap dismissal to replicate this.
    }

    private func runImport(finalName: String) async {
        do {
            let ids = try await onGetSong()
            songIds = ids
            if ids.isEmpty {
                onMessage("Import failed") // R.string.import_failed
                resetState()
                onDismiss()
                return
            }
            if let browseId, let existingId = await onExistingPlaylistId(browseId) {
                existingPlaylistId = existingId
                isImporting = false
                showDuplicateDialog = true
                return
            }
            _ = try await onCreatePlaylist(finalName, browseId, ids)
            // Kotlin: playlist_synced shown even if playlist row lookup failed
            // (only addSongToPlaylist is conditional) — kept exact.
            onMessage("Playlist synced") // R.string.playlist_synced
            resetState()
            onDismiss()
        } catch {
            onMessage("Import failed: \(error.localizedDescription)") // R.string.import_failed + ": " + (e.message ?: "Unknown error")
            resetState()
            onDismiss()
        }
    }

    private func resolveDuplicate(updateExisting: Bool) async {
        do {
            let ids: [String]
            if let songIds { ids = songIds } else { ids = try await onGetSong() }
            if ids.isEmpty {
                onMessage("Import failed") // R.string.import_failed
                resetState()
                onDismiss()
                return
            }
            if updateExisting {
                guard let existingPlaylistId else { return }
                let ok = try await onUpdateExistingPlaylist(existingPlaylistId, ids)
                // Kotlin: playlist_synced both when nothing new and after
                // inserting; import_failed only when playlist row missing.
                onMessage(ok ? "Playlist synced" : "Import failed")
            } else {
                let ok = try await onCreatePlaylist(currentPlaylistName, nil, ids)
                onMessage(ok ? "Playlist synced" : "Import failed")
            }
            resetState()
            onDismiss()
        } catch {
            onMessage("Import failed: \(error.localizedDescription)")
            resetState()
            onDismiss()
        }
    }
}

// MARK: - ui/menu/LyricsMenu.kt (891 lines)
// Kotlin: LyricsMenu(lyricsProvider, mediaMetadataProvider, onDismiss,
// viewModel). Full-screen dim (black 0.3) tap-to-dismiss + bottom
// HorizontalFloatingToolbar (expanded, vibrant colors, offset -16,
// padding h16 + systemBars bottom) with 4 IconButtons 48dp / icons 24dp:
// edit, refetch (R.drawable.cached), translate, search. Dialogs: edit,
// search, search-results, translate. No provider picker — results carry
// a providerName chip.
struct OTLyricsMenuViewSearchResult: Identifiable {
    var lyrics: String
    var providerName: String
    var id: String { providerName + "|" + lyrics }
}

struct OTLyricsMenuViewLanguage: Identifiable {
    var code: String // e.g. "ENGLISH" (default selectedLanguageCode)
    var name: String
    var id: String { code }
}

struct OTLyricsMenuView: View {
    var song: SongItem
    var lyrics: String? = nil // lyricsProvider()?.lyrics
    var isNetworkAvailable: Bool = true // viewModel.isNetworkAvailable
    var searchResults: [OTLyricsMenuViewSearchResult] = [] // viewModel.results
    var isSearchLoading: Bool = false // viewModel.isLoading
    var languages: [OTLyricsMenuViewLanguage] = [] // TranslatorLanguages.load(context)
    var onUpdateLyrics: (String) -> Void = { _ in } // viewModel.updateLyrics(metadata, text)
    var onRefetchLyrics: () -> Void = {} // viewModel.refetchLyrics(metadata, lyricsEntity)
    var onSearchLyrics: (String, String, String, Int?) -> Void = { _, _, _, _ in } // viewModel.search(id, title, artist, duration)
    var onCancelSearch: () -> Void = {} // viewModel.cancelSearch()
    var onSearchOnline: (String) -> Void = { _ in } // Intent.ACTION_WEB_SEARCH, SearchManager.QUERY = "<artist> <title> lyrics"
    var onTranslateBatch: (String, String) async throws -> String = { text, _ in text } // Translator().translateBlocking(joined, Language(code)).translatedText
    var onConvertHinglish: (String) async throws -> String = { $0 } // HinglishTransliterator.transliterate
    var onMessage: (String) -> Void = { _ in } // Toast.LENGTH_SHORT
    var onDismiss: () -> Void = {}

    @State private var showEditDialog = false
    @State private var showTranslateDialog = false
    @State private var showSearchDialog = false
    @State private var showSearchResultDialog = false
    @State private var toolbarExpanded = true
    @State private var editFieldValue = ""
    @State private var isConvertingHinglish = false
    @State private var titleField = ""
    @State private var artistField = ""
    @State private var expandedItemIndex = -1
    @State private var translateFieldValue = ""
    @State private var selectedLanguageCode = "ENGLISH"
    @State private var isTranslating = false

    private var selectedLanguageName: String {
        languages.first { $0.code == selectedLanguageCode }?.name ?? selectedLanguageCode
    }

    // HinglishTransliterator.hasIndicOrUrduScript (caption: range check
    // approximation — Devanagari..Malayalam, Arabic/Urdu blocks).
    static func hasIndicOrUrduScript(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x0900...0x0D7F).contains(scalar.value) // Indic blocks
                || (0x0600...0x06FF).contains(scalar.value) // Arabic/Urdu
                || (0x0750...0x077F).contains(scalar.value)
                || (0xFB50...0xFDFF).contains(scalar.value)
                || (0xFE70...0xFEFF).contains(scalar.value)
        }
    }

    private var toolbarItems: [OTMenuThemeItem] {
        [
            OTMenuThemeItem(id: "edit", title: "Edit", // R.string.edit (contentDescription)
                            systemImage: "pencil", androidIcon: "edit",
                            action: {
                                editFieldValue = lyrics ?? ""
                                showEditDialog = true
                            }),
            OTMenuThemeItem(id: "refetch", title: "Refetch", // R.string.refetch
                            systemImage: "arrow.triangle.2.circlepath", androidIcon: "cached",
                            action: { onRefetchLyrics(); onDismiss() }),
            OTMenuThemeItem(id: "translate", title: "Translate", // R.string.translate
                            systemImage: "character.bubble", androidIcon: "translate",
                            action: {
                                translateFieldValue = lyrics ?? ""
                                showTranslateDialog = true
                            }),
            OTMenuThemeItem(id: "search", title: "Search", // R.string.search
                            systemImage: "magnifyingglass", androidIcon: "search",
                            action: {
                                titleField = song.title
                                artistField = song.artists.map(\.name).joined(separator: ", ")
                                showSearchDialog = true
                            }),
        ]
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.3) // dim; tap anywhere dismisses (indication = null)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }
            // LazyColumn spacer 12 + bottom padding 80 + systemBars — the
            // menu body itself is empty in Kotlin (toolbar only).
            if toolbarExpanded {
                HStack(spacing: 4) { // contentPadding h8 v4, shapes.extraLarge
                    ForEach(toolbarItems) { item in
                        Button { item.action() } label: {
                            Image(systemName: item.systemImage)
                                .font(.system(size: 24))
                                .frame(width: 48, height: 48)
                        }
                        .accessibilityLabel(item.title)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28))
                .padding(.horizontal, 16)
                .offset(y: -16)
            }
        }
        .sheet(isPresented: $showEditDialog) { editDialog }
        .sheet(isPresented: $showSearchDialog) { searchDialog }
        .sheet(isPresented: $showSearchResultDialog) { searchResultDialog }
        .sheet(isPresented: $showTranslateDialog) { translateDialog }
    }

    // DefaultDialog icon edit, title = song title, Cancel / OK.
    private var editDialog: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(song.title, systemImage: "pencil") // R.drawable.edit
                .font(.title2.weight(.semibold))
                .lineLimit(1)
            TextEditor(text: $editFieldValue) // OutlinedTextField label R.string.lyrics, heightIn 140...300
                .frame(minHeight: 140, maxHeight: 300)
                .overlay(alignment: .topLeading) {
                    if editFieldValue.isEmpty {
                        Text("Lyrics") // R.string.lyrics
                            .foregroundStyle(.secondary)
                            .padding(8)
                    }
                }
            Button {
                convertToHinglish(text: editFieldValue) { converted in
                    editFieldValue = converted
                    onMessage("Converted to Hinglish — tap OK to save") // hardcoded Toast
                }
            } label: {
                if isConvertingHinglish {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small) // 16dp stroke 2
                        Text("Converting to Hinglish...") // hardcoded
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    Label("Convert to Hinglish", systemImage: "character.bubble") // hardcoded / R.drawable.translate 16dp
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .disabled(isConvertingHinglish
                      || editFieldValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            HStack {
                Spacer()
                Button("Cancel") { showEditDialog = false } // android.R.string.cancel
                Button("OK") { // android.R.string.ok
                    onUpdateLyrics(editFieldValue)
                    showEditDialog = false
                }
            }
        }
        .padding(24)
    }

    // DefaultDialog icon search (secondaryContainer circle), title
    // R.string.search_lyrics, connected ToggleButton group:
    // Cancel | Search online | OK.
    private var searchDialog: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label("Search lyrics", systemImage: "magnifyingglass") // R.string.search_lyrics / R.drawable.search
                    .font(.title2.weight(.semibold))
                TextField("Song title", text: $titleField) // R.string.song_title, shapes.extraLarge
                    .textFieldStyle(.roundedBorder)
                TextField("Song artists", text: $artistField) // R.string.song_artists
                    .textFieldStyle(.roundedBorder)
                HStack(spacing: 8) {
                    Button("Cancel") { showSearchDialog = false } // android.R.string.cancel
                        .buttonStyle(.bordered)
                    Button("Search online") { // R.string.search_online
                        showSearchDialog = false
                        onDismiss()
                        onSearchOnline("\(artistField) \(titleField) lyrics")
                    }
                    .buttonStyle(.bordered)
                    Button("OK") { // android.R.string.ok
                        onSearchLyrics(song.id, titleField, artistField, song.duration)
                        showSearchResultDialog = true
                        if !isNetworkAvailable {
                            onMessage("No network connection") // R.string.error_no_internet
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(24)
        }
    }

    // ListDialog of ElevatedCards; tap = dismiss + cancelSearch + updateLyrics.
    private var searchResultDialog: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(searchResults.enumerated()), id: \.element.id) { index, result in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(displayLyrics(result.lyrics))
                            .font(.body)
                            .lineLimit(index == expandedItemIndex ? nil : 3)
                            .truncationMode(.tail)
                        HStack(spacing: 8) {
                            Text(result.providerName) // SuggestionChip
                                .font(.caption)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.secondary.opacity(0.15), in: Capsule())
                            if result.lyrics.hasPrefix("[") || isTtml(result.lyrics) {
                                Label("Synced", systemImage: "arrow.triangle.2.circlepath") // hardcoded / R.drawable.sync AssistChip
                                    .font(.caption)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.secondary.opacity(0.15), in: Capsule())
                            }
                            Spacer()
                            Button {
                                expandedItemIndex = expandedItemIndex == index ? -1 : index
                            } label: {
                                Image(systemName: expandedItemIndex == index
                                      ? "chevron.up" : "chevron.down") // R.drawable.expand_less / expand_more
                            }
                            .accessibilityLabel(expandedItemIndex == index ? "expand_less" : "expand_more")
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: 28)) // shapes.extraLarge
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onDismiss()
                        onCancelSearch()
                        onUpdateLyrics(result.lyrics)
                    }
                }
                if isSearchLoading {
                    ProgressView() // CircularWavyProgressIndicator, padding 24
                        .padding(24)
                }
                if !isSearchLoading && searchResults.isEmpty {
                    VStack(spacing: 12) { // ElevatedCard padding 24
                        Image(systemName: "magnifyingglass") // R.drawable.search, 32dp
                            .font(.system(size: 32))
                        Text("Lyrics not found") // R.string.lyrics_not_found, titleMediumEmphasized, centered
                            .font(.headline)
                            .multilineTextAlignment(.center)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .background(Color.secondary.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: 28))
                    .padding(24)
                }
            }
        }
    }

    // DefaultDialog icon translate, title R.string.translate, Cancel /
    // (spinner | Translate), lyrics field, Hinglish button, language dropdown.
    private var translateDialog: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Label("Translate", systemImage: "character.bubble") // R.string.translate / R.drawable.translate
                    .font(.title2.weight(.semibold))
                TextEditor(text: $translateFieldValue) // label R.string.lyrics, heightIn 80...220
                    .frame(minHeight: 80, maxHeight: 220)
                    .overlay(alignment: .topLeading) {
                        if translateFieldValue.isEmpty {
                            Text("Lyrics").foregroundStyle(.secondary).padding(8)
                        }
                    }
                Button {
                    // Translate-dialog Hinglish: saves immediately + closes.
                    convertToHinglish(text: translateFieldValue) { converted in
                        onUpdateLyrics(converted)
                        showTranslateDialog = false
                        onMessage("Converted lyrics to Hinglish") // hardcoded Toast
                    }
                } label: {
                    Label("Convert to Hinglish", systemImage: "character.bubble")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(isTranslating
                          || translateFieldValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                HStack(spacing: 12) { // padding top 12 in Kotlin (Spacer 12)
                    Text("Language") // R.string.language_label, width 96
                        .frame(width: 96, alignment: .leading)
                    Menu {
                        ForEach(languages) { language in
                            Button(language.name) { selectedLanguageCode = language.code }
                        }
                    } label: {
                        HStack {
                            Text(selectedLanguageName)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                        }
                        .padding(10)
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.4)))
                    }
                }
                .padding(.top, 2)
                HStack {
                    Spacer()
                    Button("Cancel") { showTranslateDialog = false } // android.R.string.cancel
                    if isTranslating {
                        ProgressView().controlSize(.small) // CircularWavyProgressIndicator 20dp
                    } else {
                        Button("Translate") { runTranslate() } // R.string.translate
                    }
                }
            }
            .padding(24)
        }
    }

    private func convertToHinglish(text: String, onConverted: @escaping (String) -> Void) {
        guard Self.hasIndicOrUrduScript(text) else {
            onMessage("Lyrics are already in Roman / English script") // hardcoded Toast
            return
        }
        isConvertingHinglish = true
        isTranslating = true // translate dialog reuses isTranslating for this
        Task {
            do {
                let converted = try await onConvertHinglish(text)
                onConverted(converted)
            } catch {
                onMessage("Hinglish conversion failed: \(error.localizedDescription)") // hardcoded Toast
            }
            isConvertingHinglish = false
            isTranslating = false
        }
    }

    // Timestamp-preserving translation (exact Kotlin algorithm):
    // strip [mm:ss.xx] stamps, batch contents joined by <<<SEP-UUID>>>
    // (max 4000 chars / 50 items per request), fall back to per-line
    // translation when the separator split count mismatches, re-attach stamps.
    private func runTranslate() {
        isTranslating = true
        let inputText = translateFieldValue
        let languageCode = selectedLanguageCode
        let languageName = selectedLanguageName
        Task {
            do {
                if languages.isEmpty && languageCode.isEmpty {
                    onMessage("Unsupported language: \(languageName)") // hardcoded Toast
                    isTranslating = false
                    return
                }
                let translated = try await translatePreservingTimestamps(
                    inputText, languageCode: languageCode)
                onUpdateLyrics(translated)
                showTranslateDialog = false
            } catch {
                onMessage("Translation failed: \(error.localizedDescription)") // R.string.translation_failed + ": " + message
            }
            isTranslating = false
        }
    }

    private func translatePreservingTimestamps(_ inputText: String,
                                               languageCode: String) async throws -> String {
        let lines = inputText.components(separatedBy: "\n")
        var contents: [String?] = []
        var stampsFor: [String?] = []
        for line in lines {
            let trimmed = line.replacingOccurrences(
                of: "\\s+$", with: "", options: .regularExpression)
            if let match = trimmed.range(
                of: "^((?:\\[[0-9]{2}:[0-9]{2}(?:\\.[0-9]+)?\\])+) ",
                options: .regularExpression)
                ?? trimmed.range(
                    of: "^((?:\\[[0-9]{2}:[0-9]{2}(?:\\.[0-9]+)?\\])+)",
                    options: .regularExpression) {
                let stamps = String(trimmed[match]).trimmingCharacters(in: .whitespaces)
                let content = String(trimmed[match.upperBound...])
                    .trimmingCharacters(in: .whitespaces)
                stampsFor.append(stamps)
                contents.append(content.isEmpty ? nil : content)
            } else {
                stampsFor.append(nil)
                contents.append(trimmed.isEmpty ? nil : trimmed)
            }
        }
        let translatableIndices = contents.enumerated()
            .compactMap { $0.element != nil ? $0.offset : nil }
        var translatedMap: [Int: String] = [:]
        if !translatableIndices.isEmpty {
            var separator = "<<<SEP-\(UUID().uuidString)>>>"
            while contents.contains(where: { $0?.contains(separator) == true }) {
                separator = "<<<SEP-\(UUID().uuidString)>>>"
            }
            let maxCharsPerRequest = 4000
            let maxItemsPerBatch = 50
            var cursor = 0
            while cursor < translatableIndices.count {
                var currentChars = 0
                var batchIndices: [Int] = []
                while cursor < translatableIndices.count
                        && batchIndices.count < maxItemsPerBatch {
                    let idx = translatableIndices[cursor]
                    let pieceLength = contents[idx]?.count ?? 0
                    if batchIndices.isEmpty
                        || currentChars + pieceLength + separator.count <= maxCharsPerRequest {
                        batchIndices.append(idx)
                        currentChars += pieceLength + separator.count
                        cursor += 1
                    } else { break }
                }
                let batchTexts = batchIndices.map { contents[$0] ?? "" }
                let joined = batchTexts.joined(separator: separator)
                let translatedJoined = try await onTranslateBatch(joined, languageCode)
                let parts = translatedJoined.components(separatedBy: separator)
                if parts.count == batchTexts.count {
                    for i in batchIndices.indices {
                        translatedMap[batchIndices[i]] = parts[i]
                    }
                } else {
                    for idx in batchIndices {
                        let original = contents[idx] ?? ""
                        translatedMap[idx] = (try? await onTranslateBatch(original, languageCode))
                            ?? original
                    }
                }
            }
        }
        var out: [String] = []
        for i in contents.indices {
            let stamp = stampsFor[i]
            if let content = contents[i] {
                let translatedText = translatedMap[i] ?? content
                out.append(stamp.map { "\($0) \(translatedText)" } ?? translatedText)
            } else {
                out.append(stamp ?? "")
            }
        }
        return out.joined(separator: "\n")
    }

    private func isTtml(_ raw: String) -> Bool {
        raw.contains("<tt") // LyricsUtils.isTtml (caption: simplified check)
    }

    // displayLyrics: TTML -> parsed line texts; LRC -> parsed line texts;
    // else raw. Caption: simplified stripping vs LyricsUtils parsers.
    private func displayLyrics(_ rawLyrics: String) -> String {
        let raw = rawLyrics.trimmingCharacters(in: .whitespacesAndNewlines)
        if isTtml(raw) {
            return raw.replacingOccurrences(of: "<[^>]+>", with: "\n",
                                            options: .regularExpression)
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
        }
        if raw.hasPrefix("[") {
            return raw.components(separatedBy: "\n").map { line in
                line.replacingOccurrences(
                    of: "^(\\[[0-9]{2}:[0-9]{2}(?:\\.[0-9]+)?\\])+\\s?",
                    with: "", options: .regularExpression)
            }.joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return raw
    }
}

// MARK: - ui/menu/PlayerMenu.kt (1389 lines)
// Kotlin: ColumnScope.PlayerMenu(mediaMetadata, navController,
// playerBottomSheetState, isQueueTrigger = false, onShowDetailsDialog,
// onDismiss, modifier). Null metadata -> renders nothing. Sub-dialogs:
// AddToPlaylistDialog, select-artist ListDialog, TempoPitchDialog,
// EqualizerDialog. No sleep-timer item exists in this file.
enum OTPlayerMenuViewDownloadState {
    case stopped, queued, downloading, completed // Download.STATE_*
}

struct OTPlayerMenuView: View {
    var song: SongItem? // mediaMetadata; nil -> empty (Kotlin early return)
    var isQueueTrigger: Bool = false
    var isLocalSong: Bool = false // librarySong.song.isLocal
    var downloadState: OTPlayerMenuViewDownloadState = .stopped
    var artistSeparators: String = ",;/&" // ArtistSeparatorsKey
    var artistThumbnailURLs: [String: URL] = [:]
    var externalDownloaderEnabled: Bool = false // ExternalDownloaderEnabledKey
    var externalDownloaderPackage: String = "" // ExternalDownloaderPackageKey
    var isInSpeedDial: Bool = false // id in SpeedDialSongIdsKey (max 24, distinct)
    var volume: Double = 0.5 // playerConnection.service.playerVolume (0...1)
    var playbackSpeed: Double = 1 // playbackParameters.speed
    var playbackPitch: Double = 1 // playbackParameters.pitch
    var addToPlaylistPlaylists: [OTAddToPlaylistDialogViewPlaylist] = []
    var equalizer: OTPlayerMenuViewEqualizerSheet = OTPlayerMenuViewEqualizerSheet()
    var onVolumeChange: (Double) -> Void = { _ in }
    var onStartRadio: () -> Void = {} // playerConnection.startRadioSeamlessly()
    var onToggleSpeedDial: () -> Void = {} // rewrite SpeedDialSongIdsKey joinToString(",")
    var onCopyLink: (String) -> Void = { _ in } // ClipboardManager setPrimaryClip
    var onMusicTogether: () -> Void = {} // navigate("settings/music_together") + sheet collapse
    var onAlwaysOnDisplay: () -> Void = {} // navigate("always_on_display") + collapseSoft()
    var onViewArtist: (String) -> Void = { _ in } // navigate("artist/<id>")
    var onViewAlbum: (String) -> Void = { _ in } // navigate("album/<id>")
    var onDownload: () -> Void = {} // insert(metadata) + sendAddDownload(customCacheKey = id, data = title bytes)
    var onRemoveDownload: () -> Void = {} // sendRemoveDownload; also tap while downloading
    var onOpenExternalDownloader: (String, String) -> Bool = { _, _ in false } // ACTION_VIEW setPackage + NEW_TASK; false = ActivityNotFoundException
    var onShowDetailsDialog: () -> Void = {}
    var onApplyPlaybackParameters: (Double, Double) -> Void = { _, _ in } // PlaybackParameters(speed, pitch)
    var onGetSongForPlaylist: (OTAddToPlaylistDialogViewPlaylist) async -> [String] = { _ in [] }
    var onAddComplete: (Int, [String]) -> Void = { _, _ in }
    var onMessage: (String) -> Void = { _ in } // Toast
    var onDismiss: () -> Void = {}

    @State private var showChoosePlaylistDialog = false
    @State private var showSelectArtistDialog = false
    @State private var showPitchTempoDialog = false
    @State private var showEqualizerDialog = false
    @State private var speedDialOverride: Bool? = nil
    @State private var volumeOverride: Double? = nil

    private var localSong: Bool { isLocalSong || (song?.isLocal ?? false) }
    private var inSpeedDial: Bool { speedDialOverride ?? isInSpeedDial }

    // artists = metadata.artists.filter { it.id != null }, then split.
    private func splitArtists(_ song: SongItem) -> [OTAlbumMenuViewSplitArtist] {
        let artists = song.artists.filter { $0.id != nil }
        if artistSeparators.isEmpty {
            return artists.map {
                OTAlbumMenuViewSplitArtist(name: $0.name, originalArtist: $0,
                                           thumbnailURL: $0.id.flatMap { artistThumbnailURLs[$0] })
            }
        }
        let separators = CharacterSet(charactersIn: artistSeparators)
        return artists.flatMap { artist -> [OTAlbumMenuViewSplitArtist] in
            let parts = artist.name.components(separatedBy: separators)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            if parts.count > 1 {
                return parts.enumerated().map { index, name in
                    OTAlbumMenuViewSplitArtist(
                        name: name, originalArtist: index == 0 ? artist : nil,
                        thumbnailURL: index == 0 ? artist.id.flatMap { artistThumbnailURLs[$0] } : nil)
                }
            }
            return [OTAlbumMenuViewSplitArtist(name: artist.name, originalArtist: artist,
                                                thumbnailURL: artist.id.flatMap { artistThumbnailURLs[$0] })]
        }
    }

    var body: some View {
        if let song {
            content(song)
        }
    }

    @ViewBuilder
    private func content(_ song: SongItem) -> some View {
        ScrollView { // LazyColumn weight(1), bottom 8 + systemBars inset
            VStack(alignment: .leading, spacing: 0) {
                // Now Playing header: Surface RoundedCornerShape(28)
                // surfaceContainerLow, padding h14 v12, thumb 56 rounded-16
                // (music_note placeholder), label / title (marquee) / subtitle.
                HStack(spacing: 14) {
                    if let url = song.thumbnailURL {
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFill()
                        } placeholder: { Color.secondary.opacity(0.2) }
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.secondary.opacity(0.2))
                            Image(systemName: "music.note") // R.drawable.music_note, 22dp
                                .font(.system(size: 22))
                                .foregroundStyle(.secondary)
                        }
                        .frame(width: 56, height: 56)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Now playing") // R.string.now_playing, labelLarge, primary (EN caption: not in values/)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                        Text(song.title.isEmpty ? "No title" : song.title) // R.string.no_title fallback, titleMedium SemiBold, basicMarquee (caption: ellipsis)
                            .font(.headline)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        let subtitle = song.artists.map(\.name).joined(separator: " • ")
                        if !subtitle.isEmpty {
                            Text(subtitle) // bodyMedium, onSurfaceVariant, basicMarquee
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color.secondary.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 28))
                if !isQueueTrigger { // volume only outside queue
                    Spacer().frame(height: 12)
                    OTPlayerMenuViewVolumeCard(
                        volume: volumeOverride ?? volume,
                        onVolumeChange: { newVolume in
                            volumeOverride = newVolume
                            onVolumeChange(newVolume)
                        })
                }
                Spacer().frame(height: 16)
                // Quick actions grid (listOfNotNull, padding h16 v12).
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3),
                          spacing: 12) {
                    ForEach(gridItems(song)) { item in
                        Button { item.action() } label: {
                            VStack(spacing: 6) {
                                Image(systemName: item.systemImage)
                                    .font(.system(size: 28))
                                    .foregroundStyle(.secondary)
                                Text(item.title)
                                    .font(.caption)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                Spacer().frame(height: 12)
                // Artist / Album section.
                let split = splitArtists(song)
                if !localSong && (!split.isEmpty || song.album != nil) {
                    VStack(spacing: 0) {
                        if !split.isEmpty {
                            menuRow(OTMenuThemeItem(
                                id: "view_artist", title: "View artist", // R.string.view_artist
                                systemImage: "music.mic", androidIcon: "artist",
                                action: {
                                    if split.count == 1,
                                       let artist = split[0].originalArtist, let id = artist.id {
                                        onDismiss()
                                        onViewArtist(id)
                                    } else {
                                        showSelectArtistDialog = true
                                    }
                                }))
                        }
                        if !split.isEmpty && song.album != nil {
                            Divider().padding(.leading, 56) // MenuDivider(inset: 56)
                        }
                        if let album = song.album, let albumId = album.id {
                            menuRow(OTMenuThemeItem(
                                id: "view_album", title: "View album", // R.string.view_album
                                systemImage: "square.stack", androidIcon: "album",
                                action: {
                                    onDismiss()
                                    onViewAlbum(albumId)
                                }))
                        }
                    }
                    .padding(.vertical, 6)
                    Spacer().frame(height: 12)
                }
                // Download section (hidden for local files).
                if !localSong {
                    VStack(spacing: 0) {
                        menuRow(downloadItem)
                        if externalDownloaderEnabled {
                            Divider().padding(.leading, 56)
                            menuRow(OTMenuThemeItem(
                                id: "open_with_downloader",
                                title: "Open with Downloader", // R.string.open_with_downloader
                                systemImage: "arrow.down.circle", androidIcon: "download",
                                action: {
                                    onDismiss()
                                    let url = "https://music.youtube.com/watch?v=\(song.id)"
                                    if externalDownloaderPackage.trimmingCharacters(in: .whitespaces).isEmpty {
                                        onMessage("No external downloader configured. Set one in Settings → Player.") // R.string.external_downloader_not_configured, LENGTH_LONG
                                        return
                                    }
                                    if !onOpenExternalDownloader(url, externalDownloaderPackage) {
                                        onMessage("External downloader app is not installed") // R.string.external_downloader_not_installed
                                    }
                                }))
                        }
                    }
                    .padding(.vertical, 6)
                }
                // Details / Equalizer / Tempo section.
                VStack(spacing: 0) {
                    if !localSong {
                        menuRow(OTMenuThemeItem(
                            id: "details", title: "Details", // R.string.details
                            systemImage: "info.circle", androidIcon: "info",
                            action: { onShowDetailsDialog(); onDismiss() }))
                    }
                    if !isQueueTrigger {
                        Divider().padding(.leading, 56) // Kotlin emits divider even when Details hidden (local song)
                        menuRow(OTMenuThemeItem(
                            id: "equalizer", title: "Equalizer", // R.string.equalizer
                            systemImage: "slider.vertical.3", androidIcon: "equalizer",
                            action: { showEqualizerDialog = true }))
                        Divider().padding(.leading, 56)
                        menuRow(OTMenuThemeItem(
                            id: "tempo_and_pitch",
                            title: "Tempo and Pitch", // R.string.tempo_and_pitch
                            subtitle: "x\(OTPlayerMenuViewTempoPitchSheet.formatMultiplier(playbackSpeed)) • x\(OTPlayerMenuViewTempoPitchSheet.formatMultiplier(playbackPitch))",
                            systemImage: "gauge.with.dots.needle.33percent",
                            androidIcon: "speed",
                            action: { showPitchTempoDialog = true }))
                    }
                }
                .padding(.vertical, 6)
            }
            .padding(.bottom, 8)
        }
        .sheet(isPresented: $showChoosePlaylistDialog) {
            OTAddToPlaylistDialogView(
                playlists: addToPlaylistPlaylists,
                onGetSong: { playlist in
                    // Kotlin: insert(metadata); browseId -> YouTube.addToPlaylist;
                    // returns listOf(metadata.id).
                    let ids = await onGetSongForPlaylist(playlist)
                    return ids.isEmpty ? [song.id] : ids
                },
                onDismiss: { showChoosePlaylistDialog = false },
                onAddComplete: { _, names in
                    onMessage(names.count == 1
                              ? "Added to \(names[0])" // R.string.added_to_playlist
                              : "Added to \(names.count) playlists") // R.string.added_to_n_playlists
                    onAddComplete(1, names)
                })
        }
        .sheet(isPresented: $showSelectArtistDialog) {
            List {
                ForEach(splitArtists(song)) { splitArtist in
                    Button {
                        if let artist = splitArtist.originalArtist, let id = artist.id {
                            onViewArtist(id)
                            showSelectArtistDialog = false
                            onDismiss() // + playerBottomSheetState.collapseSoft()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            if let url = splitArtist.thumbnailURL {
                                AsyncImage(url: url) { image in
                                    image.resizable().scaledToFill()
                                } placeholder: { Color.secondary.opacity(0.2) }
                                .frame(width: 40, height: 40)
                                .clipShape(Circle())
                            } else {
                                ZStack {
                                    Circle().fill(Color.secondary.opacity(0.2))
                                    Image(systemName: "music.note") // R.drawable.music_note, 18dp
                                        .font(.system(size: 18))
                                        .foregroundStyle(.secondary)
                                }
                                .frame(width: 40, height: 40)
                            }
                            Text(splitArtist.name).lineLimit(1).truncationMode(.tail)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.plain)
        }
        .sheet(isPresented: $showPitchTempoDialog) {
            OTPlayerMenuViewTempoPitchSheet(
                initialSpeed: playbackSpeed,
                initialPitch: playbackPitch,
                onApply: onApplyPlaybackParameters,
                onDismiss: { showPitchTempoDialog = false })
        }
        .sheet(isPresented: $showEqualizerDialog) { equalizerSheet }
    }

    private var equalizerSheet: OTPlayerMenuViewEqualizerSheet {
        var sheet = equalizer
        sheet.onDismiss = { showEqualizerDialog = false }
        return sheet
    }

    private func menuRow(_ item: OTMenuThemeItem) -> some View {
        Button { item.action() } label: { OTMenuThemeRow(item: item) }
            .buttonStyle(.plain)
            .disabled(!item.isEnabled)
    }

    private var downloadItem: OTMenuThemeItem {
        switch downloadState {
        case .completed:
            return OTMenuThemeItem(
                id: "remove_download", title: "Remove download", // R.string.remove_download, error tint
                systemImage: "arrow.down.circle.fill", androidIcon: "offline",
                isDestructive: true, action: { onRemoveDownload() })
        case .queued, .downloading:
            // Kotlin leading = CircularProgressIndicator(24dp, stroke 2).
            return OTMenuThemeItem(
                id: "downloading", title: "Downloading", // R.string.downloading
                systemImage: "arrow.down.circle.dotted", androidIcon: "offline",
                action: { onRemoveDownload() })
        case .stopped:
            return OTMenuThemeItem(
                id: "download", title: "Download", // R.string.action_download
                systemImage: "arrow.down.circle", androidIcon: "download",
                action: { onDownload() })
        }
    }

    private func gridItems(_ song: SongItem) -> [OTMenuThemeItem] {
        var items: [OTMenuThemeItem] = []
        if !localSong { // radio doesn't apply to on-device files
            items.append(OTMenuThemeItem(
                id: "start_radio", title: "Start radio", // R.string.start_radio
                systemImage: "dot.radiowaves.left.and.right", androidIcon: "radio",
                action: {
                    onMessage("Starting radio") // R.string.starting_radio Toast (EN caption: not in values/)
                    onStartRadio()
                    onDismiss()
                }))
        }
        items.append(OTMenuThemeItem(
            id: "add_to_playlist", title: "Add to playlist", // R.string.add_to_playlist
            systemImage: "text.badge.plus", androidIcon: "playlist_add",
            action: { showChoosePlaylistDialog = true }))
        items.append(OTMenuThemeItem(
            id: "speed_dial",
            title: inSpeedDial ? "Remove from speed dial" : "Pin to speed dial", // R.string.remove_from_speed_dial / pin_to_speed_dial
            systemImage: inSpeedDial ? "bookmark.fill" : "bookmark",
            androidIcon: inSpeedDial ? "bookmark_filled" : "bookmark",
            action: {
                speedDialOverride = !inSpeedDial
                onToggleSpeedDial()
                onDismiss()
            }))
        if !localSong {
            items.append(OTMenuThemeItem(
                id: "copy_link", title: "Copy link", // R.string.copy_link
                systemImage: "link", androidIcon: "link",
                action: {
                    onCopyLink("https://music.youtube.com/watch?v=\(song.id)")
                    onMessage("Link copied to clipboard") // R.string.link_copied Toast (EN caption: not in values/)
                    onDismiss()
                }))
        }
        items.append(OTMenuThemeItem(
            id: "music_together", title: "OpenTune Music Together", // R.string.music_together
            systemImage: "flame", androidIcon: "fire",
            action: { onDismiss(); onMusicTogether() }))
        items.append(OTMenuThemeItem(
            id: "always_on_display", title: "Always On Display", // hardcoded in Kotlin
            systemImage: "moon", androidIcon: "dark_mode",
            action: { onDismiss(); onAlwaysOnDisplay() }))
        return items
    }
}

// PlayerVolumeCard + VolumeSliderL (private in Kotlin).
struct OTPlayerMenuViewVolumeCard: View {
    var volume: Double
    var onVolumeChange: (Double) -> Void = { _ in }

    @State private var previousVolume: Double = 0.5
    @State private var sliderValue: Double = 0.5
    @State private var isDragging = false

    private var safeVolume: Double { min(max(volume, 0), 1) }
    private var isMuted: Bool { safeVolume == 0 }

    var body: some View {
        VStack(spacing: 12) { // Surface rounded 28, padding h14 v14, spacedBy 12
            HStack {
                Text("Volume") // R.string.volume, titleSmall
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int((safeVolume * 100).rounded()))%")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }
            HStack(spacing: 12) { // inner Surface rounded 18, padding h12 v10
                Button {
                    if isMuted {
                        onVolumeChange(previousVolume > 0 ? previousVolume : 0.5)
                    } else {
                        if safeVolume > 0 { previousVolume = safeVolume }
                        onVolumeChange(0)
                    }
                } label: {
                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 18)) // R.drawable.volume_off / volume_up, 24dp button
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                .accessibilityLabel(isMuted ? "volume_off" : "volume_up")
                Slider(value: Binding(
                    get: { sliderValue },
                    set: { newValue in
                        isDragging = true
                        let coerced = min(max(newValue, 0), 1)
                        sliderValue = coerced
                        if coerced > 0 { previousVolume = coerced }
                        onVolumeChange(coerced)
                    }), in: 0...1) { editing in
                    if !editing { isDragging = false }
                }
                .frame(height: 36)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.secondary.opacity(0.15),
                        in: RoundedRectangle(cornerRadius: 18))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(Color.secondary.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 28))
        .onAppear { sliderValue = safeVolume }
        .onChange(of: safeVolume) { _, newValue in
            if !isDragging { sliderValue = newValue } // LaunchedEffect(safeValue)
        }
    }
}

// TempoPitchDialog (public in Kotlin) + PitchMode + math helpers.
// TempoMin/Max = PitchMin/Max = 0.25...2; slider is a shaped curve
// (pow 2.2) around 1.0; pitch modes Semitones (-12...12, steps 23) /
// Multiplier. Reset (dismissButton) vs OK (confirmButton).
struct OTPlayerMenuViewTempoPitchSheet: View {
    var initialSpeed: Double = 1
    var initialPitch: Double = 1
    var onApply: (Double, Double) -> Void = { _, _ in }
    var onDismiss: () -> Void = {}

    private enum PitchMode { case semitones, multiplier }
    @State private var tempo: Double = 1
    @State private var pitch: Double = 1
    @State private var pitchMode: PitchMode = .semitones
    @State private var didInitialize = false

    static let tempoMin = 0.25
    static let tempoMax = 2.0
    static let pitchMin = 0.25
    static let pitchMax = 2.0

    static func safeCoerceIn(_ value: Double, _ minValue: Double,
                             _ maxValue: Double, fallback: Double) -> Double {
        min(max(value.isFinite ? value : fallback, minValue), maxValue)
    }
    static func quantize(_ value: Double, step: Double) -> Double {
        step <= 0 ? value : max((value / step).rounded() * step, 0)
    }
    static func pitchToSemitones(_ pitch: Double) -> Int {
        let safe = max(safeCoerceIn(pitch, pitchMin, pitchMax, fallback: 1), 0.0001)
        return min(max(Int((12 * log2(safe)).rounded()), -12), 12)
    }
    static func semitonesToPitch(_ semitones: Int) -> Double {
        min(max(pow(2, Double(semitones) / 12), pitchMin), pitchMax)
    }
    static func isPitchSemitoneAligned(_ pitch: Double) -> Bool {
        let safe = max(safeCoerceIn(pitch, pitchMin, pitchMax, fallback: 1), 0.0001)
        let semitones = Int((12 * log2(safe)).rounded())
        return abs(pow(2, Double(semitones) / 12) - pitch) < 0.0015
    }
    static func formatMultiplier(_ multiplier: Double) -> String {
        String(format: "%.2f", multiplier)
    }
    static func sliderToMultiplier(_ slider: Double) -> Double {
        let t = min(max(slider, 0), 1)
        let y = (t - 0.5) * 2
        let curve = 2.2
        let absY = pow(abs(y), curve)
        let shaped = y > 0 ? absY : (y < 0 ? -absY : 0)
        let exponent = y < 0 ? 2 * shaped : shaped
        return min(max(pow(2, exponent), tempoMin), tempoMax)
    }
    static func multiplierToSlider(_ multiplier: Double) -> Double {
        let m = min(max(multiplier, tempoMin), tempoMax)
        let log = log2(m)
        let curve = 2.2
        let shaped = m < 1 ? log / 2 : log
        let absShaped = pow(abs(shaped), 1 / curve)
        let y = shaped > 0 ? absShaped : (shaped < 0 ? -absShaped : 0)
        return min(max(0.5 + y / 2, 0), 1)
    }

    private func apply(_ speed: Double, _ pitchMultiplier: Double) {
        onApply(min(max(speed, Self.tempoMin), Self.tempoMax),
                min(max(pitchMultiplier, Self.pitchMin), Self.pitchMax))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { // padding h24 v12, spacedBy 18
                Text("Tempo and Pitch") // R.string.tempo_and_pitch (AlertDialog title)
                    .font(.title2.weight(.semibold))
                HStack(spacing: 14) {
                    Image(systemName: "gauge.with.dots.needle.33percent") // R.drawable.speed, 28dp
                        .font(.system(size: 28))
                    Text("Tempo") // R.string.tempo, titleMedium
                        .font(.headline)
                    Spacer()
                    Text("x\(Self.formatMultiplier(tempo))")
                        .font(.headline)
                }
                multiplierRow(value: tempo, minValue: Self.tempoMin,
                              maxValue: Self.tempoMax) { updated in
                    tempo = updated
                    apply(tempo, pitch)
                }
                presetChips(values: [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2],
                            selected: tempo) { preset in
                    tempo = preset
                    apply(tempo, pitch)
                }
                Divider()
                HStack(spacing: 14) {
                    Image(systemName: "tuningfork") // R.drawable.discover_tune, 28dp
                        .font(.system(size: 28))
                    Text("Pitch") // R.string.pitch
                        .font(.headline)
                    Spacer()
                    Text(pitchMode == .semitones
                         ? semitoneLabel(Self.pitchToSemitones(pitch))
                         : "x\(Self.formatMultiplier(pitch))")
                        .font(.headline)
                }
                HStack(spacing: 8) {
                    chip(title: "st", selected: pitchMode == .semitones) { // R.string.pitch_mode_semitones_short
                        pitchMode = .semitones
                    }
                    chip(title: "x", selected: pitchMode == .multiplier) { // R.string.pitch_mode_multiplier_short
                        pitchMode = .multiplier
                    }
                    Spacer()
                }
                if pitchMode == .semitones {
                    let currentSemitones = Self.pitchToSemitones(pitch)
                    Slider(value: Binding(
                        get: { Double(currentSemitones) },
                        set: { slider in
                            let semitones = min(max(Int(slider.rounded()), -12), 12)
                            let updated = Self.semitonesToPitch(semitones)
                            if abs(updated - pitch) >= 0.0005 {
                                pitch = updated
                                apply(tempo, pitch)
                            }
                        }), in: -12...12, step: 1) // steps = 23
                    HStack(spacing: 8) {
                        ForEach([-12, -7, -5, 0, 5, 7, 12], id: \.self) { preset in
                            chip(title: semitoneLabel(preset),
                                 selected: currentSemitones == preset) {
                                pitch = Self.semitonesToPitch(preset)
                                apply(tempo, pitch)
                            }
                        }
                        Spacer()
                    }
                } else {
                    multiplierRow(value: pitch, minValue: Self.pitchMin,
                                  maxValue: Self.pitchMax) { updated in
                        pitch = updated
                        apply(tempo, pitch)
                    }
                    presetChips(values: [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2],
                                selected: pitch) { preset in
                        pitch = preset
                        apply(tempo, pitch)
                    }
                }
                HStack {
                    Button("Reset") { // R.string.reset (dismissButton; does not dismiss)
                        tempo = 1
                        pitch = 1
                        apply(tempo, pitch)
                    }
                    Spacer()
                    Button("OK") { onDismiss() } // android.R.string.ok (confirmButton)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .onAppear {
            guard !didInitialize else { return }
            didInitialize = true
            tempo = Self.safeCoerceIn(initialSpeed, Self.tempoMin, Self.tempoMax, fallback: 1)
            pitch = Self.safeCoerceIn(initialPitch, Self.pitchMin, Self.pitchMax, fallback: 1)
            pitchMode = Self.isPitchSemitoneAligned(pitch) ? .semitones : .multiplier
        }
    }

    private func semitoneLabel(_ semitones: Int) -> String {
        "\(semitones > 0 ? "+" : "")\(semitones)"
    }

    private func chip(title: String, selected: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(selected ? Color.accentColor.opacity(0.3)
                            : Color.secondary.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func presetChips(values: [Double], selected: Double,
                             onPick: @escaping (Double) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(values, id: \.self) { preset in
                    chip(title: "x\(Self.formatMultiplier(preset))",
                         selected: abs(selected - preset) < 0.005) {
                        onPick(preset)
                    }
                }
            }
        }
    }

    // [-] slider [+] row, step 0.01 quantized.
    private func multiplierRow(value: Double, minValue: Double, maxValue: Double,
                               onChange: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 10) {
            Button {
                onChange(Self.quantize(min(max(value - 0.01, minValue), maxValue), step: 0.01))
            } label: {
                Image(systemName: "minus") // R.drawable.remove
            }
            .disabled(value <= minValue)
            Slider(value: Binding(
                get: { Self.multiplierToSlider(value) },
                set: { slider in
                    let updated = Self.quantize(Self.sliderToMultiplier(slider), step: 0.01)
                    if abs(updated - value) >= 0.005 { onChange(updated) }
                }), in: 0...1)
            Button {
                onChange(Self.quantize(min(max(value + 0.01, minValue), maxValue), step: 0.01))
            } label: {
                Image(systemName: "plus") // R.drawable.add
            }
            .disabled(value >= maxValue)
        }
    }
}

// EqualizerDialog + EqSection + EqToggleSliderRow + JSON helpers.
// Full-screen Dialog; TopAppBar title R.string.equalizer, close icon,
// enable Switch. Caption: Android AudioEffect system panel / ExoPlayer
// EQ capabilities have no iOS equivalent — parent supplies caps/state
// and applies changes (AVAudioEngine EQ) via closures.
struct OTPlayerMenuViewEqProfile: Codable, Identifiable {
    var id: String
    var name: String
    var bandCenterFreqHz: [Int] = []
    var bandLevelsMb: [Int] = []
    var outputGainMb: Int = 0
    var bassBoostStrength: Int = 0
    var virtualizerStrength: Int = 0

    enum CodingKeys: String, CodingKey {
        case id, name, bandCenterFreqHz, bandLevelsMb
        case outputGainMb, bassBoostStrength, virtualizerStrength
    }
    init(id: String, name: String, bandCenterFreqHz: [Int] = [],
         bandLevelsMb: [Int] = [], outputGainMb: Int = 0,
         bassBoostStrength: Int = 0, virtualizerStrength: Int = 0) {
        self.id = id; self.name = name
        self.bandCenterFreqHz = bandCenterFreqHz
        self.bandLevelsMb = bandLevelsMb
        self.outputGainMb = outputGainMb
        self.bassBoostStrength = bassBoostStrength
        self.virtualizerStrength = virtualizerStrength
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        bandCenterFreqHz = try c.decodeIfPresent([Int].self, forKey: .bandCenterFreqHz) ?? []
        bandLevelsMb = try c.decodeIfPresent([Int].self, forKey: .bandLevelsMb) ?? []
        outputGainMb = try c.decodeIfPresent(Int.self, forKey: .outputGainMb) ?? 0
        bassBoostStrength = try c.decodeIfPresent(Int.self, forKey: .bassBoostStrength) ?? 0
        virtualizerStrength = try c.decodeIfPresent(Int.self, forKey: .virtualizerStrength) ?? 0
    }
}

struct OTPlayerMenuViewEqualizerSheet: View {
    var bandCount: Int = 0 // eqCapabilities.bandCount; 0/nil caps -> waiting state
    var centerFreqHz: [Int] = []
    var minBandLevelMb: Int = -1500
    var maxBandLevelMb: Int = 1500
    var systemPresets: [String] = []
    var initialEqEnabled: Bool = false // EqualizerEnabledKey
    var initialSelectedProfileId: String = "flat" // EqualizerSelectedProfileIdKey
    var initialBandLevelsMb: [Int] = [] // EqualizerBandLevelsMbKey decoded
    var initialOutputGainEnabled: Bool = false
    var initialOutputGainMb: Int = 0
    var initialBassBoostEnabled: Bool = false
    var initialBassBoostStrength: Int = 0
    var initialVirtualizerEnabled: Bool = false
    var initialVirtualizerStrength: Int = 0
    var initialProfiles: [OTPlayerMenuViewEqProfile] = [] // EqualizerCustomProfilesJsonKey decoded
    var onEqEnabledChange: (Bool) -> Void = { _ in }
    var onSelectedProfileIdChange: (String) -> Void = { _ in }
    var onBandLevelsChange: ([Int]) -> Void = { _ in }
    var onOutputGainChange: (Bool, Int) -> Void = { _, _ in }
    var onBassBoostChange: (Bool, Int) -> Void = { _, _ in }
    var onVirtualizerChange: (Bool, Int) -> Void = { _, _ in }
    var onProfilesChange: ([OTPlayerMenuViewEqProfile]) -> Void = { _ in }
    var onApplyFlatPreset: () -> Void = {} // service.applyEqFlatPreset()
    var onApplySystemPreset: (Int) -> Void = { _ in } // service.applySystemEqPreset(index)
    var onOpenSystemEqualizer: () -> Void = {} // AudioEffect.ACTION_DISPLAY_AUDIO_EFFECT_CONTROL_PANEL (caption: Android-only)
    var onMessage: (String) -> Void = { _ in } // Toast
    var onDismiss: () -> Void = {}

    @State private var eqEnabled = false
    @State private var selectedProfileId = "flat"
    @State private var bandLevelsMb: [Int] = []
    @State private var outputGainEnabled = false
    @State private var outputGainLocal = 0
    @State private var bassBoostEnabled = false
    @State private var bassBoostStrengthLocal = 0
    @State private var virtualizerEnabled = false
    @State private var virtualizerStrengthLocal = 0
    @State private var profiles: [OTPlayerMenuViewEqProfile] = []
    @State private var showSaveProfileDialog = false
    @State private var showManageProfilesDialog = false
    @State private var showImportProfilesDialog = false
    @State private var saveProfileName = ""
    @State private var importProfilesText = ""
    @State private var didInitialize = false

    private var activeProfile: OTPlayerMenuViewEqProfile? {
        guard selectedProfileId.hasPrefix("profile:") else { return nil }
        let id = String(selectedProfileId.dropFirst("profile:".count))
        return profiles.first { $0.id == id }
    }

    // decode/encode helpers (EqualizerJson) + resampleLevelsByIndex.
    static func decodeBandLevelsMb(_ raw: String?) -> [Int] {
        guard let raw, !raw.trimmingCharacters(in: .whitespaces).isEmpty,
              let data = raw.data(using: .utf8),
              let levels = try? JSONDecoder().decode([Int].self, from: data)
        else { return [] }
        return levels
    }
    static func encodeBandLevelsMb(_ levelsMb: [Int]) -> String {
        guard let data = try? JSONEncoder().encode(levelsMb),
              let text = String(data: data, encoding: .utf8) else { return "" }
        return text
    }
    static func decodeProfiles(_ raw: String?) -> [OTPlayerMenuViewEqProfile] {
        guard let raw, !raw.trimmingCharacters(in: .whitespaces).isEmpty,
              let data = raw.data(using: .utf8) else { return [] }
        struct Payload: Codable { var profiles: [OTPlayerMenuViewEqProfile] }
        if let payload = try? JSONDecoder().decode(Payload.self, from: data) {
            return payload.profiles
        }
        return (try? JSONDecoder().decode([OTPlayerMenuViewEqProfile].self, from: data)) ?? []
    }
    static func encodeProfiles(_ profiles: [OTPlayerMenuViewEqProfile]) -> String {
        struct Payload: Codable { var profiles: [OTPlayerMenuViewEqProfile] }
        guard let data = try? JSONEncoder().encode(Payload(profiles: profiles)),
              let text = String(data: data, encoding: .utf8) else { return "" }
        return text
    }
    static func resampleLevelsByIndex(_ levelsMb: [Int], targetCount: Int) -> [Int] {
        if targetCount <= 0 { return [] }
        if levelsMb.isEmpty { return Array(repeating: 0, count: targetCount) }
        if levelsMb.count == targetCount { return levelsMb }
        if targetCount == 1 { return [levelsMb.reduce(0, +) / levelsMb.count] }
        let lastIndex = max(Double(levelsMb.count - 1), 1)
        return (0..<targetCount).map { i in
            let pos = Double(i) * lastIndex / Double(targetCount - 1)
            let lo = min(max(Int(pos.rounded(.down)), 0), levelsMb.count - 1)
            let hi = min(max(Int(pos.rounded(.up)), 0), levelsMb.count - 1)
            let t = min(max(pos - Double(lo), 0), 1)
            return Int(Double(levelsMb[lo]) + Double(levelsMb[hi] - levelsMb[lo]) * t)
        }
    }
    static func formatHz(_ hz: Int) -> String {
        if hz <= 0 { return "" }
        if hz >= 1000 {
            let value = (Double(hz) / 1000 * 10).rounded() / 10
            return "\(value)k"
        }
        return String(hz)
    }
    static func formatDb(_ db: Double) -> String {
        let rounded = (db * 10).rounded() / 10
        return "\(rounded > 0 ? "+" : "")\(rounded) dB"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) { // TopAppBar
                Button { onDismiss() } label: {
                    Image(systemName: "xmark") // R.drawable.close
                }
                Text("Equalizer") // R.string.equalizer
                    .font(.headline)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { eqEnabled },
                    set: { newValue in
                        eqEnabled = newValue
                        onEqEnabledChange(newValue)
                        if newValue && selectedProfileId.isEmpty {
                            setSelectedProfileId("manual")
                        }
                    }))
                    .labelsHidden()
                    .accessibilityLabel(eqEnabled ? "check" : "close") // Switch thumb R.drawable.check/close
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            ScrollView {
                VStack(spacing: 12) { // padding h16, bottom 24, Spacer 12 top
                    Spacer().frame(height: 0)
                    if bandCount <= 0 {
                        VStack(spacing: 16) { // waiting card, padding 24
                            ProgressView()
                            Text("Waiting for audio session…") // R.string.eq_waiting_for_audio_session, centered
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                            Button("Open system equalizer") { // R.string.eq_open_system_equalizer
                                onOpenSystemEqualizer()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity)
                        .background(Color.secondary.opacity(0.08),
                                    in: RoundedRectangle(cornerRadius: 24))
                    } else {
                        presetsSection
                        profilesSection
                        bandsSection
                        section(title: "Output gain") { // R.string.eq_output_gain
                            toggleSliderRow(
                                enabled: outputGainEnabled,
                                onEnabledChange: { newValue in
                                    setSelectedProfileId("manual")
                                    outputGainEnabled = newValue
                                    onOutputGainChange(newValue, outputGainLocal)
                                },
                                value: outputGainLocal,
                                onValueChange: { outputGainLocal = $0 },
                                range: -1500...1500,
                                formatValue: { Self.formatDb(Double($0) / 100) },
                                onFinished: {
                                    setSelectedProfileId("manual")
                                    onOutputGainChange(outputGainEnabled, outputGainLocal)
                                })
                        }
                        section(title: "Bass boost") { // R.string.eq_bass_boost
                            toggleSliderRow(
                                enabled: bassBoostEnabled,
                                onEnabledChange: { newValue in
                                    setSelectedProfileId("manual")
                                    bassBoostEnabled = newValue
                                    onBassBoostChange(newValue, bassBoostStrengthLocal)
                                },
                                value: bassBoostStrengthLocal,
                                onValueChange: { bassBoostStrengthLocal = $0 },
                                range: 0...1000,
                                formatValue: { "\($0 / 10)%" },
                                onFinished: {
                                    setSelectedProfileId("manual")
                                    onBassBoostChange(bassBoostEnabled, bassBoostStrengthLocal)
                                })
                        }
                        section(title: "Virtualizer") { // R.string.eq_virtualizer
                            toggleSliderRow(
                                enabled: virtualizerEnabled,
                                onEnabledChange: { newValue in
                                    setSelectedProfileId("manual")
                                    virtualizerEnabled = newValue
                                    onVirtualizerChange(newValue, virtualizerStrengthLocal)
                                },
                                value: virtualizerStrengthLocal,
                                onValueChange: { virtualizerStrengthLocal = $0 },
                                range: 0...1000,
                                formatValue: { "\($0 / 10)%" },
                                onFinished: {
                                    setSelectedProfileId("manual")
                                    onVirtualizerChange(virtualizerEnabled, virtualizerStrengthLocal)
                                })
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .onAppear {
            guard !didInitialize else { return }
            didInitialize = true
            eqEnabled = initialEqEnabled
            selectedProfileId = initialSelectedProfileId
            bandLevelsMb = Self.resampleLevelsByIndex(initialBandLevelsMb,
                                                      targetCount: bandCount)
            outputGainEnabled = initialOutputGainEnabled
            outputGainLocal = initialOutputGainMb
            bassBoostEnabled = initialBassBoostEnabled
            bassBoostStrengthLocal = initialBassBoostStrength
            virtualizerEnabled = initialVirtualizerEnabled
            virtualizerStrengthLocal = initialVirtualizerStrength
            profiles = initialProfiles
        }
        .sheet(isPresented: $showSaveProfileDialog) { saveProfileSheet }
        .sheet(isPresented: $showImportProfilesDialog) { importProfilesSheet }
        .sheet(isPresented: $showManageProfilesDialog) { manageProfilesSheet }
    }

    private func setSelectedProfileId(_ id: String) {
        selectedProfileId = id
        onSelectedProfileIdChange(id)
    }

    private func section<Content: View>(title: String,
                                        trailing: (() -> AnyView)? = nil,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) { // EqSection rounded 24, padding vertical 16
            HStack {
                Text(title).font(.headline)
                Spacer()
                if let trailing { trailing() }
            }
            .padding(.horizontal, 16)
            content()
        }
        .padding(.vertical, 16)
        .background(Color.secondary.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 24))
    }

    private var presetsSection: some View {
        section(title: "Presets", trailing: { // R.string.eq_presets
            AnyView(Button("System") { onOpenSystemEqualizer() }) // R.string.eq_system
        }) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    presetChip(title: "Flat", selected: selectedProfileId == "flat") { // R.string.eq_flat
                        onApplyFlatPreset()
                        setSelectedProfileId("flat")
                    }
                    ForEach(Array(systemPresets.enumerated()), id: \.offset) { index, name in
                        presetChip(title: name,
                                   selected: selectedProfileId == "system:\(index)") {
                            onApplySystemPreset(index)
                            setSelectedProfileId("system:\(index)")
                        }
                    }
                }
                .padding(.horizontal, 8)
            }
        }
    }

    private func presetChip(title: String, selected: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(selected ? Color.accentColor.opacity(0.3)
                            : Color.secondary.opacity(0.15), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var profilesSection: some View {
        section(title: "Profiles", trailing: { // R.string.eq_profiles
            AnyView(Button("Manage") { showManageProfilesDialog = true }) // R.string.eq_manage
        }) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(profileSubtitle)
                        .font(.headline)
                        .lineLimit(1)
                    Text("Apply a profile or save your current settings") // R.string.eq_profile_hint
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Save") { // R.string.eq_save
                    saveProfileName = ""
                    showSaveProfileDialog = true
                }
                Button("Import") { // R.string.eq_import
                    importProfilesText = ""
                    showImportProfilesDialog = true
                }
            }
            .padding(.horizontal, 8)
        }
    }

    private var profileSubtitle: String {
        if selectedProfileId == "flat" { return "Flat" } // R.string.eq_flat
        if selectedProfileId.hasPrefix("system:") { return "System preset" } // R.string.eq_system_preset
        if let activeProfile { return activeProfile.name }
        return "Manual" // R.string.eq_manual
    }

    private var bandsSection: some View {
        section(title: "Bands", trailing: { // R.string.eq_bands
            AnyView(Button("Reset") { // R.string.reset
                setSelectedProfileId("manual")
                bandLevelsMb = Array(repeating: 0, count: bandCount)
                onBandLevelsChange(bandLevelsMb)
            })
        }) {
            VStack(spacing: 0) {
                ForEach(Array(centerFreqHz.enumerated()), id: \.offset) { band, hz in
                    let value = band < bandLevelsMb.count ? bandLevelsMb[band] : 0
                    HStack(spacing: 8) {
                        Text(Self.formatHz(hz))
                            .font(.caption.weight(.semibold))
                            .frame(width: 64, alignment: .leading)
                        Slider(value: Binding(
                            get: { Double(min(max(value, minBandLevelMb), maxBandLevelMb)) },
                            set: { newValue in
                                while bandLevelsMb.count < bandCount { bandLevelsMb.append(0) }
                                if band < bandLevelsMb.count {
                                    bandLevelsMb[band] = min(max(Int(newValue), minBandLevelMb),
                                                              maxBandLevelMb)
                                }
                            }), in: Double(minBandLevelMb)...Double(maxBandLevelMb)) { editing in
                            if !editing {
                                setSelectedProfileId("manual")
                                onBandLevelsChange(bandLevelsMb)
                            }
                        }
                        Text(Self.formatDb(min(max(Double(value) / 100, -24), 24)))
                            .font(.caption.weight(.semibold))
                            .frame(width: 64, alignment: .trailing)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    // EqToggleSliderRow: Switch + Slider + value (width 72, end-aligned).
    private func toggleSliderRow(enabled: Bool,
                                 onEnabledChange: @escaping (Bool) -> Void,
                                 value: Int,
                                 onValueChange: @escaping (Int) -> Void,
                                 range: ClosedRange<Int>,
                                 formatValue: @escaping (Int) -> String,
                                 onFinished: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Toggle("", isOn: Binding(get: { enabled }, set: onEnabledChange))
                .labelsHidden()
                .accessibilityLabel(enabled ? "check" : "close")
            Slider(value: Binding(
                get: { Double(min(max(value, range.lowerBound), range.upperBound)) },
                set: { onValueChange(min(max(Int($0), range.lowerBound), range.upperBound)) }),
                   in: Double(range.lowerBound)...Double(range.upperBound)) { editing in
                if !editing { onFinished() }
            }
            .disabled(!enabled)
            Text(formatValue(value))
                .font(.caption.weight(.semibold))
                .frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
    }

    // TextFieldDialog title eq_save_profile, placeholder eq_profile_name.
    private var saveProfileSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Save profile") // R.string.eq_save_profile
                .font(.title2.weight(.semibold))
            TextField("Profile name", text: $saveProfileName) // R.string.eq_profile_name
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Cancel") { showSaveProfileDialog = false } // android.R.string.cancel
                Button("OK") {
                    let trimmed = saveProfileName.trimmingCharacters(in: .whitespaces)
                    if !trimmed.isEmpty {
                        let newProfile = OTPlayerMenuViewEqProfile(
                            id: UUID().uuidString, name: trimmed,
                            bandCenterFreqHz: centerFreqHz,
                            bandLevelsMb: bandLevelsMb,
                            outputGainMb: outputGainLocal,
                            bassBoostStrength: bassBoostStrengthLocal,
                            virtualizerStrength: virtualizerStrengthLocal)
                        profiles = (profiles + [newProfile])
                            .sorted { $0.name.lowercased() < $1.name.lowercased() }
                        onProfilesChange(profiles)
                        setSelectedProfileId("profile:\(newProfile.id)")
                    }
                    showSaveProfileDialog = false
                }
                .disabled(saveProfileName.isEmpty) // TextFieldDialog default isInputValid
            }
        }
        .padding(24)
    }

    // TextFieldDialog title eq_import_profiles, placeholder
    // eq_import_profiles_placeholder, singleLine false, maxLines 10,
    // isInputValid { it.trim().isNotBlank() }.
    private var importProfilesSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Import profiles") // R.string.eq_import_profiles
                .font(.title2.weight(.semibold))
            TextEditor(text: $importProfilesText)
                .frame(minHeight: 140)
                .overlay(alignment: .topLeading) {
                    if importProfilesText.isEmpty {
                        Text("Paste equalizer profiles JSON") // R.string.eq_import_profiles_placeholder
                            .foregroundStyle(.secondary)
                            .padding(8)
                    }
                }
            HStack {
                Spacer()
                Button("Cancel") { showImportProfilesDialog = false }
                Button("OK") {
                    importProfiles()
                    showImportProfilesDialog = false
                }
                .disabled(importProfilesText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(24)
    }

    private func importProfiles() {
        let trimmed = importProfilesText.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = Self.decodeProfiles(trimmed)
        if payload.isEmpty {
            onMessage("Invalid profile data") // R.string.eq_import_failed
            return
        }
        var existingIds = Set(profiles.map(\.id))
        let normalizedImported = payload.map { profile -> OTPlayerMenuViewEqProfile in
            var copy = profile
            let baseName = profile.name.trimmingCharacters(in: .whitespaces)
            copy.name = baseName.isEmpty ? "Imported" : baseName // R.string.eq_imported_profile
            let incomingId = profile.id.trimmingCharacters(in: .whitespaces)
            if incomingId.isEmpty || existingIds.contains(incomingId) {
                var newId = UUID().uuidString
                while existingIds.contains(newId) { newId = UUID().uuidString }
                copy.id = newId
                existingIds.insert(newId)
            } else {
                copy.id = incomingId
                existingIds.insert(incomingId)
            }
            return copy
        }
        profiles = (profiles + normalizedImported)
            .sorted { $0.name.lowercased() < $1.name.lowercased() }
        onProfilesChange(profiles)
        if let first = normalizedImported.first {
            setSelectedProfileId("profile:\(first.id)")
        }
        onMessage("Imported \(normalizedImported.count) profiles") // R.string.eq_import_success
    }

    // ListDialog of custom profiles; tap applies, trash deletes
    // (selected -> "manual" when the active profile is deleted).
    private var manageProfilesSheet: some View {
        List {
            ForEach(profiles) { profile in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.name)
                            .font(.headline)
                            .lineLimit(1)
                        Text("Custom profile") // R.string.eq_custom_profile
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        profiles = profiles.filter { $0.id != profile.id }
                        onProfilesChange(profiles)
                        if selectedProfileId == "profile:\(profile.id)" {
                            setSelectedProfileId("manual")
                        }
                    } label: {
                        Image(systemName: "trash") // R.drawable.delete
                    }
                    .accessibilityLabel("delete")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
                .onTapGesture {
                    eqEnabled = true
                    onEqEnabledChange(true)
                    bandLevelsMb = Self.resampleLevelsByIndex(profile.bandLevelsMb,
                                                              targetCount: bandCount)
                    onBandLevelsChange(profile.bandLevelsMb)
                    outputGainLocal = profile.outputGainMb
                    outputGainEnabled = profile.outputGainMb != 0
                    onOutputGainChange(outputGainEnabled, outputGainLocal)
                    bassBoostStrengthLocal = profile.bassBoostStrength
                    bassBoostEnabled = profile.bassBoostStrength != 0
                    onBassBoostChange(bassBoostEnabled, bassBoostStrengthLocal)
                    virtualizerStrengthLocal = profile.virtualizerStrength
                    virtualizerEnabled = profile.virtualizerStrength != 0
                    onVirtualizerChange(virtualizerEnabled, virtualizerStrengthLocal)
                    setSelectedProfileId("profile:\(profile.id)")
                    showManageProfilesDialog = false
                }
            }
        }
        .listStyle(.plain)
    }
}

// MARK: - ui/menu Batch 6C Part C (menus 2) — shared local helpers
// Ported line-by-line from Kotlin (Compose) to SwiftUI. Parent adds imports
// (SwiftUI/Foundation) and defines OTMenuThemeItem / OTMenuThemeRow /
// OTMenuThemeHeader before this part; those shared types are used, not redefined.
// Android-only machinery (ExoPlayer DownloadService, Intent.ACTION_SEND chooser,
// Toast, NavController routes "artist/{id}"/"album/{id}", Room database.query/
// transaction, YouTube InnerTube calls, LocalPlayerConnection queues) is captioned
// at each call site and surfaced as an injected closure named after the Kotlin action.
// English titles are the values/ + values/opentune_strings.xml strings; the
// R.string.* resource name is kept in a comment on every row.

/// Kotlin: androidx.media3.exoplayer.offline.Download.STATE_* collapsed the same way
/// every menu here collapses it: all COMPLETED -> completed; all QUEUED/DOWNLOADING/
/// COMPLETED -> downloading; otherwise stopped. Parent computes this from its
/// download store (Kotlin: downloadUtil.downloads.collect { ... } in LaunchedEffect).
enum OTMenuCDownloadState: Equatable {
    case stopped       // Download.STATE_STOPPED (and any other state -> else branch)
    case downloading   // Download.STATE_QUEUED / STATE_DOWNLOADING
    case completed     // Download.STATE_COMPLETED
}

/// Kotlin: local `data class SplitArtist(name, originalArtist)` redeclared in
/// SongMenu.kt / YouTubeAlbumMenu.kt / YouTubeSongMenu.kt. originalArtist is the
/// navigable artist (kept only on the first split part), nil for later parts.
struct OTMenuCSplitArtist: Identifiable, Equatable {
    var name: String
    var artistID: String?
    var thumbnailURL: URL? = nil
    var id: String { name }
}

/// Input artist for split logic (Kotlin ArtistEntity / MediaMetadata.Artist /
/// innertube ArtistItem artists). id == nil means not navigable.
struct OTMenuCArtistRef: Equatable {
    var id: String?
    var name: String
    var thumbnailURL: URL? = nil
}

/// Kotlin splitArtists remember(artists, artistSeparators): ArtistSeparatorsKey
/// preference, default ",;/&". Empty separators -> one SplitArtist per artist.
/// Otherwise split each name on any separator char, trim, drop empties; first
/// part keeps originalArtist, later parts get nil; unsplit name keeps artist.
func otMenuCSplitArtists(_ artists: [OTMenuCArtistRef], separators: String) -> [OTMenuCSplitArtist] {
    if separators.isEmpty {
        return artists.map { OTMenuCSplitArtist(name: $0.name, artistID: $0.id, thumbnailURL: $0.thumbnailURL) }
    }
    let separatorSet = CharacterSet(charactersIn: separators)
    return artists.flatMap { artist -> [OTMenuCSplitArtist] in
        let parts = artist.name
            .components(separatedBy: separatorSet)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if parts.count > 1 {
            return parts.enumerated().map { index, name in
                OTMenuCSplitArtist(name: name,
                                   artistID: index == 0 ? artist.id : nil,
                                   thumbnailURL: index == 0 ? artist.thumbnailURL : nil)
            }
        }
        return [OTMenuCSplitArtist(name: artist.name, artistID: artist.id, thumbnailURL: artist.thumbnailURL)]
    }
}

/// Kotlin: NewActionGrid(actions, Modifier.padding(horizontal: 12-16.dp, vertical: 12.dp))
/// inside MenuSurfaceSection — the primary-action grid (28.dp icons,
/// onSurfaceVariant tint). Rendered as an equal-width icon-over-label row.
struct OTMenuCActionGrid: View {
    var actions: [OTMenuThemeItem]
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(actions) { action in
                Button(action: action.action) {
                    VStack(spacing: 6) {
                        Image(systemName: action.systemImage)
                            .font(.system(size: 24))
                        Text(action.title)
                            .font(.caption)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!action.isEnabled)
                .accessibilityLabel(action.title)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

/// Kotlin: MenuSurfaceSection(modifier = Modifier.padding(vertical: 4-6.dp)) { Column { ... } }
/// — one grouped card section. Rows inside are OTMenuThemeRow (NewMenuItem/ListItem).
struct OTMenuCSection<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 0) { content() }
            .background(Color.secondary.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 24)) // Material 3 Expressive 24dp card
            .padding(.vertical, 6)
    }
}

/// Kotlin: HorizontalDivider(modifier = Modifier.padding(start = 56.dp),
/// color = outlineVariant) between rows (some files use horizontal 16.dp).
struct OTMenuCDivider: View {
    var leadingInset: CGFloat = 56
    var body: some View {
        Divider().padding(.leading, leadingInset)
    }
}

/// The download row repeated verbatim in every file:
///   STATE_COMPLETED -> "Remove download" (R.string.remove_download), R.drawable.offline, error tint
///   STATE_QUEUED/DOWNLOADING -> "Downloading" (R.string.downloading),
///       CircularProgressIndicator(24.dp, strokeWidth 2.dp) [caption: spinner -> SF symbol]
///   else -> "Download" (R.string.action_download), R.drawable.download
/// Kotlin click bodies differ per file (confirm dialog vs immediate
/// DownloadService.sendRemoveDownload / sendAddDownload) and are passed in.
func otMenuCDownloadItem(id: String,
                         state: OTMenuCDownloadState,
                         onDownload: @escaping () -> Void,
                         onRemoveDownload: @escaping () -> Void) -> OTMenuThemeItem {
    switch state {
    case .completed:
        return OTMenuThemeItem(id: id, title: "Remove download", // R.string.remove_download
                               systemImage: "arrow.down.circle.fill", androidIcon: "offline",
                               isDestructive: true, action: onRemoveDownload)
    case .downloading:
        return OTMenuThemeItem(id: id, title: "Downloading", // R.string.downloading
                               systemImage: "arrow.triangle.2.circlepath", androidIcon: "CircularProgressIndicator",
                               action: onRemoveDownload)
    case .stopped:
        return OTMenuThemeItem(id: id, title: "Download", // R.string.action_download
                               systemImage: "arrow.down.circle", androidIcon: "download",
                               action: onDownload)
    }
}

/// Kotlin: header trailingContent IconButton heart — R.drawable.favorite /
/// favorite_border, error tint when bookmarked/liked. OTMenuThemeHeader has no
/// trailing slot, so the heart is rendered as a row under the header.
struct OTMenuCFavoriteButton: View {
    var isFavorite: Bool
    var action: () -> Void
    var body: some View {
        HStack {
            Spacer()
            Button(action: action) {
                Image(systemName: isFavorite ? "heart.fill" : "heart") // favorite / favorite_border
                    .foregroundStyle(isFavorite ? Color.red : Color.primary) // error tint when set
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? "Remove from favorites" : "Add to favorites")
        }
        .padding(.horizontal, 16)
    }
}

/// Kotlin: ListDialog "Already in playlist:" (R.string.already_in_playlist,
/// R.drawable.close leading image, tap dismisses) + SongListItem rows for
/// notAddedList. Shown by SongMenu / YouTubeAlbumMenu / YouTubePlaylistMenu;
/// note Kotlin never sets showErrorPlaylistAddDialog = true in these files
/// (dead state kept for parity), so parent drives visibility if it ever wires it.
struct OTMenuCAlreadyInPlaylistSheet: View {
    var songTitles: [String]
    var onDismiss: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Button {
                    dismiss()
                } label: {
                    Label("Already in playlist:", systemImage: "xmark") // R.string.already_in_playlist / R.drawable.close
                }
                ForEach(Array(songTitles.enumerated()), id: \.offset) { _, title in
                    Text(title) // SongListItem(song = song)
                }
            }
            .navigationTitle("Already in playlist:")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onDisappear { onDismiss() } // Kotlin onDismiss also dismisses the whole menu
    }
}

/// Kotlin: select-artist ListDialog — splitArtists.distinctBy { it.name },
/// tap navigates "artist/{id}" only when originalArtist != nil, then dismisses
/// dialog + menu. SongMenu rows have a 40.dp CircleShape AsyncImage thumbnail;
/// YouTubeAlbumMenu/YouTubeSongMenu rows are bold 18.sp text, ListItemHeight.
struct OTMenuCSelectArtistSheet: View {
    var splitArtists: [OTMenuCSplitArtist]
    var showsThumbnails: Bool = false
    var onSelectArtist: (String) -> Void = { _ in } // navController.navigate("artist/${id}")
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                ForEach(splitArtists) { splitArtist in
                    Button {
                        if let artistID = splitArtist.artistID {
                            onSelectArtist(artistID)
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            if showsThumbnails {
                                AsyncImage(url: splitArtist.thumbnailURL) { image in
                                    image.resizable().scaledToFill()
                                } placeholder: {
                                    Color.secondary.opacity(0.2)
                                }
                                .frame(width: 40, height: 40)
                                .clipShape(Circle())
                            }
                            Text(splitArtist.name)
                                .font(showsThumbnails ? .body : .system(size: 18, weight: .bold))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("View artist") // R.string.view_artist (dialog itself is untitled in Kotlin)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// Kotlin: AddToPlaylistDialog(isVisible:onGetSong:onDismiss:onAddComplete:) is
/// its own file (Batch 6C Part A/B); parent injects that port as content.
/// Default content captions the seam instead of silently dropping the dialog.
/// onAddComplete Toast texts (kept for parent): added_to_playlist "Added to %s",
/// added_n_songs_to_playlist "Added %1$d songs to %2$s", added_to_n_playlists
/// "Added to %d playlists", added_n_songs_to_n_playlists "Added %1$d songs to %2$d playlists".
struct OTMenuCAddToPlaylistSheet: View {
    var content: () -> AnyView = {
        AnyView(VStack(spacing: 12) {
            Image(systemName: "text.badge.plus").font(.largeTitle)
            Text("Add to playlist") // R.string.add_to_playlist
                .font(.headline)
            Text("AddToPlaylistDialog port is injected by the parent (Batch 6C Part A/B).")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24))
    }
    var body: some View { content() }
}

// MARK: - ui/menu/PlaylistMenu.kt (669 lines)
// @Composable fun PlaylistMenu(playlist: Playlist, coroutineScope, onDismiss,
//   autoPlaylist: Boolean? = false, downloadPlaylist: Boolean? = false,
//   songList: List<Song>? = emptyList())
// Kotlin state: songs loaded via database.playlistSongs(playlist.id) when
// autoPlaylist == false, else songList; downloadState collapsed from
// downloadUtil.downloads over songs; editable = playlist.playlist.isEditable == true;
// dbPlaylist = database.playlist(playlist.id) (live bookmark/browseId).
// Layout: Surface(RoundedCornerShape(28.dp), surfaceContainerLow) PlaylistListItem
// header + Spacer(16.dp), LazyColumn(bottom = 8.dp + systemBars) of
// MenuSurfaceSection cards separated by Spacer(12.dp). isPortrait is computed
// (LocalConfiguration) but never used in this file — captioned, not ported.
struct OTPlaylistMenuView: View {
    var playlist: PlaylistItem
    var subtitle: String? = nil // PlaylistListItem supporting text (song count etc.)
    var onDismiss: () -> Void = {}
    var autoPlaylist: Bool = false       // Kotlin autoPlaylist: Boolean? = false
    var downloadPlaylist: Bool = false   // Kotlin downloadPlaylist: Boolean? = false
    var songCount: Int = 0               // songs.size; Play/Shuffle no-op when empty
    var browseID: String? = nil          // playlist.playlist.browseId (radio + share link)
    var shareLink: String? = nil         // playlist.playlist.shareLink (extra Share row)
    var isBookmarked: Bool = false       // dbPlaylist?.playlist?.bookmarkedAt != null
    var downloadState: OTMenuCDownloadState = .stopped
    var fallbackThumbnailURLs: [URL] = [] // playlist.songThumbnails.filterNotNull()
    // Actions (Kotlin bodies in comments at each row):
    var onToggleBookmark: () -> Void = {}            // database.query { update(toggleLike()) }
    var onPlay: () -> Void = {}                      // playQueue(ListQueue(name, songs))
    var onShuffle: () -> Void = {}                   // playQueue(ListQueue(name, songs.shuffled()))
    var onShare: (String) -> Void = { _ in }         // ACTION_SEND chooser, playlist URL
    var onStartRadio: (String) -> Void = { _ in }    // YouTube.playlist(browseId).radioEndpoint -> YouTubeQueue
    var onPlayNext: () -> Void = {}                  // playerConnection.playNext(songs)
    var onAddToQueue: () -> Void = {}                // playerConnection.addToQueue(songs)
    var onSaveEdit: (String, String?) -> Void = { _, _ in } // update(name, thumbnailUrl, lastUpdateTime) + YouTube.renamePlaylist
    var onAssignTags: ([String]) -> Void = { _ in }  // AssignTagsDialog(database, playlistId)
    var onDownload: () -> Void = {}                  // DownloadService.sendAddDownload per song
    var onRemoveDownload: () -> Void = {}            // DownloadService.sendRemoveDownload per song
    var onDeletePlaylist: () -> Void = {}            // toggleLike if bookmarked + delete + YouTube.deletePlaylist
    var assignTagsContent: () -> AnyView = { AnyView(EmptyView()) }
    var hasAssignTagsContent: Bool = false

    @State private var showEditDialog = false          // EditPlaylistDialog
    @State private var showRemoveDownloadDialog = false
    @State private var showDeletePlaylistDialog = false
    @State private var showAssignTagsDialog = false
    @State private var editName = ""
    @State private var editThumbnailURLText = ""
    @State private var tagsText = ""

    private var editable: Bool { playlist.isEditable } // playlist.playlist.isEditable == true

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Surface(28.dp) { PlaylistListItem(trailingContent = heart if !isEditable) }
                OTMenuThemeHeader(title: playlist.title, subtitle: subtitle,
                                  thumbnailURL: playlist.thumbnailURL)
                if !editable {
                    OTMenuCFavoriteButton(isFavorite: isBookmarked, action: onToggleBookmark)
                }
                Spacer().frame(height: 16)

                // primaryActions grid: Play / Shuffle / Share (always all three)
                OTMenuCSection {
                    OTMenuCActionGrid(actions: [
                        OTMenuThemeItem(id: "play", title: "Play", // R.string.play
                                        systemImage: "play.fill", androidIcon: "play") {
                            onDismiss()
                            if songCount > 0 { onPlay() } // if (songs.isNotEmpty())
                        },
                        OTMenuThemeItem(id: "shuffle", title: "Shuffle", // R.string.shuffle
                                        systemImage: "shuffle", androidIcon: "shuffle") {
                            onDismiss()
                            if songCount > 0 { onShuffle() }
                        },
                        OTMenuThemeItem(id: "share", title: "Share", // R.string.share
                                        systemImage: "square.and.arrow.up", androidIcon: "share") {
                            onDismiss()
                            // "https://music.youtube.com/playlist?list=${browseId}"
                            // (Kotlin interpolates null browseId as "null" — kept faithfully)
                            onShare("https://music.youtube.com/playlist?list=\(browseID ?? "null")")
                        },
                    ])
                }
                Spacer().frame(height: 12)

                OTMenuCSection {
                    VStack(spacing: 0) {
                        if let browseID {
                            // playlist.playlist.browseId?.let { ... } Start radio
                            OTMenuThemeRow(item: OTMenuThemeItem(
                                id: "startRadio", title: "Start radio", // R.string.start_radio
                                systemImage: "dot.radiowaves.left.and.right", androidIcon: "radio") {
                                onStartRadio(browseID) // IO: YouTube.playlist -> radioEndpoint -> playQueue(YouTubeQueue)
                                onDismiss()
                            })
                            OTMenuCDivider()
                        }
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "playNext", title: "Play next", // R.string.play_next
                            systemImage: "text.line.first.and.arrowtriangle.forward", androidIcon: "playlist_play") {
                            onPlayNext() // coroutineScope.launch { playNext(songs) }
                            onDismiss()
                        })
                        OTMenuCDivider()
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "addToQueue", title: "Add to queue", // R.string.add_to_queue
                            systemImage: "list.bullet", androidIcon: "queue_music") {
                            onDismiss()
                            onAddToQueue()
                        })
                        if editable && !autoPlaylist { // if (editable && autoPlaylist != true)
                            OTMenuCDivider()
                            OTMenuThemeRow(item: OTMenuThemeItem(
                                id: "edit", title: "Edit", // R.string.edit
                                systemImage: "pencil", androidIcon: "edit") {
                                editName = playlist.title
                                editThumbnailURLText = playlist.thumbnailURL?.absoluteString ?? ""
                                showEditDialog = true
                            })
                        }
                        if !autoPlaylist && !downloadPlaylist { // if (autoPlaylist != true && downloadPlaylist != true)
                            OTMenuCDivider()
                            OTMenuThemeRow(item: OTMenuThemeItem(
                                id: "manageTags", title: "Manage Tags", // R.string.manage_tags
                                systemImage: "tag", androidIcon: "style") {
                                showAssignTagsDialog = true
                            })
                        }
                    }
                }

                if !downloadPlaylist { // if (downloadPlaylist != true) download section
                    Spacer().frame(height: 12)
                    OTMenuCSection {
                        // Completed/Downloading taps open the remove-download confirm
                        // dialog here (unlike SongMenu, which removes immediately).
                        OTMenuThemeRow(item: otMenuCDownloadItem(
                            id: "download", state: downloadState,
                            onDownload: onDownload, // sendAddDownload per song; menu stays open
                            onRemoveDownload: { showRemoveDownloadDialog = true }))
                    }
                }

                if !autoPlaylist { // if (autoPlaylist != true) delete section
                    Spacer().frame(height: 12)
                    OTMenuCSection {
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "delete", title: "Delete", // R.string.delete, error tint
                            systemImage: "trash", androidIcon: "delete",
                            isDestructive: true) {
                            showDeletePlaylistDialog = true
                        })
                    }
                }

                if let shareLink { // playlist.playlist.shareLink?.let { ... } second Share row
                    Spacer().frame(height: 12)
                    OTMenuCSection {
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "shareLink", title: "Share", // R.string.share
                            systemImage: "square.and.arrow.up", androidIcon: "share") {
                            onShare(shareLink) // ACTION_SEND chooser with shareLink
                            onDismiss()
                        })
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8) // + systemBars inset (safe area handles it on iOS)
        }
        // EditPlaylistDialog(initialName, initialThumbnailUrl, fallbackThumbnails,
        // onSave = { name, thumbnailUrl -> onDismiss(); update(...); renamePlaylist })
        .sheet(isPresented: $showEditDialog) {
            NavigationStack {
                Form {
                    TextField("Name", text: $editName)
                    TextField("Thumbnail URL", text: $editThumbnailURLText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !fallbackThumbnailURLs.isEmpty {
                        Section("Fallback thumbnails") { // fallbackThumbnails = songThumbnails
                            ForEach(fallbackThumbnailURLs, id: \.absoluteString) { url in
                                Button(url.absoluteString) { editThumbnailURLText = url.absoluteString }
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                .navigationTitle("Edit") // R.string.edit
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showEditDialog = false } // android.R.string.cancel
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            showEditDialog = false
                            onDismiss()
                            onSaveEdit(editName, editThumbnailURLText.isEmpty ? nil : editThumbnailURLText)
                        }
                    }
                }
            }
            .presentationDetents([.medium])
        }
        // AssignTagsDialog(database, playlistId, onDismiss = { close; onDismiss() })
        .sheet(isPresented: $showAssignTagsDialog) {
            if hasAssignTagsContent {
                assignTagsContent()
            } else {
                NavigationStack {
                    Form {
                        TextField("Tags (comma separated)", text: $tagsText)
                    }
                    .navigationTitle("Manage Tags") // R.string.manage_tags
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showAssignTagsDialog = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                showAssignTagsDialog = false
                                onAssignTags(tagsText.split(separator: ",")
                                    .map { $0.trimmingCharacters(in: .whitespaces) }
                                    .filter { !$0.isEmpty })
                                onDismiss() // Kotlin AssignTagsDialog onDismiss dismisses menu too
                            }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
        // DefaultDialog remove_download_playlist_confirm(name), Cancel / OK
        .alert("Remove download", isPresented: $showRemoveDownloadDialog) {
            Button("Cancel", role: .cancel) {} // android.R.string.cancel
            Button("OK", role: .destructive) { onRemoveDownload() } // android.R.string.ok
        } message: {
            // R.string.remove_download_playlist_confirm
            Text("Do you really want to remove all \"\(playlist.title)\" playlist songs from the Downloaded Songs storage?")
        }
        // DefaultDialog delete_playlist_confirm(name), Cancel / OK ->
        // onDismiss(); transaction { if bookmarked toggleLike; delete }; YouTube.deletePlaylist
        .alert("Delete", isPresented: $showDeletePlaylistDialog) {
            Button("Cancel", role: .cancel) {}
            Button("OK", role: .destructive) {
                onDismiss()
                onDeletePlaylist()
            }
        } message: {
            Text("Do you really want to delete the playlist \"\(playlist.title)\"?") // R.string.delete_playlist_confirm
        }
    }
}

// MARK: - ui/menu/SelectionSongsMenu.kt (824 lines)
// Two composables: SelectionSongMenu (library Song selection) and
// SelectionMediaMetadataMenu (queue MediaMetadata selection).
// NOTE vs task brief: Kotlin has NO "Play next", NO "Select all" and NO
// "Invert selection" row in either composable, and no count header (only
// Spacer(12.dp) before the LazyColumn). Rows below are exact Kotlin order;
// the count header is added per brief and captioned as such.
// Shared Kotlin state: downloadState collapsed over the selection;
// autoDownloadOnLike preference (AutoDownloadOnLikeKey, default true) is read
// in both but only used by SelectionMediaMetadataMenu's like-all;
// notAddedList is declared and never used in both — captioned, not ported.
struct OTSelectionSongsMenuView: View {
    // @Composable fun SelectionSongMenu(songSelection: List<Song>, onDismiss,
    //   clearAction, songPosition: List<PlaylistSongMap>? = emptyList())
    var songs: [SongItem] = []
    var onDismiss: () -> Void = {}
    var clearAction: () -> Void = {}     // clears the multi-selection in the caller
    var songPositionCount: Int = 0       // songPosition?.size; Delete row iff != 0
    var allInLibrary: Bool = false       // songSelection.all { it.song.inLibrary != null }
    var allLiked: Bool = false           // isNotEmpty && all { it.song.liked }
    var downloadState: OTMenuCDownloadState = .stopped
    var onPlay: () -> Void = {}          // playQueue(ListQueue("Selection", songs)); clearAction()
    var onShuffle: () -> Void = {}       // playQueue(ListQueue("Selection", songs.shuffled())); clearAction()
    var onAddToQueue: () -> Void = {}    // addToQueue(songs); clearAction()
    var onToggleLibrary: () -> Void = {} // allInLibrary ? toggleLibrary each : insert+inLibrary(now) each; clearAction()
    var onDownload: () -> Void = {}      // sendAddDownload per song; menu stays open
    var onRemoveDownload: () -> Void = {} // sendRemoveDownload per song (after confirm)
    var onToggleLikeAll: () -> Void = {} // toggleLike + syncUtils.likeSong for changed songs
    var onDeleteFromPlaylist: () -> Void = {} // move each to Int.MAX_VALUE then delete map; onDismiss+clearAction
    var addToPlaylistContent: () -> AnyView = { AnyView(EmptyView()) }
    var hasAddToPlaylistContent: Bool = false

    @State private var showChoosePlaylistDialog = false // rememberSaveable
    @State private var showRemoveDownloadDialog = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer().frame(height: 12) // Kotlin Spacer(12.dp); no header in Kotlin
                // Brief-added count header (not in Kotlin):
                OTMenuThemeHeader(title: "\(songs.count) selected",
                                  subtitle: songs.first?.title,
                                  thumbnailURL: songs.first?.thumbnailURL)

                // NewActionGrid: Play / Shuffle / Add to playlist
                OTMenuCActionGrid(actions: [
                    OTMenuThemeItem(id: "play", title: "Play", // R.string.play
                                    systemImage: "play.fill", androidIcon: "play") {
                        onDismiss(); onPlay(); clearAction()
                    },
                    OTMenuThemeItem(id: "shuffle", title: "Shuffle", // R.string.shuffle
                                    systemImage: "shuffle", androidIcon: "shuffle") {
                        onDismiss(); onShuffle(); clearAction()
                    },
                    OTMenuThemeItem(id: "addToPlaylist", title: "Add to playlist", // R.string.add_to_playlist
                                    systemImage: "text.badge.plus", androidIcon: "playlist_add") {
                        showChoosePlaylistDialog = true // menu stays open under dialog
                    },
                ])

                OTMenuCSection {
                    VStack(spacing: 0) {
                        // Play/Shuffle/Add-to-playlist are duplicated as list rows
                        // below the grid in Kotlin — kept in exact order.
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "playRow", title: "Play", // R.string.play
                            systemImage: "play.fill", androidIcon: "play") {
                            onDismiss(); onPlay(); clearAction()
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "shuffleRow", title: "Shuffle", // R.string.shuffle
                            systemImage: "shuffle", androidIcon: "shuffle") {
                            onDismiss(); onShuffle(); clearAction()
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "addToQueue", title: "Add to queue", // R.string.add_to_queue
                            systemImage: "list.bullet", androidIcon: "queue_music") {
                            onDismiss(); onAddToQueue(); clearAction()
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "addToPlaylistRow", title: "Add to playlist", // R.string.add_to_playlist
                            systemImage: "text.badge.plus", androidIcon: "playlist_add") {
                            showChoosePlaylistDialog = true
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "toggleLibrary",
                            title: allInLibrary ? "Remove from library" : "Add to library",
                            // R.string.remove_from_library / R.string.add_to_library
                            systemImage: allInLibrary ? "checkmark.circle.fill" : "plus.circle",
                            androidIcon: allInLibrary ? "library_add_check" : "library_add") {
                            onDismiss(); onToggleLibrary(); clearAction()
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: otMenuCDownloadItem(
                            id: "download", state: downloadState,
                            onDownload: onDownload,
                            onRemoveDownload: { showRemoveDownloadDialog = true }))
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "likeAll",
                            title: allLiked ? "Dislike all" : "Like all",
                            // R.string.dislike_all / R.string.like_all
                            systemImage: allLiked ? "heart.fill" : "heart",
                            androidIcon: allLiked ? "favorite" : "favorite_border") {
                            // Kotlin recomputes allLiked at click; toggles only
                            // (!allLiked && !liked) || allLiked songs, syncs each.
                            // NOTE: no clearAction() on this row in Kotlin.
                            onDismiss(); onToggleLikeAll()
                        })
                        if songPositionCount != 0 { // if (songPosition?.size != 0)
                            // Kotlin quirk: songPosition == null also satisfies
                            // `?.size != 0` and shows Delete; default emptyList hides it.
                            OTMenuCDivider(leadingInset: 16)
                            OTMenuThemeRow(item: OTMenuThemeItem(
                                id: "delete", title: "Delete", // R.string.delete
                                systemImage: "trash", androidIcon: "delete") {
                                // IO transaction: move(playlistId, position - i,
                                // Int.MAX_VALUE); delete(map.copy(position = MAX));
                                // then Main: onDismiss(); clearAction()
                                onDeleteFromPlaylist(); onDismiss(); clearAction()
                            })
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        // AddToPlaylistDialog(onGetSong = { songSelection.map { it.id } },
        //   onAddComplete = Toast added_* strings) — injected port or caption sheet.
        .sheet(isPresented: $showChoosePlaylistDialog) {
            if hasAddToPlaylistContent {
                addToPlaylistContent()
            } else {
                OTMenuCAddToPlaylistSheet()
            }
        }
        // DefaultDialog remove_download_playlist_confirm("selection"), Cancel / OK
        .alert("Remove download", isPresented: $showRemoveDownloadDialog) {
            Button("Cancel", role: .cancel) {}
            Button("OK", role: .destructive) { onRemoveDownload() }
        } message: {
            Text("Do you really want to remove all \"selection\" playlist songs from the Downloaded Songs storage?")
        }
    }
}

// SelectionMediaMetadataMenu(songSelection: List<MediaMetadata>,
//   currentItems: List<Timeline.Window>, onDismiss, clearAction)
// No action grid, no library row; Delete (remove from queue) comes FIRST.
struct OTSelectionMediaMetadataMenuView: View {
    var songs: [SongItem] = []           // MediaMetadata selection (id/title/liked)
    var currentItemsCount: Int = 0       // currentItems: List<Timeline.Window>
    var onDismiss: () -> Void = {}
    var clearAction: () -> Void = {}
    var allLiked: Bool = false           // isNotEmpty && all { it.liked }
    var autoDownloadOnLike: Bool = true  // AutoDownloadOnLikeKey, default true
    var downloadState: OTMenuCDownloadState = .stopped
    var onDeleteFromQueue: () -> Void = {} // player.removeMediaItem(firstPeriodIndex - i++) if COMMAND_CHANGE_MEDIA_ITEMS
    var onPlay: () -> Void = {}
    var onShuffle: () -> Void = {}
    var onAddToQueue: () -> Void = {}
    var onLikeAll: () -> Void = {}       // see row comment; menu stays open, no clearAction
    var onDownload: () -> Void = {}
    var onRemoveDownload: () -> Void = {}
    var addToPlaylistContent: () -> AnyView = { AnyView(EmptyView()) }
    var hasAddToPlaylistContent: Bool = false

    @State private var showChoosePlaylistDialog = false
    @State private var showRemoveDownloadDialog = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Brief-added count header (Kotlin: no header, LazyColumn only):
                OTMenuThemeHeader(title: "\(songs.count) selected",
                                  subtitle: songs.first?.title,
                                  thumbnailURL: songs.first?.thumbnailURL)
                OTMenuCSection {
                    VStack(spacing: 0) {
                        if currentItemsCount > 0 { // if (currentItems.isNotEmpty())
                            OTMenuThemeRow(item: OTMenuThemeItem(
                                id: "delete", title: "Delete", // R.string.delete
                                systemImage: "trash", androidIcon: "delete") {
                                onDismiss(); onDeleteFromQueue(); clearAction()
                            })
                            OTMenuCDivider(leadingInset: 16)
                        }
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "play", title: "Play", // R.string.play
                            systemImage: "play.fill", androidIcon: "play") {
                            onDismiss(); onPlay(); clearAction()
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "shuffle", title: "Shuffle", // R.string.shuffle
                            systemImage: "shuffle", androidIcon: "shuffle") {
                            onDismiss(); onShuffle(); clearAction()
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "addToQueue", title: "Add to queue", // R.string.add_to_queue
                            systemImage: "list.bullet", androidIcon: "queue_music") {
                            onDismiss(); onAddToQueue(); clearAction()
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "addToPlaylist", title: "Add to playlist", // R.string.add_to_playlist
                            systemImage: "text.badge.plus", androidIcon: "playlist_add") {
                            showChoosePlaylistDialog = true
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "likeAll",
                            title: "Like all", // R.string.like_all — always, even when allLiked
                            systemImage: allLiked ? "heart.fill" : "heart",
                            androidIcon: allLiked ? "favorite" : "favorite_border") {
                            // allLiked: toggleLike every song (unlike all).
                            // else: toggleLike only !liked; if autoDownloadOnLike,
                            // autoDownloadSong(id, title) for each newly liked.
                            // No onDismiss / clearAction in Kotlin.
                            onLikeAll()
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: otMenuCDownloadItem(
                            id: "download", state: downloadState,
                            onDownload: onDownload,
                            onRemoveDownload: { showRemoveDownloadDialog = true }))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        // AddToPlaylistDialog(onGetSong = { map { database.insert(it); it.id } },
        //   onAddComplete = Toast added_* strings)
        .sheet(isPresented: $showChoosePlaylistDialog) {
            if hasAddToPlaylistContent {
                addToPlaylistContent()
            } else {
                OTMenuCAddToPlaylistSheet()
            }
        }
        .alert("Remove download", isPresented: $showRemoveDownloadDialog) {
            Button("Cancel", role: .cancel) {}
            Button("OK", role: .destructive) { onRemoveDownload() }
        } message: {
            // R.string.remove_download_playlist_confirm with literal "selection"
            Text("Do you really want to remove all \"selection\" playlist songs from the Downloaded Songs storage?")
        }
    }
}

// MARK: - ui/menu/SongMenu.kt (960 lines)
// @Composable fun SongMenu(originalSong: Song, event: Event? = null, navController,
//   playlistSong: PlaylistSong? = null, playlistBrowseId: String? = null, onDismiss,
//   isFromCache: Boolean = false, metadata: ItemMetadata? = null)
// Kotlin state: song = database.song(id) live row ?: originalSong;
// downloadState = metadata?.downloadState ?: download?.state;
// prefs: ArtistSeparatorsKey (",;/&"), AutoDownloadOnLikeKey (true),
// ExternalDownloaderEnabledKey (false), ExternalDownloaderPackageKey (""),
// SpeedDialSongIdsKey ("", split ",", distinct, take(24));
// orderedArtists = songArtistMap sorted by position; splitArtists per separators;
// refetchIconDegree animated 800ms tween (rotationZ).
// Layout: Surface(28.dp) SongListItem header (badges = {}, heart trailing) +
// Spacer(16.dp), LazyColumn of MenuSurfaceSection cards, Spacer(12.dp) between.
struct OTSongMenuView: View {
    var song: SongItem
    var subtitle: String? = nil          // SongListItem supporting text (artists • duration)
    var hasEvent: Bool = false           // event: Event? = null (history row)
    var hasPlaylistSong: Bool = false    // playlistSong: PlaylistSong? = null
    var playlistBrowseID: String? = nil  // playlistBrowseId: String? = null
    var onDismiss: () -> Void = {}
    var isFromCache: Bool = false        // isFromCache: Boolean = false
    var isLiked: Bool = false            // song.song.liked
    var inLibrary: Bool = false          // song.song.inLibrary != null
    var albumID: String? = nil           // song.song.albumId
    var artists: [OTMenuCArtistRef] = [] // orderedArtists (position-sorted)
    var artistSeparators: String = ",;/&" // ArtistSeparatorsKey default
    var autoDownloadOnLike: Bool = true
    var externalDownloaderEnabled: Bool = false // ExternalDownloaderEnabledKey default false
    var externalDownloaderPackage: String = ""  // ExternalDownloaderPackageKey default ""
    var isInSpeedDial: Bool = false      // song.id in speedDialSongs (max 24)
    var downloadState: OTMenuCDownloadState = .stopped // metadata?.downloadState ?: download?.state
    var onToggleLike: () -> Void = {}    // toggleLike + syncUtils.likeSong + autoDownload if liked&&pref
    var onStartRadio: () -> Void = {}    // playQueue(YouTubeQueue.radio(metadata))
    var onPlayNext: () -> Void = {}      // playNext(song.toMediaItem())
    var onAddToQueue: () -> Void = {}    // addToQueue(song.toMediaItem())
    var onShare: (String) -> Void = { _ in } // ACTION_SEND "https://music.youtube.com/watch?v=${id}"
    var onSaveEdit: (String, String) -> Void = { _, _ in } // update title + first artist name
    var onToggleLibrary: () -> Void = {} // database.query { update(toggleLibrary()) }
    var onToggleSpeedDial: () -> Void = {} // rewrite SpeedDialSongIdsKey (distinct, take 24)
    var onRemoveFromHistory: () -> Void = {}  // database.query { delete(event) }
    var onRemoveFromPlaylist: () -> Void = {} // move to maxPosition, delete map, YouTube.removeFromPlaylist(browseId, songId, setVideoId)
    var onRemoveFromCache: () -> Void = {}    // cacheViewModel.removeSongFromCache(song.id)
    var onDownload: () -> Void = {}      // sendAddDownload + syncOfflineAssets + Toast "Downloading"
    var onRemoveDownload: () -> Void = {} // sendRemoveDownload immediately, NO confirm here
    var onOpenWithDownloader: (String) -> Void = { _ in } // ACTION_VIEW setPackage(package) — Android-only, captioned
    var onViewArtist: (String) -> Void = { _ in } // navController.navigate("artist/${id}")
    var onViewAlbum: (String) -> Void = { _ in }  // navController.navigate("album/${albumId}")
    var onRefetch: () -> Void = {}       // YouTube.queue(listOf(id)) -> database.update(song, newMetadata)
    var onDetails: () -> Void = {}       // bottomSheetPageState.show { ShowMediaInfo(song.id) }
    var addToPlaylistContent: () -> AnyView = { AnyView(EmptyView()) }
    var hasAddToPlaylistContent: Bool = false
    var alreadyInPlaylistTitles: [String] = [] // notAddedList equivalent (single song)

    @State private var showEditDialog = false
    @State private var showChoosePlaylistDialog = false
    @State private var showErrorPlaylistAddDialog = false // never set true in Kotlin
    @State private var showSelectArtistDialog = false
    @State private var showDownloaderNotConfigured = false
    @State private var titleField = ""   // TextFieldValue(song.song.title), saveable
    @State private var artistField = ""  // TextFieldValue(first artist name ?: "")
    @State private var refetchIconDegree: Double = 0

    private var splitArtists: [OTMenuCSplitArtist] {
        otMenuCSplitArtists(artists, separators: artistSeparators)
    }
    private var isLocal: Bool { song.isLocal } // song.song.isLocal

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                OTMenuThemeHeader(title: song.title, subtitle: subtitle,
                                  thumbnailURL: song.thumbnailURL)
                OTMenuCFavoriteButton(isFavorite: isLiked, action: onToggleLike)
                Spacer().frame(height: 16)

                // primaryActions (listOfNotNull): radio? / playNext / addToQueue /
                // addToPlaylist / share? / edit — radio+share omitted for local files.
                OTMenuCSection {
                    OTMenuCActionGrid(actions: primaryActions)
                }
                Spacer().frame(height: 12)

                OTMenuCSection {
                    OTMenuThemeRow(item: OTMenuThemeItem(
                        id: "toggleLibrary",
                        title: inLibrary ? "Remove from library" : "Add to library",
                        // R.string.remove_from_library / R.string.add_to_library
                        systemImage: inLibrary ? "checkmark.circle.fill" : "plus.circle",
                        androidIcon: inLibrary ? "library_add_check" : "library_add") {
                        onDismiss(); onToggleLibrary()
                    })
                }
                Spacer().frame(height: 12)

                OTMenuCSection {
                    OTMenuThemeRow(item: OTMenuThemeItem(
                        id: "speedDial",
                        title: isInSpeedDial ? "Remove from speed dial" : "Pin to speed dial",
                        // R.string.remove_from_speed_dial / R.string.pin_to_speed_dial
                        systemImage: isInSpeedDial ? "bookmark.fill" : "bookmark",
                        androidIcon: isInSpeedDial ? "bookmark_filled" : "bookmark") {
                        onToggleSpeedDial(); onDismiss()
                    })
                }

                if hasEvent || hasPlaylistSong || !isLocal {
                    Spacer().frame(height: 12)
                    OTMenuCSection {
                        VStack(spacing: 0) {
                            if hasEvent {
                                OTMenuThemeRow(item: OTMenuThemeItem(
                                    id: "removeFromHistory", title: "Remove from history",
                                    // R.string.remove_from_history, error tint
                                    systemImage: "trash", androidIcon: "delete",
                                    isDestructive: true) {
                                    onDismiss(); onRemoveFromHistory()
                                })
                                OTMenuCDivider() // Kotlin: divider after event row unconditionally
                            }
                            if hasPlaylistSong {
                                OTMenuThemeRow(item: OTMenuThemeItem(
                                    id: "removeFromPlaylist", title: "Remove from playlist",
                                    // R.string.remove_from_playlist, error tint
                                    systemImage: "trash", androidIcon: "delete",
                                    isDestructive: true) {
                                    onRemoveFromPlaylist() // IO, then Main onDismiss in Kotlin
                                    onDismiss()
                                })
                                OTMenuCDivider()
                            }
                            if !isLocal {
                                if isFromCache {
                                    OTMenuThemeRow(item: OTMenuThemeItem(
                                        id: "removeFromCache", title: "Remove from cache",
                                        // R.string.remove_from_cache, error tint
                                        systemImage: "trash", androidIcon: "delete",
                                        isDestructive: true) {
                                        onDismiss(); onRemoveFromCache()
                                    })
                                    OTMenuCDivider()
                                }
                                // Download row: immediate remove, no confirm dialog.
                                OTMenuThemeRow(item: otMenuCDownloadItem(
                                    id: "download", state: downloadState,
                                    onDownload: onDownload,
                                    onRemoveDownload: onRemoveDownload))
                                if externalDownloaderEnabled {
                                    OTMenuCDivider()
                                    OTMenuThemeRow(item: OTMenuThemeItem(
                                        id: "openWithDownloader", title: "Open with Downloader",
                                        // R.string.open_with_downloader
                                        systemImage: "arrow.down.circle", androidIcon: "download") {
                                        onDismiss()
                                        if externalDownloaderPackage.isEmpty {
                                            // Toast external_downloader_not_configured (LONG)
                                            showDownloaderNotConfigured = true
                                        } else {
                                            // Android-only: Intent ACTION_VIEW setPackage(pkg);
                                            // ActivityNotFound -> Toast external_downloader_not_installed.
                                            onOpenWithDownloader("https://music.youtube.com/watch?v=\(song.id)")
                                        }
                                    })
                                }
                            }
                        }
                    }
                }

                if !isLocal { // view artist/album don't apply to on-device files
                    Spacer().frame(height: 12)
                    OTMenuCSection {
                        VStack(spacing: 0) {
                            OTMenuThemeRow(item: OTMenuThemeItem(
                                id: "viewArtist", title: "View artist", // R.string.view_artist
                                systemImage: "person.crop.circle", androidIcon: "artist") {
                                if splitArtists.count == 1, let artistID = splitArtists[0].artistID {
                                    onViewArtist(artistID); onDismiss()
                                } else {
                                    showSelectArtistDialog = true
                                }
                            })
                            if let albumID { // if (song.song.albumId != null)
                                OTMenuCDivider()
                                OTMenuThemeRow(item: OTMenuThemeItem(
                                    id: "viewAlbum", title: "View album", // R.string.view_album
                                    systemImage: "square.stack", androidIcon: "album") {
                                    onDismiss(); onViewAlbum(albumID)
                                })
                            }
                        }
                    }
                    Spacer().frame(height: 12)
                    OTMenuCSection {
                        VStack(spacing: 0) {
                            // Refetch row with rotating sync icon (graphicsLayer rotationZ,
                            // animateFloatAsState tween 800ms, degree -= 360 per tap).
                            Button {
                                withAnimation(.easeInOut(duration: 0.8)) {
                                    refetchIconDegree -= 360
                                }
                                onRefetch() // menu stays open in Kotlin
                            } label: {
                                HStack(spacing: 16) {
                                    Image(systemName: "arrow.triangle.2.circlepath") // R.drawable.sync
                                        .rotationEffect(.degrees(refetchIconDegree))
                                        .frame(width: 24)
                                    Text("Refetch") // R.string.refetch
                                    Spacer()
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            OTMenuCDivider()
                            OTMenuThemeRow(item: OTMenuThemeItem(
                                id: "details", title: "Details", // R.string.details
                                systemImage: "info.circle", androidIcon: "info") {
                                onDismiss(); onDetails() // ShowMediaInfo(song.id) sheet
                            })
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        // TextFieldDialog(icon = edit, title = R.string.edit_song,
        //   fields = [R.string.song_title, R.string.artist_name], onDoneMultiple)
        .sheet(isPresented: $showEditDialog) {
            NavigationStack {
                Form {
                    TextField("Song title", text: $titleField)   // R.string.song_title
                    TextField("Artist name", text: $artistField) // R.string.artist_name
                }
                .navigationTitle("Edit song") // R.string.edit_song
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showEditDialog = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            showEditDialog = false
                            onSaveEdit(titleField, artistField)
                            onDismiss()
                        }
                    }
                }
            }
            .presentationDetents([.medium])
            .onAppear {
                titleField = song.title
                artistField = artists.first?.name ?? ""
            }
        }
        // AddToPlaylistDialog(onGetSong = { listOf(song.id) },
        //   onAddComplete = Toast added_to_playlist / added_to_n_playlists)
        .sheet(isPresented: $showChoosePlaylistDialog) {
            if hasAddToPlaylistContent {
                addToPlaylistContent()
            } else {
                OTMenuCAddToPlaylistSheet()
            }
        }
        .sheet(isPresented: $showErrorPlaylistAddDialog) {
            OTMenuCAlreadyInPlaylistSheet(songTitles: alreadyInPlaylistTitles,
                                          onDismiss: onDismiss)
        }
        .sheet(isPresented: $showSelectArtistDialog) {
            OTMenuCSelectArtistSheet(
                splitArtists: otMenuCDistinctSplitArtists(splitArtists),
                showsThumbnails: true, // 40.dp CircleShape AsyncImage rows
                onSelectArtist: { artistID in
                    onViewArtist(artistID); onDismiss()
                })
        }
        .alert("Open with Downloader", isPresented: $showDownloaderNotConfigured) {
            Button("OK", role: .cancel) {}
        } message: {
            // R.string.external_downloader_not_configured
            Text("No external downloader configured. Set one in Settings → Player.")
        }
    }

    private var primaryActions: [OTMenuThemeItem] {
        var actions: [OTMenuThemeItem] = []
        if !isLocal {
            actions.append(OTMenuThemeItem(
                id: "startRadio", title: "Start radio", // R.string.start_radio
                systemImage: "dot.radiowaves.left.and.right", androidIcon: "radio") {
                onDismiss(); onStartRadio()
            })
        }
        actions.append(OTMenuThemeItem(
            id: "playNext", title: "Play next", // R.string.play_next
            systemImage: "text.line.first.and.arrowtriangle.forward", androidIcon: "playlist_play") {
            onDismiss(); onPlayNext()
        })
        actions.append(OTMenuThemeItem(
            id: "addToQueue", title: "Add to queue", // R.string.add_to_queue
            systemImage: "list.bullet", androidIcon: "queue_music") {
            onDismiss(); onAddToQueue()
        })
        actions.append(OTMenuThemeItem(
            id: "addToPlaylist", title: "Add to playlist", // R.string.add_to_playlist
            systemImage: "text.badge.plus", androidIcon: "playlist_add") {
            showChoosePlaylistDialog = true
        })
        if !isLocal {
            actions.append(OTMenuThemeItem(
                id: "share", title: "Share", // R.string.share
                systemImage: "square.and.arrow.up", androidIcon: "share") {
                onDismiss()
                onShare("https://music.youtube.com/watch?v=\(song.id)")
            })
        }
        actions.append(OTMenuThemeItem(
            id: "edit", title: "Edit", // R.string.edit
            systemImage: "pencil", androidIcon: "edit") {
            showEditDialog = true
        })
        return actions
    }
}

// MARK: - ui/menu/YouTubeAlbumMenu.kt (539 lines)
// @Composable fun YouTubeAlbumMenu(albumItem: AlbumItem, navController, onDismiss)
// Kotlin: LaunchedEffect fetches YouTube.album(id) into DB if album row missing;
// album = database.albumWithSongs(id); downloadState collapsed over album songs;
// splitArtists from album.artists with ArtistSeparatorsKey (",;/&").
// Layout: YouTubeListItem header (badges = {}, heart trailing), HorizontalDivider,
// Spacer(12.dp), LazyColumn: action grid, then one MenuSurfaceSection/NewMenuGroup.
struct OTYouTubeAlbumMenuView: View {
    var album: AlbumItem
    var subtitle: String? = nil          // YouTubeListItem supporting text (artist • year)
    var onDismiss: () -> Void = {}
    var isBookmarked: Bool = false       // album?.album?.bookmarkedAt != null
    var hasSongs: Bool = false           // album?.songs non-empty (Play/Shuffle gate)
    var hasArtists: Bool = false         // albumItem.artists?.let { view artist row }
    var artists: [OTMenuCArtistRef] = [] // album?.artists
    var artistSeparators: String = ",;/&"
    var downloadState: OTMenuCDownloadState = .stopped
    var shareLink: String = ""           // albumItem.shareLink
    var onToggleBookmark: () -> Void = {} // database.query { album.toggleLike() }
    var onPlay: () -> Void = {}          // playQueue(YouTubeAlbumRadio(albumItem.playlistId))
    var onShuffle: () -> Void = {}       // Kotlin bug kept: also YouTubeAlbumRadio(playlistId), no shuffle
    var onShare: (String) -> Void = { _ in } // ACTION_SEND albumItem.shareLink
    var onPlayNext: () -> Void = {}      // playNext(album.songs)
    var onAddToQueue: () -> Void = {}    // addToQueue(album.songs)
    var onDownload: () -> Void = {}      // sendAddDownload per album song; menu stays open
    var onRemoveDownload: () -> Void = {} // sendRemoveDownload per song immediately, no confirm
    var onViewArtist: (String) -> Void = { _ in } // navigate("artist/${id}")
    var addToPlaylistContent: () -> AnyView = { AnyView(EmptyView()) }
    var hasAddToPlaylistContent: Bool = false
    var alreadyInPlaylistTitles: [String] = [] // notAddedList (never populated in Kotlin)

    @State private var showChoosePlaylistDialog = false
    @State private var showErrorPlaylistAddDialog = false // never set true in Kotlin
    @State private var showSelectArtistDialog = false

    private var splitArtists: [OTMenuCSplitArtist] {
        otMenuCSplitArtists(artists, separators: artistSeparators)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                OTMenuThemeHeader(title: album.title, subtitle: subtitle,
                                  thumbnailURL: album.thumbnailURL)
                OTMenuCFavoriteButton(isFavorite: isBookmarked, action: onToggleBookmark)
                Divider() // HorizontalDivider()
                Spacer().frame(height: 12)

                // NewActionGrid: Play / Shuffle / Share
                OTMenuCActionGrid(actions: [
                    OTMenuThemeItem(id: "play", title: "Play", // R.string.play
                                    systemImage: "play.fill", androidIcon: "play") {
                        onDismiss()
                        if hasSongs { onPlay() }
                    },
                    OTMenuThemeItem(id: "shuffle", title: "Shuffle", // R.string.shuffle
                                    systemImage: "shuffle", androidIcon: "shuffle") {
                        onDismiss()
                        if hasSongs { onShuffle() }
                    },
                    OTMenuThemeItem(id: "share", title: "Share", // R.string.share
                                    systemImage: "square.and.arrow.up", androidIcon: "share") {
                        onDismiss(); onShare(shareLink)
                    },
                ])

                OTMenuCSection {
                    VStack(spacing: 0) {
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "playNext", title: "Play next", // R.string.play_next
                            systemImage: "text.line.first.and.arrowtriangle.forward", androidIcon: "playlist_play") {
                            onPlayNext(); onDismiss()
                        })
                        OTMenuCDivider(leadingInset: 16) // MenuDivider()
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "addToQueue", title: "Add to queue", // R.string.add_to_queue
                            systemImage: "list.bullet", androidIcon: "queue_music") {
                            onAddToQueue(); onDismiss()
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "addToPlaylist", title: "Add to playlist", // R.string.add_to_playlist
                            systemImage: "text.badge.plus", androidIcon: "playlist_add") {
                            showChoosePlaylistDialog = true
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: otMenuCDownloadItem(
                            id: "download", state: downloadState,
                            onDownload: onDownload,
                            onRemoveDownload: onRemoveDownload))
                        if hasArtists { // albumItem.artists?.let { ... }
                            OTMenuCDivider(leadingInset: 16)
                            OTMenuThemeRow(item: OTMenuThemeItem(
                                id: "viewArtist", title: "View artist", // R.string.view_artist
                                systemImage: "person.crop.circle", androidIcon: "artist") {
                                if splitArtists.count == 1, let artistID = splitArtists[0].artistID {
                                    onViewArtist(artistID); onDismiss()
                                } else {
                                    showSelectArtistDialog = true
                                }
                            })
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        // AddToPlaylistDialog(onGetSong = { playlist ->
        //   IO YouTube.addPlaylistToPlaylist(playlist.browseId, album.playlistId);
        //   album.songs.map { it.id } }, onAddComplete = Toast added_* strings)
        .sheet(isPresented: $showChoosePlaylistDialog) {
            if hasAddToPlaylistContent {
                addToPlaylistContent()
            } else {
                OTMenuCAddToPlaylistSheet()
            }
        }
        .sheet(isPresented: $showErrorPlaylistAddDialog) {
            OTMenuCAlreadyInPlaylistSheet(songTitles: alreadyInPlaylistTitles,
                                          onDismiss: onDismiss)
        }
        .sheet(isPresented: $showSelectArtistDialog) {
            // Bold 18.sp text rows, no thumbnails in this file.
            OTMenuCSelectArtistSheet(
                splitArtists: otMenuCDistinctSplitArtists(splitArtists),
                showsThumbnails: false,
                onSelectArtist: { artistID in
                    onViewArtist(artistID); onDismiss()
                })
        }
    }
}

/// Kotlin: splitArtists.distinctBy { it.name } (order-preserving).
func otMenuCDistinctSplitArtists(_ artists: [OTMenuCSplitArtist]) -> [OTMenuCSplitArtist] {
    var seen = Set<String>()
    return artists.filter { seen.insert($0.name).inserted }
}

// MARK: - ui/menu/YouTubeArtistMenu.kt (193 lines)
// @Composable fun YouTubeArtistMenu(artist: ArtistItem, onDismiss)
// Kotlin: libraryArtist = database.artist(artist.id);
// layout: YouTubeListItem header (trailingContent = {}), HorizontalDivider,
// Spacer(12.dp), LazyColumn: action grid, subscribe MenuSurfaceSection.
// isPortrait computed but unused — captioned, not ported.
struct OTYouTubeArtistMenuView: View {
    var artist: ArtistItem
    var subtitle: String? = nil          // YouTubeListItem supporting text (subscribers)
    var onDismiss: () -> Void = {}
    var hasRadioEndpoint: Bool = false   // artist.radioEndpoint?.let { Start radio }
    var hasShuffleEndpoint: Bool = false // artist.shuffleEndpoint?.let { Shuffle }
    var isSubscribed: Bool = false       // libraryArtist?.artist?.bookmarkedAt != null
    var shareLink: String = ""           // artist.shareLink
    var onStartRadio: () -> Void = {}    // playQueue(YouTubeQueue(radioEndpoint))
    var onShuffle: () -> Void = {}       // playQueue(YouTubeQueue(shuffleEndpoint))
    var onShare: (String) -> Void = { _ in } // ACTION_SEND artist.shareLink
    var onToggleSubscribe: () -> Void = {} // update(toggleLike()) or insert(ArtistEntity(...).toggleLike())

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                OTMenuThemeHeader(title: artist.name, subtitle: subtitle ?? artist.subscriberCountText,
                                  thumbnailURL: artist.thumbnailURL, isRoundThumbnail: true)
                Divider() // HorizontalDivider()
                Spacer().frame(height: 12)

                // NewActionGrid buildList: Start radio? / Shuffle? / Share (always)
                OTMenuCActionGrid(actions: gridActions)

                // Suscribirse / Suscrito row in its own section card.
                OTMenuCSection {
                    OTMenuThemeRow(item: OTMenuThemeItem(
                        id: "subscribe",
                        title: isSubscribed ? "Subscribed" : "Subscribe",
                        // R.string.subscribed / R.string.subscribe
                        systemImage: isSubscribed ? "person.crop.circle.badge.checkmark" : "person.crop.circle.badge.plus",
                        androidIcon: isSubscribed ? "subscribed" : "subscribe",
                        showsCheckmark: isSubscribed) {
                        onToggleSubscribe() // menu stays open in Kotlin
                    })
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }

    private var gridActions: [OTMenuThemeItem] {
        var actions: [OTMenuThemeItem] = []
        if hasRadioEndpoint {
            actions.append(OTMenuThemeItem(
                id: "startRadio", title: "Start radio", // R.string.start_radio
                systemImage: "dot.radiowaves.left.and.right", androidIcon: "radio") {
                onStartRadio(); onDismiss()
            })
        }
        if hasShuffleEndpoint {
            actions.append(OTMenuThemeItem(
                id: "shuffle", title: "Shuffle", // R.string.shuffle
                systemImage: "shuffle", androidIcon: "shuffle") {
                onShuffle(); onDismiss()
            })
        }
        actions.append(OTMenuThemeItem(
            id: "share", title: "Share", // R.string.share
            systemImage: "square.and.arrow.up", androidIcon: "share") {
            onShare(shareLink); onDismiss()
        })
        return actions
    }
}

// MARK: - ui/menu/YouTubePlaylistMenu.kt (803 lines)
// @Composable fun YouTubePlaylistMenu(playlist: PlaylistItem,
//   songs: List<SongItem> = emptyList(), coroutineScope, onDismiss,
//   selectAction: () -> Void = {}, canSelect: Boolean = false,
//   snackbarHostState: SnackbarHostState? = null)
// Kotlin: dbPlaylist = database.playlistByBrowseId(playlist.id);
// downloadState collapsed over songs (stays STOPPED when songs empty);
// empty songs are fetched on demand via YouTube.playlist(id).completed().
// Layout: Surface(28.dp) YouTubeListItem header (heart trailing iff
// id != "LM" && !isEditable) + Spacer(16.dp), LazyColumn of section cards.
struct OTYouTubePlaylistMenuView: View {
    var playlist: PlaylistItem
    var subtitle: String? = nil          // YouTubeListItem supporting text (author • count)
    var songCount: Int = 0               // songs.size
    var onDismiss: () -> Void = {}
    var selectAction: () -> Void = {}    // selectAction: () -> Void = {}
    var canSelect: Bool = false          // canSelect: Boolean = false
    var isBookmarked: Bool = false       // dbPlaylist?.playlist?.bookmarkedAt != null
    var hasPlayEndpoint: Bool = false    // playlist.playEndpoint?.let { Play }
    var hasShuffleEndpoint: Bool = false // playlist.shuffleEndpoint?.let { Shuffle }
    var hasRadioEndpoint: Bool = false   // playlist.radioEndpoint?.let { Start radio }
    var isAutoSync: Bool = false         // dbPlaylist?.playlist?.isAutoSync ?: false
    var downloadState: OTMenuCDownloadState = .stopped
    var shareLink: String = ""           // playlist.shareLink
    var onToggleBookmark: () -> Void = {} // insert PlaylistEntity+song maps, or update+toggleLike
    var onPlay: () -> Void = {}          // playQueue(YouTubeQueue(playEndpoint))
    var onShuffle: () -> Void = {}       // playQueue(YouTubeQueue(shuffleEndpoint))
    var onStartRadio: () -> Void = {}    // playQueue(YouTubeQueue(radioEndpoint))
    var onPlayNext: () -> Void = {}      // playNext(songs.ifEmpty { fetch })
    var onAddToQueue: () -> Void = {}    // addToQueue(songs.ifEmpty { fetch })
    var onImportPlaylist: () -> Void = {} // ImportPlaylistDialog confirm (insert songs)
    var onToggleAutoSync: (Bool) -> Void = { _ in } // see yt_sync row comment
    var onDownload: () -> Void = {}      // sendAddDownload per song (fetch if empty)
    var onRemoveDownload: () -> Void = {} // sendRemoveDownload per song (after confirm)
    var onShare: (String) -> Void = { _ in } // ACTION_SEND playlist.shareLink
    var addToPlaylistContent: () -> AnyView = { AnyView(EmptyView()) }
    var hasAddToPlaylistContent: Bool = false
    var importPlaylistContent: () -> AnyView = { AnyView(EmptyView()) }
    var hasImportPlaylistContent: Bool = false
    var alreadyInPlaylistTitles: [String] = [] // notAddedList (never populated)

    @State private var showChoosePlaylistDialog = false
    @State private var showImportPlaylistDialog = false
    @State private var showErrorPlaylistAddDialog = false // never set true in Kotlin
    @State private var showRemoveDownloadDialog = false
    @State private var autoSyncOn = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                OTMenuThemeHeader(title: playlist.title, subtitle: subtitle ?? playlist.songCountText,
                                  thumbnailURL: playlist.thumbnailURL)
                if playlist.id != "LM" && !playlist.isEditable {
                    OTMenuCFavoriteButton(isFavorite: isBookmarked, action: onToggleBookmark)
                }
                Spacer().frame(height: 16)

                // primaryActions buildList: Play? / Shuffle? / Start radio?
                OTMenuCSection {
                    OTMenuCActionGrid(actions: gridActions)
                }
                Spacer().frame(height: 12)

                OTMenuCSection {
                    VStack(spacing: 0) {
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "playNext", title: "Play next", // R.string.play_next
                            systemImage: "text.line.first.and.arrowtriangle.forward", androidIcon: "playlist_play") {
                            onPlayNext(); onDismiss()
                        })
                        OTMenuCDivider()
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "addToQueue", title: "Add to queue", // R.string.add_to_queue
                            systemImage: "list.bullet", androidIcon: "queue_music") {
                            onAddToQueue(); onDismiss()
                        })
                        OTMenuCDivider()
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "addToPlaylist", title: "Add to playlist", // R.string.add_to_playlist
                            systemImage: "text.badge.plus", androidIcon: "playlist_add") {
                            showChoosePlaylistDialog = true
                        })
                        OTMenuCDivider()
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "importPlaylist", title: "Import playlist", // R.string.import_playlist
                            systemImage: "plus.circle", androidIcon: "add") {
                            showImportPlaylistDialog = true
                        })
                        OTMenuCDivider()
                        // yt_sync row with trailing Switch (not clickable row in Kotlin).
                        // Toggle on: create local playlist+maps if missing (fetch songs;
                        // empty fetch -> snackbar/Toast R.string.import_failed "Import
                        // failed"), else update isAutoSync + syncUtils.syncAutoSyncPlaylists();
                        // success -> R.string.playlist_synced "Playlist synced";
                        // exception -> "Import failed: {message}".
                        HStack(spacing: 16) {
                            Image(systemName: "arrow.triangle.2.circlepath") // R.drawable.sync
                                .frame(width: 24)
                            Text("Auto sync with account") // R.string.yt_sync
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { autoSyncOn },
                                set: { newValue in
                                    autoSyncOn = newValue
                                    onToggleAutoSync(newValue)
                                }))
                                .labelsHidden()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                    }
                }
                Spacer().frame(height: 12)

                OTMenuCSection {
                    OTMenuThemeRow(item: otMenuCDownloadItem(
                        id: "download", state: downloadState,
                        onDownload: onDownload,
                        onRemoveDownload: { showRemoveDownloadDialog = true }))
                }
                Spacer().frame(height: 12)

                OTMenuCSection {
                    VStack(spacing: 0) {
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "share", title: "Share", // R.string.share
                            systemImage: "square.and.arrow.up", androidIcon: "share") {
                            onShare(shareLink); onDismiss()
                        })
                        if canSelect {
                            OTMenuCDivider()
                            OTMenuThemeRow(item: OTMenuThemeItem(
                                id: "select", title: "Select all", // R.string.select
                                systemImage: "checkmark.circle", androidIcon: "select_all") {
                                onDismiss(); selectAction()
                            })
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .onAppear { autoSyncOn = isAutoSync }
        // AddToPlaylistDialog(onGetSong = { insert all songs (fetch if empty); ids },
        //   onAddComplete = Toast added_* strings)
        .sheet(isPresented: $showChoosePlaylistDialog) {
            if hasAddToPlaylistContent {
                addToPlaylistContent()
            } else {
                OTMenuCAddToPlaylistSheet()
            }
        }
        // ImportPlaylistDialog(isVisible, onGetSong = same fetch+insert,
        //   playlistTitle, browseId, snackbarHostState, onDismiss) — own file
        //   (Batch 6C Part A/B); injected port or caption/confirm sheet.
        .sheet(isPresented: $showImportPlaylistDialog) {
            if hasImportPlaylistContent {
                importPlaylistContent()
            } else {
                NavigationStack {
                    VStack(spacing: 12) {
                        Image(systemName: "square.and.arrow.down").font(.largeTitle)
                        Text("Import playlist") // R.string.import_playlist
                            .font(.headline)
                        Text(playlist.title).foregroundStyle(.secondary)
                        Button("Import playlist") {
                            showImportPlaylistDialog = false
                            onImportPlaylist()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(24)
                    .navigationTitle("Import playlist")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showImportPlaylistDialog = false }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
        .sheet(isPresented: $showErrorPlaylistAddDialog) {
            OTMenuCAlreadyInPlaylistSheet(songTitles: alreadyInPlaylistTitles,
                                          onDismiss: onDismiss)
        }
        // DefaultDialog remove_download_playlist_confirm(playlist.title), Cancel / OK
        .alert("Remove download", isPresented: $showRemoveDownloadDialog) {
            Button("Cancel", role: .cancel) {}
            Button("OK", role: .destructive) { onRemoveDownload() }
        } message: {
            Text("Do you really want to remove all \"\(playlist.title)\" playlist songs from the Downloaded Songs storage?")
        }
    }

    private var gridActions: [OTMenuThemeItem] {
        var actions: [OTMenuThemeItem] = []
        if hasPlayEndpoint {
            actions.append(OTMenuThemeItem(
                id: "play", title: "Play", // R.string.play
                systemImage: "play.fill", androidIcon: "play") {
                onPlay(); onDismiss()
            })
        }
        if hasShuffleEndpoint {
            actions.append(OTMenuThemeItem(
                id: "shuffle", title: "Shuffle", // R.string.shuffle
                systemImage: "shuffle", androidIcon: "shuffle") {
                onShuffle(); onDismiss()
            })
        }
        if hasRadioEndpoint {
            actions.append(OTMenuThemeItem(
                id: "startRadio", title: "Start radio", // R.string.start_radio
                systemImage: "dot.radiowaves.left.and.right", androidIcon: "radio") {
                onStartRadio(); onDismiss()
            })
        }
        return actions
    }
}

// MARK: - ui/menu/YouTubeSongMenu.kt (578 lines)
// @Composable fun YouTubeSongMenu(song: SongItem, navController, onDismiss)
// Kotlin: librarySong = database.song(song.id); download = downloadUtil.getDownload(id);
// prefs ArtistSeparatorsKey (",;/&"), AutoDownloadOnLikeKey (true),
// ExternalDownloaderEnabledKey (false), ExternalDownloaderPackageKey ("");
// artists = song.artists with non-null id; splitArtists per separators.
// Layout: ListItem header (basicMarquee title, joinByBullet(artists, duration)
// supporting, thumbnail leading, heart trailing), HorizontalDivider, LazyColumn:
// Spacer(12.dp), action grid, one MenuSurfaceSection card.
struct OTYouTubeSongMenuView: View {
    var song: SongItem
    var subtitle: String? = nil          // joinByBullet(artists, makeTimeString(duration))
    var onDismiss: () -> Void = {}
    var isLiked: Bool = false            // librarySong?.song?.liked == true
    var inLibrary: Bool = false          // librarySong?.song?.inLibrary != null
    var albumID: String? = nil           // song.album?.id (view album row iff non-nil)
    var artists: [OTMenuCArtistRef] = [] // song.artists with id != null
    var artistSeparators: String = ",;/&"
    var autoDownloadOnLike: Bool = true
    var externalDownloaderEnabled: Bool = false
    var externalDownloaderPackage: String = ""
    var downloadState: OTMenuCDownloadState = .stopped // download?.state
    var shareLink: String = ""           // song.shareLink
    var onToggleLike: () -> Void = {}    // insert/toggleLike + syncUtils.likeSong + autoDownload
    var onPlayNext: () -> Void = {}      // playNext(song.toMediaItem())
    var onAddToQueue: () -> Void = {}    // addToQueue(song.toMediaItem())
    var onShare: (String) -> Void = { _ in } // ACTION_SEND song.shareLink
    var onStartRadio: () -> Void = {}    // playQueue(YouTubeQueue.radio(metadata))
    var onToggleLibrary: () -> Void = {} // inLibrary(id, null) or insert + inLibrary(id, now); menu stays open
    var onDownload: () -> Void = {}      // insert metadata, sendAddDownload, syncOfflineAssets, Toast
    var onRemoveDownload: () -> Void = {} // sendRemoveDownload immediately, no confirm
    var onViewArtist: (String) -> Void = { _ in }
    var onViewAlbum: (String) -> Void = { _ in }
    var onDetails: () -> Void = {}       // bottomSheetPageState.show { ShowMediaInfo(song.id) }
    var onOpenWithDownloader: (String) -> Void = { _ in } // Android-only ACTION_VIEW setPackage
    var addToPlaylistContent: () -> AnyView = { AnyView(EmptyView()) }
    var hasAddToPlaylistContent: Bool = false

    @State private var showChoosePlaylistDialog = false
    @State private var showSelectArtistDialog = false
    @State private var showDownloaderNotConfigured = false

    private var splitArtists: [OTMenuCSplitArtist] {
        otMenuCSplitArtists(artists, separators: artistSeparators)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Title uses Modifier.basicMarquee() in Kotlin (scrolling text);
                // iOS header truncates — captioned difference.
                OTMenuThemeHeader(title: song.title, subtitle: subtitle,
                                  thumbnailURL: song.thumbnailURL)
                OTMenuCFavoriteButton(isFavorite: isLiked, action: onToggleLike)
                Divider() // HorizontalDivider()
                Spacer().frame(height: 12)

                // NewActionGrid: Play next / Add to playlist / Share
                OTMenuCActionGrid(actions: [
                    OTMenuThemeItem(id: "playNext", title: "Play next", // R.string.play_next
                                    systemImage: "text.line.first.and.arrowtriangle.forward", androidIcon: "playlist_play") {
                        onPlayNext(); onDismiss()
                    },
                    OTMenuThemeItem(id: "addToPlaylist", title: "Add to playlist", // R.string.add_to_playlist
                                    systemImage: "text.badge.plus", androidIcon: "playlist_add") {
                        showChoosePlaylistDialog = true
                    },
                    OTMenuThemeItem(id: "share", title: "Share", // R.string.share
                                    systemImage: "square.and.arrow.up", androidIcon: "share") {
                        onShare(shareLink); onDismiss()
                    },
                ])

                OTMenuCSection {
                    VStack(spacing: 0) {
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "startRadio", title: "Start radio", // R.string.start_radio
                            systemImage: "dot.radiowaves.left.and.right", androidIcon: "radio") {
                            onStartRadio(); onDismiss()
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "addToQueue", title: "Add to queue", // R.string.add_to_queue
                            systemImage: "list.bullet", androidIcon: "queue_music") {
                            onAddToQueue(); onDismiss()
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "toggleLibrary",
                            title: inLibrary ? "Remove from library" : "Add to library",
                            // R.string.remove_from_library / R.string.add_to_library
                            systemImage: inLibrary ? "checkmark.circle.fill" : "plus.circle",
                            androidIcon: inLibrary ? "library_add_check" : "library_add") {
                            onToggleLibrary() // no onDismiss in Kotlin
                        })
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: otMenuCDownloadItem(
                            id: "download", state: downloadState,
                            onDownload: onDownload,
                            onRemoveDownload: onRemoveDownload))
                        if !splitArtists.isEmpty { // if (splitArtists.isNotEmpty())
                            OTMenuCDivider(leadingInset: 16)
                            OTMenuThemeRow(item: OTMenuThemeItem(
                                id: "viewArtist", title: "View artist", // R.string.view_artist
                                systemImage: "person.crop.circle", androidIcon: "artist") {
                                if splitArtists.count == 1, let artistID = splitArtists[0].artistID {
                                    onViewArtist(artistID); onDismiss()
                                } else {
                                    showSelectArtistDialog = true
                                }
                            })
                        }
                        if let albumID { // song.album?.let { ... }
                            OTMenuCDivider(leadingInset: 16)
                            OTMenuThemeRow(item: OTMenuThemeItem(
                                id: "viewAlbum", title: "View album", // R.string.view_album
                                systemImage: "square.stack", androidIcon: "album") {
                                onViewAlbum(albumID); onDismiss()
                            })
                        }
                        OTMenuCDivider(leadingInset: 16)
                        OTMenuThemeRow(item: OTMenuThemeItem(
                            id: "details", title: "Details", // R.string.details
                            systemImage: "info.circle", androidIcon: "info") {
                            onDismiss(); onDetails()
                        })
                        if externalDownloaderEnabled {
                            OTMenuCDivider(leadingInset: 16)
                            OTMenuThemeRow(item: OTMenuThemeItem(
                                id: "openWithDownloader", title: "Open with Downloader",
                                // R.string.open_with_downloader
                                systemImage: "arrow.down.circle", androidIcon: "download") {
                                onDismiss()
                                if externalDownloaderPackage.isEmpty {
                                    showDownloaderNotConfigured = true // Toast (LONG) in Kotlin
                                } else {
                                    onOpenWithDownloader("https://music.youtube.com/watch?v=\(song.id)")
                                }
                            })
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        // AddToPlaylistDialog(onGetSong = { playlist ->
        //   insert(song metadata); IO YouTube.addToPlaylist(browseId, song.id);
        //   listOf(song.id) }, onAddComplete = Toast added_* strings)
        .sheet(isPresented: $showChoosePlaylistDialog) {
            if hasAddToPlaylistContent {
                addToPlaylistContent()
            } else {
                OTMenuCAddToPlaylistSheet()
            }
        }
        .sheet(isPresented: $showSelectArtistDialog) {
            // Bold 18.sp text rows, no thumbnails in this file.
            OTMenuCSelectArtistSheet(
                splitArtists: otMenuCDistinctSplitArtists(splitArtists),
                showsThumbnails: false,
                onSelectArtist: { artistID in
                    onViewArtist(artistID); onDismiss()
                })
        }
        .alert("Open with Downloader", isPresented: $showDownloaderNotConfigured) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("No external downloader configured. Set one in Settings → Player.")
        }
    }
}

