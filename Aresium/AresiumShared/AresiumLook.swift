import SwiftUI

// Aresium's look tokens: SF Pro in five styles and one
// large figure; ink on ground in light, dark and Wine; steel for what leads on and what is chosen; the Month screen's
// cards. The chrome's metal is in AresiumChrome.swift. Colours are `LookColor`s: they resolve from the window's look (`EnvironmentValues.windowLook`,
// set once by `AppRoot`), so a view names the token and never a look. Hex values live in this file only. Here, not in
// the app, so the widget can use them too.

// MARK: - Type

/// The redesign's type: SF Pro, nothing bundled. Every style grows with Dynamic Type relative to the nearest text
/// style (`FaceFont`'s `@ScaledMetric`, the one way the apps scale SF Pro).
nonisolated enum AresiumType: CaseIterable, Sendable {
    /// A month's name, a page's subject: 32/600.
    case title
    /// Section heads, a page's figure: 22/600.
    case heading
    /// Rows and words: 17/500.
    case body
    /// Amounts: 17/600 with tabular digits, so a column of them lines up.
    case bodyStrong
    /// Captions and notes, nothing smaller outside Apple's bars: 15/500.
    case note
    /// The month's result, the one large figure: SF Pro Light 56.
    case figure

    var size: CGFloat {
        switch self {
        case .title: 32
        case .heading: 22
        case .body, .bodyStrong: 17
        case .note: 15
        case .figure: 56
        }
    }

    var weight: Font.Weight {
        switch self {
        case .title, .heading, .bodyStrong: .semibold
        case .body, .note: .medium
        case .figure: .light
        }
    }

    /// The text style it grows with: the nearest in size.
    var textStyle: Font.TextStyle {
        switch self {
        case .title, .figure: .largeTitle
        case .heading: .title2
        case .body, .bodyStrong: .body
        case .note: .subheadline
        }
    }

    var tabularDigits: Bool { self == .bodyStrong }

    /// The figure grows only up to here: it is large already, and the words around it keep growing.
    var largest: CGFloat? { self == .figure ? 76 : nil }

    var face: LookFace { .system(tabularDigits: tabularDigits) }
}

extension View {
    /// Sets the text in one of the redesign's type styles.
    func aresiumType(_ style: AresiumType) -> some View {
        modifier(FaceFont(face: style.face, size: style.size, weight: style.weight, relativeTo: style.textStyle,
                          maximum: style.largest))
    }
}

// MARK: - Colour

extension LookColor {
    /// One of Aresium's tokens: light, dark and Wine (the app's extra appearance).
    nonisolated init(light: UInt32, dark: UInt32, wine: UInt32) {
        self.init(light: light, dark: dark, extra: wine)
    }
}

/// The redesign's colours: ink on the wall, cool greys, no red or green; steel for links and what is chosen. The
/// chrome's metal is `ChromeStyle`'s (AresiumChrome.swift).
nonisolated enum AresiumColor {
    /// The wall every page sits on (Wine's has a glow at the top as well, `wineGlow`).
    static let ground = LookColor(light: 0xF4F5F8, dark: 0x000000, wine: 0x34060F)
    /// Wine's wall at the top of the screen, fading into `ground` (the other walls are flat).
    static let wineGlow = Color(hex: 0x4A0B18)
    /// The wall under the Month screen's buttons, as the top of the screen shows it.
    static let top = LookColor(light: 0xF4F5F8, dark: 0x000000, wine: 0x3F0815)
    /// Words, amounts, category symbols, the 1.5 pt rule that means "sum".
    static let ink = LookColor(light: 0x0A0C12, dark: 0xF2F2F7, wine: 0xFFF5F5)
    /// Secondary words: same size, weaker ink.
    static let ink2 = LookColor(light: 0x686868, dark: 0x979798, wine: 0xBAA3AA)
    /// Marks only (a menu's chevron, the average line, guides), never words.
    static let ink3 = LookColor(light: 0xACACAC, dark: 0x535353, wine: 0x88606B)
    /// A month in a list that is not the chosen one, a secondary value: cool, never neutral (neutral reads brown).
    static let muted = LookColor(light: Color(hex: 0x858C97), dark: Color(hex: 0x7D8592),
                                 extra: Color(hex: 0xFFD6DA, opacity: 0.6))
    /// The running month in a list, quiet hints: dimmer than `muted`.
    static let dim = LookColor(light: Color(hex: 0xA9AFB8), dark: Color(hex: 0x5A616C),
                               extra: Color(hex: 0xFFD6DA, opacity: 0.38))
    /// The line under the big number (the month's name).
    static let label = LookColor(light: Color(hex: 0x525A69), dark: Color(hex: 0xEBEBF5, opacity: 0.62),
                                 extra: Color(hex: 0xFFECEE, opacity: 0.72))
    /// A quiet link beside a section's head ("Overview ›").
    static let link = LookColor(light: Color(hex: 0x6B7380), dark: Color(hex: 0xEBEBF5, opacity: 0.6),
                                extra: Color(hex: 0xFFD6DA, opacity: 0.62))
    /// A row that leads on at the end of a list ("All months ›").
    static let more = LookColor(light: Color(hex: 0x6B7380), dark: Color(hex: 0x9AA1AD),
                                extra: Color(hex: 0xFFD6DA, opacity: 0.62))
    /// A row's chevron: a mark only.
    static let chevron = LookColor(light: Color(hex: 0x0F1628, opacity: 0.35), dark: Color(hex: 0xEBEBF5, opacity: 0.45),
                                   extra: Color(hex: 0xFFD6DA, opacity: 0.45))
    /// The chevron at the end of a list row that opens a page (a category on a month's page): quieter than a card's.
    static let rowChevron = LookColor(light: Color(hex: 0x0F1628, opacity: 0.35), dark: Color(hex: 0xEBEBF5, opacity: 0.3),
                                      extra: Color(hex: 0xFFD6DA, opacity: 0.45))
    /// A side of a month's page that is not the chosen one (Income | Expenses): its name and its total.
    static let side = LookColor(light: Color(hex: 0x8A919C), dark: Color(hex: 0x7D8592),
                                extra: Color(hex: 0xFFD6DA, opacity: 0.6))
    /// The hairline under the two sides of a month's page.
    static let sideTrack = LookColor(light: Color(hex: 0x0F1628, opacity: 0.14), dark: Color(hex: 0xFFFFFF, opacity: 0.18),
                                     extra: Color(hex: 0xFFD2D8, opacity: 0.2))
    /// The hairline round History's Expenses | Income.
    static let segmentEdge = LookColor(light: Color(hex: 0x0F1628, opacity: 0.1), dark: Color(hex: 0xFFFFFF, opacity: 0.12),
                                       extra: Color(hex: 0xFFD2D8, opacity: 0.16))
    /// The hairline between the rows of a plain list (the accounts).
    static let rowLine = LookColor(light: Color(hex: 0x0F1628, opacity: 0.08), dark: Color(hex: 0xFFFFFF, opacity: 0.09),
                                   extra: Color(hex: 0xFFD2D8, opacity: 0.12))
    /// A panel you act on as a unit (search field, a Settings group), a pressed row on the ground.
    static let fill = LookColor(light: 0xFFFFFF, dark: 0x1D1D1D, wine: 0x4A1220)
    /// A row while it is pressed inside a panel (a Settings group): a step past the panel's fill, so the press shows
    /// there too.
    static let press = LookColor(light: 0xE6E8ED, dark: 0x2F2F2F, wine: 0x5C1E2D)
    /// A line between things where space alone does not part them.
    static let line = LookColor(light: 0xE1E4E9, dark: 0x2C2C2C, wine: 0x5A2633)
    /// Steel: links, the tab and what is chosen. Wine's is a cool light silver, so it stays steel on the wine ground,
    /// apart from the warm second ink.
    static let steel = LookColor(light: 0x5B636E, dark: 0xC5CAD1, wine: 0xD4D8DE)
    /// The Month screen's two cards (Income, Expenses): their depth, lit from the top left.
    static let card = AresiumCard(
        top: LookColor(light: 0xFFFFFF, dark: 0x1E2025, wine: 0x45101C),
        bottom: LookColor(light: 0xFFFFFF, dark: 0x0C0D10, wine: 0x2A050D),
        sheen: LookColor(light: Color(hex: 0xFFFFFF, opacity: 0), dark: Color(hex: 0xFFFFFF, opacity: 0.07),
                         extra: Color(hex: 0xFFD2D8, opacity: 0.08)),
        edge: LookColor(light: Color(hex: 0x0F1628, opacity: 0.06), dark: Color(hex: 0xFFFFFF, opacity: 0.16),
                        extra: Color(hex: 0xFFD2D8, opacity: 0.24)),
        topEdge: LookColor(light: Color(hex: 0xFFFFFF, opacity: 0), dark: Color(hex: 0xFFFFFF, opacity: 0.14),
                           extra: Color(hex: 0xFFD2D8, opacity: 0.16)),
        bottomEdge: LookColor(light: Color(hex: 0x000000, opacity: 0), dark: Color(hex: 0x000000, opacity: 0.6),
                              extra: Color(hex: 0x140005, opacity: 0.6)),
        shadow: LookColor(light: Color(hex: 0x0F1628, opacity: 0.07), dark: Color(hex: 0x000000, opacity: 0.55),
                          extra: Color(hex: 0x140005, opacity: 0.5)),
        label: LookColor(light: Color(hex: 0x3B4250), dark: Color(hex: 0xEBEBF5, opacity: 0.86),
                         extra: Color(hex: 0xFFECEE, opacity: 0.86)))
}

/// A card's colours: its fill from top to bottom with a faint sheen from the top left, its edge, the light along its top
/// and the dark along its bottom inside it, its shadow and its label.
nonisolated struct AresiumCard: Hashable, Sendable {
    let top: LookColor
    let bottom: LookColor
    let sheen: LookColor
    let edge: LookColor
    let topEdge: LookColor
    let bottomEdge: LookColor
    let shadow: LookColor
    let label: LookColor
}
