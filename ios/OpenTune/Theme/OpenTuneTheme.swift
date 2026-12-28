import SwiftUI

struct OpenTunePalette {
    let background: Color
    let surface: Color
    let surfaceElevated: Color
    let primaryAccent: Color
    let textPrimary: Color
    let textSecondary: Color
    let border: Color
    let glassAlpha: Double
    let isDark: Bool
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

enum ThemeResolver {
    static let defaultAccent = Color(hex: 0xED5564)

    static func palette(style: UiDesignStyle, mode: AppThemeMode, systemScheme: ColorScheme) -> OpenTunePalette {
        let isDark: Bool = {
            switch mode {
            case .dark, .amoled: return true
            case .light: return false
            case .system: return systemScheme == .dark
            }
        }()

        let accent: Color = {
            switch style {
            case .default: return Color(hex: 0xED5564)
            case .liquidGlass: return Color(hex: 0x5AC8FA)
            case .hairline: return isDark ? Color(hex: 0xFFFFFF) : Color(hex: 0x111111)
            case .spectral: return Color(hex: 0xA855F7)
            case .impeccable: return Color(hex: 0xF97316)
            case .bitchord: return Color(hex: 0xFF4D6D)
            case .studio: return Color(hex: 0x3B82F6)
            }
        }()

        if !isDark {
            let bg = style == .studio ? Color(hex: 0xF6F7FB) : Color(hex: 0xFAFAFA)
            let surface = Color.white
            let elevated = Color(hex: 0xF0F1F5)
            return OpenTunePalette(
                background: bg,
                surface: surface,
                surfaceElevated: elevated,
                primaryAccent: accent,
                textPrimary: Color(hex: 0x111111),
                textSecondary: Color(hex: 0x6B7280),
                border: Color.black.opacity(style == .hairline ? 0.14 : 0.08),
                glassAlpha: 0.85,
                isDark: false
            )
        }

        let isPureBlack = (mode == .amoled || style == .studio || style == .bitchord)
        let bg = isPureBlack ? Color(hex: 0x070708) : Color(hex: 0x101014)
        let surface = isPureBlack ? Color(hex: 0x121215) : Color(hex: 0x18181D)
        let elevated = isPureBlack ? Color(hex: 0x1C1C21) : Color(hex: 0x22222A)

        return OpenTunePalette(
            background: bg,
            surface: surface,
            surfaceElevated: elevated,
            primaryAccent: accent,
            textPrimary: Color.white,
            textSecondary: Color.white.opacity(0.65),
            border: Color.white.opacity(style == .hairline ? 0.16 : 0.09),
            glassAlpha: style == .liquidGlass ? 0.72 : 0.82,
            isDark: true
        )
    }
}

struct FrostedCardModifier: ViewModifier {
    let palette: OpenTunePalette
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(palette.surface.opacity(palette.glassAlpha))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        palette.isDark ? Color.white.opacity(0.20) : Color.black.opacity(0.08),
                                        palette.isDark ? Color.white.opacity(0.04) : Color.black.opacity(0.03)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
            )
    }
}

extension View {
    func frostedCard(_ palette: OpenTunePalette, cornerRadius: CGFloat = 16) -> some View {
        modifier(FrostedCardModifier(palette: palette, cornerRadius: cornerRadius))
    }
}
