import SwiftUI

enum AppearanceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case automatic
    case light
    case dark
    case glass

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        case .glass: "Glass"
        }
    }

    var description: String {
        switch self {
        case .automatic: "Follows macOS light and dark appearance"
        case .light: "Opaque light panel (#F6F6F7)"
        case .dark: "Opaque graphite panel (#1F1F22)"
        case .glass: "Translucent material with adaptive contrast"
        }
    }
}

enum ResolvedAppearance: Equatable, Sendable {
    case light
    case dark
    case glass

    static func resolve(
        mode: AppearanceMode,
        systemColorScheme: ColorScheme,
        reduceTransparency: Bool
    ) -> ResolvedAppearance {
        switch mode {
        case .automatic:
            return systemColorScheme == .dark ? .dark : .light
        case .light:
            return .light
        case .dark:
            return .dark
        case .glass:
            return reduceTransparency ? .dark : .glass
        }
    }
}

struct PillStyle: Sendable {
    let text: Color
    let background: Color
    let border: Color
}

struct ThemePalette: Sendable {
    let resolved: ResolvedAppearance
    let increaseContrast: Bool

    var preferredColorScheme: ColorScheme {
        switch resolved {
        case .light: .light
        case .dark, .glass: .dark
        }
    }

    var opaqueBackground: Color {
        switch resolved {
        case .light:
            Color(red: 0xF6 / 255.0, green: 0xF6 / 255.0, blue: 0xF7 / 255.0)
        case .dark:
            Color(red: 0x1F / 255.0, green: 0x1F / 255.0, blue: 0x22 / 255.0)
        case .glass:
            Color.clear
        }
    }

    var glassTintOpacity: Double {
        increaseContrast ? 0.44 : 0.28
    }

    var primaryText: Color {
        switch resolved {
        case .light:
            Color(red: 0x14 / 255.0, green: 0x14 / 255.0, blue: 0x16 / 255.0)
        case .dark:
            Color(red: 0xF5 / 255.0, green: 0xF5 / 255.0, blue: 0xF7 / 255.0)
        case .glass:
            Color.white
        }
    }

    var secondaryText: Color {
        switch resolved {
        case .light:
            Color(red: 0x5A / 255.0, green: 0x5A / 255.0, blue: 0x62 / 255.0)
        case .dark:
            Color(red: 0xA1 / 255.0, green: 0xA1 / 255.0, blue: 0xAA / 255.0)
        case .glass:
            Color.white.opacity(increaseContrast ? 0.88 : 0.74)
        }
    }

    var tertiaryText: Color {
        switch resolved {
        case .light:
            Color(red: 0x76 / 255.0, green: 0x76 / 255.0, blue: 0x80 / 255.0)
        case .dark:
            Color(red: 0x7E / 255.0, green: 0x7E / 255.0, blue: 0x88 / 255.0)
        case .glass:
            Color.white.opacity(increaseContrast ? 0.78 : 0.60)
        }
    }

    var divider: Color {
        switch resolved {
        case .light:
            Color.black.opacity(0.08)
        case .dark:
            Color.white.opacity(0.08)
        case .glass:
            Color.white.opacity(0.14)
        }
    }

    var rowHoverBackground: Color {
        switch resolved {
        case .light:
            Color.black.opacity(0.045)
        case .dark:
            Color.white.opacity(0.06)
        case .glass:
            Color.white.opacity(0.11)
        }
    }

    var bannerBackground: Color {
        switch resolved {
        case .light:
            Color.black.opacity(0.04)
        case .dark:
            Color.white.opacity(0.06)
        case .glass:
            Color.black.opacity(0.24)
        }
    }

    func pillStyle(for safety: SafetyClass) -> PillStyle {
        switch resolved {
        case .light:
            switch safety {
            case .safe:
                return PillStyle(
                    text: Color(red: 0.09, green: 0.48, blue: 0.21),
                    background: Color(red: 0.16, green: 0.68, blue: 0.32).opacity(0.14),
                    border: Color(red: 0.16, green: 0.68, blue: 0.32).opacity(0.24)
                )
            case .review:
                return PillStyle(
                    text: Color(red: 0.04, green: 0.36, blue: 0.82),
                    background: Color(red: 0.08, green: 0.46, blue: 0.96).opacity(0.13),
                    border: Color(red: 0.08, green: 0.46, blue: 0.96).opacity(0.22)
                )
            case .unpushed:
                return PillStyle(
                    text: Color(red: 0.58, green: 0.36, blue: 0.00),
                    background: Color(red: 0.95, green: 0.69, blue: 0.05).opacity(0.18),
                    border: Color(red: 0.84, green: 0.56, blue: 0.00).opacity(0.26)
                )
            case .dirtyLocked:
                return PillStyle(
                    text: Color(red: 0.74, green: 0.11, blue: 0.14),
                    background: Color(red: 0.90, green: 0.18, blue: 0.20).opacity(0.13),
                    border: Color(red: 0.90, green: 0.18, blue: 0.20).opacity(0.24)
                )
            }

        case .dark:
            switch safety {
            case .safe:
                return PillStyle(
                    text: Color(red: 0.42, green: 0.88, blue: 0.54),
                    background: Color(red: 0.18, green: 0.76, blue: 0.36).opacity(0.19),
                    border: Color(red: 0.32, green: 0.84, blue: 0.46).opacity(0.28)
                )
            case .review:
                return PillStyle(
                    text: Color(red: 0.48, green: 0.76, blue: 1.00),
                    background: Color(red: 0.20, green: 0.55, blue: 1.00).opacity(0.20),
                    border: Color(red: 0.36, green: 0.68, blue: 1.00).opacity(0.28)
                )
            case .unpushed:
                return PillStyle(
                    text: Color(red: 1.00, green: 0.84, blue: 0.34),
                    background: Color(red: 0.98, green: 0.74, blue: 0.10).opacity(0.18),
                    border: Color(red: 1.00, green: 0.80, blue: 0.22).opacity(0.28)
                )
            case .dirtyLocked:
                return PillStyle(
                    text: Color(red: 1.00, green: 0.52, blue: 0.52),
                    background: Color(red: 0.96, green: 0.26, blue: 0.26).opacity(0.20),
                    border: Color(red: 1.00, green: 0.40, blue: 0.40).opacity(0.30)
                )
            }

        case .glass:
            switch safety {
            case .safe:
                return PillStyle(
                    text: Color(red: 0.58, green: 0.96, blue: 0.68),
                    background: Color(red: 0.12, green: 0.66, blue: 0.28).opacity(0.34),
                    border: Color(red: 0.46, green: 0.90, blue: 0.58).opacity(0.42)
                )
            case .review:
                return PillStyle(
                    text: Color(red: 0.66, green: 0.86, blue: 1.00),
                    background: Color(red: 0.14, green: 0.48, blue: 0.96).opacity(0.34),
                    border: Color(red: 0.52, green: 0.78, blue: 1.00).opacity(0.42)
                )
            case .unpushed:
                return PillStyle(
                    text: Color(red: 1.00, green: 0.90, blue: 0.48),
                    background: Color(red: 0.88, green: 0.62, blue: 0.04).opacity(0.34),
                    border: Color(red: 1.00, green: 0.84, blue: 0.32).opacity(0.42)
                )
            case .dirtyLocked:
                return PillStyle(
                    text: Color(red: 1.00, green: 0.66, blue: 0.66),
                    background: Color(red: 0.88, green: 0.18, blue: 0.20).opacity(0.36),
                    border: Color(red: 1.00, green: 0.50, blue: 0.50).opacity(0.44)
                )
            }
        }
    }
}
