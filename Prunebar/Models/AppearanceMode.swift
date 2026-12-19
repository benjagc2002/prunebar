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
        case .light: "Light panel (#F6F6F7) with the same ring language"
        case .dark: "Pure black panel (#000) with neon rings"
        case .glass: "Black-tinted translucent material with neon rings"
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

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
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

    var isLight: Bool { resolved == .light }

    var opaqueBackground: Color {
        switch resolved {
        case .light: Color(hex: 0xF6F6F7)
        case .dark: Color(hex: 0x000000)
        case .glass: Color.clear
        }
    }

    var glassTintOpacity: Double {
        increaseContrast ? 0.72 : 0.58
    }

    /// Neon accent for a safety class. Light mode uses deeper variants so they stay legible on #F6F6F7.
    func accent(for safety: SafetyClass) -> Color {
        switch (safety, isLight) {
        case (.safe, false): Color(hex: 0x2BE37A)
        case (.review, false): Color(hex: 0xFFD60A)
        case (.unpushed, false): Color(hex: 0x5AC8FA)
        case (.dirtyLocked, false): Color(hex: 0x8E8E93)
        case (.safe, true): Color(hex: 0x12B85C)
        case (.review, true): Color(hex: 0xE0A400)
        case (.unpushed, true): Color(hex: 0x1C9BE0)
        case (.dirtyLocked, true): Color(hex: 0x8A8A90)
        }
    }

    /// Brand green used for the prune button and the freed ring (same in every mode).
    var neonGreen: Color { Color(hex: 0x2BE37A) }

    /// Unfilled part of a ring.
    var ringTrack: Color {
        switch resolved {
        case .light: Color.black.opacity(0.09)
        case .dark: Color(hex: 0x262626)
        case .glass: Color.white.opacity(0.14)
        }
    }

    /// Background of legend chips and inset cards.
    var cardBackground: Color {
        switch resolved {
        case .light: Color.white
        case .dark: Color(hex: 0x111111)
        case .glass: Color.white.opacity(0.08)
        }
    }

    var primaryText: Color {
        switch resolved {
        case .light: Color(hex: 0x141416)
        case .dark, .glass: Color.white
        }
    }

    var secondaryText: Color {
        switch resolved {
        case .light: Color(hex: 0x5A5A62)
        case .dark: Color(hex: 0xA1A1AA)
        case .glass: Color.white.opacity(increaseContrast ? 0.88 : 0.74)
        }
    }

    var tertiaryText: Color {
        switch resolved {
        case .light: Color(hex: 0x76767E)
        case .dark: Color(hex: 0x7E7E88)
        case .glass: Color.white.opacity(increaseContrast ? 0.78 : 0.60)
        }
    }

    var divider: Color {
        switch resolved {
        case .light: Color.black.opacity(0.08)
        case .dark: Color.white.opacity(0.10)
        case .glass: Color.white.opacity(0.14)
        }
    }

    /// Thin separator between list rows (~6% ink).
    var hairline: Color {
        switch resolved {
        case .light: Color.black.opacity(0.06)
        case .dark, .glass: Color.white.opacity(0.06)
        }
    }

    var rowHoverBackground: Color {
        switch resolved {
        case .light: Color.black.opacity(0.045)
        case .dark: Color.white.opacity(0.07)
        case .glass: Color.white.opacity(0.11)
        }
    }

    var bannerBackground: Color {
        switch resolved {
        case .light: Color.black.opacity(0.04)
        case .dark: Color(hex: 0x141414)
        case .glass: Color.black.opacity(0.24)
        }
    }

    func pillStyle(for safety: SafetyClass) -> PillStyle {
        let accent = accent(for: safety)
        return PillStyle(
            text: accent,
            background: accent.opacity(isLight ? 0.14 : 0.18),
            border: accent.opacity(isLight ? 0.30 : 0.34)
        )
    }
}
