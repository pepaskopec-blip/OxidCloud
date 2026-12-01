import SwiftUI

public struct OxidPalette: Sendable {
    public let accent: Color
    public let accentSecondary: Color
    public let canvas: Color
    public let surface: Color
    public let surfaceElevated: Color
    public let border: Color
    public let textPrimary: Color
    public let textSecondary: Color
    public let textMuted: Color

    public var accentGradient: LinearGradient {
        LinearGradient(
            colors: [accent, accentSecondary],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static func forTheme(_ id: OxidThemeID) -> OxidPalette {
        switch id {
        case .oxidAmber:
            return OxidPalette(
                accent: Color(hex: "#FF6B2B"),
                accentSecondary: Color(hex: "#FFB14A"),
                canvas: Color(hex: "#0D0C0B"),
                surface: Color(hex: "#161413"),
                surfaceElevated: Color(hex: "#1F1C1A"),
                border: Color.white.opacity(0.08),
                textPrimary: Color(hex: "#F7F4F0"),
                textSecondary: Color(hex: "#B5ACA4"),
                textMuted: Color(hex: "#78706A")
            )
        case .obsidianCopper:
            return OxidPalette(
                accent: Color(hex: "#E07A5F"),
                accentSecondary: Color(hex: "#F2CC8F"),
                canvas: Color(hex: "#0A0B0D"),
                surface: Color(hex: "#131518"),
                surfaceElevated: Color(hex: "#1C1F24"),
                border: Color.white.opacity(0.08),
                textPrimary: Color(hex: "#F4F5F7"),
                textSecondary: Color(hex: "#A8B0BC"),
                textMuted: Color(hex: "#6B7280")
            )
        case .soundCloudClassic:
            return OxidPalette(
                accent: Color(hex: "#FF5500"),
                accentSecondary: Color(hex: "#FF8800"),
                canvas: Color(hex: "#111111"),
                surface: Color(hex: "#191919"),
                surfaceElevated: Color(hex: "#232323"),
                border: Color.white.opacity(0.09),
                textPrimary: Color.white,
                textSecondary: Color(hex: "#B3B3B3"),
                textMuted: Color(hex: "#757575")
            )
        case .crimsonNeon:
            return OxidPalette(
                accent: Color(hex: "#FF2E55"),
                accentSecondary: Color(hex: "#FF6B8B"),
                canvas: Color(hex: "#0D090C"),
                surface: Color(hex: "#171115"),
                surfaceElevated: Color(hex: "#231920"),
                border: Color.white.opacity(0.09),
                textPrimary: Color(hex: "#FFF5F7"),
                textSecondary: Color(hex: "#C5A8B3"),
                textMuted: Color(hex: "#846772")
            )
        case .midnightCobalt:
            return OxidPalette(
                accent: Color(hex: "#3B82F6"),
                accentSecondary: Color(hex: "#38BDF8"),
                canvas: Color(hex: "#090D16"),
                surface: Color(hex: "#111827"),
                surfaceElevated: Color(hex: "#1B253B"),
                border: Color.white.opacity(0.09),
                textPrimary: Color(hex: "#F1F5F9"),
                textSecondary: Color(hex: "#94A3B8"),
                textMuted: Color(hex: "#64748B")
            )
        case .amethystNight:
            return OxidPalette(
                accent: Color(hex: "#A855F7"),
                accentSecondary: Color(hex: "#E879F9"),
                canvas: Color(hex: "#0B0914"),
                surface: Color(hex: "#141024"),
                surfaceElevated: Color(hex: "#1E1836"),
                border: Color.white.opacity(0.09),
                textPrimary: Color(hex: "#F5F3FF"),
                textSecondary: Color(hex: "#B6A8D4"),
                textMuted: Color(hex: "#786999")
            )
        case .emeraldStudio:
            return OxidPalette(
                accent: Color(hex: "#10B981"),
                accentSecondary: Color(hex: "#34D399"),
                canvas: Color(hex: "#09100E"),
                surface: Color(hex: "#101A17"),
                surfaceElevated: Color(hex: "#182622"),
                border: Color.white.opacity(0.08),
                textPrimary: Color(hex: "#ECFDF5"),
                textSecondary: Color(hex: "#94B8AC"),
                textMuted: Color(hex: "#5F7E74")
            )
        case .arcticGraphite:
            return OxidPalette(
                accent: Color(hex: "#06B6D4"),
                accentSecondary: Color(hex: "#67E8F9"),
                canvas: Color(hex: "#0E1113"),
                surface: Color(hex: "#161B1E"),
                surfaceElevated: Color(hex: "#20272C"),
                border: Color.white.opacity(0.09),
                textPrimary: Color(hex: "#F0F9FF"),
                textSecondary: Color(hex: "#9CAAB3"),
                textMuted: Color(hex: "#68767F")
            )
        }
    }
}

public extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (255, 107, 43)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}

// MARK: - Animated Equalizer Indicator

public struct PlayingBarsView: View {
    public let color: Color
    public let isAnimating: Bool

    public init(color: Color, isAnimating: Bool) {
        self.color = color
        self.isAnimating = isAnimating
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: !isAnimating)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<3, id: \.self) { idx in
                    let phase = t * 5.2 + Double(idx) * 1.4
                    let ratio = isAnimating ? (0.3 + 0.7 * abs(sin(phase))) : 0.28
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(color)
                        .frame(width: 3, height: max(4, 14 * ratio))
                }
            }
            .frame(width: 14, height: 14, alignment: .bottom)
        }
    }
}

// MARK: - Pill Button Style

public struct OxidPrimaryButtonStyle: ButtonStyle {
    public let palette: OxidPalette

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(palette.accentGradient)
                    .shadow(color: palette.accent.opacity(0.35), radius: 10, y: 4)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public struct OxidSecondaryButtonStyle: ButtonStyle {
    public let palette: OxidPalette

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(palette.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(palette.surfaceElevated)
                    .overlay(Capsule().stroke(palette.border, lineWidth: 1))
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
