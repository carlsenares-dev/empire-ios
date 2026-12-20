import SwiftUI
import Testing
import UIKit
@testable import Aresium

struct ReadableTextTests {
    private typealias RGB = (r: Double, g: Double, b: Double)

    private func parts(_ color: Color) -> (rgb: RGB, alpha: Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return ((Double(r), Double(g), Double(b)), Double(a))
    }

    /// The layers as drawn, the lowest (opaque) first.
    private func drawn(_ layers: [Color]) -> RGB {
        layers.reduce((0, 0, 0)) { under, layer in
            let (over, alpha) = parts(layer)
            return (under.r + (over.r - under.r) * alpha, under.g + (over.g - under.g) * alpha, under.b + (over.b - under.b) * alpha)
        }
    }

    /// WCAG 2's relative luminance and contrast.
    private func luminance(_ color: RGB) -> Double {
        func linear(_ part: Double) -> Double { part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b)
    }

    private func contrast(_ text: Color, on layers: [Color]) -> Double {
        let lights = [luminance(drawn(layers + [text])), luminance(drawn(layers))].sorted()
        return (lights[1] + 0.05) / (lights[0] + 0.05)
    }

    /// Where a text can stand: the plain wall (v3: no light at the top any more) and the cards on it.
    private func walls(_ palette: Palette) -> [(String, [Color])] {
        [("the wall", [palette.background]),
         ("a card", [palette.background, palette.card]),
         ("a second card", [palette.background, palette.card2])]
    }

    @Test func lightModesChangedTextsReadAtLeastFourAndAHalfToOne() async throws {
        let catalog = try await AresiumEngine.bundledForPhone().catalog()
        let colors = Set((catalog.defaults + catalog.builtIns).map { catalog.look($0.id).color } + OwnCategoryLook.colors).sorted()
        #expect(colors.count > 20)
        let light = Palette(theme: .light)
        var table: [String] = []
        func check(_ name: String, _ old: Color, _ new: Color, _ places: [(String, [Color])]) {
            let before = places.map { contrast(old, on: $0.1) }.min() ?? 0
            let least = places.map { (contrast(new, on: $0.1), $0.0) }.min { $0.0 < $1.0 } ?? (0, "")
            #expect(least.0 >= 4.5, "\(name) on \(least.1): \(least.0)")
            table.append(String(format: "CONTRAST %@: %.1f -> %.1f (lowest, on %@)", name, before, least.0, least.1))
        }
        check("income heading and amounts", light.income, light.incomeText, walls(light))
        check("Expenses' name and amounts in its colour", light.expense, light.expenseText, walls(light))
        check("Overview's average line", light.muted, light.secondary, Array(walls(light).prefix(1)))
        check("the month's result", light.secondary, light.secondary, Array(walls(light).prefix(1)))
        check("Not counted's amounts", light.secondary, light.secondary, Array(walls(light).prefix(1)))
        // A category's name: each colour's own text on its tint before, ink on the quiet tile now (the calmer look).
        for (name, tint, tile) in [("tile names", 0.08, light.categoryTile), ("picked tile's name", 0.17, light.pickedTile),
                                   ("chip names", 0.12, light.categoryTile)] {
            let before = colors.map { contrast(Color(hex: $0), on: [light.background, Color(hex: $0).opacity(tint)]) }
            let now = contrast(light.ink, on: [light.background, tile])
            #expect(now >= 4.5, "\(name): \(now)")
            table.append(String(format: "CONTRAST %@ (%d colours): %.1f to %.1f -> %.1f", name, colors.count,
                                before.min() ?? 0, before.max() ?? 0, now))
        }
        for line in table { print(line) }
    }

    @Test func categoryColoursRead() async throws {
        let catalog = try await AresiumEngine.bundledForPhone().catalog()
        let colours = Set(catalog.defaults.map { catalog.look($0.id).color } + OwnCategoryLook.colors)
        for theme in AppTheme.allCases {
            let palette = Palette(theme: theme)
            let tile = [palette.background, palette.categoryTile], picked = tile + [palette.pickedTile]
            // The category glyphs stand directly on the wall. Light mode shifts the full palette down by 0.125 L.
            for stored in colours {
                let seen = contrast(palette.categoryMark(stored), on: [palette.background])
                let minimum = theme == .light ? 2.1 : 3.0
                #expect(seen >= minimum, "\(theme) \(stored) symbol on the wall: \(seen)")
            }
            #expect(contrast(palette.ink, on: tile) >= 4.5, "\(theme) name on its tile")
            #expect(contrast(palette.ink, on: picked) >= 4.5, "\(theme) picked name")
            #expect(contrast(palette.accent, on: picked) >= 3, "\(theme) picked edge and tick")
            // New category and Other category…: their dashed edge is seen against the sheet, and their words read.
            #expect(contrast(palette.actionTileEdge, on: [palette.background]) >= 1.5, "\(theme) action tile edge")
            #expect(contrast(palette.secondary, on: [palette.background]) >= 4.5, "\(theme) action tile words")
            let bar = contrast(palette.categoryBar, on: [palette.background, palette.grid])
            #expect(bar >= 3, "\(theme) bar: \(bar)")
        }
        let wine = Palette(theme: .red)
        let dark = Palette(theme: .dark)
        #expect(parts(wine.categoryMark("#26E07A")) == parts(dark.categoryMark("#26E07A")))
    }

    @Test func theAccentAndTheSumsLightRead() {
        for theme in AppTheme.allCases {
            let palette = Palette(theme: theme)
            let wall = [palette.background]
            #expect(contrast(palette.accent, on: wall) >= 3, "\(theme) accent on the wall")
            for (side, light, name) in [("income", palette.incomeLight, palette.sideName(income: true)),
                                        ("expenses", palette.expenseLight, palette.sideName(income: false))] {
                let sum = contrast(palette.ink, on: wall + [light])
                #expect(sum >= 4.5, "\(theme) \(side) sum on its light: \(sum)")
                for (place, layers) in [("the wall", wall), ("its light", wall + [light]),
                                        ("its card", [palette.background, palette.raisedCard])] {
                    let seen = contrast(name, on: layers)
                    #expect(seen >= 4.5, "\(theme) \(side)'s name on \(place): \(seen)")
                }
            }
            #expect(contrast(palette.secondary, on: wall) >= 4.5, "\(theme) the result's name")
            // Numbers' bar of a month that kept money: seen at 3 to 1.
            #expect(contrast(palette.gainBar, on: wall) >= 3, "\(theme) gain bar")
        }
        #expect(parts(Palette(theme: .red).accent) == parts(Palette(theme: .red).ink))
    }

    @Test func darkAndRedKeepTheirColours() {
        for theme in [AppTheme.dark, .red] {
            let palette = Palette(theme: theme)
            #expect(parts(palette.incomeText) == parts(Color(hex: "34E27A")))
        }
        // The graph's line stays the bright green in every mode.
        for theme in [AppTheme.light, .dark, .red] { #expect(parts(Palette(theme: theme).income) == parts(Color(hex: "34E27A"))) }
    }

    private func parts(_ color: Color) -> [Double] {
        let (rgb, alpha): (RGB, Double) = parts(color)
        return [rgb.r, rgb.g, rgb.b, alpha].map { ($0 * 255).rounded() }
    }
}
