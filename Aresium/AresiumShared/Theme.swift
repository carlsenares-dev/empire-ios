import SwiftUI
import CoreText

struct Palette {
    private static let lightAccent = Color(hex: "345D92")
    private static let darkAccent = Color(hex: "8FAADD")
    static let appAccent = AppAccent(color: Color(light: lightAccent, dark: darkAccent), deep: lightAccent, lightsWall: false)

    let theme: AppTheme
    var dark: Bool { theme != .light }
    var red: Bool { theme == .red }
    var background: Color { Color(hex: red ? "34060F" : dark ? "050507" : "ECEDF2") }
    var ink: Color { Color(hex: red ? "FFF5F5" : dark ? "F6F7FB" : "0A0C12") }
    var secondary: Color { red ? Color(hex: "FFECEE").opacity(0.86) : Color(hex: dark ? "B3B9C6" : "525A69") }
    /// Quiet words: 4.5:1 or more on the wall, a card and a chip; 6.5:1 or more under Increase Contrast.
    var muted: Color {
        red ? Color(normal: Color(hex: "FFD6DA").opacity(0.6), increased: Color(hex: "FFD6DA").opacity(0.78))
            : dark ? Color(normal: Color(hex: "8F97A4"), increased: Color(hex: "B4BAC3"))
            : Color(normal: Color(hex: "585F6B"), increased: Color(hex: "464C56"))
    }
    var line: Color { red ? Color(hex: "FFD2D8").opacity(0.16) : (dark ? Color.white : Color(hex: "0F1428")).opacity(dark ? 0.08 : 0.10) }
    var grid: Color { red ? Color(hex: "FFD2D8").opacity(0.10) : (dark ? Color.white : Color(hex: "0F1428")).opacity(dark ? 0.05 : 0.07) }
    var guide: Color { red ? Color(hex: "FFDCE1").opacity(0.45) : (dark ? Color.white : Color(hex: "0F1428")).opacity(dark ? 0.22 : 0.28) }
    var card: Color { red ? Color(hex: "2C050F").opacity(0.52) : dark ? Color(hex: "17191E") : Color(hex: "FFFFFF") }
    /// What stands on a card a step apart (a chip, a field, a quiet tile): a little darker than the card in light mode, a
    /// little lighter in dark.
    var card2: Color { red ? Color(hex: "400915").opacity(0.56) : dark ? Color(hex: "23262C") : Color(hex: "F1F2F6") }
    /// A card's edge: none in light and dark (the surface sets it apart), red mode's hairline.
    var cardEdge: Color { red ? line : .clear }
    /// The hairline between a card's rows, from where the rows' words start.
    var separator: Color { red ? Color(hex: "FFD2D8").opacity(0.14) : (dark ? Color.white : Color(hex: "0F1428")).opacity(0.09) }
    var raisedCard: Color { card }
    var raisedSheen: Color { red ? Color(hex: "FFD2D8").opacity(0.07) : .clear }
    var raisedEdge: Color { red ? Color(hex: "FFD2D8").opacity(0.30) : .clear }
    var raisedEdgeShade: Color { red ? Color(hex: "FFD2D8").opacity(0.09) : .clear }
    var cardShadow: Color { .clear }
    /// The month picked in Numbers' list: a quiet fill under its row inside the months' card.
    var pickedRow: Color { red ? card2 : dark ? Color(hex: "262930") : Color(hex: "EEF0F4") }
    var pickedEdge: Color { red ? line : .clear }
    var chooserBackdrop: Color { Color(hex: red ? "1C0309" : dark ? "17181E" : "D9DCE4") }
    var chooserEdge: Color { red ? Color(hex: "FFD2D8").opacity(0.24) : dark ? Color.white.opacity(0.16) : Color(hex: "0F1428").opacity(0.20) }
    var chooserShadow: Color { dark ? Color.black.opacity(0.5) : Color(hex: "0F1628").opacity(0.26) }
    var chooserButton: Color { red ? Color(hex: "43101C") : Color(hex: dark ? "26282F" : "F7F8FB") }
    var expense: Color { red ? ink : Color(hex: dark ? "FF2D4B" : "E11030") }
    var expenseText: Color { red ? ink : Color(hex: dark ? "FF5269" : "BA0D27") }
    var income: Color { Color(hex: "34E27A") }
    /// The start screen's and Overview's bars of money out or in: the category set's red and green, calmer
    /// than the side's own bright colours, so a row of bars doesn't shout; red mode's ink.
    func chartColor(income: Bool) -> Color {
        red ? ink : (income ? CategoryHue.green : CategoryHue.red).color(dark: dark)
    }
    var incomeText: Color { dark ? income : Color(hex: "0F7046") }
    func sideName(income: Bool) -> Color { red ? secondary : income ? incomeText : expenseText }
    /// Numbers' bar of a month that kept money (v3: a little colour where it carries meaning, the sums stay ink): the
    /// category set's green, calmer than the income's bright one on the dark wall, where eight bars of it glared; red
    /// mode's ink.
    var gainBar: Color { red ? ink : CategoryHue.green.color(dark: dark) }

    func categoryMark(_ stored: String?) -> Color {
        red ? secondary : CategoryHue.of(stored).color(dark: dark)
    }
    /// The small square under a category's symbol: its colour, faint (red mode: the quiet well).
    func categorySquare(_ stored: String?) -> Color {
        red ? categoryWell : CategoryHue.of(stored).color(dark: dark).opacity(dark ? 0.17 : 0.12)
    }
    /// The fill of the change window's tiles and of a category's chip: neutral.
    var categoryTile: Color { card2 }
    /// A category's share of the list's largest, the bar under its name: one quiet ink for all, so its length and the
    /// amount beside it say how much.
    var categoryBar: Color { secondary }
    /// Red mode's square under a category's symbol, where categories have no colour (a well, as in iOS Settings); the
    /// action tiles (New category, Other category…) have none.
    var categoryWell: Color {
        red ? Color(hex: "FFD2D8").opacity(0.13) : (dark ? Color.white : Color(hex: "0F1428")).opacity(dark ? 0.09 : 0.065)
    }

    /// The dashed edge of the change window's action tiles (New category, Other category…), which have no fill.
    var actionTileEdge: Color {
        red ? Color(hex: "FFD2D8").opacity(0.34) : (dark ? Color.white : Color(hex: "0F1428")).opacity(dark ? 0.24 : 0.26)
    }

    /// The accent (`Palette.appAccent`); in red mode its light ink, as the red wall's other marks.
    var accent: Color { red ? ink : dark ? Self.darkAccent : Self.lightAccent }
    /// The change window's choice while it is picked: a tint of the accent over the tile (`categoryTile`), with an accent
    /// edge and tick. Over the tile, not the wall, so the category's symbol keeps 3 to 1 on its square there.
    var pickedTile: Color { accent.opacity(red ? 0.16 : dark ? 0.16 : 0.08) }

    /// The soft light behind the sum of the side shown under Income and Expenses (`ThreeNumbers`), in that side's colour:
    /// faint on the light wall, more visible on the dark. Drawn as a gradient, never as a shadow or a blur.
    var incomeLight: Color { income.opacity(dark ? 0.24 : 0.20) }
    var expenseLight: Color { expense.opacity(red ? 0.16 : dark ? 0.26 : 0.11) }

    func wordGradient(width: CGFloat, height: CGFloat) -> LinearGradient {
        let stops: [Gradient.Stop] = red ? [
            .init(color: .white.opacity(0.5), location: 0),
            .init(color: .white.opacity(0.16), location: 0.6),
            .init(color: .white.opacity(0.05), location: 1)
        ] : [
            .init(color: Color(hex: dark ? "F6F7FB" : "0A0C12"), location: 0),
            .init(color: Color(hex: "7F7F7F").opacity(0.18), location: 1)
        ]
        // The mobile gradient's final stop is at 116%, beyond the glyph bounds.
        return LinearGradient(cssAngle: 177, stops: stops, size: CGSize(width: width, height: height),
                              endFraction: red ? 1 : 1.16)
    }
}

private extension LinearGradient {
    init(cssAngle: Double, stops: [Gradient.Stop], size: CGSize, endFraction: Double = 1) {
        let angle = cssAngle * .pi / 180
        let dx = sin(angle)
        let dy = -cos(angle)
        let length = abs(size.width * dx) + abs(size.height * dy)
        let halfX = dx * length / (2 * max(1, size.width))
        let halfY = dy * length / (2 * max(1, size.height))
        let start = UnitPoint(x: 0.5 - halfX, y: 0.5 - halfY)
        self.init(stops: stops, startPoint: start,
                  endPoint: UnitPoint(x: start.x + 2 * halfX * endFraction,
                                      y: start.y + 2 * halfY * endFraction))
    }
}

private struct WallLinear: View {
    let angle: Double
    let stops: [Gradient.Stop]
    var body: some View {
        GeometryReader { geometry in
            LinearGradient(cssAngle: angle, stops: stops, size: geometry.size)
        }
    }
}

extension CategoryHue {
    /// The hue's tone in that mode.
    func color(dark: Bool) -> Color { Color(hex: dark ? self.dark : light) }
    /// Both tones, following the window's look: for the screens drawn in the shared ink (Settings' category list).
    var color: Color { Color(light: Color(hex: light), dark: Color(hex: dark)) }
}

extension Color {
    init(hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x9AA6B8
        self.init(.sRGB, red: Double((value >> 16) & 255) / 255,
                  green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255, opacity: 1)
    }
}

/// CSS radial gradients use independent horizontal/vertical radii and may sit offscreen.
private struct WallGlow: View {
    let color: Color
    let center: UnitPoint
    let radius: CGSize
    let fade: Double

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: size.width * center.x, y: size.height * center.y)
            context.scaleBy(x: size.width * radius.width, y: size.height * radius.height)
            let rect = CGRect(x: -10, y: -10, width: 20, height: 20)
            context.fill(Path(rect), with: .radialGradient(
                Gradient(stops: [.init(color: color, location: 0), .init(color: .clear, location: fade)]),
                center: .zero, startRadius: 0, endRadius: 1))
        }.allowsHitTesting(false)
    }
}

struct Wall: View {
    let palette: Palette
    var body: some View {
        ZStack {
            if palette.red {
                WallLinear(angle: 176, stops: [
                    .init(color: Color(hex: "520A1A"), location: 0),
                    .init(color: Color(hex: "320510"), location: 0.52),
                    .init(color: Color(hex: "140206"), location: 1)
                ])
                WallGlow(color: Color(hex: "140106").opacity(0.92), center: UnitPoint(x: 0.86, y: 1.22),
                         radius: CGSize(width: 0.72, height: 0.56), fade: 0.56)
                WallGlow(color: Color(hex: "9E142C").opacity(0.32), center: UnitPoint(x: 0.5, y: -0.16),
                         radius: CGSize(width: 0.62, height: 0.32), fade: 0.56)
                WallLinear(angle: 118, stops: [.init(color: .white.opacity(0.10), location: 0),
                                       .init(color: .white.opacity(0.02), location: 0.16),
                                       .init(color: .clear, location: 0.34)])
                WallGlow(color: Color(hex: "FF7887").opacity(0.15), center: UnitPoint(x: 0.5, y: 0.01),
                         radius: CGSize(width: 0.58, height: 0.26), fade: 0.60)
            } else {
                palette.background
            }
        }.ignoresSafeArea()
    }
}
