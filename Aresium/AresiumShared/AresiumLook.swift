import SwiftUI

// Aresium's look tokens: SF Pro in five styles and one
// large figure; ink on ground in light, dark and Wine; steel for what leads on and what is chosen; the statement's
// polished-silver panel. Colours are `LookColor`s: they resolve from the window's look (`EnvironmentValues.windowLook`,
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

/// The redesign's colours: ink on ground, no red or green, no category colours; steel only for links, the tab and
/// what is chosen.
nonisolated enum AresiumColor {
    /// The wall every page sits on.
    static let ground = LookColor(light: 0xFFFFFF, dark: 0x000000, wine: 0x4A0E1E)
    /// Words, amounts, category symbols, the 1.5 pt rule that means "sum".
    static let ink = LookColor(light: 0x0B0B0C, dark: 0xF4F4F5, wine: 0xFFFFFF)
    /// Secondary words: same size, weaker ink.
    static let ink2 = LookColor(light: 0x686868, dark: 0x979798, wine: 0xBAA3AA)
    /// Marks only (a menu's chevron, the average line, guides), never words.
    static let ink3 = LookColor(light: 0xACACAC, dark: 0x535353, wine: 0x88606B)
    /// A panel you act on as a unit (search field, a notice, a Settings group), a pressed row on the ground.
    static let fill = LookColor(light: 0xEEEEEE, dark: 0x1D1D1D, wine: 0x5C2634)
    /// A row while it is pressed inside a panel (a Settings group): a step past the panel's fill, so the press shows
    /// there too.
    static let press = LookColor(light: 0xE0E0E0, dark: 0x2F2F2F, wine: 0x6F3645)
    /// A line between things where space alone does not part them.
    static let line = LookColor(light: 0xDDDDDD, dark: 0x2C2C2C, wine: 0x673542)
    /// Steel: links, the tab and what is chosen. Wine's is a cool light silver, so it stays steel on the wine ground,
    /// apart from the warm second ink.
    static let steel = LookColor(light: 0x5B636E, dark: 0xC5CAD1, wine: 0xD4D8DE)
    /// Secondary words on the silver panel (the statement's labels): a step stronger than `ink2`, so they keep 4.5:1
    /// against every part of the sheen, wherever its band lies.
    static let ink2OnSilver = LookColor(light: 0x5D5D5D, dark: 0xA7A7A8, wine: 0xC6B2B8)
    /// The statement's polished-silver panel; in Wine a warm gunmetal, picked with Wine's steel.
    static let silver = AresiumSilver(start: LookColor(light: 0xF4F4F6, dark: 0x2B2C30, wine: 0x3C3539),
                                      shade: LookColor(light: 0xE2E3E7, dark: 0x18191B, wine: 0x2D272A),
                                      band: LookColor(light: 0xFAFAFB, dark: 0x3A3B40, wine: 0x4B4549),
                                      glow: LookColor(light: 0xF1F1F3, dark: 0x232427, wine: 0x373034),
                                      end: LookColor(light: 0xD8D9DE, dark: 0x141516, wine: 0x251E22))

    #if DEBUG
    /// Wine's steel and silver beside two variants, to compare in the sampler (`-lookSampler -samplerPart wine`); the
    /// first is the one in `steel` and `silver`.
    static let wineCandidates: [(name: String, steel: LookColor, silver: AresiumSilver)] = [
        ("A light silver", steel, silver),
        ("B warm pale steel", LookColor(light: 0x5B636E, dark: 0xC5CAD1, wine: 0xDCCBD0),
         AresiumSilver(start: LookColor(light: 0xF4F4F6, dark: 0x2B2C30, wine: 0x4C303A),
                       shade: LookColor(light: 0xE2E3E7, dark: 0x18191B, wine: 0x3F2530),
                       band: LookColor(light: 0xFAFAFB, dark: 0x3A3B40, wine: 0x5A3E47),
                       glow: LookColor(light: 0xF1F1F3, dark: 0x232427, wine: 0x472B35),
                       end: LookColor(light: 0xD8D9DE, dark: 0x141516, wine: 0x351C27))),
        ("C near-white", LookColor(light: 0x5B636E, dark: 0xC5CAD1, wine: 0xF3EEF0),
         AresiumSilver(start: LookColor(light: 0xF4F4F6, dark: 0x2B2C30, wine: 0x561E2D),
                       shade: LookColor(light: 0xE2E3E7, dark: 0x18191B, wine: 0x4D1424),
                       band: LookColor(light: 0xFAFAFB, dark: 0x3A3B40, wine: 0x66323F),
                       glow: LookColor(light: 0xF1F1F3, dark: 0x232427, wine: 0x5A2332),
                       end: LookColor(light: 0xD8D9DE, dark: 0x141516, wine: 0x45101F))),
    ]
    #endif
}

// MARK: - The silver panel

/// The five colours of the silver sheen, from the top leading corner to the bottom trailing one: the side before the
/// band, the shade just before it, the light band itself, its soft edge after it, the far side.
nonisolated struct AresiumSilver: Hashable, Sendable {
    let start: LookColor
    let shade: LookColor
    let band: LookColor
    let glow: LookColor
    let end: LookColor
}

/// The statement panel's fill: polished silver like the app icon's cube, one diagonal light band between two darker
/// sides. No stroke, no shadow, no material: a plain gradient, drawn with the screen.
nonisolated struct SilverSheen: ShapeStyle {
    /// Where the light band crosses the diagonal, from the top leading corner (0) to the bottom trailing one (1); held
    /// a little inside, so its shade and soft edge stay on the panel. A parameter, so the band can move.
    var band: Double = SilverSheen.still
    var silver: AresiumSilver = AresiumColor.silver

    /// The band's place when it does not move.
    static let still = 0.52
    /// How far the shade and the soft edge lie from the band.
    static let reach = 0.10

    /// The band's place as drawn: inside the panel.
    var place: Double { min(max(band.isFinite ? band : Self.still, Self.reach + 0.02), 1 - Self.reach - 0.02) }

    /// The gradient's stops along the diagonal: each colour with its place, from 0 to 1.
    var stops: [(color: LookColor, location: Double)] {
        [(silver.start, 0), (silver.shade, place - Self.reach), (silver.band, place), (silver.glow, place + Self.reach),
         (silver.end, 1)]
    }

    func resolve(in environment: EnvironmentValues) -> LinearGradient {
        let look = environment.windowLook
        return LinearGradient(stops: stops.map { .init(color: $0.color.color(look), location: $0.location) },
                              startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension View {
    /// The statement's panel behind the view: radius 16, continuous corners, the silver sheen with its band at `band`;
    /// without one, where the light in the environment puts it (`SilverLight`: still, or following the iPhone's tilt).
    func silverPanel(band: Double? = nil, silver: AresiumSilver = AresiumColor.silver) -> some View {
        background(SilverPanelFill(band: band, silver: silver))
    }
}
