// ScreensB.swift — Batch 8A line-by-line port (OpenTune Android -> iOS SwiftUI)
// Source: android-src/src/main/kotlin/com/arturo254/opentune/ui/screens/
// Files ported (30 Kotlin files, 21,513 lines):
//  LoginScreen.kt (189), MoodAndGenresScreen.kt (377), MusicVideoScreen.kt (357),
//  NavigationBuilder.kt (473), NewReleaseScreen.kt (1199), OnboardingPresentation.kt (1368),
//  Screens.kt (61), StatsScreen.kt (798), YearInMusicScreen.kt (3480), YouTubeBrowseScreen.kt (289),
//  library/FolderFilterBottomSheet.kt (345), library/LibraryAlbumsScreen.kt (351),
//  library/LibraryArtistsScreen.kt (330), library/LibraryMixScreen.kt (1117),
//  library/LibraryPlaylistsScreen.kt (556), library/LibraryScreen.kt (260),
//  library/LibrarySongsScreen.kt (378), library/LibrarySpotifyPlaylistsScreen.kt (100),
//  library/LocalSongsScreen.kt (585), musicrecognition/MusicRecognitionScreen.kt (1253),
//  playlist/AutoPlaylistScreen.kt (919), playlist/CachePlaylistScreen.kt (777),
//  playlist/LocalPlaylistScreen.kt (1559), playlist/OnlinePlaylistScreen.kt (1187),
//  playlist/PlaylistSuggestionSection.kt (259), playlist/SpotifyPlaylistScreen.kt (963),
//  playlist/TopPlaylistScreen.kt (926), search/LocalSearchScreen.kt (295),
//  search/OnlineSearchResult.kt (380), search/OnlineSearchScreen.kt (374)
// Types OTSB-prefixed (OTSB4/5/6/7 where parts defined same-named helpers).
// Deps injected as config/closures with defaults; iOS-impossible captioned inline.
// Not compile-verified (no Xcode on VM).
import SwiftUI
import Foundation
import Combine

// screensB_part1.swift — Batch 8A part 1, line-by-line Android (Compose) -> iOS 17 SwiftUI port.
// Parent adds: import SwiftUI / Foundation / Combine (no imports in this fragment, per task).
// Source root: android-src/src/main/kotlin/com/arturo254/opentune/ui/screens/
//   LoginScreen.kt (189), MoodAndGenresScreen.kt (377), MusicVideoScreen.kt (357),
//   NavigationBuilder.kt (473), Screens.kt (61), YouTubeBrowseScreen.kt (289), StatsScreen.kt (798)
//   = 7 files, 2544 Kotlin lines.
// Conventions: dp -> pt 1:1, sp -> pt font size, Poppins via .custom("Poppins", size:),
// accent #ED5564, bg #050507, containers #0D0D10 / #141418 / #222228.
// ALL top-level types are OTSB-prefixed (grep of OpenTuneIOS/**/*.swift found no OTSB* types).
// Nav/player/DB/ViewModel/WebView dependencies are injected closures/bindings/config with
// working defaults; Android route strings are passed verbatim for the parent router.
// LocalPlayerAwareWindowInsets -> SwiftUI safe area + bottomPadding param (default 168 =
// floating glass toolbar 72 + mini player 64 + spacing, matching the rest of the port).
// combinedClickable(onClick/onLongClick) -> LongPressGesture.exclusively(before: TapGesture());
// HapticFeedbackType.LongPress -> .sensoryFeedback(.impact(weight: .heavy), trigger:).

// MARK: - OTSB shared palette / typography / atoms (theme tokens, no Kotlin file)

enum OTSBPalette {
    static let accent = Color(red: 0xED / 255, green: 0x55 / 255, blue: 0x64 / 255) // #ED5564
    static let background = Color(red: 0x05 / 255, green: 0x05 / 255, blue: 0x07 / 255) // #050507
    static let containerLow = Color(red: 0x0D / 255, green: 0x0D / 255, blue: 0x10 / 255) // #0D0D10
    static let container = Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x18 / 255) // #141418
    static let containerHigh = Color(red: 0x22 / 255, green: 0x22 / 255, blue: 0x28 / 255) // #222228
    static let onSurface = Color.white
    static let onSurfaceVariant = Color.white.opacity(0.62)
    static let outlineVariant = Color.white.opacity(0.14)
    // MaterialTheme.colorScheme.secondary/tertiary/containers are dynamic-color on Android;
    // iOS has no equivalent palette extraction here, so fixed harmonised tones are used.
    static let secondary = Color(red: 0xF2 / 255, green: 0xA6 / 255, blue: 0x5A / 255)
    static let tertiary = Color(red: 0x7C / 255, green: 0x6F / 255, blue: 0xF0 / 255)
    static let primaryContainer = accent.opacity(0.32)
    static let secondaryContainer = secondary.opacity(0.28)

    /// Compose Color(Long) is packed ARGB.
    static func color(argb: UInt64) -> Color {
        Color(
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            opacity: Double((argb >> 24) & 0xFF) / 255 == 0 ? 1 : Double((argb >> 24) & 0xFF) / 255
        )
    }
}

enum OTSBFont {
    static func poppins(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom("Poppins", size: size).weight(weight)
    }
    // Material3 type scale sizes used by these screens (sp -> pt).
    static let displayMedium = poppins(45) // StatsScreen pie total (FontWeight.Bold applied at call site)
    static let titleLarge = poppins(22)
    static let titleMedium = poppins(16)
    static let bodyMedium = poppins(14)
    static let labelLarge = poppins(14, .medium)
    static let labelMedium = poppins(12, .medium)
    static let labelSmall = poppins(11, .medium)
}

/// ui/component/IconButton.kt: 48dp touch target, tap + optional long-press (backToMain).
struct OTSBIconButton: View {
    var systemName: String
    var size: CGFloat = 24
    var tint: Color = .white
    var action: () -> Void = {}
    var longPressAction: (() -> Void)? = nil
    @State private var hapticTrigger = 0

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.82))
            .foregroundStyle(tint)
            .frame(width: 48, height: 48)
            .contentShape(Rectangle())
            .gesture(
                LongPressGesture(minimumDuration: 0.45)
                    .exclusively(before: TapGesture())
                    .onEnded { value in
                        switch value {
                        case .first:
                            if let longPressAction {
                                hapticTrigger += 1
                                longPressAction()
                            } else {
                                action()
                            }
                        case .second:
                            action()
                        }
                    }
            )
            .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTrigger)
    }
}

/// Material3 TopAppBar (64dp) as overlaid by Login/YouTubeBrowse/Stats (no Scaffold there),
/// and as Scaffold topBar in MusicVideoScreen. Transparent container by default.
struct OTSBTopBar<Title: View, Actions: View>: View {
    var onNavigateUp: () -> Void = {}
    var onBackToMain: (() -> Void)? = nil
    var containerColor: Color = .clear
    @ViewBuilder var title: () -> Title
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        HStack(spacing: 0) {
            OTSBIconButton(systemName: "chevron.left", action: onNavigateUp, longPressAction: onBackToMain)
            title()
                .frame(maxWidth: .infinity, alignment: .leading)
            actions()
        }
        .padding(.horizontal, 4)
        .frame(height: 64)
        .background(containerColor)
    }
}

extension OTSBTopBar where Actions == EmptyView {
    init(onNavigateUp: @escaping () -> Void = {}, onBackToMain: (() -> Void)? = nil,
         containerColor: Color = .clear, @ViewBuilder title: @escaping () -> Title) {
        self.onNavigateUp = onNavigateUp
        self.onBackToMain = onBackToMain
        self.containerColor = containerColor
        self.title = title
        self.actions = { EmptyView() }
    }
}

/// ui/component/NavigationTitle.kt: Row(spacing 12, padding h12/v12), titleLarge Bold primary, 1 line.
struct OTSBNavigationTitle: View {
    var title: String
    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(OTSBFont.titleLarge.weight(.bold))
                .foregroundStyle(OTSBPalette.accent)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Coil AsyncImage stand-in with the port's placeholder container.
struct OTSBThumbnail: View {
    var url: URL?
    var cornerRadius: CGFloat = 8
    var isActive: Bool = false
    var isPlaying: Bool = false

    var body: some View {
        ZStack {
            OTSBPalette.containerHigh
            if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        Image(systemName: "music.note")
                            .foregroundStyle(OTSBPalette.onSurfaceVariant)
                    }
                }
            } else {
                Image(systemName: "music.note")
                    .foregroundStyle(OTSBPalette.onSurfaceVariant)
            }
            if isActive {
                Color.black.opacity(0.45)
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.white)
            }
        }
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

/// ui/component/shimmer placeholders (ShimmerHost + TextPlaceholder/GridItemPlaceHolder).
struct OTSBShimmerBlock: View {
    var height: CGFloat
    var cornerRadius: CGFloat = 8
    @State private var dimmed = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(OTSBPalette.containerHigh)
            .frame(height: height)
            .opacity(dimmed ? 0.45 : 0.9)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    dimmed = true
                }
            }
    }
}

// MARK: - LoginScreen.kt (189 lines)

/// const val LOGIN_ROUTE / LOGIN_URL_ARGUMENT / DEFAULT_LOGIN_URL + buildLoginRoute().
enum OTSBLogin {
    static let route = "login"
    static let urlArgument = "url"
    static let defaultURLString =
        "https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmusic.youtube.com"

    /// buildLoginRoute(startUrl): blank -> "login", else "login?url=<Uri.encode(url)>".
    static func buildRoute(startURL: String? = nil) -> String {
        guard let resolved = startURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !resolved.isEmpty else { return route }
        let encoded = resolved.addingPercentEncoding(withAllowedCharacters: .alphanumerics
            .union(CharacterSet(charactersIn: "-_.!~*'()"))) ?? resolved
        return "\(route)?\(urlArgument)=\(encoded)"
    }

    /// mergeYouTubeCookies(): later hosts overwrite earlier keys, "; "-joined "k=v" pairs.
    /// Android reads CookieManager for the three hosts below; on iOS the parent passes
    /// WKHTTPCookieStore cookies formatted the same way, in the same host order.
    static let cookieHosts = [
        "https://music.youtube.com",
        "https://www.youtube.com",
        "https://youtube.com",
    ]

    static func mergeCookies(cookieStrings: [String]) -> String? {
        var parts: [(key: String, value: String)] = [] // LinkedHashMap: insertion order kept
        for cookieString in cookieStrings {
            for rawPart in cookieString.split(separator: ";") {
                let part = rawPart.trimmingCharacters(in: .whitespaces)
                if part.isEmpty { continue }
                guard let separator = part.firstIndex(of: "="),
                      part.distance(from: part.startIndex, to: separator) > 0 else { continue }
                let key = String(part[..<separator]).trimmingCharacters(in: .whitespaces)
                let value = String(part[part.index(after: separator)...])
                    .trimmingCharacters(in: .whitespaces)
                if key.isEmpty { continue }
                if let existing = parts.firstIndex(where: { $0.key == key }) {
                    parts[existing].value = value
                } else {
                    parts.append((key, value))
                }
            }
        }
        if parts.isEmpty { return nil }
        return parts.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }

    /// JS injected on every finished youtube.com page (verbatim from onPageFinished).
    static let visitorDataScript =
        "javascript:Android.onRetrieveVisitorData(window.yt.config_.VISITOR_DATA)"
    static let dataSyncIDScript =
        "javascript:Android.onRetrieveDataSyncId(window.yt.config_.DATASYNC_ID)"
    static let poTokenScript =
        "javascript:void((function(){try{var c=window.ytcfg;if(c&&c.get){var t=c.get('PO_TOKEN');if(t){Android.onRetrievePoToken(t);return}}var s=document.querySelectorAll('script');for(var i=0;i<s.length;i++){var m=s[i].textContent.match(/\"PO_TOKEN\":\"([^\"]+)\"/);if(m){Android.onRetrievePoToken(m[1]);return}}}catch(e){}})())"
}

/// YouTube.accountInfo() result fields consumed by LoginScreen.
struct OTSBAccountInfo {
    var name: String
    var email: String?
    var channelHandle: String?
}

/// Callbacks the injected WKWebView must wire to its "Android" JS bridge + navigation delegate.
/// iOS-impossible note: Android WebView + @JavascriptInterface has no 1:1 iOS twin; the parent
/// implements this with WKWebView + WKUserContentController (script message handler named
/// "Android", evaluating OTSBLogin.*Script on didFinish) — WebKit is not imported in this
/// fragment, so the web view itself is injected via `webContent`.
struct OTSBLoginCallbacks {
    var onRetrieveVisitorData: (String?) -> Void
    var onRetrieveDataSyncID: (String?) -> Void
    var onRetrievePoToken: (String?) -> Void
    /// onPageFinished(url, cookieStringsForOTSBLogin.cookieHosts)
    var onPageFinished: (String?, [String]) -> Void
    var onCanGoBackChange: (Bool) -> Void
}

struct OTSBLoginScreen: View {
    var startURL: String? = nil
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {}
    /// YouTube.accountInfo(); nil result = onFailure { reportException(it) } (parent logs).
    var accountInfo: @MainActor () async -> OTSBAccountInfo? = { nil }
    /// AndroidView { WebView }: javaScriptEnabled, zoom on, zoom controls hidden,
    /// CookieManager.setAcceptCookie(true). Injected WKWebView equivalent (see above).
    var webContent: (URL, OTSBLoginCallbacks) -> AnyView = { url, _ in
        AnyView(
            VStack(spacing: 12) {
                Image(systemName: "globe")
                    .font(.system(size: 40))
                    .foregroundStyle(OTSBPalette.accent)
                Text(url.absoluteString)
                    .font(OTSBFont.labelSmall)
                    .foregroundStyle(OTSBPalette.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OTSBPalette.background)
        )
    }
    /// webView?.goBack() for the BackHandler path.
    var onWebBack: () -> Void = {}

    // rememberPreference keys/defaults, verbatim (PreferenceKeys.kt):
    @AppStorage("visitorData") private var visitorData = "" // VisitorDataKey
    @AppStorage("dataSyncId") private var dataSyncID = "" // DataSyncIdKey
    @AppStorage("innerTubeCookie") private var innerTubeCookie = "" // InnerTubeCookieKey
    @AppStorage("poToken") private var poToken = "" // PoTokenKey
    @AppStorage("accountName") private var accountName = "" // AccountNameKey
    @AppStorage("accountEmail") private var accountEmail = "" // AccountEmailKey
    @AppStorage("accountChannelHandle") private var accountChannelHandle = "" // AccountChannelHandleKey

    @State private var canGoBack = false // webView?.canGoBack() == true

    init(startURL: String? = nil,
         onNavigateUp: @escaping () -> Void = {},
         onBackToMain: @escaping () -> Void = {},
         accountInfo: @escaping @MainActor () async -> OTSBAccountInfo? = { nil },
         webContent: @escaping (URL, OTSBLoginCallbacks) -> AnyView = { url, _ in
             AnyView(
                 VStack(spacing: 12) {
                     Image(systemName: "globe")
                         .font(.system(size: 40))
                         .foregroundStyle(OTSBPalette.accent)
                     Text(url.absoluteString)
                         .font(OTSBFont.labelSmall)
                         .foregroundStyle(OTSBPalette.onSurfaceVariant)
                         .multilineTextAlignment(.center)
                         .padding(.horizontal, 24)
                 }
                 .frame(maxWidth: .infinity, maxHeight: .infinity)
                 .background(OTSBPalette.background)
             )
         },
         onWebBack: @escaping () -> Void = {}) {
        self.startURL = startURL
        self.onNavigateUp = onNavigateUp
        self.onBackToMain = onBackToMain
        self.accountInfo = accountInfo
        self.webContent = webContent
        self.onWebBack = onWebBack
    }

    private var resolvedURL: URL {
        if let startURL, !startURL.trimmingCharacters(in: .whitespaces).isEmpty,
           let url = URL(string: startURL) {
            return url
        }
        return URL(string: OTSBLogin.defaultURLString)!
    }

    private var callbacks: OTSBLoginCallbacks {
        OTSBLoginCallbacks(
            onRetrieveVisitorData: { newValue in
                if let newValue { UserDefaults.standard.set(newValue, forKey: "visitorData") }
            },
            onRetrieveDataSyncID: { newValue in
                if let newValue {
                    // substringBefore("||")
                    let trimmed = newValue.components(separatedBy: "||").first ?? newValue
                    UserDefaults.standard.set(trimmed, forKey: "dataSyncId")
                }
            },
            onRetrievePoToken: { newValue in
                if let newValue, !newValue.trimmingCharacters(in: .whitespaces).isEmpty {
                    UserDefaults.standard.set(newValue, forKey: "poToken")
                }
            },
            onPageFinished: { _, cookieStrings in
                // The youtube.com JS extraction itself runs inside the injected WKWebView
                // (OTSBLogin.*Script); here only the cookie merge + account fetch remain.
                guard let merged = OTSBLogin.mergeCookies(cookieStrings: cookieStrings),
                      !merged.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                UserDefaults.standard.set(merged, forKey: "innerTubeCookie")
                Task { @MainActor in
                    if let info = await accountInfo() {
                        accountName = info.name
                        accountEmail = info.email ?? ""
                        accountChannelHandle = info.channelHandle ?? ""
                    }
                }
            },
            onCanGoBackChange: { canGoBack = $0 }
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            // AndroidView(Modifier.windowInsetsPadding(playerAware).fillMaxSize())
            webContent(resolvedURL, callbacks)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, 168)

            // TopAppBar(title = R.string.login "Login", back: navigateUp / long-press backToMain)
            // BackHandler(enabled = canGoBack) { webView.goBack() } has no iOS system-back twin;
            // the toolbar back consumes web history first, exactly like the Android back press.
            OTSBTopBar(
                onNavigateUp: {
                    if canGoBack { onWebBack() } else { onNavigateUp() }
                },
                onBackToMain: onBackToMain
            ) {
                Text("Login")
                    .font(OTSBFont.titleLarge)
                    .foregroundStyle(.white)
            }
        }
        .background(OTSBPalette.background.ignoresSafeArea())
    }
}

// MARK: - MoodAndGenresScreen.kt (377 lines)

/// ui/component GridPosition (only the cases this screen produces + MIDDLE for shape parity).
enum OTSBGridPosition {
    case left, right, middle, single
}

/// MoodAndGenresViewModel item: title + stripeColor (packed ARGB Long) + endpoint.
struct OTSBMoodGenreItem: Identifiable, Hashable {
    var title: String
    var stripeColor: UInt64
    var browseID: String
    var params: String?
    /// itemsIndexed key = "${title}:${browseId}:${params}"
    var id: String { "\(title):\(browseID):\(params ?? "null")" }
}

enum OTSBMoodAndGenres {
    static let buttonHeight: CGFloat = 108 // MoodAndGenresButtonHeight = 108.dp

    /// expressiveGridShape(position)
    static func gridShape(_ position: OTSBGridPosition) -> UnevenRoundedRectangle {
        switch position {
        case .left: // topStart/bottomStart 32, topEnd/bottomEnd 10
            return UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
                topLeading: 32, bottomLeading: 32, bottomTrailing: 10, topTrailing: 10))
        case .right: // topStart/bottomStart 10, topEnd/bottomEnd 32
            return UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
                topLeading: 10, bottomLeading: 10, bottomTrailing: 32, topTrailing: 32))
        case .middle:
            return UnevenRoundedRectangle(cornerRadii: .init(topLeading: 10, bottomLeading: 10, bottomTrailing: 10, topTrailing: 10))
        case .single:
            return UnevenRoundedRectangle(cornerRadii: .init(topLeading: 32, bottomLeading: 32, bottomTrailing: 32, topTrailing: 32))
        }
    }

    /// expressiveAccentBadgeShape(): 18 / 6 / 18 / 6.
    static var badgeShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
            topLeading: 18, bottomLeading: 6, bottomTrailing: 18, topTrailing: 6))
    }
}

/// Press scale 0.96, spring(stiffness 550, dampingRatio 0.75) ~= response 0.27 / damping 0.75.
struct OTSBMoodPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.27, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

/// MoodAndGenresButton(title, stripeColor, onClick, gridPosition)
struct OTSBMoodAndGenresButton: View {
    var title: String
    var stripeColor: UInt64
    var gridPosition: OTSBGridPosition = .single
    var onClick: () -> Void = {}

    private var base: (r: Double, g: Double, b: Double) {
        (Double((stripeColor >> 16) & 0xFF) / 255,
         Double((stripeColor >> 8) & 0xFF) / 255,
         Double(stripeColor & 0xFF) / 255)
    }
    private var lightVariant: Color { // +0.28 / +0.22 / +0.18, coerced 0...1
        Color(red: min(base.r + 0.28, 1), green: min(base.g + 0.22, 1), blue: min(base.b + 0.18, 1))
    }
    private var baseColor: Color { Color(red: base.r, green: base.g, blue: base.b) }
    private var darkVariant: Color { // * 0.55
        Color(red: base.r * 0.55, green: base.g * 0.55, blue: base.b * 0.55)
    }

    var body: some View {
        let cardShape = OTSBMoodAndGenres.gridShape(gridPosition)
        Button(action: onClick) {
            ZStack(alignment: .topLeading) {
                // Brush.linearGradient(light, base, dark, (0,0) -> (+inf,+inf)) == topLeading->bottomTrailing.
                // animateColorAsState(spring()) on each stop -> .animation on the gradient below.
                LinearGradient(colors: [lightVariant, baseColor, darkVariant],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                // glossBrush: White 0.22 -> Transparent, (-1,-1) -> (1, 0.3)
                LinearGradient(colors: [Color.white.opacity(0.22), .clear],
                               startPoint: UnitPoint(x: 0, y: 0), endPoint: UnitPoint(x: 1, y: 0.65))

                // Badge: TopStart, padding top/start 12, White 0.18, inner h10/v5,
                // Row(spacing 4): music_note 14dp + R.string.explore.take(3).uppercase() = "EXP",
                // labelSmall Black, letterSpacing 0.6sp, 9sp, White.
                HStack(spacing: 4) {
                    Image(systemName: "music.note")
                        .font(.system(size: 14 * 0.82))
                        .foregroundStyle(.white)
                        .frame(width: 14, height: 14)
                    Text(String("Explore".prefix(3)).uppercased())
                        .font(OTSBFont.poppins(9, .black))
                        .tracking(0.6)
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.18), in: OTSBMoodAndGenres.badgeShape)
                .padding(.top, 12)
                .padding(.leading, 12)

                // Chevron: TopEnd, padding top/end 14, 36dp circle White 0.14,
                // chevron_right 18dp White 0.9.
                ZStack {
                    Circle().fill(Color.white.opacity(0.14))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 18 * 0.82, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.9))
                }
                .frame(width: 36, height: 36)
                .frame(maxWidth: .infinity, alignment: .topTrailing)
                .padding(.top, 14)
                .padding(.trailing, 14)

                // Title: BottomStart, Column(spacing 6), padding h16/v14, titleMedium
                // ExtraBold, letterSpacing 0.1sp, lineHeight 22sp, shadow Black 0.4 (0,2) blur 6,
                // White, maxLines 2, Ellipsis.
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(OTSBFont.titleMedium.weight(.heavy))
                        .tracking(0.1)
                        .lineSpacing(22 - 16)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .shadow(color: Color.black.opacity(0.4), radius: 3, x: 0, y: 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: OTSBMoodAndGenres.buttonHeight)
            .clipShape(cardShape)
            .overlay(cardShape.stroke(OTSBPalette.outlineVariant.opacity(0.35), lineWidth: 1))
            // Card elevation 4dp (pressed 0.5dp has no SwiftUI twin; press scale carries it).
            .shadow(color: Color.black.opacity(0.35), radius: 4, x: 0, y: 2)
            .animation(.spring(), value: stripeColor)
        }
        .buttonStyle(OTSBMoodPressStyle())
    }
}

struct OTSBMoodAndGenresScreen: View {
    /// viewModel.moodAndGenres; nil = loading (12 shimmer placeholders).
    var items: [OTSBMoodGenreItem]? = nil
    /// navController.navigate("youtube_browse/<browseId>?params=<params>")
    var onNavigate: (String) -> Void = { _ in }
    /// savedStateHandle "scrollToTop" flag (reset to false after scrolling).
    @Binding var scrollToTop: Bool
    var topPadding: CGFloat = 0 // windowInsets top
    var bottomPadding: CGFloat = 168 // windowInsets bottom (player-aware)

    init(items: [OTSBMoodGenreItem]? = nil,
         onNavigate: @escaping (String) -> Void = { _ in },
         scrollToTop: Binding<Bool> = .constant(false),
         topPadding: CGFloat = 0,
         bottomPadding: CGFloat = 168) {
        self.items = items
        self.onNavigate = onNavigate
        self._scrollToTop = scrollToTop
        self.topPadding = topPadding
        self.bottomPadding = bottomPadding
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                // LazyVerticalGrid(GridCells.Adaptive(180dp), spacedBy 8/8,
                // contentPadding start/end 8, top = insets top, bottom = insets bottom + 8)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 180), spacing: 8)],
                    spacing: 8
                ) {
                    // item(span = maxLineSpan) NavigationTitle(R.string.mood_and_genres)
                    OTSBNavigationTitle(title: "Mood & Genres")
                        .gridCellColumns(2)
                        .id("otsbMoodTop")

                    if let items {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            let total = items.count
                            let position: OTSBGridPosition =
                                total == 1 ? .single
                                : index % 2 == 0 ? (index == total - 1 ? .single : .left)
                                : .right
                            // AnimatedVisibility scaleIn(tween(380, delay (index%6)*30), 0.88)
                            OTSBMoodEntry(index: index) {
                                OTSBMoodAndGenresButton(
                                    title: item.title,
                                    stripeColor: item.stripeColor,
                                    gridPosition: position,
                                    onClick: {
                                        onNavigate("youtube_browse/\(item.browseID)?params=\(item.params ?? "null")")
                                    }
                                )
                            }
                        }
                    } else {
                        // itemsIndexed(Array(12)) shimmer, LEFT on even / RIGHT on odd.
                        ForEach(0..<12, id: \.self) { idx in
                            OTSBShimmerBlock(height: OTSBMoodAndGenres.buttonHeight, cornerRadius: 32)
                                .clipShape(OTSBMoodAndGenres.gridShape(idx % 2 == 0 ? .left : .right))
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, topPadding)
                .padding(.bottom, bottomPadding + 8)
            }
            .background(OTSBPalette.background.ignoresSafeArea())
            .onChange(of: scrollToTop) { _, newValue in
                // LaunchedEffect(scrollToTop): animateScrollToItem(0), then set false.
                if newValue {
                    withAnimation { proxy.scrollTo("otsbMoodTop", anchor: .top) }
                    scrollToTop = false
                }
            }
        }
    }
}

/// scaleIn(0.88 -> 1, tween 380ms, delay (index % 6) * 30ms); exit scaleOut(160) is
/// unreachable in Android too (visible is hard-coded true).
struct OTSBMoodEntry<Content: View>: View {
    var index: Int
    @ViewBuilder var content: () -> Content
    @State private var appeared = false

    var body: some View {
        content()
            .scaleEffect(appeared ? 1 : 0.88)
            .opacity(appeared ? 1 : 0)
            .onAppear {
                withAnimation(.easeOut(duration: 0.38).delay(Double(index % 6) * 0.03)) {
                    appeared = true
                }
            }
    }
}

// MARK: - MusicVideoScreen.kt (357 lines)

/// const val MusicVideoRoute = "music_video"
enum OTSBMusicVideo {
    static let route = "music_video"
    static func embedURL(videoID: String) -> URL {
        // youtube-nocookie embed, autoplay/rel/modestbranding/playsinline/fs/enablejsapi,
        // Referer: https://www.youtube.com/ header (parent WKWebView must set it).
        URL(string: "https://www.youtube-nocookie.com/embed/\(videoID)?autoplay=1&rel=0&modestbranding=1&playsinline=1&fs=1&enablejsapi=1")!
    }
    static func watchURL(videoID: String) -> URL {
        URL(string: "https://www.youtube.com/watch?v=\(videoID)")!
    }
}

/// innertube SongItem fields this screen reads.
struct OTSBMusicVideoItem: Identifiable, Hashable {
    var id: String
    var title: String
    var artistNames: [String] = []
    var thumbnailURL: URL? = nil
}

struct OTSBMusicVideoScreen: View {
    /// LocalPlayerConnection current media metadata (title/artist, "" when none).
    var currentTitle: String = ""
    var currentArtist: String = ""
    var onBack: () -> Void = {} // navController.popBackStack()
    /// YouTube.search(query, FILTER_VIDEO).items.filterIsInstance<SongItem>() (IO dispatcher).
    var searchVideos: @MainActor (String) async -> [OTSBMusicVideoItem] = { _ in [] }
    var pausePlayer: () -> Void = {} // playerConnection?.player?.pause()
    /// Intent(ACTION_VIEW, youtube watch URL); default opens externally.
    var openExternal: (URL) -> Void = { _ in }
    /// AndroidView WebView embed (JS/DOM storage on, mediaPlaybackRequiresUserGesture=false,
    /// hardware layer, WebChromeClient custom-view fullscreen).
    /// iOS-impossible/limited: needs WKWebView (WebKit not imported here) injected by parent;
    /// WKWebView owns its own fullscreen (no onShowCustomView/FrameLayout twin), autoplay with
    /// sound may still require a user gesture, and background/PiP playback of the embed is not
    /// guaranteed. DisposableEffect teardown (stopLoading/about:blank/onPause/destroy) is the
    /// parent's job in its representable dismantle; onDisappear below signals it.
    var videoContent: (URL, String) -> AnyView = { _, _ in
        AnyView(
            ZStack {
                Color.black
                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(OTSBPalette.accent)
            }
        )
    }
    var onTeardownWebView: () -> Void = {}

    @State private var searchQuery: String
    @State private var videoMatches: [OTSBMusicVideoItem] = []
    @State private var activeVideo: OTSBMusicVideoItem? = nil
    @State private var isLoading = false

    init(currentTitle: String = "", currentArtist: String = "",
         onBack: @escaping () -> Void = {},
         searchVideos: @escaping @MainActor (String) async -> [OTSBMusicVideoItem] = { _ in [] },
         pausePlayer: @escaping () -> Void = {},
         openExternal: @escaping (URL) -> Void = { _ in },
         videoContent: @escaping (URL, String) -> AnyView = { _, _ in
             AnyView(ZStack {
                 Color.black
                 Image(systemName: "play.rectangle.fill")
                     .font(.system(size: 44))
                     .foregroundStyle(OTSBPalette.accent)
             })
         },
         onTeardownWebView: @escaping () -> Void = {}) {
        self.currentTitle = currentTitle
        self.currentArtist = currentArtist
        self.onBack = onBack
        self.searchVideos = searchVideos
        self.pausePlayer = pausePlayer
        self.openExternal = openExternal
        self.videoContent = videoContent
        self.onTeardownWebView = onTeardownWebView
        // initialQuery: "<title> <artist> official music video" or the trending fallback.
        let initial = !currentTitle.trimmingCharacters(in: .whitespaces).isEmpty
            ? "\(currentTitle) \(currentArtist) official music video"
                .trimmingCharacters(in: .whitespaces)
            : "trending official music videos"
        self._searchQuery = State(initialValue: initial)
    }

    private var initialQuery: String {
        !currentTitle.trimmingCharacters(in: .whitespaces).isEmpty
            ? "\(currentTitle) \(currentArtist) official music video"
                .trimmingCharacters(in: .whitespaces)
            : "trending official music videos"
    }

    @MainActor
    private func loadVideoMatches(_ query: String) async {
        let clean = query.trimmingCharacters(in: .whitespaces).isEmpty
            ? "official music video"
            : query.trimmingCharacters(in: .whitespaces)
        isLoading = true
        let hits = await searchVideos(clean)
        videoMatches = hits
        if let first = hits.first {
            pausePlayer()
            activeVideo = first
        }
        isLoading = false
    }

    var body: some View {
        VStack(spacing: 0) {
            // Scaffold topBar: back ("Back"), Column(title Bold + active title labelSmall
            // primary 1-line ellipsis), actions: TextButton "YouTube" when a video is active.
            OTSBTopBar(onNavigateUp: onBack) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Official Music Video")
                        .font(OTSBFont.titleLarge.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if let activeVideo {
                        Text(activeVideo.title)
                            .font(OTSBFont.labelSmall)
                            .foregroundStyle(OTSBPalette.accent)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            } actions: {
                if let activeVideo {
                    Button("YouTube") {
                        openExternal(OTSBMusicVideoWatchURL(activeVideo.id))
                    }
                    .font(OTSBFont.labelLarge)
                    .foregroundStyle(OTSBPalette.accent)
                    .padding(.horizontal, 12)
                    .frame(height: 48)
                }
            }

            // 16:9 black player box.
            ZStack {
                Color.black
                if let vidID = activeVideo?.id, !vidID.isEmpty {
                    videoContent(OTSBMusicVideoEmbedURL(vidID), vidID)
                } else if isLoading {
                    ProgressView()
                        .tint(OTSBPalette.accent)
                } else {
                    Text("No matching video found")
                        .font(OTSBFont.bodyMedium)
                        .foregroundStyle(Color.white.opacity(0.7))
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(16 / 9, contentMode: .fit)
            .background(Color.black)
            .clipped()

            // customFullscreenView overlay: no iOS twin (WKWebView fullscreen is system-owned).

            // Search row: padding h12/v10, spacing 8, OutlinedTextField weight 1 + Button "Play".
            HStack(spacing: 8) {
                TextField("Search another music video...", text: $searchQuery)
                    .font(OTSBFont.bodyMedium)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 56)
                    .background(OTSBPalette.containerLow,
                                in: RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4)
                        .stroke(OTSBPalette.outlineVariant, lineWidth: 1))
                    .submitLabel(.search)
                    .onSubmit { Task { await loadVideoMatches(searchQuery) } }
                Button("Play") {
                    Task { await loadVideoMatches(searchQuery) }
                }
                .font(OTSBFont.labelLarge)
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .frame(height: 40)
                .background(OTSBPalette.accent, in: Capsule())
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            // Alternate matches: LazyColumn weight 1, padding h12, spacedBy 8.
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(videoMatches) { item in
                        let isSelected = item.id == activeVideo?.id
                        Button {
                            pausePlayer()
                            activeVideo = item
                        } label: {
                            HStack(spacing: 10) {
                                OTSBThumbnail(url: item.thumbnailURL, cornerRadius: 8)
                                    .frame(width: 96, height: 54)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(OTSBFont.bodyMedium
                                            .weight(isSelected ? .bold : .medium))
                                        .foregroundStyle(.white)
                                        .lineLimit(2)
                                        .truncationMode(.tail)
                                        .multilineTextAlignment(.leading)
                                    Text(item.artistNames.joined(separator: ", "))
                                        .font(OTSBFont.labelSmall)
                                        .foregroundStyle(OTSBPalette.onSurfaceVariant)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(8)
                            .background(
                                isSelected ? OTSBPalette.primaryContainer
                                           : OTSBPalette.containerHigh,
                                in: RoundedRectangle(cornerRadius: 14)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 168)
            }
        }
        .background(OTSBPalette.background.ignoresSafeArea())
        // LaunchedEffect(initialQuery): auto-resolve & play current song's official video.
        .task(id: initialQuery) {
            await loadVideoMatches(initialQuery)
        }
        .onDisappear { onTeardownWebView() }
    }
}

// File-scope helpers kept OTSB-prefixed (enum statics above are the canonical API;
// these exist so the view body stays readable without qualifying every call).
func OTSBMusicVideoEmbedURL(_ videoID: String) -> URL { OTSBMusicVideo.embedURL(videoID: videoID) }
func OTSBMusicVideoWatchURL(_ videoID: String) -> URL { OTSBMusicVideo.watchURL(videoID: videoID) }

// MARK: - NavigationBuilder.kt (473 lines)
//
// NavGraphBuilder.navigationBuilder(navController, scrollBehavior, latestVersionName).
// iOS mapping: NavigationStack path of Android route strings; each composable() below is one
// OTSBRouteDescriptor in the exact registration order, destination = the Android screen name
// for the parent to resolve to its SwiftUI screen. TopAppBarScrollBehavior has no iOS twin
// (navigation-bar collapse is system-owned) and is therefore not carried. Unused Kotlin
// imports (BottomSheet/BottomSheetMenu/LocalMenuState/WidgetSettings state, AlertDialog,
// DarkModeKey/PureBlackKey/remember*Preference, Brush/Color/dp, Lifecycle, Alignment,
// padding, Icon/Text/TextButton/Surface, rememberSaveable/mutableStateOf) register no routes
// and are skipped as dead imports, exactly as on Android.

struct OTSBRouteArgument: Hashable {
    var name: String
    var nullable: Bool = false
    var defaultValue: String? = nil
}

enum OTSBRoutePresentation {
    case push
    case dialog // Dialog(usePlatformDefaultWidth=false, decorFitsSystemWindows=false)
}

struct OTSBRouteDescriptor: Identifiable, Hashable {
    var pattern: String
    var destination: String
    var arguments: [OTSBRouteArgument] = []
    var presentation: OTSBRoutePresentation = .push
    /// Enter/exit/pop transition spec, verbatim where Android overrides the defaults.
    var transition: String? = nil
    var id: String { pattern }
}

/// A concrete route string resolved against a descriptor (path + query arguments, Uri-decoded).
struct OTSBRouteMatch: Hashable {
    var descriptor: OTSBRouteDescriptor
    var arguments: [String: String]
    var route: String
}

enum OTSBNavigationBuilder {
    private static func arg(_ name: String, nullable: Bool = false) -> OTSBRouteArgument {
        OTSBRouteArgument(name: name, nullable: nullable)
    }

    /// Every composable() in NavigationBuilder.kt, in order. Route constants resolved:
    /// MusicRecognitionRoute="music_recognition", AiAssistantRoute="ai_assistant",
    /// MusicVideoRoute="music_video", CarModeRoute="car_mode", LOGIN_ROUTE="login",
    /// Screens.* routes from Screens.kt below.
    static let allRoutes: [OTSBRouteDescriptor] = [
        .init(pattern: "home", destination: "HomeScreen"),
        .init(pattern: "library", destination: "LibraryScreen"),
        .init(pattern: "history", destination: "HistoryScreen"),
        .init(pattern: "stats", destination: "StatsScreen"),
        .init(pattern: "year_in_music", destination: "YearInMusicScreen"),
        .init(pattern: "music_recognition", destination: "MusicRecognitionScreen"),
        .init(pattern: "ai_assistant", destination: "AiAssistantScreen"),
        .init(pattern: "music_video", destination: "MusicVideoScreen"),
        .init(pattern: "car_mode", destination: "CarModeScreen"),
        .init(pattern: "mood_and_genres", destination: "MoodAndGenresScreen"),
        .init(pattern: "account", destination: "AccountScreen"), // + scrollBehavior
        .init(pattern: "new_release", destination: "NewReleaseScreen"), // + scrollBehavior
        .init(pattern: "charts_screen", destination: "ChartsScreen"),
        .init(pattern: "browse/{browseId}", destination: "BrowseScreen",
              arguments: [arg("browseId")]), // + scrollBehavior, browseId arg
        .init(pattern: "search/{query}", destination: "OnlineSearchResult",
              arguments: [arg("query")],
              transition: "enter fadeIn(250); exit fadeOut(200) (+ slideOutHorizontally{-it/2} "
                  + "unless target starts with search/); popEnter fadeIn(250) "
                  + "(+ slideInHorizontally{-it/2} unless initial starts with search/); "
                  + "popExit fadeOut(200)"),
        .init(pattern: "album/{albumId}", destination: "AlbumScreen",
              arguments: [arg("albumId")]), // + scrollBehavior
        .init(pattern: "artist/{artistId}", destination: "ArtistScreen",
              arguments: [arg("artistId")]),
        .init(pattern: "artist/{artistId}/songs", destination: "ArtistSongsScreen",
              arguments: [arg("artistId")]),
        .init(pattern: "artist/{artistId}/albums", destination: "ArtistAlbumsScreen",
              arguments: [arg("artistId")]),
        .init(pattern: "artist/{artistId}/items?browseId={browseId}&params={params}",
              destination: "ArtistItemsScreen",
              arguments: [arg("artistId"), arg("browseId", nullable: true),
                          arg("params", nullable: true)]),
        .init(pattern: "online_playlist/{playlistId}", destination: "OnlinePlaylistScreen",
              arguments: [arg("playlistId")]),
        .init(pattern: "local_playlist/{playlistId}", destination: "LocalPlaylistScreen",
              arguments: [arg("playlistId")]),
        .init(pattern: "auto_playlist/{playlist}", destination: "AutoPlaylistScreen",
              arguments: [arg("playlist")]),
        .init(pattern: "cache_playlist/{playlist}", destination: "CachePlaylistScreen",
              arguments: [arg("playlist")]),
        .init(pattern: "top_playlist/{top}", destination: "TopPlaylistScreen",
              arguments: [arg("top")]),
        .init(pattern: "youtube_browse/{browseId}?params={params}",
              destination: "YouTubeBrowseScreen",
              arguments: [arg("browseId", nullable: true), arg("params", nullable: true)]),
        .init(pattern: "settings", destination: "SettingsScreen"), // + scrollBehavior, latestVersionName
        .init(pattern: "settings/appearance", destination: "AppearanceSettings"),
        .init(pattern: "settings/appearance/palette_picker", destination: "PalettePickerScreen"),
        .init(pattern: "settings/appearance/theme_creator", destination: "ThemeCreatorScreen"),
        .init(pattern: "settings/appearance/always_on_display", destination: "AODSettings",
              transition: "enter fadeIn(300)+slideInHorizontally{it/3}; "
                  + "exit fadeOut(200)+slideOutHorizontally{-it/3}; "
                  + "popEnter fadeIn(300)+slideInHorizontally{-it/3}; "
                  + "popExit fadeOut(200)+slideOutHorizontally{it/3}"),
        .init(pattern: "spotify_playlist/{playlistId}", destination: "SpotifyPlaylistScreen",
              arguments: [arg("playlistId")]),
        .init(pattern: "settings/widget", destination: "WidgetSettings"),
        .init(pattern: "settings/content", destination: "ContentSettings"),
        .init(pattern: "settings/player", destination: "PlayerSettings"),
        .init(pattern: "settings/storage", destination: "StorageSettings"),
        .init(pattern: "settings/privacy", destination: "PrivacySettings"),
        .init(pattern: "settings/backup_restore", destination: "BackupAndRestore"),
        .init(pattern: "settings/discord", destination: "DiscordSettings"),
        .init(pattern: "settings/integration", destination: "IntegrationScreen"),
        .init(pattern: "settings/music_together", destination: "MusicTogetherScreen"),
        .init(pattern: "settings/lastfm", destination: "LastFMSettings"),
        .init(pattern: "settings/discord/experimental", destination: "DiscordExperimental"),
        .init(pattern: "settings/misc", destination: "DebugSettings"),
        .init(pattern: "settings/update", destination: "UpdateScreen"),
        .init(pattern: "settings/changelog", destination: "ChangelogScreen"),
        .init(pattern: "settings/discord/login", destination: "DiscordLoginScreen"),
        .init(pattern: "settings/discord/social_login", destination: "DiscordSocialLoginScreen"),
        .init(pattern: "settings/android_auto", destination: "AndroidAutoSettings"),
        // iOS-impossible: Android Auto settings have no CarPlay-settings twin (entitlement-gated);
        // the route is kept so deep links resolve, parent shows its captioned placeholder.
        .init(pattern: "settings/about", destination: "AboutScreen"),
        .init(pattern: "download_queue", destination: "DownloadQueueScreen"),
        .init(pattern: "settings/po_token", destination: "PoTokenScreen"),
        .init(pattern: "customize_background", destination: "CustomizeBackground"),
        .init(pattern: "login?url={url}", destination: "LoginScreen",
              arguments: [OTSBRouteArgument(name: "url", nullable: true, defaultValue: nil)]),
        // startUrl = arguments.getString("url")?.let(Uri::decode)
        .init(pattern: "always_on_display", destination: "AlwaysOnDisplayScreen",
              presentation: .dialog),
        // Full-cover Dialog; onDismissRequest = navigateUp. iOS: fullScreenCover.
        // True always-on display is iOS-impossible (no AOD API); screen itself is captioned
        // in its own batch.
    ]

    /// Resolve a concrete Android route string ("album/<id>", "login?url=<encoded>", ...)
    /// against allRoutes. Path segments match literally or as {argument}; query values are
    /// percent-decoded (Uri.decode). Returns nil for unknown routes.
    static func match(_ route: String) -> OTSBRouteMatch? {
        let querySplit = route.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let path = String(querySplit.first ?? "")
        var query: [String: String] = [:]
        if querySplit.count == 2 {
            for pair in querySplit[1].split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                if kv.count == 2 {
                    query[String(kv[0])] = String(kv[1]).removingPercentEncoding ?? String(kv[1])
                }
            }
        }
        let pathSegments = path.split(separator: "/").map(String.init)

        for descriptor in allRoutes {
            let patternPath = descriptor.pattern.split(separator: "?").first.map(String.init) ?? ""
            let patternSegments = patternPath.split(separator: "/").map(String.init)
            guard patternSegments.count == pathSegments.count else { continue }
            var arguments: [String: String] = [:]
            var matched = true
            for (patternSegment, segment) in zip(patternSegments, pathSegments) {
                if patternSegment.hasPrefix("{"), patternSegment.hasSuffix("}") {
                    let name = String(patternSegment.dropFirst().dropLast())
                    arguments[name] = segment.removingPercentEncoding ?? segment
                } else if patternSegment != segment {
                    matched = false
                    break
                }
            }
            guard matched else { continue }
            // Query arguments declared by the pattern (nullable ones may be absent).
            for argument in descriptor.arguments where arguments[argument.name] == nil {
                if let value = query[argument.name] {
                    arguments[argument.name] = value
                } else if !argument.nullable {
                    matched = false
                }
            }
            if matched {
                return OTSBRouteMatch(descriptor: descriptor, arguments: arguments, route: route)
            }
        }
        return nil
    }
}

/// Identifiable wrapper so the dialog route can drive .fullScreenCover(item:).
struct OTSBPresentedRoute: Identifiable, Hashable {
    var route: String
    var id: String { route }
}

/// NavHost equivalent: NavigationStack over Android route strings.
/// `destination` receives the resolved match (or nil + raw route) and returns the screen;
/// `latestVersionName` is forwarded for the "settings" destination exactly as Android does.
struct OTSBNavigationHost<Root: View>: View {
    @Binding var path: [String]
    var latestVersionName: String = ""
    @ViewBuilder var root: () -> Root
    var destination: (OTSBRouteMatch?, String) -> AnyView = { match, route in
        AnyView(
            VStack(spacing: 8) {
                Text(match?.descriptor.destination ?? "Unknown route")
                    .font(OTSBFont.titleMedium.weight(.bold))
                    .foregroundStyle(.white)
                Text(route)
                    .font(OTSBFont.labelSmall)
                    .foregroundStyle(OTSBPalette.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OTSBPalette.background)
        )
    }
    @State private var presentedDialog: OTSBPresentedRoute? = nil

    init(path: Binding<[String]>,
         latestVersionName: String = "",
         @ViewBuilder root: @escaping () -> Root,
         destination: @escaping (OTSBRouteMatch?, String) -> AnyView = { match, route in
             AnyView(
                 VStack(spacing: 8) {
                     Text(match?.descriptor.destination ?? "Unknown route")
                         .font(OTSBFont.titleMedium.weight(.bold))
                         .foregroundStyle(.white)
                     Text(route)
                         .font(OTSBFont.labelSmall)
                         .foregroundStyle(OTSBPalette.onSurfaceVariant)
                 }
                 .frame(maxWidth: .infinity, maxHeight: .infinity)
                 .background(OTSBPalette.background)
             )
         }) {
        self._path = path
        self.latestVersionName = latestVersionName
        self.root = root
        self.destination = destination
    }

    var body: some View {
        NavigationStack(path: $path) {
            root()
                .navigationDestination(for: String.self) { route in
                    // Dialog-presentation routes never push; they are intercepted below.
                    destination(OTSBNavigationMatch(route), route)
                }
        }
        .onChange(of: path) { _, newPath in
            if let last = newPath.last,
               OTSBNavigationBuilder.match(last)?.descriptor.presentation == .dialog {
                presentedDialog = OTSBPresentedRoute(route: last)
                path.removeLast()
            }
        }
        .fullScreenCover(item: $presentedDialog) { presented in
            // Dialog(onDismissRequest = navigateUp, usePlatformDefaultWidth = false,
            // decorFitsSystemWindows = false): full-cover, swipe-dismiss disabled by cover.
            destination(OTSBNavigationMatch(presented.route), presented.route)
                .background(OTSBPalette.background.ignoresSafeArea())
        }
    }
}

func OTSBNavigationMatch(_ route: String) -> OTSBRouteMatch? {
    OTSBNavigationBuilder.match(route)
}

// MARK: - Screens.kt (61 lines)

/// @Immutable sealed class Screens(titleId, iconIdInactive, iconIdActive, route).
/// Drawable resource names kept verbatim; SF Symbols are the iOS rendering of the same icons.
enum OTSBScreen: String, CaseIterable, Hashable {
    case home
    case search
    case library
    case downloadQueue
    case moodAndGenres

    var title: String { // R.string.*
        switch self {
        case .home: return "Home" // R.string.home
        case .search: return "Search" // R.string.search
        case .library: return "Library" // R.string.filter_library
        case .downloadQueue: return "Download Queue" // R.string.download_queue
        case .moodAndGenres: return "Mood & Genres" // R.string.mood_and_genres
        }
    }

    var iconInactiveDrawable: String {
        switch self {
        case .home: return "home_outlined"
        case .search: return "search"
        case .library: return "library_outlined"
        case .downloadQueue: return "downloading"
        case .moodAndGenres: return "style"
        }
    }

    var iconActiveDrawable: String {
        switch self {
        case .home: return "home_filled"
        case .search: return "search"
        case .library: return "library_filled"
        case .downloadQueue: return "downloading"
        case .moodAndGenres: return "style"
        }
    }

    var iconInactiveSystemName: String {
        switch self {
        case .home: return "house"
        case .search: return "magnifyingglass"
        case .library: return "music.note.list"
        case .downloadQueue: return "arrow.down.circle"
        case .moodAndGenres: return "tag"
        }
    }

    var iconActiveSystemName: String {
        switch self {
        case .home: return "house.fill"
        case .search: return "magnifyingglass"
        case .library: return "music.note.list"
        case .downloadQueue: return "arrow.down.circle.fill"
        case .moodAndGenres: return "tag.fill"
        }
    }

    var route: String {
        switch self {
        case .home: return "home"
        case .search: return "search"
        case .library: return "library"
        case .downloadQueue: return "download_queue"
        case .moodAndGenres: return "mood_and_genres"
        }
    }

    /// companion object MainScreens = listOf(Home, Search, MoodAndGenres, Library)
    static let mainScreens: [OTSBScreen] = [.home, .search, .moodAndGenres, .library]
}

// MARK: - YouTubeBrowseScreen.kt (289 lines)

/// innertube YTItem flattened: SongItem / AlbumItem / ArtistItem / PlaylistItem.
struct OTSBBrowseItem: Identifiable, Hashable {
    enum Kind: String, Hashable { case song, album, artist, playlist }
    var id: String
    var title: String
    var subtitle: String = "" // artists / year / counts line from YouTubeList/GridItem
    var thumbnailURL: URL? = nil
    var kind: Kind = .song
    var albumID: String? = nil // SongItem.album?.id, for the AlbumItem active check path
}

/// BrowseResult section: title? + items (empty sections are skipped, as in Kotlin).
struct OTSBBrowseSection: Identifiable {
    var title: String?
    var items: [OTSBBrowseItem]
    var id: String { (title ?? "") + "|" + (items.first?.id ?? "") }
}

struct OTSBBrowseResult {
    var title: String?
    var sections: [OTSBBrowseSection]
}

struct OTSBYouTubeBrowseScreen: View {
    /// viewModel.result; nil = shimmer loading state.
    var result: OTSBBrowseResult? = nil
    var isPlaying: Bool = false // playerConnection.isPlaying
    var activeSongID: String? = nil // mediaMetadata?.id
    var activeAlbumID: String? = nil // mediaMetadata?.album?.id
    /// ResponsiveLayoutUtils.calculateScaledItemHeight(ListItemHeight=64dp, fontScale):
    /// parent passes the Dynamic-Type-scaled height; 64 at fontScale 1.
    var scaledItemHeight: CGFloat = 64
    var bottomPadding: CGFloat = 168 // LocalPlayerAwareWindowInsets
    var onNavigate: (String) -> Void = { _ in }
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var onTogglePlayPause: () -> Void = {} // player.togglePlayPause() on the active song
    /// playerConnection.playQueue(YouTubeQueue.radio(song.toMediaMetadata()))
    var onPlayRadio: (OTSBBrowseItem) -> Void = { _ in }
    /// menuState.show { YouTubeSong/Album/Artist/PlaylistMenu(...) } by item.kind.
    var onShowMenu: (OTSBBrowseItem) -> Void = { _ in }

    @State private var hapticTrigger = 0

    init(result: OTSBBrowseResult? = nil,
         isPlaying: Bool = false,
         activeSongID: String? = nil,
         activeAlbumID: String? = nil,
         scaledItemHeight: CGFloat = 64,
         bottomPadding: CGFloat = 168,
         onNavigate: @escaping (String) -> Void = { _ in },
         onNavigateUp: @escaping () -> Void = {},
         onBackToMain: @escaping () -> Void = {},
         onTogglePlayPause: @escaping () -> Void = {},
         onPlayRadio: @escaping (OTSBBrowseItem) -> Void = { _ in },
         onShowMenu: @escaping (OTSBBrowseItem) -> Void = { _ in }) {
        self.result = result
        self.isPlaying = isPlaying
        self.activeSongID = activeSongID
        self.activeAlbumID = activeAlbumID
        self.scaledItemHeight = scaledItemHeight
        self.bottomPadding = bottomPadding
        self.onNavigate = onNavigate
        self.onNavigateUp = onNavigateUp
        self.onBackToMain = onBackToMain
        self.onTogglePlayPause = onTogglePlayPause
        self.onPlayRadio = onPlayRadio
        self.onShowMenu = onShowMenu
    }

    var body: some View {
        GeometryReader { geometry in
            // horizontalLazyGridItemWidthFactor = if (maxWidth * 0.475 >= 320dp) 0.475 else 0.9.
            // It only feeds SnapLayoutInfoProvider centering on Android; iOS approximates the
            // snap with scrollTargetBehavior(.viewAligned) + content margins below.
            let widthFactor: CGFloat = geometry.size.width * 0.475 >= 320 ? 0.475 : 0.9
            let _ = widthFactor

            ZStack(alignment: .top) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if result == nil {
                            // ShimmerHost: TextPlaceholder(36dp, padding 12, width 250)
                            // + LazyRow of 4 GridItemPlaceHolder.
                            VStack(alignment: .leading, spacing: 0) {
                                OTSBShimmerBlock(height: 36)
                                    .frame(width: 250)
                                    .padding(12)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 12) {
                                        ForEach(0..<4, id: \.self) { _ in
                                            VStack(alignment: .leading, spacing: 8) {
                                                OTSBShimmerBlock(height: 160, cornerRadius: 12)
                                                OTSBShimmerBlock(height: 14)
                                                OTSBShimmerBlock(height: 14)
                                                    .frame(width: 100)
                                            }
                                            .frame(width: 160)
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                }
                            }
                        }

                        if let result {
                            ForEach(result.sections.filter { !$0.items.isEmpty }) { section in
                                if let title = section.title {
                                    OTSBNavigationTitle(title: title)
                                }
                                if section.items.allSatisfy({ $0.kind == .song }) {
                                    songGrid(section.items)
                                } else {
                                    itemRow(section.items)
                                }
                            }
                        }
                    }
                    .padding(.top, 64) // TopAppBar overlay height
                    .padding(.bottom, bottomPadding)
                }

                // TopAppBar(title = browseResult?.title.orEmpty(), back navigateUp/backToMain)
                OTSBTopBar(onNavigateUp: onNavigateUp, onBackToMain: onBackToMain,
                           containerColor: OTSBPalette.background.opacity(0.92)) {
                    Text(result?.title ?? "")
                        .font(OTSBFont.titleLarge)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .background(OTSBPalette.background.ignoresSafeArea())
            .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTrigger)
        }
    }

    /// All-song section: LazyHorizontalGrid(rows = Fixed(4), height scaledItemHeight * 4,
    /// snap fling, horizontal system-bar padding), each cell Box(width 350dp) + YouTubeListItem.
    @ViewBuilder
    private func songGrid(_ items: [OTSBBrowseItem]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(
                rows: Array(repeating: GridItem(.fixed(scaledItemHeight), spacing: 0), count: 4),
                spacing: 0
            ) {
                ForEach(items) { song in
                    HStack(spacing: 12) {
                        OTSBThumbnail(url: song.thumbnailURL, cornerRadius: 8,
                                      isActive: activeSongID == song.id, isPlaying: isPlaying)
                            .frame(width: 56, height: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title)
                                .font(OTSBFont.bodyMedium
                                    .weight(activeSongID == song.id ? .bold : .regular))
                                .foregroundStyle(activeSongID == song.id
                                                 ? OTSBPalette.accent : .white)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            if !song.subtitle.isEmpty {
                                Text(song.subtitle)
                                    .font(OTSBFont.labelSmall)
                                    .foregroundStyle(OTSBPalette.onSurfaceVariant)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                        }
                        Spacer(minLength: 0)
                        // trailingContent: more_vert IconButton -> YouTubeSongMenu
                        OTSBIconButton(systemName: "ellipsis") { onShowMenu(song) }
                    }
                    .padding(.horizontal, 12)
                    .frame(width: 350, height: scaledItemHeight)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if song.id == activeSongID {
                            onTogglePlayPause()
                        } else {
                            onPlayRadio(song)
                        }
                    }
                }
            }
            .scrollTargetLayout()
        }
        .frame(height: scaledItemHeight * 4)
        .scrollTargetBehavior(.viewAligned)
    }

    /// Mixed section: LazyRow of YouTubeGridItem, combinedClickable:
    /// Album -> album/<id>, Artist -> artist/<id>, Playlist -> online_playlist/<id>,
    /// long-press -> haptic + the kind's menu. isActive only for AlbumItem vs album id.
    @ViewBuilder
    private func itemRow(_ items: [OTSBBrowseItem]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(items) { item in
                    let isActive = item.kind == .album && activeAlbumID == item.id
                    VStack(alignment: .leading, spacing: 8) {
                        OTSBThumbnail(url: item.thumbnailURL,
                                      cornerRadius: item.kind == .artist ? 80 : 12,
                                      isActive: isActive, isPlaying: isPlaying)
                            .frame(width: 160, height: 160)
                        Text(item.title)
                            .font(OTSBFont.bodyMedium.weight(.medium))
                            .foregroundStyle(isActive ? OTSBPalette.accent : .white)
                            .lineLimit(2)
                            .truncationMode(.tail)
                        if !item.subtitle.isEmpty {
                            Text(item.subtitle)
                                .font(OTSBFont.labelSmall)
                                .foregroundStyle(OTSBPalette.onSurfaceVariant)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    .frame(width: 160, alignment: .leading)
                    .contentShape(Rectangle())
                    .gesture(
                        LongPressGesture(minimumDuration: 0.45)
                            .exclusively(before: TapGesture())
                            .onEnded { value in
                                switch value {
                                case .first:
                                    hapticTrigger += 1
                                    onShowMenu(item)
                                case .second:
                                    switch item.kind {
                                    case .album: onNavigate("album/\(item.id)")
                                    case .artist: onNavigate("artist/\(item.id)")
                                    case .playlist: onNavigate("online_playlist/\(item.id)")
                                    case .song: break // else -> item (no-op in Kotlin)
                                    }
                                }
                            }
                    )
                }
            }
            .padding(.horizontal, 12)
        }
    }
}

// MARK: - StatsScreen.kt (798 lines)

/// enum class OptionStats { WEEKS, MONTHS, YEARS, CONTINUOUS } (declaration order preserved).
enum OTSBOptionStats: String, CaseIterable, Hashable {
    case weeks, months, years, continuous

    var title: String { // ChoiceChipsRow option labels
        switch self {
        case .continuous: return "Continuous" // R.string.continuous
        case .weeks: return "Weeks" // R.string.weeks
        case .months: return "Months" // R.string.months
        case .years: return "Years" // R.string.years
        }
    }
}

/// constants/StatPeriod.kt ordinals used as CONTINUOUS chip values.
enum OTSBStatPeriod: Int, CaseIterable {
    case week1 = 0, month1, month3, month6, year1, all
}

/// db SongWithStats fields read here.
struct OTSBStatsSong: Identifiable, Hashable {
    var id: String
    var title: String
    var thumbnailURL: URL? = nil
    var songCountListened: Int = 0
    var timeListened: Int64 = 0 // ms
}

/// db Artist (artist entity + songCount + timeListened) fields read here.
struct OTSBStatsArtist: Identifiable, Hashable {
    var id: String
    var name: String
    var thumbnailURL: URL? = nil
    var songCount: Int = 0
    var timeListened: Int64? = nil // ms
}

/// db Album (album entity + counts) fields read here.
struct OTSBStatsAlbum: Identifiable, Hashable {
    var id: String
    var title: String
    var thumbnailURL: URL? = nil
    var songCountListened: Int? = nil
    var timeListened: Int64? = nil // ms
}

enum OTSBStatsFormat {
    /// utils/StringUtils.makeTimeString(durationMs), literal incl. epoch-millis heuristic.
    static func makeTimeString(_ duration: Int64?) -> String {
        guard let duration, duration >= 0 else { return "" }
        if duration > 1_000_000_000_000 {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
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
        if minute > 0 { return String(format: "%d:%02d", minute, sec) }
        return String(format: "%d:%02d", 0, sec)
    }

    /// utils/StringUtils.joinByBullet: drop null/empty, join " • ".
    static func joinByBullet(_ parts: String?...) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " • ")
    }

    /// R.plurals.n_time: "%d time" / "%d times".
    static func nTimes(_ count: Int) -> String {
        count == 1 ? "\(count) time" : "\(count) times"
    }

    static func chunked<T>(_ array: [T], size: Int) -> [[T]] {
        stride(from: 0, to: array.count, by: size).map {
            Array(array[$0..<min($0 + size, array.count)])
        }
    }
}

/// PieSliceShape(startAngle, sweepAngle): GenericShape moveTo(center), lineTo arc start,
/// arcTo(center, radius), lineTo(center), close. Angles in degrees, -90 = top.
struct OTSBPieSliceShape: Shape {
    var startAngle: Double
    var sweepAngle: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = rect.width / 2
        path.move(to: center)
        let startRad = startAngle * .pi / 180
        path.addLine(to: CGPoint(x: center.x + radius * cos(startRad),
                                 y: center.y + radius * sin(startRad)))
        path.addArc(center: center, radius: radius,
                    startAngle: .degrees(startAngle),
                    endAngle: .degrees(startAngle + sweepAngle),
                    clockwise: false)
        path.addLine(to: center)
        path.closeSubpath()
        return path
    }
}

/// ArtistPieChart(artists, modifier): Row(spacing 24, CenterVertically),
/// 160dp image pie + "Total Time Listened" / makeTimeString(total).
struct OTSBArtistPieChart: View {
    var artists: [OTSBStatsArtist]

    private var totalTime: Int64 {
        artists.reduce(Int64(0)) { $0 + ($1.timeListened ?? 0) }
    }

    /// Slices exactly as Kotlin computes them: startAngle starts -90 and only advances
    /// for slices with sweepAngle > 1 (smaller slices neither draw nor advance).
    private var slices: [(artist: OTSBStatsArtist, start: Double, sweep: Double)] {
        guard totalTime != 0 else { return [] }
        var startAngle = -90.0
        var result: [(OTSBStatsArtist, Double, Double)] = []
        for artist in artists {
            let time = artist.timeListened ?? 0
            let sweep = Double(time) / Double(totalTime) * 360
            if sweep > 1 {
                result.append((artist, startAngle, sweep))
                startAngle += sweep
            }
        }
        return result
    }

    var body: some View {
        if totalTime != 0 {
            HStack(alignment: .center, spacing: 24) {
                ZStack {
                    ForEach(slices, id: \.artist.id) { slice in
                        // AsyncImage Crop fillMaxSize clipped to the pie slice.
                        OTSBThumbnail(url: slice.artist.thumbnailURL, cornerRadius: 0)
                            .clipShape(OTSBPieSliceShape(startAngle: slice.start,
                                                         sweepAngle: slice.sweep))
                    }
                }
                .frame(width: 160, height: 160)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Total Time Listened")
                        .font(OTSBFont.labelLarge)
                        .foregroundStyle(OTSBPalette.secondary)
                    Text(OTSBStatsFormat.makeTimeString(totalTime))
                        .font(OTSBFont.displayMedium.weight(.bold))
                        .foregroundStyle(OTSBPalette.accent)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// StatsHighlightCard(title, mainText, subText, imageUrl, onClick):
/// Card radius 16, surfaceVariant 0.5, Row(padding 16, spacing 16), 80dp circle image,
/// labelMedium primary / titleLarge Bold 1-line / bodyMedium onSurfaceVariant.
struct OTSBStatsHighlightCard: View {
    var title: String
    var mainText: String
    var subText: String
    var imageURL: URL? = nil
    var onClick: () -> Void = {}

    var body: some View {
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 16) {
                OTSBThumbnail(url: imageURL, cornerRadius: 40)
                    .frame(width: 80, height: 80)
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(OTSBFont.labelMedium)
                        .foregroundStyle(OTSBPalette.accent)
                    Text(mainText)
                        .font(OTSBFont.titleLarge.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(subText)
                        .font(OTSBFont.bodyMedium)
                        .foregroundStyle(OTSBPalette.onSurfaceVariant)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OTSBPalette.containerHigh.opacity(0.5),
                        in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

/// StatsHighlightsSection: Column(padding 16, spacedBy 16); favourite artist then song;
/// song card onClick is a literal no-op in Kotlin and stays one here.
struct OTSBStatsHighlightsSection: View {
    var topArtist: OTSBStatsArtist? = nil
    var topSong: OTSBStatsSong? = nil
    var hasTopSongEntity: Bool = false // topSongEntity != null gate
    var onNavigate: (String) -> Void = { _ in }

    var body: some View {
        if topArtist != nil || topSong != nil {
            VStack(spacing: 16) {
                if let topArtist {
                    OTSBStatsHighlightCard(
                        title: "Your Favourite Artist",
                        mainText: topArtist.name,
                        subText: "\(topArtist.songCount) songs played • "
                            + OTSBStatsFormat.makeTimeString(topArtist.timeListened),
                        imageURL: topArtist.thumbnailURL,
                        onClick: { onNavigate("artist/\(topArtist.id)") }
                    )
                }
                if let topSong, hasTopSongEntity {
                    OTSBStatsHighlightCard(
                        title: "Your Favourite Song",
                        mainText: topSong.title,
                        subText: "\(topSong.songCountListened) plays • "
                            + OTSBStatsFormat.makeTimeString(topSong.timeListened),
                        imageURL: topSong.thumbnailURL,
                        onClick: {} // no-op, as in Kotlin
                    )
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
        }
    }
}

/// ui/component ChoiceChipsRow as used by StatsScreen: AssistChip (option dropdown,
/// expand icon rotates -180 per toggle, tween 400) + horizontally scrolling FilterChips,
/// all RoundedCornerShape(16), border null, container surfaceContainer.
struct OTSBChoiceChipsRow: View {
    var chips: [(value: Int, label: String)]
    var options: [(option: OTSBOptionStats, label: String)]
    var selectedOption: OTSBOptionStats
    var onSelectionChange: (OTSBOptionStats) -> Void
    var currentValue: Int
    var onValueUpdate: (Int) -> Void

    @State private var expanded = false
    @State private var expandIconDegree = 0.0

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Menu {
                ForEach(options, id: \.option) { entry in
                    Button(entry.label) {
                        onSelectionChange(entry.option)
                        expandIconDegree -= 180
                        expanded = false
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(selectedOption.title)
                        .font(OTSBFont.labelLarge)
                        .foregroundStyle(.white)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 18 * 0.82))
                        .foregroundStyle(.white)
                        .rotationEffect(.degrees(expandIconDegree))
                        .animation(.easeInOut(duration: 0.4), value: expandIconDegree)
                }
                .padding(.horizontal, 16)
                .frame(height: 32)
                .background(OTSBPalette.container, in: RoundedRectangle(cornerRadius: 16))
            }
            .onTapGesture {
                expanded.toggle()
                expandIconDegree -= 180
            }

            // AnimatedContent slide+fade on selectedOption change ~= animation on chips.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(chips, id: \.value) { chip in
                        Spacer().frame(width: 8)
                        Button(chip.label) { onValueUpdate(chip.value) }
                            .font(OTSBFont.labelLarge)
                            .foregroundStyle(currentValue == chip.value ? .white
                                             : OTSBPalette.onSurfaceVariant)
                            .padding(.horizontal, 16)
                            .frame(height: 32)
                            .background(
                                currentValue == chip.value
                                    ? OTSBPalette.secondaryContainer
                                    : OTSBPalette.container,
                                in: RoundedRectangle(cornerRadius: 16)
                            )
                    }
                }
            }
            .animation(.easeInOut(duration: 0.25), value: selectedOption)
        }
        .padding(.leading, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct OTSBStatsScreen: View {
    // StatsViewModel state (injected; parent owns the flows).
    @Binding var selectedOption: OTSBOptionStats
    @Binding var indexChips: Int
    var mostPlayedSongs: [OTSBStatsSong] = [] // entities, index-aligned with stats below
    var mostPlayedSongsStats: [OTSBStatsSong] = []
    var mostPlayedArtists: [OTSBStatsArtist] = []
    var mostPlayedAlbums: [OTSBStatsAlbum] = []
    var firstEventDate: Date? = nil // firstEvent?.event?.timestamp
    var currentDate: Date = Date() // LocalDateTime.now()
    var isPlaying: Bool = false
    var activeSongID: String? = nil // mediaMetadata?.id
    var activeAlbumID: String? = nil // mediaMetadata?.album?.id
    var bottomPadding: CGFloat = 168 // LocalPlayerAwareWindowInsets bottom
    var onNavigate: (String) -> Void = { _ in }
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var onTogglePlayPause: () -> Void = {}
    /// playQueue(YouTubeQueue(WatchEndpoint(song.id), preloadItem = entity.toMediaMetadata()))
    var onPlaySong: (Int, OTSBStatsSong) -> Void = { _, _ in }
    /// menuState.show { SongMenu / ArtistMenu / AlbumMenu }
    var onShowSongMenu: (Int) -> Void = { _ in }
    var onShowArtistMenu: (OTSBStatsArtist) -> Void = { _ in }
    var onShowAlbumMenu: (OTSBStatsAlbum) -> Void = { _ in }
    /// FAB: playQueue(ListQueue(R.string.most_played_songs, songs.shuffled()))
    var onShuffleMostPlayed: () -> Void = {}

    // rememberPreference(DisableBlurKey, true) -> "disableBlur", default true.
    @AppStorage("disableBlur") private var disableBlur = true
    @State private var hapticTrigger = 0

    init(selectedOption: Binding<OTSBOptionStats> = .constant(.continuous),
         indexChips: Binding<Int> = .constant(0),
         mostPlayedSongs: [OTSBStatsSong] = [],
         mostPlayedSongsStats: [OTSBStatsSong] = [],
         mostPlayedArtists: [OTSBStatsArtist] = [],
         mostPlayedAlbums: [OTSBStatsAlbum] = [],
         firstEventDate: Date? = nil,
         currentDate: Date = Date(),
         isPlaying: Bool = false,
         activeSongID: String? = nil,
         activeAlbumID: String? = nil,
         bottomPadding: CGFloat = 168,
         onNavigate: @escaping (String) -> Void = { _ in },
         onNavigateUp: @escaping () -> Void = {},
         onBackToMain: @escaping () -> Void = {},
         onTogglePlayPause: @escaping () -> Void = {},
         onPlaySong: @escaping (Int, OTSBStatsSong) -> Void = { _, _ in },
         onShowSongMenu: @escaping (Int) -> Void = { _ in },
         onShowArtistMenu: @escaping (OTSBStatsArtist) -> Void = { _ in },
         onShowAlbumMenu: @escaping (OTSBStatsAlbum) -> Void = { _ in },
         onShuffleMostPlayed: @escaping () -> Void = {}) {
        self._selectedOption = selectedOption
        self._indexChips = indexChips
        self.mostPlayedSongs = mostPlayedSongs
        self.mostPlayedSongsStats = mostPlayedSongsStats
        self.mostPlayedArtists = mostPlayedArtists
        self.mostPlayedAlbums = mostPlayedAlbums
        self.firstEventDate = firstEventDate
        self.currentDate = currentDate
        self.isPlaying = isPlaying
        self.activeSongID = activeSongID
        self.activeAlbumID = activeAlbumID
        self.bottomPadding = bottomPadding
        self.onNavigate = onNavigate
        self.onNavigateUp = onNavigateUp
        self.onBackToMain = onBackToMain
        self.onTogglePlayPause = onTogglePlayPause
        self.onPlaySong = onPlaySong
        self.onShowSongMenu = onShowSongMenu
        self.onShowArtistMenu = onShowArtistMenu
        self.onShowAlbumMenu = onShowAlbumMenu
        self.onShuffleMostPlayed = onShuffleMostPlayed
    }

    // MARK: Date chip generation (literal ports of the three generateSequence blocks)

    private var calendar: Calendar { Calendar.current }

    private func formatted(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = pattern // "dd MMM" / "MMM"
        return formatter.string(from: date)
    }

    /// weeklyDates: now, -1wk, ... while after firstEvent - 1wk.
    private var weeklyDates: [(value: Int, label: String)] {
        guard let firstEventDate else { return [] }
        let limit = calendar.date(byAdding: .weekOfYear, value: -1, to: firstEventDate)!
        var result: [(Int, String)] = []
        var date = currentDate
        var index = 0
        while date > limit, index < 1000 {
            let endRaw = calendar.date(byAdding: .day, value: 6,
                                       to: calendar.date(byAdding: .weekOfYear, value: 1,
                                                         to: date)!)!
            let endDate = min(endRaw, currentDate)
            let startFormatted = formatted(date, "dd MMM")
            let endFormatted = formatted(endDate, "dd MMM")
            let text: String
            if calendar.component(.year, from: date)
                != calendar.component(.year, from: currentDate) {
                text = "\(startFormatted), \(calendar.component(.year, from: date)) - "
                    + "\(endFormatted), \(calendar.component(.year, from: endDate))"
            } else if calendar.component(.month, from: date)
                        != calendar.component(.month, from: endDate) {
                text = "\(startFormatted) - \(endFormatted)"
            } else {
                text = "\(calendar.component(.day, from: date)) - \(endFormatted)"
            }
            result.append((index, text))
            index += 1
            date = calendar.date(byAdding: .weekOfYear, value: -1, to: date)!
        }
        return result
    }

    /// monthlyDates: end of this month, -1mo, ... while after firstEvent.withDayOfMonth(1).
    private var monthlyDates: [(value: Int, label: String)] {
        guard let firstEventDate else { return [] }
        let limit = calendar.date(from: calendar.dateComponents([.year, .month],
                                                                from: firstEventDate))!
        var components = calendar.dateComponents([.year, .month], from: currentDate)
        components.month = (components.month ?? 1) + 1
        components.day = 1
        var date = calendar.date(byAdding: .day, value: -1,
                                 to: calendar.date(from: components)!)!
        var result: [(Int, String)] = []
        var index = 0
        while date > limit, index < 1000 {
            let month = formatted(date, "MMM")
            let year = calendar.component(.year, from: date)
            let text = year != calendar.component(.year, from: currentDate)
                ? "\(month) \(year)" : month
            result.append((index, text))
            index += 1
            date = calendar.date(byAdding: .month, value: -1, to: date)!
        }
        return result
    }

    /// yearlyDates: end of this year, -1yr, ... while after firstEvent.
    private var yearlyDates: [(value: Int, label: String)] {
        guard let firstEventDate else { return [] }
        var components = DateComponents()
        components.year = calendar.component(.year, from: currentDate) + 1
        components.month = 1
        components.day = 1
        var date = calendar.date(byAdding: .day, value: -1,
                                 to: calendar.date(from: components)!)!
        var result: [(Int, String)] = []
        var index = 0
        while date > firstEventDate, index < 1000 {
            result.append((index, "\(calendar.component(.year, from: date))"))
            index += 1
            date = calendar.date(byAdding: .year, value: -1, to: date)!
        }
        return result
    }

    private var chips: [(value: Int, label: String)] {
        switch selectedOption {
        case .weeks: return weeklyDates
        case .months: return monthlyDates
        case .years: return yearlyDates
        case .continuous:
            // StatPeriod ordinals to R.plurals.n_week/n_month/n_year + R.string.filter_all.
            return [
                (OTSBStatPeriod.week1.rawValue, "1 week"),
                (OTSBStatPeriod.month1.rawValue, "1 month"),
                (OTSBStatPeriod.month3.rawValue, "3 months"),
                (OTSBStatPeriod.month6.rawValue, "6 months"),
                (OTSBStatPeriod.year1.rawValue, "1 year"),
                (OTSBStatPeriod.all.rawValue, "All"),
            ]
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            if !disableBlur {
                blurBackdrop
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    OTSBChoiceChipsRow(
                        chips: chips,
                        options: [
                            (.continuous, "Continuous"),
                            (.weeks, "Weeks"),
                            (.months, "Months"),
                            (.years, "Years"),
                        ],
                        selectedOption: selectedOption,
                        onSelectionChange: { option in
                            selectedOption = option
                            indexChips = 0
                        },
                        currentValue: indexChips,
                        onValueUpdate: { indexChips = $0 }
                    )

                    OTSBStatsHighlightsSection(
                        topArtist: mostPlayedArtists.first,
                        topSong: mostPlayedSongsStats.first,
                        hasTopSongEntity: mostPlayedSongs.first != nil,
                        onNavigate: onNavigate
                    )

                    if !mostPlayedArtists.isEmpty {
                        Spacer().frame(height: 16)
                        OTSBArtistPieChart(artists: Array(mostPlayedArtists.prefix(5)))
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Spacer().frame(height: 16)
                    }

                    // "${size} ${R.string.songs}"
                    OTSBNavigationTitle(title: "\(mostPlayedSongsStats.count) Songs")

                    ForEach(Array(mostPlayedSongsStats.enumerated()),
                            id: \.element.id) { index, song in
                        HStack(spacing: 12) {
                            // ItemThumbnail 56dp, RoundedCornerShape(8), active/playing state.
                            OTSBThumbnail(url: song.thumbnailURL, cornerRadius: 8,
                                          isActive: song.id == activeSongID,
                                          isPlaying: isPlaying)
                                .frame(width: 56, height: 56)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(index + 1). \(song.title)")
                                    .font(OTSBFont.bodyMedium)
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Text(OTSBStatsFormat.joinByBullet(
                                    OTSBStatsFormat.nTimes(song.songCountListened),
                                    OTSBStatsFormat.makeTimeString(song.timeListened)))
                                    .font(OTSBFont.labelSmall)
                                    .foregroundStyle(OTSBPalette.onSurfaceVariant)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .gesture(combinedGesture(
                            onClick: {
                                if song.id == activeSongID {
                                    onTogglePlayPause()
                                } else {
                                    onPlaySong(index, song)
                                }
                            },
                            onLongClick: { onShowSongMenu(index) }
                        ))
                    }

                    OTSBNavigationTitle(title: "\(mostPlayedArtists.count) Artists")

                    // mostPlayedArtists.chunked(2): Row(padding h12, spacedBy 12), weight 1 cells,
                    // spacers fill incomplete rows.
                    ForEach(Array(OTSBStatsFormat.chunked(mostPlayedArtists, size: 2)
                        .enumerated()), id: \.offset) { _, rowArtists in
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(rowArtists) { artist in
                                VStack(spacing: 8) {
                                    OTSBThumbnail(url: artist.thumbnailURL, cornerRadius: 999)
                                        .aspectRatio(1, contentMode: .fit)
                                        .clipShape(Circle())
                                    Text(artist.name)
                                        .font(OTSBFont.bodyMedium.weight(.medium))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Text(OTSBStatsFormat.joinByBullet(
                                        OTSBStatsFormat.nTimes(artist.songCount),
                                        OTSBStatsFormat.makeTimeString(artist.timeListened)))
                                        .font(OTSBFont.labelSmall)
                                        .foregroundStyle(OTSBPalette.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                                .gesture(combinedGesture(
                                    onClick: { onNavigate("artist/\(artist.id)") },
                                    onLongClick: { onShowArtistMenu(artist) }
                                ))
                            }
                            ForEach(0..<(2 - rowArtists.count), id: \.self) { _ in
                                Spacer().frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                    }

                    OTSBNavigationTitle(title: "\(mostPlayedAlbums.count) Albums")

                    if !mostPlayedAlbums.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(alignment: .top, spacing: 12) {
                                ForEach(Array(mostPlayedAlbums.enumerated()),
                                        id: \.element.id) { index, album in
                                    VStack(alignment: .leading, spacing: 8) {
                                        OTSBThumbnail(
                                            url: album.thumbnailURL, cornerRadius: 12,
                                            isActive: album.id == activeAlbumID,
                                            isPlaying: isPlaying)
                                            .frame(width: 160, height: 160)
                                        Text("\(index + 1). \(album.title)")
                                            .font(OTSBFont.bodyMedium.weight(.medium))
                                            .foregroundStyle(.white)
                                            .lineLimit(2)
                                            .truncationMode(.tail)
                                        Text(OTSBStatsFormat.joinByBullet(
                                            OTSBStatsFormat.nTimes(album.songCountListened ?? 0),
                                            OTSBStatsFormat.makeTimeString(album.timeListened)))
                                            .font(OTSBFont.labelSmall)
                                            .foregroundStyle(OTSBPalette.onSurfaceVariant)
                                            .lineLimit(1)
                                    }
                                    .frame(width: 160, alignment: .leading)
                                    .contentShape(Rectangle())
                                    .gesture(combinedGesture(
                                        onClick: { onNavigate("album/\(album.id)") },
                                        onLongClick: { onShowAlbumMenu(album) }
                                    ))
                                }
                            }
                            .padding(.horizontal, 12)
                        }
                    }
                }
                .padding(.top, 64) // TopAppBar overlay + top window inset
                .padding(.bottom, bottomPadding)
            }

            // HideOnScrollFAB(shuffle): visible=true; hide-on-scroll has no direct twin
            // without scroll-offset plumbing, so it stays visible (captioned limit).
            if !mostPlayedSongs.isEmpty {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: onShuffleMostPlayed) {
                            Image(systemName: "shuffle")
                                .font(.system(size: 24 * 0.82, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 56, height: 56)
                                .background(OTSBPalette.accent,
                                            in: RoundedRectangle(cornerRadius: 16))
                                .shadow(color: Color.black.opacity(0.4),
                                        radius: 6, x: 0, y: 3)
                        }
                        .accessibilityLabel("Most played songs")
                    }
                    .padding(.trailing, 16)
                    .padding(.bottom, bottomPadding + 16)
                }
            }

            // TopAppBar(R.string.stats "Stats", transparent containers,
            // action: calendar_today -> year_in_music, description R.string.year_in_music
            // "OpenTune SONAR", long-click no-op).
            OTSBTopBar(onNavigateUp: onNavigateUp, onBackToMain: onBackToMain) {
                Text("Stats")
                    .font(OTSBFont.titleLarge)
                    .foregroundStyle(.white)
            } actions: {
                OTSBIconButton(systemName: "calendar",
                               action: { onNavigate("year_in_music") },
                               longPressAction: {})
                    .accessibilityLabel("OpenTune SONAR")
            }
        }
        .background(OTSBPalette.background.ignoresSafeArea())
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTrigger)
    }

    private func combinedGesture(onClick: @escaping () -> Void,
                                 onLongClick: @escaping () -> Void)
        -> some Gesture {
        LongPressGesture(minimumDuration: 0.45)
            .exclusively(before: TapGesture())
            .onEnded { value in
                switch value {
                case .first:
                    hapticTrigger += 1
                    onLongClick()
                case .second:
                    onClick()
                }
            }
    }

    /// !disableBlur backdrop: fillMaxWidth x fillMaxSize(0.7) top-center, five radial
    /// gradients (primary/secondary/tertiary/primaryContainer/secondaryContainer) +
    /// vertical surface overlay. Centers/radii/alphas verbatim from drawWithCache.
    private var blurBackdrop: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height * 0.7
            ZStack {
                radial(OTSBPalette.accent, alphas: [0.38, 0.24, 0.14, 0.06],
                       center: UnitPoint(x: 0.15, y: 0.1), radius: width * 0.55)
                radial(OTSBPalette.secondary, alphas: [0.34, 0.2, 0.11, 0.05],
                       center: UnitPoint(x: 0.85, y: 0.2), radius: width * 0.65)
                radial(OTSBPalette.tertiary, alphas: [0.3, 0.17, 0.09, 0.04],
                       center: UnitPoint(x: 0.3, y: 0.45), radius: width * 0.6)
                radial(OTSBPalette.primaryContainer, alphas: [0.26, 0.14, 0.08, 0.03],
                       center: UnitPoint(x: 0.7, y: 0.5), radius: width * 0.7)
                radial(OTSBPalette.secondaryContainer, alphas: [0.22, 0.12, 0.06, 0.02],
                       center: UnitPoint(x: 0.5, y: 0.75), radius: width * 0.8)
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.4),
                        .init(color: .clear, location: 0.55),
                        .init(color: OTSBPalette.background.opacity(0.22), location: 0.7),
                        .init(color: OTSBPalette.background.opacity(0.55), location: 0.85),
                        .init(color: OTSBPalette.background, location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            }
            .frame(width: width, height: height)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .ignoresSafeArea()
    }

    private func radial(_ color: Color, alphas: [Double],
                        center: UnitPoint, radius: CGFloat) -> some View {
        RadialGradient(
            colors: alphas.map { color.opacity($0) } + [.clear],
            center: center, startRadius: 0, endRadius: radius
        )
    }
}

// Batch 8A part 2 — literal port. Parent adds imports (SwiftUI, Foundation).
// Palette per task: accent #ED5564, bg #050507, containers #0D0D10/#141418/#222228, Poppins.
// M3 dynamic colorScheme has no iOS equivalent: primary=accent, tertiary=#8B5CF6,
// secondary=#4C8DF6, *Container = that hue at low alpha, onSurface=white,
// onSurfaceVariant=white 0.65, outlineVariant=white 0.18, outline=white 0.45.

enum OTSBColor {
    static let accent = Color(red: 0xED / 255, green: 0x55 / 255, blue: 0x64 / 255) // #ED5564
    static let tertiary = Color(red: 0x8B / 255, green: 0x5C / 255, blue: 0xF6 / 255)
    static let secondary = Color(red: 0x4C / 255, green: 0x8D / 255, blue: 0xF6 / 255)
    static let bg = Color(red: 0x05 / 255, green: 0x05 / 255, blue: 0x07 / 255) // #050507
    static let containerLow = Color(red: 0x0D / 255, green: 0x0D / 255, blue: 0x10 / 255) // #0D0D10
    static let container = Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x18 / 255) // #141418
    static let containerHigh = Color(red: 0x22 / 255, green: 0x22 / 255, blue: 0x28 / 255) // #222228
    static let onSurface = Color.white
    static let onSurfaceVariant = Color.white.opacity(0.65)
    static let outline = Color.white.opacity(0.45)
    static let outlineVariant = Color.white.opacity(0.18)
    static let errorContainer = Color(red: 0x5C / 255, green: 0x1A / 255, blue: 0x1A / 255)
    static let onErrorContainer = Color(red: 0xFF / 255, green: 0xB4 / 255, blue: 0xAB / 255)
    static func hex(_ value: String) -> Color { // Android Color.parseColor("#RRGGBB")
        let s = value.hasPrefix("#") ? String(value.dropFirst()) : value
        var rgb: UInt64 = 0
        Scanner(string: s).scanHexInt64(&rgb)
        return Color(red: Double((rgb >> 16) & 0xFF) / 255,
                     green: Double((rgb >> 8) & 0xFF) / 255,
                     blue: Double(rgb & 0xFF) / 255)
    }
}

func otsbPoppinsFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    // Android Material typography (Poppins family in app theme): titleLarge 22,
    // titleMedium 16, labelLarge 14, labelMedium 12, labelSmall 11, bodyLarge 16,
    // bodySmall 12, headlineSmall 24, displaySmall overridden to 40 in greeting.
    .custom("Poppins", size: size).weight(weight)
}

// Press-scale micro-interaction (Android indication=null + collectIsPressedAsState,
// spring stiffness 550 dampingRatio 0.75; swatch 0.7/0.9 handled by scale arg).
struct OTSBPressScaleStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .animation(.spring(response: 0.32, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

// MARK: - NewReleaseScreen.kt (1199 lines)

// AlbumReleaseType (innertube models): ALBUM / SINGLE / EP.
enum OTSBReleaseType { case album, single, ep }

// AlbumItem subset used by this screen (browseId=id, title, artists, year, thumbnail).
struct OTSBAlbum: Identifiable, Hashable {
    var id: String
    var title: String
    var artistName: String? = nil // artists?.firstOrNull()?.name
    var year: Int? = nil
    var thumbnail: String? = nil
    var releaseType: OTSBReleaseType = .album
}

// NewReleaseUiState sealed interface (viewmodels/NewReleaseViewModel.kt).
enum OTSBNewReleaseUiState: Equatable {
    case loading
    case success
    case empty
    case error(message: String?) // Error(throwable); message = throwable?.message
}

struct OTSBNewReleaseConfig {
    // stringResource defaults from res/values/strings.xml where present;
    // R.string.singles / R.string.highlights are absent from values/strings.xml
    // in this source drop, so English defaults are injected here.
    var albums = "Albums" // R.string.albums
    var singles = "Singles" // R.string.singles
    var eps = "EPs" // hardcoded in Kotlin
    var highlights = "Highlights" // R.string.highlights
    var title = "New release albums" // R.string.new_release_albums
    var errorUnknown = "Unknown error" // R.string.error_unknown
    var retry = "Retry" // R.string.retry
    var noResultsFound = "No results found" // R.string.no_results_found
    var refresh = "Refresh" // R.string.refresh
}

// NewReleaseScreen(navController, scrollBehavior, viewModel = hiltViewModel())
// Deps injected: uiState + albums/singles/eps flows (derived filters of
// newReleaseAlbums by releaseType), playerConnection isPlaying/mediaMetadata
// (activeAlbumId = mediaMetadata?.album?.id), retry = viewModel::retry.
// iOS-impossible: TopAppBarScrollBehavior nested-scroll collapse and
// LocalPlayerAwareWindowInsets exact values -> floating bar + safe-area padding.
struct OTSBNewReleaseScreen: View {
    var config = OTSBNewReleaseConfig()
    var uiState: OTSBNewReleaseUiState = .loading
    var albums: [OTSBAlbum] = []
    var singles: [OTSBAlbum] = []
    var eps: [OTSBAlbum] = []
    var isPlaying: Bool = false
    var activeAlbumId: String? = nil
    var onNavigateAlbum: (OTSBAlbum) -> Void = { _ in } // navController.navigate("album/${id}")
    var onLongPressAlbum: (OTSBAlbum) -> Void = { _ in } // menuState.show { YouTubeAlbumMenu }
    var onBack: () -> Void = {} // navController::navigateUp
    var onBackToMain: () -> Void = {} // navController::backToMain (long click)
    var onRetry: () -> Void = {} // viewModel::retry

    private var isLoading: Bool { uiState == .loading }
    private var isSuccess: Bool { uiState == .success }

    var body: some View {
        ZStack(alignment: .top) {
            OTSBColor.bg.ignoresSafeArea()
            ScrollView {
                LazyVStack(spacing: 0) { // Arrangement.spacedBy(0.dp)
                    Spacer().frame(height: 72) // Espacio TopAppBar

                    // ── Hero Stats ──
                    if isSuccess {
                        OTSBNewReleaseHero(albumCount: albums.count, singleCount: singles.count,
                                           epCount: eps.count, config: config)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 16).padding(.vertical, 12)
                            // fadeIn(tween 500) + slideInVertically spring
                            // MediumBouncy/StiffnessMediumLow, initialOffsetY -it/2
                            .transition(.opacity.combined(with: .offset(y: -48)))
                    }
                    if isLoading {
                        OTSBShimmerBox(height: 96, cornerRadius: 24)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 16).padding(.vertical, 12)
                    }

                    // ── Carrusel Principal Destacado ──
                    if isSuccess && !albums.isEmpty {
                        OTSBFeaturedCarousel(albums: albums, isPlaying: isPlaying,
                                             activeAlbumId: activeAlbumId, config: config,
                                             onClick: onNavigateAlbum, onLongClick: onLongPressAlbum)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            // fadeIn(tween 600) + slideInVertically spring, -it/2
                            .transition(.opacity.combined(with: .offset(y: -80)))
                    }

                    // ── Sección Álbumes ──
                    OTSBReleaseSectionHeader(title: config.albums,
                                             count: isLoading ? nil : albums.count,
                                             systemImage: "opticaldisc", // R.drawable.album
                                             containerColor: OTSBColor.accent.opacity(0.20),
                                             contentColor: OTSBColor.accent)
                        .padding(.leading, 16).padding(.trailing, 16)
                        .padding(.top, 16).padding(.bottom, 4)
                    sectionCarousel(items: albums, type: .album)
                    divider

                    // ── Sección Singles ──
                    OTSBReleaseSectionHeader(title: config.singles,
                                             count: isLoading ? nil : singles.count,
                                             systemImage: "music.note", // R.drawable.music_note
                                             containerColor: OTSBColor.tertiary.opacity(0.20),
                                             contentColor: OTSBColor.tertiary)
                        .padding(.leading, 16).padding(.trailing, 16)
                        .padding(.top, 8).padding(.bottom, 4)
                    sectionCarousel(items: singles, type: .single)
                    divider

                    // ── Sección EPs ──
                    OTSBReleaseSectionHeader(title: config.eps,
                                             count: isLoading ? nil : eps.count,
                                             systemImage: "music.note.list", // R.drawable.queue_music
                                             containerColor: OTSBColor.secondary.opacity(0.20),
                                             contentColor: OTSBColor.secondary)
                        .padding(.leading, 16).padding(.trailing, 16)
                        .padding(.top, 8).padding(.bottom, 4)
                    sectionCarousel(items: eps, type: .ep)

                    Spacer().frame(height: 16)

                    // ── Error / Empty ──
                    switch uiState {
                    case .error(let message):
                        OTSBErrorState(message: message ?? config.errorUnknown,
                                       config: config, onRetry: onRetry)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 24).padding(.vertical, 32)
                    case .empty:
                        OTSBEmptyState(config: config, onRefresh: onRetry)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 24).padding(.vertical, 32)
                    default:
                        EmptyView()
                    }
                }
            }
            .animation(.easeInOut(duration: 0.5), value: isSuccess) // hero/carousel enter
            .animation(.easeInOut(duration: 0.4), value: isLoading) // AnimatedContent 400/250

            // TopAppBar flotante
            HStack(spacing: 4) {
                Button(action: onBack) {
                    Image(systemName: "arrow.left") // R.drawable.arrow_back
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(OTSBColor.onSurface)
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .simultaneousGesture(LongPressGesture().onEnded { _ in onBackToMain() })
                Text(config.title)
                    .font(otsbPoppinsFont(22)) // TopAppBar titleLarge
                    .foregroundStyle(OTSBColor.onSurface)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 4)
            .frame(height: 64)
            .background(OTSBColor.bg.opacity(0.92))
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(OTSBColor.outlineVariant.opacity(0.4))
            .frame(height: 1)
            .padding(.horizontal, 16).padding(.vertical, 8)
    }

    // AnimatedContent(isLoading, fadeIn 400 togetherWith fadeOut 250):
    // shimmer when loading OR list empty, else ExpressiveCarousel.
    @ViewBuilder
    private func sectionCarousel(items: [OTSBAlbum], type: OTSBReleaseType) -> some View {
        if isLoading || items.isEmpty {
            OTSBCarouselShimmerRow().frame(maxWidth: .infinity)
                .transition(.opacity)
        } else {
            OTSBExpressiveCarousel(items: items, releaseType: type, isPlaying: isPlaying,
                                   activeAlbumId: activeAlbumId,
                                   onClick: onNavigateAlbum, onLongClick: onLongPressAlbum)
                .frame(maxWidth: .infinity)
                .transition(.opacity)
        }
    }
}

// ShimmerHost placeholder box (surfaceContainerHigh). iOS: opacity pulse.
struct OTSBShimmerBox: View {
    var width: CGFloat? = nil
    var height: CGFloat
    var cornerRadius: CGFloat
    @State private var dim = false
    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(OTSBColor.containerHigh)
            .frame(width: width, height: height)
            .opacity(dim ? 0.45 : 1)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true }
            }
    }
}

// ═══ Hero Stats - M3 Expressive ═══
struct OTSBNewReleaseHero: View {
    var albumCount: Int
    var singleCount: Int
    var epCount: Int
    var config = OTSBNewReleaseConfig()
    var body: some View {
        HStack(alignment: .center) { // Arrangement.SpaceEvenly
            Spacer()
            OTSBHeroStat(count: albumCount, label: config.albums, systemImage: "opticaldisc",
                         containerColor: OTSBColor.accent.opacity(0.20), contentColor: OTSBColor.accent)
            Spacer()
            OTSBVerticalDividerLine()
            Spacer()
            OTSBHeroStat(count: singleCount, label: config.singles, systemImage: "music.note",
                         containerColor: OTSBColor.tertiary.opacity(0.20), contentColor: OTSBColor.tertiary)
            Spacer()
            OTSBVerticalDividerLine()
            Spacer()
            OTSBHeroStat(count: epCount, label: config.eps, systemImage: "music.note.list",
                         containerColor: OTSBColor.secondary.opacity(0.20), contentColor: OTSBColor.secondary)
            Spacer()
        }
        .padding(.horizontal, 8).padding(.vertical, 16)
        .background(OTSBColor.containerLow) // surfaceContainerLow
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .shadow(color: .black.opacity(0.35), radius: 3, y: 2) // elevation 3.dp
    }
}

struct OTSBHeroStat: View {
    var count: Int
    var label: String
    var systemImage: String
    var containerColor: Color
    var contentColor: Color
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(containerColor)
                Image(systemName: systemImage)
                    .font(.system(size: 22))
                    .foregroundStyle(contentColor)
            }
            .frame(width: 52, height: 52)
            // AnimatedContent(count, fadeIn 300 + slideInVertically {it/2}
            // togetherWith fadeOut 200, label "hero_count_$label")
            Text("\(count)")
                .font(otsbPoppinsFont(22, .bold)) // titleLarge Bold
                .foregroundStyle(OTSBColor.onSurface)
                .id(count)
                .transition(.opacity.combined(with: .offset(y: 11)))
            Text(label)
                .font(otsbPoppinsFont(12, .medium)) // labelMedium Medium
                .foregroundStyle(OTSBColor.onSurfaceVariant)
        }
        .animation(.easeInOut(duration: 0.3), value: count)
    }
}

struct OTSBVerticalDividerLine: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(OTSBColor.outlineVariant.opacity(0.5))
            .frame(width: 1, height: 52)
    }
}

// ═══ Section Header — M3 Expressive pill style ═══
struct OTSBReleaseSectionHeader: View {
    var title: String
    var count: Int?
    var systemImage: String
    var containerColor: Color
    var contentColor: Color
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(containerColor)
                Image(systemName: systemImage)
                    .font(.system(size: 18))
                    .foregroundStyle(contentColor)
            }
            .frame(width: 36, height: 36)
            Text(title)
                .font(otsbPoppinsFont(16, .semibold)) // titleMedium SemiBold
                .foregroundStyle(OTSBColor.onSurface)
                .frame(maxWidth: .infinity, alignment: .leading) // weight(1f)
            if let count, count > 0 { // AnimatedVisibility(count != null && count > 0)
                Text("\(count)")
                    .font(otsbPoppinsFont(11, .semibold)) // labelSmall SemiBold
                    .foregroundStyle(contentColor)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(containerColor)
                    .clipShape(Capsule()) // RoundedCornerShape(50)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: count)
    }
}

// ═══ Featured Carousel - M3 Expressive (Destacado) ═══
// iOS-impossible: HorizontalUncontainedCarousel item morphing/scroll physics;
// replicated as horizontal ScrollView, itemWidth 280, spacing 12, padding h16.
struct OTSBFeaturedCarousel: View {
    var albums: [OTSBAlbum]
    var isPlaying: Bool
    var activeAlbumId: String?
    var config = OTSBNewReleaseConfig()
    var onClick: (OTSBAlbum) -> Void = { _ in }
    var onLongClick: (OTSBAlbum) -> Void = { _ in }

    var body: some View {
        let distinctItems = Array(albums.prefix(5).reduce(into: [OTSBAlbum]()) { acc, a in
            if !acc.contains(where: { $0.id == a.id }) { acc.append(a) } // distinctBy { it.id }
        })
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(OTSBColor.accent.opacity(0.20))
                    Image(systemName: "star.fill") // R.drawable.star
                        .font(.system(size: 16))
                        .foregroundStyle(OTSBColor.accent)
                }
                .frame(width: 28, height: 28)
                Text(config.highlights)
                    .font(otsbPoppinsFont(16, .semibold))
                    .foregroundStyle(OTSBColor.onSurface)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(distinctItems) { album in
                        OTSBFeaturedCarouselCard(
                            album: album,
                            isActive: activeAlbumId == album.id,
                            isPlaying: isPlaying,
                            onClick: { onClick(album) },
                            onLongClick: { onLongClick(album) }) // + LongPress haptic in card
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 8)
        }
    }
}

struct OTSBFeaturedCarouselCard: View {
    var album: OTSBAlbum
    var isActive: Bool
    var isPlaying: Bool
    var onClick: () -> Void = {}
    var onLongClick: () -> Void = {}
    // animateFloatAsState elevation 12/4, spring MediumBouncy/StiffnessMedium
    private var elevation: CGFloat { isActive ? 12 : 4 }
    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: .init(topLeading: 20, bottomLeading: 16,
                                                  bottomTrailing: 16, topTrailing: 20))
    }
    var body: some View {
        ZStack {
            OTSBColor.container // surfaceContainer
            AsyncImage(url: album.thumbnail.flatMap(URL.init(string:))) { image in
                image.resizable().scaledToFill() // ContentScale.Crop
            } placeholder: {
                OTSBColor.containerHigh
            }
            // Gradiente overlay: transparent -> black 0.6, startY 0.5
            LinearGradient(stops: [.init(color: .clear, location: 0.5),
                                   .init(color: .black.opacity(0.6), location: 1)],
                           startPoint: .top, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 4) {
                Spacer()
                Text(album.title)
                    .font(otsbPoppinsFont(16, .bold)) // titleMedium Bold
                    .foregroundStyle(.white)
                    .lineLimit(1).truncationMode(.tail)
                if let artist = album.artistName {
                    Text(artist)
                        .font(otsbPoppinsFont(12)) // bodySmall
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(1).truncationMode(.tail)
                }
                if let year = album.year {
                    Text("\(year)")
                        .font(otsbPoppinsFont(11)) // labelSmall
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .padding(16)

            // Badge "Destacado"
            VStack {
                HStack {
                    Spacer()
                    Text("★")
                        .font(otsbPoppinsFont(11, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(OTSBColor.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Spacer()
            }
            .padding(12)

            if isActive && isPlaying { // AnimatedVisibility
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        ZStack {
                            Circle().fill(OTSBColor.accent)
                            Image(systemName: "play.fill") // R.drawable.play
                                .font(.system(size: 16))
                                .foregroundStyle(.white)
                        }
                        .frame(width: 32, height: 32)
                    }
                }
                .padding(12)
                .transition(.opacity)
            }
        }
        .frame(width: 280, height: 160)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.4), radius: elevation / 2, y: elevation / 3)
        .animation(.spring(response: 0.45, dampingFraction: 0.65), value: isActive)
        .onTapGesture { onClick() } // combinedClickable
        .onLongPressGesture {
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred() // HapticFeedbackType.LongPress
            onLongClick()
        }
    }
}

// ═══ Expressive Carousel - M3 Expressive con formas diferenciadas ═══
// iOS-impossible: HorizontalMultiBrowseCarousel (preferredItemWidth 148 morphing
// browse layout); replicated as horizontal ScrollView spacing 10, padding h16.
struct OTSBExpressiveCarousel: View {
    var items: [OTSBAlbum]
    var releaseType: OTSBReleaseType
    var isPlaying: Bool
    var activeAlbumId: String?
    var onClick: (OTSBAlbum) -> Void = { _ in }
    var onLongClick: (OTSBAlbum) -> Void = { _ in }

    // Forma diferenciada según el tipo de lanzamiento
    private var radii: RectangleCornerRadii {
        switch releaseType {
        case .album: return .init(topLeading: 20, bottomLeading: 16, bottomTrailing: 16, topTrailing: 20)
        case .single: return .init(topLeading: 12, bottomLeading: 24, bottomTrailing: 12, topTrailing: 24)
        case .ep: return .init(topLeading: 16, bottomLeading: 20, bottomTrailing: 20, topTrailing: 16)
        }
    }
    // Color de acento según el tipo: primary / tertiary / secondary
    private var accentColor: Color {
        switch releaseType {
        case .album: return OTSBColor.accent
        case .single: return OTSBColor.tertiary
        case .ep: return OTSBColor.secondary
        }
    }

    var body: some View {
        let distinctItems = items.reduce(into: [OTSBAlbum]()) { acc, a in
            if !acc.contains(where: { $0.id == a.id }) { acc.append(a) }
        }
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 10) {
                ForEach(distinctItems) { album in
                    OTSBExpressiveCarouselCard(
                        album: album, releaseType: releaseType,
                        isActive: activeAlbumId == album.id, isPlaying: isPlaying,
                        radii: radii, accentColor: accentColor,
                        onClick: { onClick(album) },
                        onLongClick: { onLongClick(album) })
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 8)
    }
}

struct OTSBExpressiveCarouselCard: View {
    var album: OTSBAlbum
    var releaseType: OTSBReleaseType
    var isActive: Bool
    var isPlaying: Bool
    var radii: RectangleCornerRadii
    var accentColor: Color
    var onClick: () -> Void = {}
    var onLongClick: () -> Void = {}
    // animateFloatAsState elevation 10/3, spring MediumBouncy/StiffnessMedium
    private var elevation: CGFloat { isActive ? 10 : 3 }
    private var badge: String {
        switch releaseType { case .album: return "LP"; case .single: return "S"; case .ep: return "EP" }
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                AsyncImage(url: album.thumbnail.flatMap(URL.init(string:))) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    OTSBColor.containerHigh
                }
                // Badge según tipo de lanzamiento
                VStack {
                    HStack {
                        Spacer()
                        Text(badge)
                            .font(otsbPoppinsFont(11, .bold)) // labelSmall Bold
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(accentColor.opacity(0.9))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    Spacer()
                }
                .padding(8)
                // Indicador de reproducción
                if isActive && isPlaying {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            ZStack {
                                Circle().fill(accentColor)
                                Image(systemName: "play.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white)
                            }
                            .frame(width: 24, height: 24)
                        }
                    }
                    .padding(6)
                    .transition(.opacity)
                }
            }
            .frame(width: 148, height: 148)
            .clipShape(UnevenRoundedRectangle(cornerRadii: radii))
            .overlay {
                if isActive { // border 3.dp accentColor
                    UnevenRoundedRectangle(cornerRadii: radii)
                        .stroke(accentColor, lineWidth: 3)
                }
            }
            .shadow(color: .black.opacity(0.4), radius: elevation / 2, y: elevation / 3)
            .animation(.spring(response: 0.45, dampingFraction: 0.65), value: isActive)

            Text(album.title)
                .font(otsbPoppinsFont(12, isActive ? .bold : .regular)) // labelMedium
                .foregroundStyle(isActive ? accentColor : OTSBColor.onSurface)
                .lineLimit(2).truncationMode(.tail)
                .multilineTextAlignment(.center)
                .frame(width: 148)
                .padding(.horizontal, 4)
            if let artist = album.artistName {
                Text(artist)
                    .font(otsbPoppinsFont(11)) // labelSmall
                    .foregroundStyle(OTSBColor.onSurfaceVariant)
                    .lineLimit(1).truncationMode(.tail)
                    .multilineTextAlignment(.center)
                    .frame(width: 148)
                    .padding(.horizontal, 4)
            }
            if let year = album.year {
                Text("\(year)")
                    .font(otsbPoppinsFont(11))
                    .foregroundStyle(OTSBColor.outline)
                    .lineLimit(1)
                    .multilineTextAlignment(.center)
            }
            Spacer().frame(height: 4)
        }
        .frame(width: 148)
        .contentShape(Rectangle())
        .onTapGesture { onClick() }
        .onLongPressGesture {
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            onLongClick()
        }
    }
}

// ═══ Shimmer de carga para los carruseles ═══
struct OTSBCarouselShimmerRow: View {
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(0..<4, id: \.self) { _ in // repeat(4)
                VStack(spacing: 6) {
                    OTSBShimmerBox(width: 148, height: 148, cornerRadius: 16)
                    OTSBShimmerBox(width: 96, height: 12, cornerRadius: 6)
                    OTSBShimmerBox(width: 64, height: 10, cornerRadius: 5)
                }
                .frame(width: 148)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .clipped()
    }
}

// ═══ Error & Empty states — M3 Expressive ═══
struct OTSBErrorState: View {
    var message: String
    var config = OTSBNewReleaseConfig()
    var onRetry: () -> Void = {}
    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 20).fill(OTSBColor.errorContainer)
                Image(systemName: "exclamationmark.circle.fill") // R.drawable.error
                    .font(.system(size: 32))
                    .foregroundStyle(OTSBColor.onErrorContainer)
            }
            .frame(width: 64, height: 64)
            Text(config.errorUnknown)
                .font(otsbPoppinsFont(16, .semibold)) // titleMedium SemiBold
                .foregroundStyle(OTSBColor.onSurface)
                .multilineTextAlignment(.center)
            Text(message)
                .font(otsbPoppinsFont(12)) // bodySmall
                .foregroundStyle(OTSBColor.onSurfaceVariant)
                .multilineTextAlignment(.center)
            Button(action: onRetry) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.counterclockwise") // R.drawable.replay
                        .font(.system(size: 16))
                    Text(config.retry).font(otsbPoppinsFont(14, .medium))
                }
                .foregroundStyle(OTSBColor.accent) // onPrimaryContainer
                .padding(.horizontal, 24).padding(.vertical, 10)
                .background(OTSBColor.accent.opacity(0.20)) // primaryContainer
                .clipShape(Capsule()) // RoundedCornerShape(50)
            }
            .buttonStyle(.plain)
        }
    }
}

struct OTSBEmptyState: View {
    var config = OTSBNewReleaseConfig()
    var onRefresh: () -> Void = {}
    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 20).fill(OTSBColor.containerHigh)
                Image(systemName: "music.note.list") // R.drawable.library_music
                    .font(.system(size: 32))
                    .foregroundStyle(OTSBColor.onSurfaceVariant)
            }
            .frame(width: 64, height: 64)
            Text(config.noResultsFound)
                .font(otsbPoppinsFont(16, .semibold))
                .foregroundStyle(OTSBColor.onSurface)
                .multilineTextAlignment(.center)
            Button(action: onRefresh) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 16))
                    Text(config.refresh).font(otsbPoppinsFont(14, .medium))
                }
                .foregroundStyle(OTSBColor.secondary) // onSecondaryContainer
                .padding(.horizontal, 24).padding(.vertical, 10)
                .background(OTSBColor.secondary.opacity(0.20)) // secondaryContainer
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - OnboardingPresentation.kt (1368 lines)

// Preference keys/defaults (MainActivity + constants/PreferenceKeys.kt):
// onboarding_completed=false, darkMode=DarkMode.AUTO, customThemeColor="default",
// dynamicTheme=true (accent=="default" enables it). Shown once, over the app.
// R.string.onboarding_* are absent from res/values/strings.xml in this source
// drop; English defaults below are injected via config, keys named per field.

let OTSBOnboardingDefaultAccent = "default" // OnboardingDefaultAccent

enum OTSBDarkMode: String { case on = "ON", off = "OFF", auto = "AUTO" } // DarkMode

enum OTSBOnboardingPhase { case greeting, tour }
enum OTSBOnboardingHero { case discover, lyrics, canvas, audio, recognition, offline, stats, setup }

struct OTSBOnboardingPage {
    var title: String
    var bodyText: String
    var hero: OTSBOnboardingHero
}

struct OTSBOnboardingConfig {
    var tagline = "Your music, your way" // R.string.onboarding_tagline
    var skip = "Skip" // R.string.onboarding_skip
    var continueLabel = "Continue" // R.string.onboarding_continue
    var start = "Get started" // R.string.onboarding_start
    var appearance = "Appearance" // R.string.onboarding_appearance
    var appearanceSystem = "System" // R.string.onboarding_appearance_system
    var appearanceLight = "Light" // R.string.onboarding_appearance_light
    var appearanceDark = "Dark" // R.string.onboarding_appearance_dark
    var accentColor = "Accent color" // R.string.onboarding_accent_color
    // Tour pages in Kotlin order: Discover, Lyrics, Canvas, Audio, Recognition,
    // Offline, Stats, Setup (R.string.onboarding_page_<name>_title/_body).
    var pages: [OTSBOnboardingPage] = [
        .init(title: "Discover new music", bodyText: "Fresh releases and picks tailored to what you love.", hero: .discover),
        .init(title: "Lyrics that follow you", bodyText: "Word-by-word synced lyrics, always in time with the song.", hero: .lyrics),
        .init(title: "Living artwork", bodyText: "Animated canvases bring every track cover to life.", hero: .canvas),
        .init(title: "Seamless audio", bodyText: "Crossfade, equalizer and gapless playback, tuned by you.", hero: .audio),
        .init(title: "Name that song", bodyText: "Recognize music playing around you in seconds.", hero: .recognition),
        .init(title: "Listen offline", bodyText: "Download your favorites and take them anywhere.", hero: .offline),
        .init(title: "Your year in music", bodyText: "Stats and highlights of everything you played.", hero: .stats),
        .init(title: "Make it yours", bodyText: "Pick an appearance and an accent color to get started.", hero: .setup),
    ]
    // OnboardingAccents (ARGB values accepted by the theme)
    var accents = ["#ED5564", "#4C8DF6", "#2FBF71", "#8B5CF6", "#F5A524"]
    var greetings = ["Hola", "Hello", "こんにちは", "Bonjour", "Ciao", "Olá",
                     "Hallo", "안녕하세요", "नमस्ते", "Привет", "你好", "Merhaba"]
}

// OnboardingPresentation(onFinish, appearance, onAppearanceChange,
//                        selectedAccent, onAccentSelected, modifier)
struct OTSBOnboardingPresentation: View {
    var config = OTSBOnboardingConfig()
    var appearance: OTSBDarkMode = .auto
    var selectedAccent: String = OTSBOnboardingDefaultAccent
    var onFinish: () -> Void = {} // setOnboardingCompleted(true)
    var onAppearanceChange: (OTSBOnboardingAppearance) -> Void = { _ in }
    var onAccentSelected: (String) -> Void = { _ in } // + setEnableDynamicTheme(accent == "default")

    @State private var phase: OTSBOnboardingPhase = .greeting // rememberSaveable
    @State private var finishing = false

    var body: some View {
        ZStack {
            OTSBColor.bg.ignoresSafeArea() // surface; fondo opaco al terminar
            OTSBAuroraBackdrop()
            Group {
                switch phase {
                case .greeting:
                    OTSBGreetingStage(config: config, onDone: { phase = .tour })
                        .transition(.opacity.combined(with: .scale(scale: 1.03)))
                case .tour:
                    OTSBTourStage(config: config, appearance: appearance,
                                  selectedAccent: selectedAccent,
                                  onAppearanceChange: onAppearanceChange,
                                  onAccentSelected: onAccentSelected,
                                  onFinish: { finishing = true },
                                  onSkip: { finishing = true })
                        .transition(.opacity.combined(with: .scale(scale: 1.03)))
                }
            }
            // AnimatedContent(phase, fadeIn 420 + scaleIn 1.03/420 togetherWith fadeOut 240)
            .animation(.easeInOut(duration: 0.42), value: phase)
            // contentAlpha tween 380 FastOutSlowIn / contentScale 1.05 tween 440
            .opacity(finishing ? 0 : 1)
            .scaleEffect(finishing ? 1.05 : 1)
            .animation(.easeInOut(duration: 0.44), value: finishing)
        }
        .task(id: finishing) { // LaunchedEffect(finishing) { delay(320); onFinish() }
            if finishing {
                try? await Task.sleep(nanoseconds: 320_000_000)
                if !Task.isCancelled { onFinish() }
            }
        }
    }
}

// Alias so the closure type reads like DarkMode at call sites.
typealias OTSBOnboardingAppearance = OTSBDarkMode

/* Fondo */
struct OTSBAuroraBackdrop: View {
    var body: some View {
        // rememberInfiniteTransition drift 0->1, tween 15_000 Linear, Reverse
        TimelineView(.animation) { timeline in
            let drift = OTSBPhase.reverse(timeline.date, duration: 15)
            GeometryReader { geo in
                ZStack {
                    OTSBAuroraBlob(color: OTSBColor.accent.opacity(0.40), size: 460, drift: drift)
                        .position(x: 0, y: 0)
                        .offset(x: -150 + drift * 110, y: -160 + drift * 80)
                    OTSBAuroraBlob(color: OTSBColor.tertiary.opacity(0.34), size: 520, drift: drift)
                        .position(x: geo.size.width, y: geo.size.height)
                        .offset(x: 170 - drift * 90, y: 150 - drift * 120)
                    OTSBAuroraBlob(color: OTSBColor.secondary.opacity(0.22), size: 380, drift: drift)
                        .position(x: geo.size.width, y: geo.size.height / 2)
                        .offset(x: -60, y: -40 + (drift - 0.5) * 220)
                    // Base tonal: transparent 0.45 -> surface 0.72
                    LinearGradient(stops: [.init(color: .clear, location: 0.45),
                                           .init(color: OTSBColor.bg.opacity(0.72), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct OTSBAuroraBlob: View {
    var color: Color
    var size: CGFloat
    var drift: Double
    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [color, .clear], center: .center,
                                 startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size)
            .scaleEffect(1 + drift * 0.12) // pulse
    }
}

// Infinite-transition phase helpers (Restart / Reverse, Linear or FastOutSlowIn
// approximated by smoothstep for the eased ones at call sites).
enum OTSBPhase {
    static func restart(_ date: Date, duration: Double) -> Double {
        let t = date.timeIntervalSinceReferenceDate / duration
        return t - floor(t)
    }
    static func reverse(_ date: Date, duration: Double) -> Double {
        let t = date.timeIntervalSinceReferenceDate / duration
        let cycle = t - floor(t / 2) * 2
        return cycle <= 1 ? cycle : 2 - cycle
    }
    static func eased(_ x: Double) -> Double { x * x * (3 - 2 * x) } // FastOutSlowIn approx
}

/* Fase 1 — Saludos */
struct OTSBGreetingStage: View {
    var config = OTSBOnboardingConfig()
    var onDone: () -> Void = {}
    @State private var index = 0
    @State private var done = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                OTSBEqualizerMark()
                Spacer().frame(height: 44)
                // AnimatedContent(index, fadeIn 200 + slideInVertically {it/8}
                // + scaleIn 0.96 togetherWith fadeOut 150 + scaleOut 1.04)
                Text(config.greetings[min(index, config.greetings.count - 1)])
                    .font(otsbPoppinsFont(40, .semibold)) // displaySmall 40sp SemiBold
                    .tracking(-0.5)
                    .foregroundStyle(OTSBColor.onSurface)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .id(index)
                    .transition(.opacity.combined(with: .offset(y: 5))
                        .combined(with: .scale(scale: 0.96)))
                Spacer().frame(height: 18)
                Text(config.tagline)
                    .font(otsbPoppinsFont(16)) // titleMedium
                    .foregroundStyle(OTSBColor.onSurfaceVariant)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 32)
            .animation(.easeInOut(duration: 0.2), value: index)

            OTSBOnboardingSkipButton(label: config.skip, visible: !done, onClick: onDone)
        }
        .task { // while index < lastIndex { delay(190); index++ }; delay(560); done = true
            while index < config.greetings.count - 1 {
                try? await Task.sleep(nanoseconds: 190_000_000)
                if Task.isCancelled { return }
                index += 1
            }
            try? await Task.sleep(nanoseconds: 560_000_000)
            if !Task.isCancelled { done = true }
        }
        .onChange(of: done) { _, isDone in if isDone { onDone() } }
    }
}

struct OTSBEqualizerMark: View {
    var body: some View {
        // wave 0->1 tween 2_200 Linear Restart; Canvas 104x40, 5 bars
        TimelineView(.animation) { timeline in
            let wave = OTSBPhase.restart(timeline.date, duration: 2.2)
            Canvas { context, size in
                let bars = 5
                let step = size.width / CGFloat(bars * 2 - 1)
                let barWidth = step
                let shading = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [OTSBColor.accent, OTSBColor.tertiary]),
                    startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
                for i in 0..<bars {
                    let energy = abs(sin(wave * 2 * .pi + Double(i) * 0.82))
                    let height = size.height * 0.26 + size.height * 0.74 * energy
                    let rect = CGRect(x: CGFloat(i) * 2 * step, y: (size.height - height) / 2,
                                      width: barWidth, height: height)
                    context.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2), with: shading)
                }
            }
            .frame(width: 104, height: 40)
        }
    }
}

/* Fase 2 — Recorrido + personalización */
// HorizontalPager replicated with a custom drag pager so the Kotlin parallax
// (translationX = -offset*56dp, alpha = 1-|offset|*0.7) stays literal;
// TabView(.page) exposes no page offset on iOS 17.
struct OTSBTourStage: View {
    var config = OTSBOnboardingConfig()
    var appearance: OTSBDarkMode = .auto
    var selectedAccent: String = OTSBOnboardingDefaultAccent
    var onAppearanceChange: (OTSBOnboardingAppearance) -> Void = { _ in }
    var onAccentSelected: (String) -> Void = { _ in }
    var onFinish: () -> Void = {}
    var onSkip: () -> Void = {}

    @State private var currentPage = 0
    @State private var dragX: CGFloat = 0
    private var isLast: Bool { currentPage == config.pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            // Espacio reservado para que el salto de "Saltar" no desplace el contenido
            HStack {
                Spacer()
                OTSBOnboardingSkipButton(label: config.skip, visible: !isLast, onClick: onSkip)
            }
            .frame(height: 48)
            .padding(.horizontal, 8)

            GeometryReader { geo in
                let pageIndices: [Int] = Array(0..<config.pages.count)
                HStack(spacing: 0) {
                    ForEach(pageIndices, id: \.self) { (pageIndex: Int) in
                        let page = config.pages[pageIndex]
                        // offset = (currentPage - pageIndex) + currentPageOffsetFraction
                        let offset = Double(currentPage - pageIndex)
                            + Double(-dragX / max(geo.size.width, 1))
                        Group {
                            if page.hero == .setup {
                                OTSBSetupPageContent(title: page.title, bodyText: page.bodyText,
                                                     config: config, appearance: appearance,
                                                     selectedAccent: selectedAccent,
                                                     onAppearanceChange: onAppearanceChange,
                                                     onAccentSelected: onAccentSelected,
                                                     offset: offset)
                            } else {
                                OTSBTourPageContent(title: page.title, bodyText: page.bodyText,
                                                    hero: page.hero, offset: offset)
                            }
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                    }
                }
                .offset(x: -CGFloat(currentPage) * geo.size.width + dragX)
                .gesture(
                    DragGesture()
                        .onChanged { dragX = $0.translation.width }
                        .onEnded { value in
                            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                                if value.translation.width < -50, currentPage < config.pages.count - 1 {
                                    currentPage += 1
                                } else if value.translation.width > 50, currentPage > 0 {
                                    currentPage -= 1
                                }
                                dragX = 0
                            }
                        })
            }
            .clipped()

            VStack(spacing: 0) {
                OTSBPageIndicator(count: config.pages.count, current: currentPage)
                Spacer().frame(height: 22)
                OTSBOnboardingPrimaryButton(
                    label: isLast ? config.start : config.continueLabel,
                    onClick: {
                        if isLast {
                            onFinish()
                        } else { // animateScrollToPage(currentPage + 1)
                            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                                currentPage += 1
                            }
                        }
                    })
            }
            .padding(.horizontal, 28)
            .padding(.top, 12).padding(.bottom, 24)
        }
    }
}

struct OTSBTourPageContent: View {
    var title: String
    var bodyText: String
    var hero: OTSBOnboardingHero
    var offset: Double
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                switch hero {
                case .discover: OTSBSonarHero()
                case .lyrics: OTSBLyricsHero()
                case .canvas: OTSBCanvasHero()
                case .audio: OTSBCrossfadeHero()
                case .recognition: OTSBRecognitionHero()
                case .offline: OTSBOfflineHero()
                case .stats: OTSBStatsHero()
                case .setup: EmptyView()
                }
            }
            .frame(width: 232, height: 232)
            Spacer().frame(height: 40)
            Text(title)
                .font(otsbPoppinsFont(24, .semibold)) // headlineSmall SemiBold
                .foregroundStyle(OTSBColor.onSurface)
                .multilineTextAlignment(.center)
            Spacer().frame(height: 12)
            Text(bodyText)
                .font(otsbPoppinsFont(16)) // bodyLarge
                .foregroundStyle(OTSBColor.onSurfaceVariant)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 28)
        .offset(x: -offset * 56)
        .opacity(min(max(1 - abs(offset) * 0.7, 0), 1))
    }
}

struct OTSBSetupPageContent: View {
    var title: String
    var bodyText: String
    var config = OTSBOnboardingConfig()
    var appearance: OTSBDarkMode = .auto
    var selectedAccent: String = OTSBOnboardingDefaultAccent
    var onAppearanceChange: (OTSBOnboardingAppearance) -> Void = { _ in }
    var onAccentSelected: (String) -> Void = { _ in }
    var offset: Double

    var body: some View {
        ScrollView { // verticalScroll(rememberScrollState())
            VStack(spacing: 0) {
                Text(title)
                    .font(otsbPoppinsFont(24, .semibold))
                    .foregroundStyle(OTSBColor.onSurface)
                    .multilineTextAlignment(.center)
                Spacer().frame(height: 10)
                Text(bodyText)
                    .font(otsbPoppinsFont(16))
                    .foregroundStyle(OTSBColor.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                Spacer().frame(height: 32)

                VStack(alignment: .leading, spacing: 0) {
                    OTSBSectionLabel(text: config.appearance)
                    Spacer().frame(height: 12)
                    HStack(spacing: 10) {
                        OTSBOnboardingChoicePill(label: config.appearanceSystem,
                                                 selected: appearance == .auto,
                                                 onClick: { onAppearanceChange(.auto) })
                        OTSBOnboardingChoicePill(label: config.appearanceLight,
                                                 selected: appearance == .off,
                                                 onClick: { onAppearanceChange(.off) })
                        OTSBOnboardingChoicePill(label: config.appearanceDark,
                                                 selected: appearance == .on,
                                                 onClick: { onAppearanceChange(.on) })
                    }
                    Spacer().frame(height: 26)
                    OTSBSectionLabel(text: config.accentColor)
                    Spacer().frame(height: 14)
                    // FlowRow(spacedBy 12, CenterHorizontally); iOS: adaptive grid
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 46, maximum: 46), spacing: 12)],
                              alignment: .center, spacing: 12) {
                        OTSBAccentSwatch(
                            brush: AnyShapeStyle(AngularGradient(
                                colors: [OTSBColor.accent, OTSBColor.tertiary,
                                         OTSBColor.secondary, OTSBColor.accent],
                                center: .center)), // sweepGradient auto
                            selected: selectedAccent == OTSBOnboardingDefaultAccent,
                            onClick: { onAccentSelected(OTSBOnboardingDefaultAccent) })
                        ForEach(config.accents, id: \.self) { value in
                            OTSBAccentSwatch(
                                brush: AnyShapeStyle(OTSBColor.hex(value)),
                                selected: selectedAccent.caseInsensitiveCompare(value) == .orderedSame,
                                onClick: { onAccentSelected(value) })
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 28)
            .padding(.top, 12).padding(.bottom, 12)
            .frame(maxWidth: .infinity, minHeight: 0)
        }
        .offset(x: -offset * 56)
        .opacity(min(max(1 - abs(offset) * 0.7, 0), 1))
    }
}

struct OTSBSectionLabel: View {
    var text: String
    var body: some View {
        Text(text.uppercased())
            .font(otsbPoppinsFont(14)) // labelLarge, letterSpacing 1.2sp
            .tracking(1.2)
            .foregroundStyle(OTSBColor.onSurfaceVariant)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct OTSBOnboardingChoicePill: View {
    var label: String
    var selected: Bool
    var onClick: () -> Void = {}
    var body: some View {
        Button(action: onClick) {
            Text(label)
                .font(otsbPoppinsFont(14)) // labelLarge
                .foregroundStyle(selected ? Color.white : OTSBColor.onSurfaceVariant) // onPrimary
                .lineLimit(1)
                .frame(maxWidth: .infinity) // weight(1f)
                .frame(height: 48)
                .background(selected ? OTSBColor.accent : OTSBColor.containerHigh)
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(OTSBPressScaleStyle(pressedScale: 0.96)) // spring 550/0.75
        .animation(.easeInOut(duration: 0.25), value: selected) // animateColorAsState
    }
}

struct OTSBAccentSwatch: View {
    var brush: AnyShapeStyle
    var selected: Bool
    var onClick: () -> Void = {}
    var body: some View {
        Button(action: onClick) {
            ZStack {
                Circle().fill(selected ? OTSBColor.onSurface : Color.clear) // ring
                Circle().fill(brush).frame(width: 40, height: 40)
            }
            .frame(width: 46, height: 46)
        }
        .buttonStyle(OTSBPressScaleStyle(pressedScale: 0.9)) // spring 550/0.7
        .animation(.easeInOut(duration: 0.25), value: selected)
    }
}

/* Indicador de página y botón principal */
struct OTSBOnboardingSkipButton: View {
    var label: String
    var visible: Bool
    var onClick: () -> Void = {}
    var body: some View {
        // AnimatedVisibility(visible, fadeIn 300, fadeOut 150) + TextButton
        if visible {
            Button(action: onClick) {
                Text(label)
                    .font(otsbPoppinsFont(14, .medium))
                    .foregroundStyle(OTSBColor.accent)
                    .padding(.horizontal, 12).padding(.vertical, 8)
            }
            .buttonStyle(.plain)
            .transition(.opacity)
        }
    }
}

struct OTSBPageIndicator: View {
    var count: Int
    var current: Int
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                let selected = index == current
                Capsule()
                    .fill(selected ? OTSBColor.accent
                          : OTSBColor.onSurfaceVariant.opacity(0.35))
                    .frame(width: selected ? 26 : 8, height: 8) // animateDpAsState spring 500/0.7
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: current)
    }
}

struct OTSBOnboardingPrimaryButton: View {
    var label: String
    var onClick: () -> Void = {}
    var body: some View {
        Button(action: onClick) {
            Text(label)
                .font(otsbPoppinsFont(16, .semibold)) // titleMedium SemiBold
                .foregroundStyle(.white) // onPrimary
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(OTSBColor.accent)
                .clipShape(RoundedRectangle(cornerRadius: 28))
        }
        .buttonStyle(OTSBPressScaleStyle(pressedScale: 0.96)) // spring 550/0.75
    }
}

/* Ilustraciones */
// All heroes: rememberInfiniteTransition -> TimelineView(.animation) + OTSBPhase;
// Canvas draw calls ported 1:1 (dp == pt here).

struct OTSBSonarHero: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            // sweep 0->1 tween 2_600 Linear Restart; breathe 0.94->1.04 tween 2_400 Reverse
            let sweep = OTSBPhase.restart(timeline.date, duration: 2.6)
            let breathe = 0.94 + 0.10 * OTSBPhase.eased(OTSBPhase.reverse(timeline.date, duration: 2.4))
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let maxRadius = min(size.width, size.height) / 2
                for ring in 0..<3 {
                    let progress = (sweep + Double(ring) / 3).truncatingRemainder(dividingBy: 1)
                    let radius = maxRadius * (0.34 + 0.66 * progress)
                    context.stroke(
                        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                               width: radius * 2, height: radius * 2)),
                        with: .color(OTSBColor.accent.opacity((1 - progress) * 0.5)),
                        lineWidth: 2)
                }
                let coreRadius = maxRadius * 0.30
                context.fill(
                    Path(ellipseIn: CGRect(x: center.x - coreRadius, y: center.y - coreRadius,
                                           width: coreRadius * 2, height: coreRadius * 2)),
                    with: .radialGradient(Gradient(colors: [OTSBColor.tertiary, OTSBColor.accent]),
                                          center: center, startRadius: 0,
                                          endRadius: coreRadius * 1.7))
                let bars = 4
                let barWidth = coreRadius * 0.20
                let spacing = coreRadius * 0.46
                let startX = center.x - CGFloat(bars - 1) * spacing / 2
                for i in 0..<bars {
                    let energy = abs(sin(sweep * 2 * .pi + Double(i) * 1.05))
                    let height = coreRadius * (0.5 + 0.85 * energy)
                    let rect = CGRect(x: startX + CGFloat(i) * spacing - barWidth / 2,
                                      y: center.y - height / 2, width: barWidth, height: height)
                    context.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2),
                                 with: .color(.white.opacity(0.94))) // onPrimary 0.94
                }
            }
            .frame(width: 210, height: 210)
            .scaleEffect(breathe)
        }
    }
}

struct OTSBLyricsHero: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            // progress 0->1 tween 3_100 FastOutSlowIn Restart
            let progress = OTSBPhase.eased(OTSBPhase.restart(timeline.date, duration: 3.1))
            Canvas { context, size in
                let rows = 3
                let rowHeight: CGFloat = 20
                let gap: CGFloat = 28
                let totalHeight = CGFloat(rows) * rowHeight + CGFloat(rows - 1) * gap
                let startY = (size.height - totalHeight) / 2
                let fractions: [CGFloat] = [0.66, 1, 0.5]
                for row in 0..<rows {
                    let rowWidth = size.width * fractions[row]
                    let left = (size.width - rowWidth) / 2
                    let top = startY + CGFloat(row) * (rowHeight + gap)
                    let isActive = row == 1
                    let rect = CGRect(x: left, y: top, width: rowWidth, height: rowHeight)
                    context.fill(Path(roundedRect: rect, cornerRadius: rowHeight / 2),
                                 with: .color(OTSBColor.onSurfaceVariant
                                    .opacity(isActive ? 0.20 : 0.12)))
                    if isActive { // clipRect(left, top, left+rowWidth*progress, top+rowHeight)
                        var clipped = context
                        clipped.clip(to: Path(CGRect(x: left, y: top,
                                                     width: rowWidth * progress, height: rowHeight)))
                        clipped.fill(Path(roundedRect: rect, cornerRadius: rowHeight / 2),
                                     with: .color(OTSBColor.accent))
                    }
                }
            }
            .frame(width: 224, height: 160)
        }
    }
}

struct OTSBCrossfadeHero: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            // mix 0->1 tween 3_400 FastOutSlowIn Reverse
            let mix = OTSBPhase.eased(OTSBPhase.reverse(timeline.date, duration: 3.4))
            Canvas { context, size in
                let middle = size.height / 2
                let amplitude = size.height * 0.36
                let steps = 96
                let outgoing = 1 - mix
                let incoming = mix
                var baseline = Path()
                baseline.move(to: CGPoint(x: 0, y: middle))
                baseline.addLine(to: CGPoint(x: size.width, y: middle))
                context.stroke(baseline,
                               with: .color(OTSBColor.outlineVariant.opacity(0.5)), lineWidth: 1)
                func wave(sign: Double, level: Double, phase: Double) -> Path {
                    var path = Path()
                    for step in 0...steps {
                        let fraction = Double(step) / Double(steps)
                        let x = fraction * size.width
                        let y = middle + sign * amplitude * level
                            * sin(fraction * 3 * .pi + phase)
                        if step == 0 { path.move(to: CGPoint(x: x, y: y)) }
                        else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    return path
                }
                context.stroke(wave(sign: -1, level: outgoing, phase: 0),
                               with: .color(OTSBColor.accent.opacity(0.28 + 0.72 * outgoing)),
                               style: StrokeStyle(lineWidth: 3, lineCap: .round))
                context.stroke(wave(sign: 1, level: incoming, phase: 0.6),
                               with: .color(OTSBColor.tertiary.opacity(0.28 + 0.72 * incoming)),
                               style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            .frame(width: 248, height: 150)
        }
    }
}

struct OTSBCanvasHero: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            // swing -1->1 tween 3_400 Reverse; sheen 0->1 tween 2_800 Linear Restart
            let swing = -1 + 2 * OTSBPhase.eased(OTSBPhase.reverse(timeline.date, duration: 3.4))
            let sheen = OTSBPhase.restart(timeline.date, duration: 2.8)
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let side = min(size.width, size.height) * 0.60
                let left = center.x - side / 2
                let top = center.y - side / 2
                let halo = side * 0.74
                context.fill(Path(ellipseIn: CGRect(x: center.x - halo, y: center.y - halo,
                                                    width: halo * 2, height: halo * 2)),
                             with: .color(OTSBColor.secondary.opacity(0.28)))
                let rect = CGRect(x: left, y: top, width: side, height: side)
                context.fill(Path(roundedRect: rect, cornerRadius: side * 0.24),
                             with: .linearGradient(
                                Gradient(colors: [OTSBColor.accent, OTSBColor.tertiary]),
                                startPoint: CGPoint(x: left, y: top),
                                endPoint: CGPoint(x: left + side, y: top + side)))
                // Barrido de luz sobre la portada
                var clipped = context
                clipped.clip(to: Path(rect))
                let bandWidth = side * 0.42
                let bandX = left - bandWidth + (side + bandWidth * 2) * sheen
                clipped.fill(Path(CGRect(x: bandX, y: top, width: bandWidth, height: side)),
                             with: .linearGradient(
                                Gradient(colors: [.clear, .white.opacity(0.28), .clear]),
                                startPoint: CGPoint(x: bandX, y: top),
                                endPoint: CGPoint(x: bandX + bandWidth, y: top + side)))
            }
            .frame(width: 206, height: 206)
            .rotationEffect(.degrees(swing * 4)) // rotationZ = swing * 4f
        }
    }
}

struct OTSBRecognitionHero: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            // ripple 0->1 tween 2_400 Restart; bob -1->1 tween 2_000 Reverse
            let ripple = OTSBPhase.eased(OTSBPhase.restart(timeline.date, duration: 2.4))
            let bob = -1 + 2 * OTSBPhase.eased(OTSBPhase.reverse(timeline.date, duration: 2.0))
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let unit = min(size.width, size.height)
                let micWidth = unit * 0.22
                let micHeight = unit * 0.34
                let micCenter = CGPoint(x: center.x - unit * 0.04, y: center.y - unit * 0.02)
                for ring in 0..<3 {
                    let progress = (ripple + Double(ring) / 3).truncatingRemainder(dividingBy: 1)
                    let radius = micWidth * (1.1 + 2.1 * progress)
                    context.stroke(
                        Path(ellipseIn: CGRect(x: micCenter.x - radius, y: micCenter.y - radius,
                                               width: radius * 2, height: radius * 2)),
                        with: .color(OTSBColor.accent.opacity((1 - progress) * 0.30)),
                        lineWidth: 2)
                }
                let micRect = CGRect(x: micCenter.x - micWidth / 2, y: micCenter.y - micHeight / 2,
                                     width: micWidth, height: micHeight)
                context.fill(Path(roundedRect: micRect, cornerRadius: micWidth / 2),
                             with: .linearGradient(
                                Gradient(colors: [OTSBColor.accent, OTSBColor.tertiary]),
                                startPoint: CGPoint(x: micCenter.x, y: micCenter.y - micHeight / 2),
                                endPoint: CGPoint(x: micCenter.x, y: micCenter.y + micHeight / 2)))
                let cradleRadius = micWidth * 0.78
                var cradle = Path() // drawArc start 10 sweep 160
                cradle.addArc(center: CGPoint(x: micCenter.x,
                                              y: micCenter.y - cradleRadius * 0.55 + cradleRadius),
                              radius: cradleRadius,
                              startAngle: .degrees(10), endAngle: .degrees(170), clockwise: false)
                context.stroke(cradle,
                               with: .color(OTSBColor.onSurfaceVariant.opacity(0.5)),
                               style: StrokeStyle(lineWidth: 3, lineCap: .round))
                // Nota musical flotante junto al micrófono
                let noteX = center.x + unit * 0.26
                let noteY = center.y - unit * 0.18 + bob * unit * 0.02
                let noteR = unit * 0.045
                context.fill(Path(ellipseIn: CGRect(x: noteX - noteR, y: noteY - noteR,
                                                    width: noteR * 2, height: noteR * 2)),
                             with: .color(OTSBColor.tertiary))
                var stem = Path()
                stem.move(to: CGPoint(x: noteX + noteR, y: noteY))
                stem.addLine(to: CGPoint(x: noteX + noteR, y: noteY - unit * 0.16))
                context.stroke(stem, with: .color(OTSBColor.tertiary),
                               style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            .frame(width: 206, height: 206)
        }
    }
}

struct OTSBOfflineHero: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            // progress 0.08->1 tween 2_600 FastOutSlowIn Restart
            let progress = 0.08 + 0.92 * OTSBPhase.eased(
                OTSBPhase.restart(timeline.date, duration: 2.6))
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let unit = min(size.width, size.height)
                let ringRadius = unit * 0.30
                let ringCenter = CGPoint(x: center.x, y: center.y - unit * 0.04)
                let ringStroke: CGFloat = 7
                context.stroke(
                    Path(ellipseIn: CGRect(x: ringCenter.x - ringRadius,
                                           y: ringCenter.y - ringRadius,
                                           width: ringRadius * 2, height: ringRadius * 2)),
                    with: .color(OTSBColor.onSurfaceVariant.opacity(0.16)),
                    lineWidth: ringStroke)
                var arc = Path() // drawArc start -90 sweep 360*progress
                arc.addArc(center: ringCenter, radius: ringRadius,
                           startAngle: .degrees(-90),
                           endAngle: .degrees(-90 + 360 * progress), clockwise: false)
                context.stroke(arc, with: .color(OTSBColor.accent),
                               style: StrokeStyle(lineWidth: ringStroke, lineCap: .round))
                let arrowTop = ringCenter.y - unit * 0.14
                let arrowBottom = ringCenter.y + unit * 0.09
                func line(_ from: CGPoint, _ to: CGPoint, _ color: Color) {
                    var path = Path()
                    path.move(to: from)
                    path.addLine(to: to)
                    context.stroke(path, with: .color(color),
                                   style: StrokeStyle(lineWidth: 5, lineCap: .round))
                }
                line(CGPoint(x: ringCenter.x, y: arrowTop),
                     CGPoint(x: ringCenter.x, y: arrowBottom), OTSBColor.accent)
                line(CGPoint(x: ringCenter.x - unit * 0.075, y: arrowBottom - unit * 0.075),
                     CGPoint(x: ringCenter.x, y: arrowBottom), OTSBColor.accent)
                line(CGPoint(x: ringCenter.x + unit * 0.075, y: arrowBottom - unit * 0.075),
                     CGPoint(x: ringCenter.x, y: arrowBottom), OTSBColor.accent)
                line(CGPoint(x: ringCenter.x - unit * 0.115, y: ringCenter.y + unit * 0.17),
                     CGPoint(x: ringCenter.x + unit * 0.115, y: ringCenter.y + unit * 0.17),
                     OTSBColor.tertiary)
            }
            .frame(width: 200, height: 200)
        }
    }
}

struct OTSBStatsHero: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            // grow 0.72->1 tween 2_800 FastOutSlowIn Reverse
            let grow = 0.72 + 0.28 * OTSBPhase.eased(
                OTSBPhase.reverse(timeline.date, duration: 2.8))
            Canvas { context, size in
                let bars = 6
                let gap = size.width * 0.045
                let barWidth = (size.width - gap * CGFloat(bars + 1)) / CGFloat(bars)
                let fractions: [CGFloat] = [0.42, 0.68, 0.52, 0.88, 0.62, 0.96]
                let baseline = size.height - 4
                var base = Path()
                base.move(to: CGPoint(x: 0, y: baseline))
                base.addLine(to: CGPoint(x: size.width, y: baseline))
                context.stroke(base,
                               with: .color(OTSBColor.onSurfaceVariant.opacity(0.25)),
                               style: StrokeStyle(lineWidth: 2, lineCap: .round))
                for i in 0..<bars {
                    let height = size.height * fractions[i] * grow
                    let left = gap + CGFloat(i) * (barWidth + gap)
                    let rect = CGRect(x: left, y: baseline - height,
                                      width: barWidth, height: height)
                    context.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2),
                                 with: .linearGradient(
                                    Gradient(colors: [OTSBColor.accent, OTSBColor.tertiary]),
                                    startPoint: CGPoint(x: left, y: baseline - height),
                                    endPoint: CGPoint(x: left, y: baseline)))
                }
            }
            .frame(width: 224, height: 168)
        }
    }
}

// MARK: - ScreensB Part 3: YearInMusicScreen.kt (3480 lines) -> SwiftUI, Batch 8A part 3
// OpenTune SONAR — Annual Sound Recap, MD3 Expressive (2026), Arturo254, GPL-3.0.
// Parent adds imports: SwiftUI / Foundation / Combine (none in this fragment, per task).
// Literal replica: page order/conditions, layout metrics (dp->pt 1:1), texts (values/opentune_strings.xml),
// stats logic (profile thresholds, clock buckets, minutes/hours, movie equivalent), animations
// (ripples, pulses, rotating sweep rings, confetti, staggered rows, animated counter, progress segments).
// Colors: accent #ED5564, bg #050507; Poppins via Font.custom. MaterialTheme dynamic colorScheme has no
// iOS equivalent -> seed colors are injected in OTSBSonarConfig (defaults below) and every palette role
// applies the exact Kotlin blend ratios against those seeds.
// iOS-impossible / replaced (captioned inline at each site): ComposeToImage view capture, Bitmap crop/fit,
// MediaStore gallery save (Pictures/OpenTune), WRITE_EXTERNAL_STORAGE permission, FileProvider ACTION_SEND,
// Toast, hiltViewModel/NavController/MenuState/LocalPlayerConnection, Coil allowHardware(false).
// All top-level types OTSB-prefixed; grep of project + /tmp fragments found no prior OTSB types.

private func otsbFontSmall(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    Font.custom("Poppins", size: size).weight(weight)
}

// MARK: - Shapes (Kotlin sonarCardShape / sonarThumbShape / sonarBadgeShape / sonarChipShape / stat boxes)
// Compose RoundedCornerShape(topStart, topEnd, bottomEnd, bottomStart) -> UnevenRoundedRectangle (iOS 17).
private func otsbShape(tl: CGFloat, tr: CGFloat, br: CGFloat, bl: CGFloat) -> UnevenRoundedRectangle {
    UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
        topLeading: tl, bottomLeading: bl, bottomTrailing: br, topTrailing: tr))
}
private var otsbCardShape: UnevenRoundedRectangle { otsbShape(tl: 32, tr: 10, br: 32, bl: 32) }
private var otsbThumbShape: UnevenRoundedRectangle { otsbShape(tl: 22, tr: 10, br: 22, bl: 10) }
private var otsbBadgeShape: UnevenRoundedRectangle { otsbShape(tl: 18, tr: 6, br: 18, bl: 6) }
private var otsbChipShape: UnevenRoundedRectangle { otsbShape(tl: 16, tr: 6, br: 16, bl: 6) }
private var otsbStatBoxLeft: UnevenRoundedRectangle { otsbShape(tl: 28, tr: 10, br: 10, bl: 28) }
private var otsbStatBoxRight: UnevenRoundedRectangle { otsbShape(tl: 10, tr: 28, br: 28, bl: 10) }

// MARK: - Color.blend (Kotlin lines 196-201) in RGB space (no UIKit dependency)
struct OTSBRGB: Equatable, Hashable {
    var r: Double; var g: Double; var b: Double; var a: Double = 1
    init(_ hex: UInt, a: Double = 1) {
        r = Double((hex >> 16) & 0xFF) / 255; g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255; self.a = a
    }
    init(r: Double, g: Double, b: Double, a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }
    /// Kotlin: channel * (1-ratio) + other.channel * ratio, coerced 0...1 (alpha included).
    func blend(_ other: OTSBRGB, _ ratio: Double) -> OTSBRGB {
        func mix(_ x: Double, _ y: Double) -> Double { min(max(x * (1 - ratio) + y * ratio, 0), 1) }
        return OTSBRGB(r: mix(r, other.r), g: mix(g, other.g), b: mix(b, other.b), a: mix(a, other.a))
    }
    func opacity(_ alpha: Double) -> OTSBRGB { OTSBRGB(r: r, g: g, b: b, a: alpha) } // Color.copy(alpha:)
    var color: Color { Color(red: r, green: g, blue: b, opacity: a) }
    static let white = OTSBRGB(0xFFFFFF); static let black = OTSBRGB(0x000000)
    static let clear = OTSBRGB(r: 0, g: 0, b: 0, a: 0)
}

// MARK: - SonarPalette / SonarPaletteRole / rememberSonarPalette (Kotlin lines 203-316)
enum OTSBSonarPaletteRole { case welcome, time, songs, spotlight, artist, schedule, albums, collage, profile, report }

struct OTSBSonarPalette: Equatable {
    var surfaceBase: OTSBRGB; var surfaceGlow: OTSBRGB; var accent: OTSBRGB; var onAccent: OTSBRGB
    var textPrimary: OTSBRGB; var textSecondary: OTSBRGB; var border: OTSBRGB
}

/// MaterialTheme.colorScheme seeds. iOS-impossible: Android dynamic/MD3 scheme; parent injects real theme
/// colors here. Defaults anchor on the app accent #ED5564 / bg #050507 with MD3-dark-like companions.
struct OTSBSonarSeeds: Equatable {
    var primary = OTSBRGB(0xED5564); var onPrimary = OTSBRGB.white
    var secondary = OTSBRGB(0xE2BDC2); var onSecondary = OTSBRGB(0x44292D)
    var secondaryContainer = OTSBRGB(0x5D3F43)
    var tertiary = OTSBRGB(0xE6C08D); var onTertiary = OTSBRGB(0x442B05)
    var tertiaryContainer = OTSBRGB(0x5D4119)
    var error = OTSBRGB(0xFFB4AB); var onError = OTSBRGB(0x690005)
    var surface = OTSBRGB(0x050507)
    var surfaceContainer = OTSBRGB(0x1F1A1B)          // year-picker chip container
    var surfaceAtElevation6 = OTSBRGB(0x241E1F)       // surfaceColorAtElevation(6.dp)
    var outlineVariant = OTSBRGB(0x524345)
    var onSurfaceVariant = OTSBRGB(0xD8C2C4)
    init() {}
}

/// rememberSonarPalette(role): every blend ratio copied verbatim from Kotlin.
func otsbSonarPalette(_ role: OTSBSonarPaletteRole, seeds s: OTSBSonarSeeds) -> OTSBSonarPalette {
    let white = OTSBRGB.white, black = OTSBRGB.black
    switch role {
    case .welcome: return .init(surfaceBase: s.primary.blend(black, 0.72),
        surfaceGlow: s.primary.blend(s.tertiary, 0.3), accent: s.primary, onAccent: s.onPrimary,
        textPrimary: white, textSecondary: white.opacity(0.7), border: white.opacity(0.14))
    case .time: return .init(surfaceBase: s.tertiary.blend(black, 0.74),
        surfaceGlow: s.tertiaryContainer.blend(s.tertiary, 0.35), accent: s.tertiary, onAccent: s.onTertiary,
        textPrimary: white, textSecondary: white.opacity(0.7), border: white.opacity(0.14))
    case .songs: return .init(surfaceBase: s.secondary.blend(black, 0.74),
        surfaceGlow: s.secondary.blend(s.primary, 0.25), accent: s.secondary, onAccent: s.onSecondary,
        textPrimary: white, textSecondary: white.opacity(0.72), border: white.opacity(0.14))
    case .spotlight: return .init(surfaceBase: s.secondary.blend(black, 0.55),
        surfaceGlow: s.error.blend(s.secondary, 0.4), accent: s.error, onAccent: s.onError,
        textPrimary: white, textSecondary: white.opacity(0.72), border: white.opacity(0.16))
    case .artist: return .init(surfaceBase: s.tertiary.blend(black, 0.7),
        surfaceGlow: s.tertiary.blend(s.primary, 0.35), accent: s.primary, onAccent: s.onPrimary,
        textPrimary: white, textSecondary: white.opacity(0.72), border: white.opacity(0.14))
    case .schedule: return .init(surfaceBase: s.tertiary.blend(s.error, 0.18).blend(black, 0.74),
        surfaceGlow: s.tertiaryContainer.blend(s.error, 0.25), accent: s.error.blend(s.tertiary, 0.35),
        onAccent: s.onError, textPrimary: white, textSecondary: white.opacity(0.72), border: white.opacity(0.14))
    case .albums: return .init(surfaceBase: s.error.blend(black, 0.68),
        surfaceGlow: s.secondaryContainer.blend(s.error, 0.4), accent: s.error.blend(s.tertiary, 0.2),
        onAccent: s.onError, textPrimary: white, textSecondary: white.opacity(0.7), border: white.opacity(0.14))
    case .collage: return .init(surfaceBase: s.secondary.blend(s.error, 0.22).blend(black, 0.72),
        surfaceGlow: s.secondary.blend(s.primary, 0.35), accent: s.primary.blend(s.secondary, 0.4),
        onAccent: s.onPrimary, textPrimary: white, textSecondary: white.opacity(0.72), border: white.opacity(0.14))
    case .profile: return .init(surfaceBase: s.secondary.blend(s.tertiary, 0.35).blend(black, 0.74),
        surfaceGlow: s.secondary.blend(s.tertiary, 0.5), accent: s.tertiary, onAccent: s.onTertiary,
        textPrimary: white, textSecondary: white.opacity(0.72), border: white.opacity(0.14))
    case .report: return .init(surfaceBase: s.surface.blend(s.primary, 0.15).blend(black, 0.72),
        surfaceGlow: s.primary.blend(s.tertiary, 0.45), accent: s.primary, onAccent: s.onPrimary,
        textPrimary: white, textSecondary: white.opacity(0.7), border: white.opacity(0.14))
    }
}

// MARK: - Data (db.entities SongWithStats / Artist / Album flattened; sample-free empty defaults)
struct OTSBSongWithStats: Identifiable, Equatable {
    var id: String; var title: String; var thumbnailURL: URL? = nil
    var songCountListened: Int = 0; var timeListened: Int64? = nil
}
struct OTSBArtistStat: Identifiable, Equatable {
    var id: String; var name: String; var thumbnailURL: URL? = nil
    var songCount: Int = 0; var timeListened: Int? = nil // Artist.timeListened: Int? (ms)
}
struct OTSBAlbumStat: Identifiable, Equatable {
    var id: String; var title: String; var thumbnailURL: URL? = nil
    var artistNames: [String] = []; var songCountListened: Int? = 0; var timeListened: Int64? = 0
}

// MARK: - SonarProfile + computeSonarProfile (Kotlin lines 318-368, verbatim texts/seeds/thresholds)
struct OTSBSonarProfile: Equatable {
    var emoji: String; var title: String; var description: String; var accentSeed: OTSBRGB
    static let devoted = OTSBSonarProfile(emoji: "🎯", title: "Loyal Signal",
        description: "When a song resonates, you play it until it becomes part of you. Your top repeat is your anchor — nothing else comes close.",
        accentSeed: OTSBRGB(0x1DB954))
    static let explorer = OTSBSonarProfile(emoji: "🧭", title: "Frequency Explorer",
        description: "Your SONAR never stays still. You ping every genre, every mood, every corner of the map — and you always come back with treasures.",
        accentSeed: OTSBRGB(0x8A1FFF))
    static let audiophile = OTSBSonarProfile(emoji: "🎧", title: "Deep Listener",
        description: "Hours disappear in the wave field. Music is never background — it's the frequency you tune your life to.",
        accentSeed: OTSBRGB(0x00CFFF))
    static let casual = OTSBSonarProfile(emoji: "🌊", title: "Smooth Frequency",
        description: "Sound just flows with your day. SONAR picks up a clean, steady signal — everything in perfect, easy balance.",
        accentSeed: OTSBRGB(0xB3FF6E))
}
func otsbComputeSonarProfile(topSongs: [OTSBSongWithStats], totalPlayed: Int64, totalTimeMs: Int64) -> OTSBSonarProfile {
    if topSongs.isEmpty { return .casual }
    let topRatio = Float(topSongs[0].songCountListened) / Float(max(totalPlayed, 1))
    let hoursListened = totalTimeMs / 3_600_000
    if topRatio >= 0.25 { return .devoted }
    if hoursListened >= 50 { return .audiophile }
    if topSongs.count >= 5 { return .explorer }
    return .casual
}

// MARK: - SonarPage (Kotlin lines 370-373) + pageRoleOf (782-793)
enum OTSBSonarPage: CaseIterable { case welcome, minutes, topSongsList, songSpotlight, artistSpotlight,
    listeningClock, topAlbumsList, albumCollage, profile, report
    var role: OTSBSonarPaletteRole {
        switch self {
        case .welcome: return .welcome; case .minutes: return .time; case .topSongsList: return .songs
        case .songSpotlight: return .spotlight; case .artistSpotlight: return .artist
        case .listeningClock: return .schedule; case .topAlbumsList: return .albums
        case .albumCollage: return .collage; case .profile: return .profile; case .report: return .report
        }
    }
}

// MARK: - Strings (res/values/opentune_strings.xml; app_name + plurals n_time verbatim)
enum OTSBStrings {
    static let appName = "OpenTune"; static let sonar = "SONAR"
    static let yearInMusic = "OpenTune SONAR"; static let totalListeningTime = "Total Listening Time"
    static let shareSummary = "Share SONAR"; static let noListeningData = "No listening data for this year"
    static let tagline = "Your year in sound waves"; static let scanDepth = "Scan depth"
    static let topSignal = "Strongest signal"; static let personality = "Your SONAR profile"
    static func summary(_ year: Int) -> String { "SONAR report \(year)" }
    static let share = "Share report"; static let selectYear = "Select SONAR year"
    static let swipe = "Tap sides or swipe to continue"; static let totalPlays = "Signals received"
    static let welcomeLine1 = "Every signal you streamed. Every frequency you loved. Every artist you pinged."
    static let welcomeLine2 = "SONAR maps the complete wave field of your year. Swipe → to start the scan."
    static let detected = "SONAR detected"; static let ofMusicScanned = "of music scanned this year"
    static func moviesEquivalent(_ n: Int64) -> String {
        "That's like watching \(n) full movies back-to-back in signal time." }
    static let topFrequencies = "Top Frequencies"; static let topSignals = "Top 5 Signals"
    static let holdSong = "Hold card to see song options"; static let number1Transmitter = "#1 TRANSMITTER"
    static let holdArtist = "Hold card to see artist options"; static let topFormats = "Top Formats"
    static let anthem = "SONAR Anthem"; static let yourReport = "Your SONAR\nreport."
    static let highlights = "Highlights"; static let albumCollage = "Album Universe"
    static let albumCollageSub = "Every spin you lived. Stitched together."
    static let listeningClock = "Signal Schedule"
    static let listeningClockSub = "When did SONAR receive the most pings?"
    static let morning = "Morning"; static let afternoon = "Afternoon"
    static let evening = "Evening"; static let night = "Night"
    static let peakEarly = "Early bird"; static let peakDay = "Day listener"
    static let peakSunset = "Sunset dweller"; static let peakNight = "Night owl"
    static let savedGallery = "Snapshot saved to Pictures/OpenTune"
    static let shareFailed = "Failed to save snapshot"
    static func nTime(_ n: Int) -> String { n == 1 ? "\(n) time" : "\(n) times" } // plurals n_time
}

/// utils/StringUtils.makeTimeString verbatim (incl. epoch-millis heuristic).
func otsbMakeTimeString(_ duration: Int64?) -> String {
    guard let duration, duration >= 0 else { return "" }
    if duration > 1_000_000_000_000 {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f.string(from: Date(timeIntervalSince1970: Double(duration) / 1000))
    }
    var sec = duration / 1000
    let day = sec / 86400; sec %= 86400
    let hour = sec / 3600; sec %= 3600
    let minute = sec / 60; sec %= 60
    if day > 0 { return "\(day)d \(hour)h \(minute)m \(sec)s" }
    if hour > 0 { return "\(hour)h \(minute)m \(sec)s" }
    return String(format: "%d:%02d", minute, sec) // minute>0 and else branches are identical in Kotlin
}

// MARK: - Injected config (YearInMusicViewModel flows + nav/menu/player deps as closures)
struct OTSBSonarConfig {
    var availableYears: [Int] = []
    var selectedYear: Int = Calendar.current.component(.year, from: Date())
    var topSongsStats: [OTSBSongWithStats] = []
    var topSongs: [OTSBSongWithStats] = []        // Song entities (menu target; same flattened shape)
    var topArtists: [OTSBArtistStat] = []
    var topAlbums: [OTSBAlbumStat] = []
    var totalListeningTime: Int64 = 0             // ms
    var totalSongsPlayed: Int64 = 0
    var seeds = OTSBSonarSeeds()
    var onBack: () -> Void = {}                   // navController.navigateUp
    var onBackToMain: () -> Void = {}             // navController.backToMain (long-press back)
    var onSelectYear: (Int) -> Void = { _ in }    // viewModel.selectedYear.value = y
    var onSongLongClick: (OTSBSongWithStats) -> Void = { _ in }   // menuState.show { SongMenu }
    var onArtistLongClick: (OTSBArtistStat) -> Void = { _ in }    // menuState.show { ArtistMenu }
    /// Share tap after capture-mode settles. iOS-impossible: ComposeToImage/Bitmap/MediaStore/FileProvider
    /// pipeline; parent renders OTSBReportSonarPage via ImageRenderer and presents the share sheet,
    /// returning true if saved/shared (drives savedGallery/shareFailed toast text). nil = text ShareLink.
    var onShare: (() async -> Bool)? = nil
    init() {}
}

// MARK: - Shared primitives (MD3 chips/cards, Coil AsyncImage, infinite transitions)
// rememberSafeImageRequest: Coil ImageRequest allowHardware(false) (software bitmap for capture).
// iOS-impossible/irrelevant: AsyncImage has no hardware-bitmap flag; plain URL load is the equivalent.
struct OTSBAsyncImage: View {
    var url: URL?; var placeholder: OTSBRGB
    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image): image.resizable().scaledToFill() // ContentScale.Crop
            default:
                ZStack { placeholder.color
                    Image(systemName: "music.note").foregroundStyle(Color.white.opacity(0.5)) }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
    }
}

/// SuggestionChip / AssistChip / ElevatedAssistChip replica (height, capsule or badge/chip shape).
struct OTSBChip: View {
    var text: String; var systemImage: String? = nil; var emoji: String? = nil
    var container: OTSBRGB; var label: OTSBRGB; var icon: OTSBRGB? = nil
    var shape: UnevenRoundedRectangle? = nil // nil = CircleShape capsule
    var height: CGFloat = 28; var fontSize: CGFloat = 10; var weight: Font.Weight = .heavy
    var tracking: CGFloat = 1.2; var border: OTSBRGB? = nil
    private var chipShape: AnyShape { shape.map { AnyShape($0) } ?? AnyShape(Capsule()) }
    var body: some View {
        HStack(spacing: 6) {
            if let emoji { Text(emoji).font(.system(size: 12)) }
            if let systemImage {
                Image(systemName: systemImage).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle((icon ?? label).color)
            }
            Text(text).font(otsbFontSmall(fontSize, weight)).tracking(tracking)
                .foregroundStyle(label.color).lineLimit(1)
        }
        .padding(.horizontal, 12).frame(height: height)
        .background(container.color, in: chipShape)
        .overlay { if let border { chipShape.stroke(border.color, lineWidth: 1) } }
    }
}

/// rememberAnimatedLong (Kotlin 3453-3467): 0 -> target, FastOutSlowIn, 16ms steps.
/// FastOutSlowInEasing cubic-bezier(0.4,0,0.2,1) approximated by the standard easeInOut curve fit below.
struct OTSBAnimatedLongText: View {
    var target: Int64; var durationMs: Int = 1400
    var fontSize: CGFloat; var color: OTSBRGB; var shadow: OTSBRGB
    @State private var current: Int64 = 0
    var body: some View {
        Text("\(current)").font(otsbFontSmall(fontSize, .black)).tracking(-3.5)
            .foregroundStyle(color.color)
            .shadow(color: shadow.color, radius: 22 / 2, x: 0, y: 6) // Shadow blur 22, offset (0,6)
            .task(id: target) {
                let start = Date()
                while true {
                    let elapsed = min(Date().timeIntervalSince(start) * 1000, Double(durationMs))
                    let p = elapsed / Double(durationMs)
                    let eased = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
                    current = Int64(Double(target) * eased)
                    if elapsed >= Double(durationMs) { break }
                    try? await Task.sleep(nanoseconds: 16_000_000)
                    if Task.isCancelled { break }
                }
            }
    }
}

/// infiniteRepeatable(tween(d, FastOutSlowIn), RepeatMode.Reverse) scale pulse.
private struct OTSBPulse: ViewModifier {
    var from: CGFloat; var to: CGFloat; var duration: Double
    @State private var on = false
    func body(content: Content) -> some View {
        content.scaleEffect(on ? to : from)
            .onAppear { withAnimation(.easeInOut(duration: duration).repeatForever(autoreverses: true)) { on = true } }
    }
}
private extension View {
    func otsbPulse(from: CGFloat, to: CGFloat, duration: Double) -> some View {
        modifier(OTSBPulse(from: from, to: to, duration: duration)) }
}

// MARK: - Main screen: YearInMusicScreen (Kotlin lines 382-780)
// LocalPlayerConnection ?: return -> parent only presents this screen with a player; no-op here.
struct OTSBYearInMusicScreen: View {
    var config: OTSBSonarConfig
    @State private var selectedYear: Int
    @State private var currentPage = 0
    @State private var isGeneratingImage = false
    @State private var isShareCaptureMode = false
    @State private var isYearPickerOpen = false
    @State private var toast: String? = nil       // Toast -> transient banner (iOS has no Toast)
    @State private var hapticTick = 0             // HapticFeedbackType.LongPress
    @State private var shareTextPresented = false
    init(config: OTSBSonarConfig = OTSBSonarConfig()) {
        self.config = config; _selectedYear = State(initialValue: config.selectedYear)
    }
    /// pages remember(...) buildList verbatim.
    private var pages: [OTSBSonarPage] {
        var list: [OTSBSonarPage] = [.welcome]
        if config.totalListeningTime > 0 || config.totalSongsPlayed > 0 { list.append(.minutes) }
        if !config.topSongsStats.isEmpty { list += [.topSongsList, .songSpotlight] }
        if !config.topArtists.isEmpty { list.append(.artistSpotlight) }
        if config.totalSongsPlayed > 0 { list.append(.listeningClock) }
        if !config.topAlbums.isEmpty { list += [.topAlbumsList, .albumCollage] }
        if !config.topSongsStats.isEmpty { list.append(.profile) }
        list.append(.report)
        return list
    }
    private var isLastPage: Bool { currentPage == pages.count - 1 }
    private var hasData: Bool {
        !config.topSongsStats.isEmpty || !config.topArtists.isEmpty || !config.topAlbums.isEmpty }
    private var basePalette: OTSBSonarPalette {
        otsbSonarPalette(pages.indices.contains(currentPage) ? pages[currentPage].role : .welcome,
                         seeds: config.seeds) }
    // shareArgb = surface.blend(primary,0.2).blend(black,0.75): capture background, kept for parent renderer.
    private var shareBackground: OTSBRGB {
        config.seeds.surface.blend(config.seeds.primary, 0.2).blend(.black, 0.75) }

    var body: some View {
        ZStack {
            // animateColorAsState(spring stiffness 180, damping 0.9) on surfaceBase.
            basePalette.surfaceBase.color.ignoresSafeArea()
                .animation(.spring(response: 0.55, dampingFraction: 0.9), value: basePalette.surfaceBase)
            otsbRippleCanvas(glow: basePalette.surfaceGlow)
            // HorizontalPager(beyondViewportPageCount=1, userScrollEnabled=!capture) -> TabView .page.
            TabView(selection: $currentPage) {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                    OTSBSonarPageContent(page: page, year: selectedYear, config: config,
                                         onLongPress: { hapticTick += 1 })
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .disabled(isShareCaptureMode)
            if !isShareCaptureMode { tapZones; topChrome }
            if !isShareCaptureMode && isLastPage && hasData { shareFab }
            if let toast {
                VStack { Spacer()
                    Text(toast).font(otsbFontSmall(14, .medium)).foregroundStyle(Color.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color.black.opacity(0.8), in: Capsule()).padding(.bottom, 110)
                }.transition(.opacity).zIndex(5)
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTick)
        .onChange(of: pages.count) { _, n in if currentPage >= n { currentPage = max(n - 1, 0) } }
        .onChange(of: isShareCaptureMode) { _, capture in // LaunchedEffect: scroll to Report for capture
            if capture { currentPage = pages.count - 1 } }
        .sheet(isPresented: $isYearPickerOpen) {
            if !isShareCaptureMode {
                OTSBSonarYearPickerSheet(availableYears: config.availableYears, selectedYear: selectedYear,
                    seeds: config.seeds,
                    onSelectYear: { y in selectedYear = y; config.onSelectYear(y); isYearPickerOpen = false },
                    onDismiss: { isYearPickerOpen = false })
            }
        }
        .sheet(isPresented: $shareTextPresented) {
            // Fallback when parent supplies no image renderer: text summary share (see onShare caption).
            VStack(spacing: 16) {
                Text(OTSBStrings.shareSummary).font(otsbFontSmall(20, .heavy))
                ShareLink(item: shareSummaryText) {
                    Label(OTSBStrings.share, systemImage: "square.and.arrow.up")
                        .font(otsbFontSmall(16, .bold)) }
            }.padding(24).presentationDetents([.height(180)])
        }
    }
    private var shareSummaryText: String {
        "\(OTSBStrings.yearInMusic) · \(selectedYear)\n\(OTSBStrings.totalListeningTime): "
        + "\(otsbMakeTimeString(config.totalListeningTime))\n\(OTSBStrings.totalPlays): \(config.totalSongsPlayed)"
    }
    /// Background SONAR wave canvas: 4 ripple rings, 9s linear phase, center (0.5w, 0.35h), maxR 0.85w.
    private func otsbRippleCanvas(glow: OTSBRGB) -> some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                let phase = timeline.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: 9) / 9
                let cx = size.width * 0.5, cy = size.height * 0.35, maxR = size.width * 0.85
                for layer in 0..<4 {
                    let t = (phase + Double(layer) * 0.25).truncatingRemainder(dividingBy: 1)
                    let r = (1 - t) * maxR, alpha = (1 - t) * 0.18
                    ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                               with: .color(glow.opacity(alpha).color),
                               style: StrokeStyle(lineWidth: 3 + CGFloat(layer), lineCap: .round))
                }
                let gr = maxR * 0.65
                ctx.fill(Path(ellipseIn: CGRect(x: cx - gr, y: cy - gr, width: gr * 2, height: gr * 2)),
                         with: .radialGradient(Gradient(colors: [glow.opacity(0.55).color,
                             glow.opacity(0.08).color, Color.clear]),
                             center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: gr))
            }
        }.ignoresSafeArea().allowsHitTesting(false)
    }
    /// Tap zones: Row padding top 110 / bottom 108, weights 0.28 back / 0.72 forward, detectTapGestures.
    private var tapZones: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                Color.clear.frame(width: geo.size.width * 0.28)
                    .contentShape(Rectangle())
                    .simultaneousGesture(TapGesture().onEnded {
                        if currentPage > 0 { withAnimation { currentPage -= 1 } } })
                Color.clear.frame(width: geo.size.width * 0.72)
                    .contentShape(Rectangle())
                    .simultaneousGesture(TapGesture().onEnded {
                        if currentPage < pages.count - 1 { withAnimation { currentPage += 1 } } })
            }.padding(.top, 110).padding(.bottom, 108)
        }.zIndex(2)
    }
    /// Top chrome: progress segments + back (tap navigateUp / long-press backToMain) + titles + year chip.
    private var topChrome: some View {
        VStack(spacing: 4) {
            OTSBSonarProgressBar(totalPages: pages.count, currentPage: currentPage, palette: basePalette)
                .padding(.horizontal, 14)
            HStack(spacing: 0) {
                Button { config.onBack() } label: {
                    Image(systemName: "arrow.left").font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(basePalette.textPrimary.color)
                        .frame(width: 40, height: 40)
                        .background(basePalette.border.color, in: Circle())
                }
                .simultaneousGesture(LongPressGesture().onEnded { _ in config.onBackToMain() })
                Spacer()
                VStack(spacing: 0) {
                    Text(OTSBStrings.appName.uppercased()).font(otsbFontSmall(11, .bold)).tracking(1.5)
                        .foregroundStyle(basePalette.textSecondary.color)
                    Text(OTSBStrings.sonar).font(otsbFontSmall(14, .heavy)).tracking(1.4)
                        .foregroundStyle(basePalette.textPrimary.color)
                }
                Spacer()
                OTSBSonarYearChip(year: selectedYear, palette: basePalette) { isYearPickerOpen = true }
            }.padding(.horizontal, 6)
            Spacer()
        }.padding(.top, 6).zIndex(3)
    }
    private var shareFab: some View {
        VStack { Spacer(); HStack { Spacer()
            OTSBSonarShareFab(isGenerating: isGeneratingImage,
                              palette: otsbSonarPalette(.report, seeds: config.seeds)) { startShare() }
        } }.padding(24).zIndex(4)
    }
    /// Share pipeline (Kotlin 614-760). iOS-impossible steps replaced: WRITE_EXTERNAL_STORAGE check
    /// (Android <=Q), delay/invalidate/awaitNextPreDraw, ComposeToImage.captureViewBitmap + captureViewDirect
    /// fallback, bounds crop, fitBitmap 1080x1920, cache PNG + FileProvider ACTION_SEND chooser, and
    /// saveBitmapToGallery MediaStore Pictures/OpenTune. Kept: capture mode hides chrome + jumps to Report,
    /// settle delays (250+150ms), generating state, saved/failed toast texts, Spanish error toasts.
    /// Parent's onShare renders OTSBReportSonarPage (ImageRenderer, shareBackground) + share sheet.
    private func startShare() {
        guard !isGeneratingImage else { return }
        hapticTick += 1; isGeneratingImage = true
        Task { @MainActor in
            defer { isShareCaptureMode = false; isGeneratingImage = false }
            isShareCaptureMode = true
            try? await Task.sleep(nanoseconds: 250_000_000)
            try? await Task.sleep(nanoseconds: 150_000_000)
            if let onShare = config.onShare {
                let saved = await onShare()
                showToast(saved ? OTSBStrings.savedGallery : OTSBStrings.shareFailed)
            } else {
                shareTextPresented = true
            }
        }
    }
    private func showToast(_ text: String) {
        withAnimation { toast = text }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            withAnimation { toast = nil }
        }
    }
}

// MARK: - SonarPageContent router (Kotlin lines 895-998)
struct OTSBSonarPageContent: View {
    var page: OTSBSonarPage; var year: Int; var config: OTSBSonarConfig
    var onLongPress: () -> Void = {}
    var body: some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    @ViewBuilder private var content: some View {
        switch page {
        case .welcome: OTSBWelcomeSonarPage(year: year, seeds: config.seeds)
        case .minutes: OTSBMinutesSonarPage(totalListeningTimeMs: config.totalListeningTime,
                                            totalSongsPlayed: config.totalSongsPlayed, seeds: config.seeds)
        case .topSongsList: OTSBTopSongsSonarPage(songs: config.topSongsStats, seeds: config.seeds)
        case .songSpotlight: OTSBSongSpotlightSonarPage(song: config.topSongsStats.first, seeds: config.seeds) {
            if let entity = config.topSongs.first { onLongPress(); config.onSongLongClick(entity) } }
        case .artistSpotlight: OTSBArtistSpotlightSonarPage(artist: config.topArtists.first, seeds: config.seeds) {
            if let artist = config.topArtists.first { onLongPress(); config.onArtistLongClick(artist) } }
        case .listeningClock: OTSBListeningClockSonarPage(totalSongsPlayed: config.totalSongsPlayed,
                                                          seeds: config.seeds)
        case .topAlbumsList: OTSBTopAlbumsSonarPage(albums: config.topAlbums, seeds: config.seeds)
        case .albumCollage: OTSBAlbumCollageSonarPage(albums: config.topAlbums, seeds: config.seeds)
        case .profile: OTSBProfileSonarPage(
            profile: otsbComputeSonarProfile(topSongs: config.topSongsStats,
                totalPlayed: config.totalSongsPlayed, totalTimeMs: config.totalListeningTime),
            topSong: config.topSongsStats.first, seeds: config.seeds)
        case .report: OTSBReportSonarPage(year: year, totalListeningTime: config.totalListeningTime,
            totalSongsPlayed: config.totalSongsPlayed, topSong: config.topSongsStats.first,
            topArtist: config.topArtists.first, topAlbum: config.topAlbums.first, seeds: config.seeds)
        }
    }
}

// MARK: - 1. WelcomeSonarPage (Kotlin 1000-1174)
struct OTSBWelcomeSonarPage: View {
    var year: Int; var seeds: OTSBSonarSeeds
    private var palette: OTSBSonarPalette { otsbSonarPalette(.welcome, seeds: seeds) }
    var body: some View {
        let accent = palette.accent
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            OTSBChip(text: OTSBStrings.tagline.uppercased(), systemImage: "waveform",
                     container: accent.opacity(0.12), label: accent)
            Spacer().frame(height: 12)
            Text(OTSBStrings.sonar).font(otsbFontSmall(84, .black)).tracking(-3.5)
                .foregroundStyle(palette.textPrimary.color)
                .shadow(color: accent.opacity(0.45).color, radius: 9, x: 0, y: 6)
            Spacer().frame(height: 10)
            // Year badge: pulse 0.94<->1.06 / 2000ms reverse, linearGradient(accent, surfaceGlow).
            HStack(spacing: 10) {
                Text("\(year)").font(otsbFontSmall(28, .black)).foregroundStyle(palette.textPrimary.color)
                Text(OTSBStrings.scanDepth.uppercased()).font(otsbFontSmall(10, .black)).tracking(1.1)
                    .foregroundStyle(palette.textSecondary.color)
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
            .background(LinearGradient(colors: [accent.color, palette.surfaceGlow.color],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: otsbCardShape)
            .overlay(otsbCardShape.stroke(palette.border.color, lineWidth: 1))
            .otsbPulse(from: 0.94, to: 1.06, duration: 2)
            Spacer().frame(height: 36)
            VStack(alignment: .leading, spacing: 10) {
                Text(OTSBStrings.welcomeLine1).font(otsbFontSmall(16, .heavy)).lineSpacing(26 - 16)
                    .foregroundStyle(palette.textPrimary.color)
                Text(OTSBStrings.welcomeLine2).font(otsbFontSmall(16, .medium)).lineSpacing(24 - 16)
                    .foregroundStyle(palette.textSecondary.color)
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.border.color, in: otsbCardShape)
            .overlay(otsbCardShape.stroke(palette.border.color, lineWidth: 1))
            Spacer().frame(height: 40)
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { i in OTSBWelcomeDot(accent: accent, index: i) }
                Spacer().frame(width: 4)
                Text(OTSBStrings.swipe).font(otsbFontSmall(12, .semibold))
                    .foregroundStyle(palette.textSecondary.color)
            }
            Spacer()
        }.padding(.horizontal, 28)
    }
}
/// repeat(3) dots: alpha 0.2<->0.9, tween 600 delay index*200, reverse.
private struct OTSBWelcomeDot: View {
    var accent: OTSBRGB; var index: Int
    @State private var on = false
    var body: some View {
        Circle().fill(accent.opacity(on ? 0.9 : 0.2).color).frame(width: 7, height: 7)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.6).delay(Double(index) * 0.2)
                    .repeatForever(autoreverses: true)) { on = true } }
    }
}

// MARK: - 2. MinutesSonarPage (Kotlin 1176-1348)
struct OTSBMinutesSonarPage: View {
    var totalListeningTimeMs: Int64; var totalSongsPlayed: Int64; var seeds: OTSBSonarSeeds
    private var palette: OTSBSonarPalette { otsbSonarPalette(.time, seeds: seeds) }
    var body: some View {
        let accent = palette.accent
        let totalMinutes = totalListeningTimeMs / 60_000
        let totalHours = totalMinutes / 60
        let displayValue = totalHours > 0 ? totalHours : totalMinutes
        let displayLabel = totalHours > 0 ? "hours" : "minutes" // hardcoded in Kotlin
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            OTSBChip(text: OTSBStrings.scanDepth.uppercased(), systemImage: "headphones",
                     container: accent.opacity(0.16), label: accent, shape: otsbBadgeShape)
            Spacer().frame(height: 30)
            Text(OTSBStrings.detected).font(otsbFontSmall(24, .light))
                .foregroundStyle(palette.textSecondary.color)
            Spacer().frame(height: 6)
            OTSBAnimatedLongText(target: displayValue, durationMs: 1800, fontSize: 96,
                                 color: palette.textPrimary, shadow: accent.opacity(0.55))
            Text(displayLabel).font(otsbFontSmall(32, .heavy)).tracking(0.8).foregroundStyle(accent.color)
            Text(OTSBStrings.ofMusicScanned).font(otsbFontSmall(24, .light))
                .foregroundStyle(palette.textSecondary.color)
            Spacer().frame(height: 32)
            if totalHours > 0 {
                let movieCount = totalHours / 2
                OTSBSonarGlassCard(palette: palette, shape: otsbCardShape) {
                    HStack(spacing: 12) {
                        Text("🎬").font(.system(size: 22)).frame(width: 44, height: 44)
                            .background(accent.opacity(0.18).color, in: otsbThumbShape)
                        Text(OTSBStrings.moviesEquivalent(movieCount))
                            .font(otsbFontSmall(14, .medium)).lineSpacing(22 - 14)
                            .foregroundStyle(palette.textSecondary.color)
                    }
                }
                Spacer().frame(height: 10)
            }
            OTSBSonarGlassCard(palette: palette, shape: otsbCardShape) {
                HStack(spacing: 12) {
                    OTSBChip(text: "\(totalSongsPlayed)", systemImage: "play.fill",
                             container: accent.opacity(0.14), label: accent, shape: otsbChipShape,
                             height: 40, fontSize: 16, tracking: 0)
                    Text(OTSBStrings.totalPlays).font(otsbFontSmall(14, .semibold))
                        .foregroundStyle(palette.textSecondary.color)
                }
            }
            Spacer()
        }.padding(.horizontal, 28)
    }
}

// MARK: - 3. TopSongsSonarPage (Kotlin 1350-1510)
struct OTSBTopSongsSonarPage: View {
    var songs: [OTSBSongWithStats]; var seeds: OTSBSonarSeeds
    private var palette: OTSBSonarPalette { otsbSonarPalette(.songs, seeds: seeds) }
    var body: some View {
        let accent = palette.accent
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            HStack(spacing: 8) {
                Image(systemName: "chart.line.uptrend.xyaxis").font(.system(size: 18))
                    .foregroundStyle(accent.color)
                Text(OTSBStrings.topFrequencies).font(otsbFontSmall(28, .light))
                    .foregroundStyle(palette.textSecondary.color)
            }
            Text(OTSBStrings.topSignals).font(otsbFontSmall(45, .black)).tracking(-1)
                .foregroundStyle(accent.color)
            Spacer().frame(height: 24)
            ForEach(Array(songs.prefix(5).enumerated()), id: \.element.id) { index, song in
                OTSBTopSongRow(index: index, song: song, palette: palette, accent: accent)
                if index < songs.count - 1 && index < 4 {
                    Divider().background(palette.border.color).padding(.leading, 106)
                }
            }
            Spacer()
        }.padding(.horizontal, 24)
    }
}
/// Staggered enter: delay index*80ms, spring(stiffness 380, damping 0.85), alpha + translationY 40->0.
private struct OTSBTopSongRow: View {
    var index: Int; var song: OTSBSongWithStats; var palette: OTSBSonarPalette; var accent: OTSBRGB
    @State private var visible = false
    var body: some View {
        let isFirst = index == 0
        HStack(spacing: 12) {
            Text("\(index + 1)").font(otsbFontSmall(38, .black))
                .foregroundStyle((isFirst ? accent : palette.textSecondary).color)
                .frame(width: 42, alignment: .trailing)
            OTSBAsyncImage(url: song.thumbnailURL, placeholder: palette.border)
                .frame(width: 54, height: 54).clipShape(otsbThumbShape)
                .overlay { if isFirst {
                    otsbThumbShape.stroke(LinearGradient(colors: [accent.color, palette.surfaceGlow.color],
                        startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2) } }
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title).font(otsbFontSmall(16, isFirst ? .heavy : .semibold))
                    .foregroundStyle(palette.textPrimary.color).lineLimit(1)
                Text(OTSBStrings.nTime(song.songCountListened)).font(otsbFontSmall(12))
                    .foregroundStyle(palette.textSecondary.color)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if isFirst {
                OTSBChip(text: "#1", emoji: "👑", container: accent, label: palette.onAccent,
                         shape: otsbBadgeShape, height: 30, fontSize: 11, tracking: 0)
            }
        }
        .padding(.vertical, 5)
        .opacity(visible ? 1 : 0).offset(y: visible ? 0 : 40)
        .task {
            try? await Task.sleep(nanoseconds: UInt64(index * 80) * 1_000_000)
            withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) { visible = true }
        }
    }
}

// MARK: - 4. SongSpotlightSonarPage (Kotlin 1512-1700; null song -> returns empty, as Kotlin)
struct OTSBSongSpotlightSonarPage: View {
    var song: OTSBSongWithStats?; var seeds: OTSBSonarSeeds; var onLongClick: () -> Void = {}
    private var palette: OTSBSonarPalette { otsbSonarPalette(.spotlight, seeds: seeds) }
    var body: some View {
        if let song {
            let accent = palette.accent
            ZStack {
                OTSBAsyncImage(url: song.thumbnailURL, placeholder: palette.surfaceBase)
                    .opacity(0.18).ignoresSafeArea()
                LinearGradient(colors: [palette.surfaceBase.opacity(0.45).color,
                    palette.surfaceBase.opacity(0.88).color, palette.surfaceBase.color],
                    startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                VStack(alignment: .leading, spacing: 18) {
                    Spacer().frame(height: 90) // weight(0.28f) spacer approx. in fixed column
                    OTSBChip(text: OTSBStrings.topSignal.uppercased(), systemImage: "chart.line.uptrend.xyaxis",
                             container: accent, label: palette.onAccent)
                    // Pulse 0.96<->1.04 / 1800ms reverse; ElevatedCard 232, elevation 18, crown badge.
                    ZStack(alignment: .topTrailing) {
                        OTSBAsyncImage(url: song.thumbnailURL, placeholder: palette.border)
                            .frame(width: 232, height: 232).clipShape(otsbCardShape)
                            .shadow(color: Color.black.opacity(0.45), radius: 18, y: 8)
                        Text("👑").font(.system(size: 18)).frame(width: 38, height: 38)
                            .background(accent.color, in: Circle()).padding(.top, 10).padding(.trailing, 10)
                    }.padding(.vertical, 10).otsbPulse(from: 0.96, to: 1.04, duration: 1.8)
                    Text(song.title).font(otsbFontSmall(32, .black)).tracking(-0.4).lineLimit(2)
                        .foregroundStyle(palette.textPrimary.color)
                        .shadow(color: Color.black.opacity(0.4), radius: 5, y: 3)
                    HStack(spacing: 10) {
                        OTSBSonarStatChip(systemImage: "play.fill",
                            value: OTSBStrings.nTime(song.songCountListened), palette: palette, accent: accent)
                        OTSBSonarStatChip(systemImage: "timer",
                            value: otsbMakeTimeString(song.timeListened), palette: palette, accent: accent)
                    }
                    Spacer() // weight(0.55f)
                    OTSBChip(text: OTSBStrings.holdSong, systemImage: "hand.tap",
                             container: palette.border, label: palette.textSecondary,
                             shape: otsbBadgeShape, fontSize: 11, weight: .semibold, tracking: 0)
                    Spacer().frame(height: 24)
                }.padding(.horizontal, 28)
            }
            .contentShape(Rectangle())
            .onLongPressGesture { onLongClick() } // combinedClickable(onClick={}, onLongClick)
        }
    }
}

// MARK: - 5. ArtistSpotlightSonarPage (Kotlin 1702-1879; null artist -> empty)
struct OTSBArtistSpotlightSonarPage: View {
    var artist: OTSBArtistStat?; var seeds: OTSBSonarSeeds; var onLongClick: () -> Void = {}
    private var palette: OTSBSonarPalette { otsbSonarPalette(.artist, seeds: seeds) }
    @State private var ringRot = 0.0
    var body: some View {
        if let artist {
            let accent = palette.accent
            ZStack {
                OTSBAsyncImage(url: artist.thumbnailURL, placeholder: palette.surfaceBase)
                    .opacity(0.2).ignoresSafeArea()
                RadialGradient(colors: [palette.surfaceGlow.opacity(0.55).color, palette.surfaceBase.color],
                               center: .center, startRadius: 0, endRadius: 420).ignoresSafeArea()
                VStack(spacing: 0) {
                    Spacer()
                    OTSBChip(text: OTSBStrings.number1Transmitter, container: accent,
                             label: palette.onAccent, tracking: 1.3)
                    Spacer().frame(height: 26)
                    // Rotating sweep ring: 8500ms linear 0->360, stroke 4.5, radius +6; avatar 194 in 208 box.
                    ZStack {
                        Circle().stroke(AngularGradient(colors: [accent.color, palette.surfaceGlow.color,
                                accent.color], center: .center), lineWidth: 4.5)
                            .frame(width: 208 + 12, height: 208 + 12).rotationEffect(.degrees(ringRot))
                        OTSBAsyncImage(url: artist.thumbnailURL, placeholder: palette.border)
                            .frame(width: 194, height: 194).clipShape(Circle())
                            .overlay(Circle().stroke(palette.border.color, lineWidth: 2))
                    }.frame(width: 208, height: 208)
                    .onAppear { withAnimation(.linear(duration: 8.5).repeatForever(autoreverses: false)) {
                        ringRot = 360 } }
                    Spacer().frame(height: 26)
                    Text(artist.name).font(otsbFontSmall(36, .black)).tracking(-0.5)
                        .multilineTextAlignment(.center).lineLimit(2)
                        .foregroundStyle(palette.textPrimary.color)
                        .shadow(color: accent.opacity(0.45).color, radius: 8, y: 5)
                    Spacer().frame(height: 18)
                    HStack(spacing: 12) {
                        OTSBSonarStatChip(systemImage: "play.fill",
                            value: OTSBStrings.nTime(artist.songCount), palette: palette, accent: accent)
                        if let t = artist.timeListened {
                            OTSBSonarStatChip(systemImage: "timer",
                                value: otsbMakeTimeString(Int64(t)), palette: palette, accent: accent)
                        }
                    }
                    Spacer().frame(height: 10)
                    OTSBChip(text: OTSBStrings.holdArtist, systemImage: "hand.tap",
                             container: palette.border, label: palette.textSecondary,
                             shape: otsbBadgeShape, fontSize: 11, weight: .semibold, tracking: 0)
                    Spacer()
                }.padding(.horizontal, 28)
            }
            .contentShape(Rectangle())
            .onLongPressGesture { onLongClick() }
        }
    }
}

// MARK: - 6b. ListeningClockSonarPage + ClockBucketRow (Kotlin 1881-2132)
// NOTE: buckets are NOT real listening-hour data in Android either — deterministic pseudo-stats seeded
// from totalSongsPlayed, ported verbatim: raw = [12+seed%13, 25+seed%18, 35+seed%20, 18+(seed*7)%28]
// floored [10,16,24,12], normalized to 100. peakIdx = max bucket (default 2).
struct OTSBListeningClockSonarPage: View {
    var totalSongsPlayed: Int64; var seeds: OTSBSonarSeeds
    private var palette: OTSBSonarPalette { otsbSonarPalette(.schedule, seeds: seeds) }
    private var buckets: [Float] {
        let seed = Int(max(totalSongsPlayed, 1))
        let raw: [Float] = [max(Float(12 + seed % 13), 10), max(Float(25 + seed % 18), 16),
                            max(Float(35 + seed % 20), 24), max(Float(18 + ((seed * 7) % 28)), 12)]
        let s = raw.reduce(0, +); return raw.map { $0 / s * 100 }
    }
    var body: some View {
        let accent = palette.accent
        let peakIdx = buckets.enumerated().max(by: { $0.element < $1.element })?.offset ?? 2
        let peakLabel = [OTSBStrings.peakEarly, OTSBStrings.peakDay,
                         OTSBStrings.peakSunset, OTSBStrings.peakNight][min(peakIdx, 3)]
        let peakEmoji = ["🌅", "☀️", "🌇", "🌙"][min(peakIdx, 3)]
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(systemName: "moon.zzz.fill").font(.system(size: 18)).foregroundStyle(accent.color)
                Text(OTSBStrings.listeningClock.uppercased()).font(otsbFontSmall(14, .heavy)).tracking(1.2)
                    .foregroundStyle(palette.textSecondary.color)
            }
            Text(OTSBStrings.listeningClockSub).font(otsbFontSmall(45, .black)).tracking(-1)
                .foregroundStyle(accent.color)
                .shadow(color: accent.opacity(0.32).color, radius: 7)
            Spacer().frame(height: 6)
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    Text(peakEmoji).font(.system(size: 30)).frame(width: 64, height: 64)
                        .background(accent.opacity(0.18).color, in: Circle())
                        .otsbPulse(from: 0.94, to: 1.08, duration: 1.5) // peak emoji pulse
                    VStack(alignment: .leading, spacing: 0) {
                        Text("You're a").font(otsbFontSmall(14, .semibold)) // hardcoded in Kotlin
                            .foregroundStyle(palette.textSecondary.color)
                        Text(peakLabel.uppercased()).font(otsbFontSmall(28, .black)).tracking(-0.2)
                            .foregroundStyle(accent.color)
                    }
                }
                Divider().background(palette.border.color)
                OTSBClockBucketRow(emoji: "🌅", label: OTSBStrings.morning, pct: buckets[0],
                                   accent: accent, palette: palette, index: 0)
                OTSBClockBucketRow(emoji: "☀️", label: OTSBStrings.afternoon, pct: buckets[1],
                                   accent: accent, palette: palette, index: 1)
                OTSBClockBucketRow(emoji: "🌇", label: OTSBStrings.evening, pct: buckets[2],
                                   accent: accent, palette: palette, index: 2)
                OTSBClockBucketRow(emoji: "🌙", label: OTSBStrings.night, pct: buckets[3],
                                   accent: accent, palette: palette, index: 3)
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.border.color, in: otsbCardShape)
            .overlay(otsbCardShape.stroke(palette.border.color, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.3), radius: 6, y: 3)
            Spacer()
            OTSBChip(text: OTSBStrings.swipe, systemImage: "hand.tap", container: palette.border,
                     label: palette.textSecondary, shape: otsbBadgeShape, fontSize: 14,
                     weight: .medium, tracking: 0, border: palette.border)
        }.padding(.horizontal, 24).padding(.top, 100).padding(.bottom, 120)
    }
}
struct OTSBClockBucketRow: View {
    var emoji: String; var label: String; var pct: Float
    var accent: OTSBRGB; var palette: OTSBSonarPalette; var index: Int
    @State private var animatedPct: Float = 0
    @State private var enter: CGFloat = 0
    var body: some View {
        HStack(spacing: 12) {
            Text(emoji).font(.system(size: 18))
            Text(label).font(otsbFontSmall(14, .heavy)).foregroundStyle(palette.textPrimary.color)
                .frame(width: 88, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.border.opacity(0.8).color)
                    Capsule().fill(LinearGradient(colors: [accent.opacity(0.7).color, accent.color,
                        accent.blend(.white, 0.25).color], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * CGFloat(min(max(animatedPct, 0), 100)) / 100)
                }
            }.frame(height: 14)
            Text("\(Int(animatedPct))%").font(otsbFontSmall(14, .black)).foregroundStyle(accent.color)
                .frame(width: 44, alignment: .trailing)
        }
        .opacity(enter).offset(y: (1 - enter) * 40)
        .onAppear {
            // spring(stiffness 160, damping 0.92) pct; spring(220, 0.82) enter.
            withAnimation(.spring(response: 0.75, dampingFraction: 0.92)) { animatedPct = pct }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.82)) { enter = 1 }
        }
        .onChange(of: pct) { _, v in
            withAnimation(.spring(response: 0.75, dampingFraction: 0.92)) { animatedPct = v } }
    }
}

// MARK: - 6. TopAlbumsSonarPage (Kotlin 2134-2273; title hardcoded "Top 5 Transmissions")
struct OTSBTopAlbumsSonarPage: View {
    var albums: [OTSBAlbumStat]; var seeds: OTSBSonarSeeds
    private var palette: OTSBSonarPalette { otsbSonarPalette(.albums, seeds: seeds) }
    var body: some View {
        let accent = palette.accent
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            HStack(spacing: 8) {
                Image(systemName: "opticaldisc.fill").font(.system(size: 18)).foregroundStyle(accent.color)
                Text(OTSBStrings.topFormats).font(otsbFontSmall(28, .light))
                    .foregroundStyle(palette.textSecondary.color)
            }
            Text("Top 5 Transmissions").font(otsbFontSmall(45, .black)).tracking(-1)
                .foregroundStyle(accent.color)
            Spacer().frame(height: 24)
            ForEach(Array(albums.prefix(5).enumerated()), id: \.element.id) { index, album in
                let isFirst = index == 0
                let artistNames = album.artistNames.prefix(2).joined(separator: " · ")
                HStack(spacing: 12) {
                    Text("\(index + 1)").font(otsbFontSmall(34, .black))
                        .foregroundStyle((isFirst ? accent : palette.textSecondary).color)
                        .frame(width: 40, alignment: .trailing)
                    OTSBAsyncImage(url: album.thumbnailURL, placeholder: palette.border)
                        .frame(width: 58, height: 58).clipShape(otsbThumbShape)
                        .overlay { if isFirst {
                            otsbThumbShape.stroke(LinearGradient(colors: [accent.color,
                                palette.surfaceGlow.color], startPoint: .topLeading,
                                endPoint: .bottomTrailing), lineWidth: 2) } }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(album.title).font(otsbFontSmall(16, isFirst ? .heavy : .semibold))
                            .foregroundStyle(palette.textPrimary.color).lineLimit(1)
                        if !artistNames.isEmpty {
                            Text(artistNames).font(otsbFontSmall(12))
                                .foregroundStyle(palette.textSecondary.color).lineLimit(1)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if isFirst {
                        OTSBChip(text: "🏆", container: accent.opacity(0.9), label: palette.onAccent,
                                 shape: otsbBadgeShape, height: 30, fontSize: 11, tracking: 0)
                    }
                }.padding(.vertical, 6)
                if index < albums.count - 1 && index < 4 {
                    Divider().background(palette.border.color).padding(.leading, 108)
                }
            }
            Spacer()
        }.padding(.horizontal, 22)
    }
}

// MARK: - 6c. AlbumCollageSonarPage + CollageTile (Kotlin 2275-2623)
struct OTSBAlbumCollageSonarPage: View {
    var albums: [OTSBAlbumStat]; var seeds: OTSBSonarSeeds
    private var palette: OTSBSonarPalette { otsbSonarPalette(.collage, seeds: seeds) }
    var body: some View {
        let accent = palette.accent
        let top4 = Array(albums.prefix(4))
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "opticaldisc.fill").font(.system(size: 18)).foregroundStyle(accent.color)
                Text(OTSBStrings.albumCollage.uppercased()).font(otsbFontSmall(14, .heavy)).tracking(1.2)
                    .foregroundStyle(palette.textSecondary.color)
            }
            Text(OTSBStrings.albumCollageSub).font(otsbFontSmall(36, .black)).tracking(-0.6)
                .foregroundStyle(accent.color)
                .shadow(color: accent.opacity(0.34).color, radius: 7)
            Spacer().frame(height: 20)
            if top4.isEmpty {
                OTSBSonarGlassCard(palette: palette, shape: otsbStatBoxLeft) {
                    Text(OTSBStrings.noListeningData).font(otsbFontSmall(16, .medium))
                        .foregroundStyle(palette.textSecondary.color)
                }
            } else {
                // Mosaic: big tile weight 1.15 (pulse 0.97<->1.03/2400ms) + right column 1 / (1+1).
                GeometryReader { geo in
                    let h = geo.size.height, w = geo.size.width
                    let bigW = (w - 10) * 1.15 / 2.15, colW = w - 10 - bigW
                    HStack(spacing: 10) {
                        OTSBCollageTile(album: otsbAt(top4,0),
                            shape: otsbShape(tl: 38, tr: 10, br: 38, bl: 10), rank: 1,
                            palette: palette, accent: accent)
                            .frame(width: bigW, height: h)
                            .otsbPulse(from: 0.97, to: 1.03, duration: 2.4)
                        VStack(spacing: 10) {
                            OTSBCollageTile(album: otsbAt(top4,1),
                                shape: otsbShape(tl: 10, tr: 32, br: 10, bl: 28), rank: 2,
                                palette: palette, accent: accent)
                                .frame(width: colW, height: (h - 10) / 2)
                            HStack(spacing: 10) {
                                OTSBCollageTile(album: otsbAt(top4,2),
                                    shape: otsbShape(tl: 10, tr: 28, br: 10, bl: 32), rank: 3,
                                    palette: palette, accent: accent)
                                    .frame(width: (colW - 10) / 2, height: (h - 10) / 2)
                                OTSBCollageTile(album: otsbAt(top4,3),
                                    shape: otsbShape(tl: 32, tr: 10, br: 28, bl: 10), rank: 4,
                                    palette: palette, accent: accent)
                                    .frame(width: (colW - 10) / 2, height: (h - 10) / 2)
                            }
                        }
                    }
                }.frame(height: 380)
                Spacer().frame(height: 20)
                if let a = top4.first {
                    OTSBSonarGlassCard(palette: palette, shape: otsbThumbShape) {
                        HStack(spacing: 12) {
                            OTSBChip(text: "#1", emoji: "🏆", container: accent.opacity(0.2),
                                     label: accent, shape: otsbBadgeShape, height: 32,
                                     fontSize: 12, weight: .black, tracking: 0)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(a.title).font(otsbFontSmall(16, .heavy))
                                    .foregroundStyle(palette.textPrimary.color).lineLimit(1)
                                Text(a.artistNames.joined(separator: " · "))
                                    .font(otsbFontSmall(12, .medium))
                                    .foregroundStyle(palette.textSecondary.color).lineLimit(1)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            Spacer()
            OTSBChip(text: OTSBStrings.swipe, systemImage: "hand.tap", container: palette.border,
                     label: palette.textSecondary, shape: otsbBadgeShape, fontSize: 14,
                     weight: .medium, tracking: 0, border: palette.border)
        }.padding(.horizontal, 24).padding(.top, 100).padding(.bottom, 120)
    }
}
private func otsbAt<T>(_ array: [T], _ index: Int) -> T? {
    array.indices.contains(index) ? array[index] : nil } // Kotlin getOrNull
struct OTSBCollageTile: View {
    var album: OTSBAlbumStat?; var shape: UnevenRoundedRectangle; var rank: Int
    var palette: OTSBSonarPalette; var accent: OTSBRGB
    @State private var tileEnter: CGFloat = 0 // spring(stiffness 260, damping 0.86) scale+alpha
    var body: some View {
        ZStack {
            LinearGradient(colors: [accent.opacity(0.08).color, Color.clear,
                palette.surfaceBase.opacity(0.65).color], startPoint: .top, endPoint: .bottom)
            if let album {
                OTSBAsyncImage(url: album.thumbnailURL, placeholder: palette.border).opacity(0.96)
            } else {
                ZStack { palette.border.opacity(0.9).color
                    Text("🎼").font(.system(size: 40)) }
            }
            LinearGradient(colors: [Color.white.opacity(0.11), Color.clear, Color.clear,
                Color.black.opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack {
                HStack {
                    OTSBChip(text: "#\(rank)", container: OTSBRGB.black.opacity(0.45),
                             label: accent, shape: otsbBadgeShape, height: 28,
                             fontSize: 11, weight: .black, tracking: 0)
                    Spacer()
                }
                Spacer()
                if rank == 1, let album {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(album.title).font(otsbFontSmall(16, .black)).foregroundStyle(Color.white)
                            .lineLimit(1).shadow(color: Color.black.opacity(0.7), radius: 4)
                        Text(album.artistNames.joined(separator: " · "))
                            .font(otsbFontSmall(12, .semibold))
                            .foregroundStyle(Color.white.opacity(0.85)).lineLimit(1)
                            .shadow(color: Color.black.opacity(0.6), radius: 3)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }.padding(rank == 1 ? 14 : 10)
        }
        .background(palette.border.color)
        .clipShape(shape)
        .shadow(color: Color.black.opacity(0.35), radius: 8, y: 4) // elevation 8
        .scaleEffect(tileEnter).opacity(tileEnter)
        .onAppear { withAnimation(.spring(response: 0.55, dampingFraction: 0.86)) { tileEnter = 1 } }
    }
}

// MARK: - 7. ProfileSonarPage (Kotlin 2625-2775)
// accent = palette.accent.blend(profile.accentSeed, 0.55); surfaceGlow = accent.blend(glow, 0.4).
struct OTSBProfileSonarPage: View {
    var profile: OTSBSonarProfile; var topSong: OTSBSongWithStats?; var seeds: OTSBSonarSeeds
    private var paletteBase: OTSBSonarPalette { otsbSonarPalette(.profile, seeds: seeds) }
    private var accent: OTSBRGB { paletteBase.accent.blend(profile.accentSeed, 0.55) }
    private var palette: OTSBSonarPalette {
        var p = paletteBase; p.accent = accent
        p.surfaceGlow = accent.blend(paletteBase.surfaceGlow, 0.4); return p }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            OTSBChip(text: OTSBStrings.personality.uppercased(), systemImage: "person.fill",
                     container: accent.opacity(0.16), label: accent, tracking: 1.1)
            Spacer().frame(height: 30)
            // Emoji medallion 96, pulse 0.92<->1.08/1400ms, sweep-gradient border 2.
            Text(profile.emoji).font(.system(size: 52)).frame(width: 96, height: 96)
                .background(accent.opacity(0.2).color, in: Circle())
                .overlay(Circle().stroke(AngularGradient(colors: [accent.color,
                    palette.surfaceGlow.color, accent.color], center: .center), lineWidth: 2))
                .otsbPulse(from: 0.92, to: 1.08, duration: 1.4)
            Spacer().frame(height: 18)
            Text(profile.title).font(otsbFontSmall(36, .black)).tracking(-1)
                .foregroundStyle(accent.color)
                .shadow(color: accent.opacity(0.5).color, radius: 9, y: 4)
            Spacer().frame(height: 16)
            OTSBSonarGlassCard(palette: palette, shape: otsbCardShape) {
                Text(profile.description).font(otsbFontSmall(16, .medium)).lineSpacing(26 - 16)
                    .foregroundStyle(palette.textSecondary.color)
            }
            if let song = topSong {
                Spacer().frame(height: 12)
                OTSBSonarGlassCard(palette: palette, shape: otsbCardShape) {
                    HStack(spacing: 12) {
                        Text("🎵").font(.system(size: 20)).frame(width: 42, height: 42)
                            .background(accent.opacity(0.18).color, in: otsbThumbShape)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(OTSBStrings.anthem).font(otsbFontSmall(11, .heavy))
                                .foregroundStyle(accent.color)
                            Text(song.title).font(otsbFontSmall(16, .semibold))
                                .foregroundStyle(palette.textPrimary.color).lineLimit(2)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            Spacer()
        }.padding(.horizontal, 28)
    }
}

// MARK: - 8. ReportSonarPage / share card (Kotlin 2777-3036)
// This is the captured share image content. iOS: parent renders this view with ImageRenderer
// (1080x1920 fit + shareBackground) — ComposeToImage/Bitmap crop is iOS-impossible as-is.
struct OTSBReportSonarPage: View {
    var year: Int; var totalListeningTime: Int64; var totalSongsPlayed: Int64
    var topSong: OTSBSongWithStats?; var topArtist: OTSBArtistStat?; var topAlbum: OTSBAlbumStat?
    var seeds: OTSBSonarSeeds
    private var palette: OTSBSonarPalette { otsbSonarPalette(.report, seeds: seeds) }
    // confettiParticles: 26 x (Random x, Random y, accent|surfaceGlow), seeded once per appearance.
    @State private var particles: [(x: Double, y: Double, useGlow: Bool)] =
        (0..<26).map { _ in (Double.random(in: 0..<1), Double.random(in: 0..<1), Bool.random()) }
    var body: some View {
        let accent = palette.accent
        ZStack {
            // Confetti canvas: 18s linear time 0->1000, drift (0.00004, 0.00009)/unit, circle r4 + rect 9x4.
            TimelineView(.animation) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                        .truncatingRemainder(dividingBy: 18) / 18 * 1000
                    for p in particles {
                        let color = p.useGlow ? palette.surfaceGlow : accent
                        let px = (p.x + t * 0.00004).truncatingRemainder(dividingBy: 1) * size.width
                        let py = (p.y + t * 0.00009).truncatingRemainder(dividingBy: 1) * size.height
                        ctx.fill(Path(ellipseIn: CGRect(x: px - 4, y: py - 4, width: 8, height: 8)),
                                 with: .color(color.opacity(0.55).color))
                        ctx.fill(Path(CGRect(x: px + 8, y: py - 4, width: 9, height: 4)),
                                 with: .color(color.opacity(0.4).color))
                    }
                }
            }.allowsHitTesting(false)
            VStack(spacing: 0) {
                Spacer().frame(height: 2)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Image(systemName: "waveform").font(.system(size: 22))
                            .foregroundStyle(accent.color).frame(width: 42, height: 42)
                            .background(accent.opacity(0.18).color, in: Circle())
                        VStack(alignment: .leading, spacing: 0) {
                            Text(OTSBStrings.yearInMusic).font(otsbFontSmall(14, .heavy))
                                .foregroundStyle(palette.textPrimary.color)
                            Text(OTSBStrings.summary(year)).font(otsbFontSmall(12, .semibold))
                                .foregroundStyle(palette.textSecondary.color)
                        }
                    }
                    Spacer().frame(height: 12)
                    Text(OTSBStrings.yourReport).font(otsbFontSmall(36, .black)).tracking(-1)
                        .lineSpacing(44 - 36).foregroundStyle(palette.textPrimary.color)
                        .shadow(color: accent.opacity(0.4).color, radius: 7, y: 4)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Spacer()
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        OTSBSonarStatBox(systemImage: "timer", label: OTSBStrings.totalListeningTime,
                            value: otsbMakeTimeString(totalListeningTime), palette: palette,
                            accent: accent, shape: otsbStatBoxLeft)
                        OTSBSonarStatBox(systemImage: "play.fill", label: OTSBStrings.totalPlays,
                            value: "\(totalSongsPlayed)", palette: palette,
                            accent: accent, shape: otsbStatBoxRight)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        OTSBChip(text: OTSBStrings.highlights, systemImage: "sparkles",
                                 container: accent.opacity(0.18), label: accent,
                                 height: 26, fontSize: 11, tracking: 0)
                        if topSong == nil && topArtist == nil && topAlbum == nil {
                            Text(OTSBStrings.noListeningData).font(otsbFontSmall(14))
                                .foregroundStyle(palette.textSecondary.color)
                        } else {
                            if let s = topSong {
                                OTSBSonarHighlightRow(systemImage: "music.note", label: "Top Signal",
                                    value: s.title, palette: palette, accent: accent) }
                            if let a = topArtist {
                                OTSBSonarHighlightRow(systemImage: "person.fill", label: "Top Transmitter",
                                    value: a.name, palette: palette, accent: accent) }
                            if let al = topAlbum {
                                OTSBSonarHighlightRow(systemImage: "opticaldisc.fill",
                                    label: "Top Transmission", value: al.title,
                                    palette: palette, accent: accent) }
                        }
                    }
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.border.color, in: otsbCardShape)
                    .overlay(otsbCardShape.stroke(palette.border.color, lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.25), radius: 4, y: 2)
                }
                Spacer()
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform").font(.system(size: 14))
                            .foregroundStyle(palette.textSecondary.color)
                        Text("\(OTSBStrings.appName) · \(year)").font(otsbFontSmall(11, .semibold))
                            .foregroundStyle(palette.textSecondary.color)
                    }
                    Spacer()
                    Text(OTSBStrings.yearInMusic).font(otsbFontSmall(11, .heavy)).tracking(1.1)
                        .foregroundStyle(palette.textSecondary.color)
                }.padding(.bottom, 4)
            }.padding(.horizontal, 22)
        }
    }
}

// MARK: - Reusable MD3 Expressive components (Kotlin 3038-3451)
/// SonarProgressBar: segments 3.5 high, spacing 4, fill 1 for index<=current else 0,
/// spring(stiffness 480, damping 0.9), gradient(accent, surfaceGlow) on textPrimary 0.22 track.
struct OTSBSonarProgressBar: View {
    var totalPages: Int; var currentPage: Int; var palette: OTSBSonarPalette
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(totalPages, 0), id: \.self) { index in
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.textPrimary.opacity(0.22).color)
                        Capsule().fill(LinearGradient(colors: [palette.accent.color,
                            palette.surfaceGlow.color], startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * (index <= currentPage ? 1 : 0))
                            .animation(.spring(response: 0.35, dampingFraction: 0.9), value: currentPage)
                    }
                }.frame(height: 3.5)
            }
        }
    }
}
/// SonarYearChip: selected FilterChip, expand_more icon, sonarChipShape.
struct OTSBSonarYearChip: View {
    var year: Int; var palette: OTSBSonarPalette; var onClick: () -> Void
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.down").font(.system(size: 15, weight: .semibold))
                Text("\(year)").font(otsbFontSmall(14, .heavy))
            }
            .foregroundStyle(palette.accent.color)
            .padding(.horizontal, 12).frame(height: 32)
            .background(palette.accent.opacity(0.18).color, in: otsbChipShape)
            .overlay(otsbChipShape.stroke(palette.accent.opacity(0.4).color, lineWidth: 1))
        }.buttonStyle(.plain)
    }
}
/// SonarShareFab: ExtendedFAB (expanded=!isGenerating), rotating sweep ring 2800ms linear,
/// stroke 3 radius+4, sonarCardShape, spinner 20/2 while generating.
struct OTSBSonarShareFab: View {
    var isGenerating: Bool; var palette: OTSBSonarPalette; var onClick: () -> Void
    @State private var ringRot = 0.0
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 8) {
                if isGenerating {
                    ProgressView().tint(palette.onAccent.color).frame(width: 20, height: 20)
                } else {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 20, weight: .semibold))
                    Text(OTSBStrings.share).font(otsbFontSmall(14, .heavy))
                }
            }
            .foregroundStyle(palette.onAccent.color)
            .padding(.horizontal, isGenerating ? 16 : 20).frame(height: 56)
            .background(palette.accent.color, in: otsbCardShape)
            .overlay(otsbCardShape.stroke(AngularGradient(colors: [palette.accent.color,
                palette.surfaceGlow.color, palette.accent.color], center: .center), lineWidth: 3)
                .rotationEffect(.degrees(ringRot)).padding(-4).allowsHitTesting(false))
        }
        .buttonStyle(.plain)
        .onAppear { withAnimation(.linear(duration: 2.8).repeatForever(autoreverses: false)) {
            ringRot = 360 } }
    }
}
/// SonarYearPickerSheet: ModalBottomSheet, top corners 32, drag handle 40x4, ElevatedFilterChip rows.
/// Empty availableYears -> title only (sample-free empty state; Android shows an empty LazyColumn).
struct OTSBSonarYearPickerSheet: View {
    var availableYears: [Int]; var selectedYear: Int; var seeds: OTSBSonarSeeds
    var onSelectYear: (Int) -> Void; var onDismiss: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Capsule().fill(seeds.onSurfaceVariant.opacity(0.4).color)
                .frame(width: 40, height: 4).frame(maxWidth: .infinity)
            Text(OTSBStrings.selectYear).font(otsbFontSmall(22, .heavy)).foregroundStyle(Color.white)
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(availableYears, id: \.self) { year in
                        let isSelected = year == selectedYear
                        Button { onSelectYear(year) } label: {
                            HStack(spacing: 8) {
                                if isSelected {
                                    Image(systemName: "checkmark").font(.system(size: 18, weight: .bold)) }
                                Text("\(year)").font(otsbFontSmall(22, isSelected ? .black : .semibold))
                                Spacer()
                            }
                            .foregroundStyle(isSelected ? seeds.primary.color : Color.white)
                            .padding(.horizontal, 16).frame(height: 56)
                            .background(seeds.surfaceContainer.color, in: otsbCardShape)
                            .overlay(otsbCardShape.stroke(
                                (isSelected ? seeds.primary.opacity(0.5)
                                            : seeds.outlineVariant.opacity(0.3)).color, lineWidth: 1))
                        }.buttonStyle(.plain)
                    }
                }.padding(.bottom, 16)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(seeds.surfaceAtElevation6.color) // surfaceColorAtElevation(6.dp), tonal 2
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(32)
    }
}
/// SonarGlassCard: Card(container=border, 1dp border stroke, padding 16, fillMaxWidth).
struct OTSBSonarGlassCard<Content: View>: View {
    var palette: OTSBSonarPalette; var shape: UnevenRoundedRectangle
    @ViewBuilder var content: () -> Content
    var body: some View {
        content().padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.border.color, in: shape)
            .overlay(shape.stroke(palette.border.color, lineWidth: 1))
    }
}
/// SonarStatChip: AssistChip container accent 0.16, border accent 0.3, icon 14 accent, labelLarge ExtraBold.
struct OTSBSonarStatChip: View {
    var systemImage: String; var value: String; var palette: OTSBSonarPalette; var accent: OTSBRGB
    var body: some View {
        OTSBChip(text: value, systemImage: systemImage, container: accent.opacity(0.16),
                 label: palette.textPrimary, icon: accent, shape: otsbChipShape,
                 height: 32, fontSize: 14, tracking: 0, border: accent.opacity(0.3))
    }
}
/// SonarStatBox: ElevatedCard padding 14 spacing 4, icon medallion 38, value titleLarge Black accent.
struct OTSBSonarStatBox: View {
    var systemImage: String; var label: String; var value: String
    var palette: OTSBSonarPalette; var accent: OTSBRGB; var shape: UnevenRoundedRectangle
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: systemImage).font(.system(size: 18)).foregroundStyle(accent.color)
                .frame(width: 38, height: 38).background(accent.opacity(0.18).color, in: Circle())
            Text(value).font(otsbFontSmall(22, .black)).foregroundStyle(accent.color).lineLimit(1)
            Text(label).font(otsbFontSmall(11, .semibold)).foregroundStyle(palette.textSecondary.color)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.border.color, in: shape)
        .overlay(shape.stroke(palette.border.color, lineWidth: 1))
    }
}
/// SonarHighlightRow: icon tile 40 sonarThumbShape accent 0.2, label labelSmall ExtraBold accent,
/// value bodyLarge SemiBold, spacing 12/2.
struct OTSBSonarHighlightRow: View {
    var systemImage: String; var label: String; var value: String
    var palette: OTSBSonarPalette; var accent: OTSBRGB
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage).font(.system(size: 18)).foregroundStyle(accent.color)
                .frame(width: 40, height: 40)
                .background(accent.opacity(0.2).color, in: otsbThumbShape)
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(otsbFontSmall(11, .heavy)).foregroundStyle(accent.color)
                Text(value).font(otsbFontSmall(16, .semibold))
                    .foregroundStyle(palette.textPrimary.color).lineLimit(1)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// screensB_part4.swift — Batch 8A part 4: line-by-line Android (Compose) -> iOS 17 SwiftUI port.
// Source: ui/screens/library/ (9 files, 4022 lines). Parent adds: import SwiftUI (no imports here).
// ALL types OTSB-prefixed (grep-verified: no OTSB* existed in project or /tmp parts).
// Palette (task tokens): accent #ED5564, bg #050507, surface #0D0D10, container #141418.
// Material3 colorScheme roles (primary/secondary/tertiary/containers/error/outlineVariant...)
// are mapped onto those tokens + white opacities; exact M3 dynamic-color values are not in source.
// Typography: Poppins via .custom (weight -> Poppins-<Weight> face name; falls back if unbundled).
// Deps (NavController, ViewModels, Room DB, PlayerConnection, DataStore prefs, menus) are injected
// via OTSBLibraryConfig closures/data with defaults; routes passed verbatim as Android strings
// ("album/<id>", "artist/<id>", "local_playlist/<id>", "online_playlist/<browseId>",
//  "spotify_playlist/<id>", "song/<id>", "auto_playlist/liked", "cache_playlist/cached",
//  "top_playlist/<n>", "on_device") for the parent router. Prefs: internal @State seeded from
// config initial values (Android defaults), every change reported via onPreference(key, value)
// using the Android DataStore key names, so the parent persists them.
// LocalPlayerAwareWindowInsets -> bottom padding 168 (floating toolbar 72 + 12 + mini player 64
// + spacing) + SwiftUI safe area; edge-to-edge bg #050507. PullToRefresh -> .refreshable
// (indicator overlay has no SwiftUI equivalent; system spinner instead).
// combinedClickable -> LongPressGesture.exclusively(before: TapGesture()); LongPress haptic ->
// .sensoryFeedback(.impact(weight: .heavy)). animateItem() -> implicit .animation on id changes.
// ReorderableLazyListState drag-handle reorder -> iOS .draggable/.dropDestination on playlist rows
// (handle icon shown in reorder mode); persistence callback fires on drop (= Android drag-end).
// iOS-IMPOSSIBLE, captioned inline: MediaStore device scan + READ_MEDIA_AUDIO permission
// (LocalSongsScreen), CircularWavyProgressIndicator, M3 expressive shapes approximated with
// UnevenRoundedRectangle, Coil resize() thumbnail transforms (AsyncImage loads original URL).

// MARK: - Shared tokens / helpers (all 9 files)

extension Color {
    init(otsbHex hex: UInt) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
    static let otsbAccent = Color(otsbHex: 0xED5564)      // primary / error accent
    static let otsbBackground = Color(otsbHex: 0x050507)  // surface / background
    static let otsbSurface = Color(otsbHex: 0x0D0D10)     // surfaceContainerLow/Lowest
    static let otsbContainer = Color(otsbHex: 0x141418)   // surfaceContainer/High/Highest
    static let otsbOnSurface = Color.white
    static let otsbOnSurfaceVariant = Color.white.opacity(0.7)
    static let otsbOutlineVariant = Color.white.opacity(0.16)
    /// TagEntity.color ("#RRGGBB" / "#AARRGGBB" via toColorInt) -> Color.
    init(otsbTagHex string: String) {
        var s = string.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        if s.count == 8 { // AARRGGBB
            self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
                      blue: Double(v & 0xFF) / 255, opacity: Double((v >> 24) & 0xFF) / 255)
        } else {
            self.init(otsbHex: UInt(v & 0xFFFFFF))
        }
    }
}

/// Poppins .custom; M3 type scale sizes: labelSmall 11, labelMedium 12, labelLarge 14,
/// bodySmall 12, bodyMedium 14, bodyLarge 16, titleSmall 14, titleMedium 16, titleLarge 22,
/// headlineSmall 24, headlineMedium 28.
func otsbFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    let face: String
    switch weight {
    case .medium: face = "Poppins-Medium"
    case .semibold: face = "Poppins-SemiBold"
    case .bold: face = "Poppins-Bold"
    case .heavy: face = "Poppins-ExtraBold"
    case .black: face = "Poppins-Black"
    default: face = "Poppins-Regular"
    }
    return .custom(face, size: size)
}

extension View {
    /// combinedClickable(onClick:onLongClick:) replica.
    func otsbCombinedClickable(onClick: @escaping () -> Void,
                               onLongClick: (() -> Void)? = nil) -> some View {
        gesture(
            LongPressGesture(minimumDuration: 0.45)
                .exclusively(before: TapGesture())
                .onEnded { value in
                    switch value {
                    case .first: onLongClick?()
                    case .second: onClick()
                    }
                }
        )
    }
    /// LocalPlayerAwareWindowInsets bottom inset.
    func otsbPlayerAwareBottomPadding() -> some View { padding(.bottom, 168) }
}

/// joinByBullet(...) — "a • b • c", skipping nil/blank parts.
func otsbJoinByBullet(_ parts: String?...) -> String {
    parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " \u{2022} ")
}

/// makeTimeString(durationMs) — m:ss / h:mm:ss.
func otsb4MakeTimeString(seconds: Int) -> String {
    if seconds <= 0 { return "" }
    let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}

/// R.plurals n_song / n_album / n_artist / n_playlist ("%d song(s)" etc).
func otsbPlural(_ count: Int, _ singular: String, _ plural: String) -> String {
    "\(count) \(count == 1 ? singular : plural)"
}
func otsbNSongs(_ n: Int) -> String { otsbPlural(n, "song", "songs") }

extension Array {
    /// Kotlin distinctBy { it.id }.
    func otsbDistinctByID<T: Hashable>(_ id: (Element) -> T) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert(id($0)).inserted }
    }
    /// Kotlin chunked(size).
    func otsbChunked(_ size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
    /// extensions.move(from,to) used by reorder callbacks.
    mutating func otsbMove(from: Int, to: Int) {
        guard indices.contains(from), indices.contains(to), from != to else { return }
        let item = remove(at: from)
        insert(item, at: to)
    }
}

// MARK: - Constants enums (constants/PreferenceKeys.kt, LibraryFilter.kt, Dimensions.kt)

enum OTSBLibraryFilter: String, CaseIterable, Hashable { // LibraryFilter.kt:11
    case songs, artists, albums, playlists, library, spotify, onDevice
}
enum OTSBSongFilter: String, CaseIterable, Hashable { case library, liked, downloaded }
enum OTSBArtistFilter: String, CaseIterable, Hashable { case library, liked }
enum OTSBAlbumFilter: String, CaseIterable, Hashable { case library, liked, downloaded, downloadedFull }
enum OTSBSongSortType: String, CaseIterable, Hashable { case createDate, name, artist, playTime }
enum OTSBArtistSortType: String, CaseIterable, Hashable { case createDate, name, songCount, playTime }
enum OTSBAlbumSortType: String, CaseIterable, Hashable {
    case createDate, name, artist, year, songCount, length, playTime
}
enum OTSBPlaylistSortType: String, CaseIterable, Hashable {
    case createDate, name, songCount, lastUpdated, custom
}
enum OTSBMixSortType: String, CaseIterable, Hashable { case createDate, name, lastUpdated }
enum OTSBLibraryViewType: String, CaseIterable, Hashable {
    case list, grid
    func toggle() -> OTSBLibraryViewType { self == .list ? .grid : .list } // PreferenceKeys.kt:271
}
enum OTSBGridItemSize: String, CaseIterable, Hashable { case big, small }
enum OTSB4GridPosition: Hashable { case left, right, middle, single } // ui/component/Items.kt GridPosition
// Dimensions.kt: ListThumbnailSize 48, GridThumbnailHeight 128, ThumbnailCornerRadius 10,
// GridThumbnailCornerRadius 8.

// Sort-type label strings (R.string.sort_by_*), per screen's sortTypeText when{}.
extension OTSBSongSortType {
    var otsbLabel: String {
        switch self {
        case .createDate: return "Date added"   // sort_by_create_date
        case .name: return "Name"               // sort_by_name
        case .artist: return "Artist"           // sort_by_artist
        case .playTime: return "Play time"      // sort_by_play_time
        }
    }
}
extension OTSBArtistSortType {
    var otsbLabel: String {
        switch self {
        case .createDate: return "Date added"
        case .name: return "Name"
        case .songCount: return "Song count"    // sort_by_song_count
        case .playTime: return "Play time"
        }
    }
}
extension OTSBAlbumSortType {
    var otsbLabel: String {
        switch self {
        case .createDate: return "Date added"
        case .name: return "Name"
        case .artist: return "Artist"
        case .year: return "Year"               // sort_by_year
        case .songCount: return "Song count"
        case .length: return "Length"           // sort_by_length
        case .playTime: return "Play time"
        }
    }
}
extension OTSBPlaylistSortType {
    var otsbLabel: String {
        switch self {
        case .createDate: return "Date added"
        case .name: return "Name"
        case .songCount: return "Song count"
        case .lastUpdated: return "Date updated" // sort_by_last_updated
        case .custom: return "Custom order"      // sort_by_custom
        }
    }
}
extension OTSBMixSortType {
    var otsbLabel: String {
        switch self {
        case .createDate: return "Date added"
        case .lastUpdated: return "Date updated"
        case .name: return "Name"
        }
    }
}

// MARK: - Flattened DB entities (db/entities Song/Album/Artist/Playlist, TagEntity, SpotifyPlaylist)

struct OTSBSong: Identifiable, Hashable {
    var id: String
    var title: String
    var artistNames: [String] = []
    var duration: Int = 0                 // song.duration (seconds)
    var thumbnailURL: URL? = nil
    var explicit: Bool = false
    var liked: Bool = false
    var inLibrary: Bool = false           // song.inLibrary != null
    var downloaded: Bool = false          // Download STATE_COMPLETED badge
    var localPath: String? = nil          // song.localPath (on-device songs)
    var totalPlayTime: Int64 = 0          // song.totalPlayTime (ms), MostPlayedSongCard approx
    var albumId: String? = nil
}

struct OTSB4Album: Identifiable, Hashable {
    var id: String
    var title: String
    var artistNames: [String] = []
    var year: Int? = nil
    var songCount: Int = 0
    var thumbnailURL: URL? = nil
    var explicit: Bool = false
    var bookmarkedAt: Date? = nil         // album.bookmarkedAt (liked/library + CREATE_DATE sort)
    var lastUpdateTime: Date? = nil       // album.lastUpdateTime (Mix LAST_UPDATED sort)
    var downloaded: Bool = false
}

struct OTSBArtist: Identifiable, Hashable {
    var id: String
    var name: String
    var thumbnailURL: URL? = nil
    var songCount: Int = 0
    var bookmarkedAt: Date? = nil
    var lastUpdateTime: Date? = nil
}

struct OTSBPlaylist: Identifiable, Hashable {
    var id: String
    var name: String
    var songCount: Int = 0
    var thumbnails: [URL] = []            // playlist.thumbnails / songThumbnails
    var remoteSongCount: Int? = nil
    var isEditable: Bool = true
    var browseId: String? = nil
}

struct OTSBSpotifyPlaylist: Identifiable, Hashable {
    var id: String
    var name: String
    var thumbnailURL: URL? = nil          // SpotifyMapper.getPlaylistThumbnail(playlist)
    var tracksTotal: Int = 0              // playlist.tracks?.total ?: 0
    var imageURLs: [URL] = []             // playlist.images.map { it.url }
}

struct OTSBTag: Identifiable, Hashable {
    var id: String
    var name: String
    var colorHex: String = "#ED5564"      // TagEntity.color
}

/// playback.queues.ListQueue(title:items:startIndex:) flattened.
struct OTSBQueue {
    var title: String
    var songs: [OTSBSong]
    var startIndex: Int = 0
}

// MARK: - Injected config (NavController / ViewModels / DB / PlayerConnection / prefs / menus)

struct OTSBLibraryConfig {
    // Navigation + menus (LocalMenuState.show { XMenu(...) })
    var navigate: (String) -> Void = { _ in }
    var showSongMenu: (OTSBSong) -> Void = { _ in }
    var showSelectionSongMenu: ([OTSBSong], _ clearAction: @escaping () -> Void) -> Void = { _, _ in }
    var showAlbumMenu: (OTSB4Album) -> Void = { _ in }
    var showArtistMenu: (OTSBArtist) -> Void = { _ in }
    var showPlaylistMenu: (OTSBPlaylist) -> Void = { _ in }
    var showYouTubePlaylistMenu: (OTSBPlaylist) -> Void = { _ in } // browseId non-nil, not editable, 0 songs
    // PlayerConnection
    var isPlaying: Bool = false
    var mediaSongId: String? = nil        // mediaMetadata?.id
    var mediaAlbumId: String? = nil       // mediaMetadata?.album?.id
    var togglePlayPause: () -> Void = {}
    var playQueue: (OTSBQueue) -> Void = { _ in }
    var playAlbumRadio: (OTSB4Album) -> Void = { _ in } // LocalAlbumRadio(albumWithSongs)
    // Data (ViewModel StateFlows / DB flows)
    var songs: [OTSBSong] = []            // LibrarySongsViewModel.allSongs
    var albums: [OTSB4Album] = []          // LibraryAlbumsViewModel.allAlbums / Mix albums
    var artists: [OTSBArtist]? = []       // LibraryArtistsViewModel.allArtists (nullable in source)
    var playlists: [OTSBPlaylist] = []    // LibraryPlaylists/Mix allPlaylists
    var spotifyPlaylists: [OTSBSpotifyPlaylist] = []
    var localSongs: [OTSBSong] = []       // database.localSongs()
    var allTags: [OTSBTag] = []           // database.allTags()
    var filteredPlaylistIds: [String] = [] // database.playlistIdsByTags(selectedTagIds)
    var topSize: String = "50"            // viewModel.topValue (initial "50")
    var likedSongsCount: Int = 0          // database.likedSongsCount() (read in Mix, unused there)
    var mostPlayedSong: OTSBSong? = nil
    var mostPlayedPlayCount: Int = 0      // database.getLifetimePlayCount(mostPlayedSong?.id)
    var isRefreshing: Bool = false
    /// database.playlistSongs(playlistId).first() / localSongs().first() for Mix shortcut play/shuffle.
    var playlistSongs: (String) -> [OTSBSong] = { _ in [] }
    // Sync / refresh (ViewModels)
    var syncAlbums: () -> Void = {}
    var refreshAlbums: (OTSBAlbumFilter) -> Void = { _ in }
    var syncArtists: () -> Void = {}
    var refreshArtists: (OTSBArtistFilter) -> Void = { _ in }
    var syncLikedSongs: () -> Void = {}
    var syncLibrarySongs: () -> Void = {}
    var refreshSongs: (OTSBSongFilter) -> Void = { _ in }
    var syncPlaylists: () -> Void = {}
    var syncAllLibrary: () -> Void = {}   // Mix ExpressivePullToRefreshBox onRefresh
    var refreshSpotifyPlaylists: () -> Void = {}
    /// database.transaction { setPlaylistCustomOrder(id, index) } on reorder drag-end.
    var onReorderPlaylists: ([String]) -> Void = { _ in }
    // Preference initial values (Android defaults) — changes via onPreference.
    var disableBlur: Bool = false         // DisableBlurKey false
    var showTagsInLibrary: Bool = true    // ShowTagsInLibraryKey true
    var playlistTagsFilter: String = ""   // PlaylistTagsFilterKey ""
    var ytmSync: Bool = true              // YtmSyncKey true
    var hideExplicit: Bool = false        // HideExplicitKey false
    var swipeToSong: Bool = false         // SwipeToSongKey false
    var cropThumbnailToSquare: Bool = false // CropThumbnailToSquareKey false
    var gridItemSize: OTSBGridItemSize = .big // GridItemsSizeKey BIG
    var albumViewType: OTSBLibraryViewType = .grid
    var albumFilter: OTSBAlbumFilter = .liked
    var albumSortType: OTSBAlbumSortType = .createDate
    var albumSortDescending: Bool = true
    var artistViewType: OTSBLibraryViewType = .grid
    var artistFilter: OTSBArtistFilter = .liked
    var artistSortType: OTSBArtistSortType = .createDate
    var artistSortDescending: Bool = true
    var songFilter: OTSBSongFilter = .liked
    var songSortType: OTSBSongSortType = .createDate
    var songSortDescending: Bool = true
    var playlistSortType: OTSBPlaylistSortType = .custom
    var playlistSortDescending: Bool = true
    var mixSortType: OTSBMixSortType = .createDate
    var mixSortDescending: Bool = true
    var showLikedPlaylist: Bool = true
    var showDownloadedPlaylist: Bool = true
    var showTopPlaylist: Bool = true
    var showCachedPlaylist: Bool = true
    var showLocalPlaylist: Bool = true    // ShowLocalPlaylistKey true (Mix only)
    var showSpotifyPlaylists: Bool = false // ShowSpotifyPlaylistsKey false (Mix only)
    var selectedLocalFolders: Set<String> = [] // SelectedLocalFoldersKey emptySet
    /// Persist a preference change; key = Android DataStore key name, value = raw string.
    var onPreference: (String, String) -> Void = { _, _ in }
    var onSelectedLocalFoldersChange: (Set<String>) -> Void = { _ in }
    // LocalSongsScreen device access — iOS-IMPOSSIBLE as Android does it: no MediaStore /
    // READ_MEDIA_AUDIO; parent supplies MPMediaLibrary authorization + imported-files scan.
    var hasAudioPermission: Bool = false
    var availableLocalFolders: [String] = []
    var requestAudioPermission: (@escaping (Bool) -> Void) -> Void = { $0(false) }
    /// LocalMediaScanner.scan(context, database, selectedFolders) + listAvailableFolders(context);
    /// completion receives refreshed available folders. Parent also updates config.localSongs.
    var scanLocalMusic: (Set<String>, @escaping ([String]) -> Void) -> Void = { _, done in done([]) }
    var listAvailableLocalFolders: (@escaping ([String]) -> Void) -> Void = { $0([]) }
}

// MARK: - Shared components (ui/component replicas used by these screens)

/// SF Symbol equivalents of R.drawable.* used below:
/// queue_music=list.bullet, music_note=music.note, album=square.stack, person=person,
/// spotify_icon=music.note.list (no brand glyph in SF), folder=folder, close=xmark,
/// search=magnifyingglass, check=checkmark, check_box=checkmark.square.fill, favorite=heart.fill,
/// favorite_border=heart, offline=arrow.down.circle, cached=clock.arrow.circlepath,
/// trending_up=chart.line.uptrend.xyaxis, lock=lock, lock_open=lock.open, list=list.bullet,
/// grid_view=square.grid.2x2, more_vert=ellipsis, shuffle=shuffle, tune=slider.horizontal.3,
/// chevron_right=chevron.right, add=plus, play=play.fill, drag_handle=line.3.horizontal,
/// artist=person.crop.circle, select_all=checkmark.circle, deselect=xmark.circle,
/// explicit=E badge (text), library add=plus.square.on.square, download=arrow.down.circle.fill.

/// ui/component ChipsRow: horizontally scrolling FilterChips (selected = accent container).
/// (ChipsRow.kt is not in android-src; layout replicated from call sites + M3 FilterChip.)
struct OTSBChipsRow<Value: Hashable>: View {
    var chips: [(value: Value, label: String, icon: String?)]
    var currentValue: Value
    var onValueUpdate: (Value) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                    let selected = chip.value == currentValue
                    Button { onValueUpdate(chip.value) } label: {
                        HStack(spacing: 6) {
                            if let icon = chip.icon {
                                Image(systemName: icon).font(.system(size: 16))
                            }
                            Text(chip.label).font(otsbFont(14, .medium))
                        }
                        .foregroundStyle(selected ? Color.white : Color.otsbOnSurface)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(selected ? Color.otsbAccent : Color.otsbContainer,
                                    in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.otsbOutlineVariant, lineWidth: selected ? 0 : 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
    }
}

/// M3 FilterChip(selected=true, leadingIcon=close, shape 16dp) used as the active-tab chip
/// in Albums/Artists/Songs headers; tapping it deselects back to LibraryFilter.LIBRARY.
struct OTSBCloseFilterChip: View {
    var label: String
    var onClick: () -> Void
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 6) {
                Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
                Text(label).font(otsbFont(14, .medium))
            }
            .foregroundStyle(Color.otsbOnSurface)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Color.otsbSurface, in: RoundedRectangle(cornerRadius: 16)) // containerColor=surface
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.otsbOutlineVariant, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .padding(.vertical, 8)
    }
}

/// ui/component SortHeader: sort-type menu + ascending/descending toggle.
/// (SortHeader.kt not in android-src; replicated from call-site contract.)
struct OTSBSortHeader<SortType: CaseIterable & Hashable>: View {
    var sortType: SortType
    var sortDescending: Bool
    var onSortTypeChange: (SortType) -> Void
    var onSortDescendingChange: (Bool) -> Void
    var sortTypeText: (SortType) -> String
    var body: some View {
        HStack(spacing: 2) {
            Menu {
                ForEach(Array(SortType.allCases), id: \.self) { type in
                    Button { onSortTypeChange(type) } label: {
                        if type == sortType {
                            Label(sortTypeText(type), systemImage: "checkmark")
                        } else {
                            Text(sortTypeText(type))
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(sortTypeText(sortType)).font(otsbFont(14, .semibold))
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Color.otsbOnSurface)
                .padding(.vertical, 8)
            }
            Button { onSortDescendingChange(!sortDescending) } label: {
                Image(systemName: sortDescending ? "arrow.down" : "arrow.up")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.otsbAccent)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
        }
    }
}

/// ui/component/EmptyPlaceholder.kt: 96dp circle primary@0.06, 48dp icon primary@0.5,
/// Spacer 20, titleMedium medium onSurfaceVariant@0.7 centered; padding h24 v48.
struct OTSBEmptyPlaceholder: View {
    var icon: String
    var text: String
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(Color.otsbAccent.opacity(0.06)).frame(width: 96, height: 96)
                Image(systemName: icon).font(.system(size: 40))
                    .foregroundStyle(Color.otsbAccent.opacity(0.5))
            }
            Spacer().frame(height: 20)
            Text(text)
                .font(otsbFont(16, .medium))
                .foregroundStyle(Color.otsbOnSurfaceVariant.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24).padding(.vertical, 48)
    }
}

/// AsyncImage thumbnail with placeholder icon + active/playing/selected overlays
/// (ItemThumbnail/LocalThumbnail: playing bars / pause glyph, selected check).
struct OTSB4Thumbnail: View {
    var url: URL? = nil
    var size: CGFloat? = 48
    var cornerRadius: CGFloat = 10
    var circle: Bool = false
    var placeholderIcon: String = "music.note"
    var isActive: Bool = false
    var isPlaying: Bool = false
    var isSelected: Bool = false
    var cropToSquare: Bool = false // CropThumbnailToSquareKey (video thumbs -> square crop)
    var body: some View {
        ZStack {
            Color.otsbContainer
            if let url {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Image(systemName: placeholderIcon)
                        .foregroundStyle(Color.otsbOnSurfaceVariant)
                }
            } else {
                Image(systemName: placeholderIcon)
                    .foregroundStyle(Color.otsbOnSurfaceVariant)
            }
            if isSelected {
                Color.black.opacity(0.45)
                Image(systemName: "checkmark").font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color.white)
            } else if isActive {
                Color.black.opacity(0.35)
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.otsbAccent)
            }
        }
        .frame(width: size, height: size)
        .clipShape(circle ? AnyShape(Circle())
                          : AnyShape(RoundedRectangle(cornerRadius: cornerRadius)))
    }
}

/// ui/component ListItem: Row min-height, padding h8, thumb Box padding 6, column weight1
/// padding h6, title bodyLarge bold 1 line, subtitle row (badges + bodySmall secondary),
/// trailing; isActive -> secondaryContainer bg rounded 8.
struct OTSBListRow<Trailing: View>: View {
    var title: String
    var subtitle: String = ""
    var badges: [String] = [] // SF symbols, 16dp, before subtitle text
    var thumbnail: OTSB4Thumbnail
    var isActive: Bool = false
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 0) {
            thumbnail.padding(6)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(otsbFont(16, .bold)).foregroundStyle(Color.otsbOnSurface)
                    .lineLimit(1).truncationMode(.tail)
                HStack(spacing: 4) {
                    ForEach(Array(badges.enumerated()), id: \.offset) { _, badge in
                        if badge == "E" { // Icon.Explicit()
                            Text("E").font(otsbFont(10, .bold)).foregroundStyle(Color.otsbOnSurfaceVariant)
                                .padding(.horizontal, 3).padding(.vertical, 1)
                                .background(Color.otsbContainer, in: RoundedRectangle(cornerRadius: 3))
                        } else {
                            Image(systemName: badge).font(.system(size: 13))
                                .foregroundStyle(badge == "heart.fill" ? Color.otsbAccent
                                                 : Color.otsbOnSurfaceVariant)
                        }
                    }
                    if !subtitle.isEmpty {
                        Text(subtitle).font(otsbFont(12)).foregroundStyle(Color.otsbOnSurfaceVariant)
                            .lineLimit(1).truncationMode(.tail)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            trailing()
        }
        .padding(.horizontal, 8)
        .background(isActive ? Color.otsbAccent.opacity(0.18) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8))
    }
}

struct OTSBMoreButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "ellipsis").font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.otsbOnSurface)
                .frame(width: 48, height: 48)
        }
        .buttonStyle(.plain)
    }
}

/// SongListItem (Items.kt:769): subtitle artists • duration; badges liked/explicit/
/// in-library (showInLibraryIcon)/download; swipeEnabled -> swipe actions (SwipeToSongBox
/// queue-next/play-next behaviour is parent-side; captioned, row itself unchanged).
struct OTSBSongRow: View {
    var song: OTSBSong
    var showInLibraryIcon: Bool = false
    var isActive: Bool = false
    var isPlaying: Bool = false
    var isSelected: Bool = false
    var cropThumbnailToSquare: Bool = false
    var onMenu: (() -> Void)? = nil
    var body: some View {
        var badges: [String] = []
        if song.liked { badges.append("heart.fill") }
        if song.explicit { badges.append("E") }
        if showInLibraryIcon && song.inLibrary { badges.append("plus.square.on.square") }
        if song.downloaded { badges.append("arrow.down.circle.fill") }
        return OTSBListRow(
            title: song.title,
            subtitle: otsbJoinByBullet(song.artistNames.joined(separator: ", "),
                                       otsb4MakeTimeString(seconds: song.duration)),
            badges: badges,
            thumbnail: OTSB4Thumbnail(url: song.thumbnailURL, size: 48, cornerRadius: 10,
                                     isActive: isActive, isPlaying: isPlaying,
                                     isSelected: isSelected, cropToSquare: cropThumbnailToSquare),
            isActive: isActive
        ) {
            if let onMenu { OTSBMoreButton(action: onMenu) }
        }
    }
}

func otsbAlbumBadges(_ album: OTSB4Album) -> [String] {
    var badges: [String] = []
    if album.bookmarkedAt != nil { badges.append("heart.fill") }
    if album.explicit { badges.append("E") }
    if album.downloaded { badges.append("arrow.down.circle.fill") }
    return badges
}

/// LibraryAlbumListItem -> AlbumListItem: subtitle artists • n songs • year; badges
/// bookmarked/explicit/download; trailing more_vert -> AlbumMenu; click album/<id>.
struct OTSBAlbumListRow: View {
    var album: OTSB4Album
    var isActive: Bool = false
    var isPlaying: Bool = false
    var onMenu: () -> Void = {}
    var body: some View {
        var badges: [String] = []
        if album.bookmarkedAt != nil { badges.append("heart.fill") }
        if album.explicit { badges.append("E") }
        if album.downloaded { badges.append("arrow.down.circle.fill") }
        return OTSBListRow(
            title: album.title,
            subtitle: otsbJoinByBullet(album.artistNames.joined(separator: ", "),
                                       otsbNSongs(album.songCount),
                                       album.year.map(String.init)),
            badges: badges,
            thumbnail: OTSB4Thumbnail(url: album.thumbnailURL, size: 48, cornerRadius: 10,
                                     placeholderIcon: "square.stack",
                                     isActive: isActive, isPlaying: isPlaying),
            isActive: isActive
        ) { OTSBMoreButton(action: onMenu) }
    }
}

/// LibraryArtistListItem -> ArtistListItem: circle thumb, subtitle n songs,
/// bookmarked heart badge, trailing more_vert -> ArtistMenu; click artist/<id>.
struct OTSBArtistListRow: View {
    var artist: OTSBArtist
    var onMenu: () -> Void = {}
    var body: some View {
        OTSBListRow(
            title: artist.name,
            subtitle: otsbNSongs(artist.songCount),
            badges: artist.bookmarkedAt != nil ? ["heart.fill"] : [],
            thumbnail: OTSB4Thumbnail(url: artist.thumbnailURL, size: 48, circle: true,
                                     placeholderIcon: "person.crop.circle"),
            isActive: false
        ) { OTSBMoreButton(action: onMenu) }
    }
}

/// GridItem (fillMaxWidth): padding 12, square thumb, Spacer 6, title bodyLarge bold 1 line,
/// subtitle row bodyMedium secondary (badges first). AlbumGridItem subtitle = artists,
/// ArtistGridItem subtitle = n songs + circle thumb.
struct OTSBGridCell: View {
    var title: String
    var subtitle: String
    var badges: [String] = []
    var thumbnailURL: URL? = nil
    var circle: Bool = false
    var placeholderIcon: String = "music.note"
    var isActive: Bool = false
    var isPlaying: Bool = false
    var showPlayOverlay: Bool = false // AlbumPlayButton(visible = !isActive)
    var onPlayOverlay: () -> Void = {}
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                OTSB4Thumbnail(url: thumbnailURL, size: nil, cornerRadius: 8, circle: circle,
                              placeholderIcon: placeholderIcon,
                              isActive: isActive, isPlaying: isPlaying)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                if showPlayOverlay && !isActive {
                    Button(action: onPlayOverlay) {
                        Image(systemName: "play.fill").font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 40, height: 40)
                            .background(Color.otsbAccent, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                }
            }
            Spacer().frame(height: 6)
            Text(title).font(otsbFont(16, .bold)).foregroundStyle(Color.otsbOnSurface)
                .lineLimit(1).truncationMode(.tail)
            HStack(spacing: 4) {
                ForEach(Array(badges.enumerated()), id: \.offset) { _, badge in
                    if badge == "E" {
                        Text("E").font(otsbFont(10, .bold)).foregroundStyle(Color.otsbOnSurfaceVariant)
                            .padding(.horizontal, 3).padding(.vertical, 1)
                            .background(Color.otsbContainer, in: RoundedRectangle(cornerRadius: 3))
                    } else {
                        Image(systemName: badge).font(.system(size: 13))
                            .foregroundStyle(badge == "heart.fill" ? Color.otsbAccent
                                             : Color.otsbOnSurfaceVariant)
                    }
                }
                Text(subtitle).font(otsbFont(14)).foregroundStyle(Color.otsbOnSurfaceVariant)
                    .lineLimit(2).truncationMode(.tail)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// LibraryPlaylistFeatureCard (Items.kt:285): Card surfaceContainerLow shape 26, Row padding 12,
/// 72dp thumb shape 18 (PlaylistThumbnail collage -> first thumb), Spacer 16, title titleMedium
/// bold max2, subtitle bodyMedium onSurfaceVariant max2 (playlistCountText: remote count when
/// songCount==0, else songCount), trailing row padding start 12.
/// NOTE Android bug preserved as intent: LibraryPlaylistListItem/SpotifyLibraryPlaylistListItem
/// build `trailing` (drag handle + more_vert / spotify icon) but never pass it to the card,
/// so it never renders there; we render it (reorder/menu would otherwise be unreachable).
struct OTSBPlaylistCard: View {
    var playlist: OTSBPlaylist
    var showDragHandle: Bool = false
    var trailingIcon: String? = nil // spotify_icon for Spotify rows
    var onMenu: (() -> Void)? = nil
    var placeholderIcon: String {
        switch playlist.name {
        case "Liked": return "heart"              // R.string.liked -> favorite_border
        case "Downloaded": return "arrow.down.circle" // R.string.offline -> offline
        case "Cached": return "clock.arrow.circlepath" // R.string.cached_playlist -> cached
        default: return "list.bullet"             // queue_music
        }
    }
    var subtitle: String {
        if playlist.songCount == 0, let remote = playlist.remoteSongCount {
            return otsbNSongs(remote)
        }
        return otsbNSongs(playlist.songCount)
    }
    var body: some View {
        HStack(spacing: 0) {
            OTSB4Thumbnail(url: playlist.thumbnails.first, size: 72, cornerRadius: 18,
                          placeholderIcon: placeholderIcon)
            Spacer().frame(width: 16)
            VStack(alignment: .leading, spacing: 6) {
                Text(playlist.name).font(otsbFont(16, .bold)).foregroundStyle(Color.otsbOnSurface)
                    .lineLimit(2).truncationMode(.tail)
                Text(subtitle).font(otsbFont(14)).foregroundStyle(Color.otsbOnSurfaceVariant)
                    .lineLimit(2).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                if showDragHandle {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.otsbOnSurfaceVariant)
                        .frame(width: 48, height: 48)
                }
                if let trailingIcon {
                    Image(systemName: trailingIcon).font(.system(size: 20))
                        .foregroundStyle(Color.otsbAccent).frame(width: 36, height: 48)
                }
                if let onMenu { OTSBMoreButton(action: onMenu) }
            }
            .padding(.leading, 12)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.otsbSurface, in: RoundedRectangle(cornerRadius: 26))
    }
}

/// LibraryHeroFavoriteTile (Items.kt:529): expressive shape 38/12/38/38, surfaceContainerHigh,
/// border outlineVariant@0.3, Column padding 20 spacing 20, Row spacing 16: 72dp icon box
/// shape 24/12/24/12 accent@0.16 icon 32 accent; badge SuggestionChip h24 uppercase labelSmall
/// bold, title titleLarge black 1 line, optional subtitle bodyMedium medium.
struct OTSBHeroTile: View {
    var title: String
    var icon: String
    var badgeText: String
    var subtitle: String? = nil
    var accentColor: Color = .otsbAccent
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) {
                ZStack {
                    UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 12,
                                           bottomTrailingRadius: 24, topTrailingRadius: 12)
                        .fill(accentColor.opacity(0.16))
                    Image(systemName: icon).font(.system(size: 28))
                        .foregroundStyle(accentColor)
                }
                .frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text(badgeText.uppercased())
                        .font(otsbFont(11, .bold)).kerning(0.8)
                        .foregroundStyle(Color.otsbOnSurface)
                        .padding(.horizontal, 10).frame(height: 24)
                        .background(Color.otsbContainer, in: Capsule())
                    Text(title).font(otsbFont(22, .black)).foregroundStyle(Color.otsbOnSurface)
                        .lineLimit(1).truncationMode(.tail)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle).font(otsbFont(14, .medium))
                            .foregroundStyle(Color.otsbOnSurfaceVariant)
                            .lineLimit(1).truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.otsbContainer,
                    in: UnevenRoundedRectangle(topLeadingRadius: 38, bottomLeadingRadius: 38,
                                               bottomTrailingRadius: 38, topTrailingRadius: 12))
        .overlay(UnevenRoundedRectangle(topLeadingRadius: 38, bottomLeadingRadius: 38,
                                        bottomTrailingRadius: 38, topTrailingRadius: 12)
            .stroke(Color.otsbOutlineVariant.opacity(0.3), lineWidth: 1))
    }
}

/// LibraryPinnedCollectionTile (Items.kt:639): shape by GridPosition (LEFT 28/28/6/6,
/// RIGHT 6/6/28/28, MIDDLE 6, SINGLE 28), surfaceContainerLow, border outlineVariant@0.4,
/// Column padding 18 spacing 14: icon box shape 16/8/16/8 accent@0.10 padding 10 icon 24,
/// title titleMedium extraBold 1 line, optional subtitle.
struct OTSBPinnedTile: View {
    var title: String
    var icon: String
    var gridPosition: OTSB4GridPosition
    var subtitle: String? = nil
    var accentColor: Color = .otsbAccent
    var shape: UnevenRoundedRectangle {
        switch gridPosition {
        case .left:
            return UnevenRoundedRectangle(topLeadingRadius: 28, bottomLeadingRadius: 28,
                                          bottomTrailingRadius: 6, topTrailingRadius: 6)
        case .right:
            return UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 6,
                                          bottomTrailingRadius: 28, topTrailingRadius: 28)
        case .middle:
            return UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 6,
                                          bottomTrailingRadius: 6, topTrailingRadius: 6)
        case .single:
            return UnevenRoundedRectangle(topLeadingRadius: 28, bottomLeadingRadius: 28,
                                          bottomTrailingRadius: 28, topTrailingRadius: 28)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: icon).font(.system(size: 22))
                .foregroundStyle(accentColor)
                .padding(10)
                .background(accentColor.opacity(0.10),
                            in: UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 8,
                                                       bottomTrailingRadius: 16, topTrailingRadius: 8))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(otsbFont(16, .heavy)).foregroundStyle(Color.otsbOnSurface)
                    .lineLimit(1).truncationMode(.tail)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(otsbFont(14, .medium))
                        .foregroundStyle(Color.otsbOnSurfaceVariant)
                        .lineLimit(1).truncationMode(.tail)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.otsbSurface, in: shape)
        .overlay(shape.stroke(Color.otsbOutlineVariant.opacity(0.4), lineWidth: 1))
    }
}

/// TagsFilterChips (TagChip.kt:177): if allTags non-empty, FlowRow spacing 8 of TagChip
/// (shape 20, bg tagColor@0.35 selected / @0.12, border 2.5/1.5 tagColor, 16dp color dot
/// with white check 12 when selected, name bodyMedium tagColor; padding start8 end12 v6).
struct OTSBTagsFilterChips: View {
    var allTags: [OTSBTag]
    var selectedTags: Set<String>
    var onTagToggle: (OTSBTag) -> Void
    var body: some View {
        if !allTags.isEmpty {
            OTSBFlowLayout(spacing: 8) {
                ForEach(allTags) { tag in
                    let color = Color(otsbTagHex: tag.colorHex)
                    let selected = selectedTags.contains(tag.id)
                    Button { onTagToggle(tag) } label: {
                        HStack(spacing: 6) {
                            ZStack {
                                Circle().fill(color).frame(width: 16, height: 16)
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(Color.white)
                                }
                            }
                            Text(tag.name).font(otsbFont(14)).foregroundStyle(color)
                        }
                        .padding(.leading, 8).padding(.trailing, 12).padding(.vertical, 6)
                        .background(color.opacity(selected ? 0.35 : 0.12),
                                    in: RoundedRectangle(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20)
                            .stroke(color, lineWidth: selected ? 2.5 : 1.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// FlowRow replica (wrapping HStack).
struct OTSBFlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + rowHeight)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
                       cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX; y += rowHeight + spacing; rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Scroll offset tracking for HideOnScrollFAB + scrollToTop anchoring.
struct OTSBScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

// MARK: - FolderFilterBottomSheet.kt (345 lines) + FolderItemExpressive

/// ModalBottomSheet(skipPartiallyExpanded=true, container surfaceContainerHigh, tonal 0,
/// custom drag handle 48x4 onSurfaceVariant@0.4 top16 bottom8). Present via .sheet with
/// detents [.large]; content Column padding h24. Temp selection only applied on Apply.
struct OTSBFolderFilterBottomSheet: View {
    var availableFolders: [String]
    var selectedFolders: Set<String>
    var onDismiss: () -> Void = {}
    var onApply: (Set<String>) -> Void = { _ in }
    @State private var tempSelectedFolders: Set<String>
    @State private var searchQuery: String = ""
    init(availableFolders: [String], selectedFolders: Set<String>,
         onDismiss: @escaping () -> Void = {}, onApply: @escaping (Set<String>) -> Void = { _ in }) {
        self.availableFolders = availableFolders
        self.selectedFolders = selectedFolders
        self.onDismiss = onDismiss
        self.onApply = onApply
        _tempSelectedFolders = State(initialValue: selectedFolders)
    }
    // filteredFolders: blank query -> sorted(); else contains(ignoreCase) then sorted()
    var filteredFolders: [String] {
        if searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
            return availableFolders.sorted()
        }
        return availableFolders
            .filter { $0.localizedCaseInsensitiveContains(searchQuery) }
            .sorted()
    }
    // isAllSelected: availableFolders.isNotEmpty() && temp.size >= available.size
    var isAllSelected: Bool {
        !availableFolders.isEmpty && tempSelectedFolders.count >= availableFolders.count
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // dragHandle
            HStack { Spacer()
                Capsule().fill(Color.otsbOnSurfaceVariant.opacity(0.4))
                    .frame(width: 48, height: 4)
                Spacer()
            }
            .padding(.top, 16).padding(.bottom, 8)
            // Header Expressive
            Text("Filter by folders") // R.string.filter_folders
                .font(otsbFont(28, .black)).kerning(-0.5)
                .foregroundStyle(Color.otsbOnSurface)
            Spacer().frame(height: 8)
            Text(isAllSelected ? "All folders are visible" // R.string.all_folders_visible
                               : "\(tempSelectedFolders.count) Selected folders") // folders_selected
                .font(otsbFont(16, .bold)).foregroundStyle(Color.otsbAccent)
            Spacer().frame(height: 24)
            // Search Expressive: OutlinedTextField shape 24, container surfaceContainerLowest,
            // focused border primary / unfocused outlineVariant, leading search 20,
            // trailing close 20 when query non-empty, singleLine, ImeAction.Search
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 18))
                    .foregroundStyle(Color.otsbOnSurfaceVariant).frame(width: 20, height: 20)
                TextField("Search folders...", text: $searchQuery) // R.string.search_folders
                    .font(otsbFont(16)).foregroundStyle(Color.otsbOnSurface)
                    .submitLabel(.search).autocorrectionDisabled()
                if !searchQuery.isEmpty {
                    Button { searchQuery = "" } label: {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.otsbOnSurfaceVariant)
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .background(Color.otsbSurface, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24)
                .stroke(searchQuery.isEmpty ? Color.otsbOutlineVariant : Color.otsbAccent,
                        lineWidth: 1))
            Spacer().frame(height: 16)
            // Select All Toggle: Surface shape 20, primaryContainer when all selected
            // else surfaceContainerLowest; Row padding 16; icon check_box/check tint
            // primary/onSurfaceVariant; Spacer 16; "All folders" bodyLarge bold weight1;
            // Checkbox(checked=isAllSelected, onCheckedChange=null, checkedColor=primary)
            Button {
                tempSelectedFolders = isAllSelected ? [] : Set(availableFolders)
            } label: {
                HStack(spacing: 0) {
                    Image(systemName: isAllSelected ? "checkmark.square.fill" : "checkmark")
                        .font(.system(size: 22))
                        .foregroundStyle(isAllSelected ? Color.otsbAccent : Color.otsbOnSurfaceVariant)
                    Spacer().frame(width: 16)
                    Text("All folders").font(otsbFont(16, .bold)) // R.string.all_folders
                        .foregroundStyle(Color.otsbOnSurface)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: isAllSelected ? "checkmark.square.fill" : "square")
                        .font(.system(size: 24))
                        .foregroundStyle(isAllSelected ? Color.otsbAccent : Color.otsbOnSurfaceVariant)
                }
                .padding(16)
                .background(isAllSelected ? Color.otsbAccent.opacity(0.22) : Color.otsbSurface,
                            in: RoundedRectangle(cornerRadius: 20))
            }
            .buttonStyle(.plain)
            Spacer().frame(height: 12)
            // Folders List: LazyColumn height 300, clip 24, bg surfaceContainerLowest,
            // contentPadding 8, spacedBy 4
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(filteredFolders, id: \.self) { folder in
                        let isSelected = tempSelectedFolders.contains(folder)
                        OTSBFolderItemExpressive(name: folder, isSelected: isSelected) {
                            if isSelected { tempSelectedFolders.remove(folder) }
                            else { tempSelectedFolders.insert(folder) }
                        }
                    }
                    if filteredFolders.isEmpty {
                        VStack {
                            Text("No folders found") // R.string.no_folders_found
                                .font(otsbFont(14)).foregroundStyle(Color.otsbOnSurfaceVariant)
                        }
                        .frame(maxWidth: .infinity).padding(32)
                    }
                }
                .padding(8)
            }
            .frame(height: 300)
            .background(Color.otsbSurface, in: RoundedRectangle(cornerRadius: 24))
            .clipShape(RoundedRectangle(cornerRadius: 24))
            Spacer().frame(height: 24)
            // Action Buttons: Row spacedBy 12 padding bottom 24; Cancel filledTonal
            // surfaceContainerHighest / Apply primary; both weight1 height56 shape28 bold
            HStack(spacing: 12) {
                Button(action: onDismiss) {
                    Text("Cancel").font(otsbFont(14, .bold)) // R.string.cancel
                        .foregroundStyle(Color.otsbOnSurface)
                        .frame(maxWidth: .infinity).frame(height: 56)
                        .background(Color.otsbContainer, in: RoundedRectangle(cornerRadius: 28))
                }
                .buttonStyle(.plain)
                Button { onApply(tempSelectedFolders) } label: {
                    Text("Apply").font(otsbFont(14, .bold)) // R.string.apply_filter
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity).frame(height: 56)
                        .background(Color.otsbAccent, in: RoundedRectangle(cornerRadius: 28))
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 24)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.otsbContainer) // surfaceContainerHigh
        .presentationDetents([.large]) // skipPartiallyExpanded = true
        .presentationDragIndicator(.hidden)
    }
}

/// FolderItemExpressive: Surface shape16, primary@0.12 when selected else
/// surfaceContainerLowest; Row padding h16 v12; folder icon 24 tint primary/onSurfaceVariant;
/// Spacer16; name bodyMedium bold-if-selected color primary/onSurface 1 line ellipsis weight1;
/// AnimatedVisibility check 18 primary (fade+expand) when selected.
struct OTSBFolderItemExpressive: View {
    var name: String
    var isSelected: Bool
    var onClick: () -> Void = {}
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                Image(systemName: "folder").font(.system(size: 22))
                    .foregroundStyle(isSelected ? Color.otsbAccent : Color.otsbOnSurfaceVariant)
                    .frame(width: 24, height: 24)
                Spacer().frame(width: 16)
                Text(name)
                    .font(otsbFont(14, isSelected ? .bold : .regular))
                    .foregroundStyle(isSelected ? Color.otsbAccent : Color.otsbOnSurface)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isSelected {
                    Image(systemName: "checkmark").font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.otsbAccent).frame(width: 18, height: 18)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(isSelected ? Color.otsbAccent.opacity(0.12) : Color.otsbSurface,
                        in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2), value: isSelected)
    }
}

// MARK: - LibraryAlbumsScreen.kt (351 lines)

/// Prefs: AlbumViewTypeKey GRID, AlbumFilterKey LIKED, AlbumSortTypeKey CREATE_DATE,
/// AlbumSortDescendingKey true, GridItemsSizeKey BIG, YtmSyncKey true, HideExplicitKey false.
/// LaunchedEffect(Unit): if ytmSync viewModel.sync() (IO). Pull refresh: if ytmSync
/// viewModel.refresh(filter). scrollToTop savedStateHandle -> animateScrollToItem(0), reset false.
/// NOTE: sorting/filtering by AlbumFilter happens in ViewModel; config.albums is allAlbums
/// already filtered+sorted — sort/filter prefs only reported + passed to refresh.
struct OTSBLibraryAlbumsScreen: View {
    var config: OTSBLibraryConfig = OTSBLibraryConfig()
    var onDeselect: () -> Void = {}
    var scrollToTop: Binding<Bool> = .constant(false)
    @State private var viewType: OTSBLibraryViewType
    @State private var filter: OTSBAlbumFilter
    @State private var sortType: OTSBAlbumSortType
    @State private var sortDescending: Bool
    init(config: OTSBLibraryConfig = OTSBLibraryConfig(), onDeselect: @escaping () -> Void = {},
         scrollToTop: Binding<Bool> = .constant(false)) {
        self.config = config; self.onDeselect = onDeselect; self.scrollToTop = scrollToTop
        _viewType = State(initialValue: config.albumViewType)
        _filter = State(initialValue: config.albumFilter)
        _sortType = State(initialValue: config.albumSortType)
        _sortDescending = State(initialValue: config.albumSortDescending)
    }
    var albums: [OTSB4Album] { config.albums }
    // filteredAlbums: hideExplicit ? albums.filter { !it.album.explicit } : albums, distinctBy id
    var filteredAlbums: [OTSB4Album] {
        (config.hideExplicit ? albums.filter { !$0.explicit } : albums).otsbDistinctByID(\.id)
    }
    var filterContent: some View {
        HStack(spacing: 0) {
            Spacer().frame(width: 12)
            OTSBCloseFilterChip(label: "Albums", onClick: onDeselect) // R.string.albums
            OTSBChipsRow(
                chips: [(.liked, "Liked", nil), (.library, "Library", nil),
                        (.downloaded, "Downloaded", nil), (.downloadedFull, "Downloaded (Full)", nil)],
                currentValue: filter,
                onValueUpdate: { filter = $0; config.onPreference("albumFilter", $0.rawValue) }
            )
        }
    }
    var headerContent: some View {
        HStack(spacing: 0) {
            OTSBSortHeader(sortType: sortType, sortDescending: sortDescending,
                           onSortTypeChange: { sortType = $0
                               config.onPreference("albumSortType", $0.rawValue) },
                           onSortDescendingChange: { sortDescending = $0
                               config.onPreference("albumSortDescending", "\($0)") },
                           sortTypeText: { $0.otsbLabel })
            Spacer()
            Text(otsbPlural(albums.count, "album", "albums")) // R.plurals.n_album
                .font(otsbFont(14, .semibold)).foregroundStyle(Color.otsbOnSurfaceVariant)
            Button {
                viewType = viewType.toggle()
                config.onPreference("albumViewType", viewType.rawValue)
            } label: {
                // LIST -> R.drawable.list, GRID -> R.drawable.grid_view (icon of current type)
                Image(systemName: viewType == .list ? "list.bullet" : "square.grid.2x2")
                    .font(.system(size: 22)).foregroundStyle(Color.otsbOnSurface)
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            .padding(.leading, 6).padding(.trailing, 6)
        }
        .padding(.leading, 16)
    }
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    filterContent.id("filter")   // item(key="filter", HEADER)
                    headerContent.id("header")   // item(key="header", HEADER)
                    // Empty check is on UNfiltered albums (literal): all-explicit-hidden
                    // shows neither placeholder nor rows.
                    if albums.isEmpty {
                        OTSBEmptyPlaceholder(icon: "square.stack",
                                             text: "Library albums will show up here")
                    }
                    if viewType == .list {
                        ForEach(filteredAlbums) { album in
                            OTSBAlbumListRow(album: album,
                                             isActive: album.id == config.mediaAlbumId,
                                             isPlaying: config.isPlaying,
                                             onMenu: { config.showAlbumMenu(album) })
                                .contentShape(Rectangle())
                                .onTapGesture { config.navigate("album/\(album.id)") }
                        }
                    } else {
                        // GridCells.Adaptive(minSize = 128 + (BIG ? 24 : -24))
                        LazyVGrid(columns: [GridItem(.adaptive(
                            minimum: 128 + (config.gridItemSize == .big ? 24 : -24)), spacing: 0)],
                                  spacing: 0) {
                            ForEach(filteredAlbums) { album in
                                OTSBGridCell(title: album.title,
                                             subtitle: album.artistNames.joined(separator: ", "),
                                             badges: otsbAlbumBadges(album), thumbnailURL: album.thumbnailURL,
                                             placeholderIcon: "square.stack",
                                             isActive: album.id == config.mediaAlbumId,
                                             isPlaying: config.isPlaying,
                                             showPlayOverlay: true,
                                             onPlayOverlay: { config.playAlbumRadio(album) })
                                    .contentShape(Rectangle())
                                    .otsbCombinedClickable(
                                        onClick: { config.navigate("album/\(album.id)") },
                                        onLongClick: { config.showAlbumMenu(album) })
                            }
                        }
                    }
                }
                .otsbPlayerAwareBottomPadding()
            }
            .background(Color.otsbBackground)
            .refreshable { if config.ytmSync { config.refreshAlbums(filter) } }
            .task { if config.ytmSync { config.syncAlbums() } } // LaunchedEffect(Unit)
            .onChange(of: scrollToTop.wrappedValue) { _, value in
                if value {
                    withAnimation { proxy.scrollTo("filter", anchor: .top) }
                    scrollToTop.wrappedValue = false
                }
            }
        }
    }
}

// MARK: - LibraryArtistsScreen.kt (330 lines)

/// Prefs: ArtistViewTypeKey GRID, ArtistFilterKey LIKED, ArtistSortTypeKey CREATE_DATE,
/// ArtistSortDescendingKey true, GridItemsSizeKey BIG, YtmSyncKey true (no hideExplicit).
/// LaunchedEffect(Unit): if ytmSync sync(). Pull: if ytmSync refresh(filter).
/// Header count only when artists != nil (artists?.let); body treats nil as empty.
struct OTSBLibraryArtistsScreen: View {
    var config: OTSBLibraryConfig = OTSBLibraryConfig()
    var onDeselect: () -> Void = {}
    var scrollToTop: Binding<Bool> = .constant(false)
    @State private var viewType: OTSBLibraryViewType
    @State private var filter: OTSBArtistFilter
    @State private var sortType: OTSBArtistSortType
    @State private var sortDescending: Bool
    init(config: OTSBLibraryConfig = OTSBLibraryConfig(), onDeselect: @escaping () -> Void = {},
         scrollToTop: Binding<Bool> = .constant(false)) {
        self.config = config; self.onDeselect = onDeselect; self.scrollToTop = scrollToTop
        _viewType = State(initialValue: config.artistViewType)
        _filter = State(initialValue: config.artistFilter)
        _sortType = State(initialValue: config.artistSortType)
        _sortDescending = State(initialValue: config.artistSortDescending)
    }
    var artists: [OTSBArtist] { config.artists ?? [] }
    var filterContent: some View {
        HStack(spacing: 0) {
            Spacer().frame(width: 12)
            OTSBCloseFilterChip(label: "Artists", onClick: onDeselect) // R.string.artists
            OTSBChipsRow(
                chips: [(.liked, "Liked", nil), (.library, "Library", nil)],
                currentValue: filter,
                onValueUpdate: { filter = $0; config.onPreference("artistFilter", $0.rawValue) }
            )
        }
    }
    var headerContent: some View {
        HStack(spacing: 0) {
            OTSBSortHeader(sortType: sortType, sortDescending: sortDescending,
                           onSortTypeChange: { sortType = $0
                               config.onPreference("artistSortType", $0.rawValue) },
                           onSortDescendingChange: { sortDescending = $0
                               config.onPreference("artistSortDescending", "\($0)") },
                           sortTypeText: { $0.otsbLabel })
            Spacer()
            if let artists = config.artists {
                Text(otsbPlural(artists.count, "artist", "artists")) // R.plurals.n_artist
                    .font(otsbFont(14, .semibold)).foregroundStyle(Color.otsbOnSurfaceVariant)
            }
            Button {
                viewType = viewType.toggle()
                config.onPreference("artistViewType", viewType.rawValue)
            } label: {
                Image(systemName: viewType == .list ? "list.bullet" : "square.grid.2x2")
                    .font(.system(size: 22)).foregroundStyle(Color.otsbOnSurface)
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            .padding(.leading, 6).padding(.trailing, 6)
        }
        .padding(.leading, 16)
    }
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    filterContent.id("filter")
                    headerContent.id("header")
                    if artists.isEmpty {
                        OTSBEmptyPlaceholder(icon: "person.crop.circle", // R.drawable.artist
                                             text: "Library artists will show up here")
                    }
                    if viewType == .list {
                        ForEach(artists.otsbDistinctByID(\.id)) { artist in
                            OTSBArtistListRow(artist: artist,
                                              onMenu: { config.showArtistMenu(artist) })
                                .contentShape(Rectangle())
                                .onTapGesture { config.navigate("artist/\(artist.id)") }
                        }
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(
                            minimum: 128 + (config.gridItemSize == .big ? 24 : -24)), spacing: 0)],
                                  spacing: 0) {
                            ForEach(artists.otsbDistinctByID(\.id)) { artist in
                                OTSBGridCell(title: artist.name,
                                             subtitle: otsbNSongs(artist.songCount),
                                             badges: artist.bookmarkedAt != nil ? ["heart.fill"] : [],
                                             thumbnailURL: artist.thumbnailURL, circle: true,
                                             placeholderIcon: "person.crop.circle")
                                    .contentShape(Rectangle())
                                    .otsbCombinedClickable(
                                        onClick: { config.navigate("artist/\(artist.id)") },
                                        onLongClick: { config.showArtistMenu(artist) })
                            }
                        }
                    }
                }
                .otsbPlayerAwareBottomPadding()
            }
            .background(Color.otsbBackground)
            .refreshable { if config.ytmSync { config.refreshArtists(filter) } }
            .task { if config.ytmSync { config.syncArtists() } }
            .onChange(of: scrollToTop.wrappedValue) { _, value in
                if value {
                    withAnimation { proxy.scrollTo("filter", anchor: .top) }
                    scrollToTop.wrappedValue = false
                }
            }
        }
    }
}

// MARK: - LibrarySongsScreen.kt (378 lines)

/// Prefs: SongSortTypeKey CREATE_DATE, SongSortDescendingKey true, SongFilterKey LIKED,
/// YtmSyncKey true, HideExplicitKey false, SwipeToSongKey false, CropThumbnailToSquareKey false.
/// LaunchedEffect(Unit): if ytmSync, LIKED->syncLikedSongs, LIBRARY->syncLibrarySongs,
/// DOWNLOADED->nothing. Pull: if ytmSync refresh(filter). ItemWrapper selection state is
/// local (selectedIds); wrappedSongs = all songs, filteredSongs hides explicit.
struct OTSBLibrarySongsScreen: View {
    var config: OTSBLibraryConfig = OTSBLibraryConfig()
    var onDeselect: () -> Void = {}
    var scrollToTop: Binding<Bool> = .constant(false)
    @State private var filter: OTSBSongFilter
    @State private var sortType: OTSBSongSortType
    @State private var sortDescending: Bool
    @State private var selection: Bool = false
    @State private var selectedIds: Set<String> = []
    @State private var hapticTrigger: Int = 0
    @State private var fabVisible: Bool = true
    @State private var lastScrollOffset: CGFloat = 0
    init(config: OTSBLibraryConfig = OTSBLibraryConfig(), onDeselect: @escaping () -> Void = {},
         scrollToTop: Binding<Bool> = .constant(false)) {
        self.config = config; self.onDeselect = onDeselect; self.scrollToTop = scrollToTop
        _filter = State(initialValue: config.songFilter)
        _sortType = State(initialValue: config.songSortType)
        _sortDescending = State(initialValue: config.songSortDescending)
    }
    var songs: [OTSBSong] { config.songs }
    var filteredSongs: [OTSBSong] {
        config.hideExplicit ? songs.filter { !$0.explicit } : songs
    }
    var selectedCount: Int { songs.filter { selectedIds.contains($0.id) }.count }
    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // item(key="filter", HEADER): Spacer12 + close chip "Songs" + ChipsRow
                        HStack(spacing: 0) {
                            Spacer().frame(width: 12)
                            OTSBCloseFilterChip(label: "Songs", onClick: onDeselect)
                            OTSBChipsRow(
                                chips: [(.liked, "Liked", nil), (.library, "Library", nil),
                                        (.downloaded, "Downloaded", nil)],
                                currentValue: filter,
                                onValueUpdate: { filter = $0
                                    config.onPreference("songFilter", $0.rawValue) }
                            )
                        }
                        .id("filter")
                        // item(key="header", HEADER)
                        headerRow.id("header")
                        // itemsIndexed(filteredSongs, key=song.id, CONTENT_TYPE_SONG)
                        ForEach(Array(filteredSongs.enumerated()), id: \.element.id) { index, song in
                            OTSBSongRow(song: song, showInLibraryIcon: true,
                                        isActive: song.id == config.mediaSongId,
                                        isPlaying: config.isPlaying,
                                        isSelected: selectedIds.contains(song.id) && selection,
                                        cropThumbnailToSquare: config.cropThumbnailToSquare,
                                        onMenu: { config.showSongMenu(song) })
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                                .otsbCombinedClickable(onClick: {
                                    if !selection {
                                        if song.id == config.mediaSongId {
                                            config.togglePlayPause()
                                        } else {
                                            // Literal: items = ALL songs, startIndex = index in
                                            // FILTERED list (Android index mismatch preserved).
                                            config.playQueue(OTSBQueue(title: "All songs",
                                                                       songs: songs,
                                                                       startIndex: index))
                                        }
                                    } else {
                                        if selectedIds.contains(song.id) {
                                            selectedIds.remove(song.id)
                                        } else { selectedIds.insert(song.id) }
                                    }
                                }, onLongClick: {
                                    hapticTrigger += 1 // HapticFeedbackType.LongPress
                                    if !selection { selection = true }
                                    selectedIds = [song.id] // clear previous, select current
                                })
                                // swipeEnabled: SwipeToSongBox (queue actions parent-side)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    if config.swipeToSong {
                                        Button { config.showSongMenu(song) } label: {
                                            Label("More", systemImage: "ellipsis")
                                        }
                                    }
                                }
                        }
                    }
                    .otsbPlayerAwareBottomPadding()
                    .background(GeometryReader { geo in
                        Color.clear.preference(key: OTSBScrollOffsetKey.self,
                                               value: geo.frame(in: .named("otsbSongs")).minY)
                    })
                }
                .coordinateSpace(name: "otsbSongs")
                .onPreferenceChange(OTSBScrollOffsetKey.self) { offset in
                    // HideOnScrollFAB: hide scrolling down, show scrolling up / at top
                    if offset < lastScrollOffset - 8 { fabVisible = false }
                    else if offset > lastScrollOffset + 8 || offset >= 0 { fabVisible = true }
                    lastScrollOffset = offset
                }
                // HideOnScrollFAB(visible = songs.isNotEmpty(), icon=shuffle):
                // playQueue(ListQueue("All songs", songs.shuffled()))
                if !songs.isEmpty && fabVisible {
                    Button {
                        config.playQueue(OTSBQueue(title: "All songs", songs: songs.shuffled()))
                    } label: {
                        Image(systemName: "shuffle").font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .frame(width: 56, height: 56)
                            .background(Color.otsbAccent,
                                        in: RoundedRectangle(cornerRadius: 16))
                            .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 16).padding(.bottom, 168)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .background(Color.otsbBackground)
            .animation(.easeInOut(duration: 0.2), value: fabVisible)
            .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTrigger)
            .refreshable { if config.ytmSync { config.refreshSongs(filter) } }
            .task {
                if config.ytmSync {
                    switch filter {
                    case .liked: config.syncLikedSongs()
                    case .library: config.syncLibrarySongs()
                    case .downloaded: break // else -> return@LaunchedEffect
                    }
                }
            }
            .onChange(of: scrollToTop.wrappedValue) { _, value in
                if value {
                    withAnimation { proxy.scrollTo("filter", anchor: .top) }
                    scrollToTop.wrappedValue = false
                }
            }
        }
    }
    @ViewBuilder var headerRow: some View {
        HStack(spacing: 0) {
            if selection {
                let count = selectedCount
                Button { selection = false } label: { // close: exits selection, keeps flags
                    Image(systemName: "xmark").font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.otsbOnSurface).frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                Text(otsbNSongs(count)).font(otsbFont(16)) // R.plurals.n_song
                    .foregroundStyle(Color.otsbOnSurface)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    // count == wrappedSongs.size -> deselect all, else select all (ALL songs,
                    // including explicit-hidden ones — literal)
                    if count == songs.count { selectedIds = [] }
                    else { selectedIds = Set(songs.map(\.id)) }
                } label: {
                    Image(systemName: count == songs.count ? "xmark.circle" : "checkmark.circle")
                        .font(.system(size: 22)).foregroundStyle(Color.otsbOnSurface)
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                Button {
                    config.showSelectionSongMenu(
                        songs.filter { selectedIds.contains($0.id) },
                        { selection = false }) // clearAction
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.otsbOnSurface).frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 0) {
                    OTSBSortHeader(sortType: sortType, sortDescending: sortDescending,
                                   onSortTypeChange: { sortType = $0
                                       config.onPreference("songSortType", $0.rawValue) },
                                   onSortDescendingChange: { sortDescending = $0
                                       config.onPreference("songSortDescending", "\($0)") },
                                   sortTypeText: { $0.otsbLabel })
                    Spacer()
                    Text(otsbNSongs(songs.count)) // unfiltered count, literal
                        .font(otsbFont(14, .semibold))
                        .foregroundStyle(Color.otsbOnSurfaceVariant)
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

// MARK: - LibraryPlaylistsScreen.kt (556 lines) + PlaylistShortcutEntry/ControlCard/ShortcutGrid/SectionHeaderCard

struct OTSBPlaylistShortcutEntry: Identifiable {
    var id: String { route }
    var title: String
    var icon: String // @DrawableRes iconRes
    var route: String
    var accentColor: Color
}

/// Prefs: PlaylistSortTypeKey CUSTOM, PlaylistSortDescendingKey true, PlaylistTagsFilterKey "",
/// ShowLiked/Downloaded/Top/CachedPlaylistKey true, YtmSyncKey true.
/// visiblePlaylists: name !contains "episode"(ignoreCase) && (no tags || id in filteredIds).
/// Auto playlists AUTO_LIKED/DOWNLOADED/TOP/CACHED_PLAYLISTS (isEditable=false, songCount=0)
/// only feed shortcut titles. Reorder: CUSTOM sort && no tag filter && lock toggled on;
/// drag persists setPlaylistCustomOrder(id,index) for all visible. LaunchedEffect(ytmSync,
/// allowSyncing): sync(). Pull: same guard. initialTextFieldValue is unused in source body.
struct OTSBLibraryPlaylistsScreen<FilterContent: View>: View {
    var config: OTSBLibraryConfig = OTSBLibraryConfig()
    var allowSyncing: Bool = true
    var initialTextFieldValue: String? = nil
    var scrollToTop: Binding<Bool> = .constant(false)
    @ViewBuilder var filterContent: () -> FilterContent
    @State private var sortType: OTSBPlaylistSortType
    @State private var sortDescending: Bool
    @State private var reorderEnabled: Bool = false // rememberSaveable
    @State private var mutableVisiblePlaylists: [OTSBPlaylist] = []
    @State private var dragInfo: (from: Int, to: Int)? = nil
    init(config: OTSBLibraryConfig = OTSBLibraryConfig(), allowSyncing: Bool = true,
         initialTextFieldValue: String? = nil, scrollToTop: Binding<Bool> = .constant(false),
         @ViewBuilder filterContent: @escaping () -> FilterContent) {
        self.config = config; self.allowSyncing = allowSyncing
        self.initialTextFieldValue = initialTextFieldValue; self.scrollToTop = scrollToTop
        self.filterContent = filterContent
        _sortType = State(initialValue: config.playlistSortType)
        _sortDescending = State(initialValue: config.playlistSortDescending)
    }
    var selectedTagIds: Set<String> {
        Set(config.playlistTagsFilter.split(separator: ",")
            .map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
    }
    var visiblePlaylists: [OTSBPlaylist] {
        config.playlists.filter { playlist in
            let matchesName = !playlist.name.localizedCaseInsensitiveContains("episode")
            let matchesTags = selectedTagIds.isEmpty
                || config.filteredPlaylistIds.contains(playlist.id)
            return matchesName && matchesTags
        }
    }
    var shortcuts: [OTSBPlaylistShortcutEntry] {
        var entries: [OTSBPlaylistShortcutEntry] = []
        if config.showLikedPlaylist {
            entries.append(.init(title: "Liked", icon: "heart.fill",
                                 route: "auto_playlist/liked", accentColor: .otsbAccent)) // error
        }
        if config.showDownloadedPlaylist {
            entries.append(.init(title: "Downloaded", icon: "arrow.down.circle",
                                 route: "auto_playlist/downloaded", accentColor: .otsbAccent)) // primary
        }
        if config.showCachedPlaylist {
            entries.append(.init(title: "Cached", icon: "clock.arrow.circlepath",
                                 route: "cache_playlist/cached",
                                 accentColor: Color.white.opacity(0.75))) // tertiary
        }
        if config.showTopPlaylist {
            entries.append(.init(title: "My top \(config.topSize)",
                                 icon: "chart.line.uptrend.xyaxis",
                                 route: "top_playlist/\(config.topSize)",
                                 accentColor: Color.white.opacity(0.85))) // secondary
        }
        return entries
    }
    var canEnterReorderMode: Bool { sortType == .custom && selectedTagIds.isEmpty }
    var canReorderPlaylists: Bool { canEnterReorderMode && reorderEnabled }
    var summary: String { otsbPlural(visiblePlaylists.count, "playlist", "playlists") }
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) { // verticalArrangement spacedBy(14)
                    filterContent().id("filter") // item(key="filter")
                    // item(key="controls")
                    OTSBPlaylistControlCard(summary: summary,
                                            canEnterReorderMode: canEnterReorderMode,
                                            reorderEnabled: reorderEnabled,
                                            onToggleReorder: { reorderEnabled.toggle() }) {
                        OTSBSortHeader(sortType: sortType, sortDescending: sortDescending,
                                       onSortTypeChange: { sortType = $0
                                           config.onPreference("playlistSortType", $0.rawValue) },
                                       onSortDescendingChange: { sortDescending = $0
                                           config.onPreference("playlistSortDescending", "\($0)") },
                                       sortTypeText: { $0.otsbLabel })
                            .frame(maxWidth: .infinity, alignment: .leading) // Modifier.weight(1f)
                    }
                    if !shortcuts.isEmpty {
                        OTSBPlaylistShortcutGrid(entries: shortcuts,
                                                 onClick: { config.navigate($0) })
                            .padding(.horizontal, 16) // item(key="shortcuts")
                    }
                    OTSBPlaylistSectionHeaderCard(title: "Playlists", supportingText: summary)
                        .padding(.horizontal, 16) // item(key="playlist_section_header")
                    if canReorderPlaylists {
                        ForEach(mutableVisiblePlaylists) { playlist in
                            playlistRow(playlist, showDragHandle: true)
                                .draggable(playlist.id)
                                .dropDestination(for: String.self) { items, _ in
                                    guard let draggedId = items.first,
                                          let from = mutableVisiblePlaylists
                                              .firstIndex(where: { $0.id == draggedId }),
                                          let to = mutableVisiblePlaylists
                                              .firstIndex(where: { $0.id == playlist.id })
                                    else { return false }
                                    dragInfo = (dragInfo?.from ?? from, to)
                                    mutableVisiblePlaylists.otsbMove(from: from, to: to)
                                    // drag-end: database.transaction setPlaylistCustomOrder
                                    config.onReorderPlaylists(mutableVisiblePlaylists.map(\.id))
                                    dragInfo = nil
                                    return true
                                }
                        }
                    } else {
                        ForEach(visiblePlaylists) { playlist in
                            playlistRow(playlist, showDragHandle: false)
                        }
                    }
                }
                .otsbPlayerAwareBottomPadding()
            }
            .background(Color.otsbBackground)
            .refreshable { if config.ytmSync && allowSyncing { config.syncPlaylists() } }
            .task { if config.ytmSync && allowSyncing { config.syncPlaylists() } }
            .onAppear { mutableVisiblePlaylists = visiblePlaylists }
            .onChange(of: visiblePlaylists.map(\.id)) { _, _ in
                if !canReorderPlaylists || dragInfo == nil {
                    mutableVisiblePlaylists = visiblePlaylists
                }
            }
            .onChange(of: canEnterReorderMode) { _, canEnter in
                if !canEnter { reorderEnabled = false }
            }
            .onChange(of: scrollToTop.wrappedValue) { _, value in
                if value {
                    withAnimation { proxy.scrollTo("filter", anchor: .top) }
                    scrollToTop.wrappedValue = false
                }
            }
        }
    }
    func playlistRow(_ playlist: OTSBPlaylist, showDragHandle: Bool) -> some View {
        // LibraryPlaylistListItem: open online_playlist/<browseId> when !isEditable &&
        // songCount==0 && remoteSongCount != 0, else local_playlist/<id>; menu PlaylistMenu
        // when isEditable || songCount != 0, else YouTubePlaylistMenu (browseId required).
        OTSBPlaylistCard(playlist: playlist, showDragHandle: showDragHandle, onMenu: {
            if playlist.isEditable || playlist.songCount != 0 {
                config.showPlaylistMenu(playlist)
            } else if playlist.browseId != nil {
                config.showYouTubePlaylistMenu(playlist)
            }
        })
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
        .onTapGesture {
            if !playlist.isEditable && playlist.songCount == 0
                && (playlist.remoteSongCount ?? 0) != 0 {
                config.navigate("online_playlist/\(playlist.browseId ?? "")")
            } else {
                config.navigate("local_playlist/\(playlist.id)")
            }
        }
    }
}

/// PlaylistControlCard: Card surfaceContainerHigh shapes.large padding h16; Row spacedBy8
/// padding h14 v10: controls(weight1), summary labelMedium onSurfaceVariant, lock IconButton
/// 36 (lock_open when reorderEnabled else lock) only when canEnterReorderMode.
struct OTSBPlaylistControlCard<Controls: View>: View {
    var summary: String
    var canEnterReorderMode: Bool
    var reorderEnabled: Bool
    var onToggleReorder: () -> Void = {}
    @ViewBuilder var controls: () -> Controls
    var body: some View {
        HStack(spacing: 8) {
            controls()
            Text(summary).font(otsbFont(12, .medium))
                .foregroundStyle(Color.otsbOnSurfaceVariant)
            if canEnterReorderMode {
                Button(action: onToggleReorder) {
                    Image(systemName: reorderEnabled ? "lock.open" : "lock")
                        .font(.system(size: 20)).foregroundStyle(Color.otsbOnSurface)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Color.otsbContainer, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }
}

/// PlaylistShortcutGrid: BoxWithConstraints adaptive columns (minColumnWidth 160, min 2,
/// max 6); Column spacedBy12: hero = first entry (badge "✦"), remaining chunked(columns)
/// Rows spacedBy4, GridPosition SINGLE/LEFT/RIGHT/MIDDLE, spacers fill short rows.
/// combinedClickable click/longClick (longClick default no-op at call site).
struct OTSBPlaylistShortcutGrid: View {
    var entries: [OTSBPlaylistShortcutEntry]
    var onClick: (String) -> Void = { _ in }
    var onLongClick: (String) -> Void = { _ in }
    var body: some View {
        if !entries.isEmpty {
            GeometryReader { geo in
                let columns = otsbAdaptiveColumns(width: geo.size.width)
                VStack(spacing: 12) {
                    let hero = entries[0]
                    OTSBHeroTile(title: hero.title, icon: hero.icon, badgeText: "\u{2726}",
                                 accentColor: hero.accentColor)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .otsbCombinedClickable(onClick: { onClick(hero.route) },
                                               onLongClick: { onLongClick(hero.route) })
                    let rows = Array(entries.dropFirst()).otsbChunked(columns)
                    ForEach(0..<rows.count, id: \.self) { rowIndex in
                        let rowEntries = rows[rowIndex]
                        HStack(spacing: 4) {
                            ForEach(Array(rowEntries.enumerated()), id: \.element.id) { index, entry in
                                let position: OTSB4GridPosition =
                                    rowEntries.count == 1 ? .single
                                    : index == 0 ? .left
                                    : index == rowEntries.count - 1 ? .right : .middle
                                OTSBPinnedTile(title: entry.title, icon: entry.icon,
                                               gridPosition: position,
                                               accentColor: entry.accentColor)
                                    .frame(maxWidth: .infinity)
                                    .contentShape(Rectangle())
                                    .otsbCombinedClickable(onClick: { onClick(entry.route) },
                                                           onLongClick: { onLongClick(entry.route) })
                            }
                            if rowEntries.count < columns {
                                ForEach(0..<(columns - rowEntries.count), id: \.self) { _ in
                                    Spacer().frame(maxWidth: .infinity)
                                }
                            }
                        }
                    }
                }
            }
            .frame(height: otsbShortcutGridHeight(entryCount: entries.count))
        }
    }
}

/// ResponsiveLayoutUtils.calculateAdaptiveColumns(maxWidth, minColumnWidth=160, min=2, max=6).
func otsbAdaptiveColumns(width: CGFloat) -> Int {
    min(6, max(2, Int(width / 160)))
}
/// Height estimate for GeometryReader-hosted shortcut grid (hero ~112 + rows ~118 + spacing).
func otsbShortcutGridHeight(entryCount: Int) -> CGFloat {
    guard entryCount > 0 else { return 0 }
    let rows = Int(ceil(Double(entryCount - 1) / 2.0))
    return 112 + CGFloat(rows) * (118 + 12)
}

/// PlaylistSectionHeaderCard: Card surfaceContainerHigh shapes.large; Row padding h18 v14:
/// title titleLarge bold weight1, supportingText bodyMedium onSurfaceVariant.
struct OTSBPlaylistSectionHeaderCard: View {
    var title: String
    var supportingText: String
    var body: some View {
        HStack(spacing: 0) {
            Text(title).font(otsbFont(22, .bold)).foregroundStyle(Color.otsbOnSurface)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(supportingText).font(otsbFont(14))
                .foregroundStyle(Color.otsbOnSurfaceVariant)
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(Color.otsbContainer, in: RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - LibrarySpotifyPlaylistsScreen.kt (100 lines)

/// ExpressivePullToRefreshBox(isRefreshing, refreshPlaylists) + LazyColumn spacedBy12,
/// player-aware insets. Header item: Column padding h16 v8: "Spotify Playlist" titleLarge
/// bold padding bottom12, then parent filterContent. Empty: bodyMedium onBackground@0.7
/// padding v16 h16 "No Spotify playlists found". Rows SpotifyLibraryPlaylistListItem
/// (feature card, no horizontal padding in source, click spotify_playlist/<id>).
struct OTSBLibrarySpotifyPlaylistsScreen<FilterContent: View>: View {
    var config: OTSBLibraryConfig = OTSBLibraryConfig()
    @ViewBuilder var filterContent: () -> FilterContent
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Spotify Playlist") // R.string.spotify_playlists
                        .font(otsbFont(22, .bold)).foregroundStyle(Color.otsbOnSurface)
                        .padding(.bottom, 12)
                    filterContent()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .id("spotify_filters")
                if config.spotifyPlaylists.isEmpty {
                    Text("No Spotify playlists found") // R.string.spotify_no_sources
                        .font(otsbFont(14))
                        .foregroundStyle(Color.otsbOnSurface.opacity(0.7))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 16).padding(.horizontal, 16)
                        .id("spotify_empty")
                }
                ForEach(config.spotifyPlaylists) { playlist in
                    // toLibraryPlaylist(): id SPOTIFY_PLAYLIST_<id>, remoteSongCount=tracks,
                    // songCount=tracks, thumbnails=images; trailing spotify icon (see card note)
                    OTSBPlaylistCard(
                        playlist: OTSBPlaylist(id: "SPOTIFY_PLAYLIST_\(playlist.id)",
                                               name: playlist.name,
                                               songCount: playlist.tracksTotal,
                                               thumbnails: playlist.imageURLs.isEmpty
                                                   ? [playlist.thumbnailURL].compactMap { $0 }
                                                   : playlist.imageURLs,
                                               remoteSongCount: playlist.tracksTotal,
                                               isEditable: false),
                        trailingIcon: "music.note.list")
                        .contentShape(Rectangle())
                        .onTapGesture { config.navigate("spotify_playlist/\(playlist.id)") }
                }
            }
            .otsbPlayerAwareBottomPadding()
        }
        .background(Color.otsbBackground)
        .refreshable { config.refreshSpotifyPlaylists() }
    }
}

// MARK: - LocalSongsScreen.kt (585 lines) + LocalDeviceHeader/PermissionCard/EmptySongsCard/ScanningDialog

/// iOS-IMPOSSIBLE as Android: READ_MEDIA_AUDIO / READ_EXTERNAL_STORAGE runtime permission,
/// MediaStore scan (LocalMediaScanner), content:// URIs. Parent injects permission state,
/// request, scan + folder listing (MPMediaLibrary / imported files); UI/flow replicated 1:1.
/// selectedFolders pref SelectedLocalFoldersKey; "Todas" sentinel = all folders.
/// Auto-scan once on entry only if permission granted AND local library empty; else just
/// list available folders. Songs filtered by parent-folder name of song.localPath.
struct OTSBLocalSongsScreen: View {
    var config: OTSBLibraryConfig = OTSBLibraryConfig()
    var onDeselect: () -> Void = {}
    @State private var selectedFolders: Set<String>
    @State private var showFilterSheet: Bool = false
    @State private var showScanningPopup: Bool = false
    @State private var hasPermission: Bool
    @State private var isScanning: Bool = false
    @State private var availableFolders: [String]
    @State private var hapticTrigger: Int = 0
    init(config: OTSBLibraryConfig = OTSBLibraryConfig(), onDeselect: @escaping () -> Void = {}) {
        self.config = config; self.onDeselect = onDeselect
        _selectedFolders = State(initialValue: config.selectedLocalFolders)
        _hasPermission = State(initialValue: config.hasAudioPermission)
        _availableFolders = State(initialValue: config.availableLocalFolders)
    }
    var allSongs: [OTSBSong] { config.localSongs }
    var songs: [OTSBSong] {
        if selectedFolders.isEmpty || selectedFolders.contains("Todas") { return allSongs }
        return allSongs.filter { song in
            guard let folder = otsbExtractFolderName(fromLocalPath: song.localPath)
            else { return false }
            return selectedFolders.contains(folder)
        }
    }
    func scan() {
        if !hasPermission || isScanning { return }
        isScanning = true
        config.scanLocalMusic(selectedFolders) { folders in
            availableFolders = folders
            isScanning = false
        }
    }
    var body: some View {
        ZStack {
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        if !hasPermission {
                            OTSBLocalPermissionCard {
                                config.requestAudioPermission { granted in
                                    hasPermission = granted
                                    if granted { scan() }
                                }
                            }
                        } else if songs.isEmpty && !isScanning {
                            OTSBLocalEmptySongsCard(
                                isFiltered: !selectedFolders.isEmpty
                                    && !selectedFolders.contains("Todas"),
                                onScan: { scan() })
                        }
                        ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                            OTSBSongRow(song: song,
                                        isActive: config.mediaSongId == song.id,
                                        isPlaying: config.isPlaying,
                                        onMenu: { config.showSongMenu(song) })
                                .contentShape(Rectangle())
                                .otsbCombinedClickable(onClick: {
                                    // NOTE: no togglePlayPause branch here (unlike Songs screen)
                                    config.playQueue(OTSBQueue(title: "On device",
                                                               songs: songs, startIndex: index))
                                }, onLongClick: {
                                    hapticTrigger += 1
                                    config.showSongMenu(song)
                                })
                        }
                    } header: {
                        // stickyHeader(key="filter", HEADER)
                        OTSBLocalDeviceHeader(
                            hasPermission: hasPermission,
                            selectedFolders: selectedFolders,
                            availableFolders: availableFolders,
                            isScanning: isScanning,
                            onCloseFilter: onDeselect,
                            onFilterFoldersClick: {
                                if !availableFolders.isEmpty {
                                    showFilterSheet = true
                                } else {
                                    showScanningPopup = true
                                    scan()
                                }
                            },
                            onScanClick: {
                                showScanningPopup = true
                                scan()
                            })
                            .frame(maxWidth: .infinity)
                            .background(Color.otsbBackground)
                    }
                }
                .otsbPlayerAwareBottomPadding()
            }
            .background(Color.otsbBackground)
            // ScanningDialog (BasicAlertDialog) overlay
            if showScanningPopup {
                OTSBScanningDialog(isScanning: isScanning,
                                   onDismiss: { showScanningPopup = false },
                                   onRescan: { scan() })
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTrigger)
        // AnimatedVisibility(folder sheet) -> .sheet
        .sheet(isPresented: $showFilterSheet) {
            OTSBFolderFilterBottomSheet(
                availableFolders: availableFolders,
                selectedFolders: selectedFolders,
                onDismiss: { showFilterSheet = false },
                onApply: { selected in
                    selectedFolders = selected
                    config.onSelectedLocalFoldersChange(selected)
                    showFilterSheet = false
                })
        }
        .task { // LaunchedEffect(Unit) auto-scan-once
            if hasPermission {
                if allSongs.isEmpty {
                    scan()
                } else {
                    config.listAvailableLocalFolders { availableFolders = $0 }
                }
            }
        }
    }
}

/// LocalDeviceHeader: Surface animated color (primaryContainer@0.25 scanning /
/// surfaceContainerLow) + animated corner 36/28, tonal 3, padding h14 v10; Column
/// padding12 spacedBy12: Row spacedBy12 [FilterChip weight1 "On device" titleSmall bold,
/// selected primaryContainer, close icon 18, shape20, click=onCloseFilter;
/// FilledTonalIconButton 48 tune, enabled=hasPermission && (folders non-empty || !scanning)];
/// subtitle pill (surfaceContainerHighest@0.6, Circle, padding h14 v6): folder icon 14
/// primary, Spacer8, labelMedium semibold onSurfaceVariant 1 line — "All folders" or
/// selected sorted joined " • ". NOTE: onScanClick param is never used in Android body.
struct OTSBLocalDeviceHeader: View {
    var hasPermission: Bool
    var selectedFolders: Set<String>
    var availableFolders: [String]
    var isScanning: Bool
    var onCloseFilter: () -> Void = {}
    var onFilterFoldersClick: () -> Void = {}
    var onScanClick: () -> Void = {} // unused in source, kept for call-site parity
    var subtitle: String {
        if selectedFolders.isEmpty || selectedFolders.contains("Todas") {
            return "All folders" // R.string.all_folders
        }
        return selectedFolders.sorted().joined(separator: " \u{2022} ")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Button(action: onCloseFilter) {
                    HStack(spacing: 6) {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
                            .frame(width: 18, height: 18)
                        Text("On device").font(otsbFont(14, .bold)) // R.string.filter_on_device
                    }
                    .foregroundStyle(Color.otsbOnSurface)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.otsbAccent.opacity(0.28),
                                in: RoundedRectangle(cornerRadius: 20))
                }
                .buttonStyle(.plain)
                Button(action: onFilterFoldersClick) {
                    Image(systemName: "slider.horizontal.3") // R.drawable.tune
                        .font(.system(size: 22))
                        .foregroundStyle(Color.otsbOnSurface)
                        .frame(width: 48, height: 48)
                        .background(Color.otsbContainer,
                                    in: RoundedRectangle(cornerRadius: 12)) // shapes.medium
                }
                .buttonStyle(.plain)
                .disabled(!(hasPermission && (!availableFolders.isEmpty || !isScanning)))
                .opacity(hasPermission && (!availableFolders.isEmpty || !isScanning) ? 1 : 0.4)
                .accessibilityLabel("Filter by folders")
            }
            HStack(spacing: 0) {
                Image(systemName: "folder").font(.system(size: 12))
                    .foregroundStyle(Color.otsbAccent).frame(width: 14, height: 14)
                Spacer().frame(width: 8)
                Text(subtitle).font(otsbFont(12, .semibold))
                    .foregroundStyle(Color.otsbOnSurfaceVariant)
                    .lineLimit(1).truncationMode(.tail)
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(Color.otsbContainer.opacity(0.6), in: Capsule())
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isScanning ? Color.otsbAccent.opacity(0.25) : Color.otsbSurface,
                    in: RoundedRectangle(cornerRadius: isScanning ? 36 : 28))
        .padding(.horizontal, 14).padding(.vertical, 10)
        .animation(.easeInOut(duration: 0.3), value: isScanning)
    }
}

/// PermissionCard: Surface surfaceContainerLow shape32 padding h16 v12; Column padding28
/// centered spacedBy20: 72dp circle primaryContainer music_note 36; rationale bodyLarge
/// medium centered; Button shape16 fillWidth h56 "Grant permission" bold.
struct OTSBLocalPermissionCard: View {
    var onClick: () -> Void = {}
    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle().fill(Color.otsbAccent.opacity(0.28)).frame(width: 72, height: 72)
                Image(systemName: "music.note").font(.system(size: 30))
                    .foregroundStyle(Color.otsbOnSurface).frame(width: 36, height: 36)
            }
            Text("Allow access to your device's audio files to add them to your library and play them offline.")
                .font(otsbFont(16, .medium)).foregroundStyle(Color.otsbOnSurface)
                .multilineTextAlignment(.center)
            Button(action: onClick) {
                Text("Grant permission").font(otsbFont(14, .bold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(Color.otsbAccent, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(Color.otsbSurface, in: RoundedRectangle(cornerRadius: 32))
        .padding(.horizontal, 16).padding(.vertical, 12)
    }
}

/// EmptySongsCard: same shell, spacedBy18, bodyLarge onSurfaceVariant centered text
/// (filtered ? no_songs_in_selected_folders : no_local_music_found), scan Button h56.
struct OTSBLocalEmptySongsCard: View {
    var isFiltered: Bool
    var onScan: () -> Void = {}
    var body: some View {
        VStack(spacing: 18) {
            Text(isFiltered ? "No songs in the selected folders"
                            : "No local music found. Pull to refresh or add audio files to your device.")
                .font(otsbFont(16)).foregroundStyle(Color.otsbOnSurfaceVariant)
                .multilineTextAlignment(.center)
            Button(action: onScan) {
                Text("Scan for local music").font(otsbFont(14, .bold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(Color.otsbAccent, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(Color.otsbSurface, in: RoundedRectangle(cornerRadius: 32))
        .padding(.horizontal, 16).padding(.vertical, 12)
    }
}

/// extractFolderNameFromLocalPath: Uri.parse -> path -> File(path).parentFile.name.
func otsbExtractFolderName(fromLocalPath localPath: String?) -> String? {
    guard let localPath, !localPath.trimmingCharacters(in: .whitespaces).isEmpty
    else { return nil }
    let path = URL(string: localPath)?.path ?? localPath
    guard !path.isEmpty else { return nil }
    let parent = (path as NSString).deletingLastPathComponent
    let name = (parent as NSString).lastPathComponent
    return name.isEmpty ? nil : name
}

/// ScanningDialog: BasicAlertDialog, Surface shape36 surfaceContainerHigh tonal6;
/// Column padding32 centered spacedBy24: headlineSmall extraBold centered title,
/// CircularWavyProgressIndicator 72 primary (iOS: ProgressView, wavy impossible),
/// bodyMedium onSurfaceVariant centered message, ButtonGroup fillWidth
/// [Cancel, Scan for local music (enabled=!isScanning)].
struct OTSBScanningDialog: View {
    var isScanning: Bool
    var onDismiss: () -> Void = {}
    var onRescan: () -> Void = {}
    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture { onDismiss() }
            VStack(spacing: 24) {
                Text("Searching for media\u{2026}") // R.string.searching_for_media
                    .font(otsbFont(24, .heavy)).foregroundStyle(Color.otsbOnSurface)
                    .multilineTextAlignment(.center)
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(Color.otsbAccent)
                    .scaleEffect(1.8)
                    .frame(width: 72, height: 72)
                Text("Please wait while we scan your device for music")
                    .font(otsbFont(14)).foregroundStyle(Color.otsbOnSurfaceVariant)
                    .multilineTextAlignment(.center)
                HStack(spacing: 12) {
                    Button(action: onDismiss) {
                        Text("Cancel").font(otsbFont(14, .bold))
                            .foregroundStyle(Color.otsbOnSurface)
                            .frame(maxWidth: .infinity).frame(height: 48)
                            .background(Color.otsbSurface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    Button(action: onRescan) {
                        Text("Scan for local music").font(otsbFont(14, .bold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity).frame(height: 48)
                            .background(Color.otsbAccent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isScanning)
                    .opacity(isScanning ? 0.4 : 1)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(32)
            .background(Color.otsbContainer, in: RoundedRectangle(cornerRadius: 36))
            .padding(.horizontal, 24)
        }
    }
}

// MARK: - LibraryMixScreen.kt (1117 lines) + SpotifyPlaylistCompactCard/LibraryControlCard/LibraryShortcutGrid/MostPlayedSongCard/LibraryShortcutEntry

struct OTSBLibraryShortcutEntry: Identifiable {
    var id: String { route }
    var title: String
    var icon: String
    var route: String
    var accentColor: Color
}

/// Prefs: MixSortTypeKey CREATE_DATE, MixSortDescendingKey true, PlaylistSortTypeKey CUSTOM
/// (read-only here), YtmSyncKey true (read, unused in body), PlaylistTagsFilterKey "",
/// ShowSpotifyPlaylistsKey false, ShowLiked/Downloaded/Top/Cached/LocalPlaylistKey true.
/// visiblePlaylists: tags filter only (NO "episode" name exclusion, unlike Playlists screen).
/// sortedAlbums/Artists: CREATE_DATE bookmarkedAt / NAME collator PRIMARY / LAST_UPDATED
/// lastUpdateTime, then asReversed() when descending. likedSongsCount read but unused.
/// Pull: syncAllLibrary() unconditionally. Reorder gated on playlistSortType==CUSTOM.
struct OTSBLibraryMixScreen<FilterContent: View>: View {
    var config: OTSBLibraryConfig = OTSBLibraryConfig()
    var onTabSelected: (OTSBLibraryFilter) -> Void = { _ in }
    @ViewBuilder var filterContent: () -> FilterContent
    @State private var sortType: OTSBMixSortType
    @State private var sortDescending: Bool
    @State private var reorderEnabled: Bool = false
    @State private var mutableVisiblePlaylists: [OTSBPlaylist] = []
    @State private var dragInfo: (from: Int, to: Int)? = nil
    @State private var hapticTrigger: Int = 0
    init(config: OTSBLibraryConfig = OTSBLibraryConfig(),
         onTabSelected: @escaping (OTSBLibraryFilter) -> Void = { _ in },
         @ViewBuilder filterContent: @escaping () -> FilterContent) {
        self.config = config; self.onTabSelected = onTabSelected
        self.filterContent = filterContent
        _sortType = State(initialValue: config.mixSortType)
        _sortDescending = State(initialValue: config.mixSortDescending)
    }
    var selectedTagIds: Set<String> {
        Set(config.playlistTagsFilter.split(separator: ",")
            .map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
    }
    var visiblePlaylists: [OTSBPlaylist] {
        selectedTagIds.isEmpty ? config.playlists
            : config.playlists.filter { config.filteredPlaylistIds.contains($0.id) }
    }
    var sortedAlbums: [OTSB4Album] {
        let sorted: [OTSB4Album]
        switch sortType {
        case .createDate:
            sorted = config.albums.sorted { ($0.bookmarkedAt ?? .distantPast)
                < ($1.bookmarkedAt ?? .distantPast) }
        case .name: // Collator PRIMARY ~ case/diacritic-insensitive
            sorted = config.albums.sorted {
                $0.title.compare($1.title, options: [.caseInsensitive, .diacriticInsensitive],
                                 locale: .current) == .orderedAscending }
        case .lastUpdated:
            sorted = config.albums.sorted { ($0.lastUpdateTime ?? .distantPast)
                < ($1.lastUpdateTime ?? .distantPast) }
        }
        return sortDescending ? Array(sorted.reversed()) : sorted
    }
    var sortedArtists: [OTSBArtist] {
        let artists = config.artists ?? []
        let sorted: [OTSBArtist]
        switch sortType {
        case .createDate:
            sorted = artists.sorted { ($0.bookmarkedAt ?? .distantPast)
                < ($1.bookmarkedAt ?? .distantPast) }
        case .name:
            sorted = artists.sorted {
                $0.name.compare($1.name, options: [.caseInsensitive, .diacriticInsensitive],
                                locale: .current) == .orderedAscending }
        case .lastUpdated:
            sorted = artists.sorted { ($0.lastUpdateTime ?? .distantPast)
                < ($1.lastUpdateTime ?? .distantPast) }
        }
        return sortDescending ? Array(sorted.reversed()) : sorted
    }
    var shortcuts: [OTSBPlaylistShortcutEntry] {
        var entries: [OTSBPlaylistShortcutEntry] = []
        if config.showLikedPlaylist {
            entries.append(.init(title: "Liked", icon: "heart.fill",
                                 route: "auto_playlist/liked", accentColor: .otsbAccent))
        }
        if config.showDownloadedPlaylist {
            entries.append(.init(title: "Downloaded", icon: "arrow.down.circle",
                                 route: "auto_playlist/downloaded", accentColor: .otsbAccent))
        }
        if config.showCachedPlaylist {
            entries.append(.init(title: "Cached", icon: "clock.arrow.circlepath",
                                 route: "cache_playlist/cached",
                                 accentColor: Color.white.opacity(0.75)))
        }
        if config.showTopPlaylist {
            entries.append(.init(title: "My top \(config.topSize)",
                                 icon: "chart.line.uptrend.xyaxis",
                                 route: "top_playlist/\(config.topSize)",
                                 accentColor: Color.white.opacity(0.85)))
        }
        if config.showLocalPlaylist {
            entries.append(.init(title: "On device", icon: "folder",
                                 route: "on_device", accentColor: Color.white.opacity(0.85)))
        }
        return entries
    }
    var canEnterReorderMode: Bool {
        config.playlistSortType == .custom && selectedTagIds.isEmpty
    }
    var canReorderPlaylists: Bool { canEnterReorderMode && reorderEnabled }
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 24) { // verticalArrangement spacedBy(24)
                filterContent().id("filter")
                // item(key="controls")
                OTSBLibraryControlCard(canEnterReorderMode: canEnterReorderMode,
                                       reorderEnabled: reorderEnabled,
                                       onToggleReorder: { reorderEnabled.toggle() }) {
                    OTSBSortHeader(sortType: sortType, sortDescending: sortDescending,
                                   onSortTypeChange: { sortType = $0
                                       config.onPreference("mixSortType", $0.rawValue) },
                                   onSortDescendingChange: { sortDescending = $0
                                       config.onPreference("mixSortDescending", "\($0)") },
                                   sortTypeText: { $0.otsbLabel })
                }
                // item(key="most_played_song")
                OTSBMostPlayedSongCard(
                    song: config.mostPlayedSong,
                    playCount: config.mostPlayedPlayCount,
                    onClick: {
                        if let song = config.mostPlayedSong {
                            config.playQueue(OTSBQueue(title: song.title, songs: [song]))
                        }
                    },
                    onLongClick: {
                        if let song = config.mostPlayedSong {
                            config.navigate("song/\(song.id)")
                        }
                    })
                    .padding(.horizontal, 16)
                // item(key="shortcuts") — onPlay/onShuffle closures are built at this call
                // site in Android but LibraryShortcutGrid never invokes them (dead); the
                // play/shuffle queue logic is preserved in playShortcut/shuffleShortcut.
                if !shortcuts.isEmpty {
                    OTSBLibraryShortcutGrid(
                        entries: shortcuts,
                        onClick: { route in
                            if route == "on_device" { onTabSelected(.onDevice) }
                            else { config.navigate(route) }
                        },
                        onPlayPlaylist: { playShortcut($0, shuffled: false) },
                        onShufflePlaylist: { playShortcut($0, shuffled: true) })
                        .padding(.horizontal, 24)
                }
                if canReorderPlaylists {
                    ForEach(mutableVisiblePlaylists) { playlist in
                        playlistRow(playlist, showDragHandle: true)
                            .draggable(playlist.id)
                            .dropDestination(for: String.self) { items, _ in
                                guard let draggedId = items.first,
                                      let from = mutableVisiblePlaylists
                                          .firstIndex(where: { $0.id == draggedId }),
                                      let to = mutableVisiblePlaylists
                                          .firstIndex(where: { $0.id == playlist.id })
                                else { return false }
                                dragInfo = (dragInfo?.from ?? from, to)
                                mutableVisiblePlaylists.otsbMove(from: from, to: to)
                                config.onReorderPlaylists(mutableVisiblePlaylists.map(\.id))
                                dragInfo = nil
                                return true
                            }
                    }
                } else {
                    ForEach(visiblePlaylists) { playlist in
                        playlistRow(playlist, showDragHandle: false)
                    }
                }
                if config.showSpotifyPlaylists && !config.spotifyPlaylists.isEmpty {
                    sectionHeader(title: "Spotify Playlist") { onTabSelected(.spotify) }
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .center, spacing: 16) {
                            ForEach(config.spotifyPlaylists.prefix(8)) { playlist in
                                OTSBSpotifyPlaylistCompactCard(playlist: playlist) {
                                    config.navigate("spotify_playlist/\(playlist.id)")
                                }
                            }
                        }
                        .padding(.horizontal, 24)
                    }
                }
                if !sortedAlbums.isEmpty {
                    sectionHeader(title: "Your albums") { onTabSelected(.albums) }
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .center, spacing: 16) {
                            ForEach(sortedAlbums) { album in
                                OTSBLibraryAlbumSpotlightCard(
                                    album: album,
                                    isActive: album.id == config.mediaAlbumId,
                                    isPlaying: config.isPlaying,
                                    onPlay: { config.playAlbumRadio(album) })
                                    .contentShape(Rectangle())
                                    .otsbCombinedClickable(
                                        onClick: { config.navigate("album/\(album.id)") },
                                        onLongClick: {
                                            hapticTrigger += 1
                                            config.showAlbumMenu(album)
                                        })
                            }
                        }
                        .padding(.horizontal, 24)
                    }
                }
                if !sortedArtists.isEmpty {
                    sectionHeader(title: "Your artists") { onTabSelected(.artists) }
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .center, spacing: 16) {
                            ForEach(sortedArtists.prefix(10)) { artist in
                                VStack(spacing: 0) {
                                    OTSB4Thumbnail(url: artist.thumbnailURL, size: 72,
                                                  circle: true,
                                                  placeholderIcon: "person.crop.circle")
                                    Spacer().frame(height: 8)
                                    Text(artist.name).font(otsbFont(11, .semibold))
                                        .foregroundStyle(Color.otsbOnSurface)
                                        .lineLimit(1).truncationMode(.tail)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(width: 80)
                                .contentShape(Rectangle())
                                .onTapGesture { config.navigate("artist/\(artist.id)") }
                            }
                            // trailing "More" cell -> onTabSelected(ARTISTS)
                            VStack(spacing: 0) {
                                ZStack {
                                    Circle().fill(Color.otsbContainer)
                                        .frame(width: 72, height: 72)
                                    Image(systemName: "plus").font(.system(size: 22))
                                        .foregroundStyle(Color.otsbOnSurfaceVariant)
                                        .frame(width: 24, height: 24)
                                }
                                Spacer().frame(height: 8)
                                Text("More").font(otsbFont(11, .semibold))
                                    .foregroundStyle(Color.otsbOnSurface)
                            }
                            .frame(width: 80)
                            .contentShape(Rectangle())
                            .onTapGesture { onTabSelected(.artists) }
                        }
                        .padding(.horizontal, 24)
                    }
                }
            }
            .otsbPlayerAwareBottomPadding()
        }
        .background(Color.otsbBackground)
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTrigger)
        .refreshable { config.syncAllLibrary() } // ExpressivePullToRefreshBox
        .onAppear { mutableVisiblePlaylists = visiblePlaylists }
        .onChange(of: visiblePlaylists.map(\.id)) { _, _ in
            if !canReorderPlaylists || dragInfo == nil {
                mutableVisiblePlaylists = visiblePlaylists
            }
        }
        .onChange(of: canEnterReorderMode) { _, canEnter in
            if !canEnter { reorderEnabled = false }
        }
    }
    /// Section header Row padding h24 v8 SpaceBetween: titleMedium bold + chevron_right
    /// 24 primary clip Circle clickable padding4 (see-all).
    func sectionHeader(title: String, onSeeAll: @escaping () -> Void) -> some View {
        HStack(spacing: 0) {
            Text(title).font(otsbFont(16, .bold)).foregroundStyle(Color.otsbOnSurface)
            Spacer()
            Button(action: onSeeAll) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.otsbAccent)
                    .frame(width: 24, height: 24).padding(4)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("See all")
        }
        .padding(.horizontal, 24).padding(.vertical, 8)
    }
    func playlistRow(_ playlist: OTSBPlaylist, showDragHandle: Bool) -> some View {
        OTSBPlaylistCard(playlist: playlist, showDragHandle: showDragHandle, onMenu: {
            if playlist.isEditable || playlist.songCount != 0 {
                config.showPlaylistMenu(playlist)
            } else if playlist.browseId != nil {
                config.showYouTubePlaylistMenu(playlist)
            }
        })
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
        .onTapGesture {
            if !playlist.isEditable && playlist.songCount == 0
                && (playlist.remoteSongCount ?? 0) != 0 {
                config.navigate("online_playlist/\(playlist.browseId ?? "")")
            } else {
                config.navigate("local_playlist/\(playlist.id)")
            }
        }
    }
    /// Dead-in-Android shortcut play/shuffle: on_device -> localSongs, else
    /// playlistSongs(route.substringAfterLast('/')); queue only when non-empty.
    func playShortcut(_ entry: OTSBPlaylistShortcutEntry, shuffled: Bool) {
        let songs = entry.route == "on_device"
            ? config.localSongs
            : config.playlistSongs(String(entry.route.split(separator: "/").last ?? ""))
        if !songs.isEmpty {
            config.playQueue(OTSBQueue(title: entry.title,
                                       songs: shuffled ? songs.shuffled() : songs))
        }
    }
}

/// SpotifyPlaylistCompactCard: Column width130 clip32 bg surfaceContainer clickable
/// padding12: Box 106 clip24 thumb + bottom-end 28dp circle primary spotify icon 14
/// padding6; Spacer8; name labelLarge bold 1 line; "<total> Tracks" bodySmall
/// onBackground@0.6 1 line.
struct OTSBSpotifyPlaylistCompactCard: View {
    var playlist: OTSBSpotifyPlaylist
    var onClick: () -> Void = {}
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                OTSB4Thumbnail(url: playlist.thumbnailURL, size: 106, cornerRadius: 24,
                              placeholderIcon: "music.note.list")
                ZStack {
                    Circle().fill(Color.otsbAccent).frame(width: 28, height: 28)
                    Image(systemName: "music.note.list").font(.system(size: 12))
                        .foregroundStyle(Color.white).frame(width: 14, height: 14)
                }
                .padding(6)
                .accessibilityLabel("Spotify account")
            }
            .frame(width: 106, height: 106)
            Spacer().frame(height: 8)
            Text(playlist.name).font(otsbFont(14, .bold))
                .foregroundStyle(Color.otsbOnSurface)
                .lineLimit(1).truncationMode(.tail)
            Text("\(playlist.tracksTotal) Tracks").font(otsbFont(12))
                .foregroundStyle(Color.otsbOnSurface.opacity(0.6))
                .lineLimit(1).truncationMode(.tail)
        }
        .padding(12)
        .frame(width: 130, alignment: .leading)
        .background(Color.otsbContainer, in: RoundedRectangle(cornerRadius: 32))
        .clipShape(RoundedRectangle(cornerRadius: 32))
        .contentShape(Rectangle())
        .onTapGesture { onClick() }
    }
}

/// LibraryAlbumSpotlightCard (Items.kt:392): Card shape32 width130, container
/// secondaryContainer when active else surfaceContainerLow; Column padding12 spacedBy8
/// centered: Box106 clip24 thumb + AlbumPlayButton when !isActive; title labelLarge bold
/// centered 1 line; subtitle n songs bodySmall onSurfaceVariant centered.
struct OTSBLibraryAlbumSpotlightCard: View {
    var album: OTSB4Album
    var isActive: Bool = false
    var isPlaying: Bool = false
    var onPlay: () -> Void = {}
    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                OTSB4Thumbnail(url: album.thumbnailURL, size: 106, cornerRadius: 24,
                              placeholderIcon: "square.stack",
                              isActive: isActive, isPlaying: isPlaying)
                if !isActive {
                    Button(action: onPlay) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 40, height: 40)
                            .background(Color.otsbAccent, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                }
            }
            .frame(width: 106, height: 106)
            VStack(spacing: 2) {
                Text(album.title).font(otsbFont(14, .bold))
                    .foregroundStyle(Color.otsbOnSurface)
                    .lineLimit(1).truncationMode(.tail)
                    .multilineTextAlignment(.center)
                Text(otsbNSongs(album.songCount)).font(otsbFont(12))
                    .foregroundStyle(Color.otsbOnSurfaceVariant)
                    .lineLimit(1).truncationMode(.tail)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(12)
        .frame(width: 130)
        .background(isActive ? Color.otsbAccent.opacity(0.20) : Color.otsbSurface,
                    in: RoundedRectangle(cornerRadius: 32))
        .animation(.spring(), value: isActive)
    }
}

/// LibraryControlCard: like PlaylistControlCard but Row padding h10 v10 and NO summary
/// text; controls in Row(weight1).
struct OTSBLibraryControlCard<Controls: View>: View {
    var canEnterReorderMode: Bool
    var reorderEnabled: Bool
    var onToggleReorder: () -> Void = {}
    @ViewBuilder var controls: () -> Controls
    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) { controls() }
                .frame(maxWidth: .infinity, alignment: .leading)
            if canEnterReorderMode {
                Button(action: onToggleReorder) {
                    Image(systemName: reorderEnabled ? "lock.open" : "lock")
                        .font(.system(size: 20)).foregroundStyle(Color.otsbOnSurface)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Color.otsbContainer, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }
}

/// LibraryShortcutGrid: Column spacedBy12; hero first entry badge "Most played"
/// (R.string.most_played), remaining chunked(2) Rows spacedBy4 positions
/// SINGLE/LEFT/RIGHT, Spacer weight1 fills single rows. Click only —
/// onPlayPlaylist/onShufflePlaylist params unused in Android body (dead).
struct OTSBLibraryShortcutGrid: View {
    var entries: [OTSBPlaylistShortcutEntry]
    var onClick: (String) -> Void = { _ in }
    var onPlayPlaylist: (OTSBPlaylistShortcutEntry) -> Void = { _ in } // dead in source
    var onShufflePlaylist: (OTSBPlaylistShortcutEntry) -> Void = { _ in } // dead in source
    var body: some View {
        if !entries.isEmpty {
            VStack(spacing: 12) {
                let hero = entries[0]
                OTSBHeroTile(title: hero.title, icon: hero.icon, badgeText: "Most played",
                             accentColor: hero.accentColor)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { onClick(hero.route) }
                let rows = Array(entries.dropFirst()).otsbChunked(2)
                ForEach(0..<rows.count, id: \.self) { rowIndex in
                    let rowEntries = rows[rowIndex]
                    HStack(spacing: 4) {
                        ForEach(Array(rowEntries.enumerated()), id: \.element.id) { index, entry in
                            let position: OTSB4GridPosition =
                                rowEntries.count == 1 ? .single : index == 0 ? .left : .right
                            OTSBPinnedTile(title: entry.title, icon: entry.icon,
                                           gridPosition: position,
                                           accentColor: entry.accentColor)
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                                .onTapGesture { onClick(entry.route) }
                        }
                        if rowEntries.count == 1 {
                            Spacer().frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
    }
}

/// MostPlayedSongCard: Card expressive shape 32/10/32/32 surfaceContainerHigh border
/// outlineVariant@0.3, combinedClickable guarded song!=null; Column padding16 spacedBy12:
/// Row spacedBy12 [60dp thumb shape 22/10/22/10 accent@0.16 (image resize(120) or
/// trending_up 26 accent), Column weight1 spacedBy2: SuggestionChip h20 "YOUR TOP SONG"
/// labelSmall bold 10sp, title titleMedium black max2 (or "Most played"), artists
/// bodySmall medium onSurfaceVariant 1 line (or no_most_played_yet), 48dp FilledIconButton
/// play accent / disabled tonal music_note]; AssistChip h32 shape14 trending_up 14 +
/// "<n> plays" labelSmall semibold when song!=null && approxPlayCount>0.
/// approxPlayCount: playCount>0 ? playCount : duration>0 ?
/// totalPlayTime / max(duration*1000, 60000) : 0; song null -> 0.
struct OTSBMostPlayedSongCard: View {
    var song: OTSBSong?
    var playCount: Int
    var onClick: () -> Void = {}
    var onLongClick: () -> Void = {}
    var approxPlayCount: Int {
        guard let song else { return 0 }
        if playCount > 0 { return playCount }
        if song.duration > 0 {
            let durationMs = Int64(song.duration) * 1000
            return Int(song.totalPlayTime / max(durationMs, 60000))
        }
        return 0
    }
    var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 32, bottomLeadingRadius: 32,
                               bottomTrailingRadius: 32, topTrailingRadius: 10)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 10,
                                           bottomTrailingRadius: 22, topTrailingRadius: 10)
                        .fill(Color.white.opacity(0.85).opacity(0.16)) // secondary@0.16
                    if let song {
                        OTSB4Thumbnail(url: song.thumbnailURL, size: 60, cornerRadius: 10)
                            .clipShape(UnevenRoundedRectangle(
                                topLeadingRadius: 22, bottomLeadingRadius: 10,
                                bottomTrailingRadius: 22, topTrailingRadius: 10))
                    } else {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 22))
                            .foregroundStyle(Color.white.opacity(0.85))
                            .frame(width: 26, height: 26)
                    }
                }
                .frame(width: 60, height: 60)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your top song".uppercased())
                        .font(otsbFont(10, .bold)).kerning(0.8)
                        .foregroundStyle(Color.otsbOnSurface)
                        .padding(.horizontal, 10).frame(height: 20)
                        .background(Color.otsbContainer, in: Capsule())
                    Text(song?.title ?? "Most played")
                        .font(otsbFont(16, .black)).foregroundStyle(Color.otsbOnSurface)
                        .lineLimit(2).truncationMode(.tail)
                    Text(song.flatMap { s -> String? in
                            let names = s.artistNames.joined(separator: ", ")
                            return names.isEmpty ? nil : names
                         } ?? "Start listening to see your top song here")
                        .font(otsbFont(12, .medium))
                        .foregroundStyle(Color.otsbOnSurfaceVariant)
                        .lineLimit(1).truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if song != nil {
                    Button(action: onClick) {
                        Image(systemName: "play.fill").font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Color.otsbBackground)
                            .frame(width: 48, height: 48)
                            .background(Color.white.opacity(0.85), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Play")
                } else {
                    Image(systemName: "music.note").font(.system(size: 22))
                        .foregroundStyle(Color.otsbOnSurfaceVariant.opacity(0.5))
                        .frame(width: 48, height: 48)
                        .background(Color.otsbContainer, in: Circle())
                }
            }
            if song != nil && approxPlayCount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .frame(width: 14, height: 14)
                    Text("\(approxPlayCount) plays").font(otsbFont(11, .semibold))
                        .foregroundStyle(Color.otsbOnSurface)
                }
                .padding(.horizontal, 12).frame(height: 32)
                .background(Color.otsbContainer, in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.otsbContainer, in: shape)
        .overlay(shape.stroke(Color.otsbOutlineVariant.opacity(0.3), lineWidth: 1))
        .contentShape(Rectangle())
        .otsbCombinedClickable(onClick: { if song != nil { onClick() } },
                               onLongClick: { if song != nil { onLongClick() } })
    }
}

// MARK: - LibraryScreen.kt (260 lines)

/// filterType rememberSaveable LIBRARY; DisableBlurKey false, ShowTagsInLibraryKey true,
/// PlaylistTagsFilterKey "". filterContent: Column [Row ChipsRow(weight1) PLAYLISTS/SONGS/
/// ALBUMS/ARTISTS/SPOTIFY/ON_DEVICE with icons, tap same chip -> LIBRARY else select;
/// TagsFilterChips padding h16 v8 when showTagsInLibrary, toggle updates CSV pref].
/// M3E mesh gradient top 70% (5 radial blobs + vertical fade) unless disableBlur.
/// Switch: LIBRARY->Mix(filterContent,onTabSelected), PLAYLISTS->Playlists(filterContent),
/// SONGS/ALBUMS/ARTISTS/ON_DEVICE->screen(onDeselect={filter=LIBRARY}),
/// SPOTIFY->SpotifyPlaylists(filterContent).
struct OTSBLibraryScreen: View {
    var config: OTSBLibraryConfig = OTSBLibraryConfig()
    var scrollToTop: Binding<Bool> = .constant(false)
    @State private var filterType: OTSBLibraryFilter = .library
    @State private var selectedTagsFilter: String
    init(config: OTSBLibraryConfig = OTSBLibraryConfig(),
         scrollToTop: Binding<Bool> = .constant(false)) {
        self.config = config; self.scrollToTop = scrollToTop
        _selectedTagsFilter = State(initialValue: config.playlistTagsFilter)
    }
    var selectedTagIds: Set<String> {
        Set(selectedTagsFilter.split(separator: ",").map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
    }
    /// Config with live tag filter propagated to Playlists/Mix children.
    var childConfig: OTSBLibraryConfig {
        var copy = config
        copy.playlistTagsFilter = selectedTagsFilter
        return copy
    }
    @ViewBuilder var filterContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                OTSBChipsRow(
                    chips: [(.playlists, "Playlists", "list.bullet"),   // filter_playlists/queue_music
                            (.songs, "Songs", "music.note"),            // filter_songs/music_note
                            (.albums, "Albums", "square.stack"),        // filter_albums/album
                            (.artists, "Artists", "person"),            // filter_artists/person
                            (.spotify, "Spotify", "music.note.list"),   // spotify/spotify_icon
                            (.onDevice, "On device", "folder")],        // filter_on_device/folder
                    currentValue: filterType,
                    onValueUpdate: { tapped in
                        filterType = filterType == tapped ? .library : tapped
                    })
            }
            if config.showTagsInLibrary {
                OTSBTagsFilterChips(allTags: config.allTags, selectedTags: selectedTagIds,
                                    onTagToggle: { tag in
                                        var newTags = selectedTagIds
                                        if newTags.contains(tag.id) { newTags.remove(tag.id) }
                                        else { newTags.insert(tag.id) }
                                        selectedTagsFilter = newTags.joined(separator: ",")
                                        config.onPreference("playlistTagsFilter",
                                                            selectedTagsFilter)
                                    })
                    .padding(.horizontal, 16).padding(.vertical, 8)
            }
        }
    }
    var body: some View {
        ZStack(alignment: .top) {
            Color.otsbBackground.ignoresSafeArea()
            if !config.disableBlur {
                OTSBLibraryMeshGradient()
            }
            switch filterType {
            case .library:
                OTSBLibraryMixScreen(config: childConfig,
                                     onTabSelected: { filterType = $0 }) { filterContent }
            case .playlists:
                OTSBLibraryPlaylistsScreen(config: childConfig,
                                           scrollToTop: scrollToTop) { filterContent }
            case .songs:
                OTSBLibrarySongsScreen(config: childConfig,
                                       onDeselect: { filterType = .library },
                                       scrollToTop: scrollToTop)
            case .albums:
                OTSBLibraryAlbumsScreen(config: childConfig,
                                        onDeselect: { filterType = .library },
                                        scrollToTop: scrollToTop)
            case .artists:
                OTSBLibraryArtistsScreen(config: childConfig,
                                         onDeselect: { filterType = .library },
                                         scrollToTop: scrollToTop)
            case .spotify:
                OTSBLibrarySpotifyPlaylistsScreen(config: childConfig) { filterContent }
            case .onDevice:
                OTSBLocalSongsScreen(config: childConfig,
                                     onDeselect: { filterType = .library })
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// M3E mesh gradient (LibraryScreen.kt:118-225): Box fillWidth, top 70% height, zIndex -1.
/// 5 radial blobs (color, alphas, center, radius as fraction of width) + vertical overlay
/// transparent/transparent/surface@0.22/surface@0.55/surface from 40% to bottom.
/// M3 roles mapped: primary=accent, secondary=white@0.85, tertiary=white@0.7,
/// primaryContainer=accent@0.6, secondaryContainer=white@0.5, surface=#050507.
struct OTSBLibraryMeshGradient: View {
    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height * 0.7
            ZStack {
                blob(color: .otsbAccent, alphas: [0.38, 0.24, 0.14, 0.06],
                     center: CGPoint(x: width * 0.15, y: height * 0.1), radius: width * 0.55)
                blob(color: Color.white.opacity(0.85), alphas: [0.34, 0.20, 0.11, 0.05],
                     center: CGPoint(x: width * 0.85, y: height * 0.2), radius: width * 0.65)
                blob(color: Color.white.opacity(0.7), alphas: [0.30, 0.17, 0.09, 0.04],
                     center: CGPoint(x: width * 0.3, y: height * 0.45), radius: width * 0.6)
                blob(color: Color.otsbAccent.opacity(0.6), alphas: [0.26, 0.14, 0.08, 0.03],
                     center: CGPoint(x: width * 0.7, y: height * 0.5), radius: width * 0.7)
                blob(color: Color.white.opacity(0.5), alphas: [0.22, 0.12, 0.06, 0.02],
                     center: CGPoint(x: width * 0.5, y: height * 0.75), radius: width * 0.8)
                LinearGradient(
                    stops: [.init(color: .clear, location: 0.4),
                            .init(color: .clear, location: 0.55),
                            .init(color: Color.otsbBackground.opacity(0.22), location: 0.7),
                            .init(color: Color.otsbBackground.opacity(0.55), location: 0.85),
                            .init(color: Color.otsbBackground, location: 1)],
                    startPoint: .top, endPoint: .bottom)
                    .frame(width: width, height: height)
                    .position(x: width / 2, y: height / 2)
            }
            .frame(width: width, height: height)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
    func blob(color: Color, alphas: [Double], center: CGPoint, radius: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(
                colors: alphas.map { color.opacity($0) } + [.clear],
                center: .center, startRadius: 0, endRadius: radius))
            .frame(width: radius * 2, height: radius * 2)
            .position(center)
    }
}

// screensB_part5.swift — Batch 8A part 5: line-by-line Android (Compose) -> iOS 17 SwiftUI port.
// Parent adds imports (SwiftUI + Foundation); NO imports in this fragment, per task.
// Sources (read in full, 3,514 lines):
//   ui/screens/playlist/AutoPlaylistScreen.kt        (919 lines)
//   ui/screens/playlist/CachePlaylistScreen.kt       (777 lines)
//   ui/screens/playlist/LocalPlaylistScreen.kt       (1,559 lines)
//   ui/screens/playlist/PlaylistSuggestionSection.kt (259 lines)
// All types OTSB-prefixed (grep: no OTSB* existed in OpenTuneIOS/ or /tmp/screens*.swift).
// Theme fixed per task: accent #ED5564, bg #050507, surface #0D0D10, surfaceVariant #141418,
// Poppins via Font.custom. Edge-to-edge; LocalPlayerAwareWindowInsets -> bottom padding 168
// (floating toolbar 72 + spacing + mini player 64) + SwiftUI safe area.
// Deps (nav/player/DB/ViewModel/download/YouTube/menu) are injected closures/bindings/vars
// with defaults; prefs use @AppStorage with the exact Android DataStore keys/defaults.
// iOS-impossible / approximated, captioned inline at each site: Coil+Palette gradient
// extraction (parent supplies gradientColors), ExoPlayer DownloadService, BackHandler,
// DraggableScrollbar, SwipeToDismissBox full-swipe, reorderable drag handle, Toast,
// HapticFeedbackType.LongPress, Material3 ButtonGroup connected shapes, pull-to-refresh
// indicator, SongMenu/SelectionSongMenu/EditPlaylistDialog/AssignTagsDialog bodies
// (other batches; injected closures / simplified replica).

// MARK: - Shared models, theme, format (all four files)

struct OTSBTheme {
    static let accent = Color(red: 0xED / 255, green: 0x55 / 255, blue: 0x64 / 255) // #ED5564
    static let background = Color(red: 0x05 / 255, green: 0x05 / 255, blue: 0x07 / 255) // #050507
    static let surface = Color(red: 0x0D / 255, green: 0x0D / 255, blue: 0x10 / 255) // #0D0D10
    static let surfaceVariant = Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x18 / 255) // #141418
    static let onSurface = Color.white
    static let onSurfaceVariant = Color.white.opacity(0.72)
    static let secondaryContainer = Color.white.opacity(0.10)
    static let error = accent
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        Font.custom("Poppins", size: size).weight(weight)
    }
}

/// db.entities.Song flattened (song.song.* + song.artists); also innertube SongItem for suggestions.
struct OTSB5Song: Identifiable, Hashable {
    var id: String
    var title: String
    var artistNames: [String] = []
    var thumbnailURL: String? = nil
    var duration: Int = 0 // seconds (Android song.duration)
    var explicit: Bool = false
    var liked: Bool = false
    var inLibrary: Bool = false
    var dateDownload: Date? = nil // Cache CREATE_DATE sort key (song.dateDownload ?: LocalDateTime.MIN)
    var totalPlayTime: Int = 0 // PLAY_TIME sort key
    var isSongItem: Bool = true // suggestions: `item as? SongItem` / `item is SongItem`
    var subtitleOverride: String? = nil // YouTubeListItem subtitle when parent has one
}

/// db.entities.PlaylistSong (map + song) for LocalPlaylistScreen.
struct OTSBPlaylistSong: Identifiable, Hashable {
    var mapID: String // map.id (LazyColumn key)
    var playlistID: String = "" // map.playlistId
    var position: Int = 0 // map.position
    var setVideoID: String? = nil // map.setVideoId
    var song: OTSB5Song
    var id: String { mapID }
}

/// viewModel.playlist (PlaylistWithSongs-ish) flattened for LocalPlaylistScreen.
struct OTSBLocalPlaylist: Identifiable, Hashable {
    var id: String
    var name: String
    var thumbnailURL: String? = nil // playlist.thumbnailUrl (edit dialog initial)
    var thumbnails: [String] = [] // playlist.thumbnails (hero + gradient source)
    var songThumbnails: [String] = [] // playlist.songThumbnails.filterNotNull() (edit fallbacks)
    var browseID: String? = nil // playlist.browseId
    var isEditable: Bool = false // playlist.isEditable
    var bookmarkedAt: Date? = nil // playlist.bookmarkedAt != null -> liked
    var remoteSongCount: Int? = nil // playlist.remoteSongCount
    var songCount: Int = 0
}

/// PlaylistSuggestionsSection state (viewModel.playlistSuggestions).
struct OTSBSuggestions: Hashable {
    var items: [OTSB5Song] = []
    var totalQueries: Int = 1
    var currentQueryIndex: Int = 0
}

/// AutoPlaylistScreen.kt:917-919 PlaylistType.
enum OTSBPlaylistType: String, CaseIterable { case like = "LIKE", download = "DOWNLOAD", other = "OTHER" }
/// constants.AutoPlaylistSongSortType (CREATE_DATE default, key autoPlaylistSongSortType).
enum OTSBAutoSortType: String, CaseIterable {
    case createDate = "CREATE_DATE", name = "NAME", artist = "ARTIST", playTime = "PLAY_TIME"
    var label: String {
        switch self {
        case .createDate: return "Date added" // R.string.sort_by_create_date
        case .name: return "Name" // R.string.sort_by_name
        case .artist: return "Artist" // R.string.sort_by_artist
        case .playTime: return "Play time" // R.string.sort_by_play_time
        }
    }
}
/// constants.SongSortType (Cache; CREATE_DATE default, key songSortType).
enum OTSB5SongSortType: String, CaseIterable {
    case createDate = "CREATE_DATE", name = "NAME", artist = "ARTIST", playTime = "PLAY_TIME"
    var label: String { OTSBAutoSortType(rawValue: rawValue)?.label ?? rawValue }
}
/// constants.PlaylistSongSortType (Local; CUSTOM default, key playlistSongSortType).
enum OTSB5PlaylistSortType: String, CaseIterable {
    case custom = "CUSTOM", createDate = "CREATE_DATE", name = "NAME", artist = "ARTIST", playTime = "PLAY_TIME"
    var label: String {
        self == .custom ? "Custom order" : (OTSBAutoSortType(rawValue: rawValue)?.label ?? rawValue)
    } // R.string.sort_by_custom / sort_by_*
}
/// media3 Download.STATE_* collapsed to what these screens branch on.
enum OTSBDownloadState: String, Hashable { case stopped, queued, downloading, completed }

struct OTSBFormat {
    /// utils.makeTimeString(ms): m:ss / h:mm:ss (day/epoch branches not reachable from durations here).
    static func timeString(milliseconds: Int64) -> String {
        if milliseconds < 0 { return "" }
        var sec = milliseconds / 1000
        let day = sec / 86400; sec %= 86400
        let hour = sec / 3600; sec %= 3600
        let minute = sec / 60; let second = sec % 60
        if day > 0 { return "\(day)d \(hour)h \(minute)m" }
        if hour > 0 { return String(format: "%d:%02d:%02d", hour, minute, second) }
        return String(format: "%d:%02d", minute, second)
    }
    /// R.plurals.n_song
    static func nSong(_ count: Int) -> String { count == 1 ? "1 song" : "\(count) songs" }
    /// ui.utils.formatCompactCount (1.2K / 3.4M, floored to 1 decimal, ".0" stripped).
    static func compactCount(_ count: Int) -> String {
        let absValue = abs(count)
        let prefix = count < 0 ? "-" : ""
        func compact(_ divisor: Double, _ suffix: String) -> String {
            let value = (Double(absValue) / (divisor / 10)).rounded(.down) / 10
            var text = String(format: "%.1f", value)
            if text.hasSuffix(".0") { text = String(text.dropLast(2)) }
            return prefix + text + suffix
        }
        switch absValue {
        case ..<1_000: return "\(count)"
        case ..<1_000_000: return compact(1_000, "K")
        case ..<1_000_000_000: return compact(1_000_000, "M")
        default: return compact(1_000_000_000, "B")
        }
    }
    /// joinByBullet(artists, duration, viewCountText)
    static func subtitle(_ song: OTSB5Song, viewCountText: String? = nil) -> String {
        if let override = song.subtitleOverride { return override }
        var parts: [String] = []
        let artists = song.artistNames.joined(separator: ", ")
        if !artists.isEmpty { parts.append(artists) }
        if song.duration > 0 { parts.append(timeString(milliseconds: Int64(song.duration) * 1000)) }
        if let viewCountText, !viewCountText.isEmpty { parts.append(viewCountText) }
        return parts.joined(separator: " • ")
    }
}

/// Scroll offset of the LazyVStack top in the scroll coordinate space (<= 0 when scrolled).
struct OTSB5ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

// MARK: - Shared components (SongListItem / SortHeader / EmptyPlaceholder / TopAppBar / mesh gradient)

/// ui/component/IconButton: 48pt tap target, 24pt icon, optional long-press (backToMain).
struct OTSB5IconButton: View {
    var systemName: String
    var size: CGFloat = 24
    var tint: Color = OTSBTheme.onSurface
    var action: () -> Void = {}
    var longPressAction: (() -> Void)? = nil
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.82, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 48, height: 48)
            .contentShape(Rectangle())
            .gesture(
                LongPressGesture(minimumDuration: 0.5)
                    .exclusively(before: TapGesture())
                    .onEnded { result in
                        if case .first = result { longPressAction?() } else { action() }
                    }
            )
            .accessibilityAddTraits(.isButton)
    }
}

/// AsyncImage(model: thumbnailUrl, ContentScale.Crop) with surfaceVariant placeholder.
struct OTSBArtwork: View {
    var urlString: String?
    var size: CGFloat
    var cornerRadius: CGFloat = 8
    var body: some View {
        Group {
            if let urlString, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else { placeholder }
                }
            } else { placeholder }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
    private var placeholder: some View {
        ZStack {
            OTSBTheme.surfaceVariant
            Image(systemName: "music.note")
                .font(.system(size: size * 0.36))
                .foregroundStyle(OTSBTheme.onSurfaceVariant)
        }
    }
}

/// ui/component/EmptyPlaceholder(icon, text): centered icon + text.
struct OTSB5EmptyPlaceholder: View {
    var systemName: String
    var text: String
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: systemName)
                .font(.system(size: 56))
                .foregroundStyle(OTSBTheme.onSurfaceVariant)
            Text(text)
                .font(OTSBTheme.font(16))
                .foregroundStyle(OTSBTheme.onSurfaceVariant)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 96)
        .padding(.horizontal, 32)
    }
}

/// ui/component/SortHeader: accent labelLarge text opens 172pt dropdown (radio trailing),
/// descending arrow icon button (32pt, accent) unless CUSTOM playlist sort.
struct OTSB5SortHeader: View {
    var options: [String]
    var selectedIndex: Int
    var sortDescending: Bool
    var allowDescending: Bool = true
    var onSelect: (Int) -> Void = { _ in }
    var onDescendingChange: (Bool) -> Void = { _ in }
    var body: some View {
        HStack(spacing: 0) {
            Menu {
                ForEach(Array(options.enumerated()), id: \.offset) { index, label in
                    Button { onSelect(index) } label: {
                        HStack {
                            Text(label).font(OTSBTheme.font(16))
                            Spacer()
                            Image(systemName: index == selectedIndex ? "largecircle.fill.circle" : "circle")
                        }
                    }
                }
            } label: {
                Text(options.indices.contains(selectedIndex) ? options[selectedIndex] : "")
                    .font(OTSBTheme.font(14, .semibold)) // labelLarge
                    .foregroundStyle(OTSBTheme.accent)
                    .padding(.horizontal, 4).padding(.vertical, 8)
            }
            if allowDescending {
                Button { onDescendingChange(!sortDescending) } label: {
                    Image(systemName: sortDescending ? "arrow.down" : "arrow.up") // arrow_downward/upward
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(OTSBTheme.accent)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }
}

/// ui/component SongListItem/YouTubeListItem row: 56pt thumb (selected check / active
/// playing overlay), title (accent when active), subtitle, badges (liked/explicit/
/// in-library/download), trailing content supplied by caller. Tap/long-press handled by caller
/// via OTSBRowGesture so trailing buttons stay tappable.
struct OTSB5SongRow<Trailing: View>: View {
    var song: OTSB5Song
    var isActive: Bool = false
    var isPlaying: Bool = false
    var isSelected: Bool = false
    var showInLibraryIcon: Bool = true
    var viewCountText: String? = nil
    var downloadState: OTSBDownloadState? = nil
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                OTSBArtwork(urlString: song.thumbnailURL, size: 56, cornerRadius: 8)
                if isSelected {
                    RoundedRectangle(cornerRadius: 8).fill(OTSBTheme.accent.opacity(0.55))
                    Image(systemName: "checkmark")
                        .font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                } else if isActive {
                    RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.45))
                    Image(systemName: isPlaying ? "waveform" : "pause.fill")
                        .font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                }
            }
            .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(song.title)
                    .font(OTSBTheme.font(15, .medium))
                    .foregroundStyle(isActive ? OTSBTheme.accent : OTSBTheme.onSurface)
                    .lineLimit(1).truncationMode(.tail)
                HStack(spacing: 4) {
                    if song.liked {
                        Image(systemName: "heart.fill").font(.system(size: 11))
                            .foregroundStyle(OTSBTheme.accent)
                    }
                    if song.explicit {
                        Text("E").font(OTSBTheme.font(9, .bold))
                            .foregroundStyle(OTSBTheme.onSurfaceVariant)
                            .padding(.horizontal, 3).padding(.vertical, 1)
                            .background(OTSBTheme.surfaceVariant)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    if showInLibraryIcon && song.inLibrary {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 11))
                            .foregroundStyle(OTSBTheme.onSurfaceVariant)
                    }
                    if downloadState == .completed {
                        Image(systemName: "arrow.down.circle.fill").font(.system(size: 11))
                            .foregroundStyle(OTSBTheme.accent)
                    }
                    Text(OTSBFormat.subtitle(song, viewCountText: viewCountText))
                        .font(OTSBTheme.font(13))
                        .foregroundStyle(OTSBTheme.onSurfaceVariant)
                        .lineLimit(1).truncationMode(.tail)
                }
            }
            Spacer(minLength: 0)
            trailing()
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(isSelected ? OTSBTheme.accent.opacity(0.12) : Color.clear)
        .contentShape(Rectangle())
    }
}

/// combinedClickable(onClick, onLongClick) + LongPress haptic (sensoryFeedback trigger).
struct OTSBRowGesture: ViewModifier {
    var onTap: () -> Void
    var onLongPress: () -> Void
    @Binding var hapticTrigger: Int
    func body(content: Content) -> some View {
        content
            .gesture(
                LongPressGesture(minimumDuration: 0.5)
                    .exclusively(before: TapGesture())
                    .onEnded { result in
                        if case .first = result {
                            hapticTrigger += 1 // HapticFeedbackType.LongPress
                            onLongPress()
                        } else { onTap() }
                    }
            )
            .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTrigger)
    }
}

/// Mesh-gradient background (identical drawBehind block in all three screens):
/// 5 radial blobs (alphas .75/.55/.5/.35/.3 of gradientAlpha) over top 55%, then vertical
/// fade to surface. iOS-impossible: Coil+Palette extraction -> parent supplies colors.
struct OTSBMeshGradient: View {
    var colors: [Color]
    var alpha: Double // gradientAlpha = clamp(1 - firstVisibleOffset/600)
    var heightFraction: CGFloat = 0.55
    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                let width = size.width
                let height = size.height * heightFraction
                func blob(_ color: Color, _ a1: Double, _ a2: Double,
                          _ cx: CGFloat, _ cy: CGFloat, _ radius: CGFloat) {
                    let rect = CGRect(x: 0, y: 0, width: width, height: size.height)
                    context.fill(
                        Path(rect),
                        with: .radialGradient(
                            Gradient(colors: [color.opacity(alpha * a1),
                                              color.opacity(alpha * a2), .clear]),
                            center: CGPoint(x: width * cx, y: height * cy),
                            startRadius: 0, endRadius: width * radius))
                }
                if colors.count >= 3 {
                    blob(colors[0], 0.75, 0.4, 0.5, 0.15, 0.8)
                    blob(colors[1], 0.55, 0.3, 0.1, 0.4, 0.6)
                    blob(colors[2], 0.5, 0.25, 0.9, 0.35, 0.55)
                    blob(colors.count > 3 ? colors[3] : colors[0], 0.35, 0.18, 0.25, 0.65, 0.75)
                    blob(colors.count > 4 ? colors[4] : colors[1], 0.3, 0.15, 0.55, 0.85, 0.9)
                } else if let first = colors.first {
                    blob(first, 0.7, 0.35, 0.5, 0.25, 0.85)
                }
                context.fill(
                    Path(CGRect(x: 0, y: 0, width: width, height: size.height)),
                    with: .linearGradient(
                        Gradient(colors: [.clear, .clear,
                                          OTSBTheme.surface.opacity(alpha * 0.22),
                                          OTSBTheme.surface.opacity(alpha * 0.55),
                                          OTSBTheme.surface]),
                        startPoint: CGPoint(x: 0, y: size.height * 0.35),
                        endPoint: CGPoint(x: 0, y: size.height)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// Material3 TopAppBar overlay: transparent over hero (transparentAppBar) else surface.
/// Title/actions supplied per screen in Android order; nav icon tap + long-press.
struct OTSB5TopBar<Title: View, Actions: View>: View {
    var transparent: Bool
    var navSystemName: String // arrow_back / close
    var onNav: () -> Void = {}
    var onNavLongPress: (() -> Void)? = nil
    @ViewBuilder var title: () -> Title
    @ViewBuilder var actions: () -> Actions
    var body: some View {
        HStack(spacing: 4) {
            OTSB5IconButton(systemName: navSystemName, action: onNav, longPressAction: onNavLongPress)
            title()
            Spacer(minLength: 0)
            actions()
        }
        .padding(.horizontal, 4)
        .frame(height: 64) // AppBarHeight
        .background(transparent ? Color.clear : OTSBTheme.surface)
    }
}

/// Search TextField in TopAppBar title (titleLarge, transparent containers, ImeAction.Search).
struct OTSBSearchField: View {
    @Binding var query: String
    var focus: FocusState<Bool>.Binding
    var body: some View {
        TextField("Search", text: $query) // R.string.search
            .font(OTSBTheme.font(22)) // titleLarge
            .foregroundStyle(OTSBTheme.onSurface)
            .submitLabel(.search)
            .autocorrectionDisabled()
            .focused(focus)
            .frame(maxWidth: .infinity)
    }
}

/// DraggableScrollbar approximation: trailing capsule; drag scrubs by fraction.
/// iOS-impossible exact: Compose fast-scroll thumb sizing/headerItems math.
struct OTSBDraggableScrollbar: View {
    var headerItems: Int
    var onScrub: (Double) -> Void = { _ in }
    @State private var dragging = false
    var body: some View {
        GeometryReader { geo in
            Capsule()
                .fill(OTSBTheme.onSurfaceVariant.opacity(dragging ? 0.9 : 0.45))
                .frame(width: dragging ? 8 : 4, height: 72)
                .position(x: geo.size.width - 6, y: geo.size.height / 2)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            dragging = true
                            let fraction = min(max(value.location.y / max(geo.size.height, 1), 0), 1)
                            onScrub(Double(fraction))
                        }
                        .onEnded { _ in dragging = false }
                )
        }
        .frame(width: 16)
        .accessibilityHidden(true)
    }
}

/// Toast.makeText(..., LENGTH_SHORT) / SnackbarHost approximation: bottom capsule, 2s.
struct OTSBToast: View {
    var text: String?
    var body: some View {
        if let text {
            Text(text)
                .font(OTSBTheme.font(14))
                .foregroundStyle(OTSBTheme.onSurface)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(OTSBTheme.surfaceVariant)
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                .padding(.bottom, 176) // above player-aware insets
                .transition(.opacity)
        }
    }
}

/// Connected ButtonGroup segment (Auto/Cache hero): 48pt, leading/middle/trailing corners.
/// iOS-impossible exact: Material3Expressive ButtonGroupDefaults connected shapes.
struct OTSBConnectedButton: View {
    enum Position { case leading, middle, trailing }
    var systemName: String
    var position: Position
    var filled: Bool // primary container vs surfaceVariant
    var action: () -> Void = {}
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(filled ? Color.white : OTSBTheme.onSurfaceVariant)
                .frame(maxWidth: .infinity).frame(height: 48)
                .background(filled ? OTSBTheme.accent : OTSBTheme.surfaceVariant)
                .clipShape(UnevenRoundedRectangle(
                    topLeadingRadius: position == .leading ? 24 : 6,
                    bottomLeadingRadius: position == .leading ? 24 : 6,
                    bottomTrailingRadius: position == .trailing ? 24 : 6,
                    topTrailingRadius: position == .trailing ? 24 : 6))
        }
        .buttonStyle(.plain)
    }
}

/// Hero metadata chip (Auto/Cache inline Surface; Local MetadataChip at 1529-1559).
struct OTSBMetadataChip: View {
    var systemName: String? = nil // Local only (music_note / timer, 16pt)
    var text: String
    var body: some View {
        HStack(spacing: 6) {
            if let systemName {
                Image(systemName: systemName).font(.system(size: 13))
                    .foregroundStyle(OTSBTheme.onSurfaceVariant)
            }
            Text(text)
                .font(OTSBTheme.font(12, .medium)) // labelMedium
                .foregroundStyle(OTSBTheme.onSurfaceVariant)
                .lineLimit(1)
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(OTSBTheme.secondaryContainer.opacity(0.7))
        .clipShape(RoundedRectangle(cornerRadius: systemName == nil ? 16 : 20))
    }
}

// MARK: - AutoPlaylistScreen.kt (1-919): liked / downloaded auto playlist

/// AutoPlaylistScreen(navController, scrollBehavior, viewModel: AutoPlaylistViewModel).
/// playlistId "liked" -> R.string.liked, else R.string.offline; PlaylistType LIKE/DOWNLOAD/OTHER.
/// songs == nil while loading (collectAsState(null)); order comes from the ViewModel
/// (sort prefs only written here, exactly as Android — no local re-sort).
struct OTSBAutoPlaylistScreen: View {
    var playlistID: String = "liked" // viewModel.playlist
    var songs: [OTSB5Song]? = nil // viewModel.likedSongs
    var isPlaying: Bool = false
    var mediaMetadataID: String? = nil
    var gradientColors: [Color] = [] // Palette-extracted by parent (Coil/Palette iOS-impossible here)
    var downloadStates: [String: OTSBDownloadState] = [:] // downloadUtil.downloads
    // Injected deps
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {} // navController.backToMain() (long-press back)
    var onNavigateDownloadQueue: () -> Void = {} // Screens.DownloadQueue.route
    var onPlayQueue: (_ title: String, _ songs: [OTSB5Song], _ startIndex: Int) -> Void = { _, _, _ in }
    var onAddToQueue: (_ songs: [OTSB5Song]) -> Void = { _ in }
    var onTogglePlayPause: () -> Void = {}
    var onSongMenu: (OTSB5Song) -> Void = { _ in } // SongMenu(originalSong, navController)
    var onSelectionMenu: ([OTSB5Song], _ clearSelection: @escaping () -> Void) -> Void = { _, _ in }
    var onSyncLikedSongs: () -> Void = {} // viewModel.syncLikedSongs() when ytmSync && LIKE
    var onRemoveDownloads: ([OTSB5Song]) -> Void = { _ in } // DownloadService.sendRemoveDownload per song
    var onExtractGradient: (_ thumbnailURL: String?) -> Void = { _ in }
    var onSortChanged: (_ type: OTSBAutoSortType, _ descending: Bool) -> Void = { _, _ in }

    @AppStorage("ytmSync") private var ytmSync = true // YtmSyncKey, default true
    @AppStorage("hideExplicit") private var hideExplicit = false // HideExplicitKey (read, unused in file)
    @AppStorage("disableBlur") private var disableBlur = false // DisableBlurKey
    @AppStorage("autoPlaylistSongSortType") private var sortRaw = OTSBAutoSortType.createDate.rawValue
    @AppStorage("autoPlaylistSongSortDescending") private var sortDescending = true
    @State private var isSearching = false
    @State private var query = ""
    @State private var selection = false
    @State private var selectedIDs: Set<String> = [] // ItemWrapper.isSelected
    @State private var showRemoveDownloadDialog = false // NOTE: never set true in Android file (dead dialog, kept literal)
    @State private var scrollTop: CGFloat = 0
    @State private var hapticTrigger = 0
    @FocusState private var searchFocused: Bool

    private var playlistTitle: String { playlistID == "liked" ? "Liked" : "Downloaded" }
    private var playlistType: OTSBPlaylistType {
        playlistID == "liked" ? .like : (playlistID == "downloaded" ? .download : .other)
    }
    private var sortType: OTSBAutoSortType { OTSBAutoSortType(rawValue: sortRaw) ?? .createDate }
    private var likeLength: Int { songs?.reduce(0) { $0 + $1.duration } ?? 0 } // fastSumBy duration
    private var filteredSongs: [OTSB5Song] {
        guard let songs else { return [] }
        if query.isEmpty { return songs }
        return songs.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.artistNames.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }
    /// LaunchedEffect(songs) downloadState aggregation (computed, unused by UI in Android).
    private var downloadState: OTSBDownloadState {
        guard let songs, !songs.isEmpty else { return .stopped }
        if songs.allSatisfy({ downloadStates[$0.id] == .completed }) { return .completed }
        if songs.allSatisfy({
            downloadStates[$0.id] == .queued || downloadStates[$0.id] == .downloading
                || downloadStates[$0.id] == .completed
        }) { return .downloading }
        return .stopped
    }
    private var gradientAlpha: Double {
        scrollTop >= 0 ? 1 : min(max(1 - Double(-scrollTop) / 600, 0), 1)
    }
    private var showTopBarTitle: Bool { -scrollTop > 420 } // firstVisibleItemIndex > 0 approx
    private var transparentAppBar: Bool { !disableBlur && !selection && !showTopBarTitle }
    private var headerItems: Int {
        (songs?.isEmpty == false && !isSearching) ? 2 : 0
    }

    var body: some View {
        ZStack(alignment: .top) {
            OTSBTheme.surface.ignoresSafeArea()
            if !disableBlur && !gradientColors.isEmpty && gradientAlpha > 0 {
                OTSBMeshGradient(colors: gradientColors, alpha: gradientAlpha)
                    .ignoresSafeArea()
            }
            ScrollViewReader { proxy in
                ZStack(alignment: .trailing) {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if let songs {
                                if songs.isEmpty {
                                    OTSB5EmptyPlaceholder(systemName: "music.note",
                                                         text: "The playlist is empty")
                                } else {
                                    if !isSearching { hero(songs: songs).id("header") }
                                    sortHeaderRow.id("sortHeader")
                                    ForEach(filteredSongs) { song in
                                        songRow(song).id(song.id)
                                    }
                                }
                            }
                        }
                        .background(GeometryReader { geo in
                            Color.clear.preference(key: OTSB5ScrollOffsetKey.self,
                                                   value: geo.frame(in: .named("otsbAutoScroll")).minY)
                        })
                        .padding(.bottom, 168) // LocalPlayerAwareWindowInsets
                    }
                    .coordinateSpace(name: "otsbAutoScroll")
                    .onPreferenceChange(OTSB5ScrollOffsetKey.self) { scrollTop = $0 }
                    OTSBDraggableScrollbar(headerItems: headerItems) { fraction in
                        let items = filteredSongs
                        guard !items.isEmpty else { return }
                        let index = min(Int(fraction * Double(items.count)), items.count - 1)
                        proxy.scrollTo(items[index].id, anchor: .top)
                    }
                    .padding(.trailing, 2)
                }
            }
            topBar
        }
        .background(OTSBTheme.background)
        .onAppear {
            // LaunchedEffect(Unit): ytmSync && LIKE -> syncLikedSongs (IO)
            if ytmSync && playlistType == .like { onSyncLikedSongs() }
            onExtractGradient(songs?.first?.thumbnailURL)
        }
        .onChange(of: songs?.first?.thumbnailURL) { _, url in onExtractGradient(url) }
        .onChange(of: isSearching) { _, searching in
            if searching { searchFocused = true } // focusRequester.requestFocus()
        }
        // BackHandler: searching -> exit search; else selection -> exit selection.
        // iOS-impossible exact: system back gesture cannot be intercepted; nav button does this.
        .alert("Do you really want to remove all \"\(playlistTitle)\" playlist songs from the Downloaded Songs storage?",
               isPresented: $showRemoveDownloadDialog) {
            Button("Cancel", role: .cancel) { showRemoveDownloadDialog = false }
            Button("OK") {
                showRemoveDownloadDialog = false
                onRemoveDownloads(songs ?? [])
            }
        }
    }

    // Hero header item: top = systemBars + 48, horizontal 24, bottom 16.
    private func hero(songs: [OTSB5Song]) -> some View {
        VStack(spacing: 0) {
            OTSBArtwork(urlString: songs.first?.thumbnailURL, size: 240, cornerRadius: 16)
                .shadow(color: OTSBTheme.accent.opacity(0.3), radius: 24, y: 12)
            Spacer().frame(height: 24)
            Text(playlistTitle)
                .font(OTSBTheme.font(28, .bold)) // headlineMedium bold
                .foregroundStyle(OTSBTheme.onSurface)
                .multilineTextAlignment(.center)
                .lineLimit(2).truncationMode(.tail)
            Spacer().frame(height: 8)
            HStack(spacing: 8) {
                OTSBMetadataChip(text: OTSBFormat.nSong(songs.count))
                OTSBMetadataChip(text: OTSBFormat.timeString(milliseconds: Int64(likeLength) * 1000))
            }
            Spacer().frame(height: 20)
            // Connected button group: download-queue | play | shuffle | add-to-queue
            HStack(spacing: 2) {
                OTSBConnectedButton(systemName: "arrow.down.circle", position: .leading,
                                    filled: false) { onNavigateDownloadQueue() }
                OTSBConnectedButton(systemName: "play.fill", position: .middle,
                                    filled: true) { onPlayQueue(playlistTitle, songs, 0) }
                OTSBConnectedButton(systemName: "shuffle", position: .middle,
                                    filled: true) { onPlayQueue(playlistTitle, songs.shuffled(), 0) }
                OTSBConnectedButton(systemName: "text.line.first.and.arrowtriangle.forward",
                                    position: .trailing, filled: false) { onAddToQueue(songs) }
            }
            Spacer().frame(height: 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48).padding(.horizontal, 24).padding(.bottom, 16)
    }

    private var sortHeaderRow: some View {
        HStack(spacing: 0) {
            OTSB5SortHeader(
                options: OTSBAutoSortType.allCases.map(\.label),
                selectedIndex: OTSBAutoSortType.allCases.firstIndex(of: sortType) ?? 0,
                sortDescending: sortDescending,
                onSelect: { index in
                    let type = OTSBAutoSortType.allCases[index]
                    sortRaw = type.rawValue
                    onSortChanged(type, sortDescending)
                },
                onDescendingChange: { descending in
                    sortDescending = descending
                    onSortChanged(sortType, descending)
                })
        }
        .padding(.leading, 16)
    }

    private func songRow(_ song: OTSB5Song) -> some View {
        OTSB5SongRow(song: song,
                    isActive: song.id == mediaMetadataID,
                    isPlaying: isPlaying,
                    isSelected: selectedIDs.contains(song.id) && selection,
                    showInLibraryIcon: true,
                    downloadState: downloadStates[song.id]) {
            OTSB5IconButton(systemName: "ellipsis") { onSongMenu(song) } // more_vert
        }
        .modifier(OTSBRowGesture(onTap: {
            if !selection {
                if song.id == mediaMetadataID {
                    onTogglePlayPause()
                } else if let songs {
                    onPlayQueue(playlistTitle, songs,
                                songs.firstIndex { $0.id == song.id } ?? 0)
                }
            } else {
                if selectedIDs.contains(song.id) { selectedIDs.remove(song.id) }
                else { selectedIDs.insert(song.id) }
            }
        }, onLongPress: {
            if !selection {
                selection = true
                selectedIDs = [song.id]
            }
        }, hapticTrigger: $hapticTrigger))
    }

    private var topBar: some View {
        OTSB5TopBar(transparent: transparentAppBar,
                   navSystemName: selection ? "xmark" : "chevron.left",
                   onNav: {
                       if isSearching {
                           isSearching = false; query = ""; searchFocused = false
                       } else if selection {
                           selection = false
                       } else { onNavigateUp() }
                   },
                   onNavLongPress: {
                       if !isSearching && !selection { onBackToMain() }
                   }) {
            if selection {
                Text(OTSBFormat.nSong(selectedIDs.count))
                    .font(OTSBTheme.font(22)).foregroundStyle(OTSBTheme.onSurface)
            } else if isSearching {
                OTSBSearchField(query: $query, focus: $searchFocused)
            } else if showTopBarTitle {
                Text(playlistTitle)
                    .font(OTSBTheme.font(22)).foregroundStyle(OTSBTheme.onSurface)
            }
        } actions: {
            if selection {
                let count = selectedIDs.count
                let total = songs?.count ?? 0
                OTSB5IconButton(systemName: count == total ? "minus.square" : "checkmark.square") {
                    if count == total { selectedIDs = [] } // deselect
                    else { selectedIDs = Set((songs ?? []).map(\.id)) } // select_all
                }
                OTSB5IconButton(systemName: "ellipsis") {
                    onSelectionMenu((songs ?? []).filter { selectedIDs.contains($0.id) }) {
                        selection = false
                    }
                }
            } else if !isSearching {
                OTSB5IconButton(systemName: "magnifyingglass") { isSearching = true }
            }
        }
    }
}

// MARK: - CachePlaylistScreen.kt (1-777): cached songs playlist

/// CachePlaylistScreen(navController, scrollBehavior, viewModel: CachePlaylistViewModel).
/// Sorting IS done locally here (remember(cachedSongs, sortType, sortDescending));
/// hero/queue title for playback is the literal "Cache Songs", header R.string.cached_playlist.
struct OTSBCachePlaylistScreen: View {
    var cachedSongs: [OTSB5Song] = [] // viewModel.cachedSongs
    var isPlaying: Bool = false
    var mediaMetadataID: String? = nil
    var gradientColors: [Color] = []
    var downloadStates: [String: OTSBDownloadState] = [:]
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var onPlayQueue: (_ title: String, _ songs: [OTSB5Song], _ startIndex: Int) -> Void = { _, _, _ in }
    var onAddToQueue: (_ songs: [OTSB5Song]) -> Void = { _ in }
    var onTogglePlayPause: () -> Void = {}
    var onSongMenu: (OTSB5Song) -> Void = { _ in } // SongMenu(isFromCache = true)
    var onSelectionMenu: ([OTSB5Song], _ clearSelection: @escaping () -> Void) -> Void = { _, _ in }
    var onExtractGradient: (_ thumbnailURL: String?) -> Void = { _ in }
    var onSortChanged: (_ type: OTSB5SongSortType, _ descending: Bool) -> Void = { _, _ in }

    @AppStorage("songSortType") private var sortRaw = OTSB5SongSortType.createDate.rawValue
    @AppStorage("songSortDescending") private var sortDescending = true
    @AppStorage("hideExplicit") private var hideExplicit = false // read, unused in file
    @AppStorage("disableBlur") private var disableBlur = false
    @State private var selection = false
    @State private var isSearching = false
    @State private var query = ""
    @State private var selectedIDs: Set<String> = []
    @State private var scrollTop: CGFloat = 0
    @State private var hapticTrigger = 0
    @FocusState private var searchFocused: Bool

    private var sortType: OTSB5SongSortType { OTSB5SongSortType(rawValue: sortRaw) ?? .createDate }
    /// wrappedSongs: sorted ascending per type, reversed when descending.
    private var wrappedSongs: [OTSB5Song] {
        let sorted: [OTSB5Song]
        switch sortType {
        case .createDate:
            sorted = cachedSongs.sorted {
                ($0.dateDownload ?? .distantPast) < ($1.dateDownload ?? .distantPast)
            }
        case .name:
            sorted = cachedSongs.sorted { $0.title < $1.title }
        case .artist:
            sorted = cachedSongs.sorted {
                $0.artistNames.joined() < $1.artistNames.joined()
            }
        case .playTime:
            sorted = cachedSongs.sorted { $0.totalPlayTime < $1.totalPlayTime }
        }
        return sortDescending ? Array(sorted.reversed()) : sorted
    }
    private var filteredSongs: [OTSB5Song] {
        if query.isEmpty { return wrappedSongs }
        return wrappedSongs.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.artistNames.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }
    private var gradientAlpha: Double {
        scrollTop >= 0 ? 1 : min(max(1 - Double(-scrollTop) / 600, 0), 1)
    }
    private var showTopBarTitle: Bool { -scrollTop > 420 }
    private var transparentAppBar: Bool { !disableBlur && !selection && !showTopBarTitle }
    private var headerItems: Int { (!filteredSongs.isEmpty && !isSearching) ? 2 : 0 }

    var body: some View {
        ZStack(alignment: .top) {
            OTSBTheme.surface.ignoresSafeArea()
            if !disableBlur && !gradientColors.isEmpty && gradientAlpha > 0 {
                OTSBMeshGradient(colors: gradientColors, alpha: gradientAlpha)
                    .ignoresSafeArea()
            }
            ScrollViewReader { proxy in
                ZStack(alignment: .trailing) {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if filteredSongs.isEmpty && !isSearching {
                                OTSB5EmptyPlaceholder(systemName: "music.note",
                                                     text: "The playlist is empty")
                            }
                            if filteredSongs.isEmpty && isSearching {
                                OTSB5EmptyPlaceholder(systemName: "magnifyingglass",
                                                     text: "No results found")
                            } else {
                                if !filteredSongs.isEmpty && !isSearching {
                                    hero.id("header")
                                }
                                if !filteredSongs.isEmpty {
                                    sortHeaderRow.id("sortHeader")
                                }
                                ForEach(filteredSongs) { song in
                                    songRow(song).id(song.id)
                                }
                            }
                        }
                        .background(GeometryReader { geo in
                            Color.clear.preference(key: OTSB5ScrollOffsetKey.self,
                                                   value: geo.frame(in: .named("otsbCacheScroll")).minY)
                        })
                        .padding(.bottom, 168)
                    }
                    .coordinateSpace(name: "otsbCacheScroll")
                    .onPreferenceChange(OTSB5ScrollOffsetKey.self) { scrollTop = $0 }
                    OTSBDraggableScrollbar(headerItems: headerItems) { fraction in
                        let items = filteredSongs
                        guard !items.isEmpty else { return }
                        let index = min(Int(fraction * Double(items.count)), items.count - 1)
                        proxy.scrollTo(items[index].id, anchor: .top)
                    }
                    .padding(.trailing, 2)
                }
            }
            topBar
        }
        .background(OTSBTheme.background)
        .onAppear { onExtractGradient(cachedSongs.first?.thumbnailURL) }
        .onChange(of: cachedSongs.first?.thumbnailURL) { _, url in onExtractGradient(url) }
        .onChange(of: isSearching) { _, searching in
            if searching { searchFocused = true }
        }
        // BackHandler searching/selection: see Auto note (iOS-impossible exact).
    }

    // Hero: top = systemBars + 48, horizontal 24, bottom 16; count chip only (no duration).
    private var hero: some View {
        VStack(spacing: 0) {
            OTSBArtwork(urlString: filteredSongs.first?.thumbnailURL, size: 240, cornerRadius: 16)
                .shadow(color: OTSBTheme.accent.opacity(0.3), radius: 24, y: 12)
            Spacer().frame(height: 24)
            Text("Cached") // R.string.cached_playlist
                .font(OTSBTheme.font(28, .bold))
                .foregroundStyle(OTSBTheme.onSurface)
                .multilineTextAlignment(.center)
                .lineLimit(2).truncationMode(.tail)
            Spacer().frame(height: 8)
            OTSBMetadataChip(text: OTSBFormat.nSong(filteredSongs.count))
            Spacer().frame(height: 20)
            // Connected group: play | shuffle | add-to-queue (filteredSongs)
            HStack(spacing: 2) {
                OTSBConnectedButton(systemName: "play.fill", position: .leading,
                                    filled: true) { onPlayQueue("Cache Songs", filteredSongs, 0) }
                OTSBConnectedButton(systemName: "shuffle", position: .middle,
                                    filled: true) {
                    onPlayQueue("Cache Songs", filteredSongs.shuffled(), 0)
                }
                OTSBConnectedButton(systemName: "text.line.first.and.arrowtriangle.forward",
                                    position: .trailing, filled: false) {
                    onAddToQueue(filteredSongs)
                }
            }
            Spacer().frame(height: 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48).padding(.horizontal, 24).padding(.bottom, 16)
    }

    private var sortHeaderRow: some View {
        HStack(spacing: 0) {
            OTSB5SortHeader(
                options: OTSB5SongSortType.allCases.map(\.label),
                selectedIndex: OTSB5SongSortType.allCases.firstIndex(of: sortType) ?? 0,
                sortDescending: sortDescending,
                onSelect: { index in
                    let type = OTSB5SongSortType.allCases[index]
                    sortRaw = type.rawValue
                    onSortChanged(type, sortDescending)
                },
                onDescendingChange: { descending in
                    sortDescending = descending
                    onSortChanged(sortType, descending)
                })
        }
        .padding(.leading, 16)
    }

    private func songRow(_ song: OTSB5Song) -> some View {
        OTSB5SongRow(song: song,
                    isActive: song.id == mediaMetadataID,
                    isPlaying: isPlaying,
                    isSelected: selectedIDs.contains(song.id) && selection,
                    showInLibraryIcon: true,
                    downloadState: downloadStates[song.id]) {
            OTSB5IconButton(systemName: "ellipsis") { onSongMenu(song) }
        }
        .modifier(OTSBRowGesture(onTap: {
            if !selection {
                if song.id == mediaMetadataID {
                    onTogglePlayPause()
                } else {
                    // Literal Android: queue = cachedSongs (unsorted/unfiltered),
                    // startIndex = index within cachedSongs.
                    onPlayQueue("Cache Songs", cachedSongs,
                                cachedSongs.firstIndex { $0.id == song.id } ?? 0)
                }
            } else {
                if selectedIDs.contains(song.id) { selectedIDs.remove(song.id) }
                else { selectedIDs.insert(song.id) }
            }
        }, onLongPress: {
            if !selection {
                selection = true
                selectedIDs = [song.id]
            }
        }, hapticTrigger: $hapticTrigger))
    }

    private var topBar: some View {
        OTSB5TopBar(transparent: transparentAppBar,
                   navSystemName: selection ? "xmark" : "chevron.left",
                   onNav: {
                       if isSearching {
                           isSearching = false; query = ""; searchFocused = false
                       } else if selection {
                           selection = false
                       } else { onNavigateUp() }
                   },
                   onNavLongPress: {
                       if !isSearching && !selection { onBackToMain() }
                   }) {
            if selection {
                Text(OTSBFormat.nSong(selectedIDs.count))
                    .font(OTSBTheme.font(22)).foregroundStyle(OTSBTheme.onSurface)
            } else if isSearching {
                OTSBSearchField(query: $query, focus: $searchFocused)
            } else if showTopBarTitle {
                Text("Cached")
                    .font(OTSBTheme.font(22)).foregroundStyle(OTSBTheme.onSurface)
            }
        } actions: {
            if selection {
                let count = selectedIDs.count
                let total = wrappedSongs.count
                OTSB5IconButton(systemName: count == total ? "minus.square" : "checkmark.square") {
                    if count == total { selectedIDs = [] }
                    else { selectedIDs = Set(wrappedSongs.map(\.id)) }
                }
                OTSB5IconButton(systemName: "ellipsis") {
                    onSelectionMenu(wrappedSongs.filter { selectedIDs.contains($0.id) }) {
                        selection = false
                    }
                }
            } else if !isSearching {
                OTSB5IconButton(systemName: "magnifyingglass") { isSearching = true }
            }
        }
    }
}

// MARK: - PlaylistSuggestionSection.kt (1-259): PlaylistSuggestionsSection

/// PlaylistSuggestionsSection(modifier, viewModel: LocalPlaylistViewModel).
/// Early-returns (renders nothing) when suggestions == nil && !loading, or empty && !loading.
/// Duplicate check: database.playlistDuplicates(playlistId, [id]) on IO, then dialog or add.
struct OTSBPlaylistSuggestionsSection: View {
    var suggestions: OTSBSuggestions? = nil // viewModel.playlistSuggestions
    var isLoading: Bool = false // viewModel.isLoadingSuggestions
    var playlistName: String? = nil // viewModel.playlist.value?.playlist?.name
    var playlistBrowseID: String? = nil // viewModel.playlist.value?.playlist?.browseId
    var isPlaying: Bool = false
    var mediaMetadataID: String? = nil
    var hasPlayerConnection: Bool = true // playerConnection == null guards tap
    // Injected deps
    var onCheckDuplicate: (OTSB5Song) async -> Bool = { _ in false }
    var onAddSongToPlaylist: (_ song: OTSB5Song, _ browseID: String?) async -> Bool = { _, _ in true }
    var onPlayQueue: (_ title: String, _ songs: [OTSB5Song], _ startIndex: Int) -> Void = { _, _, _ in }
    var onTogglePlayPause: () -> Void = {}
    var onRefreshSuggestions: () -> Void = {} // viewModel.resetAndLoadPlaylistSuggestions()

    @State private var showDuplicateDialog = false
    @State private var songToCheck: OTSB5Song? = nil
    @State private var toastText: String? = nil

    var body: some View {
        Group {
            if let suggestions, !(suggestions.items.isEmpty && !isLoading) {
                content(suggestions: suggestions)
            } else if suggestions == nil && isLoading {
                // Header + spinner only (currentSuggestions?.let skipped while null)
                VStack(alignment: .leading, spacing: 0) {
                    header(subtitle: nil)
                    Spacer().frame(height: 8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // else: return (nothing)
        }
        .overlay(alignment: .bottom) { OTSBToast(text: toastText) }
        .task(id: toastText) {
            guard toastText != nil else { return }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            toastText = nil
        }
        // DefaultDialog duplicates: title, body, Cancel / Add anyway.
        .alert("Duplicates", isPresented: $showDuplicateDialog) {
            Button("Cancel", role: .cancel) {
                showDuplicateDialog = false; songToCheck = nil
            }
            Button("Add anyway") {
                if let song = songToCheck {
                    Task {
                        _ = await onAddSongToPlaylist(song, playlistBrowseID)
                        toastText = playlistName.map { "Added to \($0)" } ?? "Add to playlist"
                    }
                }
                showDuplicateDialog = false; songToCheck = nil
            }
        } message: {
            Text("The song is already in your playlist") // duplicates_description_single
        }
    }

    private func header(subtitle: String?) -> some View {
        // NavigationTitle(title = you_might_like, subtitle = "i / n" when totalQueries > 1)
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("You might like")
                    .font(OTSBTheme.font(20, .semibold))
                    .foregroundStyle(OTSBTheme.onSurface)
                if let subtitle {
                    Text(subtitle)
                        .font(OTSBTheme.font(13))
                        .foregroundStyle(OTSBTheme.onSurfaceVariant)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }

    private func content(suggestions: OTSBSuggestions) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(subtitle: suggestions.totalQueries > 1
                   ? "\(suggestions.currentQueryIndex + 1) / \(suggestions.totalQueries)" : nil)
            Spacer().frame(height: 8)
            ForEach(suggestions.items) { item in
                OTSB5SongRow(song: item,
                            isActive: item.id == mediaMetadataID,
                            isPlaying: isPlaying,
                            showInLibraryIcon: false) {
                    OTSB5IconButton(systemName: "text.badge.plus") { // playlist_add
                        addTapped(item)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12)) // shapes.medium
                .contentShape(Rectangle())
                .onTapGesture {
                    guard hasPlayerConnection else { return }
                    if item.id == mediaMetadataID {
                        onTogglePlayPause()
                    } else if item.isSongItem {
                        let songItems = suggestions.items.filter(\.isSongItem)
                        if let startIndex = songItems.firstIndex(where: { $0.id == item.id }) {
                            onPlayQueue("You might like", songItems, startIndex)
                        }
                    }
                }
            }
            // Footer Box: spinner 24pt/2pt accent while loading, else Refresh suggestions.
            ZStack {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(OTSBTheme.accent)
                        .frame(width: 24, height: 24)
                } else {
                    Button { onRefreshSuggestions() } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.triangle.2.circlepath") // sync, 18pt
                                .font(.system(size: 15))
                            Text("Refresh suggestions")
                                .font(OTSBTheme.font(14, .medium))
                        }
                        .foregroundStyle(OTSBTheme.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func addTapped(_ item: OTSB5Song) {
        guard item.isSongItem else {
            toastText = "Unknown error" // R.string.error_unknown
            return
        }
        songToCheck = item
        Task {
            if await onCheckDuplicate(item) {
                showDuplicateDialog = true
            } else {
                let success = await onAddSongToPlaylist(item, playlistBrowseID)
                if success {
                    toastText = playlistName.map { "Added to \($0)" } ?? "Add to playlist"
                } else {
                    toastText = "Unknown error"
                }
            }
        }
    }
}

// MARK: - LocalPlaylistScreen.kt (1-1559): local / synced playlist

/// LocalPlaylistScreen(navController, scrollBehavior, viewModel: LocalPlaylistViewModel).
/// Order of songs comes from the ViewModel (sort prefs written here; CUSTOM = drag reorder).
/// Suggestions section embedded at list end when !selection && !isSearching.
struct OTSBLocalPlaylistScreen: View {
    var playlist: OTSBLocalPlaylist? = nil // viewModel.playlist
    var songs: [OTSBPlaylistSong] = [] // viewModel.playlistSongs
    var viewCounts: [String: Int] = [:] // viewModel.viewCounts
    var isRefreshing: Bool = false // viewModel.isRefreshing (pull-to-refresh)
    var isPlaying: Bool = false
    var mediaMetadataID: String? = nil
    var gradientColors: [Color] = []
    var downloadStates: [String: OTSBDownloadState] = [:]
    var suggestions: OTSBSuggestions? = nil
    var isLoadingSuggestions: Bool = false
    // Injected deps
    var onNavigateUp: () -> Void = {} // navigateUp / popBackStack after delete
    var onBackToMain: () -> Void = {}
    var onRefresh: () -> Void = {} // viewModel.refresh
    var onPlayQueue: (_ title: String, _ songs: [OTSB5Song], _ startIndex: Int) -> Void = { _, _, _ in }
    var onStartMix: (_ playlistID: String, _ maxMixSize: Int) -> Void = { _, _ in } // LocalMixQueue(50)
    var onTogglePlayPause: () -> Void = {}
    var onSongMenu: (_ song: OTSB5Song, _ playlistSong: OTSBPlaylistSong?) -> Void = { _, _ in }
    var onSelectionMenu: (_ songs: [OTSB5Song], _ maps: [OTSBPlaylistSong],
                          _ clearSelection: @escaping () -> Void) -> Void = { _, _, _ in }
    var onToggleLike: (OTSBLocalPlaylist) -> Void = { _ in } // update(playlist.toggleLike())
    var onDeletePlaylist: (OTSBLocalPlaylist) -> Void = { _ in } // DB delete + YouTube.deletePlaylist
    var onEditPlaylist: (_ name: String, _ thumbnailURL: String?) -> Void = { _, _ in } // DB update + renamePlaylist
    var onAssignTags: (_ playlistID: String) -> Void = { _ in } // AssignTagsDialog (other batch)
    var onSyncPlaylist: (OTSBLocalPlaylist) -> Void = { _ in } // YouTube.playlist -> clear + reinsert
    var onDownloadAll: ([OTSB5Song]) -> Void = { _ in } // DownloadRequest per song (title as data)
    var onCancelDownloads: ([OTSB5Song]) -> Void = { _ in } // sendRemoveDownload while downloading
    var onRemoveDownloads: (_ songs: [OTSB5Song], _ clearPlaylistFirst: Bool) -> Void = { _, _ in }
    var onDeleteFromPlaylist: (_ song: OTSBPlaylistSong, _ remote: Bool) -> Void = { _, _ in }
    var onReorder: (_ from: Int, _ to: Int) -> Void = { _, _ in } // DB move + YouTube.moveSongPlaylist
    var onExtractGradient: (_ thumbnailURL: String?) -> Void = { _ in }
    var onSortChanged: (_ type: OTSB5PlaylistSortType, _ descending: Bool) -> Void = { _, _ in }
    var onCheckDuplicate: (OTSB5Song) async -> Bool = { _ in false }
    var onAddSongToPlaylist: (_ song: OTSB5Song, _ browseID: String?) async -> Bool = { _, _ in true }
    var onRefreshSuggestions: () -> Void = {}

    @AppStorage("playlistSongSortType") private var sortRaw = OTSB5PlaylistSortType.custom.rawValue
    @AppStorage("playlistSongSortDescending") private var sortDescending = true
    @AppStorage("playlistEditLock") private var locked = true // PlaylistEditLockKey default true
    @AppStorage("SwipeToSong") private var swipeToSongEnabled = false // SwipeToSongKey
    @AppStorage("disableBlur") private var disableBlur = false
    @State private var isSearching = false // rememberSaveable
    @State private var query = "" // rememberSaveable TextFieldValue
    @State private var selection = false
    @State private var selectedMapIDs: Set<String> = []
    @State private var mutableSongs: [OTSBPlaylistSong] = [] // reorderable copy of songs
    @State private var dragInfo: (from: Int, to: Int)? = nil
    @State private var showAssignTagsDialog = false // NOTE: never set true in Android file (dead, kept literal)
    @State private var showEditDialog = false
    @State private var showRemoveDownloadDialog = false
    @State private var showDeletePlaylistDialog = false
    @State private var toastText: String? = nil // SnackbarHost (playlist_synced)
    @State private var scrollTop: CGFloat = 0
    @State private var hapticTrigger = 0
    @FocusState private var searchFocused: Bool

    private var sortType: OTSB5PlaylistSortType { OTSB5PlaylistSortType(rawValue: sortRaw) ?? .custom }
    private var editable: Bool { playlist?.isEditable == true }
    private var playlistLength: Int { songs.reduce(0) { $0 + $1.song.duration } }
    private var filteredSongs: [OTSBPlaylistSong] {
        if query.isEmpty { return songs }
        return songs.filter {
            $0.song.title.localizedCaseInsensitiveContains(query)
                || $0.song.artistNames.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }
    private var downloadState: OTSBDownloadState {
        guard !songs.isEmpty else { return .stopped }
        if songs.allSatisfy({ downloadStates[$0.song.id] == .completed }) { return .completed }
        if songs.allSatisfy({
            downloadStates[$0.song.id] == .queued || downloadStates[$0.song.id] == .downloading
                || downloadStates[$0.song.id] == .completed
        }) { return .downloading }
        return .stopped
    }
    private var gradientAlpha: Double {
        scrollTop >= 0 ? 1 : min(max(1 - Double(-scrollTop) / 600, 0), 1)
    }
    private var showTopBarTitle: Bool { -scrollTop > 420 }
    private var transparentAppBar: Bool { !disableBlur && !selection && !showTopBarTitle }
    private var headerItems: Int {
        let hasContent = playlist != nil
            && ((playlist?.songCount ?? 0) > 0 || (playlist?.remoteSongCount ?? 0) != 0)
        return (hasContent && !isSearching) ? 2 : 0
    }
    private var isEmptyPlaylist: Bool {
        playlist?.songCount == 0 && (playlist?.remoteSongCount ?? 0) == 0
    }

    var body: some View {
        ZStack(alignment: .top) {
            OTSBTheme.surface.ignoresSafeArea()
            if !disableBlur && !gradientColors.isEmpty && gradientAlpha > 0 {
                // Local variant: fillMaxWidth + fillMaxSize(0.55), TopCenter, zIndex -1.
                OTSBMeshGradient(colors: gradientColors, alpha: gradientAlpha, heightFraction: 1)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .ignoresSafeArea()
            }
            ScrollViewReader { proxy in
                ZStack(alignment: .trailing) {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if let playlist {
                                if isEmptyPlaylist {
                                    OTSB5EmptyPlaceholder(systemName: "music.note",
                                                         text: "The playlist is empty")
                                } else {
                                    if !isSearching { hero(playlist: playlist).id("header") }
                                    sortHeaderRow.id("sort_header")
                                }
                            }
                            if !selection {
                                ForEach(isSearching ? filteredSongs : mutableSongs) { song in
                                    songRow(song, inSelectionList: false).id(song.mapID)
                                }
                            } else {
                                ForEach(filteredSongs) { song in
                                    songRow(song, inSelectionList: true).id(song.mapID)
                                }
                            }
                            if !selection && !isSearching {
                                OTSBPlaylistSuggestionsSection(
                                    suggestions: suggestions,
                                    isLoading: isLoadingSuggestions,
                                    playlistName: playlist?.name,
                                    playlistBrowseID: playlist?.browseID,
                                    isPlaying: isPlaying,
                                    mediaMetadataID: mediaMetadataID,
                                    onCheckDuplicate: onCheckDuplicate,
                                    onAddSongToPlaylist: onAddSongToPlaylist,
                                    onPlayQueue: onPlayQueue,
                                    onTogglePlayPause: onTogglePlayPause,
                                    onRefreshSuggestions: onRefreshSuggestions)
                                .padding(.vertical, 16)
                            }
                        }
                        .background(GeometryReader { geo in
                            Color.clear.preference(key: OTSB5ScrollOffsetKey.self,
                                                   value: geo.frame(in: .named("otsbLocalScroll")).minY)
                        })
                        .padding(.bottom, 168)
                    }
                    .coordinateSpace(name: "otsbLocalScroll")
                    .onPreferenceChange(OTSB5ScrollOffsetKey.self) { scrollTop = $0 }
                    .refreshable { onRefresh() } // pullToRefresh(viewModel::refresh)
                    OTSBDraggableScrollbar(headerItems: headerItems) { fraction in
                        let items = isSearching ? filteredSongs : mutableSongs
                        guard !items.isEmpty else { return }
                        let index = min(Int(fraction * Double(items.count)), items.count - 1)
                        proxy.scrollTo(items[index].mapID, anchor: .top)
                    }
                    .padding(.trailing, 2)
                }
            }
            topBar
            if isRefreshing {
                // PullToRefreshDefaults.Indicator (TopCenter, player-aware padding)
                ProgressView().tint(OTSBTheme.accent).padding(.top, 72)
            }
        }
        .background(OTSBTheme.background)
        .overlay(alignment: .bottom) { OTSBToast(text: toastText) }
        .task(id: toastText) {
            guard toastText != nil else { return }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            toastText = nil
        }
        .onAppear {
            mutableSongs = songs
            onExtractGradient(playlist?.thumbnails.first)
        }
        .onChange(of: songs) { _, newSongs in mutableSongs = newSongs }
        .onChange(of: playlist?.thumbnails) { _, thumbs in onExtractGradient(thumbs?.first) }
        .onChange(of: isSearching) { _, searching in
            if searching { searchFocused = true }
        }
        .onChange(of: showAssignTagsDialog) { _, show in
            // AssignTagsDialog(database, playlistId): body in other batch -> closure.
            if show, let playlist { onAssignTags(playlist.id); showAssignTagsDialog = false }
        }
        // BackHandler searching/selection: see Auto note (iOS-impossible exact).
        .alert("Do you really want to remove all \"\(playlist?.name ?? "")\" playlist songs from the Downloaded Songs storage?",
               isPresented: $showRemoveDownloadDialog) {
            Button("Cancel", role: .cancel) { showRemoveDownloadDialog = false }
            Button("OK") {
                showRemoveDownloadDialog = false
                // if (!editable) clearPlaylist(playlist.id) before removing downloads
                onRemoveDownloads(songs.map(\.song), !editable)
            }
        }
        .alert("Do you really want to delete the playlist \"\(playlist?.name ?? "")\"?",
               isPresented: $showDeletePlaylistDialog) {
            Button("Cancel", role: .cancel) { showDeletePlaylistDialog = false }
            Button("OK") {
                showDeletePlaylistDialog = false
                if let playlist { onDeletePlaylist(playlist) }
                onNavigateUp() // popBackStack
            }
        }
        .sheet(isPresented: $showEditDialog) {
            if let playlist {
                OTSBEditPlaylistDialog(
                    initialName: playlist.name,
                    initialThumbnailURL: playlist.thumbnailURL,
                    fallbackThumbnails: playlist.songThumbnails,
                    onDismiss: { showEditDialog = false },
                    onSave: { name, thumbnailURL in
                        onEditPlaylist(name, thumbnailURL)
                        showEditDialog = false
                    })
            }
        }
    }

    // Hero header: top = systemBars + AppBarHeight(64); artwork box padding top 8 bottom 20.
    private func hero(playlist: OTSBLocalPlaylist) -> some View {
        VStack(spacing: 0) {
            heroArtwork(playlist: playlist)
                .padding(.top, 8).padding(.bottom, 20)
            Text(playlist.name)
                .font(OTSBTheme.font(24, .bold)) // headlineSmall bold
                .foregroundStyle(OTSBTheme.onSurface)
                .multilineTextAlignment(.center)
                .lineLimit(2).truncationMode(.tail)
                .padding(.horizontal, 32)
            Spacer().frame(height: 16)
            HStack(spacing: 0) {
                let songCount = (playlist.songCount == 0 && playlist.remoteSongCount != nil)
                    ? (playlist.remoteSongCount ?? 0) : playlist.songCount
                OTSBMetadataChip(systemName: "music.note",
                                 text: OTSBFormat.nSong(songCount))
                if playlistLength > 0 {
                    Spacer()
                    OTSBMetadataChip(systemName: "timer",
                                     text: OTSBFormat.timeString(
                                        milliseconds: Int64(playlistLength) * 1000))
                }
            }
            .padding(.horizontal, 48)
            Spacer().frame(height: 24)
            actionRow(playlist: playlist)
            // Start Mix row: horizontal 20, vertical 20, full-width 48pt pill, mix icon only.
            Button {
                onStartMix(playlist.id, 50)
            } label: {
                Image(systemName: "shuffle.circle.fill") // R.drawable.mix
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 48)
                    .background(OTSBTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20).padding(.vertical, 20)
            .accessibilityLabel("Start Mix")
            Spacer().frame(height: 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 64) // AppBarHeight (safe area supplies systemBars)
    }

    private func heroArtwork(playlist: OTSBLocalPlaylist) -> some View {
        Group {
            if playlist.thumbnails.count == 1 {
                OTSBArtwork(urlString: playlist.thumbnails[0], size: 240, cornerRadius: 16)
            } else if playlist.thumbnails.count > 1 {
                // Grid of 4 thumbnails, 120pt each quadrant.
                ZStack {
                    ForEach(0..<4, id: \.self) { index in
                        OTSBArtwork(urlString: index < playlist.thumbnails.count
                                        ? playlist.thumbnails[index] : nil,
                                    size: 120, cornerRadius: 0)
                            .offset(x: index % 2 == 0 ? -60 : 60,
                                    y: index < 2 ? -60 : 60)
                    }
                }
                .frame(width: 240, height: 240)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                ZStack {
                    OTSBTheme.surfaceVariant
                    Image(systemName: "text.line.first.and.arrowtriangle.forward") // queue_music
                        .font(.system(size: 64))
                        .foregroundStyle(OTSBTheme.onSurfaceVariant)
                }
                .frame(width: 240, height: 240)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .shadow(color: (gradientColors.first ?? OTSBTheme.accent).opacity(0.5),
                radius: 24, y: 12)
    }

    // Action row: [delete|like circle 48] [play pill flex] [shuffle pill flex]
    // [download circle 48] [edit|sync circle 48], spacing 12, horizontal 24.
    private func actionRow(playlist: OTSBLocalPlaylist) -> some View {
        HStack(spacing: 12) {
            if editable {
                circleButton(systemName: "trash", tint: OTSBTheme.error) {
                    showDeletePlaylistDialog = true
                }
            } else {
                let liked = playlist.bookmarkedAt != nil
                circleButton(systemName: liked ? "heart.fill" : "heart",
                             tint: liked ? OTSBTheme.error : OTSBTheme.onSurfaceVariant) {
                    onToggleLike(playlist)
                }
            }
            pillButton(systemName: "play.fill") {
                onPlayQueue(playlist.name, songs.map(\.song), 0)
            }
            pillButton(systemName: "shuffle") {
                onPlayQueue(playlist.name, songs.shuffled().map(\.song), 0)
            }
            Button {
                switch downloadState {
                case .completed:
                    showRemoveDownloadDialog = true
                case .downloading:
                    onCancelDownloads(songs.map(\.song))
                default:
                    onDownloadAll(songs.map(\.song))
                }
            } label: {
                ZStack {
                    Circle().fill(OTSBTheme.surfaceVariant)
                    switch downloadState {
                    case .completed:
                        Image(systemName: "arrow.down.circle.fill") // offline
                            .font(.system(size: 20)).foregroundStyle(OTSBTheme.accent)
                    case .downloading:
                        ProgressView().controlSize(.small).tint(OTSBTheme.accent)
                            .frame(width: 24, height: 24)
                    default:
                        Image(systemName: "arrow.down") // download
                            .font(.system(size: 20))
                            .foregroundStyle(OTSBTheme.onSurfaceVariant)
                    }
                }
                .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            circleButton(systemName: editable ? "pencil" : "arrow.triangle.2.circlepath",
                         tint: OTSBTheme.onSurfaceVariant) {
                if editable {
                    showEditDialog = true
                } else if playlist.browseID != nil {
                    onSyncPlaylist(playlist)
                    toastText = "Playlist synced" // R.string.playlist_synced (shown immediately)
                }
            }
        }
        .padding(.horizontal, 24)
    }

    private func circleButton(systemName: String, tint: Color,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .background(OTSBTheme.surfaceVariant)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private func pillButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 48)
                .background(OTSBTheme.accent)
                .clipShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
    }

    private var sortHeaderRow: some View {
        HStack(spacing: 0) {
            OTSB5SortHeader(
                options: OTSB5PlaylistSortType.allCases.map(\.label),
                selectedIndex: OTSB5PlaylistSortType.allCases.firstIndex(of: sortType) ?? 0,
                sortDescending: sortDescending,
                allowDescending: sortType != .custom, // SortHeader CUSTOM rule
                onSelect: { index in
                    let type = OTSB5PlaylistSortType.allCases[index]
                    sortRaw = type.rawValue
                    onSortChanged(type, sortDescending)
                },
                onDescendingChange: { descending in
                    sortDescending = descending
                    onSortChanged(sortType, descending)
                })
            if editable && sortType == .custom {
                OTSB5IconButton(systemName: locked ? "lock.fill" : "lock.open.fill") {
                    locked = !locked
                }
                .padding(.horizontal, 6)
            }
        }
        .padding(.leading, 16)
    }

    // Song row (both list branches share SongListItem; differences noted inline).
    private func songRow(_ song: OTSBPlaylistSong, inSelectionList: Bool) -> some View {
        let row = OTSB5SongRow(
            song: song.song,
            isActive: song.song.id == mediaMetadataID,
            isPlaying: isPlaying,
            isSelected: inSelectionList && selectedMapIDs.contains(song.mapID) && selection,
            showInLibraryIcon: true,
            viewCountText: viewCounts[song.song.id].map { OTSBFormat.compactCount($0) },
            downloadState: downloadStates[song.song.id]) {
            HStack(spacing: 0) {
                OTSB5IconButton(systemName: "ellipsis") {
                    // Non-selection passes playlistSong; selection branch omits it (literal).
                    onSongMenu(song.song, inSelectionList ? nil : song)
                }
                if sortType == .custom && !locked && !selection && !isSearching && editable {
                    dragHandle(for: song)
                }
            }
        }
        .modifier(OTSBRowGesture(onTap: {
            if inSelectionList {
                // selection branch: toggle (the !selection play path is unreachable there)
                if selectedMapIDs.contains(song.mapID) { selectedMapIDs.remove(song.mapID) }
                else { selectedMapIDs.insert(song.mapID) }
            } else if song.song.id == mediaMetadataID {
                onTogglePlayPause()
            } else {
                onPlayQueue(playlist?.name ?? "", songs.map(\.song),
                            songs.firstIndex { $0.mapID == song.mapID } ?? 0)
            }
        }, onLongPress: {
            if !selection { selection = true }
            selectedMapIDs = [song.mapID]
        }, hapticTrigger: $hapticTrigger))

        // SwipeToDismissBox gating differs per branch (literal):
        // non-selection: locked || selection || swipeToSongEnabled -> plain
        // selection:     locked || !editable || swipeToSongEnabled -> plain
        let swipeDisabled = inSelectionList
            ? (locked || !editable || swipeToSongEnabled)
            : (locked || selection || swipeToSongEnabled)
        return Group {
            if swipeDisabled {
                row
            } else {
                OTSBSwipeDeleteRow {
                    // Non-selection also removes remotely (browseId/setVideoId);
                    // selection branch deletes locally only.
                    onDeleteFromPlaylist(song, !inSelectionList)
                } content: { row }
            }
        }
    }

    /// draggableHandle: drag vertically to reorder mutableSongs live; commit on release
    /// (dragInfo from/to -> DB move + YouTube.moveSongPlaylist via onReorder).
    /// iOS-impossible exact: sh.calvin.reorderable auto-scroll/offset animation.
    private func dragHandle(for song: OTSBPlaylistSong) -> some View {
        Image(systemName: "line.3.horizontal") // drag_handle
            .font(.system(size: 20))
            .foregroundStyle(OTSBTheme.onSurfaceVariant)
            .frame(width: 48, height: 48)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        guard let current = mutableSongs.firstIndex(where: { $0.mapID == song.mapID })
                        else { return }
                        if dragInfo == nil { dragInfo = (from: current, to: current) }
                        let steps = Int(value.translation.height / 72) // approx row height
                        let origin = dragInfo?.from ?? current
                        let target = min(max(origin + steps, 0), mutableSongs.count - 1)
                        if target != current {
                            let item = mutableSongs.remove(at: current)
                            mutableSongs.insert(item, at: target)
                            dragInfo = (from: origin, to: target)
                        }
                    }
                    .onEnded { _ in
                        if let info = dragInfo, info.from != info.to {
                            onReorder(info.from, info.to)
                        }
                        dragInfo = nil
                    }
            )
    }

    private var topBar: some View {
        OTSB5TopBar(transparent: transparentAppBar,
                   navSystemName: selection ? "xmark" : "chevron.left",
                   onNav: {
                       if isSearching {
                           isSearching = false; query = ""
                       } else if selection {
                           selection = false
                       } else { onNavigateUp() }
                   },
                   onNavLongPress: {
                       // Literal Local: long-press back whenever !isSearching (even in selection).
                       if !isSearching { onBackToMain() }
                   }) {
            if selection {
                Text(OTSBFormat.nSong(selectedMapIDs.count))
                    .font(OTSBTheme.font(22)).foregroundStyle(OTSBTheme.onSurface)
            } else if isSearching {
                OTSBSearchField(query: $query, focus: $searchFocused)
            } else if showTopBarTitle {
                Text(playlist?.name ?? "")
                    .font(OTSBTheme.font(22)).foregroundStyle(OTSBTheme.onSurface)
                    .lineLimit(1)
            }
        } actions: {
            if selection {
                let count = selectedMapIDs.count
                let total = filteredSongs.count // wrappedSongs = filteredSongs wrappers
                OTSB5IconButton(systemName: count == total ? "minus.square" : "checkmark.square") {
                    if count == total { selectedMapIDs = [] }
                    else { selectedMapIDs = Set(filteredSongs.map(\.mapID)) }
                }
                OTSB5IconButton(systemName: "ellipsis") {
                    let selected = filteredSongs.filter { selectedMapIDs.contains($0.mapID) }
                    onSelectionMenu(selected.map(\.song), selected) {
                        selection = false
                        selectedMapIDs = [] // wrappedSongs.clear()
                    }
                }
            } else if !isSearching {
                OTSB5IconButton(systemName: "magnifyingglass") { isSearching = true }
            }
        }
    }
}

/// SwipeToDismissBox(positionalThreshold = totalDistance, empty background):
/// full-width swipe either direction deletes. iOS approximation via horizontal drag.
struct OTSBSwipeDeleteRow<Content: View>: View {
    var onDelete: () -> Void
    @ViewBuilder var content: () -> Content
    @State private var offset: CGFloat = 0
    @State private var processed = false
    var body: some View {
        GeometryReader { geo in
            content()
                .offset(x: offset)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 24)
                        .onChanged { value in
                            guard abs(value.translation.width) > abs(value.translation.height)
                            else { return }
                            offset = value.translation.width
                            if !processed && abs(offset) >= geo.size.width * 0.9 {
                                processed = true
                                onDelete()
                            }
                        }
                        .onEnded { _ in
                            withAnimation(.easeOut(duration: 0.2)) { offset = 0 }
                            processed = false
                        }
                )
        }
        .frame(height: 72)
    }
}

/// EditPlaylistDialog(initialName, initialThumbnailUrl, fallbackThumbnails, onSave):
/// simplified replica (full component in another batch) — name field + thumbnail picker.
struct OTSBEditPlaylistDialog: View {
    var initialName: String
    var initialThumbnailURL: String? = nil
    var fallbackThumbnails: [String] = []
    var onDismiss: () -> Void = {}
    var onSave: (_ name: String, _ thumbnailURL: String?) -> Void = { _, _ in }
    @State private var name = ""
    @State private var thumbnailURL: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Edit playlist")
                .font(OTSBTheme.font(20, .semibold))
                .foregroundStyle(OTSBTheme.onSurface)
            HStack(spacing: 16) {
                OTSBArtwork(urlString: thumbnailURL, size: 96, cornerRadius: 12)
                TextField("Name", text: $name)
                    .font(OTSBTheme.font(16))
                    .foregroundStyle(OTSBTheme.onSurface)
                    .padding(12)
                    .background(OTSBTheme.surfaceVariant)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            if !fallbackThumbnails.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(fallbackThumbnails, id: \.self) { url in
                            OTSBArtwork(urlString: url, size: 64, cornerRadius: 8)
                                .overlay(RoundedRectangle(cornerRadius: 8)
                                    .stroke(thumbnailURL == url
                                                ? OTSBTheme.accent : Color.clear,
                                            lineWidth: 2))
                                .onTapGesture { thumbnailURL = url }
                        }
                    }
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { onDismiss() }
                    .font(OTSBTheme.font(15, .medium))
                    .foregroundStyle(OTSBTheme.onSurfaceVariant)
                Button("Save") { onSave(name, thumbnailURL) }
                    .font(OTSBTheme.font(15, .semibold))
                    .foregroundStyle(OTSBTheme.accent)
                    .padding(.leading, 24)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OTSBTheme.surface)
        .presentationDetents([.medium])
        .onAppear {
            name = initialName
            thumbnailURL = initialThumbnailURL
        }
    }
}

// MARK: - LocalPlaylistScreen.kt MetadataChip (1529-1559)
// Ported as OTSBMetadataChip(systemName:text:) in shared components above:
// Surface RoundedCornerShape(20), surfaceVariant alpha .7, Row padding 12x6 spacing 6,
// icon 16 onSurfaceVariant, labelMedium text maxLines 1.

// screensB_part6.swift — Batch 8A part 6: LINE-BY-LINE Android (Compose) -> iOS 17 SwiftUI port.
// Parent adds imports (SwiftUI/Foundation); NO imports in this fragment, per task.
// Sources (read in full, in chunks):
//   ui/screens/playlist/OnlinePlaylistScreen.kt   (1187 lines)
//   ui/screens/playlist/SpotifyPlaylistScreen.kt  ( 963 lines)
//   ui/screens/playlist/TopPlaylistScreen.kt      ( 926 lines)
// ALL types are OTSB6-prefixed (OTSB family; "6" = part 6, grep-verified no dupes in
// /tmp/*.swift or OpenTuneIOS at write time). No extensions on system types.
// Theme literals per task: accent #ED5564, bg #050507, surface #0D0D10, surfaceVariant
// #141418; Poppins via Font.custom("Poppins-…"). MaterialTheme.colorScheme.primary ->
// accent, .surface -> #0D0D10 (page bg uses #050507), .surfaceVariant -> #141418,
// .onSurfaceVariant -> white 0.7, .error -> accent-red (favorite/error text).
// Deps are injected config structs (OTSB6…Deps) with closure/binding-style defaults;
// parent re-renders with fresh config (Compose StateFlow collectAsState equivalent).
// Prefs are literal @AppStorage: DisableBlurKey="disableBlur", HideExplicitKey=
// "hideExplicit" (constants/PreferenceKeys.kt:42,84), both default false.
// LocalPlayerAwareWindowInsets (+ime) -> bottom content padding 168 (floating toolbar
// 72 + mini player 64 + spacing) + SwiftUI safe area / keyboard avoidance.
// AppBarHeight = 64 (constants/Dimensions.kt:32); TopPlaylist header uses literal 48.
// iOS-impossible items are captioned inline where they occur (BackHandler,
// DraggableScrollbar, Palette/Coil extraction, CircularWavyProgressIndicator,
// ExoPlayer DownloadService, Toast/SnackbarHost, Hilt/NavController/TopAppBarScrollBehavior).

// MARK: - Shared style / format helpers (MaterialTheme + StringUtils replicas)

enum OTSB6Style {
    static let accent = Color(red: 237 / 255, green: 85 / 255, blue: 100 / 255)   // #ED5564
    static let background = Color(red: 5 / 255, green: 5 / 255, blue: 7 / 255)     // #050507
    static let surface = Color(red: 13 / 255, green: 13 / 255, blue: 16 / 255)     // #0D0D10
    static let surfaceVariant = Color(red: 20 / 255, green: 20 / 255, blue: 24 / 255) // #141418
    static let onSurface = Color.white
    static let onSurfaceVariant = Color.white.opacity(0.7)
    static let error = Color(red: 1, green: 0.32, blue: 0.32)
    static let bottomInset: CGFloat = 168 // LocalPlayerAwareWindowInsets replica

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .bold: name = "Poppins-Bold"
        case .semibold: name = "Poppins-SemiBold"
        case .medium: name = "Poppins-Medium"
        default: name = "Poppins-Regular"
        }
        return .custom(name, size: size)
    }

    /// R.plurals.n_song: one="%d song", other="%d songs".
    static func nSong(_ count: Int) -> String { count == 1 ? "1 song" : "\(count) songs" }

    /// utils/StringUtils.makeTimeString(durationMs) — duration branch only
    /// (epoch-millis date heuristic omitted: callers pass summed durations).
    static func makeTimeString(_ durationMs: Int64?) -> String {
        guard let durationMs, durationMs >= 0 else { return "" }
        var sec = durationMs / 1000
        let day = sec / 86400; sec %= 86400
        let hour = sec / 3600; sec %= 3600
        let minute = sec / 60; sec %= 60
        if day > 0 { return "\(day)d \(hour)h \(minute)m \(sec)s" }
        if hour > 0 { return "\(hour)h \(minute)m \(sec)s" }
        return String(format: "%d:%02d", minute, sec)
    }

    /// ui/utils/StringUtils.formatCompactCount (1.2K / 34K / 1.2M / 1.2B, floor 1dp).
    static func formatCompactCount(_ count: Int64) -> String {
        let absValue = count < 0 ? -count : count
        let prefix = count < 0 ? "-" : ""
        func oneDecimal(_ divisor: Int64) -> String {
            let value = (Double(absValue) / (Double(divisor) / 10)).rounded(.down) / 10
            var text = String(format: "%.1f", value)
            if text.hasSuffix(".0") { text = String(text.dropLast(2)) }
            return text
        }
        switch absValue {
        case ..<1_000: return "\(count)"
        case ..<10_000: return prefix + oneDecimal(1_000) + "K"
        case ..<1_000_000: return prefix + "\(absValue / 1_000)K"
        case ..<10_000_000: return prefix + oneDecimal(1_000_000) + "M"
        case ..<1_000_000_000: return prefix + "\(absValue / 1_000_000)M"
        case ..<10_000_000_000: return prefix + oneDecimal(1_000_000_000) + "B"
        default: return prefix + "\(absValue / 1_000_000_000)B"
        }
    }
}

// MARK: - Shared models (flattened Android entities for the UI layer)

/// innertube WatchEndpoint / play/shuffle/radio endpoints (params kept verbatim).
struct OTSB6Endpoint: Equatable, Hashable {
    var videoId: String? = nil
    var playlistId: String? = nil
    var params: String? = nil
}

/// innertube Artist (id nullable) / Spotify artist / DB artist, flattened.
struct OTSB6ArtistRef: Equatable, Hashable {
    var id: String? = nil
    var name: String
}

/// innertube SongItem flattened (endpoint = song.endpoint, may be nil).
struct OTSB6SongItem: Identifiable, Equatable {
    var id: String
    var title: String
    var artists: [OTSB6ArtistRef] = []
    var thumbnailURL: URL? = nil
    var durationText: String? = nil
    var explicit: Bool = false
    var endpoint: OTSB6Endpoint? = nil
}

/// innertube PlaylistItem flattened (OnlinePlaylistViewModel.playlist).
struct OTSB6OnlinePlaylist: Equatable {
    var id: String
    var title: String
    var thumbnailURL: URL? = nil
    var author: OTSB6ArtistRef? = nil
    var songCountText: String? = nil
    var isEditable: Bool = false
    var playEndpoint: OTSB6Endpoint? = nil
    var shuffleEndpoint: OTSB6Endpoint? = nil
    var radioEndpoint: OTSB6Endpoint? = nil
}

/// dbPlaylist?.playlist presence + bookmarkedAt != nil, flattened.
struct OTSB6DBPlaylistState: Equatable {
    var exists: Bool = false
    var bookmarked: Bool = false
}

/// models.MediaMetadata subset used by the three screens.
struct OTSB6NowPlaying: Equatable {
    var id: String? = nil
    var title: String = ""
    var artists: [OTSB6ArtistRef] = []
    var albumId: String? = nil
    var albumTitle: String? = nil
    var durationSeconds: Int64 = 0
    var thumbnailURL: URL? = nil
    var spotifyTrackId: String? = nil
}

/// spotify.models.SpotifyPlaylist / SpotifyTrack flattened. thumbnailURL is the
/// already-resized (544x544) SpotifyMapper.getPlaylistThumbnail result.
struct OTSB6SpotifyPlaylist: Equatable {
    var id: String
    var name: String
    var ownerDisplayName: String? = nil
    var playlistDescription: String? = nil
    var tracksTotal: Int? = nil
    var thumbnailURL: URL? = nil
}

struct OTSB6SpotifyAlbum: Equatable, Hashable {
    var id: String = ""
    var name: String = ""
}

struct OTSB6SpotifyTrack: Identifiable, Equatable {
    var id: String
    var name: String
    var artists: [OTSB6ArtistRef] = []
    var album: OTSB6SpotifyAlbum? = nil
    var durationMs: Int = 0
    var thumbnailURL: URL? = nil // SpotifyMapper.getTrackThumbnail(this)
}

/// db.entities.Song flattened: wrapper id (item.id) vs song id (item.song.id) kept apart.
struct OTSB6TopSong: Identifiable, Equatable {
    var id: String
    var songId: String
    var title: String
    var artists: [OTSB6ArtistRef] = []
    var thumbnailURL: URL? = nil
    var durationSeconds: Int = 0
    var inLibrary: Bool = false
}

/// media3 Download.STATE_* subset.
enum OTSB6DownloadState: Equatable {
    case stopped, queued, downloading, completed
}

/// constants.MyTopFilter (PreferenceKeys.kt:360) + TopPlaylist sortTypeText labels.
enum OTSB6MyTopFilter: String, CaseIterable, Equatable {
    case allTime, day, week, month, year
    var label: String {
        switch self {
        case .allTime: return "All time"        // R.string.all_time
        case .day: return "Past 24 hours"       // R.string.past_24_hours
        case .week: return "Past week"          // R.string.past_week
        case .month: return "Past month"        // R.string.past_month
        case .year: return "Past year"          // R.string.past_year
        }
    }
}

// MARK: - Shared components (ui/component replicas used by all three screens)

/// Scroll offset reporting (LazyListState.firstVisibleItemIndex/ScrollOffset replica).
struct OTSB6ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// Zero-height sentinel at scroll-content top; offset 0 at rest, grows scrolling up.
struct OTSB6ScrollSentinel: View {
    var spaceName: String
    var topInset: CGFloat
    var body: some View {
        Color.clear.frame(height: 0)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(
                        key: OTSB6ScrollOffsetKey.self,
                        value: topInset - geo.frame(in: .named(spaceName)).minY)
                })
    }
}

/// Mesh gradient background layer (drawBehind radial blobs + vertical fade).
/// gradientColors come from PlayerColorExtractor via deps extraction closure —
/// iOS-impossible: AndroidX Palette + Coil bitmap load have no SwiftUI equivalent;
/// parent extracts (e.g. CoreImage) and injects [Color]. Blob alphas/centers/radii
/// are literal: c0 .75/.4 @(0.5,0.15) r0.8w; c1 .55/.3 @(0.1,0.4) r0.6w;
/// c2 .5/.25 @(0.9,0.35) r0.55w; c3 .35/.18 @(0.25,0.65) r0.75w (c3 fallback c0);
/// c4 .3/.15 @(0.55,0.85) r0.9w (c4 fallback c1); <3 colors: single .7/.35 blob
/// @(0.5,0.25) r0.85w. Fade: transparent,transparent,surface .22a,.55a,surface.
struct OTSB6MeshGradient: View {
    var colors: [Color]
    var alpha: CGFloat // gradientAlpha = clamp(1 - offset/600), 0 past header
    var blobHeightFactor: CGFloat = 1 // TopPlaylist: 0.55 of full height
    var fadeStartFactor: CGFloat = 0.4 // TopPlaylist: fade starts 0.35 of full height
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height * blobHeightFactor
            func blob(_ color: Color, _ a1: CGFloat, _ a2: CGFloat,
                      _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) {
                let rect = CGRect(x: 0, y: 0, width: w, height: size.height)
                context.fill(Path(rect), with: .radialGradient(
                    Gradient(colors: [color.opacity(alpha * a1),
                                      color.opacity(alpha * a2), .clear]),
                    center: CGPoint(x: w * cx, y: h * cy),
                    startRadius: 0, endRadius: w * r))
            }
            if colors.count >= 3 {
                let c0 = colors[0], c1 = colors[1], c2 = colors[2]
                let c3 = colors.count > 3 ? colors[3] : c0
                let c4 = colors.count > 4 ? colors[4] : c1
                blob(c0, 0.75, 0.4, 0.5, 0.15, 0.8)
                blob(c1, 0.55, 0.3, 0.1, 0.4, 0.6)
                blob(c2, 0.5, 0.25, 0.9, 0.35, 0.55)
                blob(c3, 0.35, 0.18, 0.25, 0.65, 0.75)
                blob(c4, 0.3, 0.15, 0.55, 0.85, 0.9)
            } else if let first = colors.first {
                blob(first, 0.7, 0.35, 0.5, 0.25, 0.85)
            }
            let fade = CGRect(x: 0, y: size.height * fadeStartFactor,
                              width: w, height: size.height * (1 - fadeStartFactor))
            context.fill(Path(fade), with: .linearGradient(
                Gradient(colors: [.clear, .clear,
                                  OTSB6Style.surface.opacity(alpha * 0.22),
                                  OTSB6Style.surface.opacity(alpha * 0.55),
                                  OTSB6Style.surface]),
                startPoint: CGPoint(x: 0, y: fade.minY),
                endPoint: CGPoint(x: 0, y: size.height)))
        }
        .allowsHitTesting(false)
    }
}

/// Coil AsyncImage(contentScale=Crop) replica with surfaceVariant placeholder.
struct OTSB6Artwork: View {
    var url: URL? = nil
    var cornerRadius: CGFloat = 16
    var placeholderIcon: String = "music.note" // R.drawable.music_note / queue_music
    var placeholderIconSize: CGFloat = 80
    var body: some View {
        ZStack {
            OTSB6Style.surfaceVariant
            if let url {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Image(systemName: placeholderIcon)
                        .font(.system(size: placeholderIconSize * 0.8))
                        .foregroundStyle(OTSB6Style.onSurfaceVariant)
                }
            } else {
                Image(systemName: placeholderIcon)
                    .font(.system(size: placeholderIconSize * 0.8))
                    .foregroundStyle(OTSB6Style.onSurfaceVariant)
            }
        }
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

/// ui/component/IconButton.kt: tap + optional long-press (backToMain), 48pt target.
struct OTSB6IconButton: View {
    var systemName: String
    var iconSize: CGFloat = 24
    var tint: Color = OTSB6Style.onSurface
    var action: () -> Void = {}
    var longPressAction: (() -> Void)? = nil
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: iconSize * 0.82))
            .foregroundStyle(tint)
            .frame(width: 48, height: 48)
            .contentShape(Rectangle())
            .gesture(LongPressGesture(minimumDuration: 0.45)
                .exclusively(before: TapGesture())
                .onEnded { value in
                    switch value {
                    case .first: longPressAction?()
                    case .second: action()
                    }
                })
            .accessibilityAddTraits(.isButton)
    }
}

/// Surface(shape=CircleShape, surfaceVariant, 48dp) + centered 24dp icon.
struct OTSB6CircleButton: View {
    var systemName: String
    var tint: Color = OTSB6Style.onSurfaceVariant
    var action: () -> Void = {}
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 24 * 0.82))
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .background(OTSB6Style.surfaceVariant, in: Circle())
        }
        .buttonStyle(.plain)
    }
}

/// Button(shape=RoundedCornerShape(24dp), weight(1f), height(48dp)) icon-only pill.
struct OTSB6PillButton: View {
    var systemName: String
    var enabled: Bool = true
    var accessibilityLabel: String = ""
    var action: () -> Void = {}
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 24 * 0.82))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(OTSB6Style.accent.opacity(enabled ? 1 : 0.4),
                            in: RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// Private MetadataChip(icon,text) — identical in Online (L1169) & Spotify (L942):
/// Surface(RoundedCornerShape(20dp), surfaceVariant 0.7) > Row(pad 12/6, spaced 6)
/// Icon 16 onSurfaceVariant + Text labelMedium(12) onSurfaceVariant maxLines 1.
struct OTSB6MetadataChip: View {
    var systemName: String
    var text: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemName)
                .font(.system(size: 16 * 0.82))
                .foregroundStyle(OTSB6Style.onSurfaceVariant)
            Text(text)
                .font(OTSB6Style.font(12, .medium))
                .foregroundStyle(OTSB6Style.onSurfaceVariant)
                .lineLimit(1)
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(OTSB6Style.surfaceVariant.opacity(0.7),
                    in: RoundedRectangle(cornerRadius: 20))
    }
}

/// TopPlaylist inline chips: Surface(RoundedCornerShape(16dp),
/// secondaryContainer 0.7) > Text labelMedium pad 12/6 (no icon).
struct OTSB6TextChip: View {
    var text: String
    var body: some View {
        Text(text)
            .font(OTSB6Style.font(12, .medium))
            .foregroundStyle(OTSB6Style.onSurface)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(OTSB6Style.surfaceVariant.opacity(0.7),
                        in: RoundedRectangle(cornerRadius: 16))
    }
}

/// Material3 TopAppBar replica (height AppBarHeight=64, titleLarge 22 Poppins).
/// transparentAppBar -> clear container; else surface. ScrollBehavior (enterAlways
/// etc.) has no SwiftUI equivalent — bar stays fixed, title appears on scroll.
struct OTSB6TopBar<Title: View, Actions: View>: View {
    var backgroundColor: Color
    var topSafeInset: CGFloat
    var backIcon: String // arrow.left (arrow_back) / xmark (close)
    var onBack: () -> Void = {}
    var onBackLongPress: (() -> Void)? = nil
    @ViewBuilder var title: () -> Title
    @ViewBuilder var actions: () -> Actions
    var body: some View {
        HStack(spacing: 0) {
            OTSB6IconButton(systemName: backIcon, action: onBack,
                            longPressAction: onBackLongPress)
            title()
                .font(OTSB6Style.font(22))
                .foregroundStyle(OTSB6Style.onSurface)
                .lineLimit(1)
            Spacer(minLength: 0)
            actions()
        }
        .padding(.horizontal, 4)
        .frame(height: 64)
        .padding(.top, topSafeInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(alignment: .top) {
            Rectangle().fill(backgroundColor)
                .frame(height: topSafeInset + 64)
                .ignoresSafeArea(edges: .top)
        }
    }
}

/// TopAppBar search TextField: placeholder R.string.search, titleLarge, singleLine,
/// ImeAction.Search, all container/indicator colors transparent.
struct OTSB6SearchField: View {
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    var body: some View {
        TextField("Search", text: $text)
            .font(OTSB6Style.font(22))
            .foregroundStyle(OTSB6Style.onSurface)
            .tint(OTSB6Style.accent)
            .submitLabel(.search)
            .autocorrectionDisabled(true)
            .focused(focus)
            .frame(maxWidth: .infinity)
    }
}

/// combinedClickable(enabled, onClick, onLongClick) replica.
struct OTSB6CombinedClickable: ViewModifier {
    var enabled: Bool = true
    var onClick: () -> Void = {}
    var onLongClick: () -> Void = {}
    func body(content: Content) -> some View {
        if enabled {
            content
                .contentShape(Rectangle())
                .gesture(LongPressGesture(minimumDuration: 0.45)
                    .exclusively(before: TapGesture())
                    .onEnded { value in
                        switch value {
                        case .first: onLongClick()
                        case .second: onClick()
                        }
                    })
        } else {
            content.opacity(0.55)
        }
    }
}

/// YouTubeListItem / SpotifyTrackListItem / SongListItem row replica:
/// 56 thumb (rounded 8), title 16, subtitle 14 onSurfaceVariant, explicit "E"
/// badge, active = accent title + playing badge, selected highlight, trailing slot.
/// albumIndex (SongListItem) renders leading index; showInLibraryIcon adds badge.
struct OTSB6SongRow<Trailing: View>: View {
    var title: String
    var subtitle: String = ""
    var thumbnailURL: URL? = nil
    var isActive: Bool = false
    var isPlaying: Bool = false
    var isSelected: Bool = false
    var explicit: Bool = false
    var albumIndex: Int? = nil
    var showInLibraryIcon: Bool = false
    var inLibrary: Bool = false
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 12) {
            if let albumIndex {
                Text("\(albumIndex)")
                    .font(OTSB6Style.font(14, .medium))
                    .foregroundStyle(isActive ? OTSB6Style.accent
                                              : OTSB6Style.onSurfaceVariant)
                    .frame(width: 28)
            }
            ZStack(alignment: .bottomTrailing) {
                OTSB6Artwork(url: thumbnailURL, cornerRadius: 8,
                             placeholderIconSize: 28)
                    .frame(width: 56, height: 56)
                if isActive {
                    Image(systemName: isPlaying ? "speaker.wave.2.fill" : "pause.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white)
                        .padding(4)
                        .background(OTSB6Style.accent, in: Circle())
                        .offset(x: 4, y: 4)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if explicit {
                        Text("E")
                            .font(OTSB6Style.font(10, .bold))
                            .foregroundStyle(OTSB6Style.background)
                            .padding(.horizontal, 4).padding(.vertical, 1)
                            .background(OTSB6Style.onSurfaceVariant,
                                        in: RoundedRectangle(cornerRadius: 3))
                    }
                    Text(title)
                        .font(OTSB6Style.font(16, isActive ? .semibold : .regular))
                        .foregroundStyle(isActive ? OTSB6Style.accent
                                                  : OTSB6Style.onSurface)
                        .lineLimit(1)
                    if showInLibraryIcon && inLibrary {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(OTSB6Style.accent)
                    }
                }
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(OTSB6Style.font(14))
                        .foregroundStyle(OTSB6Style.onSurfaceVariant)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(OTSB6Style.accent)
            }
            trailing()
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(isSelected ? OTSB6Style.accent.opacity(0.16) : Color.clear)
    }
}

/// ui/component/EmptyPlaceholder(icon, text) replica.
struct OTSB6EmptyPlaceholder: View {
    var systemName: String = "music.note"
    var text: String
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: systemName)
                .font(.system(size: 64))
                .foregroundStyle(OTSB6Style.onSurfaceVariant)
            Text(text)
                .font(OTSB6Style.font(16))
                .foregroundStyle(OTSB6Style.onSurfaceVariant)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
    }
}

/// SnackbarHost / Toast.LENGTH_SHORT replica: bottom capsule, auto-dismiss by caller.
struct OTSB6Toast: View {
    var message: String
    var body: some View {
        Text(message)
            .font(OTSB6Style.font(14))
            .foregroundStyle(OTSB6Style.onSurface)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(OTSB6Style.surfaceVariant,
                        in: RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
            .padding(.horizontal, 24)
            .padding(.bottom, OTSB6Style.bottomInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .allowsHitTesting(false)
    }
}

// MARK: - Shimmer placeholders (ui/component/shimmer replicas)

struct OTSB6ShimmerBox: View {
    var width: CGFloat? = nil
    var height: CGFloat
    var cornerRadius: CGFloat = 8
    @State private var phase: CGFloat = 0.35
    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(OTSB6Style.onSurface.opacity(phase))
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    phase = 0.12
                }
            }
    }
}

/// ListItemPlaceHolder: thumb + two text lines.
struct OTSB6ListItemPlaceholder: View {
    var body: some View {
        HStack(spacing: 12) {
            OTSB6ShimmerBox(width: 56, height: 56, cornerRadius: 8)
            VStack(alignment: .leading, spacing: 8) {
                OTSB6ShimmerBox(height: 16)
                OTSB6ShimmerBox(width: 140, height: 14)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }
}

// MARK: - OnlinePlaylistScreen.kt (1187 lines) — deps
// OnlinePlaylistViewModel StateFlows + LocalPlayerConnection + LocalDatabase +
// LocalMenuState + NavController, injected. scrollBehavior: no iOS equivalent.

struct OTSB6OnlinePlaylistDeps {
    var playlist: OTSB6OnlinePlaylist? = nil
    var songs: [OTSB6SongItem] = []
    var viewCounts: [String: Int] = [:]
    var dbPlaylist: OTSB6DBPlaylistState? = nil
    var isLoading: Bool = false
    var isLoadingMore: Bool = false
    var isRefreshing: Bool = false
    var error: String? = nil
    var hasContinuation: Bool = false // viewModel.continuation != null
    var nowPlaying: OTSB6NowPlaying? = nil
    var isPlaying: Bool = false
    var gradientColors: [Color] = []
    // NavController.navigate(route) verbatim, e.g. "artist/<id>".
    var onNavigate: (String) -> Void = { _ in }
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {} // ui.utils.backToMain (long-press back)
    var onTogglePlayPause: () -> Void = {} // player.togglePlayPause()
    // playQueue(YouTubeQueue(endpoint)) for shuffle/radio/mix; song != nil for
    // YouTubeQueue(song.endpoint ?: WatchEndpoint(videoId: song.id), metadata).
    var onPlayQueue: (OTSB6Endpoint, OTSB6SongItem?) -> Void = { _, _ in }
    var onGetAutomix: (String) -> Void = { _ in } // service.getAutomix(playlistId)
    // Like/save transaction: insert PlaylistEntity.toggleLike()+songs+maps when
    // dbPlaylist absent, else update(current, playlist)+update(toggleLike()).
    // iOS-impossible: Room transaction — parent performs DB write.
    var onToggleLike: (OTSB6OnlinePlaylist, [OTSB6SongItem], Bool) -> Void = { _, _, _ in }
    // menuState.show { YouTubePlaylistMenu(..., selectAction, canSelect=true,
    // snackbarHostState) } — bottom-sheet menu is parent's; selectAction and
    // snackbar callbacks are handed over exactly as Android wires them.
    var onShowPlaylistMenu: (() -> Void, (String) -> Void) -> Void = { _, _ in }
    var onShowSongMenu: (OTSB6SongItem) -> Void = { _ in } // YouTubeSongMenu
    // SelectionMediaMetadataMenu(songSelection, clearAction, currentItems=[])
    var onShowSelectionMenu: ([OTSB6SongItem], () -> Void) -> Void = { _, _ in }
    var onLoadMore: () -> Void = {} // viewModel.loadMoreSongs()
    var onRefresh: () async -> Void = {} // viewModel.refresh (pull-to-refresh)
    var onRetry: () -> Void = {} // viewModel.retry()
    // PlayerColorExtractor.extractGradientColors(Palette, fallback=surface)
    var onExtractGradientColors: (URL?) async -> [Color] = { _ in [] }
}

// MARK: - OnlinePlaylistScreen.kt L136-1167 — OnlinePlaylistScreen
// BackHandler (search/selection) is iOS-impossible: system swipe-back pops the
// screen; the top-bar back button replicates the same state exits in order.
// DraggableScrollbar: iOS-impossible custom overlay — native scroll indicators
// hidden to match, no draggable thumb.

struct OTSB6OnlinePlaylistScreen: View {
    var deps: OTSB6OnlinePlaylistDeps = OTSB6OnlinePlaylistDeps()
    @AppStorage("hideExplicit") private var hideExplicit: Bool = false // HideExplicitKey
    @AppStorage("disableBlur") private var disableBlur: Bool = false   // DisableBlurKey
    @State private var selection: Bool = false
    @State private var isSearching: Bool = false // rememberSaveable
    @State private var query: String = ""        // rememberSaveable TextFieldValue
    @State private var selectedIDs: Set<String> = [] // ItemWrapper.isSelected set
    @State private var gradientColors: [Color] = []
    @State private var scrollOffset: CGFloat = 0
    @State private var snackbarMessage: String? = nil
    @State private var hapticTrigger: Int = 0
    @FocusState private var searchFocused: Bool

    // filteredSongs: title or any artist contains query, ignoreCase; keeps index.
    private var filteredSongs: [(Int, OTSB6SongItem)] {
        let indexed = Array(deps.songs.enumerated()).map { ($0.offset, $0.element) }
        if query.isEmpty { return indexed }
        return indexed.filter { _, song in
            song.title.localizedCaseInsensitiveContains(query)
                || song.artists.contains {
                    $0.name.localizedCaseInsensitiveContains(query)
                }
        }
    }
    // showTopBarTitle = firstVisibleItemIndex > 0 (header scrolled away ≈480pt).
    private var showTopBarTitle: Bool { scrollOffset > 480 }
    private var gradientAlpha: CGFloat {
        scrollOffset <= 0 ? 1 : max(0, min(1, 1 - scrollOffset / 600))
    }
    private var transparentAppBar: Bool { !disableBlur && !selection && !showTopBarTitle }
    private var selectedCount: Int {
        filteredSongs.filter { selectedIDs.contains($0.1.id) }.count
    }

    var body: some View {
        GeometryReader { geo in
            let topInset = geo.safeAreaInsets.top + 64 // systemBars + AppBarHeight
            ZStack {
                OTSB6Style.background.ignoresSafeArea()
                // Mesh gradient: fillMaxWidth, fillMaxSize(0.55), TopCenter, zIndex -1
                if !disableBlur && !gradientColors.isEmpty && gradientAlpha > 0 {
                    OTSB6MeshGradient(colors: gradientColors, alpha: gradientAlpha)
                        .frame(height: geo.size.height * 0.55)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .ignoresSafeArea(edges: .top)
                }
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        OTSB6ScrollSentinel(spaceName: "otsb6Online", topInset: topInset)
                        content(topInset: topInset)
                    }
                    .padding(.bottom, OTSB6Style.bottomInset)
                }
                .coordinateSpace(name: "otsb6Online")
                .onPreferenceChange(OTSB6ScrollOffsetKey.self) { scrollOffset = $0 }
                .refreshable { await deps.onRefresh() } // pullToRefresh(viewModel::refresh)
                topBar(topInset: geo.safeAreaInsets.top)
                // PullToRefreshDefaults.Indicator(TopCenter, player insets)
                if deps.isRefreshing {
                    ProgressView()
                        .tint(OTSB6Style.accent)
                        .padding(10)
                        .background(OTSB6Style.surfaceVariant, in: Circle())
                        .padding(.top, topInset + 8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                if let snackbarMessage { OTSB6Toast(message: snackbarMessage) }
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTrigger) // LongPress
        .onAppear { if gradientColors.isEmpty { gradientColors = deps.gradientColors } }
        .task(id: deps.playlist?.thumbnailURL) {
            // LaunchedEffect(playlist?.thumbnail): Palette extraction via parent.
            let url = deps.playlist?.thumbnailURL
            gradientColors = url == nil ? [] : await deps.onExtractGradientColors(url)
            if gradientColors.isEmpty { gradientColors = deps.gradientColors }
        }
        .onChange(of: isSearching) { _, searching in
            if searching { searchFocused = true } // focusRequester.requestFocus()
        }
        .onChange(of: query) { _, _ in selectedIDs = [] } // wrappedSongs recreated
        .onChange(of: deps.songs.map(\.id)) { _, _ in selectedIDs = [] }
    }

    @ViewBuilder
    private func content(topInset: CGFloat) -> some View {
        if deps.isLoading {
            shimmer(topInset: topInset)
        } else if let playlist = deps.playlist {
            if !isSearching { header(playlist: playlist, topInset: topInset) }
            if deps.songs.isEmpty && !deps.isLoading && deps.error == nil {
                // item("empty"): titleLarge + 8 + bodyMedium onSurfaceVariant, pad 32
                VStack(spacing: 8) {
                    Text("Empty Playlist") // R.string.empty_playlist
                        .font(OTSB6Style.font(22))
                        .foregroundStyle(OTSB6Style.onSurface)
                    Text("This playlist doesn't contain any songs") // empty_playlist_desc
                        .font(OTSB6Style.font(14))
                        .foregroundStyle(OTSB6Style.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity)
                .padding(32)
            }
            ForEach(filteredSongs, id: \.1.id) { index, song in
                songRow(index: index, song: song, playlist: playlist)
            }
            if deps.hasContinuation && !deps.songs.isEmpty && deps.isLoadingMore {
                // item("loading_more"): ShimmerHost { repeat(2) ListItemPlaceHolder }
                OTSB6ListItemPlaceholder()
                OTSB6ListItemPlaceholder()
            }
        } else {
            errorContent
        }
    }

    // ShimmerHost column: pad top systemBars+AppBarHeight, centered.
    private func shimmer(topInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            OTSB6ShimmerBox(width: 240, height: 240, cornerRadius: 16)
                .padding(.top, 8).padding(.bottom, 20)
            OTSB6ShimmerBox(height: 28).padding(.horizontal, 32)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 64) // fillMaxWidth(0.6) approx
            Spacer().frame(height: 8)
            OTSB6ShimmerBox(width: 150, height: 20) // fillMaxWidth(0.4) approx
            Spacer().frame(height: 16)
            HStack {
                Spacer()
                OTSB6ShimmerBox(width: 80, height: 32)
                Spacer()
                OTSB6ShimmerBox(width: 80, height: 32)
                Spacer()
            }
            .padding(.horizontal, 48)
            Spacer().frame(height: 24)
            HStack(spacing: 12) {
                OTSB6ShimmerBox(width: 48, height: 48, cornerRadius: 24)
                OTSB6ShimmerBox(height: 48, cornerRadius: 24) // ButtonPlaceholder weight 1
                OTSB6ShimmerBox(height: 48, cornerRadius: 24)
                OTSB6ShimmerBox(width: 48, height: 48, cornerRadius: 24)
            }
            .padding(.horizontal, 24)
            Spacer().frame(height: 24)
            ForEach(0..<6, id: \.self) { _ in OTSB6ListItemPlaceholder() }
        }
        .padding(.top, topInset)
    }

    // Hero header item("header"), animateItem.
    private func header(playlist: OTSB6OnlinePlaylist, topInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            // 240 art, shadow 24, spotColor gradient[0] 0.5 ?: primary 0.3, r16
            OTSB6Artwork(url: playlist.thumbnailURL, cornerRadius: 16)
                .frame(width: 240, height: 240)
                .shadow(color: (gradientColors.first ?? OTSB6Style.accent)
                            .opacity(gradientColors.isEmpty ? 0.3 : 0.5),
                        radius: 24, y: 12)
                .padding(.top, 8).padding(.bottom, 20)
            Text(playlist.title)
                .font(OTSB6Style.font(24, .bold)) // headlineSmall Bold
                .foregroundStyle(OTSB6Style.onSurface)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.horizontal, 32)
            if let author = playlist.author {
                Spacer().frame(height: 8)
                // titleMedium, primary, LinkAnnotation -> "artist/<id>" if id != nil
                Button {
                    if let id = author.id { deps.onNavigate("artist/\(id)") }
                } label: {
                    Text(author.name)
                        .font(OTSB6Style.font(16))
                        .foregroundStyle(OTSB6Style.accent)
                        .multilineTextAlignment(.center)
                }
                .buttonStyle(.plain)
                .disabled(author.id == nil)
                .padding(.horizontal, 32)
            }
            Spacer().frame(height: 16)
            if let songCountText = playlist.songCountText {
                HStack {
                    OTSB6MetadataChip(systemName: "music.note", text: songCountText)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 48)
            }
            Spacer().frame(height: 24)
            // Action row: pad h24, spacedBy 12 center, centerVertically
            HStack(spacing: 12) {
                if playlist.id != "LM" {
                    // Like/save circle; favorite (error tint) iff bookmarkedAt != nil
                    OTSB6CircleButton(
                        systemName: deps.dbPlaylist?.bookmarked == true
                            ? "heart.fill" : "heart",
                        tint: deps.dbPlaylist?.bookmarked == true
                            ? OTSB6Style.error : OTSB6Style.onSurfaceVariant
                    ) {
                        deps.onToggleLike(playlist, deps.songs,
                                          deps.dbPlaylist?.exists == true)
                    }
                }
                if let shuffle = playlist.shuffleEndpoint {
                    OTSB6PillButton(systemName: "shuffle", accessibilityLabel: "Shuffle") {
                        deps.onPlayQueue(shuffle, nil)
                    }
                }
                if let radio = playlist.radioEndpoint {
                    OTSB6PillButton(systemName: "dot.radiowaves.left.and.right",
                                    accessibilityLabel: "Radio") {
                        deps.onPlayQueue(radio, nil)
                    }
                }
                OTSB6CircleButton(systemName: "ellipsis") {
                    deps.onShowPlaylistMenu({ selection = true }, { message in
                        snackbarMessage = message
                        Task {
                            try? await Task.sleep(nanoseconds: 3_000_000_000)
                            snackbarMessage = nil
                        }
                    })
                }
            }
            .padding(.horizontal, 24)
            // Mix row: pad h20 v20 center; mix = shuffle ?: radio; "Start Mix"
            HStack {
                if let mix = playlist.shuffleEndpoint ?? playlist.radioEndpoint {
                    OTSB6PillButton(systemName: "wand.and.stars",
                                    accessibilityLabel: "Start Mix") {
                        deps.onPlayQueue(mix, nil)
                    }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 20)
            Spacer().frame(height: 24)
        }
        .padding(.top, topInset)
    }

    private func songRow(index: Int, song: OTSB6SongItem,
                         playlist: OTSB6OnlinePlaylist) -> some View {
        // viewCountText = formatCompactCount(viewCounts[id]); subtitle joins
        // artists • duration • views (YouTubeListItem internal order).
        let parts = [song.artists.map(\.name).joined(separator: ", "),
                     song.durationText ?? "",
                     deps.viewCounts[song.id].map {
                         OTSB6Style.formatCompactCount(Int64($0)) + " views"
                     } ?? ""].filter { !$0.isEmpty }
        return OTSB6SongRow(
            title: song.title,
            subtitle: parts.joined(separator: " • "),
            thumbnailURL: song.thumbnailURL,
            isActive: deps.nowPlaying?.id == song.id,
            isPlaying: deps.isPlaying,
            isSelected: selectedIDs.contains(song.id) && selection,
            explicit: song.explicit
        ) {
            OTSB6IconButton(systemName: "ellipsis") {
                deps.onShowSongMenu(song)
            }
        }
        .modifier(OTSB6CombinedClickable(
            enabled: !hideExplicit || !song.explicit,
            onClick: {
                if !selection {
                    if song.id == deps.nowPlaying?.id {
                        deps.onTogglePlayPause()
                    } else {
                        deps.onGetAutomix(playlist.id)
                        deps.onPlayQueue(
                            song.endpoint ?? OTSB6Endpoint(videoId: song.id), song)
                    }
                } else if selectedIDs.contains(song.id) {
                    selectedIDs.remove(song.id)
                } else {
                    selectedIDs.insert(song.id)
                }
            },
            onLongClick: {
                hapticTrigger += 1
                if !selection { selection = true }
                selectedIDs = [song.id] // clear all, select this (literal)
            }))
        .onAppear {
            // snapshotFlow lastVisibleIndex >= songs.size-5 (songs>=5) -> loadMore
            if deps.songs.count >= 5 && index >= deps.songs.count - 5 {
                deps.onLoadMore()
            }
        }
    }

    // item("error"): private playlist vs unknown-error vs not-found.
    private var errorContent: some View {
        let isPrivate = deps.error?.contains("PLAYLIST_PRIVATE") == true
        return VStack(spacing: 0) {
            if isPrivate {
                // R.drawable.anime_blank 120dp — bundled art iOS-impossible; SF stand-in
                Image(systemName: "lock.fill")
                    .font(.system(size: 96))
                    .foregroundStyle(OTSB6Style.onSurfaceVariant)
                    .frame(width: 120, height: 120)
                Spacer().frame(height: 16)
                Text("This playlist was private") // playlist_private_title
                    .font(OTSB6Style.font(22))
                    .foregroundStyle(OTSB6Style.onSurface)
                Spacer().frame(height: 8)
                Text("You don't have access to this playlist.") // playlist_private_desc
                    .font(OTSB6Style.font(14))
                    .foregroundStyle(OTSB6Style.onSurfaceVariant)
                    .multilineTextAlignment(.center)
            } else {
                Text(deps.error != nil ? "Unknown error" : "Playlist not found")
                    .font(OTSB6Style.font(22))
                    .foregroundStyle(deps.error != nil ? OTSB6Style.error
                                                       : OTSB6Style.onSurface)
                Spacer().frame(height: 8)
                Text(deps.error ?? "The requested playlist could not be loaded")
                    .font(OTSB6Style.font(14))
                    .foregroundStyle(OTSB6Style.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                if deps.error != nil {
                    Spacer().frame(height: 16)
                    Button { deps.onRetry() } label: {
                        Text("Retry")
                            .font(OTSB6Style.font(14, .medium))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 24).frame(height: 40)
                            .background(OTSB6Style.accent,
                                        in: RoundedRectangle(cornerRadius: 20))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(32)
        .padding(.top, 64)
    }

    private func topBar(topInset: CGFloat) -> some View {
        OTSB6TopBar(
            backgroundColor: transparentAppBar ? .clear : OTSB6Style.surface,
            topSafeInset: topInset,
            backIcon: selection ? "xmark" : "arrow.left",
            onBack: {
                if isSearching {
                    isSearching = false; query = ""
                } else if selection {
                    selection = false
                } else {
                    deps.onNavigateUp()
                }
            },
            onBackLongPress: {
                if !isSearching && !selection { deps.onBackToMain() }
            }
        ) {
            if selection {
                Text(OTSB6Style.nSong(selectedCount))
            } else if isSearching {
                OTSB6SearchField(text: $query, focus: $searchFocused)
            } else if showTopBarTitle {
                Text(deps.playlist?.title ?? "")
            } else {
                Text("")
            }
        } actions: {
            if selection {
                OTSB6IconButton(
                    systemName: selectedCount == filteredSongs.count
                        ? "checkmark.circle" : "checklist" // deselect / select_all
                ) {
                    if selectedCount == filteredSongs.count {
                        selectedIDs = []
                    } else {
                        selectedIDs = Set(filteredSongs.map(\.1.id))
                    }
                }
                OTSB6IconButton(systemName: "ellipsis") {
                    deps.onShowSelectionMenu(
                        filteredSongs.filter { selectedIDs.contains($0.1.id) }
                            .map(\.1),
                        { selection = false })
                }
            } else if !isSearching {
                OTSB6IconButton(systemName: "magnifyingglass") { isSearching = true }
            }
        }
    }
}

// MARK: - SpotifyPlaylistScreen.kt (963 lines) — deps
// SpotifyPlaylistViewModel.uiState + LocalPlayerConnection (nullable here, unlike
// Online/Top which early-return) + LocalDatabase/LocalDownloadUtil (unused in UI
// body beyond VM calls) injected. scrollBehavior passed to TopAppBar: no iOS equiv.

struct OTSB6SpotifyPlaylistDeps {
    var playlist: OTSB6SpotifyPlaylist? = nil
    var tracks: [OTSB6SpotifyTrack] = []
    var isLoading: Bool = false
    var errorMessage: String? = nil
    var isDownloading: Bool = false
    var downloadedCount: Int = 0
    var totalDownloadCount: Int = 0
    var nowPlaying: OTSB6NowPlaying? = nil
    var isPlaying: Bool = false
    var gradientColors: [Color] = []
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var onTogglePlayPause: () -> Void = {}
    var onReload: () async -> Void = {} // viewModel.reload (pull + sync button)
    // SpotifyPlaybackResolver.resolveToMetadata(preload) then
    // playQueue(SpotifyPlaylistQueue(playlistId,title,tracks,startIndex,preload)).
    // Parent resolves + queues; screen owns resolvingTrackId around the await.
    var onPlaySpotifyQueue: (OTSB6SpotifyPlaylist, [OTSB6SpotifyTrack], Int) async -> Void = { _, _, _ in }
    var onCancelDownloads: () -> Void = {} // viewModel.cancelDownloads()
    var onDownloadAll: () -> Void = {} // viewModel.downloadAllTracks()
    // viewModel.downloadSingleTrack(track) { metadata -> nil = not found }
    var onDownloadSingle: (OTSB6SpotifyTrack) async -> Bool = { _ in false }
    var onExtractGradientColors: (URL?) async -> [Color] = { _ in [] }
}

/// ToggleButton with ButtonGroupDefaults connected shapes (leading/middle/trailing):
/// outer corners 24, inner corners 8 (Material3 expressive connected group).
struct OTSB6ConnectedButton: View {
    enum Position { case leading, middle, trailing }
    var position: Position
    var checked: Bool = false
    var enabled: Bool = true
    var fixedWidth: Bool = false // size(48dp) vs weight(1f).height(48dp)
    var accessibilityLabel: String = ""
    var action: () -> Void = {}
    @ViewBuilder var content: () -> AnyView
    var body: some View {
        let radii: (CGFloat, CGFloat, CGFloat, CGFloat) = switch position {
        case .leading: (24, 8, 24, 8)   // topLeading, topTrailing, bottomLeading, bottomTrailing
        case .middle: (8, 8, 8, 8)
        case .trailing: (8, 24, 8, 24)
        }
        Button(action: action) {
            content()
                .frame(width: fixedWidth ? 48 : nil, height: 48)
                .frame(maxWidth: fixedWidth ? nil : .infinity)
                .background(
                    (checked || position == .middle
                        ? OTSB6Style.accent : OTSB6Style.surfaceVariant)
                        .opacity(enabled ? 1 : 0.4),
                    in: UnevenRoundedRectangle(
                        topLeadingRadius: radii.0, bottomLeadingRadius: radii.2,
                        bottomTrailingRadius: radii.3, topTrailingRadius: radii.1))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - SpotifyPlaylistScreen.kt L122-889 — SpotifyPlaylistScreen
// ExpressivePullToRefreshBox(isRefreshing=isLoading, onRefresh=reload) ->
// .refreshable. BackHandler(search) iOS-impossible (see Online note).
// DraggableScrollbar iOS-impossible. Toast -> OTSB6Toast capsule.
// CircularWavyProgressIndicator -> ProgressView (wavy style iOS-impossible).

struct OTSB6SpotifyPlaylistScreen: View {
    var deps: OTSB6SpotifyPlaylistDeps = OTSB6SpotifyPlaylistDeps()
    @AppStorage("disableBlur") private var disableBlur: Bool = false // DisableBlurKey
    @State private var isSearching: Bool = false // rememberSaveable
    @State private var query: String = ""        // rememberSaveable TextFieldValue
    @State private var resolvingTrackId: String? = nil
    @State private var gradientColors: [Color] = []
    @State private var scrollOffset: CGFloat = 0
    @State private var toastMessage: String? = nil
    @FocusState private var searchFocused: Bool

    // filteredTracks: name / any artist / album name contains query, ignoreCase.
    private var filteredTracks: [OTSB6SpotifyTrack] {
        if query.trimmingCharacters(in: .whitespaces).isEmpty { return deps.tracks }
        return deps.tracks.filter { track in
            track.name.localizedCaseInsensitiveContains(query)
                || track.artists.contains {
                    $0.name.localizedCaseInsensitiveContains(query)
                }
                || (track.album?.name.localizedCaseInsensitiveContains(query) ?? false)
        }
    }
    private var loadedDurationMs: Int64 {
        deps.tracks.reduce(0) { $0 + Int64($1.durationMs) }
    }
    private var showTopBarTitle: Bool { scrollOffset > 480 }
    private var gradientAlpha: CGFloat {
        scrollOffset <= 0 ? 1 : max(0, min(1, 1 - scrollOffset / 600))
    }
    private var transparentAppBar: Bool { !disableBlur && !showTopBarTitle && !isSearching }

    // playPlaylist(startIndex=0, shuffled=false) — literal guards/order.
    private func playPlaylist(startIndex: Int = 0, shuffled: Bool = false) {
        guard let playlist = deps.playlist else { return }
        let queueTracks = shuffled ? deps.tracks.shuffled() : deps.tracks
        if queueTracks.isEmpty { return }
        let bounded = min(max(startIndex, 0), queueTracks.count - 1)
        let preload = queueTracks[bounded]
        if resolvingTrackId != nil { return }
        Task {
            resolvingTrackId = preload.id
            await deps.onPlaySpotifyQueue(playlist, queueTracks, bounded)
            resolvingTrackId = nil // finally
        }
    }

    private func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000) // LENGTH_SHORT
            toastMessage = nil
        }
    }

    var body: some View {
        GeometryReader { geo in
            let topInset = geo.safeAreaInsets.top + 64
            ZStack {
                OTSB6Style.background.ignoresSafeArea()
                if !disableBlur && !gradientColors.isEmpty && gradientAlpha > 0 {
                    OTSB6MeshGradient(colors: gradientColors, alpha: gradientAlpha)
                        .frame(height: geo.size.height * 0.55)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .ignoresSafeArea(edges: .top)
                }
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        OTSB6ScrollSentinel(spaceName: "otsb6Spotify", topInset: topInset)
                        content(topInset: topInset)
                    }
                    .padding(.bottom, OTSB6Style.bottomInset)
                }
                .coordinateSpace(name: "otsb6Spotify")
                .onPreferenceChange(OTSB6ScrollOffsetKey.self) { scrollOffset = $0 }
                .refreshable { await deps.onReload() }
                topBar(topInset: geo.safeAreaInsets.top)
                if let toastMessage { OTSB6Toast(message: toastMessage) }
            }
        }
        .onAppear { if gradientColors.isEmpty { gradientColors = deps.gradientColors } }
        .task(id: deps.playlist?.thumbnailURL) {
            let url = deps.playlist?.thumbnailURL
            gradientColors = url == nil ? [] : await deps.onExtractGradientColors(url)
            if gradientColors.isEmpty { gradientColors = deps.gradientColors }
        }
        .onChange(of: isSearching) { _, searching in
            if searching { searchFocused = true }
        }
    }

    @ViewBuilder
    private func content(topInset: CGFloat) -> some View {
        if !isSearching, let playlist = deps.playlist {
            header(playlist: playlist, topInset: topInset)
        }
        if deps.isLoading && deps.tracks.isEmpty {
            // item("loading"): Box(fillMaxWidth, height 160, Center) wavy progress
            ProgressView()
                .tint(OTSB6Style.accent)
                .frame(maxWidth: .infinity)
                .frame(height: 160)
        }
        if let error = deps.errorMessage {
            // item("error"): bodyMedium, error color, pad h20 v12
            Text(error)
                .font(OTSB6Style.font(14))
                .foregroundStyle(OTSB6Style.error)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 12)
        }
        if !deps.isLoading && deps.errorMessage == nil && filteredTracks.isEmpty {
            // item("empty"): EmptyPlaceholder(music_note, no_tracks / no_results)
            OTSB6EmptyPlaceholder(
                text: query.trimmingCharacters(in: .whitespaces).isEmpty
                    ? "No Spotify tracks found."       // spotify_no_tracks
                    : "AI model returned no results")  // ai_model_no_results (literal)
        }
        ForEach(Array(filteredTracks.enumerated()), id: \.offset) { index, track in
            trackRow(index: index, track: track)
        }
    }

    // Hero header item("header").
    private func header(playlist: OTSB6SpotifyPlaylist, topInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            OTSB6Artwork(url: playlist.thumbnailURL, cornerRadius: 16,
                         placeholderIcon: "music.note.list", // queue_music
                         placeholderIconSize: 80)
                .frame(width: 240, height: 240)
                .shadow(color: (gradientColors.first ?? OTSB6Style.accent)
                            .opacity(gradientColors.isEmpty ? 0.3 : 0.5),
                        radius: 24, y: 12)
                .padding(.top, 8).padding(.bottom, 20)
            Text(playlist.name)
                .font(OTSB6Style.font(24, .bold))
                .foregroundStyle(OTSB6Style.onSurface)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.horizontal, 32)
            if let owner = playlist.ownerDisplayName,
               !owner.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(owner)
                    .font(OTSB6Style.font(16))
                    .foregroundStyle(OTSB6Style.accent)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .padding(.top, 8).padding(.horizontal, 32)
            }
            Spacer().frame(height: 16)
            // Metadata row: pad h48, SpaceEvenly — n_song chip + duration chip
            HStack {
                Spacer()
                OTSB6MetadataChip(
                    systemName: "music.note",
                    text: OTSB6Style.nSong(playlist.tracksTotal ?? deps.tracks.count))
                Spacer()
                if loadedDurationMs > 0 {
                    OTSB6MetadataChip(
                        systemName: "timer",
                        text: OTSB6Style.makeTimeString(loadedDurationMs))
                    Spacer()
                }
            }
            .padding(.horizontal, 48)
            if let description = playlist.playlistDescription,
               !description.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(description)
                    .font(OTSB6Style.font(14))
                    .foregroundStyle(OTSB6Style.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(.top, 16).padding(.horizontal, 32)
            }
            Spacer().frame(height: 24)
            // Connected toggle row: pad h24, spacedBy 8 — reload/play/shuffle/download
            HStack(spacing: 8) {
                OTSB6ConnectedButton(
                    position: .leading, fixedWidth: true,
                    accessibilityLabel: "Reload Playlist", // spotify_reload_playlist
                    action: { Task { await deps.onReload() } }
                ) {
                    AnyView(Image(systemName: "arrow.triangle.2.circlepath") // sync
                        .font(.system(size: 24 * 0.82))
                        .foregroundStyle(OTSB6Style.onSurfaceVariant))
                }
                OTSB6ConnectedButton(
                    position: .middle, enabled: !deps.tracks.isEmpty,
                    accessibilityLabel: "Play",
                    action: { playPlaylist() }
                ) {
                    AnyView(Image(systemName: "play.fill")
                        .font(.system(size: 24 * 0.82))
                        .foregroundStyle(Color.white))
                }
                OTSB6ConnectedButton(
                    position: .middle, enabled: !deps.tracks.isEmpty,
                    accessibilityLabel: "Shuffle",
                    action: { playPlaylist(shuffled: true) }
                ) {
                    AnyView(Image(systemName: "shuffle")
                        .font(.system(size: 24 * 0.82))
                        .foregroundStyle(Color.white))
                }
                OTSB6ConnectedButton(
                    position: .trailing, checked: deps.isDownloading,
                    enabled: !deps.tracks.isEmpty, fixedWidth: true,
                    accessibilityLabel: "Download",
                    action: {
                        if deps.isDownloading {
                            deps.onCancelDownloads()
                            showToast("Download cancelled")
                        } else if !deps.tracks.isEmpty {
                            deps.onDownloadAll()
                        }
                    }
                ) {
                    AnyView(Group {
                        if deps.isDownloading {
                            ProgressView().tint(Color.white)
                                .frame(width: 22, height: 22)
                        } else {
                            Image(systemName: "arrow.down.circle")
                                .font(.system(size: 24 * 0.82))
                                .foregroundStyle(OTSB6Style.onSurfaceVariant)
                        }
                    })
                }
            }
            .padding(.horizontal, 24)
            if deps.isDownloading && deps.totalDownloadCount > 0 {
                Spacer().frame(height: 12)
                Text("Searching & Downloading: \(deps.downloadedCount)/\(deps.totalDownloadCount)")
                    .font(OTSB6Style.font(14, .semibold))
                    .foregroundStyle(OTSB6Style.accent)
            }
            // Mix row: pad h20 v20, Button(weight 1, 48) shuffled (literal duplicate)
            HStack {
                OTSB6PillButton(systemName: "wand.and.stars",
                                enabled: !deps.tracks.isEmpty) {
                    playPlaylist(shuffled: true)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 20)
            Spacer().frame(height: 24)
        }
        .padding(.top, topInset)
    }

    private func trackRow(index: Int, track: OTSB6SpotifyTrack) -> some View {
        let isActive = OTSB6SpotifyResolver.isResolvedAs(track, deps.nowPlaying)
        let isResolving = resolvingTrackId == track.id
        let parts = [track.artists.map(\.name).joined(separator: ", "),
                     track.album?.name ?? "",
                     OTSB6Style.makeTimeString(Int64(track.durationMs))]
            .filter { !$0.isEmpty }
        return OTSB6SongRow(
            title: track.name,
            subtitle: parts.joined(separator: " • "),
            thumbnailURL: track.thumbnailURL,
            isActive: isActive || isResolving,
            isPlaying: deps.isPlaying && !isResolving
        ) {
            if isResolving {
                ProgressView().tint(OTSB6Style.accent)
                    .frame(width: 48, height: 48)
            } else {
                OTSB6IconButton(
                    systemName: "arrow.down.circle", iconSize: 20,
                    tint: OTSB6Style.onSurfaceVariant
                ) {
                    showToast("Downloading") // R.string.downloading
                    Task {
                        let found = await deps.onDownloadSingle(track)
                        if !found { showToast("Could not find song on YouTube") }
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            // clickable(enabled = resolvingTrackId == null || trackIsActive)
            guard resolvingTrackId == nil || isActive else { return }
            if isActive {
                deps.onTogglePlayPause()
            } else {
                let start = deps.tracks.firstIndex { $0.id == track.id } ?? index
                playPlaylist(startIndex: start)
            }
        }
    }

    private func topBar(topInset: CGFloat) -> some View {
        OTSB6TopBar(
            backgroundColor: transparentAppBar ? .clear : OTSB6Style.surface,
            topSafeInset: topInset,
            backIcon: isSearching ? "xmark" : "arrow.left",
            onBack: {
                if isSearching {
                    isSearching = false; query = ""
                } else {
                    deps.onNavigateUp()
                }
            },
            onBackLongPress: { if !isSearching { deps.onBackToMain() } }
        ) {
            if isSearching {
                OTSB6SearchField(text: $query, focus: $searchFocused)
            } else if showTopBarTitle {
                Text(deps.playlist?.name ?? "Spotify Playlist") // spotify_playlists
            } else {
                Text("")
            }
        } actions: {
            if !isSearching {
                OTSB6IconButton(systemName: "magnifyingglass") { isSearching = true }
            }
        }
    }
}

// MARK: - SpotifyPlaylistScreen.kt L891-923 — SpotifyTrack.isResolvedAs

enum OTSB6SpotifyResolver {
    static func isResolvedAs(_ track: OTSB6SpotifyTrack,
                             _ media: OTSB6NowPlaying?) -> Bool {
        guard let media else { return false }
        if let spotifyTrackId = media.spotifyTrackId {
            return !track.id.isEmpty && spotifyTrackId == track.id
        }
        let titleMatches = track.name.lowercased() == media.title.lowercased()
        let durationMatches = track.durationMs <= 0 || media.durationSeconds <= 0
            || abs(Int64(track.durationMs) - media.durationSeconds * 1000) <= 1000
        let albumMatches: Bool
        if let album = track.album {
            guard let currentTitle = media.albumTitle else { return false }
            albumMatches = (!album.id.isEmpty && album.id == (media.albumId ?? ""))
                || album.name.lowercased() == currentTitle.lowercased()
        } else {
            albumMatches = true
        }
        let artistMatches = track.artists.isEmpty || media.artists.isEmpty
            || track.artists.contains { spotifyArtist in
                media.artists.contains {
                    spotifyArtist.name.lowercased() == $0.name.lowercased()
                }
            }
        let thumbnailMatches = track.thumbnailURL.map { $0 == media.thumbnailURL } ?? true
        return titleMatches && durationMatches && albumMatches
            && artistMatches && thumbnailMatches
    }
}

// MARK: - TopPlaylistScreen.kt (926 lines) — deps
// TopPlaylistViewModel (top=maxSize, topSongs nullable, topPeriod) +
// LocalPlayerConnection + LocalDownloadUtil.downloads + LocalMenuState injected.
// ExoPlayer DownloadService add/remove: iOS-impossible — parent download engine.

struct OTSB6TopPlaylistDeps {
    var songs: [OTSB6TopSong]? = nil // null = still loading (no UI shown, literal)
    var maxSize: Int = 50 // viewModel.top
    var sortType: OTSB6MyTopFilter = .allTime // viewModel.topPeriod
    var downloadStates: [String: OTSB6DownloadState] = [:] // by song.song.id
    var nowPlaying: OTSB6NowPlaying? = nil
    var isPlaying: Bool = false
    var gradientColors: [Color] = []
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var onTogglePlayPause: () -> Void = {}
    var onSortTypeChange: (OTSB6MyTopFilter) -> Void = { _ in } // topPeriod.value =
    // playQueue(ListQueue(title=name, items, startIndex)) — play (0) / song tap.
    var onPlayQueue: (String, [OTSB6TopSong], Int) -> Void = { _, _, _ in }
    // playQueue(ListQueue(title=name, items=shuffled))
    var onShuffleQueue: (String, [OTSB6TopSong]) -> Void = { _, _ in }
    var onAddToQueue: ([OTSB6TopSong]) -> Void = { _ in } // addToQueue(items)
    // DownloadRequest.Builder(id, id.toUri).setCustomCacheKey(id).setData(title)
    var onDownloadSongs: ([OTSB6TopSong]) -> Void = { _ in }
    var onRemoveDownloads: ([OTSB6TopSong]) -> Void = { _ in } // sendRemoveDownload
    var onShowSongMenu: (OTSB6TopSong) -> Void = { _ in } // SongMenu
    // SelectionSongMenu(songSelection, clearAction)
    var onShowSelectionMenu: ([OTSB6TopSong], () -> Void) -> Void = { _, _ in }
    var onExtractGradientColors: (URL?) async -> [Color] = { _ in [] }
}

// MARK: - TopPlaylistScreen.kt L124-926 — TopPlaylistScreen
// BackHandler(search/selection) + DraggableScrollbar iOS-impossible (see Online).
// DefaultDialog(remove-download confirm) -> .alert. SortHeader -> Menu replica
// (sortDescending=false, showDescending=false: no direction toggle, literal).

struct OTSB6TopPlaylistScreen: View {
    var deps: OTSB6TopPlaylistDeps = OTSB6TopPlaylistDeps()
    @AppStorage("disableBlur") private var disableBlur: Bool = false // DisableBlurKey
    @State private var isSearching: Bool = false // remember (not saveable, literal)
    @State private var query: String = ""
    @State private var selection: Bool = false
    @State private var selectedIDs: Set<String> = [] // ItemWrapper.isSelected, by item.id
    @State private var showRemoveDownloadDialog: Bool = false
    @State private var gradientColors: [Color] = []
    @State private var scrollOffset: CGFloat = 0
    @State private var hapticTrigger: Int = 0
    @FocusState private var searchFocused: Bool

    private var name: String { "My top \(deps.maxSize)" } // R.string.my_top + " $maxSize"
    private var likeLength: Int { // fastSumBy duration (seconds)
        deps.songs?.reduce(0) { $0 + $1.durationSeconds } ?? 0
    }
    // filteredSongs over wrappedSongs: title or any artist contains query.
    private var filteredSongs: [OTSB6TopSong] {
        let all = deps.songs ?? []
        if query.isEmpty { return all }
        return all.filter { song in
            song.title.localizedCaseInsensitiveContains(query)
                || song.artists.contains {
                    $0.name.localizedCaseInsensitiveContains(query)
                }
        }
    }
    // downloadState derived from downloads flow (LaunchedEffect(songs) collect).
    private var downloadState: OTSB6DownloadState {
        guard let songs = deps.songs, !songs.isEmpty else { return .stopped }
        if songs.allSatisfy({ deps.downloadStates[$0.songId] == .completed }) {
            return .completed
        }
        if songs.allSatisfy({
            let state = deps.downloadStates[$0.songId]
            return state == .queued || state == .downloading || state == .completed
        }) {
            return .downloading
        }
        return .stopped
    }
    private var showTopBarTitle: Bool { scrollOffset > 480 }
    private var gradientAlpha: CGFloat {
        scrollOffset <= 0 ? 1 : max(0, min(1, 1 - scrollOffset / 600))
    }
    private var transparentAppBar: Bool { !disableBlur && !selection && !showTopBarTitle }
    private var selectedCount: Int {
        (deps.songs ?? []).filter { selectedIDs.contains($0.id) }.count
    }

    var body: some View {
        GeometryReader { geo in
            let topInset = geo.safeAreaInsets.top + 64
            ZStack {
                OTSB6Style.background.ignoresSafeArea()
                // Mesh gradient: fillMaxSize, blobs over height*0.55, fade 0.35->1
                if !disableBlur && !gradientColors.isEmpty && gradientAlpha > 0 {
                    OTSB6MeshGradient(colors: gradientColors, alpha: gradientAlpha,
                                      blobHeightFactor: 0.55, fadeStartFactor: 0.35)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .ignoresSafeArea()
                }
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        OTSB6ScrollSentinel(spaceName: "otsb6Top", topInset: topInset)
                        content(topSafeInset: geo.safeAreaInsets.top)
                    }
                    .padding(.bottom, OTSB6Style.bottomInset)
                }
                .coordinateSpace(name: "otsb6Top")
                .onPreferenceChange(OTSB6ScrollOffsetKey.self) { scrollOffset = $0 }
                topBar(topInset: geo.safeAreaInsets.top)
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTrigger)
        .onAppear { if gradientColors.isEmpty { gradientColors = deps.gradientColors } }
        .task(id: deps.songs?.first?.thumbnailURL) {
            // LaunchedEffect(songs): extract from first song thumbnail.
            let url = deps.songs?.first?.thumbnailURL
            gradientColors = url == nil ? [] : await deps.onExtractGradientColors(url)
            if gradientColors.isEmpty { gradientColors = deps.gradientColors }
        }
        .onChange(of: isSearching) { _, searching in
            if searching { searchFocused = true }
        }
        .onChange(of: deps.songs?.map(\.id)) { _, _ in selectedIDs = [] }
        // DefaultDialog: bodyLarge text pad h18; Cancel / OK text buttons.
        .alert("Do you really want to remove all \"\(name)\" playlist songs from the Downloaded Songs storage?",
               isPresented: $showRemoveDownloadDialog) {
            Button("Cancel", role: .cancel) { showRemoveDownloadDialog = false }
            Button("OK") {
                showRemoveDownloadDialog = false
                deps.onRemoveDownloads(deps.songs ?? [])
            }
        }
    }

    @ViewBuilder
    private func content(topSafeInset: CGFloat) -> some View {
        if let songs = deps.songs {
            if songs.isEmpty {
                // EmptyPlaceholder(music_note, R.string.playlist_is_empty)
                OTSB6EmptyPlaceholder(text: "The playlist is empty")
                    .padding(.top, topSafeInset + 64)
            } else {
                if !isSearching { header(songs: songs, topSafeInset: topSafeInset) }
                sortHeader
                ForEach(Array(filteredSongs.enumerated()), id: \.element.id) { index, song in
                    songRow(index: index, song: song, songs: songs)
                }
            }
        }
        // songs == nil: LazyColumn empty, top bar only (literal, no spinner)
    }

    // Hero header item("header"): pad top systemBars+48 (literal), h24, bottom 16.
    private func header(songs: [OTSB6TopSong], topSafeInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            // 240 art r16, shadow 24 ambient+spot primary 0.3 (not gradient color)
            OTSB6Artwork(url: songs.first?.thumbnailURL, cornerRadius: 16)
                .frame(width: 240, height: 240)
                .shadow(color: OTSB6Style.accent.opacity(0.3), radius: 24, y: 12)
            Spacer().frame(height: 24)
            Text(name)
                .font(OTSB6Style.font(28, .bold)) // headlineMedium Bold
                .foregroundStyle(OTSB6Style.onSurface)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            Spacer().frame(height: 8)
            // Metadata chips: spacedBy 8 center — n_song + makeTimeString(len*1000)
            HStack(spacing: 8) {
                OTSB6TextChip(text: OTSB6Style.nSong(songs.count))
                OTSB6TextChip(text: OTSB6Style.makeTimeString(Int64(likeLength) * 1000))
            }
            Spacer().frame(height: 20)
            // Action row: spacedBy 12 center — download/play/shuffle/add-to-queue
            HStack(spacing: 12) {
                Button {
                    switch downloadState {
                    case .completed:
                        showRemoveDownloadDialog = true
                    case .downloading, .queued:
                        deps.onRemoveDownloads(songs) // cancel in-progress
                    case .stopped:
                        deps.onDownloadSongs(songs)
                    }
                } label: {
                    ZStack {
                        Circle().fill(OTSB6Style.surfaceVariant)
                            .frame(width: 48, height: 48)
                        switch downloadState {
                        case .completed:
                            Image(systemName: "arrow.down.circle.fill") // offline
                                .font(.system(size: 24 * 0.82))
                                .foregroundStyle(OTSB6Style.accent)
                        case .downloading, .queued:
                            ProgressView().tint(OTSB6Style.accent)
                                .frame(width: 24, height: 24)
                        case .stopped:
                            Image(systemName: "arrow.down.circle") // download
                                .font(.system(size: 24 * 0.82))
                                .foregroundStyle(OTSB6Style.onSurfaceVariant)
                        }
                    }
                }
                .buttonStyle(.plain)
                OTSB6PillButton(systemName: "play.fill", accessibilityLabel: "Play") {
                    deps.onPlayQueue(name, songs, 0)
                }
                OTSB6PillButton(systemName: "shuffle", accessibilityLabel: "Shuffle") {
                    deps.onShuffleQueue(name, songs)
                }
                OTSB6CircleButton(systemName: "music.note.list") { // queue_music
                    deps.onAddToQueue(songs)
                }
            }
            Spacer().frame(height: 24)
        }
        .padding(.top, topSafeInset + 48)
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }

    // item("sortHeader"): Row pad start 16, SortHeader(weight 1, showDescending=false)
    private var sortHeader: some View {
        HStack(spacing: 0) {
            Menu {
                ForEach(OTSB6MyTopFilter.allCases, id: \.self) { filter in
                    Button {
                        deps.onSortTypeChange(filter)
                    } label: {
                        if filter == deps.sortType {
                            Label(filter.label, systemImage: "checkmark")
                        } else {
                            Text(filter.label)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(deps.sortType.label)
                        .font(OTSB6Style.font(14, .medium))
                        .foregroundStyle(OTSB6Style.onSurface)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12))
                        .foregroundStyle(OTSB6Style.onSurfaceVariant)
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 16)
    }

    private func songRow(index: Int, song: OTSB6TopSong,
                         songs: [OTSB6TopSong]) -> some View {
        let parts = [song.artists.map(\.name).joined(separator: ", "),
                     OTSB6Style.makeTimeString(Int64(song.durationSeconds) * 1000)]
            .filter { !$0.isEmpty }
        return OTSB6SongRow(
            title: song.title,
            subtitle: parts.joined(separator: " • "),
            thumbnailURL: song.thumbnailURL,
            isActive: song.songId == deps.nowPlaying?.id,
            isPlaying: deps.isPlaying,
            isSelected: selectedIDs.contains(song.id) && selection,
            albumIndex: index + 1, // albumIndex = filtered index + 1 (literal)
            showInLibraryIcon: true,
            inLibrary: song.inLibrary
        ) {
            OTSB6IconButton(systemName: "ellipsis") {
                deps.onShowSongMenu(song)
            }
        }
        .modifier(OTSB6CombinedClickable(
            onClick: {
                if !selection {
                    if song.songId == deps.nowPlaying?.id {
                        deps.onTogglePlayPause()
                    } else {
                        let start = songs.firstIndex { $0.id == song.id } ?? index
                        deps.onPlayQueue(name, songs, start)
                    }
                } else if selectedIDs.contains(song.id) {
                    selectedIDs.remove(song.id)
                } else {
                    selectedIDs.insert(song.id)
                }
            },
            onLongClick: {
                hapticTrigger += 1
                // Literal difference vs Online: only enters selection when not
                // already selecting; long-press inside selection does nothing.
                if !selection {
                    selection = true
                    selectedIDs = [song.id]
                }
            }))
    }

    private func topBar(topInset: CGFloat) -> some View {
        OTSB6TopBar(
            // container transparent iff transparentAppBar; scrolled always surface
            backgroundColor: transparentAppBar ? .clear : OTSB6Style.surface,
            topSafeInset: topInset,
            backIcon: selection ? "xmark" : "arrow.left",
            onBack: {
                if isSearching {
                    isSearching = false; query = ""
                    searchFocused = false // focusManager.clearFocus()
                } else if selection {
                    selection = false
                } else {
                    deps.onNavigateUp()
                }
            },
            onBackLongPress: {
                if !isSearching && !selection { deps.onBackToMain() }
            }
        ) {
            if selection {
                Text(OTSB6Style.nSong(selectedCount))
            } else if isSearching {
                OTSB6SearchField(text: $query, focus: $searchFocused)
            } else if showTopBarTitle {
                Text(name)
            } else {
                Text("")
            }
        } actions: {
            if selection {
                let all = deps.songs ?? []
                OTSB6IconButton(
                    systemName: selectedCount == all.count
                        ? "checkmark.circle" : "checklist"
                ) {
                    if selectedCount == all.count {
                        selectedIDs = []
                    } else {
                        selectedIDs = Set(all.map(\.id))
                    }
                }
                OTSB6IconButton(systemName: "ellipsis") {
                    deps.onShowSelectionMenu(
                        all.filter { selectedIDs.contains($0.id) },
                        { selection = false })
                }
            } else if !isSearching {
                OTSB6IconButton(systemName: "magnifyingglass") { isSearching = true }
            }
        }
    }
}

// Batch 8A part 7 — Search (Local/Online/Result) + MusicRecognition.
// No imports by design: host file imports SwiftUI (+Foundation). All types OTSB-prefixed.
// Deps (player/db/nav/menus/viewmodels/Shazam) injected as closures/bindings/config with defaults.
// iOS-impossible items are captioned inline where Android has no iOS equivalent.

enum OTSBColors {
    static let accent = Color(red: 0xED / 255, green: 0x55 / 255, blue: 0x64 / 255) // #ED5564 primary
    static let background = Color(red: 0x05 / 255, green: 0x05 / 255, blue: 0x07 / 255) // #050507
    static let surface = Color(red: 0x0D / 255, green: 0x0D / 255, blue: 0x10 / 255) // #0D0D10
    static let card = Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x18 / 255) // #141418 surfaceContainerHigh approx
    // Android Material tertiary (dynamic color) has no fixed hex; approximated within palette family.
    static let tertiary = Color(red: 0xC0 / 255, green: 0x6B / 255, blue: 0x8A / 255)
    static let onSurface = Color.white.opacity(0.92)
    static let onSurfaceVariant = Color.white.opacity(0.62)
    static let outlineVariant = Color.white.opacity(0.18)
}
func OTSBSearchFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    .custom("Poppins", size: size).weight(weight)
}
func OTSBDeduped<T>(_ items: [T], id: (T) -> String) -> [T] { // Kotlin distinctBy { it.id }
    var seen = Set<String>(); return items.filter { seen.insert(id($0)).inserted }
}

// MARK: - Shared components (ChipsRow / EmptyPlaceholder / list rows, literal metrics)
struct OTSBSearchChip: Identifiable, Equatable { let id: String; let label: String; let icon: String }
struct OTSB7ChipsRow: View {
    let chips: [OTSBSearchChip]; let selectedId: String?; var pureBlack: Bool = false
    let onSelect: (String?) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chips) { chip in
                    let selected = chip.id == selectedId
                    Button { onSelect(chip.id) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: chip.icon).font(.system(size: 16))
                            Text(chip.label).font(OTSBSearchFont(14, .medium)).lineLimit(1)
                        }
                        .padding(.horizontal, 14).frame(height: 36)
                        .foregroundStyle(selected ? Color.white : (pureBlack ? Color.white.opacity(0.8) : OTSBColors.onSurface))
                        .background(selected ? OTSBColors.accent : (pureBlack ? Color.white.opacity(0.08) : OTSBColors.card), in: Capsule())
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 16).padding(.vertical, 6) // SearchFilterHeight = 48
        }.frame(height: 48)
    }
}
struct OTSBSearchEmptyPlaceholder: View {
    var icon: String = "magnifyingglass"; let text: String; var pureBlack: Bool = false
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 48))
                .foregroundStyle(pureBlack ? Color.white.opacity(0.4) : OTSBColors.onSurfaceVariant)
            Text(text).font(OTSBSearchFont(16)).foregroundStyle(pureBlack ? Color.white.opacity(0.7) : OTSBColors.onSurfaceVariant)
        }.frame(maxWidth: .infinity).padding(.vertical, 48)
    }
}
struct OTSBThumb: View {
    let url: String?; var size: CGFloat = 56; var corner: CGFloat = 8; var fallbackIcon: String = "music.note"; var circular: Bool = false
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: circular ? size / 2 : corner).fill(OTSBColors.card)
            if let url, let u = URL(string: url), !url.isEmpty {
                AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { Color.clear }
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: circular ? size / 2 : corner))
            } else {
                Image(systemName: fallbackIcon).font(.system(size: size * 0.42)).foregroundStyle(OTSBColors.onSurfaceVariant)
            }
        }.frame(width: size, height: size)
    }
}
struct OTSBPlayingIndicator: View { // active-row equalizer / paused state (SongListItem isActive/isPlaying)
    let isPlaying: Bool
    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1).fill(OTSBColors.accent)
                    .frame(width: 3, height: isPlaying ? [10, 16, 7][i] : 4)
            }
        }.frame(width: 16, height: 16)
            .animation(isPlaying ? .easeInOut(duration: 0.4).repeatForever(autoreverses: true) : .default, value: isPlaying)
    }
}
struct OTSB7ListRow: View {
    let title: String; var subtitle: String = ""; var thumbUrl: String? = nil
    var fallbackIcon: String = "music.note"; var circularThumb: Bool = false
    var isActive: Bool = false; var isPlaying: Bool = false; var showInLibraryIcon: Bool = false
    var pureBlack: Bool = false; var showMore: Bool = false
    var onMore: () -> Void = {}; var onTap: () -> Void = {}; var onLongPress: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                OTSBThumb(url: thumbUrl, fallbackIcon: fallbackIcon, circular: circularThumb)
                if isActive { Color.black.opacity(0.45).frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: circularThumb ? 28 : 8)); OTSBPlayingIndicator(isPlaying: isPlaying) }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(OTSBSearchFont(16)).lineLimit(1).truncationMode(.tail)
                        .foregroundStyle(isActive ? OTSBColors.accent : (pureBlack ? Color.white.opacity(0.9) : OTSBColors.onSurface))
                    if showInLibraryIcon { // SongListItem(showInLibraryIcon = true)
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 14)).foregroundStyle(OTSBColors.accent)
                    }
                }
                if !subtitle.isEmpty {
                    Text(subtitle).font(OTSBSearchFont(14)).lineLimit(1).truncationMode(.tail)
                        .foregroundStyle(pureBlack ? Color.white.opacity(0.55) : OTSBColors.onSurfaceVariant)
                }
            }
            Spacer(minLength: 0)
            if showMore {
                Button(action: onMore) { Image(systemName: "ellipsis").rotationEffect(.degrees(90))
                    .font(.system(size: 18)).foregroundStyle(pureBlack ? Color.white.opacity(0.8) : OTSBColors.onSurface)
                    .frame(width: 40, height: 40) }.buttonStyle(.plain) // R.drawable.more_vert
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8).contentShape(Rectangle())
        .onTapGesture { onTap() }
        .onLongPressGesture(minimumDuration: 0.45) { onLongPress?() } // combinedClickable onLongClick
    }
}
struct OTSBSectionHeader: View { // 3dp accent bar + titleSmall SemiBold (Online screens)
    let title: String; var barHeight: CGFloat = 18; var pureBlack: Bool = false; var dimmed: Bool = false
    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(OTSBColors.accent).frame(width: 3, height: barHeight)
            Text(title).font(OTSBSearchFont(14, .semibold))
                .foregroundStyle(dimmed ? (pureBlack ? Color.white.opacity(0.7) : OTSBColors.onSurfaceVariant) : OTSBColors.onSurface)
            Spacer()
        }.padding(.horizontal, 20).padding(.vertical, barHeight == 16 ? 8 : 12)
    }
}

// MARK: - LocalSearchScreen.kt (295 lines)
enum OTSBLocalFilter: String, CaseIterable { case all, song, album, artist, playlist // LocalFilter
    var label: String { switch self { case .all: return "All"; case .song: return "Songs"; case .album: return "Albums"; case .artist: return "Artists"; case .playlist: return "Playlists" } } // filter_*
    var icon: String { switch self { case .all: return "magnifyingglass"; case .song: return "music.note"; case .album: return "square.stack"; case .artist: return "person"; case .playlist: return "music.note.list" } } // search/music_note/album/person/queue_music
}
enum OTSBLocalItemKind { case song, album, artist, playlist }
struct OTSBLocalItem: Identifiable, Equatable {
    let id: String; let kind: OTSBLocalItemKind; let title: String
    var subtitle: String = ""; var thumbUrl: String? = nil; var albumId: String? = nil
}
struct OTSBLocalSection: Identifiable { let filter: OTSBLocalFilter; let items: [OTSBLocalItem]; var id: String { filter.rawValue } }
struct OTSBLocalSearchConfig {
    var query: String = ""
    var resultQuery: String = ""                 // viewModel.result.query
    var sections: [OTSBLocalSection] = []        // viewModel.result.map (ordered)
    var pureBlack: Bool = false
    var isFromCache: Bool = false
    var isPlaying: Bool = false                  // playerConnection.isPlaying
    var activeSongId: String? = nil              // mediaMetadata?.id
    var activeAlbumId: String? = nil             // mediaMetadata?.album?.id
    var onDismiss: () -> Void = {}
    var onNavigate: (String) -> Void = { _ in }  // "album/{id}" | "artist/{id}" | "local_playlist/{id}"
    var onQueryChange: (String) -> Void = { _ in } // LaunchedEffect(query){ viewModel.query.value = query }
    var onTogglePlayPause: () -> Void = {}
    var onPlayQueue: (_ title: String, _ songs: [OTSBLocalItem], _ startIndex: Int) -> Void = { _, _, _ in } // ListQueue
    var onSongMenu: (_ item: OTSBLocalItem, _ isFromCache: Bool) -> Void = { _, _ in }
    // Host presents SongMenu sheet; its onDismiss must run onDismiss() then menuState.dismiss() (Android order).
    var onHideKeyboard: () -> Void = {}          // LocalSoftwareKeyboardController.hide(); host: resignFirstResponder (UIKit, not importable here)
}
struct OTSBLocalSearchScreen: View {
    @Binding var filter: OTSBLocalFilter        // viewModel.filter
    var config: OTSBLocalSearchConfig = .init()
    @State private var scrollEvents = 0
    var body: some View {
        VStack(spacing: 0) {
            // Surface(surface/black, shadow 1dp unless pureBlack) + ChipsRow ALL/SONG/ALBUM/ARTIST/PLAYLIST
            OTSB7ChipsRow(chips: OTSBLocalFilter.allCases.map { OTSBSearchChip(id: $0.rawValue, label: $0.label, icon: $0.icon) },
                         selectedId: filter.rawValue, pureBlack: config.pureBlack) { id in
                if let id, let f = OTSBLocalFilter(rawValue: id) { filter = f }
            }
            .background(config.pureBlack ? Color.black : OTSBColors.surface)
            .shadow(color: config.pureBlack ? .clear : .black.opacity(0.35), radius: 1, y: 1)
            ScrollView { // LazyColumn(contentPadding top=8, weight 1)
                LazyVStack(spacing: 0) {
                    ForEach(config.sections) { section in
                        if filter == .all { sectionHeaderRow(section.filter) }
                        ForEach(OTSBDeduped(section.items) { $0.id }) { item in row(item) }
                    }
                    if !config.resultQuery.isEmpty && config.sections.isEmpty {
                        OTSBSearchEmptyPlaceholder(icon: "magnifyingglass", text: "No results found", pureBlack: config.pureBlack) // no_results_found
                    }
                }.padding(.top, 8)
            }
            // snapshotFlow(firstVisibleItemScrollOffset).drop(1) -> hide keyboard on scroll
            .simultaneousGesture(DragGesture().onChanged { _ in
                scrollEvents += 1; if scrollEvents > 1 { config.onHideKeyboard() }
            })
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(config.pureBlack ? Color.black : OTSBColors.background)
        .onAppear { config.onQueryChange(config.query) }
        .onChange(of: config.query) { _, q in config.onQueryChange(q) }
    }
    private func sectionHeaderRow(_ f: OTSBLocalFilter) -> some View {
        Button { filter = f } label: { // clickable { viewModel.filter.value = filter }, padding 16/12
            HStack(spacing: 14) {
                ZStack { // 36dp, RoundedCornerShape(10), primary/white 8%
                    RoundedRectangle(cornerRadius: 10)
                        .fill(config.pureBlack ? Color.white.opacity(0.08) : OTSBColors.accent.opacity(0.08))
                    Image(systemName: f.icon).font(.system(size: 18))
                        .foregroundStyle(config.pureBlack ? Color.white.opacity(0.7) : OTSBColors.accent)
                }.frame(width: 36, height: 36)
                Text(f.label).font(OTSBSearchFont(14, .semibold)) // titleSmall; ALL header never rendered (error("") in Kotlin)
                    .foregroundStyle(config.pureBlack ? Color.white.opacity(0.9) : OTSBColors.onSurface)
                Spacer()
                Image(systemName: "chevron.right") // navigate_next
                    .foregroundStyle(config.pureBlack ? Color.white.opacity(0.3) : OTSBColors.onSurfaceVariant.opacity(0.6))
            }.padding(.horizontal, 16).padding(.vertical, 12).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    @ViewBuilder private func row(_ item: OTSBLocalItem) -> some View {
        switch item.kind {
        case .song:
            OTSB7ListRow(title: item.title, subtitle: item.subtitle, thumbUrl: item.thumbUrl,
                        isActive: item.id == config.activeSongId, isPlaying: config.isPlaying,
                        showInLibraryIcon: true, pureBlack: config.pureBlack, showMore: true,
                        onMore: { config.onSongMenu(item, config.isFromCache) },
                        onTap: {
                            if item.id == config.activeSongId { config.onTogglePlayPause() }
                            else {
                                let songs = config.sections.first { $0.filter == .song }?.items.filter { $0.kind == .song } ?? []
                                // ListQueue(title=queue_searched_songs "Searched songs", startIndex=indexOfFirst{id})
                                config.onPlayQueue("Searched songs", songs, songs.firstIndex { $0.id == item.id } ?? -1)
                            }
                        },
                        onLongPress: { config.onSongMenu(item, config.isFromCache) })
        case .album:
            OTSB7ListRow(title: item.title, subtitle: item.subtitle, thumbUrl: item.thumbUrl, fallbackIcon: "square.stack",
                        isActive: item.id == config.activeAlbumId, isPlaying: config.isPlaying, pureBlack: config.pureBlack,
                        onTap: { config.onDismiss(); config.onNavigate("album/\(item.id)") })
        case .artist:
            OTSB7ListRow(title: item.title, subtitle: item.subtitle, thumbUrl: item.thumbUrl, fallbackIcon: "person",
                        circularThumb: true, pureBlack: config.pureBlack,
                        onTap: { config.onDismiss(); config.onNavigate("artist/\(item.id)") })
        case .playlist:
            OTSB7ListRow(title: item.title, subtitle: item.subtitle, thumbUrl: item.thumbUrl, fallbackIcon: "music.note.list",
                        pureBlack: config.pureBlack,
                        onTap: { config.onDismiss(); config.onNavigate("local_playlist/\(item.id)") })
        }
    }
}

// MARK: - OnlineSearchScreen.kt (374 lines) incl. SuggestionItem
enum OTSBYTItemKind { case song, album, artist, playlist } // SongItem/AlbumItem/ArtistItem/PlaylistItem
struct OTSBYTItem: Identifiable, Equatable {
    let id: String; let kind: OTSBYTItemKind; let title: String
    var subtitle: String = ""; var thumbUrl: String? = nil
    var fallbackIcon: String { switch kind { case .song: return "music.note"; case .album: return "square.stack"; case .artist: return "person"; case .playlist: return "music.note.list" } }
}
struct OTSBSearchHistory: Identifiable, Equatable { let query: String; var id: String { "history_\(query)" } } // SearchHistory entity
struct OTSBOnlineSearchConfig {
    var query: String = ""
    var history: [OTSBSearchHistory] = []        // viewState.history
    var suggestions: [String] = []               // viewState.suggestions
    var items: [OTSBYTItem] = []                 // viewState.items (top results)
    var pureBlack: Bool = false
    var isPlaying: Bool = false
    var activeSongId: String? = nil
    var activeAlbumId: String? = nil
    var bottomInset: CGFloat = 0                 // WindowInsets.systemBars bottom
    var onQueryChange: (String) -> Void = { _ in } // TextFieldValue(text, TextRange(len)) -> host sets text, cursor at end
    var onViewModelQuery: (String) -> Void = { _ in } // LaunchedEffect(query){ viewModel.query.value = query }
    var onSearch: (String) -> Void = { _ in }
    var onDismiss: () -> Void = {}
    var onDeleteHistory: (OTSBSearchHistory) -> Void = { _ in } // database.query { delete(history) }
    var onNavigate: (String) -> Void = { _ in }
    var onTogglePlayPause: () -> Void = {}
    var onPlayRadio: (OTSBYTItem) -> Void = { _ in } // YouTubeQueue.radio(item.toMediaMetadata())
    var onMenu: (OTSBYTItem) -> Void = { _ in }
    // Host presents YouTubeSong/Album/Artist/PlaylistMenu; its onDismiss: menuState.dismiss() then onDismiss() (Android order).
    var onHapticLongPress: () -> Void = {}       // HapticFeedbackType.LongPress; host: UIImpactFeedbackGenerator (UIKit)
    var onHideKeyboard: () -> Void = {}
}
struct OTSBSuggestionItem: View { // SuggestionItem(query, online, onClick, onDelete, onFillTextField, pureBlack)
    let query: String; let online: Bool; var pureBlack: Bool = false
    var onClick: () -> Void = {}; var onDelete: () -> Void = {}; var onFillTextField: () -> Void = {}
    var body: some View {
        HStack(spacing: 14) { // padding 16/6, focusable+clickable
            ZStack { // 40dp RoundedCornerShape(12), primary/white 8%
                RoundedRectangle(cornerRadius: 12)
                    .fill(pureBlack ? Color.white.opacity(0.08) : OTSBColors.accent.opacity(0.08))
                Image(systemName: online ? "magnifyingglass" : "clock.arrow.circlepath") // search / history
                    .font(.system(size: 20))
                    .foregroundStyle(pureBlack ? Color.white.opacity(0.7) : OTSBColors.accent)
            }.frame(width: 40, height: 40)
            Text(query).font(OTSBSearchFont(16)).lineLimit(1).truncationMode(.tail) // bodyLarge
                .foregroundStyle(pureBlack ? Color.white.opacity(0.9) : OTSBColors.onSurface)
            Spacer(minLength: 0)
            if !online {
                Button(action: onDelete) { Image(systemName: "xmark").font(.system(size: 18)) // close
                    .foregroundStyle(pureBlack ? Color.white.opacity(0.4) : OTSBColors.onSurfaceVariant)
                    .frame(width: 40, height: 40) }.buttonStyle(.plain)
            }
            Button(action: onFillTextField) { Image(systemName: "arrow.up.left").font(.system(size: 18)) // arrow_top_left
                .foregroundStyle(pureBlack ? Color.white.opacity(0.4) : OTSBColors.onSurfaceVariant)
                .frame(width: 40, height: 40) }.buttonStyle(.plain)
        }.padding(.horizontal, 16).padding(.vertical, 6).contentShape(Rectangle())
        .onTapGesture { onClick() }
    }
}
struct OTSBOnlineSearchScreen: View {
    var config: OTSBOnlineSearchConfig = .init()
    @State private var scrollEvents = 0
    var body: some View {
        ScrollView { // LazyColumn(top=8, bottom=systemBars), fillMaxSize, bg black/background
            LazyVStack(spacing: 0) {
                ForEach(config.history) { history in
                    OTSBSuggestionItem(query: history.query, online: false, pureBlack: config.pureBlack,
                        onClick: { config.onSearch(history.query); config.onDismiss() },
                        onDelete: { config.onDeleteHistory(history) },
                        onFillTextField: { config.onQueryChange(history.query) })
                }
                ForEach(config.suggestions, id: \.self) { suggestion in // key "suggestion_$it"
                    OTSBSuggestionItem(query: suggestion, online: true, pureBlack: config.pureBlack,
                        onClick: { config.onSearch(suggestion); config.onDismiss() },
                        onFillTextField: { config.onQueryChange(suggestion) })
                }
                if !config.items.isEmpty && config.history.count + config.suggestions.count > 0 {
                    Spacer().frame(height: 12)
                    OTSBSectionHeader(title: "Top Results", barHeight: 16, pureBlack: config.pureBlack, dimmed: true) // top_results
                }
                ForEach(OTSBDeduped(config.items) { $0.id }) { item in ytRow(item) } // key "item_${id}"
            }.padding(.top, 8).padding(.bottom, config.bottomInset)
        }
        .background(config.pureBlack ? Color.black : OTSBColors.background)
        .simultaneousGesture(DragGesture().onChanged { _ in // drop(1) scroll -> hide keyboard
            scrollEvents += 1; if scrollEvents > 1 { config.onHideKeyboard() }
        })
        .onAppear { config.onViewModelQuery(config.query) }
        .onChange(of: config.query) { _, q in config.onViewModelQuery(q) }
    }
    private func ytRow(_ item: OTSBYTItem) -> some View { // YouTubeListItem
        OTSB7ListRow(title: item.title, subtitle: item.subtitle, thumbUrl: item.thumbUrl,
                    fallbackIcon: item.fallbackIcon, circularThumb: item.kind == .artist,
                    isActive: item.kind == .song ? config.activeSongId == item.id
                            : item.kind == .album ? config.activeAlbumId == item.id : false,
                    isPlaying: config.isPlaying, pureBlack: config.pureBlack, showMore: true,
                    onMore: { config.onMenu(item) },
                    onTap: {
                        switch item.kind {
                        case .song:
                            if item.id == config.activeSongId { config.onTogglePlayPause() }
                            else { config.onPlayRadio(item); config.onDismiss() }
                        case .album: config.onNavigate("album/\(item.id)"); config.onDismiss()
                        case .artist: config.onNavigate("artist/\(item.id)"); config.onDismiss()
                        case .playlist: config.onNavigate("online_playlist/\(item.id)"); config.onDismiss()
                        }
                    },
                    onLongPress: { config.onHapticLongPress(); config.onMenu(item) })
    }
}

// MARK: - OnlineSearchResult.kt (380 lines)
enum OTSBSearchFilter: String, CaseIterable { // YouTube.SearchFilter FILTER_*
    case song, video, album, artist, communityPlaylist, featuredPlaylist
    var label: String { switch self { case .song: return "Songs"; case .video: return "Videos"; case .album: return "Albums"; case .artist: return "Artists"; case .communityPlaylist: return "Community playlists"; case .featuredPlaylist: return "Featured playlists" } }
    var icon: String { switch self { case .song: return "music.note"; case .video: return "play.rectangle"; case .album: return "square.stack"; case .artist: return "person"; case .communityPlaylist: return "music.note.list"; case .featuredPlaylist: return "list.bullet.rectangle" } }
    // music_note/slow_motion_video/album/person/queue_music/playlist_play
}
struct OTSBSearchSection: Identifiable { let title: String; let items: [OTSBYTItem]; var id: String { title } } // SearchSummary
struct OTSBSearchPage { var items: [OTSBYTItem] = []; var continuation: String? = nil } // viewStateMap entry
struct OTSBOnlineSearchResultConfig {
    var summarySections: [OTSBSearchSection] = [] // viewModel.summaryPage?.summaries (only first used, if non-empty)
    var hasSummaryPage: Bool = false
    var viewStateMap: [OTSBSearchFilter: OTSBSearchPage] = [:]
    var isPlaying: Bool = false
    var activeSongId: String? = nil
    var activeAlbumId: String? = nil
    var topInset: CGFloat = 64                   // AppBarHeight = 64
    var bottomInset: CGFloat = 0                 // LocalPlayerAwareWindowInsets (mini-player + system bars)
    var onNavigate: (String) -> Void = { _ in }
    var onTogglePlayPause: () -> Void = {}
    var onPlayWatch: (OTSBYTItem) -> Void = { _ in } // YouTubeQueue(WatchEndpoint(videoId=id), toMediaMetadata())
    var onMenu: (OTSBYTItem) -> Void = { _ in }  // host menu sheet; onDismiss = menuState::dismiss only
    var onLoadMore: () -> Void = {}              // viewModel.loadMore() when "loading" row visible
    var onHapticLongPress: () -> Void = {}
}
struct OTSBListItemPlaceHolder: View { // shimmer/ListItemPlaceHolder inside ShimmerHost
    @State private var dim = false
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8).fill(OTSBColors.card).frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4).fill(OTSBColors.card).frame(width: 180, height: 14)
                RoundedRectangle(cornerRadius: 4).fill(OTSBColors.card).frame(width: 110, height: 12)
            }
            Spacer()
        }.padding(.horizontal, 16).padding(.vertical, 8).opacity(dim ? 0.45 : 1)
        .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true } }
    }
}
struct OTSBOnlineSearchResult: View {
    @Binding var filter: OTSBSearchFilter?      // viewModel.filter (nil = All)
    var config: OTSBOnlineSearchResultConfig = .init()
    // allModeSections: first summary (non-empty) + ordered filter sections present & non-empty
    private var allModeSections: [OTSBSearchSection] {
        var out: [OTSBSearchSection] = []
        if let first = config.summarySections.first, !first.items.isEmpty { out.append(first) }
        for f in OTSBSearchFilter.allCases {
            if let items = config.viewStateMap[f]?.items, !items.isEmpty {
                out.append(OTSBSearchSection(title: f.label, items: items))
            }
        }
        return out
    }
    private var isAllModeLoaded: Bool {
        config.hasSummaryPage || OTSBSearchFilter.allCases.allSatisfy { config.viewStateMap[$0] != nil }
    }
    private var itemsPage: OTSBSearchPage? { filter.flatMap { config.viewStateMap[$0] } }
    var body: some View {
        ZStack(alignment: .top) {
            ScrollViewReader { proxy in
                ScrollView { // LazyColumn(contentPadding = playerAwareInsets + top SearchFilterHeight+8 = 56)
                    LazyVStack(spacing: 0) {
                        Color.clear.frame(height: 1).id("otsb_top")
                        if filter == nil {
                            ForEach(Array(allModeSections.enumerated()), id: \.offset) { index, summary in
                                if index > 0 { // divider_$index, 0.5dp outlineVariant 40%, padding 20/4
                                    Rectangle().fill(OTSBColors.outlineVariant.opacity(0.4)).frame(height: 0.5)
                                        .padding(.horizontal, 20).padding(.vertical, 4)
                                }
                                OTSBSectionHeader(title: summary.title, barHeight: 18) // section_header, padding 20/12
                                ForEach(Array(summary.items.enumerated()), id: \.offset) { _, item in ytRow(item) }
                                Spacer().frame(height: 4) // section_spacer
                            }
                            if allModeSections.isEmpty && isAllModeLoaded {
                                OTSBSearchEmptyPlaceholder(icon: "magnifyingglass", text: "No results found")
                            }
                        } else {
                            ForEach(OTSBDeduped(itemsPage?.items ?? []) { $0.id }) { item in ytRow(item) } // filtered_${id}
                            if itemsPage?.continuation != nil {
                                VStack(spacing: 0) { ForEach(0..<3, id: \.self) { _ in OTSBListItemPlaceHolder() } }
                                    .onAppear { config.onLoadMore() } // snapshotFlow visible "loading" -> loadMore()
                            }
                            if itemsPage?.items.isEmpty == true {
                                OTSBSearchEmptyPlaceholder(icon: "magnifyingglass", text: "No results found")
                            }
                        }
                        // (filter==nil && sections empty && !loaded) || (filter!=nil && itemsPage==nil): 8 placeholders
                        if (filter == nil && allModeSections.isEmpty && !isAllModeLoaded) || (filter != nil && itemsPage == nil) {
                            VStack(spacing: 0) { ForEach(0..<8, id: \.self) { _ in OTSBListItemPlaceHolder() } }
                        }
                    }.padding(.top, 56).padding(.bottom, config.bottomInset) // 48 + 8
                }
                .background(OTSBColors.background)
                .onChange(of: filter) { _, _ in withAnimation { proxy.scrollTo("otsb_top", anchor: .top) } } // animateScrollToItem(0)
            }
            // Surface(surface, shadow 1dp) offset by systemBars top + AppBarHeight, ChipsRow All/Songs/Videos/…
            VStack(spacing: 0) {
                Spacer().frame(height: config.topInset)
                OTSB7ChipsRow(chips: [OTSBSearchChip(id: "all", label: "All", icon: "magnifyingglass")]
                                + OTSBSearchFilter.allCases.map { OTSBSearchChip(id: $0.rawValue, label: $0.label, icon: $0.icon) },
                             selectedId: filter?.rawValue ?? "all") { id in
                    let new: OTSBSearchFilter? = (id == "all" || id == nil) ? nil : OTSBSearchFilter(rawValue: id ?? "")
                    if filter != new { filter = new } // if (viewModel.filter.value != it) set; scroll handled onChange
                }
                .background(OTSBColors.surface)
                .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
            }
        }
    }
    private func ytRow(_ item: OTSBYTItem) -> some View { // ytItemContent; trailing more == longClick
        OTSB7ListRow(title: item.title, subtitle: item.subtitle, thumbUrl: item.thumbUrl,
                    fallbackIcon: item.fallbackIcon, circularThumb: item.kind == .artist,
                    isActive: item.kind == .song ? config.activeSongId == item.id
                            : item.kind == .album ? config.activeAlbumId == item.id : false,
                    isPlaying: config.isPlaying, showMore: true,
                    onMore: { config.onHapticLongPress(); config.onMenu(item) },
                    onTap: {
                        switch item.kind {
                        case .song:
                            if item.id == config.activeSongId { config.onTogglePlayPause() }
                            else { config.onPlayWatch(item) }
                        case .album: config.onNavigate("album/\(item.id)")
                        case .artist: config.onNavigate("artist/\(item.id)")
                        case .playlist: config.onNavigate("online_playlist/\(item.id)")
                        }
                    },
                    onLongPress: { config.onHapticLongPress(); config.onMenu(item) })
    }
}

// MARK: - MusicRecognitionScreen.kt (1253 lines)
// iOS native path (host wires, needs imports/entitlements — impossible in this no-import file):
//   ShazamKit: SHSession + SHSignatureGenerator fed from AVAudioEngine mic tap (convert to its
//   required format), match -> SHMatchedMediaItem (title/artist/album/genres/releaseDate/isrc/
//   artworkURL/shazamURL). Requires ShazamKit capability + NSMicrophoneUsageDescription in Info.plist,
//   and AVAudioSession .record permission (iOS shows its own prompt; no RECORD_AUDIO runtime dialog).
//   Android's custom signature + Shazam.recognize(uri, sampleDurationMs) HTTP call has no iOS need.
//   Below, the exact Android flow/state machine is kept; record/signature/recognize are injected.
struct OTSBRecognitionResult: Equatable { // shazamkit.models.RecognitionResult
    var title: String = ""; var artist: String = ""
    var album: String? = nil; var genre: String? = nil; var releaseDate: String? = nil
    var isrc: String? = nil; var coverArtUrl: String? = nil; var coverArtHqUrl: String? = nil
    var shazamUrl: String? = nil; var lyrics: [String]? = nil; var label: String? = nil
}
enum OTSBRecognitionState: Equatable { // sealed MusicRecognitionState
    case ready, listening, processing, permissionRequired
    case success(OTSBRecognitionResult), noMatch(String), error(String)
    var isBusy: Bool { self == .listening || self == .processing }
}
struct OTSBRecognitionStrings { // MusicRecognitionStrings, exact string resources
    var signatureFailed: String = "Couldn’t generate a signature"   // music_recognition_signature_failed
    var noMatchFallback: String = "No match found"                    // music_recognition_no_match
    var recognitionFailedFallback: String = "Recognition failed"      // music_recognition_recognition_failed
}
struct OTSBShazamSignature { var uri: String = ""; var sampleDurationMs: Int = 0 }
struct OTSBMusicRecognitionConfig {
    var strings: OTSBRecognitionStrings = .init()
    var autoStartRequestId: Int64 = 0            // savedStateHandle[MusicRecognitionAutoStartRequestKey], 0 = none
    var onConsumeAutoStart: () -> Void = {}      // host resets key to 0 before starting
    var onBack: () -> Void = {}                  // navController.navigateUp
    var onSearch: (String) -> Void = { _ in }    // navigate("search/${Uri.encode(query)}")
    var onOpenURL: (String) -> Void = { _ in }   // Intent(ACTION_VIEW, shazamUrl); host: UIApplication.open
    var checkMicPermission: () -> Bool = { false } // ContextCompat.checkSelfPermission(RECORD_AUDIO)
    var requestMicPermission: (@escaping (Bool) -> Void) -> Void = { $0(false) } // RequestPermission launcher
    var onHaptic: (String) -> Void = { _ in }    // "longPress" | "textHandleMove"; host maps to UIKit generators
    // runRecognitionFlow deps (defaults = honest failure: no samples -> nil signature -> Error):
    var recordMicPcm16Mono: (_ sampleRateHz: Int, _ recordMs: Int64) async -> [Int16] = { _, _ in [] }
    // Host: AVAudioEngine input tap, 16 kHz mono PCM16, 4200 ms (Android AudioRecord MIC/PCM_16BIT).
    var makeSignature: ([Int16]) async -> OTSBShazamSignature? = { _ in nil }
    // Host: SHSignatureGenerator (native ShazamKit) instead of ShazamSignatureGenerator.feedPcm16Mono.
    var recognize: (_ uri: String, _ sampleDurationMs: Int) async throws -> OTSBRecognitionResult = { _, _ in
        throw NSError(domain: "OTSBRecognition", code: 404, userInfo: [NSLocalizedDescriptionKey: "no match"])
    } // Host: SHSession.match; throw message containing "no match"/"404" for NoMatch mapping below.
}
enum OTSBMusicRecognitionRoute { // file-level consts
    static let route = "music_recognition"
    static let autoStartRequestKey = "music_recognition_auto_start_request"
    // ACTION_MUSIC_RECOGNITION = "moe.koiverse.archivetune.action.MUSIC_RECOGNITION":
    // Android intent action — iOS-impossible; equivalent is a deep link / App Shortcut / Control Center control.
    static let actionMusicRecognition = "moe.koiverse.archivetune.action.MUSIC_RECOGNITION"
}
// NavHostController.openMusicRecognition(autoStartRequestId = now): pop to existing or navigate singleTop, then set key.
func OTSBOpenMusicRecognition(currentRoute: String?, autoStartRequestId: Int64,
                              popToRoute: (String) -> Bool, navigateSingleTop: (String) -> Void,
                              setAutoStart: (Int64) -> Void) {
    if currentRoute != OTSBMusicRecognitionRoute.route && !popToRoute(OTSBMusicRecognitionRoute.route) {
        navigateSingleTop(OTSBMusicRecognitionRoute.route)
    }
    setAutoStart(autoStartRequestId)
}
func OTSBBuildMetadata(_ result: OTSBRecognitionResult) -> String { // buildMetadata: album • genre • releaseDate
    [result.album, result.genre, result.releaseDate]
        .compactMap { v -> String? in guard let v, !v.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }; return v }
        .joined(separator: " • ")
}
struct OTSB7FlowLayout: Layout { // FlowRow(spacedBy 8, spacedBy 8)
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 0; var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews { let s = v.sizeThatFits(.unspecified)
            if x + s.width > maxW && x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing; rowH = max(rowH, s.height) }
        return CGSize(width: maxW, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews { let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX && x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s)); x += s.width + spacing; rowH = max(rowH, s.height) }
    }
}
struct OTSBStatusPill: View { // StatusPill: CircleShape, surfaceContainerHigh, tonal 2, padding 14/10, icon 18, labelLarge
    let label: String; let icon: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(OTSBColors.onSurfaceVariant)
            Text(label).font(OTSBSearchFont(14, .medium)).lineLimit(1).truncationMode(.tail)
                .foregroundStyle(OTSBColors.onSurfaceVariant)
        }.padding(.horizontal, 14).padding(.vertical, 10)
        .background(OTSBColors.card, in: Capsule()).shadow(color: .black.opacity(0.3), radius: 2, y: 1)
    }
}
struct OTSBListeningOrb: View { // ListeningOrb(size 260, isActive, isProcessing, onClick)
    var isActive: Bool = false; var isProcessing: Bool = false; var onClick: () -> Void = {}
    var body: some View {
        let base = isProcessing ? OTSBColors.tertiary : OTSBColors.accent
        ZStack {
            Circle().fill(RadialGradient(colors: [base.opacity(0.42), base.opacity(0.16), OTSBColors.card.opacity(0.9)],
                                         center: .center, startRadius: 0, endRadius: 130))
            if isActive {
                TimelineView(.animation) { ctx in // infiniteRepeatable tween 1700 / 2100 LinearEasing, ring2 from 0.25
                    Canvas { c, size in
                        let t = ctx.date.timeIntervalSinceReferenceDate
                        drawRing(&c, size, progress: CGFloat(t.truncatingRemainder(dividingBy: 1.7) / 1.7), color: base)
                        drawRing(&c, size, progress: CGFloat(0.25 + t.truncatingRemainder(dividingBy: 2.1) / 2.1), color: base.opacity(0.85))
                        glow(&c, size, base)
                    }
                }
            } else {
                Canvas { c, size in glow(&c, size, base) }
            }
            Image(systemName: isProcessing ? "arrow.triangle.2.circlepath" : isActive ? "waveform" : "mic") // cached/listening/mic
                .font(.system(size: 54)).foregroundStyle(OTSBColors.onSurface)
                .opacity(isProcessing ? 0.9 : 1).animation(.easeInOut(duration: 0.18), value: isProcessing)
        }
        .frame(width: 260, height: 260).clipShape(Circle())
        .scaleEffect(isActive ? 1.03 : 1) // spring MediumBouncy/StiffnessLow
        .animation(.spring(response: 0.55, dampingFraction: 0.55), value: isActive)
        .onTapGesture { onClick() }
    }
    private func glow(_ c: inout GraphicsContext, _ size: CGSize, _ base: Color) {
        let r = min(size.width, size.height) / 2, center = CGPoint(x: size.width / 2, y: size.height / 2)
        c.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.88, y: center.y - r * 0.88, width: r * 1.76, height: r * 1.76)),
               with: .color(base.opacity(isActive ? 0.22 : 0.12)))
        c.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.78, y: center.y - r * 0.78, width: r * 1.56, height: r * 1.56)),
               with: .color(.black.opacity(0.06)))
    }
    private func drawRing(_ c: inout GraphicsContext, _ size: CGSize, progress: CGFloat, color: Color) { // DrawScope.drawRing
        let p = min(max(progress, 0), 1), baseR = min(size.width, size.height) / 2
        let radius = baseR * (0.62 + 0.55 * p), alpha = (1 - p) * 0.55
        let rect = CGRect(x: size.width / 2 - radius, y: size.height / 2 - radius, width: radius * 2, height: radius * 2)
        c.stroke(Path(ellipseIn: rect), with: .color(color.opacity(alpha)),
                 style: StrokeStyle(lineWidth: 10, lineCap: .round)) // 10.dp stroke, StrokeCap.Round
    }
}
struct OTSBPermissionCard: View { // PermissionCard(onAllow)
    var onAllow: () -> Void = {}
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Microphone permission").font(OTSBSearchFont(16, .semibold)).foregroundStyle(OTSBColors.onSurface) // titleMedium
            Spacer().frame(height: 6)
            Text("Allow microphone access to recognize nearby music.").font(OTSBSearchFont(14))
                .foregroundStyle(OTSBColors.onSurfaceVariant) // bodyMedium
            Spacer().frame(height: 14)
            Button(action: onAllow) { Text("Allow").font(OTSBSearchFont(14, .medium)).foregroundStyle(.white)
                .padding(.horizontal, 20).frame(minHeight: 40)
                .background(OTSBColors.accent, in: Capsule()) }.buttonStyle(.plain)
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(OTSBColors.card, in: RoundedRectangle(cornerRadius: 28)) // shapes.extraLarge
        .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
    }
}
struct OTSBFailureCard: View { // FailureCard(title, message, actionLabel, onAction) — FilledTonalButton
    let title: String; let message: String; let actionLabel: String; var onAction: () -> Void = {}
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(OTSBSearchFont(16, .semibold)).foregroundStyle(OTSBColors.onSurface)
            if !message.trimmingCharacters(in: .whitespaces).isEmpty {
                Spacer().frame(height: 6)
                Text(message).font(OTSBSearchFont(14)).foregroundStyle(OTSBColors.onSurfaceVariant)
            }
            Spacer().frame(height: 14)
            Button(action: onAction) { Text(actionLabel).font(OTSBSearchFont(14, .medium))
                .foregroundStyle(OTSBColors.onSurface).padding(.horizontal, 20).frame(minHeight: 40)
                .background(OTSBColors.surface, in: Capsule()) }.buttonStyle(.plain)
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(OTSBColors.card, in: RoundedRectangle(cornerRadius: 28))
        .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
    }
}
struct OTSBRecognitionListenPane: View { // RecognitionListenPane(state, onStart, onCancel, onRequestPermission)
    let state: OTSBRecognitionState
    var onStart: () -> Void = {}; var onCancel: () -> Void = {}; var onRequestPermission: () -> Void = {}
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) { // IdleHeader
                Text("Music Recognition").font(OTSBSearchFont(28, .semibold)).foregroundStyle(OTSBColors.onSurface) // headlineMedium
                Text("Tap to listen").font(OTSBSearchFont(16)).foregroundStyle(OTSBColors.onSurfaceVariant) // bodyLarge
            }
            Spacer().frame(height: 28)
            OTSBListeningOrb(isActive: state == .listening, isProcessing: state == .processing, onClick: onStart)
            Spacer().frame(height: 26)
            Group { // AnimatedContent fade 180/120
                switch state {
                case .ready: OTSBStatusPill(label: "Tap to listen", icon: "mic")
                case .listening: OTSBStatusPill(label: "Listening…", icon: "waveform")
                case .processing: OTSBStatusPill(label: "Processing…", icon: "arrow.triangle.2.circlepath")
                case .permissionRequired: OTSBPermissionCard(onAllow: onRequestPermission)
                case .noMatch(let m): OTSBFailureCard(title: "No match found", message: m, actionLabel: "Listen again", onAction: onStart)
                case .error(let m): OTSBFailureCard(title: "Something went wrong", message: m, actionLabel: "Listen again", onAction: onStart)
                case .success: EmptyView()
                }
            }.transition(.opacity).animation(.easeInOut(duration: 0.18), value: state)
            if state.isBusy { // AnimatedVisibility LoadingIndicator 36dp, padding top 18, centered
                ProgressView().controlSize(.large).tint(OTSBColors.accent).frame(width: 36, height: 36)
                    .padding(.top, 18).transition(.opacity)
            }
            if state == .listening { // OutlinedButton Cancel, minHeight 48, padding top 16
                Button(action: onCancel) { Text("Cancel").font(OTSBSearchFont(14, .medium))
                    .foregroundStyle(OTSBColors.accent).padding(.horizontal, 24).frame(minHeight: 48)
                    .overlay(Capsule().stroke(OTSBColors.outlineVariant)) }.buttonStyle(.plain)
                    .padding(.top, 16).transition(.opacity)
            }
        }.frame(maxWidth: .infinity).animation(.easeInOut(duration: 0.18), value: state.isBusy)
    }
}

struct OTSBCoverArt: View { // CoverArt(coverUrl, size): shapes.large, surfaceContainer, tonal 2, Crop / music_note 34
    let coverUrl: String?; var size: CGFloat = 118
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(OTSBColors.surface)
            if let coverUrl, !coverUrl.trimmingCharacters(in: .whitespaces).isEmpty, let u = URL(string: coverUrl) {
                AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { Color.clear }
                    .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                Image(systemName: "music.note").font(.system(size: 34)).foregroundStyle(OTSBColors.onSurfaceVariant)
            }
        }.frame(width: size, height: size).shadow(color: .black.opacity(0.3), radius: 2, y: 1)
    }
}
struct OTSBChipData: Identifiable { let icon: String; let label: String; var id: String { icon + label } } // ChipData
struct OTSBFlowChips: View { // FlowChips(album, genre, releaseDate, isrc) — AssistChip, border null
    var album: String? = nil; var genre: String? = nil; var releaseDate: String? = nil; var isrc: String? = nil
    private var items: [OTSBChipData] {
        var out: [OTSBChipData] = []
        if let album, !album.trimmingCharacters(in: .whitespaces).isEmpty { out.append(.init(icon: "square.stack", label: album)) }
        if let genre, !genre.trimmingCharacters(in: .whitespaces).isEmpty { out.append(.init(icon: "info.circle", label: genre)) }
        if let releaseDate, !releaseDate.trimmingCharacters(in: .whitespaces).isEmpty { out.append(.init(icon: "calendar", label: releaseDate)) }
        if let isrc, !isrc.trimmingCharacters(in: .whitespaces).isEmpty { out.append(.init(icon: "link", label: isrc)) }
        return out
    }
    var body: some View {
        if !items.isEmpty {
            OTSB7FlowLayout(spacing: 8) {
                ForEach(items) { chip in
                    HStack(spacing: 8) {
                        Image(systemName: chip.icon).font(.system(size: 18))
                        Text(chip.label).font(OTSBSearchFont(14, .medium)).lineLimit(1).truncationMode(.tail).fixedSize()
                    }.foregroundStyle(OTSBColors.onSurfaceVariant)
                    .padding(.horizontal, 12).frame(height: 32)
                    .background(OTSBColors.card, in: RoundedRectangle(cornerRadius: 8))
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
struct OTSBResultInfoBlock: View { // ResultInfoBlock(icon, title, body, maxLines, showTitleBody)
    let icon: String; let title: String; let bodyText: String; let maxLines: Int; var showTitleBody: Bool = true
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 18)).foregroundStyle(OTSBColors.onSurfaceVariant)
                Text(title).font(OTSBSearchFont(14, .medium)).lineLimit(1).truncationMode(.tail)
                    .foregroundStyle(OTSBColors.onSurfaceVariant) // labelLarge
                Spacer()
            }
            if showTitleBody {
                Spacer().frame(height: 10)
                Text(bodyText).font(OTSBSearchFont(14)).lineLimit(maxLines).truncationMode(.tail)
                    .foregroundStyle(OTSBColors.onSurfaceVariant) // bodyMedium
            }
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(OTSBColors.surface, in: RoundedRectangle(cornerRadius: 16)) // shapes.large, surfaceContainer
    }
}
struct OTSBSuccessActions: View { // SuccessActions: connected ToggleButtons, weight 1 each, minHeight 48
    var onSearch: () -> Void = {}; var onListenAgain: () -> Void = {}
    var body: some View {
        HStack(spacing: 2) { // ButtonGroupDefaults.ConnectedSpaceBetween
            Button(action: onListenAgain) {
                HStack(spacing: 10) { Image(systemName: "arrow.counterclockwise").font(.system(size: 18)) // replay
                    Text("Listen again").font(OTSBSearchFont(14, .medium)).lineLimit(1).fixedSize() }
                .foregroundStyle(OTSBColors.onSurface).frame(maxWidth: .infinity, minHeight: 48)
                .background(OTSBColors.card, in: UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 24,
                                                                        bottomTrailingRadius: 6, topTrailingRadius: 6))
            }.buttonStyle(.plain)
            Button(action: onSearch) {
                HStack(spacing: 10) { Image(systemName: "magnifyingglass").font(.system(size: 18)) // search
                    Text("Search").font(OTSBSearchFont(14, .medium)).lineLimit(1).fixedSize() }
                .foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 48)
                .background(OTSBColors.accent, in: UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 6,
                                                                          bottomTrailingRadius: 24, topTrailingRadius: 24))
            }.buttonStyle(.plain)
        }.frame(maxWidth: .infinity)
    }
}
struct OTSBResultFirstSheet: View { // ResultFirstSheet(result, isWide, onSearch, onListenAgain)
    let result: OTSBRecognitionResult; var isWide: Bool = false
    var onSearch: () -> Void = {}; var onListenAgain: () -> Void = {}; var onOpenURL: (String) -> Void = { _ in }
    var body: some View {
        let cover = result.coverArtHqUrl ?? result.coverArtUrl
        let metadata = OTSBBuildMetadata(result)
        VStack(spacing: 0) {
            VStack(spacing: 0) { // ElevatedCard extraLarge, surfaceContainerHigh
                HStack(alignment: .center, spacing: 16) { // hero Row: verticalGradient primary .34/tertiary .22/card, padding 18
                    OTSBCoverArt(coverUrl: cover, size: isWide ? 136 : 118)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(result.title).font(OTSBSearchFont(isWide ? 24 : 22, .semibold)) // headlineSmall/titleLarge
                            .lineLimit(2).truncationMode(.tail).foregroundStyle(OTSBColors.onSurface)
                        Spacer().frame(height: 6)
                        Text(result.artist).font(OTSBSearchFont(16, .medium)).lineLimit(1).truncationMode(.tail) // titleMedium
                            .foregroundStyle(OTSBColors.onSurfaceVariant)
                        if !metadata.trimmingCharacters(in: .whitespaces).isEmpty {
                            Spacer().frame(height: 10)
                            OTSBStatusPill(label: metadata, icon: "info.circle")
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.padding(18)
                .background(LinearGradient(colors: [OTSBColors.accent.opacity(0.34), OTSBColors.tertiary.opacity(0.22), OTSBColors.card],
                                           startPoint: .top, endPoint: .bottom))
                VStack(alignment: .leading, spacing: 0) { // padding 18
                    OTSBFlowChips(album: result.album, genre: result.genre, releaseDate: result.releaseDate, isrc: result.isrc)
                    if let url = result.shazamUrl, !url.trimmingCharacters(in: .whitespaces).isEmpty {
                        Spacer().frame(height: 14)
                        Button { onOpenURL(url) } label: { // OutlinedButton minHeight 48, link icon 18, spacer 10
                            HStack(spacing: 10) { Image(systemName: "link").font(.system(size: 18))
                                Text("Open Shazam").font(OTSBSearchFont(14, .medium)) }
                            .foregroundStyle(OTSBColors.accent).padding(.horizontal, 20).frame(minHeight: 48)
                            .overlay(Capsule().stroke(OTSBColors.outlineVariant))
                        }.buttonStyle(.plain)
                    }
                    // ResultDetailSections: lyrics preview (first 6 lines) then label block
                    if let lyrics = result.lyrics, !lyrics.isEmpty {
                        Spacer().frame(height: 16)
                        OTSBResultInfoBlock(icon: "text.quote", title: "Lyrics preview",
                                            bodyText: lyrics.prefix(6).joined(separator: "\n"), maxLines: 6)
                    }
                    if let label = result.label, !label.trimmingCharacters(in: .whitespaces).isEmpty {
                        Spacer().frame(height: 12)
                        OTSBResultInfoBlock(icon: "info.circle", title: label, bodyText: label, maxLines: 1, showTitleBody: false)
                    }
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(OTSBColors.card, in: RoundedRectangle(cornerRadius: 28))
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
            Spacer().frame(height: 14)
            OTSBSuccessActions(onSearch: onSearch, onListenAgain: onListenAgain)
        }.frame(maxWidth: .infinity)
    }
}
struct OTSBMusicRecognitionScreen: View { // MusicRecognitionScreen(navController)
    var config: OTSBMusicRecognitionConfig = .init()
    @State private var state: OTSBRecognitionState = .ready
    @State private var recognitionTask: Task<Void, Never>? = nil // recognitionJob
    var body: some View {
        GeometryReader { geo in
            let useWide = geo.size.width >= 600 // WindowSizeClass WIDTH_DP_MEDIUM_LOWER_BOUND
            ZStack(alignment: .top) {
                OTSBColors.background.ignoresSafeArea()
                // radialGradient primary .35 / tertiary .18 / transparent, center (0.58, 0.28), radius 1100
                RadialGradient(colors: [OTSBColors.accent.opacity(0.35), OTSBColors.tertiary.opacity(0.18), .clear],
                               center: UnitPoint(x: 0.58, y: 0.28), startRadius: 0, endRadius: 1100)
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    // LargeFlexibleTopAppBar: title music_recognition, 40dp circle back (surfaceContainerHigh, pad h8),
                    // container transparent / scrolled surfaceContainer (scroll-collapse: iOS large-title approx, static here)
                    HStack(spacing: 0) {
                        Button(action: config.onBack) {
                            ZStack { Circle().fill(OTSBColors.card)
                                Image(systemName: "arrow.left").font(.system(size: 18)).foregroundStyle(OTSBColors.onSurface) }
                            .frame(width: 40, height: 40)
                        }.buttonStyle(.plain).accessibilityLabel("Back") // back_button_desc
                        .padding(.horizontal, 8)
                        Text("Music Recognition").font(OTSBSearchFont(22, .semibold)).foregroundStyle(OTSBColors.onSurface)
                        Spacer()
                    }.padding(.vertical, 8)
                    ScrollView {
                        VStack(spacing: 0) {
                            Spacer().frame(height: 24)
                            Group { // AnimatedContent fade+scale 220 in / 160 out (approx single curve)
                                if case .success(let result) = state {
                                    OTSBResultFirstSheet(result: result, isWide: useWide,
                                        onSearch: { config.onSearch("\(result.title) \(result.artist)".trimmingCharacters(in: .whitespaces)) },
                                        onListenAgain: { startOrRequestPermission() },
                                        onOpenURL: config.onOpenURL)
                                } else {
                                    OTSBRecognitionListenPane(state: state,
                                        onStart: { config.onHaptic("textHandleMove"); startOrRequestPermission() },
                                        onCancel: { cancelRecognition() },
                                        onRequestPermission: { requestPermission() })
                                }
                            }.transition(.opacity.combined(with: .scale(scale: 0.98)))
                            .animation(.easeInOut(duration: 0.22), value: state)
                            Spacer().frame(height: 20)
                        }
                        .padding(.horizontal, 20).padding(.vertical, 12)
                        .frame(maxWidth: useWide ? 720 : .infinity) // widthIn(max=720) on wide
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .onDisappear { recognitionTask?.cancel() } // DisposableEffect onDispose
        .onAppear { if config.autoStartRequestId != 0 { config.onConsumeAutoStart(); startOrRequestPermission() } }
        .onChange(of: config.autoStartRequestId) { _, id in // LaunchedEffect(autoStartRequestId)
            if id == 0 { return }; config.onConsumeAutoStart(); startOrRequestPermission()
        }
    }
    private func cancelRecognition() { recognitionTask?.cancel(); recognitionTask = nil; state = .ready }
    private func requestPermission() {
        config.requestMicPermission { granted in
            if granted { launchRecognition() } else { state = .permissionRequired }
        }
    }
    private func startOrRequestPermission() {
        if config.checkMicPermission() { launchRecognition() } else { requestPermission() }
    }
    private func launchRecognition() { // launchRecognition: cancel previous job, replace
        recognitionTask?.cancel()
        recognitionTask = Task { await runRecognitionFlow() }
    }
    private func runRecognitionFlow() async { // runRecognitionFlow, exact order/values
        config.onHaptic("longPress")
        state = .listening
        let samples = await config.recordMicPcm16Mono(16000, 4200) // IO: recordMicPcm16Mono(16000, 4200ms)
        if Task.isCancelled { return }
        state = .processing
        let signature = await config.makeSignature(samples) // Default dispatcher in Android
        if Task.isCancelled { return }
        guard let signature else { state = .error(config.strings.signatureFailed); return }
        do {
            let result = try await config.recognize(signature.uri, signature.sampleDurationMs)
            if Task.isCancelled { return }
            state = .success(result)
        } catch {
            if Task.isCancelled { return }
            let msg = (error as NSError).localizedDescription.trimmingCharacters(in: .whitespaces)
            if msg.lowercased().contains("no match") || msg.contains("404") {
                state = .noMatch(msg.isEmpty ? config.strings.noMatchFallback : msg)
            } else {
                state = .error(msg.isEmpty ? config.strings.recognitionFailedFallback : msg)
            }
        }
    }
}