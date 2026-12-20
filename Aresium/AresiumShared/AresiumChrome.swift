import SwiftUI

// The chrome: every metal part of Aresium's look as gradient stops, for dark, light and Wine, at two levels, tinted by
// the accent's finish. One type (`ChromeStyle`) holds every part, so a change to the chrome is a change here. Dark and
// Wine share the bright chrome; light has dark metal (graphite) for the same parts. Silver is the stops as they are; a
// coloured finish moves each stop to its hue and keeps its lightness (`ChromeFinish.tint`). Values only: the views that
// draw them are in the app (`ChromeViews.swift`).

// MARK: - Colours and gradients

/// An sRGB colour with its opacity, as a chrome stop names it.
nonisolated struct ChromeColor: Hashable, Sendable {
    let red: Int
    let green: Int
    let blue: Int
    let opacity: Double

    init(red: Int, green: Int, blue: Int, opacity: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.opacity = opacity
    }

    init(_ hex: UInt32, opacity: Double = 1) {
        self.init(red: Int((hex >> 16) & 0xFF), green: Int((hex >> 8) & 0xFF), blue: Int(hex & 0xFF), opacity: opacity)
    }

    var color: Color {
        Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255, opacity: opacity)
    }

    /// `0xRRGGBB`, for tests and the sampler.
    var hex: UInt32 { UInt32(red) << 16 | UInt32(green) << 8 | UInt32(blue) }

    /// Between this colour and `other` at `fraction`, with premultiplied opacity as a CSS gradient mixes its stops.
    func mixed(with other: ChromeColor, at fraction: Double) -> ChromeColor {
        let opacity = self.opacity + (other.opacity - self.opacity) * fraction
        func channel(_ one: Int, _ two: Int) -> Int {
            guard opacity > 0 else { return Int((Double(one) + Double(two - one) * fraction).rounded()) }
            let premultiplied = Double(one) * self.opacity + (Double(two) * other.opacity - Double(one) * self.opacity)
                * fraction
            return min(255, max(0, Int((premultiplied / opacity).rounded())))
        }
        return ChromeColor(red: channel(red, other.red), green: channel(green, other.green),
                           blue: channel(blue, other.blue), opacity: opacity)
    }
}

/// A gradient's colour at a place along it (0: its start, 1: its end; a stop may lie past either end).
nonisolated struct ChromeStop: Hashable, Sendable {
    let color: ChromeColor
    let location: Double
}

/// Which way a gradient runs over the box it fills.
nonisolated enum ChromeAxis: Hashable, Sendable {
    /// A CSS angle in degrees (0 to the top, 90 to the right, 180 to the bottom), its line as long as CSS makes it for
    /// the box, so the stops land where a CSS gradient at that angle puts them, whatever the box's shape.
    case angle(Double)
    /// From one point of the box to another (an SVG gradient's x1 y1 x2 y2 on its box).
    case points(UnitPoint, UnitPoint)
    /// Round from a point of the box, out to `radius` times the box's larger side (an SVG radial gradient).
    case radial(center: UnitPoint, radius: Double)
}

nonisolated struct ChromeGradient: Hashable, Sendable {
    let axis: ChromeAxis
    let stops: [ChromeStop]

    /// Every stop moved to the finish's hue at `strength` (`ChromeFinish.tint`); silver leaves it as it is.
    /// One colour all over: a part drawn flat, without the metal's light and dark.
    static func flat(_ color: ChromeColor) -> ChromeGradient {
        ChromeGradient(axis: .angle(180), stops: [ChromeStop(color: color, location: 0), ChromeStop(color: color, location: 1)])
    }

    /// The gradient's colour at its middle, all over: the metal's mid shade drawn flat.
    var flattened: ChromeGradient {
        let stops = clippedStops
        guard let after = stops.firstIndex(where: { $0.location >= 0.5 }) else { return .flat(stops.last?.color ?? ChromeColor(0)) }
        guard after > 0 else { return .flat(stops[after].color) }
        let (low, high) = (stops[after - 1], stops[after])
        let fraction = high.location > low.location ? (0.5 - low.location) / (high.location - low.location) : 0
        return .flat(low.color.mixed(with: high.color, at: fraction))
    }

    func tinted(_ finish: ChromeFinish, strength: Double) -> ChromeGradient {
        ChromeGradient(axis: axis, stops: stops.map {
            ChromeStop(color: finish.tint($0.color, strength: strength), location: $0.location)
        })
    }

    /// The stops inside 0…1: one past an end becomes the colour the gradient has at that end, as CSS draws it.
    var clippedStops: [ChromeStop] {
        var result: [ChromeStop] = []
        for (index, stop) in stops.enumerated() {
            if stop.location < 0 {
                if let next = stops.dropFirst(index + 1).first, next.location > 0 {
                    let fraction = (0 - stop.location) / (next.location - stop.location)
                    result.append(ChromeStop(color: stop.color.mixed(with: next.color, at: fraction), location: 0))
                }
            } else if stop.location > 1 {
                if let last = result.last, last.location < 1 {
                    let fraction = (1 - last.location) / (stop.location - last.location)
                    result.append(ChromeStop(color: last.color.mixed(with: stop.color, at: fraction), location: 1))
                }
                break
            } else {
                result.append(stop)
            }
        }
        return result
    }
}

/// One or more gradients over each other, the first at the bottom: a metal and the light sweeping over it.
nonisolated struct ChromeFill: Hashable, Sendable {
    let layers: [ChromeGradient]

    /// Text in one colour, without the metal and its light.
    static func flat(_ color: ChromeColor) -> ChromeFill { ChromeFill(layers: [.flat(color)]) }

    func tinted(_ finish: ChromeFinish, strength: Double) -> ChromeFill {
        ChromeFill(layers: layers.map { $0.tinted(finish, strength: strength) })
    }
}

// MARK: - The choices

/// The accent as a metal: silver (the chrome as it is) or one of five coloured finishes.
nonisolated enum ChromeFinish: String, CaseIterable, Sendable {
    case silver, gold, roseGold, blue, green, red

    /// The finish's hue in degrees, its saturation and its lightness curve (an exponent); nil for silver.
    var tint: (hue: Double, saturation: Double, curve: Double)? {
        switch self {
        case .silver: nil
        case .gold: (42, 0.70, 1.08)
        case .roseGold: (10, 0.48, 1.02)
        case .blue: (213, 0.55, 1.12)
        case .green: (156, 0.36, 1.12)
        case .red: (354, 0.66, 1.32)
        }
    }

    /// The highest lightness a coloured stop keeps: lower than white, so highlights and the sweep keep the finish's
    /// colour instead of turning almost white.
    static let highestLightness = 0.80

    /// A stop in the finish: its HSL lightness (capped, then through the finish's curve) at the finish's hue and
    /// saturation times `strength`; its opacity kept. Channels round half to even. Silver: the stop as it is.
    func tint(_ color: ChromeColor, strength: Double) -> ChromeColor {
        guard let tint else { return color }
        let (r, g, b) = (Double(color.red) / 255, Double(color.green) / 255, Double(color.blue) / 255)
        let lightness = pow(min((max(r, g, b) + min(r, g, b)) / 2, Self.highestLightness), tint.curve)
        let (red, green, blue) = Self.rgb(hue: tint.hue / 360, lightness: lightness,
                                          saturation: tint.saturation * strength)
        func channel(_ value: Double) -> Int { Int((value * 255).rounded(.toNearestOrEven)) }
        return ChromeColor(red: channel(red), green: channel(green), blue: channel(blue), opacity: color.opacity)
    }

    /// HSL to RGB, each 0…1, step by step as Python's `colorsys.hls_to_rgb`.
    static func rgb(hue: Double, lightness: Double, saturation: Double) -> (Double, Double, Double) {
        guard saturation != 0 else { return (lightness, lightness, lightness) }
        let high = lightness <= 0.5 ? lightness * (1 + saturation) : lightness + saturation - lightness * saturation
        let low = 2 * lightness - high
        func value(_ at: Double) -> Double {
            var at = at.truncatingRemainder(dividingBy: 1)
            if at < 0 { at += 1 }
            if at < 1.0 / 6 { return low + (high - low) * at * 6 }
            if at < 0.5 { return high }
            if at < 2.0 / 3 { return low + (high - low) * (2.0 / 3 - at) * 6 }
            return low
        }
        return (value(hue + 1.0 / 3), value(hue), value(hue - 1.0 / 3))
    }
}

/// How strongly the chrome shines: strong, subtle, or only on the big numbers and the graphs' lines (at the subtle
/// level), with every other part flat in steel.
nonisolated enum ChromeLevel: String, CaseIterable, Sendable {
    case strong, subtle, numberAndGraph
}

/// What takes the finish: every chrome part, or only the big numbers and both wordmarks (the rest stays silver).
nonisolated enum ChromeScope: String, CaseIterable, Sendable {
    case everything, numberAndName
}

/// The wall the chrome sits on: dark, light, or Wine (the dark chrome on Wine's wall).
nonisolated enum ChromeTheme: Sendable {
    case dark, light, wine

    init(_ look: WindowLook) {
        switch look {
        case .dark: self = .dark
        case .light: self = .light
        case .extra: self = .wine
        }
    }

    /// Steel (`AresiumColor.steel` of the same look): the colour of the parts drawn flat.
    var steel: ChromeColor {
        switch self {
        case .dark: ChromeColor(0xC5CAD1)
        case .light: ChromeColor(0x5B636E)
        case .wine: ChromeColor(0xD4D8DE)
        }
    }
}

// MARK: - The style

/// Every chrome part for one theme, level, finish and scope. Text parts are fills (a metal with its light over it);
/// the rest are single gradients or colours. Strengths: the big number, the wordmarks, the tab line, the tab icon and
/// the graph at full strength; small chrome text and the category symbols at 75 %; the bar's metal at 85 %. At the
/// number-and-graph level only the big numbers and the graph's line and dot are metal; the rest is flat: text, the tab
/// line and symbols in steel, the bar's segments in their metal's mid shade without its light and edges.
nonisolated struct ChromeStyle: Sendable {
    let theme: ChromeTheme
    let level: ChromeLevel
    let finish: ChromeFinish
    let scope: ChromeScope

    /// The big numbers: one soft wide dip and a diagonal light.
    let big: ChromeFill
    /// Small chrome text (a card's number, the chosen month, the chosen side's total): smooth silver with its light.
    let small: ChromeFill
    /// The wordmark at the top.
    let word: ChromeFill
    /// The band at the end, fading into the wall.
    let name: ChromeFill
    /// The line under the chosen side of a month's page.
    let tabLine: ChromeFill
    /// The chosen tab's symbol.
    let icon: ChromeGradient
    /// A category's symbol in steel.
    let glyph: ChromeGradient
    /// A graph's line.
    let wire: ChromeGradient
    /// The dot on a graph's chosen month.
    let dot: ChromeGradient
    /// The bar's metal segments, largest first; then the one for the rest.
    let barShades: [ChromeGradient]
    let barRest: ChromeGradient
    /// The light over the bar's used part (not tinted; half as strong in light mode).
    let barSweep: ChromeGradient
    /// Each segment's fine light top edge and dark bottom edge.
    let barTopEdge: ChromeColor
    let barBottomEdge: ChromeColor
    /// The bar's part that is left, and its edge.
    let barEmpty: ChromeColor
    let barEmptyEdge: ChromeColor
    /// The rest's segment while the segments take their categories' colours (flat, not metal).
    let barRestFlat: ChromeColor
    /// A graph's faint area under the line (tinted), the dark edge under the line, its fine highlight, the running
    /// month's dashes, the ring round the dot, the grid, the base line, the month initials and the chosen one.
    let graphArea: ChromeColor
    let graphUnderEdge: ChromeColor
    let graphHighlight: ChromeColor
    let graphDash: ChromeColor
    let graphRing: ChromeColor
    let graphGrid: ChromeColor
    let graphBase: ChromeColor
    let graphLabel: ChromeColor
    let graphChosenLabel: ChromeColor
    /// The clear glass under what is chosen: the month in a month list, the tab on the tab bar. Not tinted.
    let glass: ChromeGlass
    /// The tab bar and the wall's fade behind it. Not tinted.
    let tabBar: ChromeBar

    init(theme: ChromeTheme, level: ChromeLevel = .strong, finish: ChromeFinish = .silver,
         scope: ChromeScope = .everything) {
        self.theme = theme
        self.level = level
        self.finish = finish
        self.scope = scope
        let parts = ChromeParts.of(theme, level)
        // Number and name: only the big numbers and the wordmarks take the finish.
        let rest = scope == .everything ? finish : .silver
        // Number and graph: every part but the big numbers and the graph's line and dot is flat.
        let flat = level == .numberAndGraph
        let steelText = ChromeFill.flat(theme.steel)
        big = parts.big.tinted(finish, strength: 1)
        word = (flat ? steelText : parts.word).tinted(finish, strength: 1)
        name = (flat ? steelText : parts.name).tinted(finish, strength: 1)
        small = (flat ? steelText : parts.small).tinted(rest, strength: 0.75)
        tabLine = (flat ? steelText : parts.tabLine).tinted(rest, strength: 1)
        icon = (flat ? .flat(theme.steel) : parts.icon).tinted(rest, strength: 1)
        glyph = (flat ? .flat(theme.steel) : parts.glyph).tinted(rest, strength: 0.75)
        wire = parts.wire.tinted(rest, strength: 1)
        dot = parts.dot.tinted(rest, strength: 1)
        let bar = theme == .light ? ChromeParts.graphiteBar : ChromeParts.brightBar
        barShades = bar.shades.map { (flat ? $0.flattened : $0).tinted(rest, strength: 0.85) }
        barRest = (flat ? bar.rest.flattened : bar.rest).tinted(rest, strength: 0.85)
        let clear = ChromeColor(0xFFFFFF, opacity: 0)
        barSweep = ChromeGradient(axis: .angle(105), stops: [
            ChromeStop(color: clear, location: 0.30),
            ChromeStop(color: flat ? clear : ChromeColor(0xFFFFFF, opacity: theme == .light ? 0.19 : 0.38), location: 0.44),
            ChromeStop(color: clear, location: 0.56),
        ])
        barTopEdge = flat ? clear : ChromeColor(0xFFFFFF, opacity: 0.55)
        barBottomEdge = flat ? ChromeColor(0x000000, opacity: 0) : ChromeColor(0x000000, opacity: 0.35)
        let wall = ChromeWall.of(theme)
        barEmpty = wall.empty
        barEmptyEdge = wall.emptyEdge
        barRestFlat = wall.restFlat
        graphArea = rest.tint(wall.area, strength: 1)
        graphUnderEdge = wall.underEdge
        graphHighlight = ChromeColor(0xFFFFFF, opacity: theme == .light ? 0.35 : 0.7)
        graphDash = wall.dash
        graphRing = wall.ring
        graphGrid = wall.grid
        graphBase = wall.base
        graphLabel = wall.label
        graphChosenLabel = wall.chosenLabel
        glass = ChromeGlass.of(theme)
        tabBar = ChromeBar.of(theme)
    }

    /// The tint of the tabs' content in the new look (a tint takes one colour, not a gradient): the tab symbol's light
    /// metal. The tab bar itself is the app's own and draws its chosen tab in the whole chrome (`icon`).
    var tabTint: Color { (icon.stops.dropFirst().first ?? icon.stops.first)?.color.color ?? .primary }
}

// MARK: - The silver parts

/// The parts of one theme and level before any finish, in CSS notation.
private nonisolated struct ChromeParts {
    let big: ChromeFill
    let small: ChromeFill
    let word: ChromeFill
    let name: ChromeFill
    let tabLine: ChromeFill
    let icon: ChromeGradient
    let glyph: ChromeGradient
    let wire: ChromeGradient
    let dot: ChromeGradient

    static func of(_ theme: ChromeTheme, _ level: ChromeLevel) -> ChromeParts {
        switch (theme, level) {
        case (.dark, .strong), (.wine, .strong): brightStrong
        case (.dark, .subtle), (.wine, .subtle), (.dark, .numberAndGraph), (.wine, .numberAndGraph): bright
        case (.light, .strong): graphiteStrong
        case (.light, .subtle), (.light, .numberAndGraph): graphite
        }
    }

    /// Dark and Wine, subtle.
    static let bright = ChromeParts(
        big: fill(css(176, [s(C(0xFFFFFF), 0), s(C(0xF2F4F7), 0.24), s(C(0xC6CCD4), 0.42), s(C(0x959DAA), 0.55),
                            s(C(0xC0C6CE), 0.68), s(C(0xEEF1F4), 0.86), s(C(0xFFFFFF), 1)]),
                  css(105, [s(C(255, 255, 255, 0), 0.26), s(C(255, 255, 255, 0.95), 0.4), s(C(255, 255, 255, 0), 0.54)])),
        small: fill(css(180, [s(C(0xFFFFFF), 0), s(C(0xE9ECF0), 0.45), s(C(0xA3ABB6), 1)]),
                    css(105, [s(C(255, 255, 255, 0), 0.22), s(C(255, 255, 255, 0.9), 0.38), s(C(255, 255, 255, 0), 0.54)])),
        word: fill(css(180, [s(C(0xFFFFFF), 0), s(C(0xE3E7EB), 0.55), s(C(0xA3ABB6), 1)])),
        name: fill(css(177, [s(C(0xFFFFFF), 0), s(C(0xE3E7EB), 0.26), s(C(0x9AA2AD), 0.56), s(C(90, 97, 108, 0.55), 0.84),
                             s(C(127, 127, 127, 0.12), 1.16)]),
                   css(105, [s(C(255, 255, 255, 0), 0.3), s(C(255, 255, 255, 0.45), 0.46), s(C(255, 255, 255, 0), 0.6)])),
        tabLine: fill(css(90, [s(C(0x79818D), 0), s(C(0xE6EAEE), 0.28), s(C(0xFFFFFF), 0.5), s(C(0xE6EAEE), 0.72),
                               s(C(0x79818D), 1)])),
        icon: tabIcon([s(C(0xFFFFFF), 0), s(C(0xE6E9ED), 0.45), s(C(0xA9B0BA), 0.78), s(C(0xD3D8DE), 1)]),
        glyph: vertical([s(C(0xFFFFFF), 0), s(C(0xD3D8DE), 0.55), s(C(0x8F97A2), 1)]),
        wire: horizontal([s(C(0x565E6A), 0), s(C(0xF2F4F7), 0.22), s(C(0xFFFFFF), 0.4), s(C(0x69727F), 0.58),
                          s(C(0xEEF1F4), 0.8), s(C(0xFFFFFF), 1)]),
        dot: radial([s(C(0xFFFFFF), 0), s(C(0xD4D9DF), 0.55), s(C(0x7D8592), 1)]))

    /// Dark and Wine, strong (the default).
    static let brightStrong = ChromeParts(
        big: fill(css(176, [s(C(0xFFFFFF), 0), s(C(0xF5F7F9), 0.16), s(C(0xB7BEC8), 0.34), s(C(0x6C7581), 0.51),
                            s(C(0xA3ABB6), 0.63), s(C(0xEEF1F4), 0.81), s(C(0xFFFFFF), 1)]),
                  css(105, [s(C(255, 255, 255, 0), 0.3), s(C(255, 255, 255, 1), 0.41), s(C(255, 255, 255, 0), 0.5)])),
        small: fill(css(180, [s(C(0xFFFFFF), 0), s(C(0xEEF1F4), 0.28), s(C(0x959DAA), 0.6), s(C(0xD3D8DE), 1)]),
                    css(105, [s(C(255, 255, 255, 0), 0.26), s(C(255, 255, 255, 1), 0.39), s(C(255, 255, 255, 0), 0.5)])),
        word: fill(css(180, [s(C(0xFFFFFF), 0), s(C(0xE6E9ED), 0.4), s(C(0x8D95A1), 0.78), s(C(0xC9CED5), 1)])),
        name: fill(css(177, [s(C(0xFFFFFF), 0), s(C(0xECEFF2), 0.2), s(C(0x8D95A1), 0.48), s(C(0xC3C9D0), 0.6),
                             s(C(90, 97, 108, 0.6), 0.86), s(C(127, 127, 127, 0.14), 1.16)]),
                   css(105, [s(C(255, 255, 255, 0), 0.3), s(C(255, 255, 255, 0.65), 0.45), s(C(255, 255, 255, 0), 0.57)])),
        tabLine: fill(css(90, [s(C(0x5F6773), 0), s(C(0xE6EAEE), 0.24), s(C(0xFFFFFF), 0.5), s(C(0xE6EAEE), 0.76),
                               s(C(0x5F6773), 1)])),
        icon: tabIcon([s(C(0xFFFFFF), 0), s(C(0xE6E9ED), 0.4), s(C(0x8D95A1), 0.7), s(C(0xD3D8DE), 1)]),
        glyph: vertical([s(C(0xFFFFFF), 0), s(C(0xD3D8DE), 0.45), s(C(0x7D8592), 0.8), s(C(0xAAB2BD), 1)]),
        wire: horizontal([s(C(0x4A515C), 0), s(C(0xF5F7F9), 0.2), s(C(0xFFFFFF), 0.38), s(C(0x5A626E), 0.56),
                          s(C(0xF2F4F7), 0.78), s(C(0xFFFFFF), 1)]),
        dot: radial([s(C(0xFFFFFF), 0), s(C(0xD4D9DF), 0.55), s(C(0x7D8592), 1)]))

    /// Light, subtle: graphite on the light wall.
    static let graphite = ChromeParts(
        big: fill(css(176, [s(C(0x2A2F37), 0), s(C(0x3B414B), 0.26), s(C(0x5D6672), 0.45), s(C(0x8A93A0), 0.56),
                            s(C(0x5D6672), 0.67), s(C(0x2F343C), 0.86), s(C(0x1B1E23), 1)]),
                  css(105, [s(C(255, 255, 255, 0), 0.3), s(C(255, 255, 255, 0.32), 0.42), s(C(255, 255, 255, 0), 0.54)])),
        small: fill(css(180, [s(C(0x2B3038), 0), s(C(0x3D434D), 0.5), s(C(0x646C78), 1)]),
                    css(105, [s(C(255, 255, 255, 0), 0.22), s(C(255, 255, 255, 0.22), 0.38), s(C(255, 255, 255, 0), 0.54)])),
        word: fill(css(180, [s(C(0x23272E), 0), s(C(0x3D434D), 0.55), s(C(0x6B7380), 1)])),
        name: graphiteName,
        tabLine: graphiteTabLine,
        icon: graphiteIcon,
        glyph: vertical([s(C(0x2B3038), 0), s(C(0x4B535E), 0.55), s(C(0x7B8490), 1)]),
        wire: graphiteWire,
        dot: graphiteDot)

    /// Light, strong.
    static let graphiteStrong = ChromeParts(
        big: fill(css(176, [s(C(0x1B1E23), 0), s(C(0x2B3038), 0.22), s(C(0x5D6672), 0.42), s(C(0xA3ABB6), 0.55),
                            s(C(0x59616D), 0.67), s(C(0x23272E), 0.85), s(C(0x121418), 1)]),
                  css(105, [s(C(255, 255, 255, 0), 0.3), s(C(255, 255, 255, 0.45), 0.41), s(C(255, 255, 255, 0), 0.51)])),
        small: fill(css(180, [s(C(0x1D2127), 0), s(C(0x353B44), 0.4), s(C(0x7B8490), 0.78), s(C(0x4B535E), 1)]),
                    css(105, [s(C(255, 255, 255, 0), 0.22), s(C(255, 255, 255, 0.22), 0.38), s(C(255, 255, 255, 0), 0.54)])),
        word: fill(css(180, [s(C(0x1B1E23), 0), s(C(0x3B414B), 0.4), s(C(0x7B8490), 0.75), s(C(0x4B535E), 1)])),
        name: graphiteName,
        tabLine: graphiteTabLine,
        icon: graphiteIcon,
        glyph: vertical([s(C(0x1D2127), 0), s(C(0x4B535E), 0.5), s(C(0x8A929D), 0.8), s(C(0x5D6672), 1)]),
        wire: graphiteWire,
        dot: graphiteDot)

    private static let graphiteName = fill(
        css(177, [s(C(0x1B1E23), 0), s(C(0x353B44), 0.28), s(C(0x69717D), 0.6), s(C(127, 127, 127, 0.4), 0.88),
                  s(C(127, 127, 127, 0.15), 1.16)]),
        css(105, [s(C(255, 255, 255, 0), 0.3), s(C(255, 255, 255, 0.3), 0.46), s(C(255, 255, 255, 0), 0.6)]))
    private static let graphiteTabLine = fill(css(90, [s(C(0xA3A9B2), 0), s(C(0x4B535E), 0.28), s(C(0x1D2127), 0.5),
                                                       s(C(0x4B535E), 0.72), s(C(0xA3A9B2), 1)]))
    private static let graphiteIcon = tabIcon([s(C(0x2B3038), 0), s(C(0x4B535E), 0.5), s(C(0x7B8490), 1)])
    private static let graphiteWire = horizontal([s(C(0x9AA2AD), 0), s(C(0x2B3038), 0.22), s(C(0x1B1E23), 0.4),
                                                  s(C(0x6B7380), 0.58), s(C(0x2F343C), 0.8), s(C(0x1B1E23), 1)])
    private static let graphiteDot = radial([s(C(0xA3ABB6), 0), s(C(0x4B535E), 0.55), s(C(0x1B1E23), 1)])

    /// The month page's bar as metal: each segment lit from the top with a soft dip, darker by rank. Dark and Wine
    /// share the bright one; light mode has its own. The same at both levels.
    static let brightBar = (
        shades: [
            css(180, [s(C(0xFFFFFF), 0), s(C(0xF1F3F6), 0.28), s(C(0xAAB2BD), 0.6), s(C(0xDFE3E8), 1)]),
            css(180, [s(C(0xEEF1F4), 0), s(C(0xC9CED5), 0.3), s(C(0x7D8592), 0.62), s(C(0xB2B9C3), 1)]),
            css(180, [s(C(0xC3C9D1), 0), s(C(0x959DAA), 0.34), s(C(0x59616D), 0.66), s(C(0x868E9A), 1)]),
            css(180, [s(C(0xA9B1BC), 0), s(C(0x7B8490), 0.36), s(C(0x454C57), 0.68), s(C(0x6D7683), 1)]),
        ],
        rest: css(180, [s(C(0x858E9A), 0), s(C(0x5D6672), 0.38), s(C(0x343A43), 0.7), s(C(0x4F5762), 1)]))
    static let graphiteBar = (
        shades: [
            css(180, [s(C(0x6B7380), 0), s(C(0x3B414B), 0.3), s(C(0x1D2127), 0.62), s(C(0x4B535E), 1)]),
            css(180, [s(C(0x8A929D), 0), s(C(0x5D6672), 0.32), s(C(0x3B414B), 0.64), s(C(0x6B7380), 1)]),
            css(180, [s(C(0xB2B9C3), 0), s(C(0x8A929D), 0.34), s(C(0x646C78), 0.66), s(C(0x8F97A2), 1)]),
            css(180, [s(C(0xD3D8DE), 0), s(C(0xAAB2BD), 0.36), s(C(0x858E9A), 0.68), s(C(0xA9B1BC), 1)]),
        ],
        rest: css(180, [s(C(0xE6E9ED), 0), s(C(0xC9CED5), 0.38), s(C(0xA9B0BA), 0.7), s(C(0xC3C9D0), 1)]))
}

/// What a theme's wall gives the bar and the graph besides the chrome.
private nonisolated struct ChromeWall {
    let empty: ChromeColor
    let emptyEdge: ChromeColor
    let restFlat: ChromeColor
    let area: ChromeColor
    let underEdge: ChromeColor
    let dash: ChromeColor
    let ring: ChromeColor
    let grid: ChromeColor
    let base: ChromeColor
    let label: ChromeColor
    let chosenLabel: ChromeColor

    static func of(_ theme: ChromeTheme) -> ChromeWall {
        switch theme {
        case .dark:
            ChromeWall(empty: C(255, 255, 255, 0.06), emptyEdge: C(255, 255, 255, 0.12), restFlat: C(0x5A616C),
                       area: C(220, 228, 240, 0.2),
                       underEdge: C(0x2C323B), dash: C(0x8B94A0), ring: C(240, 245, 255, 0.35),
                       grid: C(255, 255, 255, 0.07), base: C(255, 255, 255, 0.14), label: C(0x828993),
                       chosenLabel: C(0xFFFFFF))
        case .light:
            ChromeWall(empty: C(15, 22, 40, 0.04), emptyEdge: C(15, 22, 40, 0.12), restFlat: C(0xC3C8CF),
                       area: C(40, 48, 60, 0.10),
                       underEdge: C(255, 255, 255, 0.9), dash: C(0xA3A9B2), ring: C(15, 22, 40, 0.22),
                       grid: C(15, 22, 40, 0.07), base: C(15, 22, 40, 0.16), label: C(0x69707C),
                       chosenLabel: C(0x0A0C12))
        case .wine:
            ChromeWall(empty: C(255, 255, 255, 0.06), emptyEdge: C(255, 210, 216, 0.16), restFlat: C(0x5A616C),
                       area: C(255, 225, 230, 0.14),
                       underEdge: C(0x1D030A), dash: C(255, 214, 218, 0.55), ring: C(255, 225, 230, 0.4),
                       grid: C(255, 210, 216, 0.09), base: C(255, 210, 216, 0.2), label: C(255, 214, 218, 0.58),
                       chosenLabel: C(0xFFF5F5))
        }
    }
}

// MARK: - The clear glass

/// A shadow as CSS writes it: its colour, its blur (CSS's blur length, twice the spread SwiftUI's radius takes) and how
/// far down it falls.
nonisolated struct ChromeShadow: Hashable, Sendable {
    let color: ChromeColor
    let blur: Double
    let y: Double
}

/// A clear glass drawn with plain shapes: an almost clear fill, a fine light inside its top edge and a fainter one inside
/// its bottom edge, a faint light inside along its whole edge, a 1 pt rim lit from the top left, and in light mode a soft
/// shadow on the wall. Dark and Wine share it; light mode has a whiter one.
nonisolated struct ChromeGlass: Hashable, Sendable {
    /// The fill, top to bottom.
    let fill: ChromeGradient
    /// The line inside the top edge and the one inside the bottom edge, each 1 pt.
    let topLine: ChromeColor
    let bottomLine: ChromeColor
    /// The light inside along the edge, and its blur.
    let glow: ChromeColor
    let glowBlur: Double
    /// The 1 pt rim.
    let rim: ChromeGradient
    /// Its shadows on the wall, nearest first.
    let shadows: [ChromeShadow]

    static func of(_ theme: ChromeTheme) -> ChromeGlass {
        switch theme {
        case .dark, .wine: clear
        case .light: light
        }
    }

    private static let clear = ChromeGlass(
        fill: css(180, [s(C(240, 245, 255, 0.035), 0), s(C(240, 245, 255, 0.008), 1)]),
        topLine: C(240, 245, 255, 0.30), bottomLine: C(240, 245, 255, 0.07),
        glow: C(225, 235, 250, 0.04), glowBlur: 16,
        rim: css(160, [s(C(240, 245, 255, 0.62), 0), s(C(240, 245, 255, 0.13), 0.26), s(C(240, 245, 255, 0.04), 0.6),
                       s(C(240, 245, 255, 0.34), 1)]),
        shadows: [])

    private static let light = ChromeGlass(
        fill: css(180, [s(C(255, 255, 255, 0.9), 0), s(C(255, 255, 255, 0.7), 1)]),
        topLine: C(0xFFFFFF), bottomLine: C(255, 255, 255, 0),
        glow: C(255, 255, 255, 0), glowBlur: 0,
        rim: css(160, [s(C(255, 255, 255, 1), 0), s(C(15, 22, 40, 0.05), 0.4), s(C(15, 22, 40, 0.10), 1)]),
        shadows: [ChromeShadow(color: C(15, 22, 40, 0.06), blur: 2, y: 1),
                  ChromeShadow(color: C(15, 22, 40, 0.08), blur: 18, y: 6)])
}

// MARK: - The tab bar

/// The tab bar drawn with plain shapes: a dark see-through fill (light mode a white one, Wine a wine one), a hairline
/// edge, a fine light inside its top edge and a soft shadow; under it the wall fades in over what scrolls, so the fill
/// needs no blur. The tabs not chosen take `item`.
nonisolated struct ChromeBar: Hashable, Sendable {
    let fill: ChromeColor
    /// The hairline round it (0.5 pt).
    let edge: ChromeColor
    /// The 1 pt line inside its top edge.
    let topLine: ChromeColor
    let shadow: ChromeShadow
    /// The wall's fade from clear at its top to the ground, over `fadeHeight` points from `fadeAbove` points over the
    /// bar's top edge (down to the screen's bottom edge under a bar as high and as low as the system's); past its end
    /// the last colour goes on.
    let fade: ChromeGradient
    let fadeHeight: Double
    let fadeAbove: Double
    /// The words and symbols of the tabs not chosen, and of Search on its glass.
    let item: ChromeColor

    static func of(_ theme: ChromeTheme) -> ChromeBar {
        switch theme {
        case .dark: dark
        case .light: light
        case .wine: wine
        }
    }

    private static let dark = ChromeBar(
        fill: C(38, 38, 42, 0.52), edge: C(255, 255, 255, 0.16), topLine: C(255, 255, 255, 0.10),
        shadow: ChromeShadow(color: C(0, 0, 0, 0.35), blur: 24, y: 8),
        fade: css(180, [s(C(0, 0, 0, 0), 0), s(C(0, 0, 0, 0.8), 0.55), s(C(0, 0, 0, 0.92), 1)]), fadeHeight: 150, fadeAbove: 60,
        item: C(255, 255, 255, 0.78))

    private static let light = ChromeBar(
        fill: C(255, 255, 255, 0.66), edge: C(15, 22, 40, 0.07), topLine: C(255, 255, 255, 0.9),
        shadow: ChromeShadow(color: C(15, 22, 40, 0.10), blur: 24, y: 8),
        fade: css(180, [s(C(244, 245, 248, 0), 0), s(C(244, 245, 248, 0.88), 0.45), s(C(0xF4F5F8), 0.72)]),
        fadeHeight: 150, fadeAbove: 60, item: C(10, 12, 18, 0.6))

    private static let wine = ChromeBar(
        fill: C(78, 12, 28, 0.55), edge: C(255, 210, 216, 0.18), topLine: C(255, 220, 226, 0.12),
        shadow: ChromeShadow(color: C(20, 0, 5, 0.4), blur: 24, y: 8),
        fade: css(180, [s(C(52, 6, 15, 0), 0), s(C(52, 6, 15, 0.88), 0.45), s(C(0x34060F), 0.72)]), fadeHeight: 150, fadeAbove: 60,
        item: C(255, 236, 238, 0.72))
}

// CSS notation, so the values above read as CSS gradients write them.
private nonisolated func C(_ hex: UInt32) -> ChromeColor { ChromeColor(hex) }
private nonisolated func C(_ red: Int, _ green: Int, _ blue: Int, _ opacity: Double) -> ChromeColor {
    ChromeColor(red: red, green: green, blue: blue, opacity: opacity)
}
private nonisolated func s(_ color: ChromeColor, _ location: Double) -> ChromeStop {
    ChromeStop(color: color, location: location)
}
private nonisolated func css(_ angle: Double, _ stops: [ChromeStop]) -> ChromeGradient {
    ChromeGradient(axis: .angle(angle), stops: stops)
}
/// CSS lists the top layer first; a fill lists the bottom first: `fill(metal, light)`.
private nonisolated func fill(_ layers: ChromeGradient...) -> ChromeFill { ChromeFill(layers: layers) }
private nonisolated func tabIcon(_ stops: [ChromeStop]) -> ChromeGradient {
    ChromeGradient(axis: .points(UnitPoint(x: 0, y: 0), UnitPoint(x: 0.35, y: 1)), stops: stops)
}
private nonisolated func vertical(_ stops: [ChromeStop]) -> ChromeGradient {
    ChromeGradient(axis: .points(.top, .bottom), stops: stops)
}
private nonisolated func horizontal(_ stops: [ChromeStop]) -> ChromeGradient {
    ChromeGradient(axis: .points(.leading, .trailing), stops: stops)
}
private nonisolated func radial(_ stops: [ChromeStop]) -> ChromeGradient {
    ChromeGradient(axis: .radial(center: UnitPoint(x: 0.35, y: 0.3), radius: 0.8), stops: stops)
}
