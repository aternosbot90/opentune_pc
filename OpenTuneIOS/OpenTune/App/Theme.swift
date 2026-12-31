import SwiftUI

// Mirrors ui/theme/Theme.kt + Type.kt + constants/Dimensions.kt exactly:
// DefaultThemeColor #ED5564, dark background/surface #050507,
// surfaceContainer #0D0D10, surfaceContainerHigh #141418, Poppins font,
// FloatingToolbarHeight 72, MiniPlayerHeight 64, ThumbnailCornerRadius 10,
// GridThumbnailCornerRadius 8, PlayerHorizontalPadding 32.

enum OTTheme {
    static let defaultAccent = Color(red: 0xED / 255, green: 0x55 / 255, blue: 0x64 / 255)

    static func accentColor(for value: String) -> Color {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.caseInsensitiveCompare("Default") == .orderedSame {
            return defaultAccent
        }
        if let hexColor = Color(otHex: trimmed) { return hexColor }
        switch trimmed.lowercased() {
        case "red", "crimson", "amoled crimson", "scarlet", "ruby", "youtube":
            return Color(red: 0xEF/255, green: 0x44/255, blue: 0x44/255)
        case "blue", "ocean", "ocean blue", "cobalt", "neon blue", "sky blue", "pastel blue":
            return Color(red: 0x3B/255, green: 0x82/255, blue: 0xF6/255)
        case "green", "emerald", "forest", "deep forest", "neon green", "mint", "matcha", "sage", "pastel green", "spotify":
            return Color(red: 0x1D/255, green: 0xB9/255, blue: 0x54/255)
        case "purple", "violet", "amethyst", "grape", "royal purple", "ultra violet", "lavender", "pastel purple", "dracula":
            return Color(red: 0x8B/255, green: 0x5C/255, blue: 0xF6/255)
        case "orange", "amber", "tangerine", "neon orange", "sunset", "mango", "peach", "autumn", "caramel gold":
            return Color(red: 0xF9/255, green: 0x73/255, blue: 0x16/255)
        case "pink", "rose", "blush", "bubblegum", "candy", "hot pink", "neon pink", "pastel pink", "rose quartz", "sakura", "magenta", "coral":
            return Color(red: 0xEC/255, green: 0x48/255, blue: 0x99/255)
        case "teal", "cyan", "arctic", "aurora", "nordic frost", "teal wave", "tokyo night", "cyberpunk", "electric", "synthwave":
            return Color(red: 0x06/255, green: 0xB6/255, blue: 0xD4/255)
        case "yellow", "gold", "golden", "pastel yellow", "summer", "spring":
            return Color(red: 0xEA/255, green: 0xB3/255, blue: 0x08/255)
        case "indigo", "midnight", "deep space", "twilight", "slate", "charcoal", "graphite", "rustle black", "rustle liquid glass":
            return Color(red: 0x63/255, green: 0x66/255, blue: 0xF1/255)
        case "coffee", "mocha", "clay", "terracotta", "sand", "olive", "wine":
            return Color(red: 0xC2/255, green: 0x41/255, blue: 0x0C/255)
        case "silver", "winter":
            return Color(red: 0x94/255, green: 0xA3/255, blue: 0xB8/255)
        default: return defaultAccent
        }
    }

    /// Default #ED5564; user customThemeColor hex or preset pref overrides (Theme.kt).
    static var accent: Color {
        let val = UserDefaults.standard.string(forKey: PrefKey.customThemeColor) ?? ""
        return accentColor(for: val)
    }
    static let background = Color(red: 0x05 / 255, green: 0x05 / 255, blue: 0x07 / 255)
    static let surface = Color(red: 0x05 / 255, green: 0x05 / 255, blue: 0x07 / 255)
    static let surfaceContainer = Color(red: 0x0D / 255, green: 0x0D / 255, blue: 0x10 / 255)
    static let surfaceContainerHigh = Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x18 / 255)
    static let primaryContainer = Color(red: 0x22 / 255, green: 0x22 / 255, blue: 0x28 / 255)
    static let onSurfaceVariant = Color.white.opacity(0.82)
    static let outline = Color.white.opacity(0.27)

    static let floatingToolbarHeight: CGFloat = 72
    static let slimFloatingToolbarHeight: CGFloat = 64
    static let floatingToolbarHorizontalPadding: CGFloat = 16
    static let floatingToolbarBottomPadding: CGFloat = 12
    static let miniPlayerHeight: CGFloat = 64
    static let miniPlayerBottomSpacing: CGFloat = 8
    static let listItemHeight: CGFloat = 64
    static let listThumbnailSize: CGFloat = 48
    static let gridThumbnailHeight: CGFloat = 128
    static let thumbnailCornerRadius: CGFloat = 10
    static let gridThumbnailCornerRadius: CGFloat = 8
    static let playerHorizontalPadding: CGFloat = 32
}

extension Font {
    /// Type.kt PoppinsFontFamily (poppins.ttf bundled, registered in Info.plist).
    static func poppins(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        // relativeTo: Dynamic Type scaling (capped at root, see OpenTuneApp)
        .custom("Poppins", size: size, relativeTo: .body).weight(weight)
    }
}

struct OTBackground: ViewModifier {
    @ObservedObject private var player = PlayerEngine.shared
    @AppStorage(PrefKey.pureBlack) private var pureBlack = false
    @AppStorage(PrefKey.darkMode) private var darkMode = "AUTO"
    @AppStorage(PrefKey.customThemeColor) private var customThemeColor = ""
    @Environment(\.colorScheme) private var systemScheme

    private var isLight: Bool {
        darkMode == "OFF" || (darkMode == "AUTO" && systemScheme == .light)
    }

    func body(content: Content) -> some View {
        let bg = isLight ? Color(.systemBackground) : (pureBlack ? Color.black : OTTheme.background)
        content
            .background(bg)
            .scrollContentBackground(.hidden)
            .foregroundStyle(isLight ? Color.primary : Color.white)
            .tint(OTTheme.accentColor(for: customThemeColor))
            .safeAreaPadding(.bottom, player.currentSong == nil ? 96 : 176)
    }
}

extension View {
    func otBackground() -> some View { modifier(OTBackground()) }
}

/// ui/component/FloatingNavigationToolbar.kt + LiquidGlass.kt:
/// floating pill nav, 72pt, radius 24, glass blur, selected = secondaryContainer.
struct FloatingNavigationToolbar: View {
    @Binding var selectedTab: String
    @AppStorage(PrefKey.slimNavBar) private var slimNavBarPref = false
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.colorScheme) private var systemScheme
    private var slimNavBar: Bool { slimNavBarPref || verticalSizeClass == .compact }
    @AppStorage(PrefKey.pureBlack) private var pureBlack = false
    @AppStorage(PrefKey.darkMode) private var darkMode = "AUTO"
    @AppStorage(PrefKey.customThemeColor) private var customThemeColor = ""
    @AppStorage(PrefKey.enableLiquidGlass) private var liquidGlass = false
    @AppStorage("liquid_glass_nav_bar") private var liquidGlassNav = false

    private var isLight: Bool {
        darkMode == "OFF" || (darkMode == "AUTO" && systemScheme == .light)
    }
    private var accent: Color { OTTheme.accentColor(for: customThemeColor) }
    private var useGlass: Bool { liquidGlass || liquidGlassNav }

    private let tabs: [(route: String, title: String, icon: String, activeIcon: String)] = [
        ("home", "Home", "house", "house.fill"),
        ("search", "Search", "magnifyingglass", "magnifyingglass"),
        ("mood_and_genres", "Moods", "theatermasks", "theatermasks.fill"),
        ("library", "Library", "music.note.list", "music.note.list"),
    ]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(tabs, id: \.route) { tab in
                let selected = selectedTab == tab.route
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 1.0)) {
                        selectedTab = tab.route
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: selected ? tab.activeIcon : tab.icon)
                            .font(.system(size: 20))
                        if !slimNavBar {
                            Text(tab.title).font(.poppins(11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                    .foregroundStyle(selected ? accent : (isLight ? Color.secondary : OTTheme.onSurfaceVariant))
                    .frame(maxWidth: .infinity)
                    .frame(height: slimNavBar ? 48 : 56)
                    .background(
                        selected
                            ? (isLight ? accent.opacity(0.16) : (pureBlack ? Color.white.opacity(0.12) : OTTheme.primaryContainer))
                            : Color.clear
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(height: slimNavBar ? OTTheme.slimFloatingToolbarHeight : OTTheme.floatingToolbarHeight)
        .background(useGlass ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.ultraThinMaterial.opacity(0.85)))
        .background(
            isLight
                ? Color(.secondarySystemBackground).opacity(useGlass ? 0.45 : 0.88)
                : (pureBlack ? Color.black.opacity(useGlass ? 0.45 : 0.85) : OTTheme.surfaceContainer.opacity(useGlass ? 0.35 : 0.72))
        )
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(useGlass ? Color.white.opacity(0.35) : OTTheme.outline.opacity(0.5),
                        lineWidth: useGlass ? 0.8 : 0.5)
        )
        .shadow(color: .black.opacity(0.45), radius: 18, y: 6)
        .padding(.horizontal, OTTheme.floatingToolbarHorizontalPadding)
        .padding(.bottom, OTTheme.floatingToolbarBottomPadding)
    }
}

extension Color {
    /// Parses #RRGGBB / RRGGBB / #AARRGGBB; nil for palette ids like "default".
    init?(otHex: String) {
        var s = otHex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6 || s.count == 8, let v = UInt64(s, radix: 16) else { return nil }
        if s.count == 8 {
            self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
                      blue: Double(v & 0xFF) / 255, opacity: Double((v >> 24) & 0xFF) / 255)
        } else {
            self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
                      blue: Double(v & 0xFF) / 255)
        }
    }
}
