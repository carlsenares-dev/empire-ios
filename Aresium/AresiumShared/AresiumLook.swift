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

// MARK: - Symbols and small labels

extension View {
    /// A symbol or a small label in SF Pro (a chevron, a header button's word, a graph's label): `size` points at the
    /// default text size, growing as the text style nearest that size does, up to `cap` times `size`, so it keeps
    /// pace with the rows around it without outgrowing the room it marks.
    func scaledFont(_ size: CGFloat, weight: Font.Weight = .regular, cap: CGFloat = 1.5,
                    tabularDigits: Bool = false) -> some View {
        modifier(FaceFont(face: .system(tabularDigits: tabularDigits), size: size, weight: weight,
                          relativeTo: Font.TextStyle.nearest(to: size), maximum: (size * cap).rounded()))
    }
}

extension Font.TextStyle {
    /// The text style whose default size is nearest to `size`.
    static func nearest(to size: CGFloat) -> Font.TextStyle {
        switch size {
        case ..<11.5: .caption2
        case ..<12.5: .caption
        case ..<14: .footnote
        case ..<15.5: .subheadline
        case ..<16.5: .callout
        case ..<18.5: .body
        case ..<21: .title3
        case ..<25: .title2
        case ..<31: .title
        default: .largeTitle
        }
    }
}

// MARK: - Corners

/// The look's four corner radii; every rounded shape takes one of them.
nonisolated enum AresiumRadius {
    /// A thin line's ends (the tab's line under its words).
    static let line: CGFloat = 2
    /// Small marks: a swatch, a chip, a field's box, the graph's reading.
    static let small: CGFloat = 8
    /// Buttons, boxes and keys inside a page, and a row's shape while pressed or lifted.
    static let medium: CGFloat = 12
    /// Cards and panels.
    static let large: CGFloat = 18
}

// MARK: - Colour

extension LookColor {
    /// One of Aresium's tokens: light, dark and Wine (the app's extra appearance).
    nonisolated init(light: UInt32, dark: UInt32, wine: UInt32) {
        self.init(light: light, dark: dark, extra: wine)
    }

    /// One of Aresium's tokens with a stronger shade of each look for Increase Contrast (Settings → Accessibility →
    /// Display & Text Size), as `colorSchemeContrast` reports it.
    nonisolated init(light: UInt32, dark: UInt32, wine: UInt32, increased: (light: UInt32, dark: UInt32, wine: UInt32)) {
        self.init(light: Color(hex: light), dark: Color(hex: dark), wine: Color(hex: wine),
                  increased: (Color(hex: increased.light), Color(hex: increased.dark), Color(hex: increased.wine)))
    }

    /// The same from colours that may be see-through.
    nonisolated init(light: Color, dark: Color, wine: Color, increased: (light: Color, dark: Color, wine: Color)) {
        self.init(light: Color(normal: light, increased: increased.light),
                  dark: Color(normal: dark, increased: increased.dark),
                  extra: Color(normal: wine, increased: increased.wine))
    }
}

extension Color {
    /// `normal`, or `increased` while Increase Contrast is on.
    nonisolated init(normal: Color, increased: Color) {
        self.init(uiColor: UIColor { @Sendable traits in
            UIColor(traits.accessibilityContrast == .high ? increased : normal).resolvedColor(with: traits)
        })
    }
}

/// The redesign's colours: ink on the wall, cool greys, no red or green; steel for links and what is chosen. The
/// chrome's metal is `ChromeStyle`'s (AresiumChrome.swift). Every grey for words reads at 4.5:1 or more on the wall,
/// a panel and a card of each look, and at 7:1 or more under Increase Contrast; marks get a stronger shade there too.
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
    /// The months in a month list that are not the chosen one.
    static let ink2 = LookColor(light: 0x686868, dark: 0x979798, wine: 0xBAA3AA,
                                increased: (0x525252, 0xABABAC, 0xD0BFC4))
    /// Marks only (a menu's chevron, the average line, guides), never words.
    static let ink3 = LookColor(light: 0xACACAC, dark: 0x535353, wine: 0x88606B,
                                increased: (0x6E6E6E, 0x8A8A8A, 0xA88590))
    /// A secondary value: cool, never neutral (neutral reads brown).
    static let muted = LookColor(light: Color(hex: 0x646B77), dark: Color(hex: 0x868E9A),
                                 wine: Color(hex: 0xFFD6DA, opacity: 0.6), increased: strongerGrey)
    /// Quiet hints, a button that cannot be used yet: a step dimmer than `muted`, still read as words.
    static let dim = LookColor(light: Color(hex: 0x69707C), dark: Color(hex: 0x828993),
                               wine: Color(hex: 0xFFD6DA, opacity: 0.58), increased: strongerGrey)
    /// The line under the big number (the month's name).
    static let label = LookColor(light: Color(hex: 0x525A69), dark: Color(hex: 0xEBEBF5, opacity: 0.62),
                                 wine: Color(hex: 0xFFECEE, opacity: 0.72),
                                 increased: (Color(hex: 0x474F5D), Color(hex: 0xEBEBF5, opacity: 0.72),
                                             Color(hex: 0xFFECEE, opacity: 0.8)))
    /// A quiet link beside a section's head ("Overview ›").
    static let link = LookColor(light: Color(hex: 0x646B77), dark: Color(hex: 0xEBEBF5, opacity: 0.6),
                                wine: Color(hex: 0xFFD6DA, opacity: 0.62),
                                increased: (Color(hex: 0x4D535E), Color(hex: 0xEBEBF5, opacity: 0.72),
                                            Color(hex: 0xFFD6DA, opacity: 0.78)))
    /// A quiet link that leads on from a page ("All payments ›").
    static let more = LookColor(light: Color(hex: 0x646B77), dark: Color(hex: 0x9AA1AD),
                                wine: Color(hex: 0xFFD6DA, opacity: 0.62), increased: strongerGrey)
    /// A row's chevron: a mark only.
    static let chevron = LookColor(light: Color(hex: 0x0F1628, opacity: 0.35), dark: Color(hex: 0xEBEBF5, opacity: 0.45),
                                   wine: Color(hex: 0xFFD6DA, opacity: 0.45), increased: strongerMark)
    /// The chevron at the end of a list row that opens a page (a category on a month's page): quieter than a card's.
    static let rowChevron = LookColor(light: Color(hex: 0x0F1628, opacity: 0.35), dark: Color(hex: 0xEBEBF5, opacity: 0.3),
                                      wine: Color(hex: 0xFFD6DA, opacity: 0.45), increased: strongerMark)
    /// A side of a month's page that is not the chosen one (Income | Expenses): its name and its total.
    static let side = LookColor(light: Color(hex: 0x646B77), dark: Color(hex: 0x868E9A),
                                wine: Color(hex: 0xFFD6DA, opacity: 0.6), increased: strongerGrey)
    /// The cool greys' shade under Increase Contrast (7:1 or more on every surface).
    private static let strongerGrey = (light: Color(hex: 0x4D535E), dark: Color(hex: 0xA7AEB8),
                                       wine: Color(hex: 0xFFD6DA, opacity: 0.78))
    /// The chevrons' shade under Increase Contrast.
    private static let strongerMark = (light: Color(hex: 0x0F1628, opacity: 0.6), dark: Color(hex: 0xEBEBF5, opacity: 0.6),
                                       wine: Color(hex: 0xFFD6DA, opacity: 0.65))
    /// The hairline under the two sides of a month's page.
    static let sideTrack = LookColor(light: Color(hex: 0x0F1628, opacity: 0.14), dark: Color(hex: 0xFFFFFF, opacity: 0.18),
                                     extra: Color(hex: 0xFFD2D8, opacity: 0.2))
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
    /// The Month screen's two cards (Income, Expenses): their depth, lit from the top left. In light mode flat: white,
    /// a tone step from the wall, with a hairline edge and no shadow.
    static let card = AresiumCard(
        top: LookColor(light: 0xFFFFFF, dark: 0x1E2025, wine: 0x45101C),
        bottom: LookColor(light: 0xFFFFFF, dark: 0x0C0D10, wine: 0x2A050D),
        sheen: LookColor(light: Color(hex: 0xFFFFFF, opacity: 0), dark: Color(hex: 0xFFFFFF, opacity: 0.07),
                         extra: Color(hex: 0xFFD2D8, opacity: 0.08)),
        edge: LookColor(light: Color(hex: 0x0F1628, opacity: 0.1), dark: Color(hex: 0xFFFFFF, opacity: 0.16),
                        extra: Color(hex: 0xFFD2D8, opacity: 0.24)),
        topEdge: LookColor(light: Color(hex: 0xFFFFFF, opacity: 0), dark: Color(hex: 0xFFFFFF, opacity: 0.14),
                           extra: Color(hex: 0xFFD2D8, opacity: 0.16)),
        bottomEdge: LookColor(light: Color(hex: 0x000000, opacity: 0), dark: Color(hex: 0x000000, opacity: 0.6),
                              extra: Color(hex: 0x140005, opacity: 0.6)),
        shadow: LookColor(light: Color(hex: 0x0F1628, opacity: 0), dark: Color(hex: 0x000000, opacity: 0.55),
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
