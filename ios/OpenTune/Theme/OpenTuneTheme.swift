import SwiftUI
import UIKit

struct OpenTunePalette {
    let background: Color
    let surface: Color
    let surfaceElevated: Color
    let primaryAccent: Color
    let textPrimary: Color
    let textSecondary: Color
    let border: Color
    let glassAlpha: Double
    let cornerRadius: CGFloat
    let isDark: Bool
    let isLiquidGlass: Bool
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    init?(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let val = UInt32(cleaned, radix: 16) else { return nil }
        self.init(hex: val)
    }
}

enum ThemeResolver {
    static let defaultAccent = Color(hex: 0xED5564)

    static func extractDominantColor(from image: UIImage) -> Color? {
        guard let cg = image.cgImage else { return nil }
        let w = 16, h = 16
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var raw = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(
            data: &raw,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        var rSum = 0.0, gSum = 0.0, bSum = 0.0, count = 0.0
        for i in stride(from: 0, to: raw.count, by: 4) {
            let r = Double(raw[i]) / 255.0
            let g = Double(raw[i + 1]) / 255.0
            let b = Double(raw[i + 2]) / 255.0
            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            if maxC > 0.15 && sat > 0.18 {
                rSum += r; gSum += g; bSum += b; count += 1
            }
        }
        guard count > 0 else { return nil }
        return Color(.sRGB, red: min(1, (rSum / count) * 1.15), green: min(1, (gSum / count) * 1.15), blue: min(1, (bSum / count) * 1.15), opacity: 1.0)
    }

    static func palette(
        style: UiDesignStyle,
        mode: AppThemeMode,
        systemScheme: ColorScheme,
        dynamicColor: Color? = nil,
        useDynamicTheme: Bool = false,
        customSeedHex: String = "#ED5564",
        cornerRadius: Double = 16,
        disableBlur: Bool = false
    ) -> OpenTunePalette {
        let isDark: Bool = {
            switch mode {
            case .dark, .amoled: return true
            case .light: return false
            case .system: return systemScheme == .dark
            }
        }()

        let baseAccent: Color = {
            if useDynamicTheme, let dynamicColor { return dynamicColor }
            if let custom = Color(hexString: customSeedHex), customSeedHex.uppercased() != "#ED5564" {
                return custom
            }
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

        let radius = CGFloat(style == .hairline ? min(cornerRadius, 8) : cornerRadius)

        if !isDark {
            let bg = style == .studio ? Color(hex: 0xF6F7FB) : Color(hex: 0xFAFAFA)
            return OpenTunePalette(
                background: bg,
                surface: Color.white,
                surfaceElevated: Color(hex: 0xF0F1F5),
                primaryAccent: baseAccent,
                textPrimary: Color(hex: 0x111111),
                textSecondary: Color(hex: 0x6B7280),
                border: Color.black.opacity(style == .hairline ? 0.14 : 0.08),
                glassAlpha: disableBlur ? 1.0 : 0.85,
                cornerRadius: radius,
                isDark: false,
                isLiquidGlass: style == .liquidGlass
            )
        }

        let isPureBlack = (mode == .amoled || style == .studio || style == .bitchord)
        return OpenTunePalette(
            background: isPureBlack ? Color(hex: 0x070708) : Color(hex: 0x101014),
            surface: isPureBlack ? Color(hex: 0x121215) : Color(hex: 0x18181D),
            surfaceElevated: isPureBlack ? Color(hex: 0x1C1C21) : Color(hex: 0x22222A),
            primaryAccent: baseAccent,
            textPrimary: Color.white,
            textSecondary: Color.white.opacity(0.65),
            border: Color.white.opacity(style == .hairline ? 0.16 : 0.09),
            glassAlpha: disableBlur ? 0.96 : (style == .liquidGlass ? 0.38 : 0.82),
            cornerRadius: radius,
            isDark: true,
            isLiquidGlass: style == .liquidGlass
        )
    }
}

struct FrostedCardModifier: ViewModifier {
    let palette: OpenTunePalette
    let cornerRadius: CGFloat?

    func body(content: Content) -> some View {
        let r = cornerRadius ?? palette.cornerRadius
        content
            .background {
                if palette.isLiquidGlass {
                    RoundedRectangle(cornerRadius: r, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay(
                            RoundedRectangle(cornerRadius: r, style: .continuous)
                                .fill(palette.surface.opacity(0.28))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: r, style: .continuous)
                                .stroke(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(palette.isDark ? 0.42 : 0.65),
                                            Color.white.opacity(0.08)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1.1
                                )
                        )
                } else {
                    RoundedRectangle(cornerRadius: r, style: .continuous)
                        .fill(palette.surface.opacity(palette.glassAlpha))
                        .overlay(
                            RoundedRectangle(cornerRadius: r, style: .continuous)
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
                }
            }
    }
}

extension View {
    func frostedCard(_ palette: OpenTunePalette, cornerRadius: CGFloat? = nil) -> some View {
        modifier(FrostedCardModifier(palette: palette, cornerRadius: cornerRadius))
    }
}
