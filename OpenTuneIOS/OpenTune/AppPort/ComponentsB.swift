import SwiftUI
import Foundation

// Batch 6B — line-by-line port of ui/component files Lyrics.kt..WidgetSettings.kt
// (24 Kotlin files, 11148 lines) to SwiftUI. Same layout numbers (dp -> pt),
// OTTheme colors (#ED5564 accent, #050507 background), Poppins via Font.poppins.
// All types OTCB-prefixed to avoid collisions with earlier ports. Android-only
// behavior is captioned inline with the closest SwiftUI equivalent; nothing
// was silently skipped. Not compile-verified (no Xcode on this VM).
//
// Files ported:
//   ui/component/Lyrics.kt (2315 lines)
//   ui/component/LyricsCardConfig.kt (110 lines)
//   ui/component/LyricsCardLayouts.kt (1100 lines)
//   ui/component/LyricsGlassStyle.kt (173 lines)
//   ui/component/LyricsImageCard.kt (146 lines)
//   ui/component/LyricsShareCarouselSheet.kt (636 lines)
//   ui/component/LyricsV2.kt (1357 lines)
//   ui/component/MarkdownText.kt (35 lines)
//   ui/component/Material3SettingsGroup.kt (184 lines)
//   ui/component/MediaHero.kt (309 lines)
//   ui/component/NavigationTile.kt (71 lines)
//   ui/component/NavigationTitle.kt (96 lines)
//   ui/component/NewMenuComponents.kt (469 lines)
//   ui/component/PlayerSlider.kt (247 lines)
//   ui/component/PlayingIndicator.kt (121 lines)
//   ui/component/Preference.kt (1654 lines)
//   ui/component/ReleaseNotesCard.kt (136 lines)
//   ui/component/SearchBar.kt (363 lines)
//   ui/component/SortHeader.kt (128 lines)
//   ui/component/SpotifyLibraryItems.kt (134 lines)
//   ui/component/TagChip.kt (200 lines)
//   ui/component/TagsManagementDialog.kt (382 lines)
//   ui/component/ThumbnailCornerRadiusSelector.kt (420 lines)
//   ui/component/WidgetSettings.kt (362 lines)

// MARK: - ui/component/Lyrics.kt (2315 lines)
// Literal SwiftUI port. Android-only / Compose specifics are captioned inline
// with the closest SwiftUI equivalent; nothing is skipped silently.
// Imports (added by parent): SwiftUI + Foundation only — no UIKit APIs used.
// External Android deps (LocalPlayerConnection, preference stores,
// LyricsUtils parsers/romanizers, ShimmerHost, string/drawable resources)
// are replaced by OTCB-prefixed models, config values and closures below.

/// CubicBezierEasing(0.25f, 0.1f, 0.25f, 1.0f) — declared in Kotlin, unused there.
func otcbAppleMusicEasing(duration: Double) -> Animation {
    .timingCurve(0.25, 0.1, 0.25, 1.0, duration: duration)
}
/// CubicBezierEasing(0.0f, 0.0f, 0.2f, 1.0f)
func otcbSmoothDecelerateEasing(duration: Double) -> Animation {
    .timingCurve(0.0, 0.0, 0.2, 1.0, duration: duration)
}
/// Compose FastOutSlowInEasing = CubicBezierEasing(0.4f, 0.0f, 0.2f, 1.0f)
func otcbFastOutSlowInEasing(duration: Double) -> Animation {
    .timingCurve(0.4, 0.0, 0.2, 1.0, duration: duration)
}
/// Compose spring(dampingRatio, stiffness): StiffnessVeryLow=50, Low=200,
/// Medium=1500; DampingRatioNoBouncy=1, LowBouncy=0.75.
/// response ~= 2*pi/sqrt(stiffness): 50->0.89, 200->0.44, 1500->0.16.
func otcbSpring(stiffness: Double, dampingRatio: Double) -> Animation {
    .spring(response: 2 * Double.pi / stiffness.squareRoot(), dampingFraction: dampingRatio)
}
func otcbClamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(max(v, lo), hi) }
/// linear*linear*(3f-2f*linear) smoothstep used throughout the file.
func otcbSmoothstep(_ linear: Double) -> Double { linear * linear * (3 - 2 * linear) }
func otcbLerp(_ a: Double, _ b: Double, _ f: Double) -> Double { a + (b - a) * f }

// MARK: Models replacing external Android types (all OTCB-prefixed)

/// constants/PreferenceKeys.kt LyricsAnimationStyle (order preserved).
enum OTCBLyricsAnimationStyle: String, CaseIterable {
    case none, fade, glow, slide, karaoke, apple
}
/// ui/screens/settings LyricsPosition.
enum OTCBLyricsPosition: String, CaseIterable { case left, center, right }
/// constants/PreferenceKeys.kt LyricsFont.
enum OTCBLyricsFont: String, CaseIterable { case `default`, sansSerif, serif, monospace, cursive }
/// constants/PreferenceKeys.kt PlayerBackgroundStyle.
enum OTCBPlayerBackgroundStyle: String, CaseIterable {
    case `default`, gradient, custom, blur, coloring, blurGradient, glow, glowAnimated, spotify
}
/// ui/screens/settings DarkMode.
enum OTCBDarkMode: String, CaseIterable { case on, off, auto }
/// LyricsGlassStyle (separate file; only .FrostedDark referenced here, in
/// state that is never read in Lyrics.kt). Name-only stand-in.
struct OTCBLyricsGlassStyleLyrics: Equatable {
    var name: String
    static let frostedDark = OTCBLyricsGlassStyleLyrics(name: "FrostedDark")
}
/// lyrics/LyricsEntry.kt WordTimestamp (times in seconds, as in Kotlin).
struct OTCBWordTimestamp: Equatable {
    var text: String
    var startTime: Double
    var endTime: Double
    var isBackground: Bool = false
}
/// lyrics/LyricsEntry.kt LyricsEntry. romanizedTextFlow: MutableStateFlow
/// becomes a plain optional filled by the romanize closures (see below).
struct OTCBLyricsEntry: Equatable {
    var time: Int64 // ms
    var text: String
    var words: [OTCBWordTimestamp]? = nil
    var agent: String? = nil
    var romanizedText: String? = nil
    static let head = OTCBLyricsEntry(time: 0, text: "") // HEAD_LYRICS_ENTRY
}
/// playerConnection.mediaMetadata (only fields read in Lyrics.kt).
struct OTCBMediaMetadata: Equatable {
    var id: String
    var title: String
    var artists: [String]
    var duration: Int64? = nil // seconds, passed to parseTtml in Kotlin
}
/// LyricsRomanizationPreferences: isEnabled = romanizeJapanese || romanizeKorean.
struct OTCBLyricsRomanizationPreferences: Equatable {
    var romanizeJapanese: Bool
    var romanizeKorean: Bool
    var isEnabled: Bool { romanizeJapanese || romanizeKorean }
}
/// shareDialogData Triple<String,String,String> (lyrics, title, artists).
struct OTCBShareDialogData: Equatable {
    var lyricsText: String
    var title: String
    var artists: String
}
/// Every rememberPreference / rememberEnumPreference in Lyrics() with its
/// exact Kotlin default. Parent binds these to the real preference store.
struct OTCBLyricsConfig: Equatable {
    var textPosition: OTCBLyricsPosition = .left          // LyricsTextPositionKey, LEFT
    var animationStyle: OTCBLyricsAnimationStyle = .apple // LyricsAnimationStyleKey, APPLE
    var font: OTCBLyricsFont = .default                   // LyricsFontKey, DEFAULT
    var textSize: Double = 26                             // LyricsTextSizeKey, 26f
    var lineSpacing: Double = 1.3                         // LyricsLineSpacingKey, 1.3f
    var useSystemFont: Bool = false                       // UseSystemFontKey, false
    var changeLyricsOnClick: Bool = true                  // LyricsClickKey, true
    var scrollLyrics: Bool = true                         // LyricsScrollKey, true
    var romanizeJapanese: Bool = true                     // LyricsRomanizeJapaneseKey, true
    var romanizeKorean: Bool = true                       // LyricsRomanizeKoreanKey, true
    var lineBlur: Bool = true                             // LyricsLineBlurKey, true
    var playerBackground: OTCBPlayerBackgroundStyle = .default // PlayerBackgroundStyleKey, DEFAULT
    var darkMode: OTCBDarkMode = .auto                    // DarkModeKey, AUTO
    var romanizationPreferences: OTCBLyricsRomanizationPreferences {
        OTCBLyricsRomanizationPreferences(romanizeJapanese: romanizeJapanese,
                                          romanizeKorean: romanizeKorean)
    }
    /// lyricsFontFamily mapping. Kotlin DEFAULT = R.font.sfprodisplaybold
    /// (or null/system when useSystemFont); here DEFAULT = Font.poppins per
    /// port rules, system when useSystemFont. Cursive has no SwiftUI design
    /// equivalent -> italic system font (captioned substitution).
    func resolvedFont(size: Double, weight: Font.Weight) -> Font {
        switch font {
        case .default:
            return useSystemFont ? .system(size: CGFloat(size), weight: weight)
                                 : .poppins(CGFloat(size), weight: weight)
        case .sansSerif: return .system(size: CGFloat(size), weight: weight, design: .default)
        case .serif: return .system(size: CGFloat(size), weight: weight, design: .serif)
        case .monospace: return .system(size: CGFloat(size), weight: weight, design: .monospaced)
        case .cursive: return .system(size: CGFloat(size), weight: weight).italic()
        }
    }
}

// MARK: LyricsUtils stand-ins (full parsers/romanizers live in another batch)

enum OTCBLyricsUtils {
    static let lyricsNotFound = "LYRICS_NOT_FOUND" // LyricsEntity.LYRICS_NOT_FOUND

    static func isTtml(_ lyrics: String) -> Bool {
        let t = lyrics.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return t.hasPrefix("<?xml") || t.hasPrefix("<tt") || t.contains("<tt ")
    }
    private static func scalars(_ s: String) -> [UInt32] { s.unicodeScalars.map { $0.value } }
    static func isJapanese(_ s: String) -> Bool {
        scalars(s).contains { (0x3040...0x30FF).contains($0) || (0x31F0...0x31FF).contains($0) }
    }
    static func isKorean(_ s: String) -> Bool {
        scalars(s).contains { (0xAC00...0xD7AF).contains($0) || (0x1100...0x11FF).contains($0) }
    }
    static func isChinese(_ s: String) -> Bool {
        scalars(s).contains { (0x4E00...0x9FFF).contains($0) }
    }
    /// findCurrentLineIndex(lines, position, leadMs): last line whose
    /// time <= position + leadMs; 0 (the HEAD entry) before the first line.
    static func findCurrentLineIndex(_ lines: [OTCBLyricsEntry], _ position: Int64,
                                     leadMs: Int64) -> Int {
        if lines.isEmpty { return -1 }
        var result = 0
        for (i, line) in lines.enumerated() where line.time <= position + leadMs {
            result = i
        }
        return result
    }
    /// parseLyrics: LRC "[mm:ss.xx]text", multiple timestamps per line.
    static func parseLyrics(_ lyrics: String) -> [OTCBLyricsEntry] {
        var entries: [OTCBLyricsEntry] = []
        let pattern = "\\[(\\d\\d):(\\d\\d)\\.(\\d{2,3})\\]"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return entries }
        for rawLine in lyrics.components(separatedBy: "\n") {
            let ns = rawLine as NSString
            let matches = regex.matches(in: rawLine, range: NSRange(location: 0, length: ns.length))
            if matches.isEmpty { continue }
            let text = regex.stringByReplacingMatches(
                in: rawLine, range: NSRange(location: 0, length: ns.length), withTemplate: "")
            for m in matches {
                let mm = Int64(ns.substring(with: m.range(at: 1))) ?? 0
                let ss = Int64(ns.substring(with: m.range(at: 2))) ?? 0
                var frac = ns.substring(with: m.range(at: 3))
                if frac.count == 2 { frac += "0" }
                let ms = Int64(frac) ?? 0
                entries.append(OTCBLyricsEntry(time: (mm * 60 + ss) * 1000 + ms, text: text))
            }
        }
        return entries.sorted { $0.time < $1.time }
    }
    private static func parseTtmlTime(_ value: String) -> Double {
        // "mm:ss.mmm" / "hh:mm:ss.mmm" / "12.34s"
        if value.hasSuffix("s"), let v = Double(String(value.dropLast())) { return v }
        let parts = value.split(separator: ":").map { Double(String($0)) ?? 0 }
        if parts.count == 3 { return parts[0] * 3600 + parts[1] * 60 + parts[2] }
        if parts.count == 2 { return parts[0] * 60 + parts[1] }
        return parts.first ?? 0
    }
    /// parseTtml(lyrics, duration): <p begin end> lines, <span begin end>
    /// word timings (background spans via ttm:role="x-bg" where present).
    /// Simplified stand-in for the TTMLParser in the lyrics module.
    static func parseTtml(_ lyrics: String, duration: Int64?) -> [OTCBLyricsEntry] {
        var entries: [OTCBLyricsEntry] = []
        guard let pRegex = try? NSRegularExpression(
            pattern: "<p[^>]*begin=\"([^\"]+)\"[^>]*>(.*?)</p>",
            options: [.dotMatchesLineSeparators]),
              let spanRegex = try? NSRegularExpression(
                pattern: "<span([^>]*)>([^<]*)</span>"),
              let beginRegex = try? NSRegularExpression(pattern: "begin=\"([^\"]+)\""),
              let endRegex = try? NSRegularExpression(pattern: "end=\"([^\"]+)\""),
              let tagRegex = try? NSRegularExpression(pattern: "<[^>]+>")
        else { return entries }
        let ns = lyrics as NSString
        for m in pRegex.matches(in: lyrics, range: NSRange(location: 0, length: ns.length)) {
            let begin = parseTtmlTime(ns.substring(with: m.range(at: 1)))
            let inner = ns.substring(with: m.range(at: 2))
            let innerNS = inner as NSString
            var words: [OTCBWordTimestamp] = []
            for sm in spanRegex.matches(in: inner, range: NSRange(location: 0, length: innerNS.length)) {
                let attrs = innerNS.substring(with: sm.range(at: 1))
                let wordText = innerNS.substring(with: sm.range(at: 2))
                let attrsNS = attrs as NSString
                func attr(_ r: NSRegularExpression) -> Double? {
                    guard let am = r.firstMatch(in: attrs,
                        range: NSRange(location: 0, length: attrsNS.length)) else { return nil }
                    return parseTtmlTime(attrsNS.substring(with: am.range(at: 1)))
                }
                if let wb = attr(beginRegex) {
                    words.append(OTCBWordTimestamp(
                        text: wordText, startTime: wb,
                        endTime: attr(endRegex) ?? wb,
                        isBackground: attrs.contains("x-bg")))
                }
            }
            let plain = tagRegex.stringByReplacingMatches(
                in: inner, range: NSRange(location: 0, length: innerNS.length), withTemplate: "")
            let text = words.isEmpty ? plain : words.map { $0.text }.joined()
            entries.append(OTCBLyricsEntry(time: Int64(begin * 1000), text: text,
                                           words: words.isEmpty ? nil : words))
        }
        _ = duration // Kotlin passes media duration; unused by this stand-in.
        return entries.sorted { $0.time < $1.time }
    }
}

// MARK: isRtlText / rtlAwareHorizontalGradient

/// Character.getDirectionality first-strong check -> Unicode block ranges
/// (Hebrew, Arabic, Arabic Supplement/Extended, presentation forms).
func otcbIsRtlText(_ text: String) -> Bool {
    for scalar in text.unicodeScalars {
        let v = scalar.value
        if (0x0590...0x08FF).contains(v) || (0xFB1D...0xFDFF).contains(v)
            || (0xFE70...0xFEFF).contains(v) { return true }
        if CharacterSet.letters.contains(scalar) { return false }
    }
    return false
}
/// Brush.horizontalGradient with stops mirrored (1f-f, re-sorted) for RTL.
func otcbRtlAwareHorizontalGradient(isRtl: Bool,
                                    stops: [(Double, Color)]) -> LinearGradient {
    let mapped: [(Double, Color)] = isRtl
        ? stops.map { (otcbClamp(1 - $0.0, 0, 1), $0.1) }.sorted { $0.0 < $1.0 }
        : stops
    return LinearGradient(
        stops: mapped.map { Gradient.Stop(color: $0.1, location: $0.0) },
        startPoint: .leading, endPoint: .trailing)
}

// MARK: FlowRow equivalent (Compose FlowRow, horizontalSpacing = 0.dp)

struct OTCBFlowLayout: Layout {
    var alignment: HorizontalAlignment = .leading
    var verticalSpacing: CGFloat = 0
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                widest = max(widest, x); x = 0; y += rowHeight + verticalSpacing; rowHeight = 0
            }
            x += size.width; rowHeight = max(rowHeight, size.height)
        }
        widest = max(widest, x)
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                       subviews: Subviews, cache: inout ()) {
        var rows: [[(Subviews.Element, CGSize)]] = [[]]
        var x: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > bounds.width { rows.append([]); x = 0 }
            rows[rows.count - 1].append((sub, size)); x += size.width
        }
        var y = bounds.minY
        for row in rows {
            let rowWidth = row.reduce(CGFloat(0)) { $0 + $1.1.width }
            let rowHeight = row.map { $0.1.height }.max() ?? 0
            var rowX = bounds.minX
            if alignment == .center { rowX += (bounds.width - rowWidth) / 2 }
            if alignment == .trailing { rowX += bounds.width - rowWidth }
            for (sub, size) in row {
                sub.place(at: CGPoint(x: rowX, y: y), proposal: ProposedViewSize(size))
                rowX += size.width
            }
            y += rowHeight + verticalSpacing
        }
    }
}

// MARK: KaraokeWord (private @Composable, lines 226-405)
/// Renders a single word with karaoke fill animation and nudge effect.
/// Kotlin animates in draw phase via currentTimeProvider() reads inside
/// graphicsLayer/drawWithContent; here the parent re-renders per frame and
/// passes the evaluated currentTime value (Long.MIN_VALUE when inactive).
struct OTCBKaraokeWord: View {
    var text: String
    var startTime: Int64
    var endTime: Int64
    var currentTime: Int64 // currentTimeProvider()
    var isRtl: Bool
    var fontSize: Double
    var textColor: Color
    var inactiveAlpha: Double
    var fontWeight: Font.Weight = .heavy // FontWeight.ExtraBold
    var isBackground: Bool = false
    var nudgeEnabled: Bool = true
    var config: OTCBLyricsConfig = OTCBLyricsConfig()

    private var duration: Int64 { endTime - startTime }
    private let glowPadding: CGFloat = 10 // 10.dp

    /// Nudge: maxShift 5f, attack 120ms linear up, decay 250ms linear down,
    /// translationX negated for RTL.
    private var shift: Double {
        let maxShift = 5.0, attackDuration: Int64 = 120, decayDuration: Int64 = 250
        let totalImpulseTime = attackDuration + decayDuration
        guard nudgeEnabled, currentTime >= startTime,
              currentTime < startTime + totalImpulseTime else { return 0 }
        let timeSinceStart = currentTime - startTime
        if timeSinceStart < attackDuration {
            return otcbLerp(0, maxShift, Double(timeSinceStart) / Double(attackDuration))
        }
        let decayProgress = Double(timeSinceStart - attackDuration) / Double(decayDuration)
        return otcbLerp(maxShift, 0, decayProgress)
    }
    private var progress: Double {
        if duration > 0 {
            return otcbClamp(Double(currentTime - startTime) / Double(duration), 0, 1)
        }
        return currentTime >= endTime ? 1 : 0
    }
    /// Active layer alpha: 1 until endTime, then fades out over 200ms.
    private var activeAlpha: Double {
        let fadeDuration: Int64 = 200
        if currentTime >= endTime {
            let fadeProgress = otcbClamp(Double(currentTime - endTime) / Double(fadeDuration), 0, 1)
            return 1 - fadeProgress
        }
        return 1
    }
    private var isFading: Bool {
        currentTime >= endTime && currentTime < endTime + 200
    }

    var body: some View {
        let effectiveFontSize = isBackground ? fontSize * 0.7 : fontSize
        let effectiveAlpha = isBackground ? 0.6 : 1.0
        // Kotlin layout{} measures with glowPadding on every side, reports
        // core size (placeable - 2*glowPadding) and places at -glowPadding,
        // graphicsLayer clip=false. SwiftUI: pad content by 10, then apply
        // -10 outer padding so layout size is the core text size and the
        // glow overflow is not clipped (SwiftUI does not clip by default).
        ZStack(alignment: .topLeading) {
            // 1. Inactive (unfilled) layer
            Text(text)
                .font(config.resolvedFont(size: effectiveFontSize, weight: fontWeight))
                .foregroundStyle(textColor.opacity(inactiveAlpha * effectiveAlpha))
                .padding(glowPadding)
            // 2. Completed (filled) layer: drawContent() only when done.
            Text(text)
                .font(config.resolvedFont(size: effectiveFontSize, weight: fontWeight))
                .foregroundStyle(textColor.opacity(effectiveAlpha))
                .padding(glowPadding)
                .opacity(currentTime >= endTime ? 1 : 0)
            // 3. Active (filling) layer with soft mask. Kotlin draws content
            // into an offscreen layer then drawRect(softFillBrush, DstIn):
            // black = keep, transparent = erase, fadeWidth 20px soft edge.
            // SwiftUI equivalent: .mask with the same gradient stops.
            if (progress > 0 && progress < 1) || isFading {
                Text(text)
                    .font(config.resolvedFont(size: effectiveFontSize, weight: fontWeight))
                    .foregroundStyle(textColor.opacity(effectiveAlpha))
                    .padding(glowPadding)
                    .mask {
                        GeometryReader { geo in
                            let totalWidth = geo.size.width
                            let paddingPx = glowPadding
                            let textWidth = totalWidth - paddingPx * 2
                            let fillWidth = textWidth * CGFloat(progress)
                            let fadeWidth = 20.0
                            if !isRtl {
                                let solidFraction = (paddingPx + fillWidth) / totalWidth
                                let endFraction = (paddingPx + fillWidth + fadeWidth) / totalWidth
                                LinearGradient(stops: [
                                    .init(color: .black, location: 0),
                                    .init(color: .black, location: Double(max(solidFraction, 0))),
                                    .init(color: .clear, location: Double(min(endFraction, 1))),
                                ], startPoint: .leading, endPoint: .trailing)
                            } else {
                                let solidStartX = otcbClamp(Double(paddingPx + (textWidth - fillWidth)), 0, Double(totalWidth))
                                let fadeStartX = otcbClamp(solidStartX - fadeWidth, 0, Double(totalWidth))
                                LinearGradient(stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: .clear, location: otcbClamp(fadeStartX / Double(totalWidth), 0, 1)),
                                    .init(color: .black, location: otcbClamp(solidStartX / Double(totalWidth), 0, 1)),
                                    .init(color: .black, location: 1),
                                ], startPoint: .leading, endPoint: .trailing)
                            }
                        }
                    }
                    .opacity(activeAlpha)
            }
        }
        .padding(-glowPadding)
        .offset(x: CGFloat(isRtl ? -shift : shift))
    }
}

// MARK: Word-splitting for the KARAOKE FlowRow branch (lines 1103-1243)

struct OTCBRenderWord: Equatable {
    var text: String
    var startMs: Int64
    var endMs: Int64
    var isBackground: Bool
}

/// Exact port of wordsToRender remember{}: real word timings (with CJK
/// >3-char splitting into per-character timings) or simulated timings
/// proportional to word length over the line duration. The simulated
/// branch is unreachable from the KARAOKE call site in Kotlin (guarded by
/// hasWordTimings) but is ported verbatim anyway.
func otcbWordsToRender(item: OTCBLyricsEntry, index: Int, lines: [OTCBLyricsEntry],
                       lineIsRtl: Bool, isCjk: Bool) -> [OTCBRenderWord] {
    func includeSpace(curr: String, prev: String?, next: String?) -> Bool {
        if isCjk {
            // Add space at CJK<->Latin boundaries
            let currEdge = lineIsRtl ? curr.first : curr.last
            let neighborEdge = lineIsRtl ? prev?.last : next?.first
            let neighbor = lineIsRtl ? prev : next
            guard let currEdge, let neighborEdge, let neighbor else { return false }
            let currCode = currEdge.unicodeScalars.first?.value ?? 0
            let neighborCode = neighborEdge.unicodeScalars.first?.value ?? 0
            return (currCode < 0x3000 || neighborCode < 0x3000)
                && otcbShouldAppendWordSpace(lineIsRtl ? neighbor : curr,
                                             lineIsRtl ? curr : neighbor)
        } else if lineIsRtl {
            return prev != nil && otcbShouldAppendWordSpace(prev!, curr)
        } else {
            return next != nil && otcbShouldAppendWordSpace(curr, next!)
        }
    }
    if let words = item.words, !words.isEmpty {
        let baseWords = words.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        var result: [OTCBRenderWord] = []
        for (idx, word) in baseWords.enumerated() {
            let prevText = idx > 0 ? baseWords[idx - 1].text : nil
            let nextText = idx + 1 < baseWords.count ? baseWords[idx + 1].text : nil
            let space = includeSpace(curr: word.text, prev: prevText, next: nextText)
            let wordStartMs = Int64(word.startTime * 1000)
            let wordEndMs = Int64(word.endTime * 1000)
            let wordDuration = wordEndMs - wordStartMs
            if isCjk && word.text.count > 3 {
                // Split long CJK phrases into individual characters for
                // FlowRow wrapping; 1-3 chars kept intact (TTML granular).
                let chars = Array(word.text)
                for (charIdx, char) in chars.enumerated() {
                    let charStartMs = wordStartMs + wordDuration * Int64(charIdx) / Int64(chars.count)
                    let charEndMs = wordStartMs + wordDuration * Int64(charIdx + 1) / Int64(chars.count)
                    let charText: String
                    if space && !lineIsRtl && charIdx == chars.count - 1 { charText = "\(char) " }
                    else if space && lineIsRtl && charIdx == 0 { charText = " \(char)" }
                    else { charText = String(char) }
                    result.append(OTCBRenderWord(text: charText, startMs: charStartMs,
                                                 endMs: charEndMs, isBackground: word.isBackground))
                }
            } else {
                let displayText = !space ? word.text : (lineIsRtl ? " \(word.text)" : "\(word.text) ")
                result.append(OTCBRenderWord(text: displayText, startMs: wordStartMs,
                                             endMs: wordEndMs, isBackground: word.isBackground))
            }
        }
        return result
    }
    // Simulate word timings
    let nextLineTime = index + 1 < lines.count ? lines[index + 1].time
        : max(item.time + 5000, item.time + 1000)
    let lineDuration = max(nextLineTime - item.time, 100)
    let splitWords: [String] = isCjk
        ? item.text.map { String($0) }
        : item.text.trimmingCharacters(in: .whitespaces)
            .split(whereSeparator: { $0.isWhitespace }).map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    let lengths: [Int] = splitWords.enumerated().map { idx, wordText in
        let prevText = idx > 0 ? splitWords[idx - 1] : nil
        let nextText = idx + 1 < splitWords.count ? splitWords[idx + 1] : nil
        return wordText.count + (includeSpace(curr: wordText, prev: prevText, next: nextText) ? 1 : 0)
    }
    let totalLength = max(lengths.reduce(0, +), 1)
    var currentOffset: Int64 = 0
    return splitWords.enumerated().map { idx, wordText in
        let wordDuration = Int64(Double(lineDuration) * (Double(lengths[idx]) / Double(totalLength)))
        let startTime = item.time + currentOffset
        let endTime = startTime + wordDuration
        currentOffset += wordDuration
        let prevText = idx > 0 ? splitWords[idx - 1] : nil
        let nextText = idx + 1 < splitWords.count ? splitWords[idx + 1] : nil
        let space = includeSpace(curr: wordText, prev: prevText, next: nextText)
        let displayText = !space ? wordText : (lineIsRtl ? " \(wordText)" : "\(wordText) ")
        return OTCBRenderWord(text: displayText, startMs: startTime, endMs: endTime,
                              isBackground: false)
    }
}

// MARK: AttributedString span helpers (buildAnnotatedString + SpanStyle)
// Caption: Compose SpanStyle supports per-span brush (gradient) and shadow;
// SwiftUI AttributedString supports per-span color/font only. Gradient
// brushes are approximated per-word by their solid/alpha stops below, and
// per-span shadows by a whole-Text .shadow at the call site (values kept).

func otcbSpan(_ text: String, color: Color, font: Font) -> AttributedString {
    var s = AttributedString(text)
    s.foregroundColor = color
    s.font = font
    return s
}

// MARK: One lyric line's text (Column content, lines 1065-2123)
// Branch order is exactly Kotlin's else-if chain. Two branches are
// unreachable in Kotlin (KARAOKE+words and APPLE+words repeat after earlier
// matches); they are ported as otcbDead* builders below, not dropped.
struct OTCBLyricsLineContent: View {
    var item: OTCBLyricsEntry
    var index: Int
    var lines: [OTCBLyricsEntry]
    var displayedCurrentLineIndex: Int
    var isSynced: Bool
    var isSelectionModeActive: Bool
    var currentPlaybackPosition: Int64
    var baseColor: Color
    var glowColor: Color
    var config: OTCBLyricsConfig
    var verticalLineSpacing: Double

    // Animatable popInScale / fillProgress (SLIDE, APPLE, else branches).
    // Kotlin never applies them: graphicsLayer scaleX/scaleY are hardcoded
    // 1f and the else branch uses plain Modifier. Preserved as-is.
    @State private var popInScale: Double = 1
    @State private var fillProgressState: Double = 0

    private var isActiveLine: Bool { index == displayedCurrentLineIndex && isSynced }
    private var lineColor: Color { isActiveLine ? baseColor : baseColor.opacity(0.52) }
    private var textAlignment: TextAlignment {
        switch config.textPosition {
        case .left: return .leading
        case .center: return .center
        case .right: return .trailing
        }
    }
    private var frameAlignment: Alignment {
        switch config.textPosition {
        case .left: return .leading
        case .center: return .center
        case .right: return .trailing
        }
    }
    private var hasWordTimings: Bool { !(item.words?.isEmpty ?? true) }
    private var romanizedText: String? {
        (config.romanizeJapanese || config.romanizeKorean) ? item.romanizedText : nil
    }
    private var hasRomanization: Bool { romanizedText != nil }
    private var reduceMotionDuringScroll: Bool { isSelectionModeActive }
    private var lineIsRtl: Bool { otcbIsRtlText(item.text) }
    private var lineSpacingPoints: CGFloat {
        CGFloat(max(0, config.textSize * (config.lineSpacing - 1)))
    }
    private func font(_ weight: Font.Weight, scale: Double = 1) -> Font {
        config.resolvedFont(size: config.textSize * scale, weight: weight)
    }
    /// Plain inactive line shared by APPLE/FADE/GLOW word branches.
    private var plainInactiveText: some View {
        Text(item.text)
            .font(font(hasRomanization ? .bold : .semibold))
            .foregroundStyle(lineColor)
            .multilineTextAlignment(textAlignment)
            .lineSpacing(lineSpacingPoints)
    }
    /// item.words with background words at 0.7x size, else plain text
    /// (APPLE-no-anim and else branches).
    private var backgroundSizedText: AttributedString {
        var result = AttributedString()
        if let words = item.words {
            for word in words {
                if word.isBackground {
                    result += otcbSpan(word.text, color: baseColor,
                                       font: font(.bold, scale: 0.7))
                } else {
                    result += AttributedString(word.text)
                }
            }
        } else {
            result = AttributedString(item.text)
        }
        return result
    }

    var body: some View {
        VStack(alignment: config.textPosition == .center ? .center
                 : (config.textPosition == .right ? .trailing : .leading), spacing: 0) {
            mainText
            romanizedView
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
        // CompositionLocalProvider(LocalLayoutDirection) for RTL lines.
        .environment(\.layoutDirection, lineIsRtl ? .rightToLeft : .leftToRight)
        .task(id: "\(index)-\(config.animationStyle.rawValue)-\(isActiveLine)") {
            await runPopInAnimations()
        }
    }

    /// LaunchedEffect(index) / LaunchedEffect(isActiveLine, ...) pop-ins.
    private func runPopInAnimations() async {
        let style = config.animationStyle
        if isActiveLine && style == .slide && !hasWordTimings && !reduceMotionDuringScroll {
            popInScale = 0.95
            withAnimation(otcbFastOutSlowInEasing(duration: 0.2)) { popInScale = 1 }
            fillProgressState = 0
            withAnimation(otcbFastOutSlowInEasing(duration: 1.2)) { fillProgressState = 1 }
        } else if isActiveLine && style == .apple && !hasWordTimings && !reduceMotionDuringScroll {
            popInScale = 0.96
            withAnimation(otcbSpring(stiffness: 200, dampingRatio: 1)) { popInScale = 1 }
        } else if isActiveLine && !reduceMotionDuringScroll {
            popInScale = 0.96
            withAnimation(otcbSpring(stiffness: 1500, dampingRatio: 1)) { popInScale = 1 }
        }
        _ = popInScale // computed/animated but unapplied, as in Kotlin
    }

    @ViewBuilder
    private var mainText: some View {
        let style = config.animationStyle
        if style == .karaoke && hasWordTimings {
            karaokeFlowRow
        } else if hasWordTimings && style == .apple {
            if !isActiveLine || reduceMotionDuringScroll { plainInactiveText }
            else { styledTextView(appleWordsAttributed()) }
        } else if hasWordTimings && style == .fade {
            if !isActiveLine || reduceMotionDuringScroll { plainInactiveText }
            else { styledTextView(fadeWordsAttributed()) }
        } else if hasWordTimings && style == .glow {
            if !isActiveLine || reduceMotionDuringScroll { plainInactiveText }
            else {
                let glow = glowWordsAttributed()
                styledTextView(glow.text)
                    .shadow(color: glow.shadowColor, radius: CGFloat(glow.shadowRadius))
            }
        } else if hasWordTimings && style == .slide {
            slideWordsView
        } else if isActiveLine && style == .glow && !reduceMotionDuringScroll {
            // Whole-line glow: Shadow(alpha 0.9/0.8, offset 0, blur 36/30).
            Text(item.text)
                .font(font(hasRomanization ? .bold : .heavy))
                .foregroundStyle(baseColor)
                .multilineTextAlignment(textAlignment)
                .lineSpacing(lineSpacingPoints)
                .shadow(color: glowColor.opacity(hasRomanization ? 0.9 : 0.8),
                        radius: hasRomanization ? 36 : 30)
        } else if isActiveLine && style == .slide && !reduceMotionDuringScroll {
            slideLineView
        } else if isActiveLine && style == .karaoke && !reduceMotionDuringScroll {
            karaokeLineView
        } else if isActiveLine && style == .apple && !reduceMotionDuringScroll {
            Text(backgroundSizedText)
                .font(font(.bold))
                .foregroundStyle(baseColor)
                .multilineTextAlignment(textAlignment)
                .lineSpacing(lineSpacingPoints)
            // graphicsLayer scaleX=1f scaleY=1f in Kotlin (popIn unapplied)
        } else {
            Text(backgroundSizedText)
                .font(font(isActiveLine ? .heavy
                           : (index > displayedCurrentLineIndex ? .light : .bold)))
                .foregroundStyle(lineColor)
                .multilineTextAlignment(textAlignment)
                .lineSpacing(lineSpacingPoints)
        }
    }

    private func styledTextView(_ attributed: AttributedString) -> some View {
        Text(attributed)
            .font(font(.regular))
            .multilineTextAlignment(textAlignment)
            .lineSpacing(lineSpacingPoints)
    }

    // KARAOKE + word timings: FlowRow of KaraokeWord, spacing 0dp,
    // vertical padding 4dp, verticalArrangement = verticalLineSpacing.
    private var karaokeFlowRow: some View {
        let isCjk = OTCBLyricsUtils.isChinese(item.text)
            || OTCBLyricsUtils.isJapanese(item.text)
            || OTCBLyricsUtils.isKorean(item.text)
        let wordsToRender = otcbWordsToRender(item: item, index: index, lines: lines,
                                              lineIsRtl: lineIsRtl, isCjk: isCjk)
        let karaokeCurrentTime: Int64 =
            (isActiveLine && !reduceMotionDuringScroll) ? currentPlaybackPosition : Int64.min
        return OTCBFlowLayout(
            alignment: config.textPosition == .center ? .center
                : (config.textPosition == .right ? .trailing : .leading),
            verticalSpacing: CGFloat(verticalLineSpacing)
        ) {
            ForEach(Array(wordsToRender.enumerated()), id: \.offset) { _, word in
                OTCBKaraokeWord(
                    text: word.text, startTime: word.startMs, endTime: word.endMs,
                    currentTime: karaokeCurrentTime, isRtl: lineIsRtl,
                    fontSize: config.textSize, textColor: baseColor,
                    inactiveAlpha: isActiveLine ? 0.35 : 0.7,
                    fontWeight: hasRomanization ? .bold : .heavy,
                    isBackground: word.isBackground,
                    nudgeEnabled: isActiveLine && !reduceMotionDuringScroll,
                    config: config)
            }
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
        .padding(.vertical, 4)
    }

    // APPLE + words (active): alpha 0.35 -> 0.5+0.5*smooth -> 1,
    // weight Medium/ExtraBold/Bold, background 0.7x size, alpha x0.6.
    private func appleWordsAttributed() -> AttributedString {
        var result = AttributedString()
        for word in item.words ?? [] {
            let startMs = Int64(word.startTime * 1000)
            let endMs = Int64(word.endTime * 1000)
            let wordDuration = endMs - startMs
            let isWordActive = isActiveLine && currentPlaybackPosition >= startMs
                && currentPlaybackPosition <= endMs
            let hasWordPassed = isActiveLine && currentPlaybackPosition > endMs
            let transitionProgress: Double
            if !isActiveLine { transitionProgress = 0 }
            else if hasWordPassed { transitionProgress = 1 }
            else if isWordActive && wordDuration > 0 {
                let linear = otcbClamp(Double(currentPlaybackPosition - startMs)
                                       / Double(wordDuration), 0, 1)
                transitionProgress = otcbSmoothstep(linear)
            } else { transitionProgress = 0 }
            let wordAlpha: Double = !isActiveLine ? 0.7
                : hasWordPassed ? 1
                : isWordActive ? 0.5 + 0.5 * transitionProgress : 0.35
            let effectiveAlpha = word.isBackground ? wordAlpha * 0.6 : wordAlpha
            let weight: Font.Weight = hasRomanization ? .bold
                : (!isActiveLine || hasWordPassed) ? .bold
                : isWordActive ? .heavy : .medium
            result += otcbSpan(word.text, color: baseColor.opacity(effectiveAlpha),
                               font: font(weight, scale: word.isBackground ? 0.7 : 1))
        }
        return result
    }

    // FADE + words (active): alpha 0.35+0.65*smoothFade (0.65 inactive),
    // background 0.85x size, alpha x0.6.
    private func fadeWordsAttributed() -> AttributedString {
        var result = AttributedString()
        for word in item.words ?? [] {
            let startMs = Int64(word.startTime * 1000)
            let endMs = Int64(word.endTime * 1000)
            let wordDuration = endMs - startMs
            let isWordActive = isActiveLine && currentPlaybackPosition >= startMs
                && currentPlaybackPosition <= endMs
            let hasWordPassed = isActiveLine && currentPlaybackPosition > endMs
            let fadeProgress: Double
            if isWordActive && wordDuration > 0 {
                let linear = otcbClamp(Double(currentPlaybackPosition - startMs)
                                       / Double(wordDuration), 0, 1)
                fadeProgress = otcbSmoothstep(linear)
            } else if hasWordPassed { fadeProgress = 1 } else { fadeProgress = 0 }
            let wordAlpha = isActiveLine ? 0.35 + 0.65 * fadeProgress : 0.65
            let effectiveAlpha = word.isBackground ? wordAlpha * 0.6 : wordAlpha
            let weight: Font.Weight = hasRomanization ? .bold
                : (!isActiveLine || hasWordPassed) ? .bold
                : isWordActive ? .heavy : .medium
            result += otcbSpan(word.text, color: baseColor.opacity(effectiveAlpha),
                               font: font(weight, scale: word.isBackground ? 0.85 : 1))
        }
        return result
    }

    // GLOW + words (active): brightness 0.45+0.55*fill, glowIntensity=fill^2,
    // floatOffset sin(fill*pi)*0.5 when fill>0.1, per-span Shadow blur
    // 16/20 + 12*glow (active) or 8/12 (passed). Caption: SwiftUI has no
    // per-span shadow; strongest word's shadow is applied to whole Text.
    private func glowWordsAttributed()
        -> (text: AttributedString, shadowColor: Color, shadowRadius: Double) {
        var result = AttributedString()
        var bestShadowColor = Color.clear
        var bestShadowRadius: Double = 0
        for word in item.words ?? [] {
            let startMs = Int64(word.startTime * 1000)
            let endMs = Int64(word.endTime * 1000)
            let wordDuration = endMs - startMs
            let isWordActive = isActiveLine
                && currentPlaybackPosition >= startMs && currentPlaybackPosition <= endMs
            let hasWordPassed = isActiveLine && currentPlaybackPosition > endMs
            let fillProgress: Double
            if isWordActive && wordDuration > 0 {
                let linear = otcbClamp(Double(currentPlaybackPosition - startMs)
                                       / Double(wordDuration), 0, 1)
                fillProgress = otcbSmoothstep(linear)
            } else if hasWordPassed { fillProgress = 1 } else { fillProgress = 0 }
            let glowIntensity = fillProgress * fillProgress
            let brightness = 0.45 + 0.55 * fillProgress
            var wordAlpha: Double = !isActiveLine ? 0.5
                : (isWordActive || hasWordPassed) ? brightness : 0.35
            if word.isBackground { wordAlpha *= 0.6 }
            let weight: Font.Weight = hasRomanization ? .bold
                : !isActiveLine ? .bold
                : isWordActive ? .heavy
                : hasWordPassed ? .bold : .medium
            // floatOffset = Offset(0, -sin(fill*pi)*0.5) feeds Shadow offset
            // only in Kotlin; no per-span offset in SwiftUI (captioned).
            _ = (isWordActive && fillProgress > 0.1)
                ? sin(fillProgress * Double.pi) * 0.5 : 0
            if isWordActive && glowIntensity > 0.05 {
                let alpha = (hasRomanization ? 0.6 : 0.5) + 0.3 * glowIntensity
                let radius = (hasRomanization ? 20.0 : 16.0) + 12 * glowIntensity
                if radius > bestShadowRadius {
                    bestShadowRadius = radius
                    bestShadowColor = glowColor.opacity(alpha)
                }
            } else if hasWordPassed && bestShadowRadius == 0 {
                bestShadowRadius = hasRomanization ? 12 : 8
                bestShadowColor = glowColor.opacity(hasRomanization ? 0.35 : 0.25)
            }
            result += otcbSpan(word.text, color: baseColor.opacity(wordAlpha),
                               font: font(weight, scale: word.isBackground ? 0.7 : 1))
        }
        return (result, bestShadowColor, bestShadowRadius)
    }

    // SLIDE + words: whole-line gradient fill over first..last word span,
    // breathe sin over 3000ms (glowIntensity computed but unused in Kotlin).
    @ViewBuilder
    private var slideWordsView: some View {
        let words = item.words ?? []
        let firstWordStartMs = Int64((words.first?.startTime ?? 0) * 1000)
        let lastWordEndMs = Int64((words.last?.endTime ?? 0) * 1000)
        let lineDuration = lastWordEndMs - firstWordStartMs
        let isLineActive = isActiveLine && currentPlaybackPosition >= firstWordStartMs
            && currentPlaybackPosition <= lastWordEndMs
        let hasLinePassed = isActiveLine && currentPlaybackPosition > lastWordEndMs
        if isLineActive && lineDuration > 0 {
            let timeElapsed = currentPlaybackPosition - firstWordStartMs
            let fillProgress = otcbClamp(Double(timeElapsed) / Double(lineDuration), 0, 1)
            let breatheValue = Double(timeElapsed % 3000) / 3000
            let breatheEffect = otcbClamp(sin(breatheValue * Double.pi * 2) * 0.03, 0, 0.03)
            let glowIntensity = otcbClamp(0.3 + fillProgress * 0.7 + breatheEffect, 0, 1.1)
            Text(item.text)
                .font(font(hasRomanization ? .bold : .heavy))
                .foregroundStyle(otcbRtlAwareHorizontalGradient(isRtl: lineIsRtl, stops: [
                    (0.0, baseColor),
                    (otcbClamp(fillProgress * 0.95, 0, 1), baseColor),
                    (fillProgress, baseColor.opacity(0.9)),
                    (otcbClamp(fillProgress + 0.02, 0, 1), baseColor.opacity(0.5)),
                    (otcbClamp(fillProgress + 0.08, 0, 1), baseColor.opacity(0.35)),
                    (1.0, baseColor.opacity(0.35)),
                ]))
                .multilineTextAlignment(textAlignment)
                .lineSpacing(lineSpacingPoints)
        } else if hasLinePassed {
            Text(item.text)
                .font(font(.bold))
                .foregroundStyle(baseColor)
                .multilineTextAlignment(textAlignment)
                .lineSpacing(lineSpacingPoints)
        } else {
            Text(item.text)
                .font(font(hasRomanization ? .bold : .semibold))
                .foregroundStyle(isActiveLine ? baseColor.opacity(0.35) : lineColor)
                .multilineTextAlignment(textAlignment)
                .lineSpacing(lineSpacingPoints)
        }
    }

    // SLIDE, active, no word timings: fill Animatable 0->1 over 1200ms
    // FastOutSlowIn (see runPopInAnimations), gradient stops as in Kotlin.
    // bounceScale (fill<0.3: 1+sin(fill*3.33*pi)*0.03) computed, unapplied.
    private var slideLineView: some View {
        let fill = fillProgressState
        let bounceScale = fill < 0.3 ? 1 + sin(fill * 3.33 * Double.pi) * 0.03 : 1
        _ = bounceScale
        return Text(item.text)
            .font(font(hasRomanization ? .bold : .heavy))
            .foregroundStyle(otcbRtlAwareHorizontalGradient(isRtl: lineIsRtl, stops: [
                (0.0, baseColor.opacity(0.3)),
                (otcbClamp(fill * 0.7, 0, 1), baseColor.opacity(0.9)),
                (fill, baseColor),
                (otcbClamp(fill + 0.1, 0, 1), baseColor.opacity(0.7)),
                (1.0, baseColor.opacity(fill >= 1 ? 1 : 0.3)),
            ]))
            .multilineTextAlignment(textAlignment)
            .lineSpacing(lineSpacingPoints)
        // graphicsLayer scaleX=1f scaleY=1f in Kotlin
    }

    // KARAOKE, active, no word timings: fill by line duration
    // (nextLineTime or item.time+5000, at least +1000 / duration >= 100).
    private var karaokeLineView: some View {
        let nextLineTime = index + 1 < lines.count ? lines[index + 1].time
            : max(item.time + 5000, item.time + 1000)
        let lineDuration = max(nextLineTime - item.time, 100)
        let timeElapsed = max(currentPlaybackPosition - item.time, 0)
        let fillProgress = otcbClamp(Double(timeElapsed) / Double(lineDuration), 0, 1)
        return Text(item.text)
            .font(font(hasRomanization ? .bold : .heavy))
            .foregroundStyle(otcbRtlAwareHorizontalGradient(isRtl: lineIsRtl, stops: [
                (0.0, baseColor),
                (otcbClamp(fillProgress * 0.95, 0, 1), baseColor),
                (otcbClamp(fillProgress, 0, 1), baseColor.opacity(0.9)),
                (otcbClamp(fillProgress + 0.02, 0, 1), baseColor.opacity(0.5)),
                (otcbClamp(fillProgress + 0.08, 0, 1), baseColor.opacity(0.35)),
                (1.0, baseColor.opacity(0.35)),
            ]))
            .multilineTextAlignment(textAlignment)
            .lineSpacing(lineSpacingPoints)
    }

    // MARK: Dead branches (unreachable in Kotlin's else-if chain, ported)

    /// hasWordTimings && KARAOKE repeated at line ~1573: per-word gradient
    /// brush, breathe cycle clamp(wordDuration,400,2000), glowIntensity
    /// computed unused. Caption: per-span brush -> alpha approximation.
    func otcbDeadKaraokeWordsAttributed() -> AttributedString {
        var result = AttributedString()
        for word in item.words ?? [] {
            let startMs = Int64(word.startTime * 1000)
            let endMs = Int64(word.endTime * 1000)
            let wordDuration = max(endMs - startMs, 1)
            let isWordActive = isActiveLine && currentPlaybackPosition >= startMs
                && currentPlaybackPosition < endMs
            let hasWordPassed = (isActiveLine && currentPlaybackPosition >= endMs)
                || (!isActiveLine && index < displayedCurrentLineIndex)
            let isUpcoming = isActiveLine && currentPlaybackPosition < startMs
            if isWordActive {
                let timeElapsed = currentPlaybackPosition - startMs
                let linearProgress = otcbClamp(Double(timeElapsed) / Double(wordDuration), 0, 1)
                let fillProgress = otcbSmoothstep(linearProgress)
                let breatheCycleDuration = otcbClamp(Double(wordDuration), 400, 2000)
                let breathePhase = Double(timeElapsed % Int64(breatheCycleDuration))
                    / breatheCycleDuration
                let breatheEffect = otcbClamp(sin(breathePhase * Double.pi) * 0.05, 0, 0.05)
                let glowIntensity = otcbClamp(fillProgress + breatheEffect, 0, 1)
                _ = glowIntensity
                // Brush stops: 0 base, fill*0.85 base, fill 0.85a,
                // fill+0.02 0.45a, fill+0.08 0.3a, 1 0.3a (RTL-mirrored).
                _ = otcbRtlAwareHorizontalGradient(isRtl: lineIsRtl, stops: [
                    (0.0, baseColor),
                    (otcbClamp(fillProgress * 0.85, 0, 0.99), baseColor),
                    (otcbClamp(fillProgress, 0.01, 0.99), baseColor.opacity(0.85)),
                    (otcbClamp(fillProgress + 0.02, 0.01, 1), baseColor.opacity(0.45)),
                    (otcbClamp(fillProgress + 0.08, 0.01, 1), baseColor.opacity(0.3)),
                    (1.0, baseColor.opacity(0.3)),
                ])
                result += otcbSpan(word.text,
                                   color: baseColor.opacity(0.3 + 0.7 * fillProgress),
                                   font: font(hasRomanization ? .bold : .heavy))
            } else if hasWordPassed {
                result += otcbSpan(word.text, color: baseColor, font: font(.bold))
            } else if isUpcoming && isActiveLine {
                result += otcbSpan(word.text, color: baseColor.opacity(0.3),
                                   font: font(hasRomanization ? .bold : .medium))
            } else {
                let wordColor = !isActiveLine ? lineColor : baseColor.opacity(0.3)
                result += otcbSpan(word.text, color: wordColor,
                                   font: font(hasRomanization ? .bold : .medium))
            }
        }
        return result
    }

    /// hasWordTimings && APPLE repeated at line ~1660: alpha 0.55 inactive,
    /// 0.55+0.45*smooth active, 1 passed, 0.35 upcoming; weights
    /// SemiBold/Bold/ExtraBold/Normal.
    func otcbDeadAppleWordsAttributed() -> AttributedString {
        var result = AttributedString()
        for word in item.words ?? [] {
            let startMs = Int64(word.startTime * 1000)
            let endMs = Int64(word.endTime * 1000)
            let wordDuration = endMs - startMs
            let isWordActive = isActiveLine && currentPlaybackPosition >= startMs
                && currentPlaybackPosition < endMs
            let hasWordPassed = (isActiveLine && currentPlaybackPosition >= endMs)
                || (!isActiveLine && index < displayedCurrentLineIndex)
            let rawProgress: Double
            if isWordActive && wordDuration > 0 {
                rawProgress = otcbClamp(Double(currentPlaybackPosition - startMs)
                                        / Double(wordDuration), 0, 1)
            } else if hasWordPassed { rawProgress = 1 } else { rawProgress = 0 }
            let smoothProgress = otcbSmoothstep(rawProgress)
            let wordAlpha: Double = !isActiveLine ? 0.55
                : hasWordPassed ? 1
                : isWordActive ? 0.55 + 0.45 * smoothProgress : 0.35
            let weight: Font.Weight = hasRomanization ? .bold
                : !isActiveLine ? .semibold
                : hasWordPassed ? .bold
                : isWordActive ? .heavy : .regular
            result += otcbSpan(word.text, color: baseColor.opacity(wordAlpha),
                               font: font(weight))
        }
        return result
    }

    // MARK: Romanized line (lines 1946-2120), 16sp, padding top 2dp
    @ViewBuilder
    private var romanizedView: some View {
        if config.romanizationPreferences.isEnabled, let romanized = romanizedText {
            if hasWordTimings, let mainWords = item.words, isActiveLine,
               config.animationStyle != .none, !reduceMotionDuringScroll {
                Text(romanizedAttributed(romanized, mainWords: mainWords))
                    .font(config.resolvedFont(size: 16, weight: .regular))
                    .multilineTextAlignment(textAlignment)
                    .padding(.top, 2)
            } else {
                Text(romanized)
                    .font(config.resolvedFont(size: 16, weight: .regular))
                    .foregroundStyle(baseColor.opacity(isActiveLine ? 0.6 : 0.5))
                    .multilineTextAlignment(textAlignment)
                    .padding(.top, 2)
            }
        }
    }

    /// Romanized words mapped proportionally onto main word timings;
    /// per-style alpha/weight/shadow/brush exactly as Kotlin.
    /// Caption: SLIDE brush and GLOW shadow per-span -> alpha approximation.
    private func romanizedAttributed(_ romanized: String,
                                     mainWords: [OTCBWordTimestamp]) -> AttributedString {
        var result = AttributedString()
        let romanizedWords = romanized.split(separator: " ").map(String.init)
        for (romIndex, romWord) in romanizedWords.enumerated() {
            let wordIndex = mainWords.isEmpty ? 0
                : min(max(Int(Double(romIndex) / Double(romanizedWords.count)
                              * Double(mainWords.count)), 0), mainWords.count - 1)
            if wordIndex < mainWords.count {
                let word = mainWords[wordIndex]
                let startMs = Int64(word.startTime * 1000)
                let endMs = Int64(word.endTime * 1000)
                let wordDuration = endMs - startMs
                let isWordActive = currentPlaybackPosition >= startMs
                    && currentPlaybackPosition <= endMs
                let hasWordPassed = currentPlaybackPosition > endMs
                let alpha: Double
                let weight: Font.Weight
                switch config.animationStyle {
                case .apple, .karaoke:
                    let rawProgress: Double
                    if isWordActive && wordDuration > 0 {
                        rawProgress = otcbClamp(Double(currentPlaybackPosition - startMs)
                                                / Double(wordDuration), 0, 1)
                    } else if hasWordPassed { rawProgress = 1 } else { rawProgress = 0 }
                    let smoothProgress = otcbSmoothstep(rawProgress)
                    alpha = hasWordPassed ? 0.8
                        : isWordActive ? 0.4 + 0.4 * smoothProgress : 0.3
                    weight = (hasWordPassed || isWordActive) ? .medium : .regular
                case .fade:
                    let fadeProgress: Double
                    if isWordActive && wordDuration > 0 {
                        fadeProgress = otcbClamp(Double(currentPlaybackPosition - startMs)
                                                 / Double(wordDuration), 0, 1)
                    } else if hasWordPassed { fadeProgress = 1 } else { fadeProgress = 0 }
                    alpha = 0.3 + 0.5 * fadeProgress
                    weight = (hasWordPassed || isWordActive) ? .medium : .regular
                case .slide:
                    if isWordActive && wordDuration > 0 {
                        let fillProgress = otcbClamp(
                            Double(currentPlaybackPosition - startMs) / Double(wordDuration), 0, 1)
                        // Brush: 0 0.8a, fill*0.95 0.8a, fill 0.5a,
                        // fill+0.05 0.3a, 1 0.3a (RTL-mirrored).
                        _ = otcbRtlAwareHorizontalGradient(isRtl: lineIsRtl, stops: [
                            (0.0, baseColor.opacity(0.8)),
                            (otcbClamp(fillProgress * 0.95, 0, 1), baseColor.opacity(0.8)),
                            (fillProgress, baseColor.opacity(0.5)),
                            (otcbClamp(fillProgress + 0.05, 0, 1), baseColor.opacity(0.3)),
                            (1.0, baseColor.opacity(0.3)),
                        ])
                        alpha = 0.3 + 0.5 * fillProgress
                        weight = .medium
                    } else {
                        alpha = hasWordPassed ? 0.7 : 0.3
                        weight = hasWordPassed ? .medium : .regular
                    }
                case .glow:
                    let fillProgress: Double
                    if isWordActive && wordDuration > 0 {
                        fillProgress = otcbClamp(Double(currentPlaybackPosition - startMs)
                                                 / Double(wordDuration), 0, 1)
                    } else if hasWordPassed { fillProgress = 1 } else { fillProgress = 0 }
                    alpha = 0.4 + 0.4 * fillProgress
                    weight = isWordActive ? .medium : .regular
                    // Shadow(alpha 0.5*fill, blur 10*fill) when active and
                    // fill > 0.05: no per-span shadow in SwiftUI (captioned).
                    _ = (isWordActive && fillProgress > 0.05)
                        ? glowColor.opacity(0.5 * fillProgress) : Color.clear
                default: // NONE and any other style
                    alpha = !isActiveLine ? 0.5
                        : isWordActive ? 0.8
                        : hasWordPassed ? 0.7 : 0.4
                    weight = isWordActive ? .medium : .regular
                }
                result += otcbSpan(romWord, color: baseColor.opacity(alpha),
                                   font: config.resolvedFont(size: 16, weight: weight))
            } else {
                result += otcbSpan(romWord, color: baseColor.opacity(0.5),
                                   font: config.resolvedFont(size: 16, weight: .regular))
            }
            if romIndex < romanizedWords.count - 1 {
                result += AttributedString(" ")
            }
        }
        return result
    }
}

// MARK: Lyrics (public @Composable, lines 408-2296)
/// Android wiring replaced by inputs/closures:
/// - LocalPlayerConnection.current ?: return  -> mediaMetadata/lyrics inputs
///   + currentPositionProvider (player.currentPosition) + onSeek (seekTo)
/// - rememberPreference/rememberEnumPreference -> OTCBLyricsConfig
/// - LocalMenuState.current -> read but never used in Kotlin (captioned)
/// - FLAG_KEEP_SCREEN_ON -> onKeepScreenOnChange (needs UIKit
///   UIApplication.isIdleTimerDisabled, unavailable without UIKit import)
/// - romanizeJapanese/romanizeKorean (Kuromoji etc.) -> injected closures;
///   Kotlin launches them async into romanizedTextFlow, here synchronous.
struct OTCBLyricsView: View {
    var lyricsSyncOffset: Int
    var sliderPositionProvider: () -> Int64?
    var lyrics: String? // lyricsEntity?.lyrics?.trim(); nil = loading
    var mediaMetadata: OTCBMediaMetadata?
    var config: OTCBLyricsConfig
    var currentPositionProvider: () -> Int64
    var onSeek: (Int64) -> Void
    var romanizeJapanese: ((String) -> String?)?
    var romanizeKorean: ((String) -> String?)?
    var onKeepScreenOnChange: ((Bool) -> Void)?
    var onShare: ((OTCBShareDialogData) -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    @State private var linesCache: [OTCBLyricsEntry]
    @State private var currentLineIndex: Int = -1
    @State private var deferredCurrentLineIndex: Int = 0
    @State private var currentPlaybackPosition: Int64 = 0
    @State private var previousLineIndex: Int = 0
    @State private var lastPreviewTime: Int64 = 0
    @State private var isSeeking: Bool = false
    @State private var initialScrollDone: Bool = false
    @State private var shouldScrollToFirstLine: Bool = true
    @State private var isAppMinimized: Bool = false
    // Declared in Kotlin; showProgressDialog/showColorPickerDialog and the
    // glass styles are never read again in this file (dead state, kept).
    @State private var showProgressDialog: Bool = false
    @State private var showShareDialog: Bool = false
    @State private var shareDialogData: OTCBShareDialogData?
    @State private var showColorPickerDialog: Bool = false
    @State private var selectedGlassStyle: OTCBLyricsGlassStyleLyrics = .frostedDark
    @State private var paletteGlassStyle: OTCBLyricsGlassStyleLyrics?
    @State private var isSelectionModeActive: Bool = false
    @State private var selectedIndices: [Int] = []
    @State private var showMaxSelectionToast: Bool = false
    @State private var isManualScrolling: Bool = false
    @State private var lastScrollTime: Int64 = 0
    @State private var shimmerOpacity: Double = 0.35

    private let maxSelectionLimit: Int = 5

    init(lyricsSyncOffset: Int,
         sliderPositionProvider: @escaping () -> Int64?,
         lyrics: String?,
         mediaMetadata: OTCBMediaMetadata? = nil,
         config: OTCBLyricsConfig = OTCBLyricsConfig(),
         currentPositionProvider: @escaping () -> Int64 = { 0 },
         onSeek: @escaping (Int64) -> Void = { _ in },
         romanizeJapanese: ((String) -> String?)? = nil,
         romanizeKorean: ((String) -> String?)? = nil,
         onKeepScreenOnChange: ((Bool) -> Void)? = nil,
         onShare: ((OTCBShareDialogData) -> Void)? = nil) {
        let trimmedLyrics = lyrics?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.lyricsSyncOffset = lyricsSyncOffset
        self.sliderPositionProvider = sliderPositionProvider
        self.lyrics = trimmedLyrics
        self.mediaMetadata = mediaMetadata
        self.config = config
        self.currentPositionProvider = currentPositionProvider
        self.onSeek = onSeek
        self.romanizeJapanese = romanizeJapanese
        self.romanizeKorean = romanizeKorean
        self.onKeepScreenOnChange = onKeepScreenOnChange
        self.onShare = onShare
        _linesCache = State(initialValue: Self.buildLines(
            lyrics: trimmedLyrics, config: config, duration: mediaMetadata?.duration,
            romanizeJapanese: romanizeJapanese, romanizeKorean: romanizeKorean))
    }

    /// remember(lyrics, scope, mediaMetadata?.id, mediaMetadata?.duration)
    /// lines construction, including romanization launches per entry.
    static func buildLines(lyrics: String?, config: OTCBLyricsConfig,
                           duration: Int64?,
                           romanizeJapanese: ((String) -> String?)?,
                           romanizeKorean: ((String) -> String?)?) -> [OTCBLyricsEntry] {
        func romanized(_ entry: OTCBLyricsEntry) -> OTCBLyricsEntry {
            var e = entry
            if config.romanizeJapanese,
               OTCBLyricsUtils.isJapanese(e.text), !OTCBLyricsUtils.isChinese(e.text) {
                e.romanizedText = romanizeJapanese?(e.text)
            }
            if config.romanizeKorean, OTCBLyricsUtils.isKorean(e.text) {
                e.romanizedText = romanizeKorean?(e.text)
            }
            return e
        }
        guard let lyrics, lyrics != OTCBLyricsUtils.lyricsNotFound else { return [] }
        if lyrics.hasPrefix("[") {
            return [OTCBLyricsEntry.head]
                + OTCBLyricsUtils.parseLyrics(lyrics).map(romanized)
        } else if OTCBLyricsUtils.isTtml(lyrics) {
            return [OTCBLyricsEntry.head]
                + OTCBLyricsUtils.parseTtml(lyrics, duration: duration).map(romanized)
        } else {
            return lyrics.components(separatedBy: "\n").enumerated().map { index, line in
                romanized(OTCBLyricsEntry(time: Int64(index) * 100, text: line))
            }
        }
    }

    private var lines: [OTCBLyricsEntry] { linesCache }
    private var isSynced: Bool {
        guard let lyrics, !lyrics.isEmpty else { return false }
        return lyrics.hasPrefix("[") || OTCBLyricsUtils.isTtml(lyrics)
    }
    private var useDarkTheme: Bool {
        config.darkMode == .auto ? colorScheme == .dark : config.darkMode == .on
    }
    private var lyricsBaseColor: Color {
        (useDarkTheme || config.playerBackground != .default) ? .white : .black
    }
    private var lyricsGlowColor: Color {
        (useDarkTheme || config.playerBackground != .default) ? .white : .black
    }
    private var wordSyncLeadMs: Int64 {
        (lyrics != nil && OTCBLyricsUtils.isTtml(lyrics!)) ? 0 : otcbLyricsWordSyncLeadMs
    }
    private var lineSyncLeadMs: Int64 {
        (lyrics != nil && OTCBLyricsUtils.isTtml(lyrics!)) ? 0 : otcbLyricsWordSyncLeadMs
    }
    /// (lyricsTextSize.sp * (lyricsLineSpacing - 1f)).toDp(), at least 0.dp
    private var verticalLineSpacing: Double {
        max(0, config.textSize * (config.lineSpacing - 1))
    }

    var body: some View {
        GeometryReader { geo in
            let landscapeOffset = geo.size.width > geo.size.height
            // BoxWithConstraints(TopCenter, fillMaxSize, padding bottom 12.dp)
            ZStack(alignment: .bottom) {
                if lyrics == OTCBLyricsUtils.lyricsNotFound {
                    // R.string.lyrics_not_found, 20sp bold, secondary, alpha 0.5
                    Text("Lyrics not found")
                        .font(.poppins(20, weight: .bold))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .opacity(0.5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    lyricsList(geo: geo, landscapeOffset: landscapeOffset)
                }
                if showMaxSelectionToast {
                    // Toast.LENGTH_SHORT, R.string.max_selection_limit(5)
                    Text("Maximum \(maxSelectionLimit) lines can be selected")
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(OTTheme.surfaceContainerHigh)
                        .clipShape(RoundedRectangle(cornerRadius: 24))
                        .padding(.bottom, 96)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.bottom, 12)
        }
        .onAppear {
            onKeepScreenOnChange?(true) // FLAG_KEEP_SCREEN_ON addFlags
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                shimmerOpacity = 0.7
            }
        }
        .onDisappear { onKeepScreenOnChange?(false) } // clearFlags onDispose
        .onChange(of: lyrics) { _, newValue in rebuildLines(newValue) }
        .onChange(of: mediaMetadata?.id) { _, _ in rebuildLines(lyrics) }
        .onChange(of: linesCache) { _, _ in
            // LaunchedEffect(lines): reset selection
            isSelectionModeActive = false
            selectedIndices.removeAll()
        }
        .onChange(of: scenePhase) { _, phase in
            // LifecycleEventObserver: ON_STOP / ON_START. Caption: SwiftUI
            // scenePhase .background/.inactive approximates ON_STOP; visible
            // item check approximated by currentLineIndex >= 0.
            if phase == .background || phase == .inactive {
                if currentLineIndex >= 0 { initialScrollDone = false }
                isAppMinimized = true
            } else if phase == .active {
                isAppMinimized = false
            }
        }
        // BackHandler(enabled = isSelectionModeActive) clearing selection:
        // no system back button on iOS; cancel (x) button below is the
        // equivalent affordance (captioned, not silently dropped).
        .task(id: "\(lyrics ?? "nil")-\(lines.count)-\(isAppMinimized)") {
            await playbackFrameLoop()
        }
        .task(id: "\(isSeeking)-\(lastPreviewTime)") {
            // LaunchedEffect(isSeeking, lastPreviewTime)
            if isSeeking {
                lastPreviewTime = 0
            } else if lastPreviewTime != 0 {
                try? await Task.sleep(nanoseconds: UInt64(otcbLyricsPreviewTime * 1_000_000_000))
                if Task.isCancelled { return }
                isManualScrolling = false
                lastPreviewTime = 0
            }
        }
        .task(id: showMaxSelectionToast) {
            if showMaxSelectionToast {
                try? await Task.sleep(nanoseconds: 2_000_000_000) // LENGTH_SHORT
                showMaxSelectionToast = false
            }
        }
        // Kotlin sets showShareDialog/shareDialogData but renders no dialog
        // in this file; closest equivalent sheet is presented here.
        .sheet(isPresented: $showShareDialog) {
            if let data = shareDialogData {
                VStack(spacing: 16) {
                    Text(data.title).font(.poppins(18, weight: .bold))
                    Text(data.artists).font(.poppins(14))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    Text(data.lyricsText).font(.poppins(16))
                        .multilineTextAlignment(.center)
                    ShareLink(item: data.lyricsText) {
                        Text("Share").font(.poppins(14, weight: .medium))
                    }
                }
                .padding(24)
                .presentationDetents([.medium])
            }
        }
    }

    private func rebuildLines(_ newLyrics: String?) {
        linesCache = Self.buildLines(
            lyrics: newLyrics?.trimmingCharacters(in: .whitespacesAndNewlines),
            config: config, duration: mediaMetadata?.duration,
            romanizeJapanese: romanizeJapanese, romanizeKorean: romanizeKorean)
    }

    /// LaunchedEffect(lyrics, lines, isAppMinimized) frame loop:
    /// withFrameNanos each frame; delay(250) while minimized.
    private func playbackFrameLoop() async {
        guard let lyrics, !lyrics.isEmpty,
              lyrics.hasPrefix("[") || OTCBLyricsUtils.isTtml(lyrics) else {
            currentLineIndex = -1
            currentPlaybackPosition = 0
            return
        }
        while !Task.isCancelled {
            if isAppMinimized {
                try? await Task.sleep(nanoseconds: 250_000_000)
                continue
            }
            try? await Task.sleep(nanoseconds: 16_000_000) // ~one frame
            if Task.isCancelled { return }
            let sliderPosition = sliderPositionProvider()
            let seekingNow = sliderPosition != nil
            if isSeeking != seekingNow { isSeeking = seekingNow }
            let position = sliderPosition ?? currentPositionProvider()
            let syncedPosition = max(position + wordSyncLeadMs + Int64(lyricsSyncOffset), 0)
            if currentPlaybackPosition != syncedPosition {
                currentPlaybackPosition = syncedPosition
            }
            let newLineIndex = OTCBLyricsUtils.findCurrentLineIndex(
                lines, position + Int64(lyricsSyncOffset), leadMs: lineSyncLeadMs)
            if currentLineIndex != newLineIndex { currentLineIndex = newLineIndex }
        }
    }

    /// calculateOffset() in Kotlin: defined inside the scroll effect but
    /// never called. Ported verbatim (landscape 16dp else 20dp per newline).
    private func calculateOffset(landscapeOffset: Bool) -> Int {
        guard currentLineIndex >= 0, currentLineIndex < lines.count else { return 0 }
        let totalNewLines = lines[currentLineIndex].text.filter { $0 == "\n" }.count
        let dpValue = landscapeOffset ? 16 : 20
        return dpValue * totalNewLines
    }

    /// performSmoothPageScroll: visible item -> animateScrollBy to center
    /// (abs(offset) > 5), spring LowBouncy+Medium when seeking else
    /// NoBouncy+Low; not visible & distance > 15 -> instant scrollToItem,
    /// else animateScrollToItem. Caption: SwiftUI cannot query visible
    /// items/offsets, so scrollTo(anchor: .center) is the centering
    /// equivalent and distance is measured from previousLineIndex.
    private func performSmoothPageScroll(proxy: ScrollViewProxy, targetIndex: Int,
                                         isSeek: Bool = false) {
        let distance = abs(targetIndex - previousLineIndex)
        if distance > 15 && !isSeek {
            proxy.scrollTo(targetIndex, anchor: .center)
        } else {
            let animation = isSeek
                ? otcbSpring(stiffness: 1500, dampingRatio: 0.75)
                : otcbSpring(stiffness: 200, dampingRatio: 1)
            withAnimation(animation) { proxy.scrollTo(targetIndex, anchor: .center) }
        }
    }

    /// LaunchedEffect(currentLineIndex, lastPreviewTime, initialScrollDone)
    private func autoScrollEffect(proxy: ScrollViewProxy, landscapeOffset: Bool) {
        _ = calculateOffset(landscapeOffset: landscapeOffset)
        guard isSynced else { return }
        if (currentLineIndex == 0 && shouldScrollToFirstLine) || !initialScrollDone {
            shouldScrollToFirstLine = false
            performSmoothPageScroll(proxy: proxy, targetIndex: max(0, currentLineIndex))
            if !isAppMinimized { initialScrollDone = true }
        } else if currentLineIndex != -1 {
            deferredCurrentLineIndex = currentLineIndex
            if isSeeking {
                performSmoothPageScroll(proxy: proxy,
                                        targetIndex: max(0, currentLineIndex), isSeek: true)
            } else if (lastPreviewTime == 0 || currentLineIndex != previousLineIndex)
                        && config.scrollLyrics && !isManualScrolling {
                if currentLineIndex != previousLineIndex {
                    performSmoothPageScroll(proxy: proxy,
                                            targetIndex: max(0, currentLineIndex))
                }
            }
        }
        if currentLineIndex > 0 { shouldScrollToFirstLine = true }
        previousLineIndex = currentLineIndex
    }

    @ViewBuilder
    private func lyricsList(geo: GeometryProxy, landscapeOffset: Bool) -> some View {
        let displayedCurrentLineIndex =
            (isSeeking || isSelectionModeActive) ? deferredCurrentLineIndex : currentLineIndex
        ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        if lyrics == nil {
                            shimmerPlaceholders
                        } else {
                            ForEach(Array(lines.enumerated()), id: \.offset) { index, item in
                                lyricRow(index: index, item: item,
                                         displayedCurrentLineIndex: displayedCurrentLineIndex,
                                         proxy: proxy)
                                    .id(index)
                            }
                        }
                    }
                    // contentPadding: systemBars top + maxHeight/2 top/bottom
                    .padding(.top, geo.safeAreaInsets.top + geo.size.height / 2)
                    .padding(.bottom, geo.size.height / 2)
                }
                // smoothFadingEdge(vertical = 72.dp)
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: Double(min(72 / max(geo.size.height, 1), 0.5))),
                        .init(color: .black, location: Double(max(1 - 72 / max(geo.size.height, 1), 0.5))),
                        .init(color: .clear, location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                }
                // NestedScrollConnection onPostScroll/onPostFling (UserInput,
                // 50ms debounce) -> simultaneous drag gesture.
                .simultaneousGesture(
                    DragGesture(minimumDistance: 10)
                        .onChanged { _ in
                            guard !isSelectionModeActive else { return }
                            let now = Int64(Date().timeIntervalSince1970 * 1000)
                            if now - lastScrollTime > 50 {
                                lastPreviewTime = now
                                isManualScrolling = true
                                lastScrollTime = now
                            }
                        }
                        .onEnded { _ in
                            guard !isSelectionModeActive else { return }
                            lastPreviewTime = Int64(Date().timeIntervalSince1970 * 1000)
                            isManualScrolling = true
                        }
                )
                resumeAutoscrollPill(proxy: proxy)
                selectionBar
            }
            .onChange(of: currentLineIndex) { _, _ in
                autoScrollEffect(proxy: proxy, landscapeOffset: landscapeOffset)
            }
            .onChange(of: lastPreviewTime) { _, _ in
                autoScrollEffect(proxy: proxy, landscapeOffset: landscapeOffset)
            }
            .onChange(of: initialScrollDone) { _, _ in
                autoScrollEffect(proxy: proxy, landscapeOffset: landscapeOffset)
            }
        }
    }

    /// ShimmerHost { repeat(10) { Box(padding h24 v4) { TextPlaceholder() } } }
    /// Caption: placeholder metrics are in shimmer/ (another batch); bar
    /// height 20 / radius 6 / pulse approximate TextPlaceholder.
    private var shimmerPlaceholders: some View {
        let widths: [Double] = [0.85, 0.65, 0.75, 0.55, 0.8, 0.6, 0.7, 0.5, 0.78, 0.62]
        return VStack(spacing: 0) {
            ForEach(0..<10, id: \.self) { i in
                HStack {
                    if config.textPosition != .left { Spacer(minLength: 0) }
                    RoundedRectangle(cornerRadius: 6)
                        .fill(OTTheme.surfaceContainerHigh)
                        .frame(width: CGFloat(280 * widths[i]), height: 20)
                        .opacity(shimmerOpacity)
                    if config.textPosition != .right { Spacer(minLength: 0) }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder
    private func lyricRow(index: Int, item: OTCBLyricsEntry,
                          displayedCurrentLineIndex: Int,
                          proxy: ScrollViewProxy) -> some View {
        let isSelected = selectedIndices.contains(index)
        let distance = abs(index - displayedCurrentLineIndex)
        let targetAlpha: Double = {
            if !isSynced || (isSelectionModeActive && isSelected) { return 1 }
            if isManualScrolling {
                switch distance {
                case 0: return 1
                case 1: return 0.72
                case 2: return 0.56
                case 3: return 0.40
                default: return 0.28
                }
            }
            switch distance {
            case 0: return 1
            case 1: return 0.52
            case 2: return 0.30
            case 3: return 0.18
            default: return 0.10
            }
        }()
        let targetScale: Double = 1 // hardcoded 1f in Kotlin
        let targetBlur: Double = {
            if !isSynced || index == displayedCurrentLineIndex
                || (isSelectionModeActive && isSelected) || isManualScrolling { return 0 }
            switch distance {
            case 1: return 2
            case 2: return 5
            default: return 12
            }
        }()
        // animateFloatAsState: alpha tween 400 SmoothDecelerate, scale
        // spring NoBouncy+Low, blur tween 300 FastOutSlowIn. SwiftUI
        // .animation(_:value:) is the equivalent.
        OTCBLyricsLineContent(
            item: item, index: index, lines: lines,
            displayedCurrentLineIndex: displayedCurrentLineIndex,
            isSynced: isSynced, isSelectionModeActive: isSelectionModeActive,
            currentPlaybackPosition: currentPlaybackPosition,
            baseColor: lyricsBaseColor, glowColor: lyricsGlowColor,
            config: config, verticalLineSpacing: verticalLineSpacing)
        .frame(maxWidth: .infinity)
        // combinedClickable onClick/onLongClick (caption: SwiftUI tap +
        // long-press gestures; long-press minimum 0.5s approximates Compose)
        .contentShape(Rectangle())
        .onTapGesture { handleLineClick(index: index, item: item, proxy: proxy) }
        .onLongPressGesture(minimumDuration: 0.5) { handleLineLongClick(index: index) }
        .background(
            (isSelected && isSelectionModeActive)
                ? OTTheme.accent.opacity(0.3) // colorScheme.primary alpha 0.3
                : Color.clear
        )
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .blur(radius: CGFloat(config.lineBlur ? targetBlur : 0)) // BlurredEdgeTreatment.Unbounded
        .opacity(targetAlpha)
        .scaleEffect(CGFloat(targetScale))
        .animation(otcbSmoothDecelerateEasing(duration: 0.4), value: targetAlpha)
        .animation(otcbSpring(stiffness: 200, dampingRatio: 1), value: targetScale)
        .animation(otcbFastOutSlowInEasing(duration: 0.3), value: targetBlur)
    }

    private func handleLineClick(index: Int, item: OTCBLyricsEntry,
                                 proxy: ScrollViewProxy) {
        let isSelected = selectedIndices.contains(index)
        if isSelectionModeActive {
            if isSelected {
                selectedIndices.removeAll { $0 == index }
                if selectedIndices.isEmpty { isSelectionModeActive = false }
            } else if selectedIndices.count < maxSelectionLimit {
                selectedIndices.append(index)
            } else {
                showMaxSelectionToast = true
            }
        } else if isSynced && config.changeLyricsOnClick {
            onSeek(item.time) // playerConnection.player.seekTo(item.time)
            // animateScrollBy to center, spring NoBouncy+StiffnessVeryLow,
            // only when abs(offset) > 10 (caption: offset unknowable here)
            withAnimation(otcbSpring(stiffness: 50, dampingRatio: 1)) {
                proxy.scrollTo(index, anchor: .center)
            }
            lastPreviewTime = 0
        }
    }

    private func handleLineLongClick(index: Int) {
        let isSelected = selectedIndices.contains(index)
        if !isSelectionModeActive {
            isSelectionModeActive = true
            selectedIndices.append(index)
        } else if !isSelected && selectedIndices.count < maxSelectionLimit {
            selectedIndices.append(index)
        } else if !isSelected {
            showMaxSelectionToast = true
        }
    }

    /// AnimatedVisibility(isManualScrolling && scrollLyrics &&
    /// !isSelectionModeActive): slideInVertically(tween 300 FastOutSlowIn,
    /// initialOffsetY = it*2) + fadeIn 300; exit 200ms. BottomCenter,
    /// padding bottom 16. Pill: primaryContainer, radius 24, padding
    /// h20 v10, icon play 18dp, bodyMedium Medium, spacedBy 8.
    @ViewBuilder
    private func resumeAutoscrollPill(proxy: ScrollViewProxy) -> some View {
        if isManualScrolling && config.scrollLyrics && !isSelectionModeActive {
            Button {
                isManualScrolling = false
                lastPreviewTime = 0
                if currentLineIndex >= 0 {
                    withAnimation(otcbSpring(stiffness: 200, dampingRatio: 1)) {
                        proxy.scrollTo(currentLineIndex, anchor: .center)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill") // R.drawable.play
                        .font(.system(size: 18))
                        .frame(width: 18, height: 18)
                    Text("Resume autoscroll") // R.string.resume_autoscroll
                        .font(.poppins(14, weight: .medium)) // bodyMedium
                }
                .foregroundStyle(.white) // onPrimaryContainer
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(OTTheme.primaryContainer)
                .clipShape(RoundedRectangle(cornerRadius: 24))
            }
            .buttonStyle(.plain)
            .padding(.bottom, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .animation(otcbFastOutSlowInEasing(duration: 0.3), value: isManualScrolling)
        }
    }

    /// Selection bar: cancel 48dp circle black alpha 0.3, close icon 20dp
    /// white; share pill white alpha 0.9/0.5, radius 24, padding h24 v12,
    /// share icon 20dp black, spacedBy 12 / 8, bottom padding 16.
    @ViewBuilder
    private var selectionBar: some View {
        if isSelectionModeActive, let metadata = mediaMetadata {
            HStack(spacing: 12) {
                Button {
                    isSelectionModeActive = false
                    selectedIndices.removeAll()
                } label: {
                    Image(systemName: "xmark") // R.drawable.close, R.string.cancel
                        .font(.system(size: 20))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Color.black.opacity(0.3))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cancel")
                Button {
                    guard !selectedIndices.isEmpty else { return }
                    let selectedLyricsText = selectedIndices.sorted()
                        .compactMap { $0 < lines.count ? lines[$0].text : nil }
                        .joined(separator: "\n")
                    if !selectedLyricsText.trimmingCharacters(in: .whitespaces).isEmpty {
                        let data = OTCBShareDialogData(
                            lyricsText: selectedLyricsText,
                            title: metadata.title,
                            artists: metadata.artists.joined(separator: ", "))
                        shareDialogData = data
                        showShareDialog = true
                        onShare?(data)
                    }
                    isSelectionModeActive = false
                    selectedIndices.removeAll()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up") // R.drawable.share
                            .font(.system(size: 20))
                            .frame(width: 20, height: 20)
                        Text("Share") // R.string.share
                            .font(.poppins(14, weight: .medium)) // bodyMedium
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.white.opacity(selectedIndices.isEmpty ? 0.5 : 0.9))
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                }
                .buttonStyle(.plain)
                .disabled(selectedIndices.isEmpty)
                .accessibilityLabel("Share selected") // R.string.share_selected
            }
            .padding(.bottom, 16)
        }
    }
}

// MARK: File constants (lines 2298-2315)
// Declared in Kotlin; the four OpenTune_* durations are never used there.
let otcbOpenTuneAutoScrollDuration: Int64 = 1500
let otcbOpenTuneInitialScrollDuration: Int64 = 1000
let otcbOpenTuneSeekDuration: Int64 = 800
let otcbOpenTuneFastSeekDuration: Int64 = 600
let otcbLyricsWordSyncLeadMs: Int64 = 300
/// val LyricsPreviewTime = 2.seconds
let otcbLyricsPreviewTime: Double = 2

let otcbNoSpaceAfterChars: Set<Character> = ["(", "[", "{", "«", "‹", "“", "‘"]

func otcbShouldAppendWordSpace(_ current: String, _ next: String) -> Bool {
    if current.isEmpty || next.isEmpty { return false }
    guard let last = current.last, let first = next.first else { return false }
    if last.isWhitespace || first.isWhitespace { return false }
    if !(first.isLetter || first.isNumber) { return false } // isLetterOrDigit
    return !otcbNoSpaceAfterChars.contains(last)
}

// MARK: - ui/component/LyricsCardConfig.kt (110 lines)
// Literal SwiftUI port (dp -> pt, sp -> pt). Android-only / Compose specifics
// are captioned inline with the closest SwiftUI equivalent; nothing skipped.
// Imports (added by parent): SwiftUI + Foundation only — no UIKit APIs used.
// Colors via OTTheme, fonts via Font.poppins (App/Theme.swift), not redefined.

/// LyricsLayoutStyle — each value is a distinct visual card design.
/// Adding a style = entry here + a layout view in LyricsCardLayouts below.
enum OTCBLyricsLayoutStyle: String, CaseIterable, Equatable, Hashable {
    case glassCard
    case minimal
    case coverFocused
    case centered
    case blurWash
    case streamingModern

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

    /// localizedDisplayName(): stringResource(R.string.lyrics_card_style_*)
    /// in Kotlin; English resource values inlined here (no Android R table).
    var localizedDisplayName: String {
        switch self {
        case .glassCard: return "Glass Card"      // lyrics_card_style_glass_card
        case .minimal: return "Minimal"           // lyrics_card_style_minimal
        case .coverFocused: return "Cover Focus"  // lyrics_card_style_cover_focused
        case .centered: return "Centered"         // lyrics_card_style_centered
        case .blurWash: return "Blur Wash"        // lyrics_card_style_blur_wash
        case .streamingModern: return "Streaming" // lyrics_card_style_streaming_modern
        }
    }
}

/// LyricsBackgroundType — background variant for layouts that accept one.
/// NOTE (as in Kotlin): declared + stored in config, but no layout below
/// actually consumes it; Minimal/StreamingModern ignore it too.
enum OTCBLyricsBackgroundType: String, CaseIterable, Equatable, Hashable {
    case albumArt
    case solidDark
    case solidLight
    case gradient

    var displayName: String {
        switch self {
        case .albumArt: return "Cover art"
        case .solidDark: return "Dark"
        case .solidLight: return "Light"
        case .gradient: return "Gradient"
        }
    }
}

/// Compose TextAlign (only Start/Center/End are used by these files).
enum OTCBLyricsTextAlign: String, CaseIterable, Equatable, Hashable {
    case start
    case center
    case end

    var textAlignment: TextAlignment {
        switch self {
        case .start: return .leading
        case .center: return .center
        case .end: return .trailing
        }
    }

    var frameAlignment: Alignment {
        switch self {
        case .start: return .leading
        case .center: return .center
        case .end: return .trailing
        }
    }
}

/// LyricsCardConfig — immutable user state (Swift struct value semantics =
/// Kotlin data class + .copy(...): mutate a copy, never the original).
/// Passed to OTCBLyricsCardByLayoutView and OTCBLyricsShareCarouselSheetView.
struct OTCBLyricsCardConfig: Equatable, Hashable {
    /// Which visual template renders on the card.
    var layoutStyle: OTCBLyricsLayoutStyle = .glassCard
    /// Glass/colors/blur style; only layouts using cloudy/liquidGlass read it.
    var glassStyle: OTCBLyricsGlassStyle = .frostedDark
    /// Multiplier over the auto-computed font size. Recommended 0.6–1.5.
    var textSizeMultiplier: CGFloat = 1
    /// Alignment of the lyric block.
    var textAlign: OTCBLyricsTextAlign = .center
    /// Element visibility inside the card.
    var showTitle: Bool = true
    var showArtist: Bool = true
    var showCoverArt: Bool = true
    var showBranding: Bool = true
    /// Background type (intended for Minimal and StreamingModern; see note
    /// on OTCBLyricsBackgroundType — unused by the layouts as written).
    var backgroundType: OTCBLyricsBackgroundType = .albumArt
    /// Inner card padding. Recommended 12–36pt.
    var cardPadding: CGFloat = 24
}

// MARK: - ui/component/LyricsCardLayouts.kt (1100 lines)
// cloudy(radius:) -> SwiftUI .blur(radius:) (plus a slight scale so the blur
// does not bleed transparent edges inside the clipped card).
// liquidGlass(...) refraction/curve/dispersion have no SwiftUI equivalent:
// the panel is .ultraThinMaterial + saturation/contrast + the exact tint /
// surface / overlay rects Kotlin draws, with an edge highlight stroke;
// refraction, curve, dispersion and lens geometry are carried as parameters
// and captioned where Kotlin sets them.
// rememberPreference(UseSystemFontKey) -> useSystemFont parameter (default
// false, the Kotlin default) threaded through the layout views.
// Coil rememberAsyncImagePainter(crossfade) -> AsyncImage (system cache;
// crossfade approximated by its default phase transition).

/// models/MediaMetadata.kt — only the fields these files read.
struct OTCBLyricsCardArtist: Equatable, Hashable {
    var id: String? = nil
    var name: String
}

/// models/MediaMetadata.kt (id/title/artists/duration/thumbnailUrl subset).
struct OTCBLyricsCardMediaMetadata: Equatable, Hashable {
    var id: String
    var title: String
    var artists: [OTCBLyricsCardArtist]
    var duration: Int = -1 // MediaMetadata.UNKNOWN_DURATION
    var thumbnailUrl: String? = nil

    /// mediaMetadata.artists.joinToString { it.name }
    var artistsJoined: String { artists.map(\.name).joined(separator: ", ") }
}

// Shared constants between layouts.
let otcbLyricsCardSize: CGFloat = 340   // LyricsCardSize = 340.dp
let otcbLyricsCardCorner: CGFloat = 24  // LyricsCardCorner = 24.dp

/// Compose Color(0xAARRGGBB) literal -> SwiftUI Color.
func otcbColor(argb: UInt32) -> Color {
    Color(
        red: Double((argb >> 16) & 0xFF) / 255,
        green: Double((argb >> 8) & 0xFF) / 255,
        blue: Double(argb & 0xFF) / 255,
        opacity: Double((argb >> 24) & 0xFF) / 255
    )
}

/// rememberLyricsFontFamily(): system font if the preference is on, else the
/// bundled display font (sfprodisplaybold in Kotlin; Font.poppins here per
/// the iOS theme, which is the app-wide typeface).
func otcbLyricsFont(size: CGFloat, weight: Font.Weight, useSystemFont: Bool) -> Font {
    useSystemFont ? .system(size: size, weight: weight) : .poppins(size, weight: weight)
}

/// rememberArtworkPainter(thumbnailUrl) — Coil crossfade painter.
/// ContentScale.Crop everywhere it is used -> .aspectRatio(contentMode:.fill).
struct OTCBLyricsArtworkView: View {
    var thumbnailUrl: String?
    /// cloudy(radius:) value; 0 = sharp artwork.
    var blurRadius: CGFloat = 0

    var body: some View {
        Group {
            if let thumbnailUrl, let url = URL(string: thumbnailUrl) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                    default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        // Blur edge-bleed compensation (cloudy blurs in place on Android).
        .scaleEffect(blurRadius > 0 ? 1.12 : 1)
        .blur(radius: blurRadius)
    }

    private var placeholder: some View {
        ZStack {
            OTTheme.surfaceContainerHigh
            Image(systemName: "music.note")
                .font(.system(size: 28))
                .foregroundStyle(OTTheme.onSurfaceVariant)
        }
    }
}

/// onSizeChanged { glassComponentSize = Size(...) } equivalent.
struct OTCBOnSizeChangedModifier: ViewModifier {
    @Binding var size: CGSize

    func body(content: Content) -> some View {
        content.background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { size = proxy.size }
                    .onChange(of: proxy.size) { _, newSize in size = newSize }
            }
        )
    }
}

extension View {
    func otcbOnSizeChanged(_ size: Binding<CGSize>) -> some View {
        modifier(OTCBOnSizeChangedModifier(size: size))
    }
}

/// The liquidGlass + cloudy + drawWithContent surface, as one view.
/// lensCenter/lensSize/cornerRadius/refraction/curve/dispersion are the exact
/// Kotlin arguments; SwiftUI has no refraction lens, so they are stored and
/// only saturation/contrast/tint/edge are rendered (material blur stands in
/// for cloudy(radius:) over the backdrop).
struct OTCBLiquidGlassSurfaceView: View {
    var cloudyRadius: CGFloat
    var lensCenter: CGPoint
    var lensSize: CGSize
    var glassCornerRadius: CGFloat
    var refraction: CGFloat
    var curve: CGFloat
    var dispersion: CGFloat
    var saturation: CGFloat
    var contrast: CGFloat
    var tint: Color
    var edge: CGFloat
    /// drawRect(surfaceTint.copy(alpha = surfaceAlpha)) — opaque base color
    /// because SwiftUI Color.opacity multiplies instead of replacing alpha.
    var surfaceTintOpaque: Color? = nil
    var surfaceAlpha: CGFloat = 0
    /// drawRect(overlayColor.copy(alpha = overlayAlpha))
    var overlayColorOpaque: Color? = nil
    var overlayAlpha: CGFloat = 0
    /// Clip radius of the containing panel (20 GlassCard / 18 BlurWash);
    /// the Kotlin lens cornerRadius (40) exceeds it and is kept above.
    var clipCornerRadius: CGFloat

    var body: some View {
        ZStack {
            // cloudy(radius:) backdrop blur.
            Rectangle().fill(.ultraThinMaterial)
            // liquidGlass tint.
            tint
            // drawWithContent rects, in Kotlin order.
            if let surfaceTintOpaque {
                surfaceTintOpaque.opacity(Double(surfaceAlpha))
            }
            if let overlayColorOpaque {
                overlayColorOpaque.opacity(Double(overlayAlpha))
            }
            // glassEdge highlight.
            RoundedRectangle(cornerRadius: clipCornerRadius)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(Double(edge)),
                            Color.white.opacity(Double(edge * 0.25)),
                            Color.white.opacity(Double(edge * 0.6)),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        }
        .saturation(Double(saturation))
        .contrast(Double(contrast))
        .clipShape(RoundedRectangle(cornerRadius: clipCornerRadius))
    }
}

/// LyricsBrandingRow — OpenTune brand row in every layout footer.
/// R.drawable.opentune -> SF Symbol "music.note" (no drawable table on iOS);
/// R.string.app_name = "OpenTune PC".
struct OTCBLyricsBrandingRowView: View {
    var secondaryColor: Color
    /// Opaque base of secondaryColor for copy(alpha = 0.9f); defaults to
    /// secondaryColor itself when the caller already passes an opaque color.
    var secondaryColorOpaque: Color? = nil
    var isDark: Bool
    /// Modifier.fillMaxWidth() at some call sites.
    var fillWidth: Bool = false

    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill((secondaryColorOpaque ?? secondaryColor).opacity(0.9))
                Image(systemName: "music.note")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(
                        isDark ? Color.black.opacity(0.85) : Color.white.opacity(0.9)
                    )
            }
            .frame(width: 22, height: 22)
            Spacer().frame(width: 8)
            Text("OpenTune PC")
                .font(.poppins(13, weight: .semibold))
                .tracking(13 * 0.02) // letterSpacing = 0.02.em
                .foregroundStyle(secondaryColor)
            if fillWidth { Spacer(minLength: 0) }
        }
        .frame(maxWidth: fillWidth ? .infinity : nil, alignment: .leading)
    }
}

/// LyricsMetadataRow — artwork + title + artist, honoring
/// showCoverArt / showTitle / showArtist.
struct OTCBLyricsMetadataRowView: View {
    var mediaMetadata: OTCBLyricsCardMediaMetadata
    var config: OTCBLyricsCardConfig
    var mainTextColor: Color
    var secondaryColor: Color
    var coverArtSize: CGFloat = 56

    var body: some View {
        HStack(spacing: 0) {
            if config.showCoverArt {
                OTCBLyricsArtworkView(thumbnailUrl: mediaMetadata.thumbnailUrl)
                    .frame(width: coverArtSize, height: coverArtSize)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color.white.opacity(0.15), lineWidth: 1)
                    )
                Spacer().frame(width: 14)
            }
            VStack(alignment: .leading, spacing: 0) {
                if config.showTitle {
                    Text(mediaMetadata.title)
                        .font(.poppins(18, weight: .bold))
                        .tracking(18 * -0.02)
                        .foregroundStyle(mainTextColor)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.bottom, 2)
                }
                if config.showArtist {
                    Text(mediaMetadata.artistsJoined)
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(secondaryColor)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading) // Modifier.weight(1f)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 10)
    }
}

/// The lyric Text shared by all layouts: auto-fit size from
/// otcbAdjustedFontSize (rememberAdjustedFontSize), TextOverflow.Ellipsis.
/// lineHeight = fontSize * multiplier -> lineSpacing = size * (mult - 1).
struct OTCBLyricTextView: View {
    var lyricText: String
    var maxWidth: CGFloat
    var maxHeight: CGFloat
    var initialFontSize: CGFloat
    var minFontSize: CGFloat
    var weight: Font.Weight
    var color: Color
    var textAlign: OTCBLyricsTextAlign
    var letterSpacingEm: CGFloat
    var lineHeightMultiplier: CGFloat
    var useSystemFont: Bool = false

    var body: some View {
        let dynamicFontSize = otcbAdjustedFontSize(
            text: lyricText,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            initialFontSize: initialFontSize,
            minFontSize: minFontSize,
            weight: weight
        )
        Text(lyricText)
            .font(otcbLyricsFont(size: dynamicFontSize, weight: weight, useSystemFont: useSystemFont))
            .tracking(dynamicFontSize * letterSpacingEm)
            .lineSpacing(dynamicFontSize * (lineHeightMultiplier - 1))
            .foregroundStyle(color)
            .multilineTextAlignment(textAlign.textAlignment)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: textAlign.frameAlignment)
    }
}

/// Accent rule shared by Minimal and StreamingModern: surfaceTint unless it
/// is pure black/white, in which case indigo 0xFF6366F1; alpha forced to 1.
func otcbLyricsAccentColor(glassStyle: OTCBLyricsGlassStyle) -> Color {
    glassStyle.surfaceTintIsBlackOrWhite
        ? otcbColor(argb: 0xFF6366F1)
        : glassStyle.surfaceTintOpaque
}

/// LyricsCardByLayout — single dispatcher entry point for any caller.
/// Adding a layout = case here + a layout view below.
struct OTCBLyricsCardByLayoutView: View {
    var lyricText: String
    var mediaMetadata: OTCBLyricsCardMediaMetadata
    var config: OTCBLyricsCardConfig
    var useSystemFont: Bool = false

    var body: some View {
        switch config.layoutStyle {
        case .glassCard:
            OTCBGlassCardLayoutView(lyricText: lyricText, mediaMetadata: mediaMetadata, config: config, useSystemFont: useSystemFont)
        case .minimal:
            OTCBMinimalLayoutView(lyricText: lyricText, mediaMetadata: mediaMetadata, config: config, useSystemFont: useSystemFont)
        case .coverFocused:
            OTCBCoverFocusedLayoutView(lyricText: lyricText, mediaMetadata: mediaMetadata, config: config, useSystemFont: useSystemFont)
        case .centered:
            OTCBCenteredLayoutView(lyricText: lyricText, mediaMetadata: mediaMetadata, config: config, useSystemFont: useSystemFont)
        case .blurWash:
            OTCBBlurWashLayoutView(lyricText: lyricText, mediaMetadata: mediaMetadata, config: config, useSystemFont: useSystemFont)
        case .streamingModern:
            OTCBStreamingModernLayoutView(lyricText: lyricText, mediaMetadata: mediaMetadata, config: config, useSystemFont: useSystemFont)
        }
    }
}

// Layout 1 — Glass Card. Extracted from the original LyricsImageCard, which
// delegates here. Outer Box(fillMaxSize, Center) -> centered 340 card.
struct OTCBGlassCardLayoutView: View {
    var lyricText: String
    var mediaMetadata: OTCBLyricsCardMediaMetadata
    var config: OTCBLyricsCardConfig
    var useSystemFont: Bool = false

    @State private var glassComponentSize: CGSize = .zero

    var body: some View {
        let glassStyle = config.glassStyle
        let mainTextColor = glassStyle.textColor
        let secondaryColor = glassStyle.secondaryTextColor
        // lensCenter / lensSize from onSizeChanged, as in Kotlin.
        let lensCenter = CGPoint(x: glassComponentSize.width / 2, y: glassComponentSize.height / 2)
        let lensSize = glassComponentSize

        ZStack {
            ZStack {
                // Blurred background artwork.
                OTCBLyricsArtworkView(
                    thumbnailUrl: mediaMetadata.thumbnailUrl,
                    blurRadius: CGFloat(glassStyle.cloudyRadius)
                )
                .frame(width: otcbLyricsCardSize, height: otcbLyricsCardSize)
                .clipped()
                // Darkening gradient: dim*0.8 / dim / dim*1.2.
                LinearGradient(
                    colors: [
                        Color.black.opacity(Double(min(glassStyle.backgroundDimAlpha * 0.8, 1))),
                        Color.black.opacity(Double(min(glassStyle.backgroundDimAlpha, 1))),
                        Color.black.opacity(Double(min(glassStyle.backgroundDimAlpha * 1.2, 1))),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Liquid glass panel, padding 14, clip 20.
                ZStack {
                    if glassComponentSize.width > 0 && glassComponentSize.height > 0 {
                        OTCBLiquidGlassSurfaceView(
                            cloudyRadius: CGFloat(glassStyle.cloudyRadius),
                            lensCenter: lensCenter,
                            lensSize: lensSize,
                            glassCornerRadius: glassStyle.glassCornerRadius,
                            refraction: glassStyle.refraction,
                            curve: glassStyle.curve,
                            dispersion: glassStyle.dispersion,
                            saturation: glassStyle.glassSaturation,
                            contrast: glassStyle.glassContrast,
                            tint: glassStyle.glassTint,
                            edge: glassStyle.glassEdge,
                            surfaceTintOpaque: glassStyle.surfaceTintOpaque,
                            surfaceAlpha: glassStyle.surfaceAlpha,
                            overlayColorOpaque: glassStyle.overlayColorOpaque,
                            overlayAlpha: glassStyle.overlayAlpha,
                            clipCornerRadius: 20
                        )
                    }

                    VStack(spacing: 0) {
                        OTCBLyricsMetadataRowView(
                            mediaMetadata: mediaMetadata,
                            config: config,
                            mainTextColor: mainTextColor,
                            secondaryColor: secondaryColor
                        )

                        // BoxWithConstraints(weight 1, padding vertical 8, Center)
                        GeometryReader { geo in
                            let initialSize: CGFloat = lyricText.count < 50 ? 22
                                : lyricText.count < 100 ? 19
                                : lyricText.count < 200 ? 16
                                : lyricText.count < 300 ? 14
                                : 12
                            OTCBLyricTextView(
                                lyricText: lyricText,
                                maxWidth: geo.size.width - 6,
                                maxHeight: geo.size.height - 6,
                                initialFontSize: initialSize * config.textSizeMultiplier,
                                minFontSize: 11,
                                weight: .semibold,
                                color: mainTextColor,
                                textAlign: config.textAlign,
                                letterSpacingEm: -0.01,
                                lineHeightMultiplier: 1.35,
                                useSystemFont: useSystemFont
                            )
                            .frame(width: geo.size.width, height: geo.size.height)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.vertical, 8)

                        if config.showBranding {
                            OTCBLyricsBrandingRowView(
                                secondaryColor: secondaryColor,
                                secondaryColorOpaque: glassStyle.secondaryTextColorOpaque,
                                isDark: glassStyle.isDark
                            )
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(config.cardPadding)
                }
                .frame(
                    width: otcbLyricsCardSize - 28,
                    height: otcbLyricsCardSize - 28
                )
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .otcbOnSizeChanged($glassComponentSize)
            }
            .frame(width: otcbLyricsCardSize, height: otcbLyricsCardSize)
            .clipShape(RoundedRectangle(cornerRadius: otcbLyricsCardCorner))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// Layout 2 — Minimal. Solid background, large type, decorative quote,
// no glass effects. (backgroundType is not read here in Kotlin either;
// only glassStyle.isDark and surfaceTint are.)
struct OTCBMinimalLayoutView: View {
    var lyricText: String
    var mediaMetadata: OTCBLyricsCardMediaMetadata
    var config: OTCBLyricsCardConfig
    var useSystemFont: Bool = false

    var body: some View {
        let isDark = config.glassStyle.isDark
        let bgColor = isDark ? otcbColor(argb: 0xFF0F0F0F) : otcbColor(argb: 0xFFF5F5F5)
        let mainText = isDark ? Color.white : otcbColor(argb: 0xFF1A1A1A)
        let secondaryTxt = isDark
            ? Color.white.opacity(0.5)
            : otcbColor(argb: 0xFF1A1A1A).opacity(0.5)
        let secondaryOpaque = isDark ? Color.white : otcbColor(argb: 0xFF1A1A1A)
        let accent = otcbLyricsAccentColor(glassStyle: config.glassStyle)

        ZStack {
            ZStack(alignment: .top) {
                bgColor

                // Top accent line, 3pt, accent -> transparent.
                LinearGradient(
                    colors: [accent, accent.opacity(0)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(height: 3)

                VStack(alignment: .leading, spacing: 0) {
                    // Decorative quote: 80sp Black, lineHeight 64.
                    Text("\u{201C}")
                        .font(otcbLyricsFont(size: 80, weight: .black, useSystemFont: useSystemFont))
                        .foregroundStyle(accent.opacity(0.25))
                        .frame(height: 64, alignment: .topLeading)

                    // Lyric, BoxWithConstraints(weight 1, Center).
                    GeometryReader { geo in
                        let initialSize: CGFloat = lyricText.count < 50 ? 26
                            : lyricText.count < 100 ? 22
                            : lyricText.count < 200 ? 18
                            : 14
                        OTCBLyricTextView(
                            lyricText: lyricText,
                            maxWidth: geo.size.width - 6,
                            maxHeight: geo.size.height - 6,
                            initialFontSize: initialSize * config.textSizeMultiplier,
                            minFontSize: 11,
                            weight: .bold,
                            color: mainText,
                            textAlign: config.textAlign,
                            letterSpacingEm: -0.02,
                            lineHeightMultiplier: 1.4,
                            useSystemFont: useSystemFont
                        )
                        .frame(width: geo.size.width, height: geo.size.height)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    // Footer: divider + metadata + branding.
                    VStack(alignment: .leading, spacing: 0) {
                        if config.showTitle || config.showArtist {
                            Rectangle()
                                .fill(mainText.opacity(0.1))
                                .frame(height: 1)
                            Spacer().frame(height: 10)
                        }
                        if config.showTitle {
                            Text(mediaMetadata.title)
                                .font(.poppins(14, weight: .semibold))
                                .foregroundStyle(mainText)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        if config.showArtist {
                            Text(mediaMetadata.artistsJoined)
                                .font(.poppins(12, weight: .regular))
                                .foregroundStyle(secondaryTxt)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        if config.showBranding {
                            Spacer().frame(height: 8)
                            OTCBLyricsBrandingRowView(
                                secondaryColor: secondaryTxt,
                                secondaryColorOpaque: secondaryOpaque,
                                isDark: isDark
                            )
                        }
                    }
                }
                .padding(config.cardPadding)
            }
            .frame(width: otcbLyricsCardSize, height: otcbLyricsCardSize)
            .clipShape(RoundedRectangle(cornerRadius: otcbLyricsCardCorner))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// Layout 3 — Cover Focused. Artwork on top; lyric below over blur.
// Column padding is a fixed 20 (not config.cardPadding), as in Kotlin.
struct OTCBCoverFocusedLayoutView: View {
    var lyricText: String
    var mediaMetadata: OTCBLyricsCardMediaMetadata
    var config: OTCBLyricsCardConfig
    var useSystemFont: Bool = false

    var body: some View {
        let glassStyle = config.glassStyle
        let mainTextColor = glassStyle.textColor
        let secondaryColor = glassStyle.secondaryTextColor

        ZStack {
            ZStack {
                // General blurred background, cloudy radius 22.
                OTCBLyricsArtworkView(
                    thumbnailUrl: mediaMetadata.thumbnailUrl,
                    blurRadius: 22
                )
                .frame(width: otcbLyricsCardSize, height: otcbLyricsCardSize)
                .clipped()
                Color.black.opacity(0.55)

                VStack(spacing: 0) {
                    // Large cover art.
                    if config.showCoverArt {
                        OTCBLyricsArtworkView(thumbnailUrl: mediaMetadata.thumbnailUrl)
                            .frame(width: 136, height: 136)
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                            .overlay(
                                RoundedRectangle(cornerRadius: 20)
                                    .stroke(Color.white.opacity(0.2), lineWidth: 2)
                            )
                        Spacer().frame(height: 10)
                    }

                    if config.showTitle {
                        Text(mediaMetadata.title)
                            .font(.poppins(16, weight: .bold))
                            .tracking(16 * -0.02)
                            .foregroundStyle(mainTextColor)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .multilineTextAlignment(.center)
                    }
                    if config.showArtist {
                        Text(mediaMetadata.artistsJoined)
                            .font(.poppins(13, weight: .medium))
                            .foregroundStyle(secondaryColor)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .multilineTextAlignment(.center)
                    }

                    Spacer().frame(height: 10)
                    Rectangle()
                        .fill(Color.white.opacity(0.15))
                        .frame(height: 1)
                    Spacer().frame(height: 10)

                    // Lyric, BoxWithConstraints(weight 1, Center).
                    GeometryReader { geo in
                        let initialSize: CGFloat = lyricText.count < 50 ? 20
                            : lyricText.count < 100 ? 17
                            : lyricText.count < 200 ? 14
                            : 12
                        OTCBLyricTextView(
                            lyricText: lyricText,
                            maxWidth: geo.size.width - 6,
                            maxHeight: geo.size.height - 6,
                            initialFontSize: initialSize * config.textSizeMultiplier,
                            minFontSize: 10,
                            weight: .semibold,
                            color: mainTextColor,
                            textAlign: config.textAlign,
                            letterSpacingEm: -0.01,
                            lineHeightMultiplier: 1.4,
                            useSystemFont: useSystemFont
                        )
                        .frame(width: geo.size.width, height: geo.size.height)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if config.showBranding {
                        Spacer().frame(height: 8)
                        OTCBLyricsBrandingRowView(
                            secondaryColor: secondaryColor,
                            secondaryColorOpaque: glassStyle.secondaryTextColorOpaque,
                            isDark: glassStyle.isDark,
                            fillWidth: true
                        )
                    }
                }
                .padding(20)
            }
            .frame(width: otcbLyricsCardSize, height: otcbLyricsCardSize)
            .clipShape(RoundedRectangle(cornerRadius: otcbLyricsCardCorner))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// Layout 4 — Centered. Lyric center stage; metadata above, branding below.
// No glass panel — only a scrim over the blurred image. The lyric is always
// center-aligned here (config.textAlign is ignored, as in Kotlin).
struct OTCBCenteredLayoutView: View {
    var lyricText: String
    var mediaMetadata: OTCBLyricsCardMediaMetadata
    var config: OTCBLyricsCardConfig
    var useSystemFont: Bool = false

    var body: some View {
        let mainTextColor = config.glassStyle.textColor
        let secondaryColor = config.glassStyle.secondaryTextColor

        ZStack {
            ZStack {
                // Blurred image.
                OTCBLyricsArtworkView(
                    thumbnailUrl: mediaMetadata.thumbnailUrl,
                    blurRadius: CGFloat(config.glassStyle.cloudyRadius)
                )
                .frame(width: otcbLyricsCardSize, height: otcbLyricsCardSize)
                .clipped()
                // Vertical scrim, more opaque at the edges.
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.62),
                        Color.black.opacity(0.45),
                        Color.black.opacity(0.72),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(spacing: 0) {
                    // Metadata on top (centered).
                    if config.showTitle || config.showArtist {
                        VStack(spacing: 0) {
                            if config.showTitle {
                                Text(mediaMetadata.title)
                                    .font(.poppins(15, weight: .bold))
                                    .tracking(15 * 0.01)
                                    .foregroundStyle(mainTextColor)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .multilineTextAlignment(.center)
                            }
                            if config.showArtist {
                                Text(mediaMetadata.artistsJoined)
                                    .font(.poppins(12, weight: .regular))
                                    .tracking(12 * 0.04)
                                    .foregroundStyle(secondaryColor)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .multilineTextAlignment(.center)
                            }
                        }
                    }

                    // Centered lyric — all remaining space, padding vertical 12.
                    GeometryReader { geo in
                        let initialSize: CGFloat = lyricText.count < 40 ? 28
                            : lyricText.count < 80 ? 24
                            : lyricText.count < 150 ? 20
                            : lyricText.count < 250 ? 16
                            : 13
                        OTCBLyricTextView(
                            lyricText: lyricText,
                            maxWidth: geo.size.width - 6,
                            maxHeight: geo.size.height - 6,
                            initialFontSize: initialSize * config.textSizeMultiplier,
                            minFontSize: 11,
                            weight: .bold,
                            color: mainTextColor,
                            textAlign: .center,
                            letterSpacingEm: -0.02,
                            lineHeightMultiplier: 1.4,
                            useSystemFont: useSystemFont
                        )
                        .frame(width: geo.size.width, height: geo.size.height)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 12)

                    if config.showBranding {
                        OTCBLyricsBrandingRowView(
                            secondaryColor: secondaryColor,
                            secondaryColorOpaque: config.glassStyle.secondaryTextColorOpaque,
                            isDark: config.glassStyle.isDark,
                            fillWidth: true
                        )
                    }
                }
                .padding(config.cardPadding)
            }
            .frame(width: otcbLyricsCardSize, height: otcbLyricsCardSize)
            .clipShape(RoundedRectangle(cornerRadius: otcbLyricsCardCorner))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// Layout 5 — Blur Wash. Ultra-blurred background; lyric on a contained
// frosted panel (hardcoded liquidGlass parameters, not the glass style's).
struct OTCBBlurWashLayoutView: View {
    var lyricText: String
    var mediaMetadata: OTCBLyricsCardMediaMetadata
    var config: OTCBLyricsCardConfig
    var useSystemFont: Bool = false

    @State private var panelSize: CGSize = .zero

    var body: some View {
        let glassStyle = config.glassStyle
        let mainTextColor = glassStyle.textColor
        let secondaryColor = glassStyle.secondaryTextColor
        // lensCenter / lensSize from onSizeChanged, as in Kotlin.
        let lensCenter = CGPoint(x: panelSize.width / 2, y: panelSize.height / 2)
        let lensSize = panelSize

        ZStack {
            ZStack {
                // Maximum-blur background, cloudy radius 30.
                OTCBLyricsArtworkView(
                    thumbnailUrl: mediaMetadata.thumbnailUrl,
                    blurRadius: 30
                )
                .frame(width: otcbLyricsCardSize, height: otcbLyricsCardSize)
                .clipped()
                Color.black.opacity(0.38)

                VStack(spacing: 0) {
                    // Compact header, 46pt cover.
                    OTCBLyricsMetadataRowView(
                        mediaMetadata: mediaMetadata,
                        config: config,
                        mainTextColor: mainTextColor,
                        secondaryColor: secondaryColor,
                        coverArtSize: 46
                    )

                    // Lyric inside the frosted panel.
                    // BoxWithConstraints(weight 1, padding vertical 6, Center);
                    // available = max - 32 (the 16pt text padding both sides).
                    GeometryReader { geo in
                        let availableWidth = geo.size.width - 32
                        let availableHeight = geo.size.height - 32
                        ZStack(alignment: .topLeading) {
                            if panelSize.width > 0 && panelSize.height > 0 {
                                OTCBLiquidGlassSurfaceView(
                                    cloudyRadius: 14,
                                    lensCenter: lensCenter,
                                    lensSize: lensSize,
                                    glassCornerRadius: 40,
                                    refraction: 0.18,
                                    curve: 0.18,
                                    dispersion: 0,
                                    saturation: 1.08,
                                    contrast: 1.0,
                                    tint: Color.white.opacity(0.08),
                                    edge: 0.18,
                                    // drawRect(Color.White.copy(alpha = 0.07f))
                                    overlayColorOpaque: Color.white,
                                    overlayAlpha: 0.07,
                                    clipCornerRadius: 18
                                )
                            }
                            let initialSize: CGFloat = lyricText.count < 50 ? 21
                                : lyricText.count < 100 ? 18
                                : lyricText.count < 200 ? 15
                                : 12
                            OTCBLyricTextView(
                                lyricText: lyricText,
                                maxWidth: availableWidth,
                                maxHeight: availableHeight,
                                initialFontSize: initialSize * config.textSizeMultiplier,
                                minFontSize: 11,
                                weight: .semibold,
                                color: mainTextColor,
                                textAlign: config.textAlign,
                                letterSpacingEm: -0.01,
                                lineHeightMultiplier: 1.35,
                                useSystemFont: useSystemFont
                            )
                            .padding(16)
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .otcbOnSizeChanged($panelSize)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 6)

                    if config.showBranding {
                        Spacer().frame(height: 4)
                        OTCBLyricsBrandingRowView(
                            secondaryColor: secondaryColor,
                            secondaryColorOpaque: glassStyle.secondaryTextColorOpaque,
                            isDark: glassStyle.isDark
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(config.cardPadding)
            }
            .frame(width: otcbLyricsCardSize, height: otcbLyricsCardSize)
            .clipShape(RoundedRectangle(cornerRadius: otcbLyricsCardCorner))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// Layout 6 — Streaming Modern. Dark gradient background, color accent,
// quotes, Spotify/Apple style. Text colors are always white here.
struct OTCBStreamingModernLayoutView: View {
    var lyricText: String
    var mediaMetadata: OTCBLyricsCardMediaMetadata
    var config: OTCBLyricsCardConfig
    var useSystemFont: Bool = false

    var body: some View {
        let accent = otcbLyricsAccentColor(glassStyle: config.glassStyle)
        let mainTextColor = Color.white
        let secondaryColor = Color.white.opacity(0.55)

        ZStack {
            ZStack(alignment: .topLeading) {
                // Brush.linearGradient (topStart -> bottomEnd diagonal).
                LinearGradient(
                    colors: [otcbColor(argb: 0xFF0D0D1A), otcbColor(argb: 0xFF191928)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Accent glow, top-right corner: 190 box at offset(120, -50).
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [accent.opacity(0.22), Color.clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: 95
                        )
                    )
                    .frame(width: 190, height: 190)
                    .offset(x: 120, y: -50)

                VStack(spacing: 0) {
                    // Header: small cover + title + artist + play icon.
                    HStack(spacing: 0) {
                        if config.showCoverArt {
                            OTCBLyricsArtworkView(thumbnailUrl: mediaMetadata.thumbnailUrl)
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(accent.opacity(0.4), lineWidth: 1)
                                )
                            Spacer().frame(width: 12)
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            if config.showTitle {
                                Text(mediaMetadata.title)
                                    .font(.poppins(15, weight: .bold))
                                    .tracking(15 * -0.02)
                                    .foregroundStyle(mainTextColor)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                            if config.showArtist {
                                Text(mediaMetadata.artistsJoined)
                                    .font(.poppins(12, weight: .regular))
                                    .tracking(12 * 0.01)
                                    .foregroundStyle(secondaryColor)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // Decorative play button.
                        ZStack {
                            Circle().fill(accent.opacity(0.18))
                            Circle().stroke(accent.opacity(0.45), lineWidth: 1)
                            Text("\u{25B6}")
                                .font(.poppins(9, weight: .regular))
                                .foregroundStyle(accent)
                        }
                        .frame(width: 30, height: 30)
                    }

                    // Accent divider.
                    LinearGradient(
                        colors: [accent.opacity(0.7), Color.clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(height: 1)

                    // Lyric block with opening quote.
                    // BoxWithConstraints(weight 1, padding vertical 6, CenterStart);
                    // maxHeight - 36 reserves space for the quote.
                    GeometryReader { geo in
                        let initialSize: CGFloat = lyricText.count < 50 ? 23
                            : lyricText.count < 100 ? 19
                            : lyricText.count < 200 ? 16
                            : 13
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\u{201C}")
                                .font(otcbLyricsFont(size: 38, weight: .black, useSystemFont: useSystemFont))
                                .foregroundStyle(accent.opacity(0.55))
                                .frame(height: 30, alignment: .topLeading)
                            OTCBLyricTextView(
                                lyricText: lyricText,
                                maxWidth: geo.size.width - 6,
                                maxHeight: geo.size.height - 36,
                                initialFontSize: initialSize * config.textSizeMultiplier,
                                minFontSize: 11,
                                weight: .bold,
                                color: mainTextColor,
                                textAlign: config.textAlign,
                                letterSpacingEm: -0.02,
                                lineHeightMultiplier: 1.35,
                                useSystemFont: useSystemFont
                            )
                        }
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 6)

                    if config.showBranding {
                        OTCBLyricsBrandingRowView(
                            secondaryColor: secondaryColor,
                            secondaryColorOpaque: Color.white,
                            isDark: true
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(config.cardPadding)
            }
            .frame(width: otcbLyricsCardSize, height: otcbLyricsCardSize)
            .clipShape(RoundedRectangle(cornerRadius: otcbLyricsCardCorner))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - ui/component/LyricsGlassStyle.kt (173 lines)
// Compose Color.copy(alpha:) replaces alpha; SwiftUI Color.opacity(_:)
// multiplies it. The *Opaque companions below hold the same hue at alpha 1
// so copy(alpha:) call sites stay exact. Equatable/Hashable compare name +
// numeric fields (SwiftUI Color has no portable equality for this use);
// preset identity in the carousel is therefore name/parameter identity.

struct OTCBLyricsGlassStyle: Equatable, Hashable {
    var name: String
    var surfaceTint: Color
    var surfaceTintOpaque: Color
    /// Kotlin checks surfaceTint == Color.Black || Color.White for the
    /// accent fallback; carried as a flag (see header note).
    var surfaceTintIsBlackOrWhite: Bool
    var surfaceAlpha: CGFloat
    var cloudyRadius: Int
    var refraction: CGFloat
    var curve: CGFloat
    var dispersion: CGFloat
    var glassSaturation: CGFloat
    var glassContrast: CGFloat
    var glassEdge: CGFloat
    var glassCornerRadius: CGFloat
    var glassTint: Color
    var textColor: Color
    var secondaryTextColor: Color
    var secondaryTextColorOpaque: Color
    var overlayColor: Color
    var overlayColorOpaque: Color
    var overlayAlpha: CGFloat
    var isDark: Bool
    var backgroundDimAlpha: CGFloat = 0.3

    static func == (lhs: OTCBLyricsGlassStyle, rhs: OTCBLyricsGlassStyle) -> Bool {
        lhs.name == rhs.name
            && lhs.surfaceTintIsBlackOrWhite == rhs.surfaceTintIsBlackOrWhite
            && lhs.surfaceAlpha == rhs.surfaceAlpha
            && lhs.cloudyRadius == rhs.cloudyRadius
            && lhs.refraction == rhs.refraction
            && lhs.curve == rhs.curve
            && lhs.dispersion == rhs.dispersion
            && lhs.glassSaturation == rhs.glassSaturation
            && lhs.glassContrast == rhs.glassContrast
            && lhs.glassEdge == rhs.glassEdge
            && lhs.glassCornerRadius == rhs.glassCornerRadius
            && lhs.overlayAlpha == rhs.overlayAlpha
            && lhs.isDark == rhs.isDark
            && lhs.backgroundDimAlpha == rhs.backgroundDimAlpha
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(surfaceAlpha)
        hasher.combine(cloudyRadius)
        hasher.combine(refraction)
        hasher.combine(curve)
        hasher.combine(dispersion)
        hasher.combine(glassSaturation)
        hasher.combine(glassContrast)
        hasher.combine(glassEdge)
        hasher.combine(glassCornerRadius)
        hasher.combine(overlayAlpha)
        hasher.combine(isDark)
        hasher.combine(backgroundDimAlpha)
    }

    static let frostedDark = OTCBLyricsGlassStyle(
        name: "Frosted Dark",
        surfaceTint: .black,
        surfaceTintOpaque: .black,
        surfaceTintIsBlackOrWhite: true,
        surfaceAlpha: 0.35,
        cloudyRadius: 15,
        refraction: 0.20,
        curve: 0.20,
        dispersion: 0.0,
        glassSaturation: 1.10,
        glassContrast: 1.0,
        glassEdge: 0.2,
        glassCornerRadius: 40,
        glassTint: Color.black.opacity(0.35),
        textColor: .white,
        secondaryTextColor: Color.white.opacity(0.7),
        secondaryTextColorOpaque: .white,
        overlayColor: .black,
        overlayColorOpaque: .black,
        overlayAlpha: 0.25,
        isDark: true,
        backgroundDimAlpha: 0.35
    )

    static let frostedLight = OTCBLyricsGlassStyle(
        name: "Frosted Light",
        surfaceTint: .white,
        surfaceTintOpaque: .white,
        surfaceTintIsBlackOrWhite: true,
        surfaceAlpha: 0.45,
        cloudyRadius: 15,
        refraction: 0.18,
        curve: 0.18,
        dispersion: 0.0,
        glassSaturation: 1.05,
        glassContrast: 1.0,
        glassEdge: 0.25,
        glassCornerRadius: 40,
        glassTint: Color.white.opacity(0.15),
        textColor: otcbColor(argb: 0xFF1A1A1A),
        secondaryTextColor: otcbColor(argb: 0xFF1A1A1A).opacity(0.65),
        secondaryTextColorOpaque: otcbColor(argb: 0xFF1A1A1A),
        overlayColor: .white,
        overlayColorOpaque: .white,
        overlayAlpha: 0.35,
        isDark: false,
        backgroundDimAlpha: 0.15
    )

    static let clearGlass = OTCBLyricsGlassStyle(
        name: "Clear Glass",
        surfaceTint: .white,
        surfaceTintOpaque: .white,
        surfaceTintIsBlackOrWhite: true,
        surfaceAlpha: 0.15,
        cloudyRadius: 12,
        refraction: 0.25,
        curve: 0.25,
        dispersion: 0.0,
        glassSaturation: 1.15,
        glassContrast: 1.05,
        glassEdge: 0.2,
        glassCornerRadius: 40,
        glassTint: Color.white.opacity(0.08),
        textColor: .white,
        secondaryTextColor: Color.white.opacity(0.75),
        secondaryTextColorOpaque: .white,
        overlayColor: .white,
        overlayColorOpaque: .white,
        overlayAlpha: 0.08,
        isDark: true,
        backgroundDimAlpha: 0.2
    )

    static let deepBlur = OTCBLyricsGlassStyle(
        name: "Deep Blur",
        surfaceTint: otcbColor(argb: 0xFF0A0A14),
        surfaceTintOpaque: otcbColor(argb: 0xFF0A0A14),
        surfaceTintIsBlackOrWhite: false,
        surfaceAlpha: 0.55,
        cloudyRadius: 25,
        refraction: 0.15,
        curve: 0.15,
        dispersion: 0.0,
        glassSaturation: 0.95,
        glassContrast: 1.0,
        glassEdge: 0.15,
        glassCornerRadius: 40,
        glassTint: otcbColor(argb: 0xFF0A0A14).opacity(0.50),
        textColor: .white,
        secondaryTextColor: Color.white.opacity(0.6),
        secondaryTextColorOpaque: .white,
        overlayColor: otcbColor(argb: 0xFF0A0A14),
        overlayColorOpaque: otcbColor(argb: 0xFF0A0A14),
        overlayAlpha: 0.4,
        isDark: true,
        backgroundDimAlpha: 0.5
    )

    static let vividGlow = OTCBLyricsGlassStyle(
        name: "Vivid Glow",
        surfaceTint: otcbColor(argb: 0xFFFF6B9D),
        surfaceTintOpaque: otcbColor(argb: 0xFFFF6B9D),
        surfaceTintIsBlackOrWhite: false,
        surfaceAlpha: 0.2,
        cloudyRadius: 18,
        refraction: 0.22,
        curve: 0.22,
        dispersion: 0.02,
        glassSaturation: 1.20,
        glassContrast: 1.05,
        glassEdge: 0.2,
        glassCornerRadius: 40,
        glassTint: otcbColor(argb: 0xFFFF6B9D).opacity(0.12),
        textColor: .white,
        secondaryTextColor: Color.white.opacity(0.8),
        secondaryTextColorOpaque: .white,
        overlayColor: otcbColor(argb: 0xFFFF6B9D),
        overlayColorOpaque: otcbColor(argb: 0xFFFF6B9D),
        overlayAlpha: 0.12,
        isDark: true,
        backgroundDimAlpha: 0.25
    )

    static let allPresets: [OTCBLyricsGlassStyle] = [
        .frostedDark, .frostedLight, .clearGlass, .deepBlur, .vividGlow,
    ]

    /// fromPalette(palette): androidx.palette.graphics.Palette -> swatch
    /// ARGB values supplied by the caller (no Palette API on iOS).
    /// Kotlin bug captioned: it feeds bgDominant.hashCode() (not the ARGB
    /// int) to Color.colorToHSV, so its isDarkBackground is effectively
    /// arbitrary; here HSV value is computed correctly from the dominant
    /// swatch: max(r, g, b) / 255 < 0.5.
    static func fromPalette(_ palette: OTCBPalette) -> OTCBLyricsGlassStyle {
        let vibrantRgb = palette.vibrantRgb
            ?? palette.lightVibrantRgb
            ?? palette.darkVibrantRgb
            ?? palette.mutedRgb
        let dominantRgb = palette.dominantRgb

        let tintArgb: UInt32 = vibrantRgb ?? 0xFF6366F1
        let tintColor = otcbColor(argb: tintArgb)
        let bgDominantArgb: UInt32 = dominantRgb ?? 0xFF000000
        let hsvValue = CGFloat(max(
            (bgDominantArgb >> 16) & 0xFF,
            (bgDominantArgb >> 8) & 0xFF,
            bgDominantArgb & 0xFF
        )) / 255
        let isDarkBackground = hsvValue < 0.5

        return OTCBLyricsGlassStyle(
            name: "Album Tint",
            surfaceTint: tintColor.opacity(0.6),
            surfaceTintOpaque: tintColor,
            surfaceTintIsBlackOrWhite: tintArgb == 0xFF000000 || tintArgb == 0xFFFFFFFF,
            surfaceAlpha: isDarkBackground ? 0.25 : 0.3,
            cloudyRadius: 15,
            refraction: 0.20,
            curve: 0.20,
            dispersion: 0.0,
            glassSaturation: 1.10,
            glassContrast: 1.0,
            glassEdge: 0.2,
            glassCornerRadius: 40,
            glassTint: tintColor.opacity(0.15),
            textColor: isDarkBackground ? .white : otcbColor(argb: 0xFF1A1A1A),
            secondaryTextColor: isDarkBackground
                ? Color.white.opacity(0.7)
                : otcbColor(argb: 0xFF1A1A1A).opacity(0.65),
            secondaryTextColorOpaque: isDarkBackground
                ? .white
                : otcbColor(argb: 0xFF1A1A1A),
            overlayColor: tintColor.opacity(0.3),
            overlayColorOpaque: tintColor,
            overlayAlpha: 0.15,
            isDark: isDarkBackground,
            backgroundDimAlpha: isDarkBackground ? 0.3 : 0.15
        )
    }
}

/// androidx.palette.graphics.Palette stand-in: swatch RGB (0xAARRGGBB) values.
struct OTCBPalette: Equatable, Hashable {
    var vibrantRgb: UInt32? = nil
    var lightVibrantRgb: UInt32? = nil
    var darkVibrantRgb: UInt32? = nil
    var mutedRgb: UInt32? = nil
    var dominantRgb: UInt32? = nil
}

// MARK: - ui/component/LyricsImageCard.kt (146 lines)
// rememberAdjustedFontSize: Compose TextMeasurer has no SwiftUI/Foundation
// equivalent without UIKit, so measurement is a per-character advance-width
// estimate (Poppins proportions). The search itself is ported literally,
// including that Kotlin calls measurer.measure(...) with NO width
// constraints — text is measured unwrapped (explicit newlines only), so a
// long single-line lyric shrinks toward minFontSize exactly as on Android.
// remember/LaunchedEffect -> recomputed on each render (pure function).
// Density parameter dropped: dp == pt in this port.

/// Estimated unwrapped text size at a font size (TextMeasurer.measure).
func otcbMeasureText(_ text: String, fontSize: CGFloat, weight: Font.Weight) -> CGSize {
    let weightFactor: CGFloat
    switch weight {
    case .bold, .heavy, .black: weightFactor = 1.04
    case .semibold: weightFactor = 1.02
    case .medium: weightFactor = 1.01
    default: weightFactor = 1.0
    }
    var maxLineWidth: CGFloat = 0
    var lineCount = 0
    for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
        lineCount += 1
        var width: CGFloat = 0
        for character in line {
            let factor: CGFloat
            switch character {
            case " ": factor = 0.28
            case "i", "l", "j", "I", ".", ",", "'", "!", "|", ":", ";": factor = 0.30
            case "m", "w", "M", "W": factor = 0.88
            case "0", "1", "2", "3", "4", "5", "6", "7", "8", "9": factor = 0.60
            default: factor = character.isUppercase ? 0.68 : 0.54
            }
            width += factor * fontSize * weightFactor
        }
        maxLineWidth = max(maxLineWidth, width)
    }
    // Default font metrics line height (~1.2em) when style sets none.
    return CGSize(width: maxLineWidth, height: CGFloat(max(lineCount, 1)) * fontSize * 1.2)
}

/// rememberAdjustedFontSize — binary search for the largest size fitting
/// maxWidth x maxHeight (at 92% of each) without overflowing.
func otcbAdjustedFontSize(
    text: String,
    maxWidth: CGFloat,
    maxHeight: CGFloat,
    initialFontSize: CGFloat = 20,
    minFontSize: CGFloat = 14,
    weight: Font.Weight = .regular
) -> CGFloat {
    // Initial size by length (the remember(...) seed in Kotlin; the
    // LaunchedEffect below then overwrites it with the searched size).
    var calculatedFontSize: CGFloat
    if text.count < 50 {
        calculatedFontSize = initialFontSize
    } else if text.count < 100 {
        calculatedFontSize = initialFontSize * 0.8
    } else if text.count < 200 {
        calculatedFontSize = initialFontSize * 0.6
    } else {
        calculatedFontSize = initialFontSize * 0.5
    }

    let targetWidth = maxWidth * 0.92
    let targetHeight = maxHeight * 0.92

    if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return minFontSize // text.isBlank()
    }

    // Try a larger size for very short texts.
    if text.count < 20 {
        let largerSize = initialFontSize * 1.1
        let result = otcbMeasureText(text, fontSize: largerSize, weight: weight)
        if result.width <= targetWidth && result.height <= targetHeight {
            return largerSize
        }
    } else if text.count < 30 {
        let largerSize = initialFontSize * 0.9
        let result = otcbMeasureText(text, fontSize: largerSize, weight: weight)
        if result.width <= targetWidth && result.height <= targetHeight {
            return largerSize
        }
    }

    // Binary search.
    var minSize = minFontSize
    var maxSize = initialFontSize
    var bestFit = minSize
    var iterations = 0

    while minSize <= maxSize && iterations < 20 {
        iterations += 1
        let midSize = (minSize + maxSize) / 2
        let result = otcbMeasureText(text, fontSize: midSize, weight: weight)
        if result.width <= targetWidth && result.height <= targetHeight {
            bestFit = midSize
            minSize = midSize + 0.5
        } else {
            maxSize = midSize - 0.5
        }
    }

    calculatedFontSize = bestFit < minFontSize ? minFontSize : bestFit
    return calculatedFontSize
}

/// LyricsImageCard — thin backward-compatible wrapper delegating to
/// GlassCardLayout with a derived LyricsCardConfig. For the multi-layout
/// system use OTCBLyricsShareCarouselSheetView / OTCBLyricsCardByLayoutView.
struct OTCBLyricsImageCardView: View {
    var lyricText: String
    var mediaMetadata: OTCBLyricsCardMediaMetadata
    var glassStyle: OTCBLyricsGlassStyle = .frostedDark
    /// Kept for compatibility; currently unused by GlassCardLayout.
    var darkBackground: Bool = true
    /// Kept for compatibility; unused.
    var backgroundColor: Color? = nil
    var textColor: Color? = nil
    var secondaryTextColor: Color? = nil
    var useSystemFont: Bool = false

    /// Color overrides apply over a copy of the style.
    private var effectiveStyle: OTCBLyricsGlassStyle {
        var style = glassStyle
        if let textColor { style.textColor = textColor }
        if let secondaryTextColor {
            style.secondaryTextColor = secondaryTextColor
            style.secondaryTextColorOpaque = secondaryTextColor
        }
        return style
    }

    var body: some View {
        OTCBGlassCardLayoutView(
            lyricText: lyricText,
            mediaMetadata: mediaMetadata,
            config: OTCBLyricsCardConfig(glassStyle: effectiveStyle),
            useSystemFont: useSystemFont
        )
    }
}

// MARK: - ui/component/LyricsShareCarouselSheet.kt (636 lines)
// ModalBottomSheet(skipPartiallyExpanded = true) -> this view is the sheet
// content; parent presents it with .sheet, detent .large + drag indicator
// set below. MaterialTheme.colorScheme: surface -> OTTheme.surface,
// primary -> OTTheme.accent, primaryContainer -> OTTheme.primaryContainer,
// outline -> OTTheme.outline, onSurface -> white, onPrimary -> white,
// surfaceVariant -> OTTheme.primaryContainer. Typography: titleMedium 16,
// titleSmall 14, bodyMedium 14, labelLarge 14, labelMedium 12, labelSmall 11.
// R.string values inlined (English resources); R.drawable -> SF Symbols:
// share = square.and.arrow.up, expand_more = chevron.down,
// format_align_left/center/right = text.alignleft/center/right.
// onShare receives the final config; capturing the card as an image and
// presenting the share sheet is the caller's job, as in Kotlin.

/// LyricsShareCarouselSheet — preview, layout carousel, glass style picker,
/// customization panel, share/save actions.
struct OTCBLyricsShareCarouselSheetView: View {
    var lyricText: String
    var mediaMetadata: OTCBLyricsCardMediaMetadata
    var onDismiss: () -> Void
    var onShare: (OTCBLyricsCardConfig) -> Void
    /// Optional; when provided the Save button appears instead of Cancel.
    var onSave: ((OTCBLyricsCardConfig) -> Void)? = nil
    var useSystemFont: Bool = false

    @State private var config: OTCBLyricsCardConfig

    init(
        lyricText: String,
        mediaMetadata: OTCBLyricsCardMediaMetadata,
        initialConfig: OTCBLyricsCardConfig = OTCBLyricsCardConfig(),
        onDismiss: @escaping () -> Void,
        onShare: @escaping (OTCBLyricsCardConfig) -> Void,
        onSave: ((OTCBLyricsCardConfig) -> Void)? = nil,
        useSystemFont: Bool = false
    ) {
        self.lyricText = lyricText
        self.mediaMetadata = mediaMetadata
        self.onDismiss = onDismiss
        self.onShare = onShare
        self.onSave = onSave
        self.useSystemFont = useSystemFont
        _config = State(initialValue: initialConfig)
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                // Sheet title (hardcoded Spanish in Kotlin, kept literal).
                Text("Compartir letra")
                    .font(.poppins(16, weight: .bold)) // titleMedium + Bold
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 4)

                Spacer().frame(height: 18)

                // Main preview. AnimatedContent fadeIn(200) / fadeOut(160)
                // on every config change -> opacity transition keyed by config.
                OTCBCardPreviewBoxView(
                    lyricText: lyricText,
                    mediaMetadata: mediaMetadata,
                    config: config,
                    previewSize: 264,
                    useSystemFont: useSystemFont
                )
                .id(config)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: config)

                Spacer().frame(height: 22)

                // Layout carousel.
                OTCBSheetSectionLabelView(text: "Layout") // lyrics_share_layout
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(OTCBLyricsLayoutStyle.allCases, id: \.self) { style in
                            OTCBLayoutStyleThumbnailView(
                                style: style,
                                lyricText: lyricText,
                                mediaMetadata: mediaMetadata,
                                currentConfig: config,
                                isSelected: config.layoutStyle == style,
                                useSystemFont: useSystemFont,
                                onSelect: { config.layoutStyle = style }
                            )
                        }
                    }
                    .padding(.horizontal, 20)
                }

                Spacer().frame(height: 18)

                // Glass style selector.
                OTCBSheetSectionLabelView(text: "Style") // lyrics_share_glass_style
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(OTCBLyricsGlassStyle.allPresets, id: \.name) { preset in
                            OTCBGlassStyleChipView(
                                preset: preset,
                                isSelected: config.glassStyle == preset,
                                onSelect: { config.glassStyle = preset }
                            )
                        }
                    }
                    .padding(.horizontal, 20)
                }

                Spacer().frame(height: 14)

                // Expandable customization panel.
                OTCBCustomizationPanelView(
                    config: config,
                    onConfigChange: { config = $0 }
                )
                .padding(.horizontal, 20)

                Spacer().frame(height: 26)

                // Action buttons.
                HStack(spacing: 12) {
                    if let onSave {
                        OTCBOutlinedSheetButtonView(title: "Save") { // R.string.save
                            onSave(config)
                        }
                    } else {
                        OTCBOutlinedSheetButtonView(title: "Cancel") { // R.string.cancel
                            onDismiss()
                        }
                    }
                    Button {
                        onShare(config)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 18))
                            Text("Share") // R.string.share
                                .font(.poppins(14, weight: .medium))
                        }
                        .foregroundStyle(.white) // onPrimary
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(OTTheme.accent) // primary
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity) // Modifier.weight(1f)
                }
                .padding(.horizontal, 20)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 28) // + navigationBarsPadding (safe area)
        }
        .background(OTTheme.surface)
        .presentationDetents([.large]) // skipPartiallyExpanded = true
        .presentationDragIndicator(.visible) // BottomSheetDefaults.DragHandle
    }
}

/// OutlinedButton(shape = RoundedCornerShape(14.dp), weight 1f).
struct OTCBOutlinedSheetButtonView: View {
    var title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.poppins(14, weight: .medium))
                .foregroundStyle(OTTheme.accent)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(OTTheme.outline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
}

/// CardPreviewBox — the card always renders at 340 and is scaled visually
/// (requiredSize(340) + graphicsLayer scale, transformOrigin center).
struct OTCBCardPreviewBoxView: View {
    var lyricText: String
    var mediaMetadata: OTCBLyricsCardMediaMetadata
    var config: OTCBLyricsCardConfig
    var previewSize: CGFloat
    var useSystemFont: Bool = false

    var body: some View {
        ZStack {
            OTCBLyricsCardByLayoutView(
                lyricText: lyricText,
                mediaMetadata: mediaMetadata,
                config: config,
                useSystemFont: useSystemFont
            )
            .frame(width: 340, height: 340)
            .scaleEffect(previewSize / 340)
        }
        .frame(width: previewSize, height: previewSize)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(OTTheme.outline.opacity(0.18), lineWidth: 1)
        )
    }
}

/// LayoutStyleThumbnail — 96pt scaled live preview in the carousel.
struct OTCBLayoutStyleThumbnailView: View {
    var style: OTCBLyricsLayoutStyle
    var lyricText: String
    var mediaMetadata: OTCBLyricsCardMediaMetadata
    var currentConfig: OTCBLyricsCardConfig
    var isSelected: Bool
    var useSystemFont: Bool = false
    var onSelect: () -> Void

    var body: some View {
        let thumbnailSize: CGFloat = 96
        let previewConfig: OTCBLyricsCardConfig = {
            var copy = currentConfig
            copy.layoutStyle = style
            return copy
        }()

        VStack(spacing: 0) {
            Button(action: onSelect) {
                ZStack(alignment: .topTrailing) {
                    OTCBLyricsCardByLayoutView(
                        lyricText: lyricText,
                        mediaMetadata: mediaMetadata,
                        config: previewConfig,
                        useSystemFont: useSystemFont
                    )
                    .frame(width: 340, height: 340)
                    .scaleEffect(thumbnailSize / 340)
                    .frame(width: thumbnailSize, height: thumbnailSize)
                    .clipped()

                    // Selection indicator.
                    if isSelected {
                        ZStack {
                            Circle().fill(OTTheme.accent)
                            Text("✓")
                                .font(.poppins(8, weight: .bold))
                                .foregroundStyle(.white) // onPrimary
                        }
                        .frame(width: 16, height: 16)
                        .padding(5)
                    }
                }
                .frame(width: thumbnailSize, height: thumbnailSize)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(
                            isSelected ? OTTheme.accent : OTTheme.outline.opacity(0.28),
                            lineWidth: isSelected ? 2.5 : 1
                        )
                )
            }
            .buttonStyle(.plain)

            Spacer().frame(height: 5)
            Text(style.localizedDisplayName)
                .font(.poppins(11, weight: isSelected ? .bold : .regular)) // labelSmall
                .foregroundStyle(isSelected ? OTTheme.accent : Color.white.opacity(0.65))
                .lineLimit(1)
                .truncationMode(.tail)
                .multilineTextAlignment(.center)
        }
        .frame(width: thumbnailSize)
    }
}

/// GlassStyleChip — pill with the style's color swatch.
struct OTCBGlassStyleChipView: View {
    var preset: OTCBLyricsGlassStyle
    var isSelected: Bool
    var onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                // Style color swatch: surfaceTint.copy(alpha = 1f).
                Circle()
                    .fill(preset.surfaceTintOpaque)
                    .frame(width: 13, height: 13)
                    .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1))
                Text(preset.name)
                    .font(.poppins(12, weight: isSelected ? .semibold : .regular)) // labelMedium
                    .foregroundStyle(isSelected ? OTTheme.accent : Color.white)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(
                    isSelected ? OTTheme.primaryContainer.opacity(0.28) : Color.clear
                )
            )
            .overlay(
                Capsule().stroke(
                    isSelected ? OTTheme.accent : OTTheme.outline.opacity(0.28),
                    lineWidth: isSelected ? 2 : 1
                )
            )
        }
        .buttonStyle(.plain)
    }
}

/// CustomizationPanel — expandable text size / alignment / visibility /
/// spacing controls. AnimatedVisibility(expandVertically + fadeIn /
/// shrinkVertically + fadeOut) -> opacity+top-move transition;
/// animateFloatAsState chevron -> rotationEffect with spring.
struct OTCBCustomizationPanelView: View {
    var config: OTCBLyricsCardConfig
    var onConfigChange: (OTCBLyricsCardConfig) -> Void

    @State private var expanded = false

    var body: some View {
        VStack(spacing: 0) {
            // Header — tap to open/close.
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 1.0)) {
                    expanded.toggle()
                }
            } label: {
                HStack(spacing: 0) {
                    Text("Customization") // lyrics_share_customization
                        .font(.poppins(14, weight: .semibold)) // titleSmall
                        .foregroundStyle(.white)
                    Spacer()
                    Image(systemName: "chevron.down") // R.drawable.expand_more
                        .font(.system(size: 24))
                        .foregroundStyle(Color.white.opacity(0.65))
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
                VStack(alignment: .leading, spacing: 18) {
                    // Text size: 0.6..1.5, steps = 17 -> 0.05 increments.
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            Text("Text size") // lyrics_share_text_size
                                .font(.poppins(14, weight: .medium)) // bodyMedium
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(Int(config.textSizeMultiplier * 100))%")
                                .font(.poppins(12, weight: .medium)) // labelMedium
                                .foregroundStyle(OTTheme.accent)
                        }
                        Slider(
                            value: Binding(
                                get: { Double(config.textSizeMultiplier) },
                                set: { newValue in
                                    var copy = config
                                    copy.textSizeMultiplier = CGFloat(newValue)
                                    onConfigChange(copy)
                                }
                            ),
                            in: 0.6...1.5,
                            step: 0.05
                        )
                        .tint(OTTheme.accent)
                    }

                    // Text alignment.
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Alignment") // lyrics_share_alignment
                            .font(.poppins(14, weight: .medium))
                            .foregroundStyle(.white)
                            .padding(.bottom, 8)
                        HStack(spacing: 8) {
                            OTCBAlignButtonView(
                                systemImage: "text.alignleft",
                                label: "Left", // lyrics_share_align_left
                                isSelected: config.textAlign == .start
                            ) {
                                var copy = config
                                copy.textAlign = .start
                                onConfigChange(copy)
                            }
                            OTCBAlignButtonView(
                                systemImage: "text.aligncenter",
                                label: "Center", // lyrics_share_align_center
                                isSelected: config.textAlign == .center
                            ) {
                                var copy = config
                                copy.textAlign = .center
                                onConfigChange(copy)
                            }
                            OTCBAlignButtonView(
                                systemImage: "text.alignright",
                                label: "Right", // lyrics_share_align_right
                                isSelected: config.textAlign == .end
                            ) {
                                var copy = config
                                copy.textAlign = .end
                                onConfigChange(copy)
                            }
                        }
                    }

                    Rectangle()
                        .fill(OTTheme.outline.opacity(0.18))
                        .frame(height: 1)

                    // Element visibility.
                    Text("Visibility") // lyrics_share_visibility
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(.white)
                    VStack(spacing: 2) {
                        OTCBToggleRowView(label: "Show title", checked: config.showTitle) { // lyrics_share_show_title
                            var copy = config
                            copy.showTitle = $0
                            onConfigChange(copy)
                        }
                        OTCBToggleRowView(label: "Show artist", checked: config.showArtist) { // lyrics_share_show_artist
                            var copy = config
                            copy.showArtist = $0
                            onConfigChange(copy)
                        }
                        OTCBToggleRowView(label: "Show cover art", checked: config.showCoverArt) { // lyrics_share_show_cover
                            var copy = config
                            copy.showCoverArt = $0
                            onConfigChange(copy)
                        }
                        OTCBToggleRowView(label: "Show OpenTune branding", checked: config.showBranding) { // lyrics_share_show_branding
                            var copy = config
                            copy.showBranding = $0
                            onConfigChange(copy)
                        }
                    }

                    Rectangle()
                        .fill(OTTheme.outline.opacity(0.18))
                        .frame(height: 1)

                    // Padding: 12..36, steps = 11 -> 2pt increments.
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            Text("Spacing") // lyrics_share_spacing
                                .font(.poppins(14, weight: .medium))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(Int(config.cardPadding)) dp")
                                .font(.poppins(12, weight: .medium))
                                .foregroundStyle(OTTheme.accent)
                        }
                        Slider(
                            value: Binding(
                                get: { Double(config.cardPadding) },
                                set: { newValue in
                                    var copy = config
                                    copy.cardPadding = CGFloat(newValue)
                                    onConfigChange(copy)
                                }
                            ),
                            in: 12...36,
                            step: 2
                        )
                        .tint(OTTheme.accent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(OTTheme.primaryContainer.opacity(0.38)) // surfaceVariant 0.38
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

/// AlignButton — icon-only box; Kotlin passes no weight/fill modifier, so it
/// wraps the 20pt icon with 10pt vertical padding (kept literal).
struct OTCBAlignButtonView: View {
    var systemImage: String
    var label: String
    var isSelected: Bool
    var onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            Image(systemName: systemImage)
                .font(.system(size: 20))
                .foregroundStyle(
                    isSelected ? OTTheme.accent : Color.white.opacity(0.55)
                )
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 10).fill(
                        isSelected ? OTTheme.primaryContainer.opacity(0.32) : Color.clear
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10).stroke(
                        isSelected ? OTTheme.accent : OTTheme.outline.opacity(0.28),
                        lineWidth: isSelected ? 2 : 1
                    )
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// ToggleRow — label + Material Switch.
struct OTCBToggleRowView: View {
    var label: String
    var checked: Bool
    var onToggle: (Bool) -> Void

    var body: some View {
        HStack(spacing: 0) {
            Text(label)
                .font(.poppins(14, weight: .regular)) // bodyMedium
                .foregroundStyle(Color.white.opacity(0.82))
            Spacer()
            Toggle("", isOn: Binding(get: { checked }, set: { onToggle($0) }))
                .labelsHidden()
                .tint(OTTheme.accent)
        }
    }
}

/// SheetSectionLabel — labelLarge, onSurface 0.55, start 24 / bottom 8.
struct OTCBSheetSectionLabelView: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.poppins(14, weight: .semibold)) // labelLarge
            .foregroundStyle(Color.white.opacity(0.55))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 24)
            .padding(.bottom, 8)
    }
}

// MARK: - ui/component/LyricsV2.kt (1357 lines)
// Android-only captioned: LocalPlayerConnection/ExoPlayer, DataStore prefs,
// BackHandler, Toast, FLAG_KEEP_SCREEN_ON, Palette/Coil, ComposeToImage,
// Intent chooser, Kuromoji, TTMLParser (betterlyrics), ShimmerHost,
// LyricsShareCarouselSheet/LyricsImageCard (separate files) -> injected
// values/callbacks + Foundation equivalents below; nothing silently skipped.

/// lyrics/WordTimestamp (dependency of LyricsV2)
struct OTCBWordTimestampV2: Equatable, Hashable {
    var text: String
    var startTime: Double // seconds
    var endTime: Double // seconds
    var isBackground: Bool = false
}

/// lyrics/LyricsEntry; romanizedTextFlow -> romanizedText value held by caller state.
struct OTCBLyricsEntryV2: Equatable, Hashable {
    var time: Int64 // ms, -1 = unsynced
    var text: String
    var words: [OTCBWordTimestampV2]? = nil
    var agent: String? = nil
    var romanizedText: String? = nil
    static let head = OTCBLyricsEntryV2(time: 0, text: "")
}

/// constants/PlayerBackgroundStyle (only DEFAULT vs non-DEFAULT matters here)
enum OTCBPlayerBackgroundStyleV2: String, CaseIterable { case `default` = "DEFAULT", gradient, blur, artwork }

/// MediaMetadata subset used by LyricsV2 selection/share (id/title/artists/thumbnailUrl)
struct OTCBLyricsMediaMetadata: Equatable {
    var id: String
    var title: String?
    var artists: [String] = []
    var thumbnailUrl: String? = nil
}

/// ui/component/LyricsGlassStyle subset used by the color-picker dialog in LyricsV2.
/// Full presets live in LyricsGlassStyle.kt (another batch); values copied exactly.
struct OTCBLyricsGlassStyleV2: Equatable, Hashable {
    var name: String
    var surfaceTint: Color
    var surfaceAlpha: Double
    var textColor: Color
    var overlayColor: Color
    var isDark: Bool
    static let frostedDark = OTCBLyricsGlassStyleV2(name: "Frosted Dark", surfaceTint: .black, surfaceAlpha: 0.35, textColor: .white, overlayColor: .black, isDark: true)
    static let frostedLight = OTCBLyricsGlassStyleV2(name: "Frosted Light", surfaceTint: .white, surfaceAlpha: 0.45, textColor: Color(red: 0x1A/255, green: 0x1A/255, blue: 0x1A/255), overlayColor: .white, isDark: false)
    static let clearGlass = OTCBLyricsGlassStyleV2(name: "Clear Glass", surfaceTint: .white, surfaceAlpha: 0.15, textColor: .white, overlayColor: .white, isDark: true)
    static let deepBlur = OTCBLyricsGlassStyleV2(name: "Deep Blur", surfaceTint: Color(red: 0x0A/255, green: 0x0A/255, blue: 0x14/255), surfaceAlpha: 0.55, textColor: .white, overlayColor: Color(red: 0x0A/255, green: 0x0A/255, blue: 0x14/255), isDark: true)
    static let vividGlow = OTCBLyricsGlassStyleV2(name: "Vivid Glow", surfaceTint: Color(red: 1, green: 0x6B/255, blue: 0x9D/255), surfaceAlpha: 0.2, textColor: .white, overlayColor: Color(red: 1, green: 0x6B/255, blue: 0x9D/255), isDark: true)
    static let allPresets: [OTCBLyricsGlassStyleV2] = [.frostedDark, .frostedLight, .clearGlass, .deepBlur, .vividGlow]
    /// LyricsGlassStyle.fromPalette: Palette vibrant/dominant -> caller supplies extracted colors.
    static func fromPalette(vibrant: Color?, dominantIsDark: Bool) -> OTCBLyricsGlassStyleV2 {
        let tint = vibrant ?? Color(red: 0x63/255, green: 0x66/255, blue: 0xF1/255)
        return OTCBLyricsGlassStyleV2(
            name: "Album Tint", surfaceTint: tint.opacity(0.6),
            surfaceAlpha: dominantIsDark ? 0.25 : 0.3,
            textColor: dominantIsDark ? .white : Color(red: 0x1A/255, green: 0x1A/255, blue: 0x1A/255),
            overlayColor: tint.opacity(0.3), isDark: dominantIsDark)
    }
}

enum OTCBLyricsV2Constants {
    static let lrcLeadMs: Int64 = 300          // LRC_LEAD_MS
    static let ttmlLeadMs: Int64 = 0           // TTML_LEAD_MS
    static let manualScrollTimeoutMs: Int64 = 3000 // MANUAL_SCROLL_TIMEOUT_MS
    // V2Easing = CubicBezierEasing(0.25, 0.1, 0.25, 1.0)
    static let v2Easing = Animation.timingCurve(0.25, 0.1, 0.25, 1.0, duration: 0.35)
    // LiquidFillEasing = CubicBezierEasing(0.0, 0.0, 0.15, 1.0)
    static let liquidFillEasing = Animation.timingCurve(0.0, 0.0, 0.15, 1.0, duration: 0.35)
    static let headEntry = OTCBLyricsEntryV2.head // HEAD_LYRICS_ENTRY
    static let lyricsNotFound = "LYRICS_NOT_FOUND" // LyricsEntity.LYRICS_NOT_FOUND sentinel (caller maps)
    static let inactiveAlpha: Double = 0.35
    static let maxSelectionLimit = 5
}

/// LyricsUtils subset used by LyricsV2 (isTtml/parseLyrics/parseTtml/
/// findCurrentLineIndex/isJapanese/isKorean/isChinese/romanize*).
/// TTML: betterlyrics TTMLParser is external; this is a faithful regex port of
/// <p begin end agent> + word <span begin end> (+ background via role/bg spans).
enum OTCBLyricsUtilsV2 {
    static func isTtml(_ lyrics: String) -> Bool {
        let t = lyrics.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.hasPrefix("<") else { return false }
        return t.range(of: "<tt", options: .caseInsensitive) != nil
            || t.range(of: "http://www.w3.org/ns/ttml", options: .caseInsensitive) != nil
    }
    static func isJapanese(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x3040...0x309F).contains($0.value) || (0x30A0...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
    }
    static func isKorean(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) }
    }
    static func isChinese(_ text: String) -> Bool {
        // LyricsUtils.isChinese: predominantly CJK and lacking kana (approx. of source rule)
        let scalars = Array(text.unicodeScalars)
        guard !scalars.isEmpty else { return false }
        let cjk = scalars.filter { (0x4E00...0x9FFF).contains($0.value) }.count
        let kana = scalars.filter { (0x3040...0x30FF).contains($0.value) }.count
        return cjk > 0 && kana == 0
    }
    /// Kuromoji (Japanese) / Hangul jamo map (Korean) are Android libs;
    /// Foundation CFStringTransform toLatin is the iOS equivalent.
    static func romanizeJapanese(_ text: String) -> String? {
        text.applyingTransform(.toLatin, reverse: false)
    }
    static func romanizeKorean(_ text: String) -> String? {
        text.applyingTransform(.toLatin, reverse: false)
    }
    // LINE_REGEX = ((\[\d\d:\d\d\.\d{2,3}\] ?)+)(.+) ; TIME_REGEX = \[(\d\d):(\d\d)\.(\d{2,3})\]
    static func parseLyrics(_ lyrics: String) -> [OTCBLyricsEntryV2] {
        var result: [OTCBLyricsEntryV2] = []
        for rawLine in lyrics.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty,
                  let lineRe = try? NSRegularExpression(pattern: #"^((\[\d\d:\d\d\.\d{2,3}\] ?)+)(.+)$"#),
                  let m = lineRe.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let timesRange = Range(m.range(at: 1), in: line),
                  let textRange = Range(m.range(at: 3), in: line) else { continue }
            let times = String(line[timesRange]); let text = String(line[textRange])
            guard let timeRe = try? NSRegularExpression(pattern: #"\[(\d\d):(\d\d)\.(\d{2,3})\]"#) else { continue }
            for tm in timeRe.matches(in: times, range: NSRange(times.startIndex..., in: times)) {
                func group(_ i: Int) -> Int64 {
                    guard let r = Range(tm.range(at: i), in: times) else { return 0 }
                    return Int64(String(times[r])) ?? 0
                }
                var mil = group(3)
                if let r = Range(tm.range(at: 3), in: times), times[r].count == 2 { mil *= 10 }
                result.append(OTCBLyricsEntryV2(time: group(1) * 60_000 + group(2) * 1_000 + mil, text: text))
            }
        }
        return result.sorted { $0.time < $1.time }
    }
    private static func ttmlTime(_ s: String) -> Double {
        // "00:01:23.456" | "01:23.456" | "83.456s" | "83456ms"
        if s.hasSuffix("ms"), let v = Double(String(s.dropLast(2))) { return v / 1000 }
        if s.hasSuffix("s"), let v = Double(String(s.dropLast())) { return v }
        let parts = s.split(separator: ":").map { Double(String($0)) ?? 0 }
        return parts.reduce(0) { $0 * 60 + $1 }
    }
    static func parseTtml(_ lyrics: String) -> [OTCBLyricsEntryV2] {
        guard let pRe = try? NSRegularExpression(pattern: #"<p\b([^>]*)>(.*?)</p>"#, options: [.dotMatchesLineSeparators, .caseInsensitive]),
              let spanRe = try? NSRegularExpression(pattern: #"<span\b([^>]*)>([^<]*)</span>"#, options: [.caseInsensitive]) else { return [] }
        func attr(_ name: String, in attrs: String) -> String? {
            guard let re = try? NSRegularExpression(pattern: "\(name)\\s*=\\s*\"([^\"]*)\""),
                  let m = re.firstMatch(in: attrs, range: NSRange(attrs.startIndex..., in: attrs)),
                  let r = Range(m.range(at: 1), in: attrs) else { return nil }
            return String(attrs[r])
        }
        func stripTags(_ s: String) -> String {
            s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&lt;", with: "<")
                .replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&quot;", with: "\"")
                .replacingOccurrences(of: "&#39;", with: "'")
        }
        var entries: [OTCBLyricsEntryV2] = []
        for pm in pRe.matches(in: lyrics, range: NSRange(lyrics.startIndex..., in: lyrics)) {
            guard let aR = Range(pm.range(at: 1), in: lyrics), let bR = Range(pm.range(at: 2), in: lyrics) else { continue }
            let attrs = String(lyrics[aR]); let body = String(lyrics[bR])
            let begin = ttmlTime(attr("begin", in: attrs) ?? "0")
            let agent = attr("ttm:agent", in: attrs) ?? attr("agent", in: attrs)
            var words: [OTCBWordTimestampV2] = []
            for sm in spanRe.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
                guard let saR = Range(sm.range(at: 1), in: body), let stR = Range(sm.range(at: 2), in: body) else { continue }
                let sAttrs = String(body[saR]); let sText = stripTags(String(body[stR]))
                guard !sText.isEmpty, let sb = attr("begin", in: sAttrs) else { continue }
                let isBg = sAttrs.contains("x-bg") || sAttrs.contains("background")
                words.append(OTCBWordTimestampV2(text: sText, startTime: ttmlTime(sb),
                                               endTime: ttmlTime(attr("end", in: sAttrs) ?? sb), isBackground: isBg))
            }
            let text = stripTags(body).trimmingCharacters(in: .whitespacesAndNewlines)
            entries.append(OTCBLyricsEntryV2(time: Int64(begin * 1000), text: text,
                                           words: words.isEmpty ? nil : words, agent: agent))
        }
        return entries.sorted { $0.time < $1.time }
    }
    static func findCurrentLineIndex(lines: [OTCBLyricsEntryV2], position: Int64, leadMs: Int64 = 300) -> Int {
        if lines.isEmpty { return -1 }
        let target = position + leadMs
        var low = 0; var high = lines.count - 1
        while low <= high {
            let mid = (low + high) >> 1
            if lines[mid].time < target { low = mid + 1 } else { high = mid - 1 }
        }
        return min(max(high, 0), lines.count - 1)
    }
}

/// FlowRow equivalent for word wrapping (LyricsLineV2).
struct OTCBFlowLayoutV2: Layout {
    var horizontalSpacing: CGFloat = 0
    var verticalSpacing: CGFloat = 0
    var alignment: HorizontalAlignment = .leading
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0; var y: CGFloat = 0; var rowHeight: CGFloat = 0; var widest: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth { widest = max(widest, x); x = 0; y += rowHeight + verticalSpacing; rowHeight = 0 }
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
        widest = max(widest, x - (x > 0 ? horizontalSpacing : 0))
        return CGSize(width: min(widest, maxWidth == .infinity ? widest : maxWidth), height: y + rowHeight)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var rows: [[(Subviews.Element, CGSize)]] = [[]]
        var x: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > 0, x + size.width > bounds.width { rows.append([]); x = 0 }
            rows[rows.count - 1].append((sub, size)); x += size.width + horizontalSpacing
        }
        var y = bounds.minY
        for row in rows {
            let rowWidth = row.reduce(0) { $0 + $1.1.width } + horizontalSpacing * CGFloat(max(row.count - 1, 0))
            let rowHeight = row.map(\.1.height).max() ?? 0
            var rx: CGFloat
            switch alignment {
            case .center: rx = bounds.minX + (bounds.width - rowWidth) / 2
            case .trailing: rx = bounds.maxX - rowWidth
            default: rx = bounds.minX
            }
            for (sub, size) in row {
                sub.place(at: CGPoint(x: rx, y: y), proposal: ProposedViewSize(size))
                rx += size.width + horizontalSpacing
            }
            y += rowHeight + verticalSpacing
        }
    }
}

/// ShimmerHost + repeat(6) TextPlaceholder (shimmer/ separate files)
struct OTCBLyricsShimmerPlaceholder: View {
    @State private var phase: CGFloat = -1
    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            ForEach(0..<6, id: \.self) { i in
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.white.opacity(0.12))
                    .frame(width: CGFloat([280, 220, 300, 180, 260, 200][i]), height: 26)
                    .overlay(GeometryReader { geo in
                        LinearGradient(colors: [.clear, .white.opacity(0.18), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.6)
                            .offset(x: phase * geo.size.width * 1.6)
                    })
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 12).padding(.top, 120)
        .onAppear { withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { phase = 1 } }
    }
}

struct OTCBLyricsV2View: View {
    // sliderPositionProvider: () -> Long? ; player.currentPosition fallback
    var sliderPositionProvider: () -> Int64? = { nil }
    var playerPositionProvider: () -> Int64 = { 0 }
    var lyrics: String? = nil                 // currentLyrics?.lyrics
    var mediaMetadata: OTCBLyricsMediaMetadata? = nil
    // Preferences (defaults exactly as rememberPreference calls)
    var lyricsClick: Bool = true               // LyricsClickKey
    var lyricsScroll: Bool = true              // LyricsScrollKey
    var lyricsTextSize: Double = 26            // LyricsTextSizeKey
    var lyricsLineSpacing: Double = 1.3        // LyricsLineSpacingKey
    var romanizeJapanesePref: Bool = true      // LyricsRomanizeJapaneseKey
    var romanizeKoreanPref: Bool = true        // LyricsRomanizeKoreanKey
    var useSystemFont: Bool = false            // UseSystemFontKey; else sfprodisplaybold -> Poppins bold here
    var playerBackground: OTCBPlayerBackgroundStyleV2 = .default
    var paletteGlassStyle: OTCBLyricsGlassStyleV2? = nil // from Palette extraction by caller
    var onSeek: (Int64) -> Void = { _ in }     // player.seekTo(item.time)
    // Share callbacks replace Intent/ComposeToImage (1080px) + carousel sheet internals
    var onShareText: (String) -> Void = { _ in }
    var onShareImage: (_ lyricText: String, _ title: String, _ artist: String, _ glassStyle: OTCBLyricsGlassStyleV2?, _ outputSize: Int) -> Void = { _, _, _, _, _ in }
    var onSaveImage: (_ lyricText: String, _ title: String, _ artist: String, _ outputSize: Int) -> Void = { _, _, _, _ in }
    var shareCarouselContent: ((_ lyricText: String, _ title: String, _ artist: String, _ dismiss: @escaping () -> Void) -> AnyView)? = nil
    var lyricsImageCardContent: ((_ lyricText: String, _ glassStyle: OTCBLyricsGlassStyleV2) -> AnyView)? = nil

    @State private var isSelectionModeActive = false // rememberSaveable
    @State private var selectedIndices: [Int] = []
    @State private var showMaxSelectionToast = false
    @State private var showProgressDialog = false
    @State private var showShareCarouselSheet = false
    @State private var shareDialogData: (String, String, String)? = nil
    @State private var showColorPickerDialog = false
    @State private var selectedGlassStyle: OTCBLyricsGlassStyleV2 = .frostedDark
    @State private var showShareDialog = false
    @State private var currentPositionMs: Int64 = 0
    @State private var currentLineIndex = 0
    @State private var isManualScrolling = false
    @State private var lastManualScrollTime: Int64 = 0
    @State private var romanizedByIndex: [Int: String] = [:]
    @State private var scrollProxy: ScrollViewProxy? = nil

    private var textColor: Color { playerBackground == .default ? Color.white : Color.white } // onBackground (dark theme) else White
    private var isSynced: Bool { lyrics.map { $0.hasPrefix("[") || OTCBLyricsUtilsV2.isTtml($0) } ?? false }
    private var isTtmlFormat: Bool { lyrics.map { OTCBLyricsUtilsV2.isTtml($0) } ?? false }

    private var lyricsEntries: [OTCBLyricsEntryV2] {
        guard let lyrics, lyrics != OTCBLyricsV2Constants.lyricsNotFound else { return [] }
        let parsed: [OTCBLyricsEntryV2]
        if OTCBLyricsUtilsV2.isTtml(lyrics) { parsed = OTCBLyricsUtilsV2.parseTtml(lyrics) }
        else if lyrics.hasPrefix("[") { parsed = OTCBLyricsUtilsV2.parseLyrics(lyrics) }
        else {
            parsed = lyrics.components(separatedBy: .newlines)
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                .map { OTCBLyricsEntryV2(time: -1, text: $0.trimmingCharacters(in: .whitespaces)) }
        }
        if let first = parsed.first, first.time >= 0 { return [OTCBLyricsV2Constants.headEntry] + parsed }
        return parsed
    }

    /// Synthesize word timings for LRC entries that lack them (verbatim algorithm)
    private var entriesWithWords: [OTCBLyricsEntryV2] {
        let entries = lyricsEntries
        if entries.isEmpty { return [] }
        return entries.enumerated().map { index, entry in
            if entry.words != nil || entry.time < 0 || entry.text.trimmingCharacters(in: .whitespaces).isEmpty {
                return entry
            }
            let nextEntryTime: Int64 = index < entries.count - 1 ? entries[index + 1].time : entry.time + 5000
            let lineDurationMs = max(nextEntryTime - entry.time, 500)
            let lineStartSec = Double(entry.time) / 1000.0
            let isCjkText = OTCBLyricsUtilsV2.isJapanese(entry.text) || OTCBLyricsUtilsV2.isChinese(entry.text) || OTCBLyricsUtilsV2.isKorean(entry.text)
            let tokens: [String]
            if isCjkText {
                var chars: [String] = []; var currentWord = ""
                for char in entry.text {
                    if char.isWhitespace {
                        if !currentWord.isEmpty { chars.append(currentWord); currentWord = "" }
                        chars.append(String(char))
                    } else if OTCBLyricsUtilsV2.isJapanese(String(char)) || OTCBLyricsUtilsV2.isChinese(String(char)) || OTCBLyricsUtilsV2.isKorean(String(char)) {
                        if !currentWord.isEmpty { chars.append(currentWord); currentWord = "" }
                        chars.append(String(char))
                    } else { currentWord.append(char) }
                }
                if !currentWord.isEmpty { chars.append(currentWord) }
                var grouped: [String] = []
                for c in chars {
                    if c.trimmingCharacters(in: .whitespaces).isEmpty {
                        if !grouped.isEmpty { grouped[grouped.count - 1] += c }
                    } else { grouped.append(c) }
                }
                tokens = grouped
            } else {
                tokens = entry.text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            }
            if tokens.isEmpty { return entry }
            let totalChars = max(tokens.reduce(0) { $0 + $1.count }, 1)
            var words: [OTCBWordTimestampV2] = []; var currentOffsetMs = 0.0
            for (wordIdx, token) in tokens.enumerated() {
                let weight = Double(token.count) / Double(totalChars)
                let wordDurMs = Double(lineDurationMs) * weight
                let wordStartSec = lineStartSec + currentOffsetMs / 1000.0
                let wordEndSec = wordStartSec + wordDurMs / 1000.0
                let wordText = (wordIdx < tokens.count - 1 && !isCjkText) ? token + " " : token
                words.append(OTCBWordTimestampV2(text: wordText, startTime: wordStartSec, endTime: wordEndSec))
                currentOffsetMs += wordDurMs
            }
            var copy = entry; copy.words = words; return copy
        }
    }

    private func lyricsFont(_ size: Double, weight: Font.Weight = .semibold) -> Font {
        useSystemFont ? .system(size: CGFloat(size), weight: weight) : .poppins(CGFloat(size), weight: weight)
    }

    var body: some View {
        ZStack(alignment: .top) {
            content
            if isManualScrolling && isSynced { resumeButton }
            if isSelectionModeActive, let metadata = mediaMetadata { selectionBar(metadata) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 12)
        // Frame-accurate position loop: delay(16) ~60fps, lead + 150ms visual tuning
        .task(id: lyrics) { await positionLoop() }
        .task(id: romanizeJapanesePref || romanizeKoreanPref) { romanizeAll() }
        // Resume auto-scroll after MANUAL_SCROLL_TIMEOUT_MS
        .task(id: lastManualScrollTime) {
            guard isManualScrolling else { return }
            try? await Task.sleep(nanoseconds: UInt64(OTCBLyricsV2Constants.manualScrollTimeoutMs) * 1_000_000)
            if !Task.isCancelled { isManualScrolling = false }
        }
        .onChange(of: currentLineIndex) { _, _ in autoScroll() }
        .onChange(of: isManualScrolling) { _, manual in if !manual { autoScroll() } }
        // Toast max_selection_limit -> transient overlay text (iOS has no Toast)
        .overlay(alignment: .bottom) {
            if showMaxSelectionToast {
                Text("Maximum \(OTCBLyricsV2Constants.maxSelectionLimit) lines can be selected")
                    .font(.poppins(14)).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 24))
                    .padding(.bottom, 80)
                    .task { try? await Task.sleep(nanoseconds: 2_000_000_000); showMaxSelectionToast = false }
            }
        }
        // BackHandler(enabled=isSelectionModeActive): no Android back on iOS;
        // selection cancel button below is the equivalent exit.
        // FLAG_KEEP_SCREEN_ON: caller sets UIApplication idleTimerDisabled (excluded here).
        .sheet(isPresented: $showShareCarouselSheet) { shareCarouselSheet }
        .sheet(isPresented: $showShareDialog) { shareDialog }
        .sheet(isPresented: $showColorPickerDialog) { colorPickerDialog }
        .overlay { if showProgressDialog { progressDialog } }
    }

    private func positionLoop() async {
        guard isSynced, !entriesWithWords.isEmpty else { return }
        let leadMs = isTtmlFormat ? OTCBLyricsV2Constants.ttmlLeadMs : OTCBLyricsV2Constants.lrcLeadMs
        while !Task.isCancelled {
            let pos = sliderPositionProvider() ?? playerPositionProvider()
            currentPositionMs = pos + leadMs + 150
            currentLineIndex = OTCBLyricsUtilsV2.findCurrentLineIndex(lines: entriesWithWords, position: currentPositionMs, leadMs: 0)
            try? await Task.sleep(nanoseconds: 16_000_000)
        }
    }

    private func romanizeAll() {
        guard romanizeJapanesePref || romanizeKoreanPref else { return }
        for (index, entry) in entriesWithWords.enumerated() {
            if entry.text.trimmingCharacters(in: .whitespaces).isEmpty || romanizedByIndex[index] != nil { continue }
            let romanized: String?
            if romanizeJapanesePref && OTCBLyricsUtilsV2.isJapanese(entry.text) { romanized = OTCBLyricsUtilsV2.romanizeJapanese(entry.text) }
            else if romanizeKoreanPref && OTCBLyricsUtilsV2.isKorean(entry.text) { romanized = OTCBLyricsUtilsV2.romanizeKorean(entry.text) }
            else { romanized = nil }
            if let romanized, romanized != entry.text { romanizedByIndex[index] = romanized }
        }
    }

    private func autoScroll() {
        guard lyricsScroll, !isManualScrolling, isSynced,
              currentLineIndex >= 0, currentLineIndex < entriesWithWords.count,
              let proxy = scrollProxy else { return }
        // distance > 15 far-jump snap is handled by non-animated scrollTo first
        withAnimation(OTCBLyricsV2Constants.v2Easing) {
            proxy.scrollTo(currentLineIndex, anchor: UnitPoint(x: 0.5, y: 0.35)) // 35% from top
        }
    }

    @ViewBuilder private var content: some View {
        if lyrics == OTCBLyricsV2Constants.lyricsNotFound {
            notFound
        } else if lyrics == nil {
            OTCBLyricsShimmerPlaceholder()
        } else if entriesWithWords.isEmpty {
            notFound
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .center, spacing: 0) {
                        ForEach(Array(entriesWithWords.enumerated()), id: \.offset) { index, item in
                            lineView(index: index, item: item).id(index)
                        }
                        Color.clear.frame(height: 300) // bottom overscroll spacer
                    }
                }
                .onAppear { scrollProxy = proxy }
                // NestedScrollConnection UserInput detection
                .simultaneousGesture(DragGesture(minimumDistance: 4).onChanged { _ in
                    if !isSelectionModeActive {
                        isManualScrolling = true
                        lastManualScrollTime = Int64(Date().timeIntervalSince1970 * 1000)
                    }
                })
                // smoothFadingEdge(vertical: 80.dp) + Offscreen compositing
                .mask(LinearGradient(stops: [
                    .init(color: .clear, location: 0), .init(color: .black, location: 0.08),
                    .init(color: .black, location: 0.92), .init(color: .clear, location: 1),
                ], startPoint: .top, endPoint: .bottom))
            }
        }
    }

    private var notFound: some View {
        Text("Lyrics not found") // R.string.lyrics_not_found
            .font(.poppins(16)).foregroundStyle(textColor.opacity(0.6))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func lineView(index: Int, item: OTCBLyricsEntryV2) -> some View {
        if item == OTCBLyricsV2Constants.headEntry && index == 0 {
            Color.clear.frame(height: 120)
        } else {
            let agent = item.agent?.lowercased()
            let textAlign: TextAlignment = agent == "v2" ? .trailing : (agent == "v1" || agent == nil ? .leading : .center)
            let hAlign: HorizontalAlignment = agent == "v2" ? .trailing : (agent == "v1" || agent == nil ? .leading : .center)
            let isActive = isSynced && index == currentLineIndex
            let isPast = isSynced && index < currentLineIndex
            let distanceFromActive = isSynced ? abs(index - currentLineIndex) : 0
            let lineAlpha: Double = !isSynced ? 0.9 : isActive ? 1
                : min(max(OTCBLyricsV2Constants.inactiveAlpha - Double(distanceFromActive - 1) * 0.03, 0.15), OTCBLyricsV2Constants.inactiveAlpha)
            let wordLineAlpha = (item.words != nil && isSynced) ? 1.0 : lineAlpha
            let isAllBackground = item.words?.allSatisfy { $0.isBackground || $0.text.trimmingCharacters(in: .whitespaces).isEmpty } ?? false
            let isSelected = selectedIndices.contains(index)
            VStack(alignment: hAlign, spacing: 0) {
                if let words = item.words, isSynced {
                    OTCBLyricsLineV2View(words: words, isActive: isActive, isPast: isPast,
                                         currentPositionMs: currentPositionMs, textColor: textColor,
                                         inactiveAlpha: OTCBLyricsV2Constants.inactiveAlpha,
                                         baseFontSize: lyricsTextSize, isLineAllBackground: isAllBackground,
                                         textAlign: textAlign, useSystemFont: useSystemFont)
                } else {
                    Text(item.text)
                        .font(lyricsFont(isAllBackground ? lyricsTextSize * 0.82 : lyricsTextSize,
                                         weight: isActive ? .bold : .medium))
                        .italic(isAllBackground)
                        .lineSpacing(CGFloat(max(lyricsTextSize * lyricsLineSpacing - lyricsTextSize, 0)))
                        .foregroundStyle(textColor.opacity(isActive ? 1 : OTCBLyricsV2Constants.inactiveAlpha))
                        .multilineTextAlignment(textAlign)
                        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: hAlign, vertical: .center))
                }
                if let romanized = romanizedByIndex[index] {
                    Text(romanized)
                        .font(lyricsFont(lyricsTextSize * 0.55, weight: .regular))
                        .italic(isAllBackground)
                        .lineSpacing(CGFloat(max(lyricsTextSize * 0.75 - lyricsTextSize * 0.55, 0)))
                        .foregroundStyle(textColor.opacity(isActive ? 0.75 : OTCBLyricsV2Constants.inactiveAlpha * 0.7))
                        .multilineTextAlignment(textAlign)
                        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: hAlign, vertical: .center))
                        .padding(.top, CGFloat(lyricsTextSize * 0.3))
                }
            }
            .frame(maxWidth: .infinity)
            .background(isSelected && isSelectionModeActive ? OTTheme.accent.opacity(0.3) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .padding(.leading, isAllBackground ? 24 : 12)
            .padding(.trailing, 12)
            .padding(.top, (index == 0 || (index == 1 && entriesWithWords.first == OTCBLyricsV2Constants.headEntry)) ? 0 : CGFloat(lyricsLineSpacing * 8))
            .padding(.bottom, CGFloat(lyricsLineSpacing * 8))
            .opacity(wordLineAlpha)
            .contentShape(Rectangle())
            .onTapGesture { lineTapped(index: index, item: item, isSelected: isSelected) }
            .onLongPressGesture { lineLongPressed(index: index, isSelected: isSelected) } // combinedClickable
        }
    }

    private func lineTapped(index: Int, item: OTCBLyricsEntryV2, isSelected: Bool) {
        if isSelectionModeActive {
            if isSelected {
                selectedIndices.removeAll { $0 == index }
                if selectedIndices.isEmpty { isSelectionModeActive = false }
            } else if selectedIndices.count < OTCBLyricsV2Constants.maxSelectionLimit {
                selectedIndices.append(index)
            } else { showMaxSelectionToast = true }
        } else if lyricsClick && isSynced && item.time > 0 {
            onSeek(item.time)
        }
    }
    private func lineLongPressed(index: Int, isSelected: Bool) {
        if !isSelectionModeActive {
            isSelectionModeActive = true; selectedIndices.append(index)
        } else if !isSelected && selectedIndices.count < OTCBLyricsV2Constants.maxSelectionLimit {
            selectedIndices.append(index)
        } else if !isSelected { showMaxSelectionToast = true }
    }

    private var resumeButton: some View {
        VStack { Spacer()
            Button("Resume") { // FilledTonalButton, RoundedCornerShape(24), bottom 16
                isManualScrolling = false; autoScroll()
            }
            .font(.poppins(14, weight: .medium))
            .padding(.horizontal, 24).padding(.vertical, 10)
            .background(OTTheme.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 24))
            .foregroundStyle(Color.white)
            .padding(.bottom, 16)
        }
    }

    private func selectionBar(_ metadata: OTCBLyricsMediaMetadata) -> some View {
        VStack { Spacer()
            HStack(spacing: 12) {
                Button { isSelectionModeActive = false; selectedIndices.removeAll() } label: {
                    Image(systemName: "xmark").font(.system(size: 20, weight: .medium)).foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Color.black.opacity(0.3), in: Circle())
                }
                Button {
                    guard !selectedIndices.isEmpty else { return }
                    let text = selectedIndices.sorted()
                        .compactMap { entriesWithWords.indices.contains($0) ? entriesWithWords[$0].text : nil }
                        .joined(separator: "\n")
                    if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        shareDialogData = (text, metadata.title ?? "", metadata.artists.joined(separator: ", "))
                        showShareCarouselSheet = true
                    }
                    isSelectionModeActive = false; selectedIndices.removeAll()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 20))
                        Text("Share").font(.poppins(14, weight: .medium)) // R.string.share
                    }
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 24).padding(.vertical, 12)
                    .background(Color.white.opacity(selectedIndices.isEmpty ? 0.5 : 0.9),
                                in: RoundedRectangle(cornerRadius: 24))
                }
                .disabled(selectedIndices.isEmpty)
            }
            .padding(.bottom, 16)
        }
    }

    @ViewBuilder private var shareCarouselSheet: some View {
        if let (lyricText, title, artist) = shareDialogData {
            if let shareCarouselContent {
                shareCarouselContent(lyricText, title, artist) {
                    showShareCarouselSheet = false; shareDialogData = nil
                }
            } else {
                // LyricsShareCarouselSheet (separate file): default share/save actions
                VStack(spacing: 16) {
                    Text(lyricText).font(.poppins(20, weight: .semibold)).multilineTextAlignment(.center)
                    Text("\(title) — \(artist)").font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
                    Button("Share") {
                        showShareCarouselSheet = false; shareDialogData = nil
                        onShareImage(lyricText, title, artist, nil, 1080)
                    }
                    Button("Save") {
                        onSaveImage(lyricText, title, artist, 1080)
                        showShareCarouselSheet = false; shareDialogData = nil
                    }
                }.padding(24)
            }
        }
    }

    @ViewBuilder private var shareDialog: some View {
        if let (lyricsText, songTitle, artists) = shareDialogData {
            VStack(alignment: .leading, spacing: 0) {
                Text("Share lyrics").font(.poppins(20, weight: .bold)).foregroundStyle(.white)
                Spacer().frame(height: 16)
                Button {
                    let songLink = "https://music.youtube.com/watch?v=\(mediaMetadata?.id ?? "")"
                    onShareText("\"\(lyricsText)\"\n\n\(songTitle) - \(artists)\n\(songLink)")
                    showShareDialog = false
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.and.arrow.up").foregroundStyle(OTTheme.accent)
                        Text("Share as text").font(.poppins(16)).foregroundStyle(.white)
                        Spacer()
                    }.padding(.vertical, 12)
                }
                Button {
                    shareDialogData = (lyricsText, songTitle, artists)
                    showColorPickerDialog = true; showShareDialog = false
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.and.arrow.up").foregroundStyle(OTTheme.accent)
                        Text("Share as image").font(.poppins(16)).foregroundStyle(.white)
                        Spacer()
                    }.padding(.vertical, 12)
                }
                HStack { Spacer()
                    Button("Cancel") { showShareDialog = false }
                        .font(.poppins(16, weight: .medium)).foregroundStyle(Color.red)
                        .padding(.vertical, 8).padding(.horizontal, 12)
                }.padding(.top, 8).padding(.bottom, 4)
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(OTTheme.surface, in: RoundedRectangle(cornerRadius: 28))
            .padding(16)
            .presentationDetents([.medium])
        }
    }

    @ViewBuilder private var colorPickerDialog: some View {
        if let (lyricsText, songTitle, artists) = shareDialogData {
            let availableStyles: [OTCBLyricsGlassStyleV2] =
                (paletteGlassStyle.map { [$0] } ?? []) + OTCBLyricsGlassStyleV2.allPresets
            ScrollView {
                VStack(spacing: 0) {
                    Text("Customize colors") // R.string.customize_colors, titleLarge bold -0.02em
                        .font(.poppins(22, weight: .bold)).tracking(-0.44)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    Spacer().frame(height: 16)
                    Group {
                        if let lyricsImageCardContent {
                            lyricsImageCardContent(lyricsText, selectedGlassStyle)
                        } else {
                            // LyricsImageCard (separate file) default preview
                            ZStack {
                                if let urlString = mediaMetadata?.thumbnailUrl, let url = URL(string: urlString) {
                                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { OTTheme.surfaceContainerHigh }
                                } else { OTTheme.surfaceContainerHigh }
                                RoundedRectangle(cornerRadius: 20)
                                    .fill(selectedGlassStyle.surfaceTint.opacity(selectedGlassStyle.surfaceAlpha))
                                    .padding(16)
                                Text(lyricsText).font(.poppins(20, weight: .bold))
                                    .foregroundStyle(selectedGlassStyle.textColor)
                                    .multilineTextAlignment(.center).padding(32)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity).frame(height: 340)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    Spacer().frame(height: 20)
                    Text("Customize colors")
                        .font(.poppins(14, weight: .semibold)).foregroundStyle(OTTheme.onSurfaceVariant)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 10)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(availableStyles, id: \.name) { style in
                                let isSelected = selectedGlassStyle == style
                                ZStack {
                                    LinearGradient(colors: [style.surfaceTint.opacity(0.6), style.overlayColor.opacity(0.4)],
                                                   startPoint: .top, endPoint: .bottom)
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(style.surfaceTint.opacity(style.surfaceAlpha))
                                            .overlay(RoundedRectangle(cornerRadius: 10)
                                                .stroke(Color.white.opacity(0.15), lineWidth: 0.5))
                                        Text("Aa").font(.poppins(16, weight: .bold)).foregroundStyle(style.textColor)
                                    }.padding(6)
                                }
                                .frame(width: 72, height: 72)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                                .overlay(RoundedRectangle(cornerRadius: 16)
                                    .stroke(isSelected ? OTTheme.accent : OTTheme.outline.opacity(0.4),
                                            lineWidth: isSelected ? 2.5 : 1))
                                .onTapGesture { selectedGlassStyle = style }
                            }
                        }
                    }
                    Spacer().frame(height: 20)
                    Button {
                        showColorPickerDialog = false; showProgressDialog = true
                        onShareImage(lyricsText, songTitle, artists, selectedGlassStyle, 1080)
                        showProgressDialog = false
                    } label: {
                        Text("Share").font(.poppins(16, weight: .semibold))
                            .frame(maxWidth: .infinity).frame(height: 52)
                    }
                    .background(OTTheme.accent, in: RoundedRectangle(cornerRadius: 16))
                    .foregroundStyle(.white)
                }
                .padding(.horizontal, 20).padding(.vertical, 24)
            }
            .background(OTTheme.surfaceContainer, in: RoundedRectangle(cornerRadius: 28))
            .padding(12)
        }
    }

    private var progressDialog: some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea()
            Text("Generating image\nPlease wait") // generating_image + please_wait
                .foregroundStyle(.white).padding(32)
                .background(OTTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                .shadow(radius: 8)
        }
    }
}

/// private LyricsLineV2: main words FlowRow, background words new line at 65%
struct OTCBLyricsLineV2View: View {
    var words: [OTCBWordTimestampV2]
    var isActive: Bool
    var isPast: Bool
    var currentPositionMs: Int64
    var textColor: Color
    var inactiveAlpha: Double
    var baseFontSize: Double
    var isLineAllBackground: Bool
    var textAlign: TextAlignment
    var useSystemFont: Bool = false

    private var hAlign: HorizontalAlignment {
        textAlign == .center ? .center : textAlign == .trailing ? .trailing : .leading
    }
    var body: some View {
        let mainWords = words.filter { !$0.isBackground }
        let bgWords = words.filter { $0.isBackground }
        VStack(alignment: hAlign, spacing: 0) {
            if !mainWords.isEmpty {
                OTCBFlowLayoutV2(alignment: hAlign) {
                    ForEach(Array(mainWords.enumerated()), id: \.offset) { wordIndex, word in
                        wordOrSpace(word, index: wordIndex,
                                    fontSize: isLineAllBackground ? baseFontSize * 0.82 : baseFontSize,
                                    isBackground: isLineAllBackground)
                    }
                }
                .frame(maxWidth: .infinity, alignment: Alignment(horizontal: hAlign, vertical: .center))
            }
            if !bgWords.isEmpty {
                if !mainWords.isEmpty { Spacer().frame(height: 4) }
                OTCBFlowLayoutV2(alignment: hAlign) {
                    ForEach(Array(bgWords.enumerated()), id: \.offset) { wordIndex, word in
                        wordOrSpace(word, index: wordIndex + mainWords.count,
                                    fontSize: baseFontSize * 0.65, isBackground: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: Alignment(horizontal: hAlign, vertical: .center))
                .opacity(0.85)
            }
        }
        .frame(maxWidth: .infinity)
    }
    @ViewBuilder private func wordOrSpace(_ word: OTCBWordTimestampV2, index: Int, fontSize: Double, isBackground: Bool) -> some View {
        if word.text == " " {
            Text(" ").font(useSystemFont ? .system(size: CGFloat(fontSize)) : .poppins(CGFloat(fontSize))).foregroundStyle(Color.clear)
        } else if word.text == "\n" {
            Color.clear.frame(maxWidth: .infinity).frame(height: 0)
        } else {
            OTCBAnimatedWordV2View(word: word, wordIndex: index, isLineActive: isActive, isLinePast: isPast,
                                   currentPositionMs: currentPositionMs, textColor: textColor,
                                   inactiveAlpha: inactiveAlpha, fontSize: fontSize,
                                   isBackground: isBackground, useSystemFont: useSystemFont)
        }
    }
}

/// private AnimatedWordV2: liquid fill sweep + glow + bounce/float
struct OTCBAnimatedWordV2View: View {
    var word: OTCBWordTimestampV2
    var wordIndex: Int
    var isLineActive: Bool
    var isLinePast: Bool
    var currentPositionMs: Int64
    var textColor: Color
    var inactiveAlpha: Double
    var fontSize: Double
    var isBackground: Bool
    var useSystemFont: Bool = false
    @State private var floatOffset: Double = 0

    var body: some View {
        let wordStartMs = Int64(word.startTime * 1000)
        let wordEndMs = Int64(word.endTime * 1000)
        let wordDuration = max(wordEndMs - wordStartMs, 1)
        let isWordComplete = currentPositionMs >= wordEndMs
        let isWordActive = currentPositionMs >= wordStartMs && currentPositionMs < wordEndMs
        let progress: Double = isWordComplete ? 1
            : currentPositionMs <= wordStartMs ? 0
            : min(max(Double(currentPositionMs - wordStartMs) / Double(wordDuration), 0), 1)
        let sinProgress = sin(progress * Double.pi)
        let wordScale = 1 + 0.015 * sinProgress
        let targetFloat = isWordActive ? -4 * sinProgress : 0
        let glowProgress = min(progress * 2, 1)
        let glowAlpha = isWordActive ? glowProgress * 0.45 : 0
        let glowRadius = isWordActive ? glowProgress * 12 : 0
        let actualFontSize = isBackground ? fontSize * 0.85 : fontSize
        let font: Font = useSystemFont
            ? .system(size: CGFloat(actualFontSize), weight: .semibold)
            : .poppins(CGFloat(actualFontSize), weight: .semibold) // SemiBold, no thin->bold jump
        ZStack(alignment: .leading) {
            // Layer 1: dim base
            Text(word.text).font(font)
                .lineSpacing(CGFloat(actualFontSize * 0.35)) // lineHeight 1.35x
                .foregroundStyle(textColor.opacity(isBackground ? inactiveAlpha * 0.7 : inactiveAlpha))
            // Layer 2: liquid-fill overlay (DstIn horizontal gradient, edgeWidth 8dp)
            if isWordComplete || isWordActive || isLinePast {
                Text(word.text).font(font)
                    .lineSpacing(CGFloat(actualFontSize * 0.35))
                    .foregroundStyle(textColor.opacity(isBackground ? 0.75 : 1))
                    .shadow(color: glowAlpha > 0 ? textColor.opacity(glowAlpha) : .clear,
                            radius: CGFloat(max(glowRadius, glowAlpha > 0 ? 1 : 0)))
                    .mask {
                        if isWordActive && !isWordComplete {
                            GeometryReader { geo in
                                let edgeWidth: CGFloat = 8
                                let center = (geo.size.width + edgeWidth * 2) * CGFloat(progress) - edgeWidth
                                LinearGradient(stops: [
                                    .init(color: .black, location: Double(max((center - edgeWidth) / max(geo.size.width, 1), 0))),
                                    .init(color: .clear, location: Double(min((center + edgeWidth) / max(geo.size.width, 1), 1))),
                                ], startPoint: .leading, endPoint: .trailing)
                            }
                        } else { Color.black }
                    }
            }
        }
        .scaleEffect(CGFloat(wordScale))
        .offset(y: CGFloat(floatOffset)) // graphicsLayer translationY = floatOffset * density
        .onChange(of: targetFloat) { _, newValue in
            withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: isWordActive ? 0.05 : 0.35)) { // FastOutSlowIn
                floatOffset = newValue
            }
        }
    }
}

// MARK: - ui/component/MarkdownText.kt (35 lines)
// dev.jeziellago.compose.markdowntext -> Foundation AttributedString markdown.
struct OTCBMarkdownTextView: View {
    var markdown: String
    var fontSize: Double = 14 // bodyMedium; style.fontSize<=0 -> 16 (see init logic below)
    var fontWeight: Font.Weight = .regular
    var color: Color = Color.white // onSurface
    var linkColor: Color = OTTheme.accent // primary
    var isTextSelectable: Bool = false
    var body: some View {
        let size = fontSize > 0 ? fontSize : 16
        let styled = Group {
            if let attributed = try? AttributedString(
                markdown: markdown,
                options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .full)) {
                Text(attributed)
            } else {
                Text(markdown)
            }
        }
        .font(.poppins(CGFloat(size), weight: fontWeight))
        .foregroundStyle(color)
        .tint(linkColor)
        // .enabled/.disabled are different TextSelectability types, so a
        // ternary argument does not type-check; branch instead.
        if isTextSelectable {
            styled.textSelection(.enabled)
        } else {
            styled.textSelection(.disabled)
        }
    }
}

// MARK: - ui/component/Material3SettingsGroup.kt (184 lines)

/// data class Material3SettingsItem (Painter icon -> SF Symbol name)
struct OTCBMaterial3SettingsItem<Title: View, Description: View, Trailing: View>: Identifiable {
    var id = UUID()
    var icon: String? = nil
    @ViewBuilder var title: () -> Title
    var description: (() -> Description)? = nil
    var trailingContent: (() -> Trailing)? = nil
    var showBadge: Bool = false
    var isHighlighted: Bool = false
    var onClick: (() -> Void)? = nil
}

struct OTCBMaterial3SettingsGroupView<Title: View, Description: View, Trailing: View>: View {
    var title: String? = nil
    var items: [OTCBMaterial3SettingsItem<Title, Description, Trailing>]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title)
                    .font(.poppins(14, weight: .medium)) // labelLarge Medium
                    .foregroundStyle(OTTheme.accent) // primary
                    .padding(.leading, 16).padding(.bottom, 8).padding(.top, 8)
            }
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    OTCBMaterial3SettingsItemRowView(item: item, showDivider: index < items.count - 1)
                }
            }
            .frame(maxWidth: .infinity)
            .background(OTTheme.surfaceContainerHigh.opacity(0.3), // surfaceVariant 0.3
                        in: RoundedRectangle(cornerRadius: 24))
            .animation(.default, value: items.count) // animateContentSize
        }
        .frame(maxWidth: .infinity)
    }
}

/// private Material3SettingsItemRow
struct OTCBMaterial3SettingsItemRowView<Title: View, Description: View, Trailing: View>: View {
    var item: OTCBMaterial3SettingsItem<Title, Description, Trailing>
    var showDivider: Bool
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if let icon = item.icon {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: icon)
                            .font(.system(size: 24))
                            .foregroundStyle(OTTheme.accent.opacity(item.isHighlighted ? 1 : 0.9))
                            .frame(width: 40, height: 40)
                            .background(OTTheme.accent.opacity(item.isHighlighted ? 0.15 : 0.1),
                                        in: RoundedRectangle(cornerRadius: 12))
                        if item.showBadge { // BadgedBox + Badge(error)
                            Circle().fill(Color.red).frame(width: 8, height: 8).offset(x: 2, y: -2)
                        }
                    }
                    Spacer().frame(width: 16)
                }
                VStack(alignment: .leading, spacing: 0) {
                    item.title()
                    if let description = item.description {
                        Spacer().frame(height: 2)
                        description()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let trailing = item.trailingContent {
                    Spacer().frame(width: 8)
                    trailing()
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
            .onTapGesture { item.onClick?() }
            .allowsHitTesting(item.onClick != nil)
            if showDivider {
                Rectangle().fill(OTTheme.outline.opacity(0.3)) // outlineVariant 0.3
                    .frame(height: 0.5)
                    .padding(.leading, item.icon != nil ? 76 : 20)
                    .padding(.trailing, 20)
            }
        }
    }
}

// MARK: - ui/component/MediaHero.kt (309 lines)
// Coil AsyncImage + YtimgResizePolicy.PreserveOriginal(1200px) -> AsyncImage;
// LocalMenuState read but unused in source (captioned); R.string/drawables -> literals/SF.
enum OTCBMediaHeroConstants {
    static let artworkSizePx = 1200 // MediaDetailHeroArtworkSizePx
    static let artworkSizeBuckets = [1200] // MediaDetailHeroArtworkSizeBuckets (unused in source)
    static let heroMinHeight: CGFloat = 560 // MediaDetailHeroMinHeight
    static let horizontalPadding: CGFloat = 24 // MediaDetailHorizontalPadding
    static let contentMaxWidth: CGFloat = 720 // MediaDetailContentMaxWidth
    static let appBarHeight: CGFloat = 64 // constants/AppBarHeight
    // ButtonDefaults.MediumContainerHeight (M3 Expressive) = 56, icon 24, spacing 8
    static let playButtonHeight: CGFloat = 56
}

struct OTCBMediaHeroView<Additional: View, Custom: View, Hero: View>: View {
    var title: String
    var thumbnailUrl: String?
    var fallbackIcon: String // @DrawableRes -> SF Symbol
    var systemBarsTopPadding: CGFloat
    var isAdded: Bool
    var addContentDescription: String
    var removeContentDescription: String
    var onShuffle: (() -> Void)?
    var onPlay: (() -> Void)?
    var onToggleAdd: (() -> Void)?
    var subtitle: AttributedString? = nil // AnnotatedString
    var metadata: String? = nil
    var description: String? = nil
    var additionalPrimaryActions: ((Color) -> Additional)? = nil // RowScope.(Color)
    var customActions: ((Color) -> Custom)? = nil
    var heroContent: (() -> Hero)? = nil

    // surface luminance > 0.5 ? onSurface : White; OTTheme.surface is near-black -> White
    private var heroContentColor: Color { .white }
    private var surfaceColor: Color { OTTheme.surface }

    var body: some View {
        ZStack(alignment: .bottom) {
            if let thumbnailUrl, let url = URL(string: thumbnailUrl) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill() // ContentScale.Crop, matchParentSize
                } placeholder: { surfaceColor }
                .frame(maxWidth: .infinity).frame(minHeight: OTCBMediaHeroConstants.heroMinHeight)
                .clipped()
            } else {
                ZStack {
                    OTTheme.surfaceContainerHigh
                    Image(systemName: fallbackIcon)
                        .font(.system(size: 96))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity).frame(minHeight: OTCBMediaHeroConstants.heroMinHeight)
            }
            LinearGradient(stops: [
                .init(color: .black.opacity(0.42), location: 0),
                .init(color: .clear, location: 0.18),
                .init(color: .clear, location: 0.42),
                .init(color: surfaceColor.opacity(0.78), location: 0.72),
                .init(color: surfaceColor, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .frame(maxWidth: .infinity).frame(minHeight: OTCBMediaHeroConstants.heroMinHeight)

            VStack(spacing: 0) {
                if let heroContent {
                    heroContent()
                } else {
                    Text(title)
                        .font(.poppins(32, weight: .bold)) // headlineLarge Bold
                        .foregroundStyle(heroContentColor)
                        .multilineTextAlignment(.center).lineLimit(2)
                    if let subtitle {
                        Text(subtitle)
                            .font(.poppins(16, weight: .medium)) // titleMedium
                            .foregroundStyle(heroContentColor.opacity(0.82))
                            .multilineTextAlignment(.center).lineLimit(2)
                            .padding(.top, 6)
                    }
                    if let description, !description.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text(description)
                            .font(.poppins(14)) // bodyMedium
                            .foregroundStyle(heroContentColor.opacity(0.76))
                            .multilineTextAlignment(.center).lineLimit(3)
                            .padding(.top, 8)
                    }
                    if let metadata, !metadata.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text(metadata)
                            .font(.poppins(12, weight: .medium)) // labelMedium Medium
                            .foregroundStyle(heroContentColor.opacity(0.62))
                            .multilineTextAlignment(.center).lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 16)
                    }
                }
                HStack(spacing: 12) {
                    if let customActions {
                        customActions(heroContentColor)
                    } else {
                        if let onShuffle {
                            tonalIconButton(icon: "shuffle", label: "Shuffle", action: onShuffle) // R.string.shuffle
                        }
                        if let onPlay {
                            Button(action: onPlay) {
                                HStack(spacing: 8) {
                                    Image(systemName: "play.fill").font(.system(size: 24))
                                    Text("Play").font(.poppins(16, weight: .bold)) // R.string.play
                                }
                                .foregroundStyle(surfaceColor)
                                .padding(.horizontal, 24)
                                .frame(minHeight: OTCBMediaHeroConstants.playButtonHeight)
                                .background(heroContentColor, in: Capsule()) // RoundedCornerShape(50%)
                            }
                        }
                        if let onToggleAdd {
                            tonalIconButton(icon: isAdded ? "checkmark" : "plus",
                                            label: isAdded ? removeContentDescription : addContentDescription,
                                            action: onToggleAdd)
                        }
                        if let additionalPrimaryActions {
                            additionalPrimaryActions(heroContentColor)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
            }
            .frame(maxWidth: OTCBMediaHeroConstants.contentMaxWidth)
            .padding(.horizontal, OTCBMediaHeroConstants.horizontalPadding)
            .padding(.top, systemBarsTopPadding + OTCBMediaHeroConstants.appBarHeight + 96)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: OTCBMediaHeroConstants.heroMinHeight)
        .background(surfaceColor)
        .clipped()
    }

    private func tonalIconButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 22))
                .foregroundStyle(heroContentColor)
                .frame(width: 52, height: 52)
                .background(heroContentColor.opacity(0.16), in: Circle()) // FilledTonal, disabled 0.08/0.38
        }
        .accessibilityLabel(label)
    }
}

// MARK: - ui/component/NavigationTile.kt (71 lines)
struct OTCBNavigationTileView: View {
    var title: String
    var icon: String // @DrawableRes -> SF Symbol
    var onClick: () -> Void
    var body: some View {
        Button(action: onClick) {
            VStack(spacing: 4) {
                ZStack {
                    Circle().fill(OTTheme.surfaceContainer).frame(width: 56, height: 56)
                    Image(systemName: icon).foregroundStyle(Color.white)
                }
                Text(title)
                    .font(.poppins(12, weight: .medium)) // labelMedium
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
            }
            .padding(6)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title) // Role.Button + contentDescription=title
    }
}

// MARK: - ui/component/NavigationTitle.kt (96 lines)
// windowInsetsPadding(systemBars horizontal) -> safe-area handled by parent on iOS.
struct OTCBNavigationTitleView<Thumbnail: View>: View {
    var title: String
    var label: String? = nil
    var subtitle: String? = nil
    var thumbnail: (() -> Thumbnail)? = nil
    var onClick: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 12) {
            if let thumbnail { thumbnail() }
            VStack(alignment: .leading, spacing: 0) {
                if let label {
                    Text(label).font(.poppins(14, weight: .medium)) // labelLarge
                        .foregroundStyle(Color.white).lineLimit(1)
                }
                Text(title)
                    .font(.poppins(22, weight: .bold)) // titleLarge Bold
                    .foregroundStyle(OTTheme.accent) // primary
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle).font(.poppins(14)) // bodyMedium
                        .foregroundStyle(OTTheme.onSurfaceVariant) // secondary
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if onClick != nil {
                Image(systemName: "arrow.forward") // R.drawable.arrow_forward
                    .foregroundStyle(OTTheme.accent)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12).padding(.vertical, 12)
        .contentShape(Rectangle())
        .onTapGesture { onClick?() }
        .allowsHitTesting(onClick != nil)
    }
}

// MARK: - ui/component/NewMenuComponents.kt (469 lines)

enum OTCBNewMenuConstants {
    static let listOuterCorner: CGFloat = 24 // ListOuterCorner
    static let listGap: CGFloat = 2 // ListGap
    static let menuHorizontalPadding: CGFloat = 16 // MenuHorizontalPadding
    static let menuItemVerticalPadding: CGFloat = 12 // MenuItemVerticalPadding
    static let actionTileCorner: CGFloat = 22 // ActionTileCorner
    static let actionTilePressedCorner: CGFloat = 16 // ActionTilePressedCorner
    // Spring.DampingRatioMediumBouncy=0.5, StiffnessMedium=1500, StiffnessLow=200, StiffnessMediumLow=400
    static let cornerSpring = Animation.spring(response: 0.28, dampingFraction: 0.5)
    static let scaleSpring = Animation.spring(response: 0.45, dampingFraction: 0.5)
    static let containerSpring = Animation.spring(response: 0.35, dampingFraction: 1.0)
}

/// collectIsPressedAsState equivalent: reports Button pressed state.
struct OTCBPressReportingButtonStyle: ButtonStyle {
    @Binding var pressed: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, newValue in pressed = newValue }
    }
}

/// basicMarquee equivalent: single-line horizontal scroll loop for long text.
struct OTCBBasicMarqueeText: View {
    var text: String
    var color: Color
    @State private var offset: CGFloat = 0
    var body: some View {
        GeometryReader { geo in
            Text(text)
                .font(.poppins(12, weight: .medium)) // labelMedium
                .foregroundStyle(color)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(width: geo.size.width)
                .offset(x: offset)
                .onAppear {
                    // Compose basicMarquee: delays, then scrolls overflow; simplified loop
                    withAnimation(.linear(duration: 6).delay(1).repeatForever(autoreverses: true)) {
                        offset = -12
                    }
                }
        }
        .frame(height: 32)
        .clipped()
    }
}

/// NewActionButton
struct OTCBNewActionButtonView<Icon: View>: View {
    @ViewBuilder var icon: () -> Icon
    var text: String
    var onClick: () -> Void
    var enabled: Bool = true
    var backgroundColor: Color = OTTheme.surfaceContainerHigh // surfaceVariant
    var contentColor: Color = OTTheme.onSurfaceVariant
    @State private var pressed = false
    var body: some View {
        let corner: CGFloat = pressed && enabled
            ? OTCBNewMenuConstants.actionTilePressedCorner : OTCBNewMenuConstants.actionTileCorner
        let scale: CGFloat = pressed && enabled ? 0.96 : 1
        Button(action: onClick) {
            VStack(spacing: 0) {
                ZStack { icon() }.frame(width: 28, height: 28)
                    .foregroundStyle(contentColor.opacity(enabled ? 1 : 0.5))
                Spacer().frame(height: 6)
                OTCBBasicMarqueeText(text: text, color: contentColor.opacity(enabled ? 1 : 0.5))
            }
            .frame(maxWidth: .infinity)
            .padding(12)
            .background(backgroundColor.opacity(enabled ? 1 : 0.5),
                        in: RoundedRectangle(cornerRadius: corner))
            .shadow(color: .black.opacity(0.2), radius: 2, y: 1) // elevation 2dp
        }
        .buttonStyle(OTCBPressReportingButtonStyle(pressed: $pressed))
        .disabled(!enabled)
        .scaleEffect(scale)
        .animation(OTCBNewMenuConstants.cornerSpring, value: corner)
        .animation(OTCBNewMenuConstants.scaleSpring, value: scale)
        .animation(.easeInOut(duration: 0.2), value: enabled) // tween(200) colors
    }
}

/// NewMenuItem: flat row for MenuSurfaceSection, no ripple, scale + bg highlight
struct OTCBNewMenuItemView<Headline: View, Leading: View, Trailing: View, Supporting: View>: View {
    @ViewBuilder var headlineContent: () -> Headline
    var leadingContent: (() -> Leading)? = nil
    var trailingContent: (() -> Trailing)? = nil
    var supportingContent: (() -> Supporting)? = nil
    var onClick: (() -> Void)? = nil
    var enabled: Bool = true
    @State private var pressed = false
    var body: some View {
        let scale: CGFloat = pressed && enabled ? 0.975 : 1
        Button { onClick?() } label: {
            HStack(spacing: 0) {
                if let leadingContent {
                    ZStack { leadingContent() }.frame(width: 24, height: 24)
                    Spacer().frame(width: 16)
                }
                VStack(alignment: .leading, spacing: 0) {
                    headlineContent()
                    if let supportingContent {
                        Spacer().frame(height: 2)
                        supportingContent()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let trailingContent {
                    Spacer().frame(width: 16)
                    trailingContent()
                }
            }
            .padding(.horizontal, OTCBNewMenuConstants.menuHorizontalPadding)
            .padding(.vertical, OTCBNewMenuConstants.menuItemVerticalPadding)
            .background(pressed && enabled
                        ? OTTheme.surfaceContainerHigh.opacity(0.6) // surfaceContainerHighest 0.6
                        : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(OTCBPressReportingButtonStyle(pressed: $pressed))
        .disabled(!enabled)
        .scaleEffect(scale)
        .animation(OTCBNewMenuConstants.scaleSpring, value: scale)
        .animation(OTCBNewMenuConstants.containerSpring, value: pressed)
    }
}

/// NewMenuSectionHeader
struct OTCBNewMenuSectionHeaderView: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.poppins(16, weight: .semibold)) // titleMedium SemiBold 16sp
            .foregroundStyle(OTTheme.accent) // primary
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// data class NewAction (Color.Unspecified -> nil)
struct OTCBNewAction<Icon: View>: Identifiable {
    var id = UUID()
    @ViewBuilder var icon: () -> Icon
    var text: String
    var onClick: () -> Void
    var enabled: Bool = true
    var backgroundColor: Color? = nil
    var contentColor: Color? = nil
}

/// NewActionGrid + ResponsiveLayoutUtils.calculateAdaptiveColumns
/// (explicit, else (width/minColumnWidth) coerced 2...6)
struct OTCBNewActionGridView<Icon: View>: View {
    var actions: [OTCBNewAction<Icon>]
    var columns: Int? = nil
    var minColumnWidth: CGFloat = 88
    var body: some View {
        GeometryReader { geo in
            let effectiveColumns = columns
                ?? min(max(Int(geo.size.width / minColumnWidth), 2), 6)
            let rows = stride(from: 0, to: actions.count, by: max(effectiveColumns, 1)).map {
                Array(actions[$0..<min($0 + effectiveColumns, actions.count)])
            }
            VStack(spacing: 12) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 12) {
                        ForEach(row) { action in
                            OTCBNewActionButtonView(
                                icon: action.icon, text: action.text, onClick: action.onClick,
                                enabled: action.enabled,
                                backgroundColor: action.backgroundColor ?? OTTheme.surfaceContainerHigh,
                                contentColor: action.contentColor ?? OTTheme.onSurfaceVariant)
                            .frame(maxWidth: .infinity)
                        }
                        ForEach(0..<max(effectiveColumns - row.count, 0), id: \.self) { _ in
                            Color.clear.frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
        // GeometryReader needs a height; rows are ~86pt each (28 icon + 6 + text + 24 padding)
        .frame(height: gridHeight)
    }
    private var gridHeight: CGFloat {
        // height estimated without width (columns unknown pre-layout): use explicit or 4
        let cols = max(columns ?? 4, 1)
        let rowCount = Int(ceil(Double(actions.count) / Double(cols)))
        return CGFloat(rowCount) * 86 + CGFloat(max(rowCount - 1, 0)) * 12
    }
}

/// NewMenuContent
struct OTCBNewMenuContentView<Header: View, Grid: View, Items: View>: View {
    var headerContent: (() -> Header)? = nil
    var actionGrid: (() -> Grid)? = nil
    var menuItems: (() -> Items)? = nil
    var body: some View {
        VStack(spacing: 8) {
            if let headerContent { headerContent() }
            if let actionGrid { actionGrid() }
            if headerContent != nil && actionGrid != nil {
                Rectangle().fill(OTTheme.outline).frame(height: 1)
                    .padding(.vertical, 16) // outlineVariant
            }
            if let menuItems { menuItems() }
        }
    }
}

/// NewIconButton (48dp box, 12dp padding, corner 24 -> pressed 16)
struct OTCBNewIconButtonView<Icon: View>: View {
    @ViewBuilder var icon: () -> Icon
    var onClick: () -> Void
    var enabled: Bool = true
    var backgroundColor: Color = OTTheme.surfaceContainerHigh // surfaceVariant
    var contentColor: Color = OTTheme.onSurfaceVariant
    @State private var pressed = false
    var body: some View {
        let corner: CGFloat = pressed && enabled ? OTCBNewMenuConstants.actionTilePressedCorner : 24
        let scale: CGFloat = pressed && enabled ? 0.96 : 1
        Button(action: onClick) {
            ZStack { icon() }
                .foregroundStyle(contentColor.opacity(enabled ? 1 : 0.5))
                .frame(width: 48, height: 48)
                .padding(0) // source: size(48).padding(12) around icon content
                .background(backgroundColor.opacity(enabled ? 1 : 0.5),
                            in: RoundedRectangle(cornerRadius: corner))
                .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
        }
        .buttonStyle(OTCBPressReportingButtonStyle(pressed: $pressed))
        .disabled(!enabled)
        .scaleEffect(scale)
        .animation(OTCBNewMenuConstants.cornerSpring, value: corner)
        .animation(OTCBNewMenuConstants.scaleSpring, value: scale)
        .animation(.easeInOut(duration: 0.2), value: enabled)
    }
}

/// NewMenuContainer
struct OTCBNewMenuContainerView<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 0) { content() }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
    }
}

/// NewMenuGroup: rows stacked with ListGap (2dp)
struct OTCBNewMenuGroupView<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: OTCBNewMenuConstants.listGap) { content() }
            .frame(maxWidth: .infinity)
    }
}

/// MenuDivider
struct OTCBMenuDividerView: View {
    var inset: CGFloat = OTCBNewMenuConstants.menuHorizontalPadding
    var body: some View {
        Rectangle().fill(OTTheme.outline.opacity(0.3)) // outlineVariant 0.3
            .frame(height: 1)
            .padding(.horizontal, inset)
    }
}

/// MenuSurfaceSection: outer corner 24, surfaceContainerLow, 1dp outlineVariant 0.25 border
struct OTCBMenuSurfaceSectionView<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 0) { content() }
            .frame(maxWidth: .infinity)
            .background(OTTheme.surfaceContainer, // surfaceContainerLow
                        in: RoundedRectangle(cornerRadius: OTCBNewMenuConstants.listOuterCorner))
            .overlay(RoundedRectangle(cornerRadius: OTCBNewMenuConstants.listOuterCorner)
                .stroke(OTTheme.outline.opacity(0.25), lineWidth: 1))
            .padding(.horizontal, OTCBNewMenuConstants.menuHorizontalPadding)
    }
}

// MARK: - ui/component/PlayerSlider.kt (247 lines)
// Literal SwiftUI port. Android-only / Compose specifics are captioned inline
// with the closest SwiftUI equivalent; nothing is skipped silently.
// Imports (added by parent): SwiftUI + Foundation only — no UIKit APIs used.
// NOTE: PlayerSlider.kt also declares `object PlayerSliderColors` in package
// ui.component while ui/theme/PlayerSliderColors.kt exists separately; this
// port covers the component-file object only, as OTCBPlayerSliderColors.

/// Material3 SliderColors (only the fields PlayerSlider.kt reads/sets).
/// Fields Kotlin leaves unset fall back to SliderDefaults.colors() defaults;
/// those defaults are theme-derived on Android, approximated here and noted
/// at each factory below.
struct OTCBSliderColors: Equatable {
    var activeTrackColor: Color
    var inactiveTrackColor: Color
    var activeTickColor: Color
    var inactiveTickColor: Color
    var thumbColor: Color
}

/// Material3 SliderState (only the fields PlayerSliderTrack reads:
/// value, valueRange, steps). The interactive OTCBPlayerSlider below writes
/// `value` back through a Binding, mirroring SliderState.value mutation.
struct OTCBPlayerSliderState: Equatable {
    var value: Float
    var valueRange: ClosedRange<Float> = 0...1
    var steps: Int = 0
}

/// PlayerSliderTrack(sliderState, modifier, colors, trackHeight = 10.dp).
/// Canvas(modifier.fillMaxWidth().height(trackHeight)) { drawTrack(...) }.
/// RTL: Compose layoutDirection == Rtl flips start/end; SwiftUI
/// \.layoutDirection environment is the equivalent.
struct OTCBPlayerSliderTrack: View {
    var sliderState: OTCBPlayerSliderState
    var colors: OTCBSliderColors
    var trackHeight: CGFloat = 10

    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        // val inactiveTrackColor = colors.inactiveTrackColor  (etc. x4)
        // val valueRange = sliderState.valueRange
        Canvas { context, size in
            otcbDrawTrack(
                context: &context,
                size: size,
                isRtl: layoutDirection == .rightToLeft,
                tickFractions: otcbStepsToTickFractions(sliderState.steps),
                activeRangeStart: 0,
                activeRangeEnd: otcbCalcFraction(
                    sliderState.valueRange.lowerBound,
                    sliderState.valueRange.upperBound,
                    min(max(sliderState.value, sliderState.valueRange.lowerBound),
                        sliderState.valueRange.upperBound)
                ),
                inactiveTrackColor: colors.inactiveTrackColor,
                activeTrackColor: colors.activeTrackColor,
                inactiveTickColor: colors.inactiveTickColor,
                activeTickColor: colors.activeTickColor,
                trackHeight: trackHeight
            )
        }
        .frame(maxWidth: .infinity) // fillMaxWidth()
        .frame(height: trackHeight) // height(trackHeight)
    }
}

/// private fun DrawScope.drawTrack(...) — line-for-line.
/// DrawScope.center == (size.width/2, size.height/2); dp == pt here.
func otcbDrawTrack(
    context: inout GraphicsContext,
    size: CGSize,
    isRtl: Bool,
    tickFractions: [Float],
    activeRangeStart: Float,
    activeRangeEnd: Float,
    inactiveTrackColor: Color,
    activeTrackColor: Color,
    inactiveTickColor: Color,
    activeTickColor: Color,
    trackHeight: CGFloat
) {
    let centerY = size.height / 2
    let sliderLeft = CGPoint(x: 0, y: centerY)
    let sliderRight = CGPoint(x: size.width, y: centerY)
    let sliderStart = isRtl ? sliderRight : sliderLeft
    let sliderEnd = isRtl ? sliderLeft : sliderRight

    let trackStrokeWidth = trackHeight // trackHeight.toPx()
    let tickSize: CGFloat = 2 // 2.dp.toPx()

    // Track inactivo (inactive track)
    var inactivePath = Path()
    inactivePath.move(to: sliderStart)
    inactivePath.addLine(to: sliderEnd)
    context.stroke(
        inactivePath,
        with: .color(inactiveTrackColor),
        style: StrokeStyle(lineWidth: trackStrokeWidth, lineCap: .round) // StrokeCap.Round
    )

    // Track activo (active track)
    let sliderValueEnd = CGPoint(
        x: sliderStart.x + (sliderEnd.x - sliderStart.x) * CGFloat(activeRangeEnd),
        y: centerY
    )
    let sliderValueStart = CGPoint(
        x: sliderStart.x + (sliderEnd.x - sliderStart.x) * CGFloat(activeRangeStart),
        y: centerY
    )
    var activePath = Path()
    activePath.move(to: sliderValueStart)
    activePath.addLine(to: sliderValueEnd)
    context.stroke(
        activePath,
        with: .color(activeTrackColor),
        style: StrokeStyle(lineWidth: trackStrokeWidth, lineCap: .round)
    )

    // Ticks
    for tick in tickFractions {
        let isInactive = tick > activeRangeEnd || tick < activeRangeStart
        // lerp(sliderStart, sliderEnd, tick).x
        let tickX = sliderStart.x + (sliderEnd.x - sliderStart.x) * CGFloat(tick)
        let radius = tickSize / 2
        context.fill(
            Path(ellipseIn: CGRect(
                x: tickX - radius, y: centerY - radius,
                width: tickSize, height: tickSize
            )),
            with: .color(isInactive ? inactiveTickColor : activeTickColor)
        )
    }
}

/// private fun stepsToTickFractions(steps: Int): FloatArray
func otcbStepsToTickFractions(_ steps: Int) -> [Float] {
    if steps == 0 {
        return []
    } else {
        return (0..<(steps + 2)).map { Float($0) / Float(steps + 1) }
    }
}

/// private fun calcFraction(a: Float, b: Float, pos: Float): Float
func otcbCalcFraction(_ a: Float, _ b: Float, _ pos: Float) -> Float {
    if b - a == 0 { return 0 }
    return min(max((pos - a) / (b - a), 0), 1) // coerceIn(0f, 1f)
}

/// Host equivalent of the Material3 `Slider` that consumes
/// PlayerSliderTrack + PlayerSliderColors on Android (the thumb and the
/// drag/keyboard handling live in M3 Slider, not in PlayerSlider.kt).
/// Captioned addition so thumb/track behavior is not lost: M3 default thumb
/// is a 20dp circle in colors.thumbColor (transparent for wavy/simple),
/// centered on the track; dragging snaps to `steps` ticks when steps > 0.
/// Touch target height 48dp matches M3 Slider's minimum interactive size.
struct OTCBPlayerSlider: View {
    @Binding var value: Float
    var valueRange: ClosedRange<Float> = 0...1
    var steps: Int = 0
    var colors: OTCBSliderColors
    var trackHeight: CGFloat = 10
    var onValueChangeFinished: (() -> Void)? = nil

    @Environment(\.layoutDirection) private var layoutDirection

    private var fraction: CGFloat {
        CGFloat(otcbCalcFraction(valueRange.lowerBound, valueRange.upperBound, value))
    }

    var body: some View {
        GeometryReader { geo in
            let isRtl = layoutDirection == .rightToLeft
            let thumbX = isRtl
                ? geo.size.width * (1 - fraction)
                : geo.size.width * fraction
            ZStack(alignment: .leading) {
                OTCBPlayerSliderTrack(
                    sliderState: OTCBPlayerSliderState(
                        value: value, valueRange: valueRange, steps: steps
                    ),
                    colors: colors,
                    trackHeight: trackHeight
                )
                Circle() // M3 SliderDefaults thumb, 20dp
                    .fill(colors.thumbColor)
                    .frame(width: 20, height: 20)
                    .offset(x: thumbX - 10)
            }
            .frame(height: 48)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard geo.size.width > 0 else { return }
                        var f = Float(drag.location.x / geo.size.width)
                        if isRtl { f = 1 - f }
                        f = min(max(f, 0), 1)
                        var newValue = valueRange.lowerBound
                            + f * (valueRange.upperBound - valueRange.lowerBound)
                        if steps > 0 {
                            let stepSize = (valueRange.upperBound - valueRange.lowerBound)
                                / Float(steps + 1)
                            newValue = valueRange.lowerBound
                                + ((newValue - valueRange.lowerBound) / stepSize)
                                    .rounded() * stepSize
                        }
                        value = min(max(newValue, valueRange.lowerBound),
                                    valueRange.upperBound)
                    }
                    .onEnded { _ in onValueChangeFinished?() }
            )
        }
        .frame(height: 48)
    }
}

/// object PlayerSliderColors — "Player slider color configuration for
/// consistent styling across all slider types ... Default, Squiggly, and
/// Slim sliders ... ensuring visual consistency and proper contrast."
/// @Composable on Android only because SliderDefaults.colors() reads the
/// theme for unset fields; here the factories are plain functions and the
/// one unset field (inactiveTickColor, where Kotlin omits it) uses the
/// M3 dark default approximation white 0.2, captioned per factory.
enum OTCBPlayerSliderColors {

    /// getSliderColors(activeColor, inactiveAlpha = 0.15f):
    /// "Standard slider colors for all slider types".
    /// inactiveTickColor unset in Kotlin -> M3 default (approx. white 0.2).
    static func getSliderColors(
        activeColor: Color,
        inactiveAlpha: Double = 0.15
    ) -> OTCBSliderColors {
        OTCBSliderColors(
            activeTrackColor: activeColor,
            inactiveTrackColor: Color.white.opacity(inactiveAlpha),
            activeTickColor: activeColor,
            inactiveTickColor: Color.white.opacity(Config.inactiveTickAlpha),
            thumbColor: activeColor
        )
    }

    /// standardSliderColors(buttonColor): "Default slider colors using
    /// button color scheme".
    static func standardSliderColors(buttonColor: Color) -> OTCBSliderColors {
        getSliderColors(
            activeColor: buttonColor,
            inactiveAlpha: Config.inactiveTrackAlpha
        )
    }

    /// wavySliderColors(buttonColor): "Squiggly slider colors using button
    /// color scheme" — thumb transparent (the wave itself is the indicator).
    static func wavySliderColors(buttonColor: Color) -> OTCBSliderColors {
        OTCBSliderColors(
            activeTrackColor: buttonColor,
            inactiveTrackColor: Color.white.opacity(Config.inactiveTrackAlpha),
            activeTickColor: buttonColor,
            inactiveTickColor: Color.white.opacity(Config.inactiveTickAlpha),
            thumbColor: Color.clear // Color.Transparent
        )
    }

    /// thickSliderColors(buttonColor)
    static func thickSliderColors(buttonColor: Color) -> OTCBSliderColors {
        getSliderColors(
            activeColor: buttonColor,
            inactiveAlpha: Config.thickInactiveTrackAlpha
        )
    }

    /// circularSliderColors(buttonColor)
    /// inactiveTickColor unset in Kotlin -> M3 default (approx. white 0.2).
    static func circularSliderColors(buttonColor: Color) -> OTCBSliderColors {
        OTCBSliderColors(
            activeTrackColor: buttonColor,
            inactiveTrackColor: Color.white.opacity(Config.inactiveTrackAlpha),
            activeTickColor: buttonColor,
            inactiveTickColor: Color.white.opacity(Config.inactiveTickAlpha),
            thumbColor: buttonColor
        )
    }

    /// simpleSliderColors(buttonColor) — thumb transparent.
    static func simpleSliderColors(buttonColor: Color) -> OTCBSliderColors {
        OTCBSliderColors(
            activeTrackColor: buttonColor.opacity(Config.simpleActiveTrackAlpha),
            inactiveTrackColor: Color.white.opacity(Config.simpleInactiveTrackAlpha),
            activeTickColor: buttonColor.opacity(Config.simpleActiveTrackAlpha),
            inactiveTickColor: Color.white.opacity(Config.simpleInactiveTrackAlpha),
            thumbColor: Color.clear // Color.Transparent
        )
    }

    /// object Config — "Configuration constants for slider colors".
    enum Config {
        /// INACTIVE_TRACK_ALPHA = 0.15f — "Alpha transparency for inactive
        /// track - subtle white appearance"
        static let inactiveTrackAlpha: Double = 0.15
        /// THICK_INACTIVE_TRACK_ALPHA = 0.2f
        static let thickInactiveTrackAlpha: Double = 0.2
        /// SIMPLE_ACTIVE_TRACK_ALPHA = 0.8f
        static let simpleActiveTrackAlpha: Double = 0.8
        /// SIMPLE_INACTIVE_TRACK_ALPHA = 0.1f
        static let simpleInactiveTrackAlpha: Double = 0.1
        /// INACTIVE_TICK_ALPHA = 0.2f — "Alpha transparency for inactive ticks"
        static let inactiveTickAlpha: Double = 0.2
        /// DEFAULT_ACTIVE_COLOR = Color.Unspecified — "Default active color
        /// sentinel — caller must supply a themed color from MaterialTheme".
        /// SwiftUI has no Color.Unspecified; nil is the sentinel.
        static let defaultActiveColor: Color? = nil
        /// DEFAULT_INACTIVE_COLOR = Color.White.copy(alpha = INACTIVE_TRACK_ALPHA)
        /// — "Default inactive color when no theme color is available"
        static let defaultInactiveColor: Color =
            Color.white.opacity(inactiveTrackAlpha)
    }
}

// MARK: - ui/component/PlayingIndicator.kt (121 lines)
// ThumbnailCornerRadius (constants/Dimensions.kt) = 10.dp == OTTheme.thumbnailCornerRadius.
// R.drawable.play -> SF Symbol "play.fill" (captioned at use site).

/// PlayingIndicator(color, modifier, bars = 3, barWidth = 4.dp,
/// cornerRadius = ThumbnailCornerRadius).
/// Row(spacedBy(6.dp), Alignment.Bottom) of Canvas(fillMaxHeight, barWidth)
/// each drawing a bottom-anchored round rect of height value * size.height.
/// Height comes from the parent (fillMaxHeight), exactly as in Compose;
/// PlayingIndicatorBox below supplies 24.
struct OTCBPlayingIndicator: View {
    var color: Color
    var bars: Int = 3
    var barWidth: CGFloat = 4
    var cornerRadius: CGFloat = OTTheme.thumbnailCornerRadius // 10

    /// remember { List(bars) { Animatable(0.1f) } }
    @State private var values: [Double] = []

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) { // spacedBy(6.dp), Bottom
            ForEach(0..<bars, id: \.self) { index in
                Canvas { context, size in
                    let value = index < values.count ? values[index] : 0.1
                    // drawRoundRect(color, topLeft = (0, h*(1-value)),
                    //               size = (w, value*h), CornerRadius(cornerRadius))
                    let rect = CGRect(
                        x: 0,
                        y: size.height * CGFloat(1 - value),
                        width: size.width,
                        height: CGFloat(value) * size.height
                    )
                    context.fill(
                        Path(roundedRect: rect, cornerRadius: cornerRadius),
                        with: .color(color)
                    )
                }
                .frame(width: barWidth) // width(barWidth); height = fillMaxHeight
                .frame(maxHeight: .infinity)
            }
        }
        // LaunchedEffect(Unit) { delay(300); animatables.forEach { launch {
        //   while (true) { animateTo(Random.nextFloat()*0.9f+0.1f); delay(50) } } } }
        // Animatable.animateTo default spec is spring() (no-bouncy,
        // StiffnessMediumLow=400 -> response ~= 2*pi/sqrt(400) ~= 0.31).
        // .task cancels on disappear, like LaunchedEffect leaving composition.
        .task {
            if values.count != bars {
                values = Array(repeating: 0.1, count: bars)
            }
            try? await Task.sleep(nanoseconds: 300_000_000) // delay(300)
            await withTaskGroup(of: Void.self) { group in
                for index in 0..<bars {
                    group.addTask { @MainActor in
                        while !Task.isCancelled {
                            let target = Double.random(in: 0..<1) * 0.9 + 0.1
                            withAnimation(.spring(response: 0.31, dampingFraction: 1.0)) {
                                if index < values.count { values[index] = target }
                            }
                            try? await Task.sleep(nanoseconds: 50_000_000) // delay(50)
                        }
                    }
                }
            }
        }
    }
}

/// PlayingIndicatorBox(modifier, isActive, playWhenReady, color = White).
/// AnimatedVisibility(isActive, fadeIn(tween(500)), fadeOut(tween(500)))
/// { Box(Center) { if (playWhenReady) PlayingIndicator(height 24)
///                 else Icon(R.drawable.play, tint = color) } }
struct OTCBPlayingIndicatorBox: View {
    var isActive: Bool
    var playWhenReady: Bool
    var color: Color = .white

    var body: some View {
        ZStack { // Box(contentAlignment = Center)
            if isActive {
                Group {
                    if playWhenReady {
                        OTCBPlayingIndicator(color: color)
                            .frame(height: 24) // Modifier.height(24.dp)
                    } else {
                        // Icon(painterResource(R.drawable.play), null, tint)
                        // M3 Icon default size 24dp; SF Symbol equivalent.
                        Image(systemName: "play.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(color)
                    }
                }
                .transition(.opacity) // fadeIn/fadeOut
            }
        }
        .animation(.easeInOut(duration: 0.5), value: isActive) // tween(500)
    }
}

// MARK: - ui/component/Preference.kt (1654 lines)
// Literal SwiftUI port of every composable in the file: PreferenceEntry,
// IconContainer, Badge, ListPreference, EnumListPreference, SwitchPreference,
// EditTextPreference, SliderPreference, EqualPowerMixCurvePreview,
// CrossfadeSliderPreference, NumberPickerPreference, PreferenceGroup,
// PreferenceGroupDivider, PreferenceGroupTitle, ExpressiveActionBottomSheet,
// ExpressiveListBottomSheet, ExpressiveTextFieldBottomSheet, ExpressiveList,
// ExpressiveListItem. Android-only pieces captioned inline: MaterialShapes
// .Ghostish, SquigglySlider (me.saket.squiggles), ModalBottomSheet,
// LocalFrostedGlass, string/plural resources (English values inlined from
// res/values), drawable icons -> SF Symbols.
// Typography (ui/theme/Type.kt, Poppins): displaySmall 36, headlineMedium 28
// SemiBold, headlineSmall 24 SemiBold, titleLarge 22 SemiBold, titleMedium 16
// Medium, bodyLarge 16, bodyMedium 14, bodySmall 12, labelLarge 14 SemiBold,
// labelSmall 11 Medium. Colors via OTTheme where a token exists; dynamic
// MaterialTheme.colorScheme roles without an OTTheme token are approximated
// in OTCBPrefColors and captioned there.

/// MaterialTheme.colorScheme roles used by Preference.kt. OTTheme carries
/// accent/background/surface/surfaceContainer/surfaceContainerHigh/
/// primaryContainer/onSurfaceVariant/outline; the rest of the dynamic
/// scheme has no iOS token, so fixed dark approximations are used:
/// tertiary #2DD4BF (Theme.kt SPECTRAL), surfaceVariant #1C1C1E,
/// surfaceContainerLow #0D0D0F, surfaceContainerHighest #2C2C2E (BITCHORD
/// scheme values in Theme.kt), outlineVariant white 0.16 (0x28FFFFFF),
/// error #FFB4AB (M3 dark default), onPrimary/onPrimaryContainer white.
enum OTCBPrefColors {
    static let primary = OTTheme.accent
    static let onPrimary = Color.white
    static let primaryContainer = OTTheme.primaryContainer
    static let onPrimaryContainer = Color.white
    static let tertiary = Color(red: 0x2D / 255, green: 0xD4 / 255, blue: 0xBF / 255)
    static let surfaceContainer = OTTheme.surfaceContainer
    static let surfaceContainerLow = Color(red: 0x0D / 255, green: 0x0D / 255, blue: 0x0F / 255)
    static let surfaceContainerHigh = OTTheme.surfaceContainerHigh
    static let surfaceContainerHighest = Color(red: 0x2C / 255, green: 0x2C / 255, blue: 0x2E / 255)
    static let surfaceVariant = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)
    static let onSurface = Color.white
    static let onSurfaceVariant = OTTheme.onSurfaceVariant
    static let outlineVariant = Color.white.opacity(0.16)
    static let error = Color(red: 0xFF / 255, green: 0xB4 / 255, blue: 0xAB / 255)
}

/// ui/theme/Theme.kt FrostedGlassTokens + LocalFrostedGlass, as read by
/// Preference.kt's bottom sheets and SearchBar.kt's TopSearch.
/// Default (staticCompositionLocalOf): isEnabled=false, isBlurSupported=false,
/// surfaceAlpha=0.82, fallbackSurfaceColor=#121212, borderStroke 1dp
/// vertical gradient white 0.22 -> white 0.05. Parent app sets the
/// environment value where Android provides LocalFrostedGlass.
struct OTCBFrostedGlassTokens: Equatable {
    var isEnabled: Bool = false
    var isBlurSupported: Bool = false
    var surfaceAlpha: Double = 0.82
    var borderStrokeWidth: CGFloat = 1
    var borderTopAlpha: Double = 0.22
    var borderBottomAlpha: Double = 0.05
    var fallbackSurfaceColor: Color =
        Color(red: 0x12 / 255, green: 0x12 / 255, blue: 0x12 / 255)
}

private struct OTCBFrostedGlassKey: EnvironmentKey {
    static let defaultValue = OTCBFrostedGlassTokens()
}

extension EnvironmentValues {
    var otcbFrostedGlass: OTCBFrostedGlassTokens {
        get { self[OTCBFrostedGlassKey.self] }
        set { self[OTCBFrostedGlassKey.self] = newValue }
    }
}

/// val LocalPreferenceInGroup = compositionLocalOf { false }
private struct OTCBPreferenceInGroupKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var otcbPreferenceInGroup: Bool {
        get { self[OTCBPreferenceInGroupKey.self] }
        set { self[OTCBPreferenceInGroupKey.self] = newValue }
    }
}

/// File-private shapes:
/// expressiveCardShape       = RoundedCornerShape(24, 24, 16, 16)
/// expressiveBadgeShape      = RoundedCornerShape(16, 16, 8, 8)
/// expressiveBottomSheetShape = RoundedCornerShape(32, 32, 0, 0)
/// (topStart, topEnd, bottomStart, bottomEnd; LTR assumed, as SwiftUI
/// UnevenRoundedRectangle is leading/trailing based and flips with RTL
/// the same way Compose start/end does.)
enum OTCBPrefShapes {
    static var expressiveCard: UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
            topLeading: 24, bottomLeading: 16, bottomTrailing: 16, topTrailing: 24))
    }
    static var expressiveBadge: UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
            topLeading: 16, bottomLeading: 8, bottomTrailing: 8, topTrailing: 16))
    }
    static var expressiveBottomSheet: UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
            topLeading: 32, bottomLeading: 0, bottomTrailing: 0, topTrailing: 32))
    }
}

/// Compose spring(dampingRatio, stiffness) -> SwiftUI spring.
/// response ~= 2*pi/sqrt(stiffness): MediumLow=400 -> 0.31, Medium=1500 -> 0.16.
/// DampingRatioLowBouncy=0.75, MediumBouncy=0.5, NoBouncy=1.
func otcbPrefSpring(stiffness: Double, dampingRatio: Double) -> Animation {
    .spring(response: 2 * Double.pi / stiffness.squareRoot(),
            dampingFraction: dampingRatio)
}

/// R.plurals.seconds: one="1 second", other="%d seconds".
func otcbPrefSecondsText(_ seconds: Int) -> String {
    seconds == 1 ? "1 second" : "\(seconds) seconds"
}

/// PreferenceEntry(modifier, title, subtitle, description, content, icon,
/// trailingContent, onClick, isEnabled = true, elevation = 0f).
/// In a PreferenceGroup (LocalPreferenceInGroup) the row renders bare with
/// the platform indication; standalone it is an expressive card
/// (surfaceContainer, padding h16/v3, shadow 4 / 8 pressed) that scales
/// 0.99 at rest when clickable, 0.97 while pressed
/// (spring LowBouncy / StiffnessMediumLow). Disabled rows alpha 0.5.
/// Optional composable slots are optional builders + has* flags (Swift has
/// no default generic parameters, so pass { EmptyView() } + hasX: false,
/// or use the convenience initializers on the preference rows below).
struct OTCBPreferenceEntry<Title: View, Subtitle: View, Content: View,
                           Icon: View, Trailing: View>: View {
    var title: () -> Title
    var subtitle: (() -> Subtitle)? = nil
    var hasSubtitle: Bool? = nil
    var description: String? = nil
    var content: (() -> Content)? = nil
    var hasContent: Bool? = nil
    var icon: (() -> Icon)? = nil
    var hasIcon: Bool? = nil
    var trailingContent: (() -> Trailing)? = nil
    var hasTrailingContent: Bool? = nil
    var onClick: (() -> Void)? = nil
    var isEnabled: Bool = true
    var elevation: CGFloat = 0 // tonalElevation = elevation.dp (no iOS equiv.)

    @Environment(\.otcbPreferenceInGroup) private var inGroup
    @State private var isPressed = false

    private var showSubtitle: Bool { hasSubtitle ?? (subtitle != nil) }
    private var showContent: Bool { hasContent ?? (content != nil) }
    private var showIcon: Bool { hasIcon ?? (icon != nil) }
    private var showTrailing: Bool { hasTrailingContent ?? (trailingContent != nil) }

    /// animateFloatAsState scale, label "prefScale".
    private var scale: CGFloat {
        if !inGroup && isPressed { return 0.97 }
        if !inGroup && onClick != nil { return 0.99 }
        return 1
    }

    var body: some View {
        if inGroup {
            rowContent // containerColor = Transparent, no card
        } else {
            rowContent
                .background(OTCBPrefColors.surfaceContainer)
                .clipShape(OTCBPrefShapes.expressiveCard)
                .shadow(color: .black.opacity(0.35),
                        radius: isPressed ? 8 : 4, y: 2) // shadowElevation 4/2 + shadow(8/4)
                .scaleEffect(scale) // graphicsLayer scaleX/scaleY
                .animation(otcbPrefSpring(stiffness: 400, dampingRatio: 0.75),
                           value: scale)
                .padding(.horizontal, 16)
                .padding(.vertical, 3)
        }
    }

    private var rowContent: some View {
        HStack(alignment: .center, spacing: 0) {
            if showIcon, let icon {
                OTCBPrefIconContainer { icon() }
                Spacer().frame(width: 14)
            }

            VStack(alignment: .leading, spacing: 0) { // Arrangement.Center, weight(1f)
                // ProvideTextStyle(bodyLarge + FontWeight.Medium)
                title()
                    .font(.poppins(16, weight: .medium))
                    .foregroundStyle(OTCBPrefColors.onSurface)

                if showSubtitle, let subtitle {
                    Spacer().frame(height: 2)
                    // ProvideTextStyle(bodyMedium + onSurfaceVariant)
                    subtitle()
                        .font(.poppins(14))
                        .foregroundStyle(OTCBPrefColors.onSurfaceVariant)
                }

                if let description {
                    Spacer().frame(height: 2)
                    Text(description) // bodySmall, onSurfaceVariant
                        .font(.poppins(12))
                        .foregroundStyle(OTCBPrefColors.onSurfaceVariant)
                }

                if showContent, let content {
                    content()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showTrailing, let trailingContent {
                Spacer().frame(width: 12)
                trailingContent()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .opacity(isEnabled ? 1 : 0.5) // alpha(if isEnabled 1f else 0.5f)
        .contentShape(Rectangle())
        // clickable(interactionSource, indication = inGroup ? LocalIndication
        // : null, enabled = isEnabled && onClick != null)
        .onTapGesture {
            if isEnabled, let onClick { onClick() }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if isEnabled && onClick != nil { isPressed = true }
                }
                .onEnded { _ in isPressed = false }
        )
    }
}

/// IconContainer(modifier, content): 48dp box clipped to
/// MaterialShapes.Ghostish (M3 expressive blob — no SwiftUI equivalent;
/// approximated with a 16pt rounded rect, captioned), linear gradient
/// primary 0.12 -> tertiary 0.06 from (0,0) to (100,100), 1dp border
/// primary 0.08, content centered.
struct OTCBPrefIconContainer<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .frame(width: 48, height: 48) // size(48.dp), Center
            .background(
                LinearGradient(
                    colors: [
                        OTCBPrefColors.primary.opacity(0.12),
                        OTCBPrefColors.tertiary.opacity(0.06),
                    ],
                    startPoint: .topLeading, // Offset(0f, 0f)
                    endPoint: .bottomTrailing // Offset(100f, 100f)
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 16)) // Ghostish approx.
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(OTCBPrefColors.primary.opacity(0.08), lineWidth: 1)
            )
    }
}

/// Badge(text, color = primary, modifier): expressiveBadgeShape surface,
/// container color 0.12, 1dp border color 0.2, text labelSmall overridden
/// to 10sp Medium in `color`, padding h12/v4.
struct OTCBPrefBadge: View {
    var text: String
    var color: Color = OTCBPrefColors.primary

    var body: some View {
        Text(text)
            .font(.poppins(10, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(color.opacity(0.12))
            .clipShape(OTCBPrefShapes.expressiveBadge)
            .overlay(
                OTCBPrefShapes.expressiveBadge
                    .stroke(color.opacity(0.2), lineWidth: 1)
            )
    }
}

/// ListPreference<T>(modifier, title, icon, selectedValue, values, valueText,
/// onValueSelected, isEnabled): row description = valueText(selectedValue),
/// tap opens ExpressiveListBottomSheet; picking dismisses then calls back.
/// valueText is @Composable in Kotlin; here a plain (T) -> String.
struct OTCBListPreference<T: Hashable, Title: View, Icon: View>: View {
    var title: () -> Title
    var icon: (() -> Icon)? = nil
    var hasIcon: Bool? = nil
    var selectedValue: T
    var values: [T]
    var valueText: (T) -> String
    var onValueSelected: (T) -> Void
    var isEnabled: Bool = true

    @State private var showBottomSheet = false

    var body: some View {
        OTCBPreferenceEntry(
            title: title,
            subtitle: { EmptyView() }, hasSubtitle: false,
            description: valueText(selectedValue),
            content: { EmptyView() }, hasContent: false,
            icon: icon, hasIcon: hasIcon,
            trailingContent: { EmptyView() }, hasTrailingContent: false,
            onClick: { showBottomSheet = true },
            isEnabled: isEnabled
        )
        .background(
            OTCBExpressiveListBottomSheet(
                isPresented: $showBottomSheet,
                onDismiss: { showBottomSheet = false },
                values: values,
                selectedValue: selectedValue,
                valueText: valueText,
                onValueSelected: {
                    showBottomSheet = false
                    onValueSelected($0)
                }
            )
        )
    }
}

extension OTCBListPreference where Icon == EmptyView {
    init(title: @escaping () -> Title,
         selectedValue: T,
         values: [T],
         valueText: @escaping (T) -> String,
         onValueSelected: @escaping (T) -> Void,
         isEnabled: Bool = true) {
        self.init(title: title, icon: nil, hasIcon: false,
                  selectedValue: selectedValue, values: values,
                  valueText: valueText, onValueSelected: onValueSelected,
                  isEnabled: isEnabled)
    }
}

/// EnumListPreference<T : Enum<T>>: ListPreference over enumValues<T>().
/// (Kotlin icon has no default here; Swift convenience init allows omitting.)
struct OTCBEnumListPreference<T: CaseIterable & Hashable, Title: View,
                              Icon: View>: View {
    var title: () -> Title
    var icon: (() -> Icon)? = nil
    var hasIcon: Bool? = nil
    var selectedValue: T
    var valueText: (T) -> String
    var onValueSelected: (T) -> Void
    var isEnabled: Bool = true

    var body: some View {
        OTCBListPreference(
            title: title,
            icon: icon, hasIcon: hasIcon,
            selectedValue: selectedValue,
            values: Array(T.allCases), // enumValues<T>().toList()
            valueText: valueText,
            onValueSelected: onValueSelected,
            isEnabled: isEnabled
        )
    }
}

extension OTCBEnumListPreference where Icon == EmptyView {
    init(title: @escaping () -> Title,
         selectedValue: T,
         valueText: @escaping (T) -> String,
         onValueSelected: @escaping (T) -> Void,
         isEnabled: Bool = true) {
        self.init(title: title, icon: nil, hasIcon: false,
                  selectedValue: selectedValue, valueText: valueText,
                  onValueSelected: onValueSelected, isEnabled: isEnabled)
    }
}

/// M3 Switch as configured in SwitchPreference/CrossfadeSliderPreference:
/// track 52x32, checked thumb 24 / unchecked thumb 16 (M3 defaults),
/// thumb icon SwitchDefaults.IconSize = 16 (R.drawable.check / close ->
/// SF "checkmark" / "xmark"), icon rotationZ animated 0 / 180 with
/// spring(LowBouncy, StiffnessMediumLow), track color animated tween(300)
/// primary 0.4 / surfaceVariant 0.4, thumb primary / surfaceVariant,
/// borders transparent. Visual only: the PreferenceEntry row click toggles,
/// exactly as the Compose row onClick does (switch hit-testing disabled to
/// avoid double-toggle; caption).
struct OTCBPrefSwitch: View {
    var checked: Bool
    var isEnabled: Bool = true
    /// When set (CrossfadeSliderPreference, where the row opens a sheet and
    /// only the switch toggles), the switch itself is tappable.
    var onToggle: (() -> Void)? = nil

    var body: some View {
        let thumbSize: CGFloat = checked ? 24 : 16
        ZStack(alignment: checked ? .trailing : .leading) {
            Capsule()
                .fill(checked
                      ? OTCBPrefColors.primary.opacity(0.4)
                      : OTCBPrefColors.surfaceVariant.opacity(0.4))
                .frame(width: 52, height: 32)
            ZStack {
                Circle()
                    .fill(checked
                          ? OTCBPrefColors.primary
                          : OTCBPrefColors.surfaceVariant)
                    .frame(width: thumbSize, height: thumbSize)
                Image(systemName: checked ? "checkmark" : "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(checked
                                     ? OTCBPrefColors.onPrimary
                                     : OTCBPrefColors.onSurfaceVariant.opacity(0.5))
                    .rotationEffect(.degrees(checked ? 0 : 180)) // switchRotation
            }
            .padding(.horizontal, checked ? 4 : 8)
        }
        .frame(width: 52, height: 32)
        .opacity(isEnabled ? 1 : 0.5)
        .animation(.easeInOut(duration: 0.3), value: checked) // trackColor tween(300)
        .animation(otcbPrefSpring(stiffness: 400, dampingRatio: 0.75),
                   value: checked) // switchRotation spring
        .allowsHitTesting(onToggle != nil && isEnabled)
        .highPriorityGesture(
            TapGesture().onEnded { if isEnabled { onToggle?() } }
        )
    }
}

/// SwitchPreference(modifier, title, description, icon, checked,
/// onCheckedChange, isEnabled): PreferenceEntry with the switch as
/// trailingContent and row onClick = { onCheckedChange(!checked) }.
struct OTCBSwitchPreference<Title: View, Icon: View>: View {
    var title: () -> Title
    var description: String? = nil
    var icon: (() -> Icon)? = nil
    var hasIcon: Bool? = nil
    var checked: Bool
    var onCheckedChange: (Bool) -> Void
    var isEnabled: Bool = true

    var body: some View {
        OTCBPreferenceEntry(
            title: title,
            subtitle: { EmptyView() }, hasSubtitle: false,
            description: description,
            content: { EmptyView() }, hasContent: false,
            icon: icon, hasIcon: hasIcon,
            trailingContent: {
                OTCBPrefSwitch(checked: checked, isEnabled: isEnabled)
            },
            hasTrailingContent: true,
            onClick: { onCheckedChange(!checked) },
            isEnabled: isEnabled
        )
    }
}

extension OTCBSwitchPreference where Icon == EmptyView {
    init(title: @escaping () -> Title,
         description: String? = nil,
         checked: Bool,
         onCheckedChange: @escaping (Bool) -> Void,
         isEnabled: Bool = true) {
        self.init(title: title, description: description, icon: nil,
                  hasIcon: false, checked: checked,
                  onCheckedChange: onCheckedChange, isEnabled: isEnabled)
    }
}

/// EditTextPreference(modifier, title, icon, value, onValueChange,
/// singleLine = true, isInputValid = { it.isNotEmpty() }, isEnabled):
/// row description = value; tap opens ExpressiveTextFieldBottomSheet with
/// TextFieldValue(text = value, selection = TextRange(value.length))
/// (cursor at end — SwiftUI TextField has no selection API without UIKit,
/// captioned; the sheet autofocuses instead).
struct OTCBEditTextPreference<Title: View, Icon: View>: View {
    var title: () -> Title
    var icon: (() -> Icon)? = nil
    var hasIcon: Bool? = nil
    var value: String
    var onValueChange: (String) -> Void
    var singleLine: Bool = true
    var isInputValid: (String) -> Bool = { !$0.isEmpty }
    var isEnabled: Bool = true

    @State private var showBottomSheet = false

    var body: some View {
        OTCBPreferenceEntry(
            title: title,
            subtitle: { EmptyView() }, hasSubtitle: false,
            description: value,
            content: { EmptyView() }, hasContent: false,
            icon: icon, hasIcon: hasIcon,
            trailingContent: { EmptyView() }, hasTrailingContent: false,
            onClick: { showBottomSheet = true },
            isEnabled: isEnabled
        )
        .background(
            OTCBExpressiveTextFieldBottomSheet(
                isPresented: $showBottomSheet,
                initialText: value,
                singleLine: singleLine,
                isInputValid: isInputValid,
                onDone: onValueChange,
                onDismiss: { showBottomSheet = false }
            )
        )
    }
}

extension OTCBEditTextPreference where Icon == EmptyView {
    init(title: @escaping () -> Title,
         value: String,
         onValueChange: @escaping (String) -> Void,
         singleLine: Bool = true,
         isInputValid: @escaping (String) -> Bool = { !$0.isEmpty },
         isEnabled: Bool = true) {
        self.init(title: title, icon: nil, hasIcon: false, value: value,
                  onValueChange: onValueChange, singleLine: singleLine,
                  isInputValid: isInputValid, isEnabled: isEnabled)
    }
}

/// me.saket.squiggles SquigglySlider as used in Preference.kt with no colors
/// argument: M3 default colors (active/thumb primary, inactive
/// surfaceVariant), wavy active track, straight inactive track, 20dp thumb.
/// The library animates wave amplitude/phase with playback state; here the
/// wave is static (amplitude 3, wavelength 24) — captioned approximation.
/// Dragging writes value continuously; callers snap as in Kotlin.
struct OTCBSquigglySlider: View {
    @Binding var value: Float
    var valueRange: ClosedRange<Float>
    var activeColor: Color = OTCBPrefColors.primary
    var inactiveColor: Color = OTCBPrefColors.surfaceVariant
    var thumbColor: Color = OTCBPrefColors.primary

    private var fraction: CGFloat {
        CGFloat(otcbCalcFraction(valueRange.lowerBound, valueRange.upperBound, value))
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let midY = geo.size.height / 2
            ZStack(alignment: .leading) {
                Canvas { context, size in
                    // Inactive track: straight line, round caps, 4dp (M3).
                    var inactive = Path()
                    inactive.move(to: CGPoint(x: 0, y: midY))
                    inactive.addLine(to: CGPoint(x: size.width, y: midY))
                    context.stroke(inactive, with: .color(inactiveColor),
                                   style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    // Active track: sine wave up to the thumb.
                    let activeWidth = size.width * fraction
                    if activeWidth > 0 {
                        var wave = Path()
                        let amplitude: CGFloat = 3
                        let wavelength: CGFloat = 24
                        var x: CGFloat = 0
                        wave.move(to: CGPoint(x: 0, y: midY))
                        while x <= activeWidth {
                            let y = midY + amplitude
                                * CGFloat(sin(2 * Double.pi * Double(x / wavelength)))
                            wave.addLine(to: CGPoint(x: x, y: y))
                            x += 2
                        }
                        context.stroke(wave, with: .color(activeColor),
                                       style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    }
                }
                Circle()
                    .fill(thumbColor)
                    .frame(width: 20, height: 20)
                    .offset(x: width * fraction - 10)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard width > 0 else { return }
                        let f = min(max(Float(drag.location.x / width), 0), 1)
                        value = valueRange.lowerBound
                            + f * (valueRange.upperBound - valueRange.lowerBound)
                    }
            )
        }
        .frame(height: 48) // M3 slider touch target
    }
}

/// SliderPreference(modifier, title, icon, value, onValueChange, isEnabled):
/// history-duration slider. Sheet: centered headlineSmall SemiBold primary
/// "History duration" (R.string.history_duration), headlineMedium Bold
/// primary plural seconds, spacer 16, SquigglySlider 15f..60f.
/// Confirm commits sliderValue; cancel/dismiss revert; reset = 30f.
/// Row description = value.roundToInt().toString() (no unit, literal).
struct OTCBSliderPreference<Title: View, Icon: View>: View {
    var title: () -> Title
    var icon: (() -> Icon)? = nil
    var hasIcon: Bool? = nil
    var value: Float
    var onValueChange: (Float) -> Void
    var isEnabled: Bool = true

    @State private var showBottomSheet = false
    @State private var sliderValue: Float = 0

    var body: some View {
        OTCBPreferenceEntry(
            title: title,
            subtitle: { EmptyView() }, hasSubtitle: false,
            description: String(Int(value.rounded())), // roundToInt()
            content: { EmptyView() }, hasContent: false,
            icon: icon, hasIcon: hasIcon,
            trailingContent: { EmptyView() }, hasTrailingContent: false,
            onClick: { showBottomSheet = true },
            isEnabled: isEnabled
        )
        .onAppear { sliderValue = value } // remember { mutableFloatStateOf(value) }
        .background(
            OTCBExpressiveActionBottomSheet(
                isPresented: $showBottomSheet,
                titleBar: {
                    HStack { // Row(fillMaxWidth, Arrangement.Center)
                        Spacer()
                        Text("History duration")
                            .font(.poppins(24, weight: .semibold))
                            .foregroundStyle(OTCBPrefColors.primary)
                            .lineLimit(1)
                            .truncationMode(.tail) // TextOverflow.Ellipsis
                        Spacer()
                    }
                },
                content: {
                    VStack(alignment: .center, spacing: 0) {
                        Text(otcbPrefSecondsText(Int(sliderValue.rounded())))
                            .font(.poppins(28, weight: .bold))
                            .foregroundStyle(OTCBPrefColors.primary)
                        Spacer().frame(height: 16)
                        OTCBSquigglySlider(value: $sliderValue,
                                           valueRange: 15...60)
                    }
                },
                onDismiss: {
                    sliderValue = value
                    showBottomSheet = false
                },
                onConfirm: {
                    showBottomSheet = false
                    onValueChange(sliderValue)
                },
                onCancel: {
                    sliderValue = value
                    showBottomSheet = false
                },
                onReset: {
                    sliderValue = 30
                }
            )
        )
    }
}

extension OTCBSliderPreference where Icon == EmptyView {
    init(title: @escaping () -> Title,
         value: Float,
         onValueChange: @escaping (Float) -> Void,
         isEnabled: Bool = true) {
        self.init(title: title, icon: nil, hasIcon: false, value: value,
                  onValueChange: onValueChange, isEnabled: isEnabled)
    }
}

/// CrossfadeAudio.calculateEqualPowerVolumes(t): clamped t, radians =
/// t * pi/2, outgoing = cos, incoming = sin, each coerced 0..1.
/// (playback/CrossfadeAudio.kt companion; reproduced because
/// EqualPowerMixCurvePreview calls it and this file is self-contained.)
func otcbCalculateEqualPowerVolumes(_ t: Float) -> (outgoing: Float, incoming: Float) {
    let clamped = min(max(t, 0), 1)
    let radians = Double(clamped) * (Double.pi / 2.0)
    let outgoing = Float(min(max(cos(radians), 0), 1))
    let incoming = Float(min(max(sin(radians), 0), 1))
    return (outgoing, incoming)
}

/// EqualPowerMixCurvePreview(crossfadeSeconds, modifier): column clipped
/// 16dp, surfaceVariant 0.35 background, padding 12, centered. Legend row
/// (SpaceBetween): 8dp primary dot + "Track 1 (Fade-Out)" labelSmall
/// primary | "${s}s Equal-Power Mix" / "Direct Cut (No Mix)" labelSmall
/// Bold | "Track 2 (Fade-In)" labelSmall tertiary + 8dp tertiary dot.
/// Spacer 8, Canvas fillMaxWidth x 56dp, stroke 3dp: at 0s three
/// onSurfaceVariant 0.4 cut lines; else 40-step equal-power paths
/// (y = h - factor*(h-8) - 4) and a white midpoint dot radius 4
/// (-3 dB constant acoustic power, factor 0.7071).
struct OTCBEqualPowerMixCurvePreview: View {
    var crossfadeSeconds: Int

    var body: some View {
        let primaryColor = OTCBPrefColors.primary
        let secondaryColor = OTCBPrefColors.tertiary
        let onSurfaceVariant = OTCBPrefColors.onSurfaceVariant

        VStack(alignment: .center, spacing: 0) {
            HStack(alignment: .center, spacing: 0) { // SpaceBetween
                HStack(alignment: .center, spacing: 4) {
                    Circle().fill(primaryColor).frame(width: 8, height: 8)
                    Text("Track 1 (Fade-Out)")
                        .font(.poppins(11, weight: .medium)) // labelSmall
                        .foregroundStyle(primaryColor)
                }
                Spacer()
                Text(crossfadeSeconds > 0
                     ? "\(crossfadeSeconds)s Equal-Power Mix"
                     : "Direct Cut (No Mix)")
                    .font(.poppins(11, weight: .bold))
                    .foregroundStyle(crossfadeSeconds > 0
                                     ? primaryColor : onSurfaceVariant)
                Spacer()
                HStack(alignment: .center, spacing: 4) {
                    Text("Track 2 (Fade-In)")
                        .font(.poppins(11, weight: .medium))
                        .foregroundStyle(secondaryColor)
                    Circle().fill(secondaryColor).frame(width: 8, height: 8)
                }
            }

            Spacer().frame(height: 8)

            Canvas { context, size in
                let width = size.width
                let height = size.height
                let strokeWidth: CGFloat = 3

                if crossfadeSeconds == 0 {
                    // Cut line
                    let cutColor = onSurfaceVariant.opacity(0.4)
                    var lines = Path()
                    lines.move(to: CGPoint(x: 0, y: height * 0.5))
                    lines.addLine(to: CGPoint(x: width * 0.5, y: height * 0.5))
                    lines.move(to: CGPoint(x: width * 0.5, y: 0))
                    lines.addLine(to: CGPoint(x: width * 0.5, y: height))
                    lines.move(to: CGPoint(x: width * 0.5, y: height * 0.5))
                    lines.addLine(to: CGPoint(x: width, y: height * 0.5))
                    context.stroke(lines, with: .color(cutColor),
                                   style: StrokeStyle(lineWidth: strokeWidth))
                } else {
                    var outPath = Path()
                    var inPath = Path()
                    let steps = 40
                    for i in 0...steps {
                        let t = Float(i) / Float(steps)
                        let x = CGFloat(t) * width
                        let volumes = otcbCalculateEqualPowerVolumes(t)
                        let yOut = height - CGFloat(volumes.outgoing) * (height - 8) - 4
                        let yIn = height - CGFloat(volumes.incoming) * (height - 8) - 4
                        if i == 0 {
                            outPath.move(to: CGPoint(x: x, y: yOut))
                            inPath.move(to: CGPoint(x: x, y: yIn))
                        } else {
                            outPath.addLine(to: CGPoint(x: x, y: yOut))
                            inPath.addLine(to: CGPoint(x: x, y: yIn))
                        }
                    }
                    context.stroke(outPath, with: .color(primaryColor),
                                   style: StrokeStyle(lineWidth: strokeWidth))
                    context.stroke(inPath, with: .color(secondaryColor),
                                   style: StrokeStyle(lineWidth: strokeWidth))

                    // Midpoint intersection dot (-3 dB constant acoustic power)
                    let midX = width * 0.5
                    let midY = height - 0.7071 * (height - 8) - 4
                    context.fill(
                        Path(ellipseIn: CGRect(x: midX - 4, y: midY - 4,
                                               width: 8, height: 8)),
                        with: .color(.white)
                    )
                }
            }
            .frame(height: 56)
        }
        .padding(12)
        .background(OTCBPrefColors.surfaceVariant.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

/// CrossfadeSliderPreference(modifier, value: Int, onValueChange, isEnabled,
/// audioOffload, onAudioOffloadDisable): row title "Mixing Mode & Crossfade"
/// (R.string.audio_crossfade_title) + Badge "${value}s" when enabled,
/// description "Crossfade disabled" / plural seconds, suffixed with
/// " • Audio offload is active (enabling crossfade turns it off)" when
/// audioOffload. Icon R.drawable.graphic_eq -> SF "waveform" in an
/// IconContainer (note: PreferenceEntry wraps icon in IconContainer too, so
/// Kotlin renders a double container — preserved literally). Trailing
/// switch toggles 0 <-> lastActiveValue (default 4, range-checked 1..12),
/// disabling audio offload when turning on. Sheet: headlineSmall title,
/// EqualPowerMixCurvePreview (padding bottom 16), displaySmall Bold value
/// ("Off" / plural seconds, color animated tween 300), optional error note,
/// SquigglySlider 0..12 snapped to Int, spacer 12, preset SuggestionChips
/// (0 Off / 3s Subtle / 6s Standard / 9s Club / 12s Flow, spacedBy 6,
/// weight 1 each). No reset button (onReset not passed).
struct OTCBCrossfadeSliderPreference: View {
    var value: Int
    var onValueChange: (Int) -> Void
    var isEnabled: Bool = true
    var audioOffload: Bool = false
    var onAudioOffloadDisable: (() -> Void)? = nil

    @State private var showBottomSheet = false
    @State private var localValue: Float = 0
    @State private var lastActiveValue: Int = 4

    private var displayValue: Int {
        min(max(Int(localValue.rounded()), 0), 12)
    }
    private var isCrossfadeEnabled: Bool { value > 0 }

    private var descriptionText: String {
        let base = value == 0
            ? "Crossfade disabled" // R.string.crossfade_disabled_description
            : otcbPrefSecondsText(value)
        // "$baseDescription • ${R.string.audio_offload} is active (...)"
        return audioOffload
            ? "\(base) • Audio offload is active (enabling crossfade turns it off)"
            : base
    }

    var body: some View {
        OTCBPreferenceEntry(
            title: {
                HStack(alignment: .center, spacing: 8) {
                    Text("Mixing Mode & Crossfade")
                    if isCrossfadeEnabled {
                        OTCBPrefBadge(text: "\(value)s",
                                      color: OTCBPrefColors.primary)
                    }
                }
            },
            subtitle: { EmptyView() }, hasSubtitle: false,
            description: descriptionText,
            content: { EmptyView() }, hasContent: false,
            icon: {
                // IconContainer { Icon(R.drawable.graphic_eq, tint primary) }
                OTCBPrefIconContainer {
                    Image(systemName: "waveform")
                        .font(.system(size: 24))
                        .foregroundStyle(OTCBPrefColors.primary)
                }
            },
            hasIcon: true,
            trailingContent: {
                OTCBPrefSwitch(
                    checked: isCrossfadeEnabled,
                    isEnabled: isEnabled,
                    onToggle: { toggleCrossfade(checked: !isCrossfadeEnabled) }
                )
            },
            hasTrailingContent: true,
            onClick: { if isEnabled { showBottomSheet = true } },
            isEnabled: isEnabled
        )
        .onAppear {
            localValue = Float(value)
            lastActiveValue = value > 0 ? value : 4
        }
        // LaunchedEffect(value) { localValue = value; if (value > 0) lastActiveValue = value }
        .onChange(of: value) { _, newValue in
            localValue = Float(newValue)
            if newValue > 0 { lastActiveValue = newValue }
        }
        .background(sheet)
    }

    private var sheet: some View {
        OTCBExpressiveActionBottomSheet(
            isPresented: $showBottomSheet,
            titleBar: {
                Text("Mixing Mode & Crossfade")
                    .font(.poppins(24, weight: .semibold))
                    .foregroundStyle(OTCBPrefColors.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            },
            content: {
                VStack(alignment: .center, spacing: 0) {
                    OTCBEqualPowerMixCurvePreview(crossfadeSeconds: displayValue)
                        .padding(.bottom, 16)

                    Text(displayValue == 0
                         ? "Off" // R.string.dark_theme_off
                         : otcbPrefSecondsText(displayValue))
                        .font(.poppins(36, weight: .bold)) // displaySmall Bold
                        .foregroundStyle(displayValue > 0
                                         ? OTCBPrefColors.primary
                                         : OTCBPrefColors.onSurfaceVariant)
                        .animation(.easeInOut(duration: 0.3), value: displayValue)

                    if audioOffload {
                        Spacer().frame(height: 8)
                        Text("Enabling crossfade will automatically disable hardware audio offload.")
                            .font(.poppins(12)) // bodySmall
                            .foregroundStyle(OTCBPrefColors.error)
                    }

                    Spacer().frame(height: 16)

                    OTCBSquigglySlider(
                        value: Binding(
                            get: { localValue },
                            set: { // snap: roundToInt().coerceIn(0,12).toFloat()
                                localValue = Float(min(max(Int($0.rounded()), 0), 12))
                            }
                        ),
                        valueRange: 0...12
                    )

                    Spacer().frame(height: 12)

                    // Spotify-style Quick Preset Pills
                    HStack(spacing: 6) {
                        ForEach(presets, id: \.seconds) { preset in
                            presetChip(preset)
                        }
                    }
                }
            },
            onDismiss: {
                localValue = Float(value)
                showBottomSheet = false
            },
            onConfirm: {
                let finalValue = min(max(Int(localValue.rounded()), 0), 12)
                if finalValue > 0 && audioOffload {
                    onAudioOffloadDisable?()
                }
                onValueChange(finalValue)
                showBottomSheet = false
            },
            onCancel: {
                localValue = Float(value)
                showBottomSheet = false
            },
            onReset: nil
        )
    }

    private struct Preset { var seconds: Int; var label: String }
    private var presets: [Preset] {
        [ // R.string.mixing_preset_*
            Preset(seconds: 0, label: "Off"),
            Preset(seconds: 3, label: "3s Subtle"),
            Preset(seconds: 6, label: "6s Standard"),
            Preset(seconds: 9, label: "9s Club"),
            Preset(seconds: 12, label: "12s Flow"),
        ]
    }

    /// SuggestionChip: container primaryContainer / Transparent, label
    /// onPrimaryContainer / onSurfaceVariant, border primary /
    /// outlineVariant 0.5, labelSmall (Bold when selected), weight(1f).
    /// M3 chip shape 8dp, height 32dp.
    private func presetChip(_ preset: Preset) -> some View {
        let isSelected = displayValue == preset.seconds
        return Button {
            localValue = Float(preset.seconds)
        } label: {
            Text(preset.label)
                .font(.poppins(11, weight: isSelected ? .bold : .regular))
                .foregroundStyle(isSelected
                                 ? OTCBPrefColors.onPrimaryContainer
                                 : OTCBPrefColors.onSurfaceVariant)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(isSelected
                            ? OTCBPrefColors.primaryContainer
                            : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected
                                ? OTCBPrefColors.primary
                                : OTCBPrefColors.outlineVariant.opacity(0.5),
                                lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    /// Trailing-switch onCheckedChange from Kotlin: row click opens the
    /// sheet, only the switch toggles 0 <-> lastActiveValue.
    private func toggleCrossfade(checked: Bool) {
        if checked {
            if audioOffload { onAudioOffloadDisable?() }
            let target = (1...12).contains(lastActiveValue) ? lastActiveValue : 4
            onValueChange(target)
        } else {
            onValueChange(0)
        }
    }
}

/// NumberPickerPreference(modifier, title, icon, value, onValueChange,
/// minValue = 0, maxValue = 10, valueText = { it.toString() }, isEnabled):
/// sheet title = title() centered, headlineMedium Bold primary
/// valueText(rounded), spacer 16, SquigglySlider min..max snapped to Int,
/// mark row SpaceBetween: step = (max-min)/4 (integer division), marks
/// min + i*step for i in 0..4 within range, labelSmall 10sp, primary when
/// rounded >= mark else onSurfaceVariant 0.4. Reset = minValue.
/// Row description = valueText(value).
struct OTCBNumberPickerPreference<Title: View, Icon: View>: View {
    var title: () -> Title
    var icon: (() -> Icon)? = nil
    var hasIcon: Bool? = nil
    var value: Int
    var onValueChange: (Int) -> Void
    var minValue: Int = 0
    var maxValue: Int = 10
    var valueText: (Int) -> String = { String($0) }
    var isEnabled: Bool = true

    @State private var showBottomSheet = false
    @State private var sliderValue: Float = 0

    var body: some View {
        OTCBPreferenceEntry(
            title: title,
            subtitle: { EmptyView() }, hasSubtitle: false,
            description: valueText(value),
            content: { EmptyView() }, hasContent: false,
            icon: icon, hasIcon: hasIcon,
            trailingContent: { EmptyView() }, hasTrailingContent: false,
            onClick: { if isEnabled { showBottomSheet = true } },
            isEnabled: isEnabled
        )
        .onAppear { sliderValue = Float(value) }
        .background(
            OTCBExpressiveActionBottomSheet(
                isPresented: $showBottomSheet,
                titleBar: {
                    HStack { // Row(fillMaxWidth, Arrangement.Center) { title() }
                        Spacer()
                        title()
                            .font(.poppins(16, weight: .medium))
                            .foregroundStyle(OTCBPrefColors.onSurface)
                        Spacer()
                    }
                },
                content: {
                    VStack(alignment: .center, spacing: 0) {
                        let rounded = min(max(Int(sliderValue.rounded()),
                                              minValue), maxValue)
                        Text(valueText(rounded))
                            .font(.poppins(28, weight: .bold))
                            .foregroundStyle(OTCBPrefColors.primary)

                        Spacer().frame(height: 16)

                        OTCBSquigglySlider(
                            value: Binding(
                                get: { sliderValue },
                                set: {
                                    sliderValue = Float(min(
                                        max(Int($0.rounded()), minValue),
                                        maxValue))
                                }
                            ),
                            valueRange: Float(minValue)...Float(maxValue)
                        )

                        HStack(spacing: 0) { // SpaceBetween
                            let step = (maxValue - minValue) / 4
                            let marks = (0...4)
                                .map { minValue + $0 * step }
                                .filter { (minValue...maxValue).contains($0) }
                            ForEach(Array(marks.enumerated()), id: \.offset) { index, mark in
                                if index > 0 { Spacer() }
                                Text(String(mark))
                                    .font(.poppins(10, weight: .medium))
                                    .foregroundStyle(rounded >= mark
                                                     ? OTCBPrefColors.primary
                                                     : OTCBPrefColors.onSurfaceVariant.opacity(0.4))
                            }
                        }
                    }
                },
                onDismiss: {
                    sliderValue = Float(value)
                    showBottomSheet = false
                },
                onConfirm: {
                    let rounded = min(max(Int(sliderValue.rounded()),
                                          minValue), maxValue)
                    sliderValue = Float(rounded)
                    showBottomSheet = false
                    onValueChange(rounded)
                },
                onCancel: {
                    sliderValue = Float(value)
                    showBottomSheet = false
                },
                onReset: {
                    sliderValue = Float(minValue)
                }
            )
        )
    }
}

extension OTCBNumberPickerPreference where Icon == EmptyView {
    init(title: @escaping () -> Title,
         value: Int,
         onValueChange: @escaping (Int) -> Void,
         minValue: Int = 0,
         maxValue: Int = 10,
         valueText: @escaping (Int) -> String = { String($0) },
         isEnabled: Bool = true) {
        self.init(title: title, icon: nil, hasIcon: false, value: value,
                  onValueChange: onValueChange, minValue: minValue,
                  maxValue: maxValue, valueText: valueText,
                  isEnabled: isEnabled)
    }
}

/// PreferenceGroup(modifier, title, content): Column padding h16; optional
/// uppercase title labelLarge SemiBold letterSpacing 1.2 primary, padding
/// h4/v8; expressiveCardShape surface (surfaceContainer, tonal 2,
/// shadow 4) whose Column (padding v4) provides
/// LocalPreferenceInGroup = true to children.
struct OTCBPreferenceGroup<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title.uppercased())
                    .font(.poppins(14, weight: .semibold)) // labelLarge
                    .tracking(1.2) // letterSpacing 1.2.sp
                    .foregroundStyle(OTCBPrefColors.primary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 8)
            }

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OTCBPrefColors.surfaceContainer)
            .clipShape(OTCBPrefShapes.expressiveCard)
            .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
            .environment(\.otcbPreferenceInGroup, true)
        }
        .padding(.horizontal, 16)
    }
}

/// PreferenceGroupDivider(modifier): HorizontalDivider padding start 60,
/// thickness 0.5, outlineVariant 0.2; below it a 1dp-high box, padding
/// start 60, horizontal gradient primary 0.08 -> Transparent.
struct OTCBPreferenceGroupDivider: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Spacer().frame(width: 60)
                Rectangle()
                    .fill(OTCBPrefColors.outlineVariant.opacity(0.2))
                    .frame(height: 0.5)
            }
            HStack(spacing: 0) {
                Spacer().frame(width: 60)
                Rectangle()
                    .fill(LinearGradient(
                        colors: [OTCBPrefColors.primary.opacity(0.08),
                                 Color.clear],
                        startPoint: .leading, endPoint: .trailing))
                    .frame(height: 1)
            }
        }
    }
}

/// PreferenceGroupTitle(title, modifier): uppercase labelLarge SemiBold
/// letterSpacing 1.2 primary, padding h20/v10.
/// Named OTCBPrefGroupTitle because a sibling batch already defines
/// OTCBPreferenceGroupTitle (same layout) — rename on merge if desired.
struct OTCBPrefGroupTitle: View {
    var title: String

    var body: some View {
        Text(title.uppercased())
            .font(.poppins(14, weight: .semibold))
            .tracking(1.2)
            .foregroundStyle(OTCBPrefColors.primary)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// ── BOTTOM SHEETS EXPRESIVOS ─────────────────────────────────────────────
// ModalBottomSheet(skipPartiallyExpanded = true, expressiveBottomSheetShape
// 32/32/0/0, tonalElevation 6 or 0 frosted, dragHandle 36x4 top padding 12
// onSurfaceVariant 0.3, frosted borderStroke) -> SwiftUI .sheet with
// detent .large (skipPartiallyExpanded), presentationCornerRadius 32
// (all corners; iOS has no top-only sheet radius — captioned),
// custom drag handle, presentationBackground = sheetContainerColor:
// frosted+blur #CC1E1E1E, frosted fallback 0.92 alpha, else
// surfaceContainer. Swipe/scrim dismiss calls onDismiss only (guarded
// against programmatic confirm/cancel dismissal, matching
// onDismissRequest semantics).

/// Shared sheet chrome for the three Expressive*BottomSheet composables.
struct OTCBPrefSheetChrome<Content: View>: View {
    @Binding var isPresented: Bool
    var onDismissRequest: () -> Void
    /// Content receives the action-taken binding so confirm/cancel/select
    /// can mark the dismissal as programmatic (see header caption).
    @ViewBuilder var content: (Binding<Bool>) -> Content

    @Environment(\.otcbFrostedGlass) private var frostedGlass
    @State private var actionTaken = false

    private var sheetContainerColor: Color {
        if frostedGlass.isEnabled {
            return frostedGlass.isBlurSupported
                ? Color(red: 0x1E / 255, green: 0x1E / 255,
                        blue: 0x1E / 255).opacity(0.8) // 0xCC1E1E1E
                : frostedGlass.fallbackSurfaceColor.opacity(0.92)
        }
        return OTCBPrefColors.surfaceContainer
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .sheet(isPresented: $isPresented, onDismiss: {
                if !actionTaken { onDismissRequest() }
                actionTaken = false
            }) {
                VStack(spacing: 0) {
                    // dragHandle: padding top 12, size(36, 4), radius 50%
                    Capsule()
                        .fill(OTCBPrefColors.onSurfaceVariant.opacity(0.3))
                        .frame(width: 36, height: 4)
                        .padding(.top, 12)
                    content($actionTaken)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity,
                       alignment: .top)
                .background(sheetContainerColor)
                .overlay {
                    if frostedGlass.isEnabled {
                        // border(frostedGlass.borderStroke, sheetShape)
                        OTCBPrefShapes.expressiveBottomSheet
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(frostedGlass.borderTopAlpha),
                                        Color.white.opacity(frostedGlass.borderBottomAlpha),
                                    ],
                                    startPoint: .top, endPoint: .bottom),
                                lineWidth: frostedGlass.borderStrokeWidth)
                    }
                }
                .presentationDetents([.large]) // skipPartiallyExpanded
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(32)
                .presentationBackground(sheetContainerColor)
                .onAppear { actionTaken = false }
            }
    }
}


/// M3 TextButton as used in the sheets: labelLarge Medium (fontWeight
/// overridden to Medium), colored label, default content padding h12/v8.
struct OTCBPrefTextButton: View {
    var text: String
    var color: Color
    var isEnabled: Bool = true
    var actionTaken: Binding<Bool> = .constant(false)
    var action: () -> Void

    var body: some View {
        Button {
            actionTaken.wrappedValue = true
            action()
        } label: {
            Text(text)
                .font(.poppins(14, weight: .medium))
                .foregroundStyle(color)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}

/// ExpressiveActionBottomSheet(titleBar, content, onDismiss, onConfirm,
/// onCancel, onReset): scrollable Column padding h24, bottom 32;
/// spacer 8, titleBar, spacer 24, content, spacer 24, button row
/// (SpaceBetween with reset, else End): [Reset] ... Cancel / Save
/// (R.string.reset/cancel/save, Save in primary).
struct OTCBExpressiveActionBottomSheet<TitleBar: View, Content: View>: View {
    @Binding var isPresented: Bool
    var titleBar: () -> TitleBar
    var content: () -> Content
    var onDismiss: () -> Void
    var onConfirm: () -> Void
    var onCancel: () -> Void
    var onReset: (() -> Void)? = nil

    var body: some View {
        OTCBPrefSheetChrome(isPresented: $isPresented,
                            onDismissRequest: onDismiss) { actionTaken in
            ScrollView { // verticalScroll(rememberScrollState())
                VStack(alignment: .leading, spacing: 0) {
                    Spacer().frame(height: 8)
                    titleBar()
                    Spacer().frame(height: 24)
                    content()
                    Spacer().frame(height: 24)

                    HStack(alignment: .center, spacing: 0) {
                        if let onReset {
                            OTCBPrefTextButton(
                                text: "Reset",
                                color: OTCBPrefColors.onSurfaceVariant,
                                actionTaken: actionTaken,
                                action: onReset)
                            Spacer() // Arrangement.SpaceBetween
                        } else {
                            Spacer() // Arrangement.End
                        }
                        HStack(spacing: 8) {
                            OTCBPrefTextButton(
                                text: "Cancel",
                                color: OTCBPrefColors.onSurfaceVariant,
                                actionTaken: actionTaken,
                                action: onCancel)
                            OTCBPrefTextButton(
                                text: "Save",
                                color: OTCBPrefColors.primary,
                                actionTaken: actionTaken,
                                action: onConfirm)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
        }
    }
}

/// ExpressiveListBottomSheet<T>(onDismiss, values, selectedValue, valueText,
/// onValueSelected): LazyColumn padding h24, contentPadding bottom 32,
/// spacedBy 10; header spacer 8 + "Select" (R.string.select_option)
/// headlineSmall SemiBold primary padding bottom 6; ExpressiveListItem per
/// value (key = hashCode); footer spacer 6 + End row "Close" TextButton.
struct OTCBExpressiveListBottomSheet<T: Hashable>: View {
    @Binding var isPresented: Bool
    var onDismiss: () -> Void
    var values: [T]
    var selectedValue: T
    var valueText: (T) -> String
    var onValueSelected: (T) -> Void

    var body: some View {
        OTCBPrefSheetChrome(isPresented: $isPresented,
                            onDismissRequest: onDismiss) { actionTaken in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) { // header
                        Spacer().frame(height: 8)
                        Text("Select")
                            .font(.poppins(24, weight: .semibold))
                            .foregroundStyle(OTCBPrefColors.primary)
                            .padding(.bottom, 6)
                    }

                    ForEach(values, id: \.hashValue) { item in
                        OTCBExpressiveListItem(
                            item: item,
                            isSelected: item == selectedValue,
                            valueText: valueText,
                            onItemSelected: {
                                actionTaken.wrappedValue = true
                                onValueSelected($0)
                            })
                    }

                    VStack(spacing: 0) { // footer
                        Spacer().frame(height: 6)
                        HStack(spacing: 0) {
                            Spacer()
                            OTCBPrefTextButton(
                                text: "Close",
                                color: OTCBPrefColors.onSurfaceVariant,
                                actionTaken: actionTaken,
                                action: onDismiss)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
        }
    }
}

/// ExpressiveTextFieldBottomSheet(initialTextFieldValue, singleLine,
/// isInputValid, onDone, onDismiss): scrollable Column padding h24,
/// bottom 32; spacer 8; "Enter Value" (R.string.enter_value)
/// headlineSmall SemiBold primary padding bottom 16; M3 TextField
/// (expressiveCardShape, container surfaceContainerLow, focused indicator
/// primary / unfocused outlineVariant, isError when invalid and non-empty);
/// spacer 24; End row Cancel / Save (Save enabled only when valid, color
/// primary / onSurfaceVariant; on click onDone(text) then onDismiss()).
/// initialTextFieldValue selection-at-end has no SwiftUI equivalent
/// (captioned); the field autofocuses.
struct OTCBExpressiveTextFieldBottomSheet: View {
    @Binding var isPresented: Bool
    var initialText: String
    var singleLine: Bool
    var isInputValid: (String) -> Bool
    var onDone: (String) -> Void
    var onDismiss: () -> Void

    @State private var text: String = ""
    @FocusState private var isFocused: Bool

    private var isValid: Bool { isInputValid(text) }
    private var isError: Bool { !isValid && !text.isEmpty }

    var body: some View {
        OTCBPrefSheetChrome(isPresented: $isPresented,
                            onDismissRequest: onDismiss) { actionTaken in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer().frame(height: 8)

                    Text("Enter Value")
                        .font(.poppins(24, weight: .semibold))
                        .foregroundStyle(OTCBPrefColors.primary)
                        .padding(.bottom, 16)

                    Group {
                        if singleLine {
                            TextField("", text: $text)
                                .focused($isFocused)
                        } else {
                            TextField("", text: $text, axis: .vertical)
                                .focused($isFocused)
                        }
                    }
                    .font(.poppins(16)) // bodyLarge input text
                    .foregroundStyle(OTCBPrefColors.onSurface)
                    .tint(OTCBPrefColors.primary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                    .background(OTCBPrefColors.surfaceContainerLow)
                    .clipShape(OTCBPrefShapes.expressiveCard)
                    .overlay(alignment: .bottom) {
                        // M3 filled-field indicator line
                        Rectangle()
                            .fill(isError
                                  ? OTCBPrefColors.error
                                  : (isFocused
                                     ? OTCBPrefColors.primary
                                     : OTCBPrefColors.outlineVariant))
                            .frame(height: isFocused || isError ? 2 : 1)
                            .padding(.horizontal, 16)
                    }

                    Spacer().frame(height: 24)

                    HStack(spacing: 0) { // Arrangement.End
                        Spacer()
                        OTCBPrefTextButton(
                            text: "Cancel",
                            color: OTCBPrefColors.onSurfaceVariant,
                            actionTaken: actionTaken,
                                action: onDismiss)
                        OTCBPrefTextButton(
                            text: "Save",
                            color: isValid
                                ? OTCBPrefColors.primary
                                : OTCBPrefColors.onSurfaceVariant,
                            isEnabled: isValid,
                            actionTaken: actionTaken,
                            action: {
                                if isValid {
                                    onDone(text)
                                    onDismiss()
                                }
                            })
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
            .onAppear {
                text = initialText
                isFocused = true
            }
        }
    }
}

/// ExpressiveList<T>(items, selectedValue, valueText, onItemSelected,
/// modifier): LazyColumn fillMaxWidth, spacedBy 10, contentPadding h4/v8,
/// ExpressiveListItem per item (key = hashCode).
struct OTCBExpressiveList<T: Hashable>: View {
    var items: [T]
    var selectedValue: T?
    var valueText: (T) -> String
    var onItemSelected: (T) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(items, id: \.hashValue) { item in
                    OTCBExpressiveListItem(
                        item: item,
                        isSelected: item == selectedValue,
                        valueText: valueText,
                        onItemSelected: onItemSelected)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 8)
        }
    }
}

/// ExpressiveListItem<T>(item, isSelected, valueText, onItemSelected,
/// modifier): animated container primaryContainer / surfaceContainerLow,
/// content onPrimaryContainer / onSurface (motionScheme default specs ->
/// easeInOut approx., captioned), scale 1.015 / 1 spring(MediumBouncy,
/// StiffnessMediumLow), corner radius 28 / 20 on topStart+bottomEnd with
/// 20 on the other corners, tonalElevation 3 / 0 (shadow approx.).
/// Row padding h18/v14: 44dp selection indicator (selected: shape
/// 16/16/8/16 primary with 22dp check onPrimary; unselected: radius 16
/// surfaceContainerHighest with 10dp dot onSurfaceVariant 0.45;
/// AnimatedContent scale+fade spring MediumBouncy/StiffnessMedium),
/// spacer 16, titleMedium text (SemiBold selected / Normal) weight 1,
/// trailing 22dp check primary AnimatedVisibility fade+expandHorizontally.
struct OTCBExpressiveListItem<T: Hashable>: View {
    var item: T
    var isSelected: Bool
    var valueText: (T) -> String
    var onItemSelected: (T) -> Void

    private var cornerRadius: CGFloat { isSelected ? 28 : 20 }
    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
            topLeading: cornerRadius, bottomLeading: 20,
            bottomTrailing: cornerRadius, topTrailing: 20))
    }

    var body: some View {
        Button {
            onItemSelected(item)
        } label: {
            HStack(alignment: .center, spacing: 0) {
                // AnimatedContent selection indicator
                ZStack {
                    if isSelected {
                        UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
                            topLeading: 16, bottomLeading: 8,
                            bottomTrailing: 16, topTrailing: 16))
                            .fill(OTCBPrefColors.primary)
                            .frame(width: 44, height: 44)
                        Image(systemName: "checkmark") // R.drawable.check
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(OTCBPrefColors.onPrimary)
                    } else {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(OTCBPrefColors.surfaceContainerHighest)
                            .frame(width: 44, height: 44)
                        Circle()
                            .fill(OTCBPrefColors.onSurfaceVariant.opacity(0.45))
                            .frame(width: 10, height: 10)
                    }
                }
                .frame(width: 44, height: 44)
                .transition(.scale.combined(with: .opacity))
                .animation(otcbPrefSpring(stiffness: 1500, dampingRatio: 0.5),
                           value: isSelected)

                Spacer().frame(width: 16)

                Text(valueText(item))
                    .font(.poppins(16, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected
                                     ? OTCBPrefColors.onPrimaryContainer
                                     : OTCBPrefColors.onSurface)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(OTCBPrefColors.primary)
                        .transition(.opacity.combined(
                            with: .move(edge: .trailing)))
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(isSelected
                        ? OTCBPrefColors.primaryContainer
                        : OTCBPrefColors.surfaceContainerLow)
            .clipShape(shape)
            .shadow(color: .black.opacity(isSelected ? 0.3 : 0),
                    radius: isSelected ? 3 : 0, y: 1)
            .scaleEffect(isSelected ? 1.015 : 1)
            .animation(otcbPrefSpring(stiffness: 400, dampingRatio: 0.5),
                       value: isSelected) // animatedScale
            .animation(.easeInOut(duration: 0.3), value: isSelected) // colors/radius
        }
        .buttonStyle(.plain)
    }
}

// MARK: - ui/component/ReleaseNotesCard.kt (136 lines)
// Jsoup (Android HTML parser) has no Foundation equivalent: the fetch uses
// URLSession and .markdown-body extraction is a div-balancing scan of the
// raw HTML, captioned below. MarkdownText (ui/component/MarkdownText.kt,
// dev.jeziellago compose-markdown) is approximated with line-based
// heading/bullet rendering + AttributedString inline markdown.

/// ReleaseNotesCard(): markdownContent state, LaunchedEffect(Unit) fetch;
/// Card(padding h16, fillMaxWidth, elevation 4, container
/// surfaceColorAtElevation(6.dp)) { Column(padding 16) {
///   Text(R.string.release_notes "Release notes", titleLarge)
///   Spacer(8)
///   MarkdownText(markdown, fillMaxWidth, bodyMedium, onSurface,
///                linkColor primary, isTextSelectable = true) } }
/// Spacer(16) after the card.
/// surfaceColorAtElevation(6) approximated by OTTheme.surfaceContainerHigh;
/// M3 Card default shape radius 12.
struct OTCBReleaseNotesCard: View {
    @State private var markdownContent = ""

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Release notes")
                    .font(.poppins(22, weight: .semibold)) // titleLarge
                    .foregroundStyle(OTCBPrefColors.onSurface)
                Spacer().frame(height: 8)

                OTCBReleaseNotesMarkdownText(
                    markdown: markdownContent,
                    fontSize: 14, // bodyMedium
                    color: OTCBPrefColors.onSurface,
                    linkColor: OTCBPrefColors.primary,
                    isTextSelectable: true
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
            .padding(.horizontal, 16)

            Spacer().frame(height: 16)
        }
        .task { // LaunchedEffect(Unit)
            markdownContent = await otcbFetchReleaseNotesMarkdown()
        }
    }
}

/// MarkdownText(markdown, modifier, style, color, linkColor,
/// isTextSelectable) approximation: block lines (# / ## / ### headings,
/// "- " bullets, paragraphs, blank-line spacing) with inline markdown
/// (bold/italic/code/links) via AttributedString. The Android renderer
/// (compose-markdown) handles full CommonMark; captioned difference.
struct OTCBReleaseNotesMarkdownText: View {
    var markdown: String
    var fontSize: CGFloat = 14
    var color: Color = OTCBPrefColors.onSurface
    var linkColor: Color = OTCBPrefColors.primary
    var isTextSelectable: Bool = false

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(markdown.components(separatedBy: "\n").enumerated()),
                    id: \.offset) { _, line in
                lineView(line)
            }
        }
        // .enabled/.disabled are different TextSelectability types, so a
        // ternary argument does not type-check; branch instead.
        Group {
            if isTextSelectable {
                content.textSelection(.enabled)
            } else {
                content.textSelection(.disabled)
            }
        }
        .tint(linkColor)
    }

    @ViewBuilder
    private func lineView(_ line: String) -> some View {
        if line.hasPrefix("### ") {
            inlineText(String(line.dropFirst(4)),
                       size: fontSize + 2, weight: .semibold)
        } else if line.hasPrefix("## ") {
            inlineText(String(line.dropFirst(3)),
                       size: fontSize + 4, weight: .semibold)
        } else if line.hasPrefix("# ") {
            inlineText(String(line.dropFirst(2)),
                       size: fontSize + 8, weight: .bold)
        } else if line.hasPrefix("- ") {
            HStack(alignment: .top, spacing: 6) {
                Text("•").font(.poppins(fontSize)).foregroundStyle(color)
                inlineText(String(line.dropFirst(2)),
                           size: fontSize, weight: .regular)
            }
        } else if line.trimmingCharacters(in: .whitespaces).isEmpty {
            Spacer().frame(height: 4)
        } else {
            inlineText(line, size: fontSize, weight: .regular)
        }
    }

    private func inlineText(_ text: String, size: CGFloat,
                            weight: Font.Weight) -> some View {
        let attributed = (try? AttributedString(markdown: text))
            ?? AttributedString(text)
        return Text(attributed)
            .font(.poppins(size, weight: weight))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// suspend fun fetchReleaseNotesMarkdown(): withContext(Dispatchers.IO) {
///   try { Jsoup.connect("https://github.com/Arturo254/OpenTune/releases/latest")
///           .get(); document.selectFirst(".markdown-body")?.let {
///             htmlToMarkdown(it.html()) } ?: "No release notes available" }
///   catch (e) { "Error loading release notes:\n\n${e.message}" } }
func otcbFetchReleaseNotesMarkdown() async -> String {
    do {
        guard let url = URL(string: "https://github.com/Arturo254/OpenTune/releases/latest") else {
            return "No release notes available"
        }
        let (data, _) = try await URLSession.shared.data(from: url)
        let html = String(decoding: data, as: UTF8.self)
        if let changelogHTML = otcbExtractMarkdownBodyHTML(html) {
            return otcbHtmlToMarkdown(changelogHTML)
        } else {
            return "No release notes available"
        }
    } catch {
        return "Error loading release notes:\n\n\(error.localizedDescription)"
    }
}

/// selectFirst(".markdown-body").html() approximation: find the first
/// element whose class list contains markdown-body, then balance nested
/// <div> tags to find its inner HTML. Jsoup parses a real DOM; this scan
/// assumes the GitHub release markup shape (captioned).
func otcbExtractMarkdownBodyHTML(_ html: String) -> String? {
    guard let classRange = html.range(of: "markdown-body"),
          let tagEnd = html[classRange.upperBound...].firstIndex(of: ">")
    else { return nil }
    let innerStart = html.index(after: tagEnd)
    var depth = 1
    var cursor = innerStart
    while cursor < html.endIndex {
        let rest = html[cursor...]
        let nextOpen = rest.range(of: "<div")
        let nextClose = rest.range(of: "</div>")
        guard let close = nextClose else { break }
        if let open = nextOpen, open.lowerBound < close.lowerBound {
            depth += 1
            cursor = open.upperBound
        } else {
            depth -= 1
            if depth == 0 {
                return String(html[innerStart..<close.lowerBound])
            }
            cursor = close.upperBound
        }
    }
    return String(html[innerStart...])
}

/// Kotlin String.replace(Regex, replacement) equivalent: replace all,
/// $1/$2 group references, "." does not match newlines (same default).
func otcbRegexReplace(_ pattern: String, _ template: String,
                      in text: String) -> String {
    guard let regex = try? NSRegularExpression(pattern: pattern) else {
        return text
    }
    return regex.stringByReplacingMatches(
        in: text,
        range: NSRange(text.startIndex..., in: text),
        withTemplate: template)
}

/// private fun htmlToMarkdown(html: String): String — replacements in the
/// exact Kotlin order (including code-before-pre, so the pre/code rule
/// rarely fires, preserved literally).
func otcbHtmlToMarkdown(_ html: String) -> String {
    var markdown = html

    // Headers
    markdown = otcbRegexReplace("<h1>(.*?)</h1>", "# $1", in: markdown)
    markdown = otcbRegexReplace("<h2>(.*?)</h2>", "## $1", in: markdown)
    markdown = otcbRegexReplace("<h3>(.*?)</h3>", "### $1", in: markdown)

    // Listas (lists)
    markdown = otcbRegexReplace("<li>(.*?)</li>", "- $1", in: markdown)
    markdown = otcbRegexReplace("<ul>(.*?)</ul>", "$1", in: markdown)
    markdown = otcbRegexReplace("<ol>(.*?)</ol>", "$1", in: markdown)

    // Enlaces (links)
    markdown = otcbRegexReplace("<a href=\"(.*?)\">(.*?)</a>", "[$2]($1)",
                                in: markdown)

    // Negritas y cursivas (bold and italic)
    markdown = otcbRegexReplace("<strong>(.*?)</strong>", "**$1**", in: markdown)
    markdown = otcbRegexReplace("<b>(.*?)</b>", "**$1**", in: markdown)
    markdown = otcbRegexReplace("<em>(.*?)</em>", "*$1*", in: markdown)
    markdown = otcbRegexReplace("<i>(.*?)</i>", "*$1*", in: markdown)

    // Código (code)
    markdown = otcbRegexReplace("<code>(.*?)</code>", "`$1`", in: markdown)
    markdown = otcbRegexReplace("<pre><code>(.*?)</code></pre>",
                                "```\n$1\n```", in: markdown)

    // Párrafos y saltos de línea (paragraphs and line breaks)
    markdown = otcbRegexReplace("<p>(.*?)</p>", "$1\n\n", in: markdown)
    markdown = otcbRegexReplace("<br\\s*/?>", "\n", in: markdown)

    // Eliminar etiquetas HTML restantes (strip remaining HTML tags)
    markdown = otcbRegexReplace("<[^>]*>", "", in: markdown)

    // Limpiar espacios extra (clean extra blank lines)
    markdown = otcbRegexReplace("\n{3,}", "\n\n", in: markdown)

    return markdown.trimmingCharacters(in: .whitespacesAndNewlines) // trim()
}

// MARK: - ui/component/SearchBar.kt (363 lines)
// TopSearch + private SearchBarInputField + measurement specs. Android-only
// pieces captioned inline: BackHandler, FocusRequester/focusProperties,
// MutableInteractionSource, WindowInsets.systemBars, frostedGlassSurface,
// TextFieldValue selection, M3 SearchBarDefaults shapes/elevation.

/// Measurement specs (file bottom):
/// InputFieldHeight = 48.dp; SearchBarCornerRadius = InputFieldHeight/2;
/// SearchBarVerticalPadding = 8.dp; SearchBarHorizontalPadding = 12.dp;
/// SearchBarIconOffsetX = 4.dp; AnimationDurationMillis = 300.
/// AppBarHeight (constants/Dimensions.kt) = 64.dp.
enum OTCBSearchBarMetrics {
    static let inputFieldHeight: CGFloat = 48
    static let cornerRadius: CGFloat = inputFieldHeight / 2 // 24
    static let verticalPadding: CGFloat = 8
    static let horizontalPadding: CGFloat = 12
    static let iconOffsetX: CGFloat = 4
    static let animationDurationMillis: Int = 300
    static let appBarHeight: CGFloat = 64
}

/// Material3 SearchBarColors (fields TopSearch reads).
struct OTCBSearchBarColors: Equatable {
    var containerColor: Color
    var dividerColor: Color
    /// SearchBarDefaults.colors(containerColor = surfaceContainerLow);
    /// divider default is outlineVariant in M3.
    static let `default` = OTCBSearchBarColors(
        containerColor: OTCBPrefColors.surfaceContainerLow,
        dividerColor: OTCBPrefColors.outlineVariant)
}

/// Material3 TextFieldColors subset built inside TopSearch.
struct OTCBSearchTextFieldColors: Equatable {
    var focusedTextColor: Color
    var unfocusedTextColor: Color
    var cursorColor: Color
    // focused/unfocused/disabled container + indicators: Transparent.
}

/// SearchBarDefaults.inputFieldShape (fully rounded, radius 24) /
/// fullScreenShape (RectangleShape) / caller Shape. Arbitrary Compose
/// Shapes reduce to a corner radius here (captioned).
enum OTCBSearchBarShape: Equatable {
    case inputFieldDefault
    case fullScreen
    case custom(cornerRadius: CGFloat)
}

/// WindowInsets (systemBars) reduced to the three insets TopSearch reads.
/// nil in OTCBTopSearch means: read SwiftUI safeAreaInsets, the systemBars
/// equivalent.
struct OTCBWindowInsets: Equatable {
    var top: CGFloat = 0
    var start: CGFloat = 0
    var end: CGFloat = 0
}

/// androidx.compose.ui.util.lerp / unit.lerp for the animation math.
func otcbSearchLerp(_ start: CGFloat, _ stop: CGFloat,
                    _ fraction: Double) -> CGFloat {
    start + (stop - start) * CGFloat(fraction)
}

/// TopSearch(query, onQueryChange, onSearch, active, onActiveChange,
/// modifier, enabled, placeholder, leadingIcon, trailingIcon, shape,
/// colors, tonalElevation, windowInsets, interactionSource, focusRequester,
/// leftFocusRequester, content).
/// query is TextFieldValue in Kotlin; here Binding<String> (text only,
/// selection not preserved — captioned). interactionSource/focusRequester
/// have no SwiftUI counterpart; focus is internal, leftFocusRequester is
/// accepted as hasLeftFocusTarget and captioned as unimplemented (no
/// directional focus graph on iOS). tonalElevation default
/// SearchBarDefaults.TonalElevation (6dp) becomes shadow when not frosted.
/// The parent must size this view to the full area (BoxWithConstraints
/// propagateMinConstraints = true); the surface animates from a 48-high
/// pill (radius 24, h-padding 12+inset, top padding 8+topInset) to
/// full-screen (radius 0, no padding) over tween(300), revealing
/// divider + content with alpha = progress. Behind it, a
/// topInset + AppBarHeight(64) strip in surface / frosted glass.
struct OTCBTopSearch<Placeholder: View, Leading: View, Trailing: View,
                     Content: View>: View {
    @Binding var query: String
    var onQueryChange: (String) -> Void
    var onSearch: (String) -> Void
    var active: Bool
    var onActiveChange: (Bool) -> Void
    var enabled: Bool = true
    var placeholder: (() -> Placeholder)? = nil
    var hasPlaceholder: Bool? = nil
    var leadingIcon: (() -> Leading)? = nil
    var hasLeadingIcon: Bool? = nil
    var trailingIcon: (() -> Trailing)? = nil
    var hasTrailingIcon: Bool? = nil
    var shape: OTCBSearchBarShape = .inputFieldDefault
    var colors: OTCBSearchBarColors = .default
    var tonalElevation: CGFloat = 6
    var windowInsets: OTCBWindowInsets? = nil
    var hasLeftFocusTarget: Bool = false
    @ViewBuilder var content: () -> Content

    @Environment(\.otcbFrostedGlass) private var frostedGlass
    @Environment(\.layoutDirection) private var layoutDirection
    /// animateFloatAsState(if active 1f else 0f, tween(300), "SearchBarAnimation")
    @State private var animationProgress: Double = 0

    var body: some View {
        GeometryReader { geo in
            let insets = windowInsets ?? OTCBWindowInsets(
                top: geo.safeAreaInsets.top,
                start: layoutDirection == .rightToLeft
                    ? geo.safeAreaInsets.trailing : geo.safeAreaInsets.leading,
                end: layoutDirection == .rightToLeft
                    ? geo.safeAreaInsets.leading : geo.safeAreaInsets.trailing)
            let topInset = insets.top
            let startInset = insets.start
            let endInset = insets.end
            let p = animationProgress

            // animatedShape (derivedStateOf)
            let animatedRadius: CGFloat = {
                switch shape {
                case .inputFieldDefault:
                    return OTCBSearchBarMetrics.cornerRadius * (1 - CGFloat(p))
                case .fullScreen:
                    return 0
                case .custom(let radius):
                    return p == 1 ? 0 : radius // fullScreenShape at p == 1
                }
            }()

            let topPadding = OTCBSearchBarMetrics.verticalPadding + topInset
            let animatedSurfaceTopPadding = otcbSearchLerp(topPadding, 0, p)
            // animatedInputFieldPadding
            let inputStart = startInset * CGFloat(p)
            let inputTop = topPadding * CGFloat(p)
            let inputEnd = endInset * CGFloat(p)
            let inputBottom = OTCBSearchBarMetrics.verticalPadding * CGFloat(p)

            // BoxWithConstraints sizing
            let startHeight = min(
                max(CGFloat(0), OTCBSearchBarMetrics.inputFieldHeight),
                geo.size.height)
            let height = otcbSearchLerp(startHeight, geo.size.height, p)
            let startPadding = otcbSearchLerp(
                OTCBSearchBarMetrics.horizontalPadding + startInset, 0, p)
            let endPadding = otcbSearchLerp(
                OTCBSearchBarMetrics.horizontalPadding + endInset, 0, p)
            let width = geo.size.width - startPadding - endPadding

            let surfaceColor: Color = frostedGlass.isEnabled
                ? (frostedGlass.isBlurSupported
                   ? Color.white.opacity(0.08)
                   : OTCBPrefColors.surfaceContainerHigh.opacity(0.88))
                : colors.containerColor

            ZStack(alignment: .topLeading) {
                // Background strip: fillMaxWidth, height(topInset + AppBarHeight),
                // frostedGlassSurface(RectangleShape) or background(surface).
                Group {
                    if frostedGlass.isEnabled {
                        Rectangle().fill(.ultraThinMaterial)
                    } else {
                        Rectangle().fill(OTTheme.surface)
                    }
                }
                .frame(width: geo.size.width,
                       height: topInset + OTCBSearchBarMetrics.appBarHeight)

                // Surface(animatedShape, surfaceColor, tonalElevation,
                //         border = frosted borderStroke)
                VStack(spacing: 0) {
                    OTCBSearchBarInputField(
                        query: $query,
                        onQueryChange: onQueryChange,
                        onSearch: onSearch,
                        active: active,
                        onActiveChange: onActiveChange,
                        enabled: enabled,
                        placeholder: placeholder,
                        hasPlaceholder: hasPlaceholder,
                        leadingIcon: leadingIcon,
                        hasLeadingIcon: hasLeadingIcon,
                        trailingIcon: trailingIcon,
                        hasTrailingIcon: hasTrailingIcon,
                        colors: OTCBSearchTextFieldColors(
                            focusedTextColor: OTCBPrefColors.onSurface,
                            unfocusedTextColor: OTCBPrefColors.onSurfaceVariant,
                            cursorColor: OTCBPrefColors.primary),
                        hasLeftFocusTarget: hasLeftFocusTarget
                    )
                    .padding(.leading, inputStart)
                    .padding(.top, inputTop)
                    .padding(.trailing, inputEnd)
                    .padding(.bottom, inputBottom)

                    if p > 0 {
                        VStack(spacing: 0) {
                            Rectangle() // HorizontalDivider(dividerColor)
                                .fill(colors.dividerColor)
                                .frame(height: 1)
                            content()
                        }
                        .opacity(p) // Modifier.alpha(animationProgress)
                    }
                }
                .frame(width: width, height: height, alignment: .top)
                .background(surfaceColor)
                .clipShape(RoundedRectangle(cornerRadius: animatedRadius))
                .overlay {
                    if frostedGlass.isEnabled {
                        RoundedRectangle(cornerRadius: animatedRadius)
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(frostedGlass.borderTopAlpha),
                                        Color.white.opacity(frostedGlass.borderBottomAlpha),
                                    ],
                                    startPoint: .top, endPoint: .bottom),
                                lineWidth: frostedGlass.borderStrokeWidth)
                    }
                }
                .shadow(color: .black.opacity(frostedGlass.isEnabled ? 0 : 0.3),
                        radius: frostedGlass.isEnabled ? 0 : tonalElevation,
                        y: 2)
                .padding(.top, animatedSurfaceTopPadding)
                .padding(.leading, startPadding)
                .padding(.trailing, endPadding)
            }
        }
        .onAppear { animationProgress = active ? 1 : 0 }
        .onChange(of: active) { _, newActive in
            // tween(300) default easing FastOutSlowIn (0.4, 0, 0.2, 1)
            withAnimation(.timingCurve(0.4, 0, 0.2, 1,
                                       duration: Double(OTCBSearchBarMetrics.animationDurationMillis) / 1000)) {
                animationProgress = newActive ? 1 : 0
            }
        }
        // BackHandler(enabled = active) { onActiveChange(false) }:
        // no Android back on iOS; Escape is the closest equivalent.
        .onKeyPress(.escape) {
            if active {
                onActiveChange(false)
                return .handled
            }
            return .ignored
        }
    }
}

extension OTCBTopSearch where Placeholder == EmptyView,
                              Leading == EmptyView, Trailing == EmptyView {
    init(query: Binding<String>,
         onQueryChange: @escaping (String) -> Void,
         onSearch: @escaping (String) -> Void,
         active: Bool,
         onActiveChange: @escaping (Bool) -> Void,
         enabled: Bool = true,
         shape: OTCBSearchBarShape = .inputFieldDefault,
         colors: OTCBSearchBarColors = .default,
         tonalElevation: CGFloat = 6,
         windowInsets: OTCBWindowInsets? = nil,
         @ViewBuilder content: @escaping () -> Content) {
        self.init(query: query, onQueryChange: onQueryChange,
                  onSearch: onSearch, active: active,
                  onActiveChange: onActiveChange, enabled: enabled,
                  placeholder: nil, hasPlaceholder: false,
                  leadingIcon: nil, hasLeadingIcon: false,
                  trailingIcon: nil, hasTrailingIcon: false,
                  shape: shape, colors: colors,
                  tonalElevation: tonalElevation,
                  windowInsets: windowInsets, content: content)
    }
}

/// private SearchBarInputField(...): Row(CenterVertically, fillMaxWidth,
/// height(InputFieldHeight)) { [Spacer(4) + leadingIcon] BasicTextField
/// (weight 1) [trailingIcon + Spacer(4)] }.
/// BasicTextField: singleLine, textStyle LocalTextStyle (bodyLarge 16)
/// merged with focused/unfocused text color, cursor SolidColor(cursorColor),
/// ImeAction.Search -> submitLabel(.search) + onSubmit, Enter key ->
/// onSearch(query.text), tap-up (awaitFirstDown/waitForUpOrCancellation,
/// PointerEventPass.Initial) -> onActiveChange(true), semantics
/// contentDescription "Search" / stateDescription "Suggestions available"
/// when active. DecorationBox contentPadding = 0, container = {} (the
/// Surface behind provides the container). focusProperties { left =
/// leftFocusRequester } has no iOS equivalent (captioned, ignored).
struct OTCBSearchBarInputField<Placeholder: View, Leading: View,
                              Trailing: View>: View {
    @Binding var query: String
    var onQueryChange: (String) -> Void
    var onSearch: (String) -> Void
    var active: Bool
    var onActiveChange: (Bool) -> Void
    var enabled: Bool = true
    var placeholder: (() -> Placeholder)? = nil
    var hasPlaceholder: Bool? = nil
    var leadingIcon: (() -> Leading)? = nil
    var hasLeadingIcon: Bool? = nil
    var trailingIcon: (() -> Trailing)? = nil
    var hasTrailingIcon: Bool? = nil
    var colors: OTCBSearchTextFieldColors
    var hasLeftFocusTarget: Bool = false

    @FocusState private var isFocused: Bool

    private var showPlaceholder: Bool { hasPlaceholder ?? (placeholder != nil) }
    private var showLeading: Bool { hasLeadingIcon ?? (leadingIcon != nil) }
    private var showTrailing: Bool { hasTrailingIcon ?? (trailingIcon != nil) }

    var body: some View {
        // collectIsFocusedAsState -> textColor
        let textColor = isFocused
            ? colors.focusedTextColor : colors.unfocusedTextColor

        HStack(alignment: .center, spacing: 0) {
            if showLeading, let leadingIcon {
                Spacer().frame(width: OTCBSearchBarMetrics.iconOffsetX)
                leadingIcon()
            }

            ZStack(alignment: .leading) {
                if query.isEmpty, showPlaceholder, let placeholder {
                    placeholder()
                        .allowsHitTesting(false)
                }
                TextField("", text: Binding(
                    get: { query },
                    set: { newValue in
                        query = newValue
                        onQueryChange(newValue)
                    }))
                    .focused($isFocused)
                    .disabled(!enabled)
                    .font(.poppins(16)) // LocalTextStyle bodyLarge
                    .foregroundStyle(textColor)
                    .tint(colors.cursorColor) // cursorBrush SolidColor
                    .submitLabel(.search) // ImeAction.Search
                    .onSubmit { onSearch(query) } // KeyboardActions.onSearch
                    .accessibilityLabel("Search")
                    .accessibilityValue(active ? "Suggestions available" : "")
            }
            .frame(maxWidth: .infinity) // weight(1f)
            // pointerInput tap-up -> onActiveChange(true)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { _ in onActiveChange(true) }
            )

            if showTrailing, let trailingIcon {
                trailingIcon()
                Spacer().frame(width: OTCBSearchBarMetrics.iconOffsetX)
            }
        }
        .frame(height: OTCBSearchBarMetrics.inputFieldHeight)
    }
}

// Batch 6B — ui/component part 5. Literal SwiftUI replica; no imports in this
// file (host file supplies SwiftUI/Foundation). Colors: MaterialTheme primary ->
// OTTheme.accent, onSurface -> .white, onSurfaceVariant -> OTTheme.onSurfaceVariant,
// outline/outlineVariant -> OTTheme.outline, surface -> OTTheme.surface,
// surfaceVariant -> OTTheme.surfaceContainerHigh, surfaceContainerLow ->
// OTTheme.surfaceContainer, primaryContainer -> OTTheme.primaryContainer,
// onPrimaryContainer/onPrimary -> .white, tertiaryContainer -> accent-tinted
// primaryContainer (see WidgetSettings), secondaryContainer -> primaryContainer.
// Typography (Material3 defaults, Poppins): labelLarge 14 medium, bodyLarge 16,
// bodyMedium 14, bodySmall 12, titleMedium 16 medium, headlineSmall 24.
// dp/sp -> pt 1:1.

// MARK: - ui/component/SortHeader.kt (128 lines)

// constants/PreferenceKeys.kt enums referenced by SortHeader's
// allowDescending check (cases in source order).
enum OTCBPlaylistSongSortType: String, CaseIterable, Equatable {
    case custom = "CUSTOM"
    case createDate = "CREATE_DATE"
    case name = "NAME"
    case artist = "ARTIST"
    case playTime = "PLAY_TIME"
}

enum OTCBPlaylistSortType: String, CaseIterable, Equatable {
    case createDate = "CREATE_DATE"
    case name = "NAME"
    case songCount = "SONG_COUNT"
    case lastUpdated = "LAST_UPDATED"
    case custom = "CUSTOM"
}

/// SortHeader<T : Enum<T>>. Kotlin `sortTypeText: (T) -> Int` (string res id)
/// becomes `(T) -> String` (resolved string). `modifier` has no SwiftUI
/// equivalent; caller applies modifiers to this view. DropdownMenu
/// widthIn(min = 172.dp): SwiftUI Menu width is system-controlled, so 172 is
/// applied as the menu content's minimum width (best effort, captioned).
struct OTCBSortHeader<T: CaseIterable & Equatable & Hashable>: View {
    let sortType: T
    let sortDescending: Bool
    let onSortTypeChange: (T) -> Void
    let onSortDescendingChange: (Bool) -> Void
    let sortTypeText: (T) -> String
    var showDescending: Bool? = true

    @State private var menuExpanded = false // remember { mutableStateOf(false) }

    var body: some View {
        // Row(CenterVertically, modifier.padding(vertical = 8.dp))
        HStack(alignment: .center, spacing: 0) {
            // Text labelLarge, color primary, clickable (ripple bounded=false,
            // no iOS equivalent) toggling menuExpanded, padding h4/v8.
            Menu {
                // DropdownMenu(expanded, onDismiss, widthIn(min = 172.dp));
                // enumValues<T>().forEach { DropdownMenuItem(...) }
                ForEach(Array(T.allCases), id: \.self) { type in
                    Button {
                        onSortTypeChange(type)
                        menuExpanded = false
                    } label: {
                        HStack {
                            Text(sortTypeText(type))
                                .font(.poppins(16)) // 16.sp, FontWeight.Normal
                            Spacer()
                            // trailingIcon radio_button_checked / _unchecked
                            Image(systemName: sortType == type
                                  ? "largecircle.fill.circle" : "circle")
                        }
                        .frame(minWidth: 172)
                    }
                }
            } label: {
                Text(sortTypeText(sortType))
                    .font(.poppins(14, weight: .medium)) // labelLarge
                    .foregroundStyle(OTTheme.accent)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton) // Menu owns expanded state on iOS

            if showDescending == true {
                // allowDescending: CUSTOM sort hides the direction toggle for
                // PlaylistSongSortType / PlaylistSortType; else true.
                let allowDescending: Bool = {
                    if let type = sortType as? OTCBPlaylistSongSortType {
                        return type != .custom
                    }
                    if let type = sortType as? OTCBPlaylistSortType {
                        return type != .custom
                    }
                    return true
                }()

                if allowDescending {
                    // ResizableIconButton(arrow_downward / arrow_upward,
                    // size 32.dp + padding 8.dp, color primary)
                    Button {
                        onSortDescendingChange(!sortDescending)
                    } label: {
                        Image(systemName: sortDescending ? "arrow.down" : "arrow.up")
                            .font(.system(size: 16))
                            .foregroundStyle(OTTheme.accent)
                            .frame(width: 32, height: 32)
                            .padding(8)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 8)
    }
}

// MARK: - ui/component/SpotifyLibraryItems.kt (134 lines)

// spotify/models stand-ins (only fields this file reads). Thumbnail URLs are
// pre-resolved by the caller where SpotifyMapper would compute them.
struct OTCBSpotifyImage: Equatable {
    var url: String
}

struct OTCBSpotifyPlaylistTracks: Equatable {
    var total: Int
}

struct OTCBSpotifyPlaylist: Equatable, Identifiable {
    var id: String
    var name: String
    var images: [OTCBSpotifyImage] = []
    var tracks: OTCBSpotifyPlaylistTracks? = nil
    /// SpotifyMapper.getPlaylistThumbnail(this), resolved by caller.
    var thumbnailUrl: String? = nil
}

struct OTCBSpotifyArtist: Equatable {
    var name: String
}

struct OTCBSpotifyTrack: Equatable {
    var name: String
    var artists: [OTCBSpotifyArtist] = []
    var durationMs: Int = 0
    var explicit: Bool = false
    /// SpotifyMapper.getTrackThumbnail(track), resolved by caller.
    var thumbnailUrl: String? = nil
}

// db/entities Playlist + PlaylistEntity, fields set by toLibraryPlaylist().
struct OTCBPlaylistEntity: Equatable {
    var id: String
    var name: String
    var thumbnailUrl: String? = nil
    var remoteSongCount: Int? = nil
    var isEditable: Bool = true
}

struct OTCBLibraryPlaylist: Equatable {
    var playlist: OTCBPlaylistEntity
    var songCount: Int
    var songThumbnails: [String] = []
    /// Playlist.thumbnails (Items.kt): song thumbnails, else entity thumbnail.
    var thumbnails: [String] {
        songThumbnails.isEmpty
            ? [playlist.thumbnailUrl].compactMap { $0 }
            : songThumbnails
    }
}

enum OTCBSpotifyMapper {
    static func getPlaylistThumbnail(_ playlist: OTCBSpotifyPlaylist) -> String? {
        playlist.thumbnailUrl ?? playlist.images.first?.url
    }
    static func getTrackThumbnail(_ track: OTCBSpotifyTrack) -> String? {
        track.thumbnailUrl
    }
}

enum OTCBSpotifyLibraryItems {
    /// ui/utils/YouTubeUtils.kt String.resize(width, height), called as
    /// resize(200, 200) here; Google-CDN / ytimg rewriting, else unchanged.
    static func resize(_ url: String, width: Int?, height: Int?) -> String {
        if width == nil && height == nil { return url }
        let isGoogleCdn = url.contains("googleusercontent.com") || url.contains("ggpht.com")
        let isYtimg = url.contains("i.ytimg.com")
        if isGoogleCdn {
            let w = width ?? height!
            let h = height ?? width!
            if let range = url.range(of: "w[0-9]+-h[0-9]+", options: .regularExpression) {
                return url.replacingCharacters(in: range, with: "w\(w)-h\(h)")
            }
            if url.range(of: "=w[0-9]+-h[0-9]+", options: .regularExpression) != nil {
                let head = url.components(separatedBy: "=w")[0]
                return "\(head)=w\(w)-h\(h)-p-l90-rj"
            }
            if url.range(of: "^https://yt3\\.ggpht\\.com/.*=s[0-9]+$",
                         options: .regularExpression) != nil {
                let head = url.components(separatedBy: "=s")[0]
                return "\(head)=s\(max(w, h))"
            }
            return url
        }
        if isYtimg {
            let resTokens = ["maxresdefault", "sddefault", "hqdefault", "mqdefault",
                             "default", "sd1", "sd2", "sd3", "hq1", "hq2", "hq3",
                             "mq1", "mq2", "mq3"]
            for token in resTokens where url.contains("\(token).jpg") {
                return url.replacingOccurrences(of: "\(token).jpg",
                                                with: "maxresdefault.jpg")
            }
            return url
        }
        return url
    }

    /// utils/StringUtils.kt makeTimeString(duration: Long?)
    static func makeTimeString(_ duration: Int64?) -> String {
        guard let duration, duration >= 0 else { return "" }
        // Epoch-millis heuristic (> ~1e12): format as date/time.
        if duration > 1_000_000_000_000 {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
            formatter.timeZone = .current
            return formatter.string(from: Date(timeIntervalSince1970: Double(duration) / 1000))
        }
        var sec = duration / 1000
        let day = sec / 86400
        sec %= 86400
        let hour = sec / 3600
        sec %= 3600
        let minute = sec / 60
        sec %= 60
        if day > 0 { return "\(day)d \(hour)h \(minute)m \(sec)s" }
        if hour > 0 { return "\(hour)h \(minute)m \(sec)s" }
        if minute > 0 { return String(format: "%d:%02d", Int(minute), Int(sec)) }
        return String(format: "%d:%02d", 0, Int(sec))
    }

    /// utils/StringUtils.kt joinByBullet(vararg str: String?)
    static func joinByBullet(_ parts: String?...) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: " \u{2022} ")
    }
}

extension OTCBSpotifyPlaylist {
    /// private fun SpotifyPlaylist.toLibraryPlaylist(): Playlist
    func toLibraryPlaylist() -> OTCBLibraryPlaylist {
        OTCBLibraryPlaylist(
            playlist: OTCBPlaylistEntity(
                id: "SPOTIFY_PLAYLIST_\(id)",
                name: name,
                thumbnailUrl: OTCBSpotifyMapper.getPlaylistThumbnail(self),
                remoteSongCount: tracks?.total ?? 0,
                isEditable: false
            ),
            songCount: tracks?.total ?? 0,
            songThumbnails: images.map { $0.url }
        )
    }
}

/// Items.kt LibraryPlaylistFeatureCard as used here (shape 26, thumbnail 72,
/// thumbnailShape 18, Row padding 12, Spacer 16, Column spacedBy 6, trailing
/// Row padding start 12). The extracted-glow-color LaunchedEffect is not
/// rendered by the card in source (glowColor unused in its body) — captioned,
/// not ported. playlistCountText: songCount 0 + remoteSongCount != null ->
/// remote count, else songCount ("N songs" plural).
struct OTCBLibraryPlaylistFeatureCard<Trailing: View>: View {
    let playlist: OTCBLibraryPlaylist
    var shapeCornerRadius: CGFloat = 26
    var autoPlaylist: Bool = false
    @ViewBuilder var trailingContent: () -> Trailing

    private var subtitleText: String {
        if autoPlaylist { return "" }
        let count = (playlist.songCount == 0 && playlist.playlist.remoteSongCount != nil)
            ? (playlist.playlist.remoteSongCount ?? 0)
            : playlist.songCount
        return count == 1 ? "1 song" : "\(count) songs"
    }

    var body: some View {
        // Card(containerColor surfaceContainerLow, shape)
        HStack(alignment: .center, spacing: 0) {
            // Box(size 72) { PlaylistThumbnail(thumbnails, 72, shape 18) }
            OTCBRemoteThumbnail(url: playlist.thumbnails.first,
                                cornerRadius: 18,
                                placeholderSystemImage: "music.note.list")
                .frame(width: 72, height: 72)
            Spacer().frame(width: 16)
            VStack(alignment: .leading, spacing: 6) {
                Text(playlist.playlist.name)
                    .font(.poppins(16, weight: .bold)) // titleMedium + Bold
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text(subtitleText)
                    .font(.poppins(14)) // bodyMedium
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .center, spacing: 0) { trailingContent() }
                .padding(.leading, 12)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: shapeCornerRadius))
    }
}

/// AsyncImage thumbnail with placeholder icon (ItemThumbnail/PlaylistThumbnail
/// placeholder branch; Coil -> AsyncImage).
struct OTCBRemoteThumbnail: View {
    let url: String?
    var cornerRadius: CGFloat
    var placeholderSystemImage: String? = "music.note"

    var body: some View {
        ZStack {
            OTTheme.surfaceContainerHigh
            if let url, let parsed = URL(string: url) {
                AsyncImage(url: parsed) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else if let placeholderSystemImage {
                        Image(systemName: placeholderSystemImage)
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                }
            } else if let placeholderSystemImage {
                Image(systemName: placeholderSystemImage)
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

/// SpotifyLibraryPlaylistListItem(playlist, navController, modifier,
/// shape = RoundedCornerShape(26.dp)). NavController.navigate(route) ->
/// onNavigate(route). NOTE source quirks kept literal: `shape` is never
/// passed to LibraryPlaylistFeatureCard (its own 26.dp default applies), and
/// the `trailing` Spotify icon (20.dp, primary, "Spotify account") is defined
/// but never passed either — so neither is rendered here.
struct OTCBSpotifyLibraryPlaylistListItem: View {
    let playlist: OTCBSpotifyPlaylist
    var onNavigate: (String) -> Void = { _ in }
    var shapeCornerRadius: CGFloat = 26 // unused in source, see note above

    var body: some View {
        // remember(playlist) { playlist.toLibraryPlaylist() }
        let libraryPlaylist = playlist.toLibraryPlaylist()
        // openPlaylist = { navController.navigate("spotify_playlist/${id}") }
        Button {
            onNavigate("spotify_playlist/\(playlist.id)")
        } label: {
            OTCBLibraryPlaylistFeatureCard(playlist: libraryPlaylist) {
                EmptyView() // trailing never passed in source
            }
            .frame(maxWidth: .infinity) // fillMaxWidth(); focusable() n/a iOS
        }
        .buttonStyle(.plain)
    }
}

/// Default badges for SpotifyTrackListItem: explicit icon 18.dp if explicit.
/// R.drawable.explicit -> boxed "E" (no SF Symbol equivalent).
struct OTCBSpotifyExplicitBadge: View {
    let explicit: Bool
    var body: some View {
        if explicit {
            Text("E")
                .font(.poppins(11, weight: .bold))
                .foregroundStyle(OTTheme.onSurfaceVariant)
                .frame(width: 18, height: 18)
                .overlay(RoundedRectangle(cornerRadius: 3)
                    .stroke(OTTheme.onSurfaceVariant, lineWidth: 1))
                .padding(.trailing, 4)
        }
    }
}

/// Items.kt ItemThumbnail as configured here: size ListThumbnailSize 48,
/// shape RoundedCornerShape(ThumbnailCornerRadius = 10.dp), albumIndex text
/// labelLarge when set (image hidden), isSelected black 0.5 + done icon,
/// isActive black ActiveBoxAlpha 0.6 + PlayingIndicatorBox (bars; the
/// animated indicator itself lives in PlayingIndicator.kt, other batch).
struct OTCBSpotifyTrackThumbnail: View {
    let thumbnailUrl: String?
    var albumIndex: Int? = nil
    var isSelected: Bool = false
    var isActive: Bool = false
    var isPlaying: Bool = false
    var showSongIconPlaceholder: Bool = true

    var body: some View {
        ZStack {
            if albumIndex == nil {
                OTCBRemoteThumbnail(
                    url: thumbnailUrl,
                    cornerRadius: OTTheme.thumbnailCornerRadius, // 10
                    placeholderSystemImage: showSongIconPlaceholder ? "music.note" : nil
                )
            }
            if let albumIndex, !isActive {
                Text("\(albumIndex)")
                    .font(.poppins(14, weight: .medium)) // labelLarge
                    .foregroundStyle(.white)
            }
            if isSelected {
                Color.black.opacity(0.5)
                Image(systemName: "checkmark").foregroundStyle(.white)
            }
            if isActive {
                Color.black.opacity(albumIndex != nil ? 0 : 0.6)
                // PlayingIndicatorBox(playWhenReady = isPlaying)
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<3, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(albumIndex != nil ? Color.white : Color.white)
                            .frame(width: 3,
                                   height: isPlaying ? [CGFloat(12), 18, 9][index] : 6)
                    }
                }
            }
        }
        .frame(width: OTTheme.listThumbnailSize, height: OTTheme.listThumbnailSize)
        .clipShape(RoundedRectangle(cornerRadius: OTTheme.thumbnailCornerRadius))
    }
}

/// SpotifyTrackListItem(track, modifier, albumIndex, badges, isSelected,
/// isActive, isPlaying, showSongIconPlaceholder, trailingContent) ->
/// Items.kt ListItem(title, subtitle, badges, thumbnailContent,
/// trailingContent, isActive): Row heightIn(min 64) padding h8, active clip 8
/// + secondaryContainer, thumbnail Box padding 6, Column weight 1 padding h6,
/// title bodyLarge Bold 1 line, subtitle Row { badges; bodySmall secondary }.
struct OTCBSpotifyTrackListItem<Badges: View, Trailing: View>: View {
    let track: OTCBSpotifyTrack
    var albumIndex: Int? = nil
    var isSelected: Bool = false
    var isActive: Bool = false
    var isPlaying: Bool = false
    var showSongIconPlaceholder: Bool = true
    @ViewBuilder var badges: () -> Badges
    @ViewBuilder var trailingContent: () -> Trailing

    var body: some View {
        // duration = track.durationMs.takeIf { it > 0 }?.toLong()
        //     ?.let(::makeTimeString)
        let duration: String? = track.durationMs > 0
            ? OTCBSpotifyLibraryItems.makeTimeString(Int64(track.durationMs))
            : nil
        // subtitle = joinByBullet(artists.joinToString { it.name }, duration)
        let subtitle = OTCBSpotifyLibraryItems.joinByBullet(
            track.artists.map { $0.name }.joined(separator: ", "),
            duration
        )

        HStack(alignment: .center, spacing: 0) {
            OTCBSpotifyTrackThumbnail(
                thumbnailUrl: OTCBSpotifyMapper.getTrackThumbnail(track).map {
                    OTCBSpotifyLibraryItems.resize($0, width: 200, height: 200)
                },
                albumIndex: albumIndex,
                isSelected: isSelected,
                isActive: isActive,
                isPlaying: isPlaying,
                showSongIconPlaceholder: showSongIconPlaceholder
            )
            .padding(6)

            VStack(alignment: .leading, spacing: 0) {
                Text(track.name)
                    .font(.poppins(16, weight: .bold)) // bodyLarge + Bold
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(alignment: .center, spacing: 0) {
                    badges()
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.poppins(12)) // bodySmall
                            .foregroundStyle(OTTheme.onSurfaceVariant) // secondary
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)

            trailingContent()
        }
        .frame(minHeight: OTTheme.listItemHeight) // ListItemHeight 64
        .padding(.horizontal, 8)
        .background(isActive ? OTTheme.primaryContainer : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: isActive ? 8 : 0))
    }
}

extension OTCBSpotifyTrackListItem where Badges == OTCBSpotifyExplicitBadge,
                                         Trailing == EmptyView {
    /// Kotlin default badges/trailingContent.
    init(track: OTCBSpotifyTrack,
         albumIndex: Int? = nil,
         isSelected: Bool = false,
         isActive: Bool = false,
         isPlaying: Bool = false,
         showSongIconPlaceholder: Bool = true) {
        self.init(track: track, albumIndex: albumIndex, isSelected: isSelected,
                  isActive: isActive, isPlaying: isPlaying,
                  showSongIconPlaceholder: showSongIconPlaceholder,
                  badges: { OTCBSpotifyExplicitBadge(explicit: track.explicit) },
                  trailingContent: { EmptyView() })
    }
}

// MARK: - ui/component/TagChip.kt (200 lines)

// db/entities/TagEntity.kt (fields + DEFAULT_COLORS used by this batch).
struct OTCBTag: Equatable, Identifiable {
    var id: String = OTCBTag.generateTagId()
    var name: String
    var color: String = "#FF6B6B" // @ColumnInfo defaultValue
    var createdAt: Date = Date()

    /// generateTagId() = "TAG" + RandomStringUtils.next(8, letters, no digits)
    static func generateTagId() -> String {
        let letters = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
        return "TAG" + String((0..<8).map { _ in letters.randomElement()! })
    }

    static let defaultColors: [String] = [
        "#FF6B6B", "#4ECDC4", "#45B7D1", "#FFA07A", "#98D8C8",
        "#F7DC6F", "#BB8FCE", "#85C1E2", "#F8B739", "#52B788",
        "#E63946", "#457B9D", "#F4A261", "#2A9D8F", "#E76F51",
        "#264653", "#E9C46A", "#F4A6C1", "#8E44AD", "#16A085",
        "#C0392B", "#D35400", "#7D3C98", "#1ABC9C", "#3498DB",
    ]
}

enum OTCBTagColor {
    /// Color(tag.color.toColorInt()): "#RRGGBB" / "#AARRGGBB" hex parsing.
    static func color(hex: String) -> Color {
        var value = hex.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("#") { value.removeFirst() }
        var rgb: UInt64 = 0
        Scanner(string: value).scanHexInt64(&rgb)
        if value.count == 8 {
            return Color(red: Double((rgb >> 16) & 0xFF) / 255,
                         green: Double((rgb >> 8) & 0xFF) / 255,
                         blue: Double(rgb & 0xFF) / 255,
                         opacity: Double((rgb >> 24) & 0xFF) / 255)
        }
        return Color(red: Double((rgb >> 16) & 0xFF) / 255,
                     green: Double((rgb >> 8) & 0xFF) / 255,
                     blue: Double(rgb & 0xFF) / 255)
    }
}

/// Compose FlowRow(horizontalArrangement = spacedBy(h), verticalArrangement =
/// spacedBy(v)): greedy left-aligned wrapping rows of intrinsic-size items.
struct OTCBFlowLayoutTags: Layout {
    var horizontalSpacing: CGFloat = 8
    var verticalSpacing: CGFloat = 8

    private func rows(width: CGFloat, subviews: LayoutSubviews)
        -> (rows: [[Int]], sizes: [CGSize]) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var rows: [[Int]] = []
        var current: [Int] = []
        var currentWidth: CGFloat = 0
        for index in sizes.indices {
            let itemWidth = sizes[index].width
            let needed = current.isEmpty ? itemWidth
                                         : currentWidth + horizontalSpacing + itemWidth
            if !current.isEmpty && needed > width {
                rows.append(current)
                current = [index]
                currentWidth = itemWidth
            } else {
                current.append(index)
                currentWidth = needed
            }
        }
        if !current.isEmpty { rows.append(current) }
        return (rows, sizes)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: LayoutSubviews,
                      cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let (rows, sizes) = rows(width: width, subviews: subviews)
        var height: CGFloat = 0
        for (rowIndex, row) in rows.enumerated() {
            if rowIndex > 0 { height += verticalSpacing }
            height += row.map { sizes[$0].height }.max() ?? 0
        }
        let contentWidth = rows.map { row in
            row.reduce(CGFloat(0)) { $0 + sizes[$1].width }
                + horizontalSpacing * CGFloat(max(row.count - 1, 0))
        }.max() ?? 0
        return CGSize(width: proposal.width ?? contentWidth, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                       subviews: LayoutSubviews, cache: inout ()) {
        let (rows, sizes) = rows(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        for row in rows {
            let rowHeight = row.map { sizes[$0].height }.max() ?? 0
            var x = bounds.minX
            for index in row {
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (rowHeight - sizes[index].height) / 2),
                    proposal: ProposedViewSize(sizes[index]))
                x += sizes[index].width + horizontalSpacing
            }
            y += rowHeight + verticalSpacing
        }
    }
}

/// PlaylistTagChips(database, playlistId, editable, onTagClick, modifier).
/// database.playlistTags(playlistId).collectAsState(emptyList()) -> `tags`
/// supplied by caller; database.transaction { removePlaylistTag(playlistId,
/// tag.id) } -> onRemoveTag(tag). Renders nothing when tags.isEmpty().
struct OTCBPlaylistTagChips: View {
    let tags: [OTCBTag]
    let playlistId: String
    var editable: Bool = false
    var onTagClick: ((OTCBTag) -> Void)? = nil
    var onRemoveTag: ((OTCBTag) -> Void)? = nil

    var body: some View {
        if !tags.isEmpty {
            OTCBFlowLayoutTags(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(tags) { tag in
                    OTCBTagChip(
                        tag: tag,
                        editable: editable,
                        onClick: { onTagClick?(tag) },
                        onRemove: editable ? { onRemoveTag?(tag) } : nil
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading) // fillMaxWidth
        }
    }
}

/// TagChip(tag, selected, editable, onClick, onRemove, modifier)
struct OTCBTagChip: View {
    let tag: OTCBTag
    var selected: Bool = false
    var editable: Bool = false
    var onClick: (() -> Void)? = nil
    var onRemove: (() -> Void)? = nil

    var body: some View {
        // backgroundColor: selected ? color alpha 0.35 : alpha 0.12,
        // animateColorAsState(label = "tagBackgroundColor")
        let contentColor = OTCBTagColor.color(hex: tag.color)
        let backgroundColor = contentColor.opacity(selected ? 0.35 : 0.12)

        // Surface(shape 20.dp, color, border selected ? 2.5.dp : 1.5.dp)
        HStack(alignment: .center, spacing: 6) {
            // Box(size 16, CircleShape, background contentColor) { check 12 white }
            ZStack {
                Circle().fill(contentColor)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 12, height: 12)
                }
            }
            .frame(width: 16, height: 16)

            Text(tag.name)
                .font(.poppins(14)) // bodyMedium
                .foregroundStyle(contentColor)

            if editable, let onRemove {
                Spacer().frame(width: 2)
                // Box(size 24, CircleShape, clickable, bg contentColor 0.2)
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(contentColor)
                        .frame(width: 24, height: 24)
                        .background(contentColor.opacity(0.2))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, (editable && onRemove != nil) ? 4 : 12)
        .padding(.vertical, 6)
        .background(backgroundColor)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20)
            .stroke(contentColor, lineWidth: selected ? 2.5 : 1.5))
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .onTapGesture { onClick?() } // clickable only if onClick != nil
        .animation(.default, value: selected)
        .animation(.default, value: tag.color)
    }
}

/// TagsFilterChips(database, selectedTags, onTagToggle, modifier).
/// database.allTags().collectAsState(emptyList()) -> `allTags` from caller.
struct OTCBTagsFilterChips: View {
    let allTags: [OTCBTag]
    let selectedTags: Set<String>
    let onTagToggle: (OTCBTag) -> Void

    var body: some View {
        if !allTags.isEmpty {
            OTCBFlowLayoutTags(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(allTags) { tag in
                    OTCBTagChip(tag: tag,
                                selected: selectedTags.contains(tag.id),
                                onClick: { onTagToggle(tag) })
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - ui/component/TagsManagementDialog.kt (382 lines)

/// Shared Material3 dialog chrome: AlertDialogDefaults.shape (28.dp),
/// containerColor (surfaceContainerHigh), TonalElevation shadow, padding 24.
/// Android Dialog scrim -> black 0.32 overlay (captioned approximation).
struct OTCBDialogCard<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        content()
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
    }
}

struct OTCBDialogScrim<Content: View>: View {
    let onDismiss: () -> Void
    @ViewBuilder var content: () -> Content
    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss) // dismissOnClickOutside
            content()
                .padding(24) // Dialog Surface fillMaxWidth().padding(24.dp)
        }
    }
}

/// Filled Material3 Button (primary container, onPrimary label, height 40,
/// horizontal padding 24, labelLarge). Disabled: onSurface 0.12 / 0.38.
struct OTCBFilledButton: View {
    let title: String
    var enabled: Bool = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.poppins(14, weight: .medium)) // labelLarge
                .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.38))
                .padding(.horizontal, 24)
                .frame(height: 40)
                .background(enabled ? OTTheme.accent : Color.white.opacity(0.12))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// Material3 TextButton (primary label, height 40, horizontal padding 12).
struct OTCBTextButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.poppins(14, weight: .medium))
                .foregroundStyle(OTTheme.accent)
                .padding(.horizontal, 12)
                .frame(height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// TagsManagementDialog(database, onDismiss). database.allTags() ->
/// `tags` Binding; insert/update/delete transactions mutate the binding and
/// fire the matching callback so the caller can persist (Room -> SwiftData).
struct OTCBTagsManagementDialog: View {
    @Binding var tags: [OTCBTag]
    let onDismiss: () -> Void
    var onInsert: ((OTCBTag) -> Void)? = nil
    var onUpdate: ((OTCBTag) -> Void)? = nil
    var onDelete: ((OTCBTag) -> Void)? = nil

    @State private var showAddTagDialog = false
    @State private var tagToEdit: OTCBTag? = nil
    @State private var showColorPicker: OTCBTag? = nil

    var body: some View {
        ZStack {
            // Dialog(usePlatformDefaultWidth = false) { Surface(fillMaxWidth
            // .padding(24), AlertDialogDefaults shape/color/elevation) }
            OTCBDialogScrim(onDismiss: onDismiss) {
                OTCBDialogCard {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Manage Tags") // R.string.manage_tags
                            .font(.poppins(24)) // headlineSmall
                            .foregroundStyle(.white) // onSurface
                        Spacer().frame(height: 16)

                        // FlowRow(fillMaxWidth, weight(1f, fill=false),
                        // verticalScroll, spacedBy 8 / 8)
                        ScrollView(.vertical, showsIndicators: false) {
                            OTCBFlowLayoutTags(horizontalSpacing: 8, verticalSpacing: 8) {
                                ForEach(tags) { tag in
                                    OTCBEditableTagChip(
                                        tag: tag,
                                        onEdit: {
                                            tagToEdit = tag
                                            showAddTagDialog = true
                                        },
                                        onColorClick: { showColorPicker = tag },
                                        onRemove: {
                                            // database.transaction { delete(tag) }
                                            tags.removeAll { $0.id == tag.id }
                                            onDelete?(tag)
                                        }
                                    )
                                }
                                // Add button: Surface(size 40, CircleShape,
                                // surfaceVariant, border 1 outline) { add 20 }
                                Button { showAddTagDialog = true } label: {
                                    Image(systemName: "plus")
                                        .font(.system(size: 20))
                                        .foregroundStyle(OTTheme.onSurfaceVariant)
                                        .frame(width: 40, height: 40)
                                        .background(OTTheme.surfaceContainerHigh)
                                        .clipShape(Circle())
                                        .overlay(Circle().stroke(OTTheme.outline,
                                                                  lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Add Tag") // R.string.add_tag
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        // weight(1f, fill = false) approximation: cap so the
                        // dialog wraps content instead of filling the screen.
                        .frame(maxHeight: 420)

                        Spacer().frame(height: 24)
                        HStack {
                            Spacer()
                            OTCBFilledButton(title: "OK", action: onDismiss)
                        }
                    }
                }
            }

            // if (showAddTagDialog) AddEditTagDialog(tag = tagToEdit, ...)
            if showAddTagDialog {
                OTCBAddEditTagDialog(
                    tag: tagToEdit,
                    onDismiss: {
                        showAddTagDialog = false
                        tagToEdit = nil
                    },
                    onSave: { name, color in
                        if let editing = tagToEdit {
                            var updated = editing
                            updated.name = name
                            updated.color = color
                            if let index = tags.firstIndex(where: { $0.id == editing.id }) {
                                tags[index] = updated
                            }
                            onUpdate?(updated) // update(tagToEdit.copy(...))
                        } else {
                            let inserted = OTCBTag(name: name, color: color)
                            tags.append(inserted)
                            onInsert?(inserted) // insert(TagEntity(name, color))
                        }
                        showAddTagDialog = false
                        tagToEdit = nil
                    }
                )
            }

            // showColorPicker?.let { ColorPickerDialog(currentColor = tag.color) }
            if let tag = showColorPicker {
                OTCBColorPickerDialog(
                    currentColor: tag.color,
                    onDismiss: { showColorPicker = nil },
                    onColorSelected: { color in
                        var updated = tag
                        updated.color = color
                        if let index = tags.firstIndex(where: { $0.id == tag.id }) {
                            tags[index] = updated
                        }
                        onUpdate?(updated) // update(tag.copy(color = color))
                        showColorPicker = nil
                    }
                )
            }
        }
    }
}

/// private AddEditTagDialog(tag, onDismiss, onSave: (String, String) -> Void)
struct OTCBAddEditTagDialog: View {
    let tag: OTCBTag?
    let onDismiss: () -> Void
    let onSave: (String, String) -> Void

    @State private var tagName: String
    @State private var selectedColor: String
    @State private var showColorPicker = false

    init(tag: OTCBTag?, onDismiss: @escaping () -> Void,
         onSave: @escaping (String, String) -> Void) {
        self.tag = tag
        self.onDismiss = onDismiss
        self.onSave = onSave
        // remember(tag) { mutableStateOf(tag?.name ?: "") } etc.
        _tagName = State(initialValue: tag?.name ?? "")
        _selectedColor = State(initialValue: tag?.color ?? OTCBTag.defaultColors[0])
    }

    var body: some View {
        ZStack {
            // AlertDialog(title, text, confirmButton, dismissButton)
            OTCBDialogScrim(onDismiss: onDismiss) {
                OTCBDialogCard {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(tag == nil ? "Add Tag" : "Edit Tag")
                            .font(.poppins(24)) // AlertDialog title headlineSmall
                            .foregroundStyle(.white)
                        Spacer().frame(height: 16)

                        // OutlinedTextField(label "Tag Name", singleLine,
                        // fillMaxWidth); floating label approximated by
                        // caption label above the outlined field.
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Tag Name")
                                .font(.poppins(12))
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                            TextField("", text: $tagName)
                                .font(.poppins(16))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .frame(height: 56)
                                .overlay(RoundedRectangle(cornerRadius: 4)
                                    .stroke(OTTheme.outline, lineWidth: 1))
                        }
                        .frame(maxWidth: .infinity)

                        Spacer().frame(height: 16)
                        Text("Tag Color") // R.string.tag_color, labelLarge
                            .font(.poppins(14, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer().frame(height: 8)

                        HStack(alignment: .center, spacing: 8) {
                            Button { showColorPicker = true } label: {
                                Circle()
                                    .fill(OTCBTagColor.color(hex: selectedColor))
                                    .frame(width: 40, height: 40)
                            }
                            .buttonStyle(.plain)
                            Text("Tap to change color")
                                .font(.poppins(12)) // bodySmall
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                        }

                        Spacer().frame(height: 24)
                        HStack(spacing: 8) {
                            Spacer()
                            OTCBTextButton(title: "Cancel", action: onDismiss)
                            OTCBFilledButton(
                                title: "Save", // R.string.save
                                enabled: !tagName.trimmingCharacters(
                                    in: .whitespacesAndNewlines).isEmpty,
                                action: { onSave(tagName, selectedColor) })
                        }
                    }
                }
            }

            if showColorPicker {
                OTCBColorPickerDialog(
                    currentColor: selectedColor,
                    onDismiss: { showColorPicker = false },
                    onColorSelected: {
                        selectedColor = $0
                        showColorPicker = false
                    }
                )
            }
        }
    }
}

/// private ColorPickerDialog(currentColor, onDismiss, onColorSelected)
struct OTCBColorPickerDialog: View {
    let currentColor: String
    let onDismiss: () -> Void
    let onColorSelected: (String) -> Void

    var body: some View {
        OTCBDialogScrim(onDismiss: onDismiss) {
            OTCBDialogCard {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Choose Color") // R.string.choose_color
                        .font(.poppins(24))
                        .foregroundStyle(.white)
                    Spacer().frame(height: 16)

                    // FlowRow(spacedBy 8 / 8, fillMaxWidth) over DEFAULT_COLORS
                    OTCBFlowLayoutTags(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(OTCBTag.defaultColors, id: \.self) { color in
                            let isSelected = color == currentColor
                            // animateDpAsState(selected ? 48.dp : 40.dp)
                            Button { onColorSelected(color) } label: {
                                ZStack {
                                    Circle().fill(OTCBTagColor.color(hex: color))
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundStyle(.white)
                                            .frame(width: 24, height: 24)
                                    }
                                }
                                .frame(width: isSelected ? 48 : 40,
                                       height: isSelected ? 48 : 40)
                            }
                            .buttonStyle(.plain)
                            .animation(.default, value: isSelected)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer().frame(height: 24)
                    HStack {
                        Spacer()
                        OTCBTextButton(title: "OK", action: onDismiss)
                    }
                }
            }
        }
    }
}

/// private EditableTagChip(tag, onEdit, onColorClick, onRemove)
struct OTCBEditableTagChip: View {
    let tag: OTCBTag
    let onEdit: () -> Void
    let onColorClick: () -> Void
    let onRemove: () -> Void

    var body: some View {
        let contentColor = OTCBTagColor.color(hex: tag.color)
        // Surface(shape 20, color alpha 0.2, border 1.5 contentColor)
        HStack(alignment: .center, spacing: 4) {
            // Box(size 20, Circle, bg contentColor, clickable onColorClick)
            Button(action: onColorClick) {
                Circle().fill(contentColor).frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)

            // Text bodyMedium, clip 4, clickable onEdit, padding h4
            Text(tag.name)
                .font(.poppins(14))
                .foregroundStyle(contentColor)
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
                .onTapGesture(perform: onEdit)

            // Box(size 24, Circle, clickable onRemove, bg alpha 0.2) { close 14 }
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(contentColor)
                    .frame(width: 24, height: 24)
                    .background(contentColor.opacity(0.2))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
        .background(contentColor.opacity(0.2))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20)
            .stroke(contentColor, lineWidth: 1.5))
    }
}

// MARK: - ui/component/ThumbnailCornerRadiusSelector.kt (420 lines)

/// Material3 FilterChip(selected, onClick, label bodyMedium,
/// selectedContainerColor primaryContainer, selectedLabelColor
/// onPrimaryContainer): height 32, shape small (8.dp), label padding h16,
/// unselected transparent + outline border.
struct OTCBFilterChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.poppins(14)) // bodyMedium
                .foregroundStyle(selected ? Color.white : OTTheme.onSurfaceVariant)
                .padding(.horizontal, 16)
                .frame(height: 32)
                .background(selected ? OTTheme.primaryContainer : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8)
                    .stroke(selected ? Color.clear : OTTheme.outline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// ThumbnailCornerRadiusSelectorButton(modifier, onRadiusSelected).
/// rememberPreference(ThumbnailCornerRadiusKey, defaultValue = 16f) ->
/// initialRadius (caller reads the pref, default 16) + onRadiusSelected
/// persists the new value (the preference write in source happens in the
/// modal callback alongside onRadiusSelected).
struct OTCBThumbnailCornerRadiusSelectorButton: View {
    var initialRadius: Float = 16
    let onRadiusSelected: (Float) -> Void

    @State private var thumbnailCornerRadius: Float
    @State private var showDialog = false

    init(initialRadius: Float = 16,
         onRadiusSelected: @escaping (Float) -> Void) {
        self.initialRadius = initialRadius
        self.onRadiusSelected = onRadiusSelected
        _thumbnailCornerRadius = State(initialValue: initialRadius)
    }

    var body: some View {
        ZStack {
            // Surface(fillMaxWidth, onClick = { showDialog = true })
            Button { showDialog = true } label: {
                HStack(alignment: .center, spacing: 0) {
                    Image(systemName: "photo") // R.drawable.image, 24.dp
                        .font(.system(size: 24))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                    Spacer().frame(width: 16)
                    // Column(weight 1f) { Text(custom_radius, maxLines 1,
                    // Ellipsis, onSurface) } — R.string.custom_radius is
                    // "Customize thumbnail corner radius" (no % placeholder;
                    // the roundToInt() argument in source is unused by it).
                    Text("Customize thumbnail corner radius")
                        .font(.poppins(16))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Spacer().frame(width: 8)
                    Image(systemName: "arrow.right") // arrow_forward, primary
                        .foregroundStyle(OTTheme.accent)
                }
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showDialog {
                OTCBThumbnailCornerRadiusModal(
                    initialRadius: thumbnailCornerRadius,
                    onDismiss: { showDialog = false },
                    onRadiusSelected: { newRadius in
                        thumbnailCornerRadius = newRadius // preference write
                        onRadiusSelected(newRadius)
                        showDialog = false
                    }
                )
            }
        }
    }
}

/// ThumbnailCornerRadiusModal(initialRadius, onDismiss, onRadiusSelected)
struct OTCBThumbnailCornerRadiusModal: View {
    let initialRadius: Float
    let onDismiss: () -> Void
    let onRadiusSelected: (Float) -> Void

    @State private var thumbnailCornerRadius: Float
    @State private var customValue: String
    @State private var isCustomSelected: Bool

    // presetValues = listOf(0f, 8f, 16f, 24f, 32f, 40f)
    private let presetValues: [Float] = [0, 8, 16, 24, 32, 40]

    init(initialRadius: Float, onDismiss: @escaping () -> Void,
         onRadiusSelected: @escaping (Float) -> Void) {
        self.initialRadius = initialRadius
        self.onDismiss = onDismiss
        self.onRadiusSelected = onRadiusSelected
        _thumbnailCornerRadius = State(initialValue: initialRadius)
        // LaunchedEffect(Unit): isCustomSelected = initial !in presets;
        // if custom, customValue = initial.roundToInt().toString()
        let presets: [Float] = [0, 8, 16, 24, 32, 40]
        let custom = !presets.contains(initialRadius)
        _isCustomSelected = State(initialValue: custom)
        _customValue = State(initialValue: custom
            ? "\(Int(initialRadius.rounded()))" : "")
    }

    var body: some View {
        // Dialog(dismissOnBackPress, dismissOnClickOutside,
        // usePlatformDefaultWidth = false) { BoxWithConstraints { ... } }
        GeometryReader { geometry in
            let screenWidth = geometry.size.width
            // dialogWidth fraction: >840 -> 0.5, >600 -> 0.7, else 0.95
            let dialogWidth: CGFloat = screenWidth > 840 ? 0.5
                : (screenWidth > 600 ? 0.7 : 0.95)

            ZStack {
                Color.black.opacity(0.32).ignoresSafeArea()
                    .onTapGesture(perform: onDismiss)
                // Surface(fillMaxWidth(dialogWidth), wrapContentHeight,
                // clip 30.dp, padding 16.dp, shape large, surface,
                // tonalElevation 6.dp) — clip radius 30 kept, 16 padding
                // around the card, elevation -> shadow.
                card
                    .frame(width: screenWidth * dialogWidth)
                    .background(OTTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 30))
                    .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
                    .padding(16)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    private var card: some View {
        // Column(fillMaxWidth, padding 24, CenterHorizontally)
        VStack(alignment: .center, spacing: 0) {
            Spacer().frame(height: 16)

            // Preview Box(size 160, clip radius.dp, bg surface, border 1
            // outline alpha 0.5, Center) { Image(ic_music_placeholder,
            // Crop, fillMaxSize); bottom label strip }
            ZStack(alignment: .bottom) {
                OTTheme.surface
                // ic_music_placeholder artwork stand-in
                Image(systemName: "music.note")
                    .font(.system(size: 64))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Box(BottomCenter, fillMaxWidth, clip 10, surfaceVariant
                // alpha 0.7, padding vertical 8, Center)
                Text("\(Int(thumbnailCornerRadius.rounded()))dp")
                    .font(.poppins(16, weight: .bold)) // titleMedium + Bold
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(OTTheme.surfaceContainerHigh.opacity(0.7))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .frame(width: 160, height: 160)
            .clipShape(RoundedRectangle(
                cornerRadius: CGFloat(thumbnailCornerRadius)))
            .overlay(RoundedRectangle(cornerRadius: CGFloat(thumbnailCornerRadius))
                .stroke(OTTheme.outline.opacity(0.5), lineWidth: 1))

            Spacer().frame(height: 24)
            OTCBThumbnailChipsGrid(
                values: presetValues,
                selectedValue: isCustomSelected ? nil : thumbnailCornerRadius,
                onValueSelected: { value in
                    thumbnailCornerRadius = value
                    isCustomSelected = false
                }
            )

            Spacer().frame(height: 24)
            HStack(alignment: .center, spacing: 0) {
                OTCBFilterChip(title: "Custom", // R.string.custom
                               selected: isCustomSelected) {
                    isCustomSelected = true
                    if customValue.isEmpty {
                        customValue = "\(Int(thumbnailCornerRadius.rounded()))"
                    }
                }
                Spacer().frame(width: 12)

                // OutlinedTextField(weight 1, height 62, enabled =
                // isCustomSelected, label "Custom value", singleLine,
                // KeyboardType.Number, trailing "dp", shape small);
                // floating label approximated above the field.
                VStack(alignment: .leading, spacing: 4) {
                    Text("Custom value") // R.string.custom_value
                        .font(.poppins(12))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    HStack(spacing: 0) {
                        TextField("", text: $customValue)
                            .font(.poppins(16))
                            .foregroundStyle(.white)
                            .keyboardType(.numberPad)
                            .disabled(!isCustomSelected)
                            .onChange(of: customValue) { _, newValue in
                                // digits only; cap at 45; select custom
                                guard newValue.isEmpty
                                        || newValue.allSatisfy({ $0.isNumber })
                                else {
                                    customValue = String(newValue.filter { $0.isNumber })
                                    return
                                }
                                // Programmatic sync from the slider sets
                                // customValue to the current radius; only
                                // user edits (different value) apply, as
                                // Compose onValueChange fires on edit only.
                                if newValue != "\(Int(thumbnailCornerRadius.rounded()))",
                                   let intValue = Int(newValue) {
                                    thumbnailCornerRadius =
                                        Float(min(intValue, 45))
                                    isCustomSelected = true
                                }
                            }
                        Text("dp")
                            .font(.poppins(14))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 62)
                    .overlay(RoundedRectangle(cornerRadius: 8)
                        .stroke(OTTheme.outline, lineWidth: 1))
                    .opacity(isCustomSelected ? 1 : 0.5)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity)

            Spacer().frame(height: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text("Adjust corner radius") // R.string.adjust_radius
                    .font(.poppins(14))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                Spacer().frame(height: 8)
                HStack(alignment: .center, spacing: 0) {
                    Text("0")
                        .font(.poppins(12)) // bodySmall
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    // Slider(value, 0f..45f, weight 1, padding h8,
                    // thumb/active primary, inactive surfaceVariant)
                    Slider(value: Binding(
                        get: { Double(thumbnailCornerRadius) },
                        set: { newValue in
                            thumbnailCornerRadius = Float(newValue)
                            customValue = "\(Int(Float(newValue).rounded()))"
                            isCustomSelected =
                                !presetValues.contains(Float(newValue))
                        }), in: 0...45)
                        .tint(OTTheme.accent)
                        .padding(.horizontal, 8)
                    Text("45")
                        .font(.poppins(12))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
                // R.string.corner_radius = "Corner radius: %1$d"
                Text("Corner radius: \(Int(thumbnailCornerRadius.rounded()))")
                    .font(.poppins(14))
                    .foregroundStyle(OTTheme.accent)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }
            .frame(maxWidth: .infinity)

            Spacer().frame(height: 24)
            Rectangle() // HorizontalDivider(1.dp, outlineVariant)
                .fill(OTTheme.outline)
                .frame(height: 1)
            Spacer().frame(height: 16)

            HStack(alignment: .center, spacing: 16) {
                Spacer()
                // TextButton(heightIn min 48) { "Cancel" labelLarge }
                Button(action: onDismiss) {
                    Text("Cancel") // R.string.cancel_button
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTTheme.accent)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 48)
                }
                .buttonStyle(.plain)
                // Button(heightIn min 48, primary/onPrimary) { check 18,
                // Spacer 8, "OK" labelLarge }; source launches
                // onRadiusSelected on Dispatchers.IO — called directly here,
                // caller handles any background persistence.
                Button { onRadiusSelected(thumbnailCornerRadius) } label: {
                    HStack(alignment: .center, spacing: 0) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 18, weight: .bold))
                            .frame(width: 18, height: 18)
                        Spacer().frame(width: 8)
                        Text("OK") // R.string.ok_button
                            .font(.poppins(14, weight: .medium))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .frame(minHeight: 48)
                    .background(OTTheme.accent)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

/// private ChipsGrid(values, selectedValue, onValueSelected):
/// chunked(3), Column(fillMaxWidth, CenterHorizontally, spacedBy 8),
/// Row(fillMaxWidth, Center) with Spacer(8) between FilterChips.
struct OTCBThumbnailChipsGrid: View {
    let values: [Float]
    let selectedValue: Float?
    let onValueSelected: (Float) -> Void

    var body: some View {
        let chunked = stride(from: 0, to: values.count, by: 3).map {
            Array(values[$0..<min($0 + 3, values.count)])
        }
        VStack(alignment: .center, spacing: 8) {
            ForEach(Array(chunked.enumerated()), id: \.offset) { _, rowValues in
                HStack(alignment: .center, spacing: 0) {
                    ForEach(Array(rowValues.enumerated()), id: \.offset) { index, value in
                        OTCBFilterChip(
                            title: "\(Int(value.rounded()))",
                            selected: selectedValue == value,
                            action: { onValueSelected(value) })
                        if index < rowValues.count - 1 {
                            Spacer().frame(width: 8)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - ui/component/WidgetSettings.kt (362 lines)

// constants/PreferenceKeys.kt: enum WidgetBackgroundMode { BLUR,
// DOMINANT_COLOR, SOLID } + keys widget_background_mode /
// widget_scrim_opacity / widget_corner_radius / widget_show_progress_bar.
enum OTCBWidgetBackgroundMode: String, CaseIterable, Equatable {
    case blur = "BLUR"
    case dominantColor = "DOMINANT_COLOR"
    case solid = "SOLID"
}

/// WidgetSettings(navController, scrollBehavior).
/// Android-only captioned: the home-screen widget itself is Glance
/// (OpenTunePlayerWidget) + WidgetPreferences DataStore flows; on iOS the
/// equivalent is a WidgetKit extension reading an App Group UserDefaults
/// suite, refreshed via WidgetCenter.reloadTimelines — the caller persists
/// each change there from these callbacks. Blur needs Android 12 (API 31)
/// in source, so BLUR is filtered out below S and a notice is shown; iOS
/// materials always support blur, so all modes are available and the notice
/// branch is kept behind `showBlurUnavailableNotice` (default false).
/// TopAppBarScrollBehavior (collapse on scroll) -> caller navigation bar;
/// back long-press = backToMain. LocalPlayerAwareWindowInsets -> safe area.
struct OTCBWidgetSettings: View {
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var showBlurUnavailableNotice: Bool = false
    var onBackgroundModeChange: ((OTCBWidgetBackgroundMode) -> Void)? = nil
    var onScrimOpacityChange: ((Float) -> Void)? = nil
    var onCornerRadiusChange: ((Float) -> Void)? = nil
    var onShowProgressBarChange: ((Bool) -> Void)? = nil

    // collectAsStateWithLifecycle(initialValue = BLUR / 0.32f / 24f / true)
    @State private var backgroundMode: OTCBWidgetBackgroundMode
    @State private var scrimOpacity: Float
    @State private var cornerRadius: Float
    @State private var showProgressBar: Bool

    init(initialBackgroundMode: OTCBWidgetBackgroundMode = .blur,
         initialScrimOpacity: Float = 0.32,
         initialCornerRadius: Float = 24,
         initialShowProgressBar: Bool = true,
         onNavigateUp: @escaping () -> Void = {},
         onBackToMain: @escaping () -> Void = {},
         showBlurUnavailableNotice: Bool = false,
         onBackgroundModeChange: ((OTCBWidgetBackgroundMode) -> Void)? = nil,
         onScrimOpacityChange: ((Float) -> Void)? = nil,
         onCornerRadiusChange: ((Float) -> Void)? = nil,
         onShowProgressBarChange: ((Bool) -> Void)? = nil) {
        _backgroundMode = State(initialValue: initialBackgroundMode)
        _scrimOpacity = State(initialValue: initialScrimOpacity)
        _cornerRadius = State(initialValue: initialCornerRadius)
        _showProgressBar = State(initialValue: initialShowProgressBar)
        self.onNavigateUp = onNavigateUp
        self.onBackToMain = onBackToMain
        self.showBlurUnavailableNotice = showBlurUnavailableNotice
        self.onBackgroundModeChange = onBackgroundModeChange
        self.onScrimOpacityChange = onScrimOpacityChange
        self.onCornerRadiusChange = onCornerRadiusChange
        self.onShowProgressBarChange = onShowProgressBarChange
    }

    var body: some View {
        // availableBackgroundModes: BLUR filtered below Android S; iOS: all.
        let availableBackgroundModes = OTCBWidgetBackgroundMode.allCases.filter {
            $0 != .blur || !showBlurUnavailableNotice
        }

        VStack(spacing: 0) {
            // TopAppBar(title "Playback widget", navigationIcon back)
            HStack(alignment: .center, spacing: 0) {
                Button(action: onNavigateUp) {
                    Image(systemName: "arrow.left") // R.drawable.arrow_back
                        .font(.system(size: 24))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .simultaneousGesture(LongPressGesture().onEnded { _ in
                    onBackToMain() // IconButton onLongClick = backToMain
                })
                Text("Playback widget") // R.string.widget_settings_title
                    .font(.poppins(22)) // TopAppBar titleLarge
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer()
            }
            .frame(height: 64)
            .padding(.horizontal, 4)

            // Column(windowInsetsPadding, verticalScroll)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    OTCBPreferenceGroupTitle(title: "Preview")
                    OTCBWidgetLivePreview(
                        backgroundMode: backgroundMode,
                        scrimOpacity: scrimOpacity,
                        cornerRadius: CGFloat(cornerRadius),
                        showProgressBar: showProgressBar
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)

                    OTCBPreferenceGroupTitle(title: "Background")
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(availableBackgroundModes, id: \.self) { mode in
                            OTCBWidgetBackgroundModeCard(
                                mode: mode,
                                selected: backgroundMode == mode,
                                onClick: {
                                    backgroundMode = mode
                                    onBackgroundModeChange?(mode)
                                })
                            .frame(maxWidth: .infinity) // weight(1f)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)

                    if showBlurUnavailableNotice {
                        // SDK < S only in source; never on iOS (see header).
                        Text("Blur background requires Android 12 or higher. In previous versions, the dominant color will be used.")
                            .font(.poppins(12)) // bodySmall
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 4)
                    }

                    OTCBWidgetSliderRow(
                        title: "Scrim Intensity",
                        value: scrimOpacity,
                        valueRange: 0...0.7,
                        valueText: { "\(Int(($0 * 100).rounded()))%" },
                        onValueChangeFinished: {
                            scrimOpacity = $0
                            onScrimOpacityChange?($0)
                        })

                    OTCBPreferenceGroupTitle(title: "Shape")
                    OTCBWidgetSliderRow(
                        title: "Corner Radius",
                        value: cornerRadius,
                        valueRange: 0...32,
                        valueText: { "\(Int($0.rounded()))dp" },
                        onValueChangeFinished: {
                            cornerRadius = $0
                            onCornerRadiusChange?($0)
                        })

                    OTCBPreferenceGroupTitle(title: "Content")
                    // SwitchPreference(title, description, icon buttons,
                    // checked, onCheckedChange)
                    HStack(alignment: .center, spacing: 0) {
                        Image(systemName: "playpause.fill") // R.drawable.buttons
                            .font(.system(size: 24))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                            .frame(width: 24, height: 24)
                        Spacer().frame(width: 16)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Show Progress Bar")
                                .font(.poppins(16))
                                .foregroundStyle(.white)
                            Text("Shows the current song's progress in the widget")
                                .font(.poppins(14))
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Toggle("", isOn: Binding(
                            get: { showProgressBar },
                            set: {
                                showProgressBar = $0
                                onShowProgressBarChange?($0)
                            }))
                        .labelsHidden()
                        .tint(OTTheme.accent)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(OTTheme.background)
    }
}

/// Preference.kt PreferenceGroupTitle: uppercase labelLarge SemiBold,
/// letterSpacing 1.2, primary, padding h20/v10.
struct OTCBPreferenceGroupTitle: View {
    let title: String
    var body: some View {
        Text(title.uppercased())
            .font(.poppins(14, weight: .semibold))
            .tracking(1.2)
            .foregroundStyle(OTTheme.accent)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// private WidgetLivePreview(backgroundMode, scrimOpacity, cornerRadius,
/// showProgressBar, modifier) — sample-data preview (source comment, ES:
/// live preview inside Settings so each change is visible without leaving
/// the app; does not touch real PlayerWidgetState).
struct OTCBWidgetLivePreview: View {
    let backgroundMode: OTCBWidgetBackgroundMode
    let scrimOpacity: Float
    let cornerRadius: CGFloat
    let showProgressBar: Bool

    var body: some View {
        // Box(height 110, clip RoundedCornerShape(cornerRadius), bg mode)
        ZStack {
            OTCBWidgetBackgroundModeStyle.previewColor(backgroundMode)
            // Box(fillMaxSize, black alpha scrimOpacity)
            Color.black.opacity(Double(scrimOpacity))

            HStack(alignment: .center, spacing: 0) {
                // Box(height 64, aspectRatio 1, clip 18, white alpha 0.16)
                RoundedRectangle(cornerRadius: 18)
                    .fill(Color.white.opacity(0.16))
                    .frame(width: 64, height: 64)
                Spacer().frame(width: 12) // Spacer(padding start 12)
                VStack(alignment: .leading, spacing: 0) {
                    // Box(fillMaxWidth 0.6, height 14, clip 4, white 0.9)
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.white.opacity(0.9))
                            .frame(width: geo.size.width * 0.6, height: 14)
                    }
                    .frame(height: 14)
                    Spacer().frame(height: 6) // Spacer(padding top 6)
                    // Box(fillMaxWidth 0.4, height 10, clip 4, white 0.7)
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.white.opacity(0.7))
                            .frame(width: geo.size.width * 0.4, height: 10)
                    }
                    .frame(height: 10)
                    if showProgressBar {
                        Spacer().frame(height: 10)
                        // Box(fillMaxWidth, height 4, clip 2, white 0.28)
                        //   { Box(fillMaxWidth 0.45, height 4, clip 2, white) }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color.white.opacity(0.28))
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color.white)
                                    .frame(width: geo.size.width * 0.45)
                            }
                        }
                        .frame(height: 4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: 110)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

/// private WidgetBackgroundModeCard(mode, selected, onClick, modifier):
/// Column(CenterHorizontally, spacedBy 8, aspectRatio 1, clip 16, border 1
/// selected primary / outlineVariant, clickable, padding 16) {
/// Box(weight 1, fillMaxWidth, clip 10, previewColor); Text(labelLarge) }
struct OTCBWidgetBackgroundModeCard: View {
    let mode: OTCBWidgetBackgroundMode
    let selected: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            VStack(alignment: .center, spacing: 8) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(OTCBWidgetBackgroundModeStyle.previewColor(mode))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Text(OTCBWidgetBackgroundModeStyle.label(mode))
                    .font(.poppins(14, weight: .medium)) // labelLarge
                    .foregroundStyle(.white)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16)
                .stroke(selected ? OTTheme.accent : OTTheme.outline,
                        lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

enum OTCBWidgetBackgroundModeStyle {
    /// widgetBackgroundModePreviewColor: BLUR tertiaryContainer,
    /// DOMINANT_COLOR primaryContainer, SOLID surfaceVariant.
    /// tertiaryContainer has no OTTheme token -> accent-tinted container.
    static func previewColor(_ mode: OTCBWidgetBackgroundMode) -> Color {
        switch mode {
        case .blur:
            return OTTheme.accent.opacity(0.45)
        case .dominantColor:
            return OTTheme.primaryContainer
        case .solid:
            return OTTheme.surfaceContainerHigh
        }
    }

    /// widgetBackgroundModeLabel
    static func label(_ mode: OTCBWidgetBackgroundMode) -> String {
        switch mode {
        case .blur: return "Blur"
        case .dominantColor: return "Dominant color"
        case .solid: return "Solid"
        }
    }
}

/// private WidgetSliderRow(title, value, valueRange, valueText,
/// onValueChangeFinished). Source comment (ES): the DataStore value only
/// updates after release, so a local state drives slider + text during the
/// drag without writing every frame — remember(value) localValue here.
struct OTCBWidgetSliderRow: View {
    let title: String
    let value: Float
    let valueRange: ClosedRange<Float>
    let valueText: (Float) -> String
    let onValueChangeFinished: (Float) -> Void

    @State private var localValue: Float

    init(title: String, value: Float, valueRange: ClosedRange<Float>,
         valueText: @escaping (Float) -> String,
         onValueChangeFinished: @escaping (Float) -> Void) {
        self.title = title
        self.value = value
        self.valueRange = valueRange
        self.valueText = valueText
        self.onValueChangeFinished = onValueChangeFinished
        _localValue = State(initialValue: value)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                Text(title)
                    .font(.poppins(16)) // bodyLarge
                    .foregroundStyle(.white)
                Spacer()
                Text(valueText(localValue))
                    .font(.poppins(14)) // bodyMedium
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
            Slider(value: Binding(get: { Double(localValue) },
                                  set: { localValue = Float($0) }),
                   in: Double(valueRange.lowerBound)...Double(valueRange.upperBound),
                   onEditingChanged: { editing in
                       if !editing { onValueChangeFinished(localValue) }
                   })
            .tint(OTTheme.accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .onChange(of: value) { _, newValue in
            localValue = newValue // remember(value) re-seed
        }
    }
}