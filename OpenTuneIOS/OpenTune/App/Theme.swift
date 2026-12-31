import SwiftUI

// Mirrors ui/theme/Theme.kt + Type.kt + constants/Dimensions.kt exactly:
// DefaultThemeColor #ED5564, dark background/surface #050507,
// surfaceContainer #0D0D10, surfaceContainerHigh #141418, Poppins font,
// FloatingToolbarHeight 72, MiniPlayerHeight 64, ThumbnailCornerRadius 10,
// GridThumbnailCornerRadius 8, PlayerHorizontalPadding 32.

enum OTTheme {
    /// Default #ED5564; user customThemeColor hex pref overrides (Theme.kt).
    static var accent: Color {
        if let hex = UserDefaults.standard.string(forKey: PrefKey.customThemeColor),
           let c = Color(otHex: hex) { return c }
        return Color(red: 0xED / 255, green: 0x55 / 255, blue: 0x64 / 255)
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
    @AppStorage(PrefKey.pureBlack) private var pureBlack = false
    func body(content: Content) -> some View {
        content
            .background(pureBlack ? Color.black : OTTheme.background)
            .scrollContentBackground(.hidden)
            .foregroundStyle(.white)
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
    private var slimNavBar: Bool { slimNavBarPref || verticalSizeClass == .compact }
    @AppStorage(PrefKey.pureBlack) private var pureBlack = false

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
                    .foregroundStyle(selected ? OTTheme.accent : OTTheme.onSurfaceVariant)
                    .frame(maxWidth: .infinity)
                    .frame(height: slimNavBar ? 48 : 56)
                    .background(
                        selected
                            ? (pureBlack ? Color.white.opacity(0.12) : OTTheme.primaryContainer)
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
        .background(.ultraThinMaterial.opacity(0.85))
        .background(OTTheme.surfaceContainer.opacity(0.72))
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(OTTheme.outline.opacity(0.5), lineWidth: 0.5)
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
