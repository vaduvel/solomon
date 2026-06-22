import SwiftUI

// MARK: - Solomon Design System v3.0 — Typography (Space Grotesk)
//
// Font primar: Space Grotesk (embedded în app bundle)
// Folosim fontul oficial Google Fonts, varianta variable.
// iOS expune instanțele lui cu numele PostScript de mai jos.
//
// Fallback: .system (dacă fontul nu e disponibil)
// Hero numbers (Safe-to-Spend) folosesc SpaceGrotesk-Bold cu monospaced fallback.

// MARK: - Font helpers

private func spaceGrotesk(_ weight: SpaceGroteskWeight, size: CGFloat) -> Font {
    .custom(weight.fontName, size: size)
}

private enum SpaceGroteskWeight {
    case light, regular, medium, semibold, bold
    var fontName: String {
        switch self {
        case .light:    return "SpaceGrotesk-Light"
        case .regular:  return "SpaceGrotesk-Light_Regular"
        case .medium:   return "SpaceGrotesk-Light_Medium"
        case .semibold: return "SpaceGrotesk-Light_Medium"
        case .bold:     return "SpaceGrotesk-Light_Bold"
        }
    }
}

// MARK: - Public Font extension

public extension Font {

    // MARK: - Display / Hero (Solomon signature sizes)

    /// Hero display 56pt Bold — Wow Moment Safe-to-Spend
    static let solHeroBig: Font = spaceGrotesk(.bold, size: 56)

    /// Hero 42pt Bold — hero amounts (Safe to Spend card)
    static let solHero: Font = spaceGrotesk(.bold, size: 42)

    /// Display 32pt Bold — screen heroes
    static let solDisplay: Font = spaceGrotesk(.bold, size: 32)
    static let solDisplayLG: Font = spaceGrotesk(.bold, size: 36)
    static let solDisplayXL: Font = spaceGrotesk(.bold, size: 48)

    // MARK: - Headings

    /// H1 — 28pt Bold
    static let solH1: Font = spaceGrotesk(.bold, size: 28)
    static let solHeadingXL: Font = spaceGrotesk(.bold, size: 28)

    /// H2 — 22pt SemiBold
    static let solH2: Font = spaceGrotesk(.semibold, size: 22)
    static let solHeadingMD: Font = spaceGrotesk(.semibold, size: 22)

    /// H3 — 18pt SemiBold
    static let solH3: Font = spaceGrotesk(.semibold, size: 18)
    static let solHeadingSM: Font = spaceGrotesk(.semibold, size: 18)

    // MARK: - Body / UI

    /// Headline — 16pt SemiBold (section titles, card labels)
    static let solHeadline: Font = spaceGrotesk(.semibold, size: 16)
    static let solBodyBold: Font = spaceGrotesk(.semibold, size: 16)

    /// Body — 15pt Regular (chat text, descriptions)
    static let solBody: Font = spaceGrotesk(.regular, size: 15)
    static let solBodyLG: Font = spaceGrotesk(.regular, size: 16)
    static let solBodyMD: Font = spaceGrotesk(.regular, size: 15)
    static let solCallout: Font = spaceGrotesk(.medium, size: 15)

    /// Subheadline — 14pt Medium
    static let solSubheadline: Font = spaceGrotesk(.medium, size: 14)

    /// Caption — 12pt Regular
    static let solCaption: Font = spaceGrotesk(.regular, size: 12)
    static let solFootnote: Font = spaceGrotesk(.regular, size: 13)

    /// Micro — 11pt Light
    static let solMicro: Font = spaceGrotesk(.light, size: 11)

    // MARK: - Mono amounts (Space Grotesk cu monospacedDigit)

    /// Mono inline — 16pt Medium (sume în liste/cards)
    static let solMono: Font = spaceGrotesk(.medium, size: 16)
    static let solMonoMD: Font = spaceGrotesk(.medium, size: 16)
    static let solMonoAmount: Font = spaceGrotesk(.medium, size: 16)

    /// Mono large — 20pt SemiBold (sume în card hero)
    static let solMonoLarge: Font = spaceGrotesk(.semibold, size: 20)
    static let solMonoLG: Font = spaceGrotesk(.semibold, size: 20)

    /// Mono small — 13pt Medium
    static let solMonoSM: Font = spaceGrotesk(.medium, size: 13)
}

// MARK: - View modifier helpers

public extension View {

    /// Aplică stilul de sumă (Space Grotesk Medium + Volt)
    func solMoneyStyle(size: Font = .solMono, color: Color = .solPrimary) -> some View {
        self.font(size).foregroundStyle(color)
    }

    /// Text muted (foreground secondary)
    func solMuted() -> some View {
        self.foregroundStyle(.secondary)
    }

    /// Text muted style (alias)
    func solMutedStyle() -> some View {
        self.font(.solBody).foregroundStyle(Color.solMuted)
    }

    /// Section header style — uppercase footnote tracked
    func solSectionHeader() -> some View {
        self
            .font(.solMicro)
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .tracking(0.6)
    }
}
