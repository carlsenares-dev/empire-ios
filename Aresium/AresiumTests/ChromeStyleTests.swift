import SwiftUI
import Testing
@testable import Aresium

/// The chrome (`ChromeStyle`): silver is the stops as they are; a coloured finish moves each stop to its hue with the
/// lightness kept (capped, then curved) and the opacity kept, at each part's strength; the scope, the level and the
/// theme pick the parts; and a CSS angle lands on the box as CSS lays it.
struct ChromeStyleTests {
    private func color(_ hex: UInt32, _ opacity: Double = 1) -> ChromeColor { ChromeColor(hex, opacity: opacity) }

    // MARK: the finish's tint

    @Test(arguments: [0xFFFFFF, 0x959DAA, 0x1B1E23, 0x000000] as [UInt32], [1, 0.85, 0.75])
    func silverLeavesEveryStopAsItIs(hex: UInt32, strength: Double) {
        let stop = color(hex, 0.4)
        #expect(ChromeFinish.silver.tint(stop, strength: strength) == stop)
        #expect(ChromeFinish.silver.tint == nil)
    }

    /// The chosen tab on the system's tab bar: a bright silver without a hue on Silver (near white on the dark walls, near
    /// black on the light one); another finish's own light metal whatever its scope.
    @Test func theChosenTabTakesABrightSilverOrItsFinishsMetal() {
        func rgb(_ color: Color) -> [Float] {
            let resolved = color.resolve(in: EnvironmentValues())
            return [resolved.red, resolved.green, resolved.blue]
        }
        for theme in [ChromeTheme.dark, .wine] {
            #expect(rgb(ChromeStyle(theme: theme).tabTint).allSatisfy { $0 > 0.9 })
        }
        let light = ChromeStyle(theme: .light)
        #expect(rgb(light.tabTint).allSatisfy { $0 < 0.1 })
        let gold = ChromeStyle(theme: .dark, level: .numberAndGraph, finish: .gold)
        #expect(rgb(gold.tabTint) == rgb(ChromeStyle(theme: .dark, level: .numberAndGraph, finish: .gold,
                                                       scope: .everything).tabTint))
        #expect(rgb(gold.tabTint) != rgb(ChromeStyle(theme: .dark).tabTint))
    }

    /// Reference stops with their tinted values: one per finish at strengths 1, 0.85 and 0.75, and the
    /// opacity of an rgba stop kept.
    @Test func eachFinishTintsToItsReferenceValues() {
        let pins: [(ChromeFinish, ChromeColor, Double, ChromeColor)] = [
            (.gold, color(0x959DAA), 1, color(0xE1B653)),
            (.roseGold, color(0x6C7581), 1, color(0xAD4F3D)),
            (.blue, color(0xFFFFFF), 1, color(0xA8C4E6)),
            (.green, color(0xD3D8DE), 0.75, color(0xB7D6CA)),
            (.red, color(0xAAB2BD), 0.85, color(0xD56B76)),
            (.gold, color(0xC9CED5), 0.85, color(0xE9D5A8)),
            (.blue, color(0x7D8592), 0.75, color(0x4A78B1)),
            (.roseGold, color(0x1B1E23), 1, color(0x2C140F)),
            (.green, color(0x5D6672), 1, color(0x3B7E64)),
            (.red, color(0x2B3038), 0.75, color(0x2C0F12)),
            (.gold, ChromeColor(red: 255, green: 255, blue: 255, opacity: 0.95), 1,
             ChromeColor(red: 239, green: 216, blue: 162, opacity: 0.95)),
            (.blue, ChromeColor(red: 90, green: 97, blue: 108, opacity: 0.55), 1,
             ChromeColor(red: 40, green: 84, blue: 137, opacity: 0.55)),
        ]
        for (finish, stop, strength, expected) in pins {
            #expect(finish.tint(stop, strength: strength) == expected, "\(finish) \(stop) at \(strength)")
        }
    }

    /// The style applies each part's strength: the big number and the wordmarks at full, small chrome and the category
    /// symbols at 75 %, the bar's metal at 85 %.
    @Test func eachPartTakesItsStrength() {
        let gold = ChromeStyle(theme: .dark, level: .numberAndGraph, finish: .gold)
        #expect(gold.big.layers[0].stops[3].color == color(0xE1B653))
        #expect(gold.big.layers[1].stops[1].color == ChromeColor(red: 239, green: 216, blue: 162, opacity: 0.95))
        #expect(ChromeStyle(theme: .wine, level: .strong, finish: .roseGold).big.layers[0].stops[3].color == color(0xAD4F3D))
        #expect(ChromeStyle(theme: .dark, level: .strong, finish: .blue).glyph.stops[2].color == color(0x4A78B1))
        #expect(ChromeStyle(theme: .dark, level: .strong, finish: .red).barShades[0].stops[2].color == color(0xD56B76))
        #expect(ChromeStyle(theme: .dark, level: .strong, finish: .gold).barShades[1].stops[1].color == color(0xE9D5A8))
        #expect(ChromeStyle(theme: .light, level: .numberAndGraph, finish: .roseGold).big.layers[0].stops[6].color
                    == color(0x2C140F))
        #expect(ChromeStyle(theme: .light, level: .numberAndGraph, finish: .green).big.layers[0].stops[2].color == color(0x3B7E64))
    }

    // MARK: scope, level, theme

    /// Number and name: the big number and both wordmarks take the finish; every other part stays silver.
    @Test func numberAndNameTintsOnlyTheNumberAndTheName() {
        let all = ChromeStyle(theme: .dark, finish: .gold, scope: .everything)
        let some = ChromeStyle(theme: .dark, finish: .gold, scope: .numberAndName)
        let silver = ChromeStyle(theme: .dark)
        #expect(some.big == all.big && some.word == all.word && some.name == all.name)
        #expect(some.big != silver.big)
        #expect(some.small == silver.small && some.glyph == silver.glyph && some.icon == silver.icon)
        #expect(some.tabLine == silver.tabLine && some.wire == silver.wire && some.dot == silver.dot)
        #expect(some.barShades == silver.barShades && some.barRest == silver.barRest)
        #expect(all.small != silver.small && all.barShades != silver.barShades)
    }

    /// Strong and Number and graph are two sets of stops: Wine has the dark values, light mode graphite.
    @Test func levelsAndThemesPickTheirParts() {
        let strong = ChromeStyle(theme: .dark)
        #expect(strong.level == .strong && strong.finish == .silver && strong.scope == .everything)
        #expect(strong.big.layers[0].stops.map(\.color.hex)
                    == [0xFFFFFF, 0xF5F7F9, 0xB7BEC8, 0x6C7581, 0xA3ABB6, 0xEEF1F4, 0xFFFFFF])
        #expect(ChromeStyle(theme: .dark, level: .numberAndGraph).big.layers[0].stops[3].color.hex == 0x959DAA)
        #expect(ChromeStyle(theme: .light).big.layers[0].stops.first?.color.hex == 0x1B1E23, "graphite")
        for level in ChromeLevel.allCases {
            let wine = ChromeStyle(theme: .wine, level: level), dark = ChromeStyle(theme: .dark, level: level)
            #expect(wine.big == dark.big, "\(level)")
            if level == .numberAndGraph {
                // Its flat parts are each theme's own steel, so Wine's text parts differ from dark's.
                #expect(wine.small.layers.first?.stops.first?.color == ChromeTheme.wine.steel)
                #expect(dark.name.layers.first?.stops.first?.color == ChromeTheme.dark.steel)
            } else {
                #expect(wine.small == dark.small && wine.name == dark.name, "\(level)")
                #expect(wine.barShades == dark.barShades, "Wine's bar is the dark silver metal")
            }
        }
        // Every fill has its metal; the text parts have their light over it.
        for style in [strong, ChromeStyle(theme: .light)] {
            #expect(style.big.layers.count == 2 && style.small.layers.count == 2 && style.name.layers.count == 2)
            #expect(style.word.layers.count == 1 && style.barShades.count == 4)
        }
    }

    /// The bar's light is half as strong in light mode; the graph's area takes the finish.
    @Test func theBarAndTheGraphFollowTheTheme() {
        #expect(ChromeStyle(theme: .dark).barSweep.stops[1].color.opacity == 0.38)
        #expect(ChromeStyle(theme: .light).barSweep.stops[1].color.opacity == 0.19)
        #expect(ChromeStyle(theme: .dark, finish: .gold).barSweep == ChromeStyle(theme: .dark).barSweep, "untinted")
        #expect(ChromeStyle(theme: .dark).graphArea == ChromeColor(red: 220, green: 228, blue: 240, opacity: 0.2))
        #expect(ChromeStyle(theme: .dark, finish: .gold).graphArea
                    == ChromeFinish.gold.tint(ChromeColor(red: 220, green: 228, blue: 240, opacity: 0.2), strength: 1))
        #expect(ChromeStyle(theme: .wine).graphHighlight.opacity == 0.7 && ChromeStyle(theme: .light).graphHighlight.opacity == 0.35)
    }

    // MARK: drawing

    /// A stop past the end becomes the colour the gradient has there, as CSS draws it.
    @Test func stopsPastTheEndAreCut() {
        let name = ChromeGradient(axis: .angle(177), stops: [
            ChromeStop(color: color(0xFFFFFF), location: 0), ChromeStop(color: color(0xE3E7EB), location: 0.26),
            ChromeStop(color: color(0x9AA2AD), location: 0.56),
            ChromeStop(color: ChromeColor(red: 90, green: 97, blue: 108, opacity: 0.55), location: 0.84),
            ChromeStop(color: ChromeColor(red: 127, green: 127, blue: 127, opacity: 0.12), location: 1.16),
        ])
        #expect(name.stops.last?.location == 1.16)
        let clipped = name.clippedStops
        #expect(clipped.map(\.location) == [0, 0.26, 0.56, 0.84, 1])
        let end = clipped[4].color
        #expect(abs(end.opacity - 0.335) < 0.0001 && end.red == 97 && end.green == 102)
        #expect(ChromeStyle(theme: .dark).small.layers[0].clippedStops == ChromeStyle(theme: .dark).small.layers[0].stops)
    }

    /// A CSS angle on a box: its line through the middle, as long as the box's extent along it, so its ends meet the
    /// corners' perpendiculars.
    @Test func cssAnglesLandAsCSSLaysThem() {
        func near(_ a: UnitPoint, _ b: UnitPoint) -> Bool { abs(a.x - b.x) < 0.0005 && abs(a.y - b.y) < 0.0005 }
        let down = ChromeAngle.points(180, in: CGSize(width: 300, height: 80))
        #expect(near(down.start, .top) && near(down.end, .bottom))
        let right = ChromeAngle.points(90, in: CGSize(width: 200, height: 100))
        #expect(near(right.start, .leading) && near(right.end, .trailing))
        let diagonal = ChromeAngle.points(135, in: CGSize(width: 100, height: 100))
        #expect(near(diagonal.start, .topLeading) && near(diagonal.end, .bottomTrailing))
        let sweep = ChromeAngle.points(105, in: CGSize(width: 300, height: 80))
        #expect(near(sweep.start, UnitPoint(x: 0.00016, y: -0.00224)) && near(sweep.end, UnitPoint(x: 0.99984, y: 1.00224)))
        let empty = ChromeAngle.points(180, in: .zero)
        #expect(near(empty.start, .top) && near(empty.end, .bottom), "an unmeasured box as a square")
    }

    @Test func theTabTakesTheIconsLightMetal() {
        #expect(ChromeStyle(theme: .dark).icon.stops[1].color.hex == 0xE6E9ED)
        #expect(ChromeStyle(theme: .light).icon.stops[1].color.hex == 0x4B535E)
    }

    /// The clear glass is almost no fill with a light rim: dark and Wine share it, light mode has a whiter one with a
    /// shadow on the wall, and no finish or level changes it.
    @Test func theClearGlassFollowsTheThemeOnly() {
        let dark = ChromeStyle(theme: .dark).glass
        #expect(dark.fill.stops.map(\.color) == [ChromeColor(red: 240, green: 245, blue: 255, opacity: 0.035),
                                                 ChromeColor(red: 240, green: 245, blue: 255, opacity: 0.008)])
        #expect(dark.topLine.opacity == 0.30 && dark.bottomLine.opacity == 0.07 && dark.glow.opacity == 0.04)
        #expect(dark.rim.axis == .angle(160) && dark.rim.stops.map(\.color.opacity) == [0.62, 0.13, 0.04, 0.34])
        #expect(dark.rim.stops.map(\.location) == [0, 0.26, 0.6, 1] && dark.shadows.isEmpty)
        #expect(ChromeStyle(theme: .wine).glass == dark)
        #expect(ChromeStyle(theme: .dark, level: .numberAndGraph, finish: .gold).glass == dark, "not tinted")

        let light = ChromeStyle(theme: .light).glass
        #expect(light.fill.stops.map(\.color.opacity) == [0.9, 0.7] && light.topLine == color(0xFFFFFF))
        #expect(light.bottomLine.opacity == 0 && light.glow.opacity == 0)
        #expect(light.shadows.map(\.blur) == [2, 18] && light.shadows.map(\.y) == [1, 6])
        #expect(ChromeStyle(theme: .light, finish: .red).glass == light)

    }

    // MARK: the stored choices

    @Test func storedChoicesReadLeniently() {
        #expect(ChromeChoice.finish(nil) == .silver && ChromeChoice.finish("roseGold") == .roseGold)
        #expect(ChromeChoice.finish("platinum") == .silver)
        #expect(ChromeChoice.scope(nil) == .numberAndName && ChromeChoice.scope("everything") == .everything)
        #expect(ChromeChoice.level(nil) == .numberAndGraph && ChromeChoice.level("subtle") == .numberAndGraph, "no longer offered")
        #expect(ChromeChoice.level("numberAndGraph") == .numberAndGraph)
        #expect(ChromeChoice.level("x") == .numberAndGraph && ChromeChoice.level("strong") == .strong)
        #expect(ChromeChoice.icons(nil) == .steel && ChromeChoice.icons("steel") == .steel)
        #expect(ChromeFinish.allCases == [.silver, .gold, .roseGold, .blue, .green, .red])
        #expect(Set([ChromeChoice.finishKey, ChromeChoice.scopeKey, ChromeChoice.levelKey, ChromeChoice.iconsKey]).count == 4)
    }

    @Test func theNamesInBothLanguages() {
        AppLanguage.$scoped.withValue(.english) {
            #expect(ChromeFinish.allCases.map(\.name) == ["Silver", "Gold", "Rose gold", "Blue", "Green", "Red"])
            #expect(ChromeScope.allCases.map(\.name) == ["Everything", "Number and name"])
            #expect(ChromeLevel.allCases.map(\.name) == ["Everywhere", "Number and graph only"])
            #expect(CategoryIconStyle.allCases.map(\.name) == ["Steel", "Colour"])
        }
        AppLanguage.$scoped.withValue(.german) {
            #expect(ChromeFinish.allCases.map(\.name) == ["Silber", "Gold", "Roségold", "Blau", "Grün", "Rot"])
            #expect(ChromeScope.allCases.map(\.name) == ["Alles", "Zahl und Name"])
            #expect(ChromeLevel.allCases.map(\.name) == ["Überall", "Nur Zahl und Kurve"])
            #expect(CategoryIconStyle.allCases.map(\.name) == ["Stahl", "Farbig"])
        }
    }
}

/// The chrome a person who never chose sees, and a stored choice kept as it is.
struct ChromeDefaultsTests {
    private func isFlat(_ gradient: ChromeGradient) -> Bool { Set(gradient.stops.map(\.color)).count == 1 }

    @Test func nothingStoredUsesChromeOnNumberAndGraphWithTheFinishOnNumberAndName() {
        #expect(ChromeChoice.level(nil) == .numberAndGraph && ChromeChoice.scope(nil) == .numberAndName)
        #expect(ChromeChoice.level("unknown") == .numberAndGraph && ChromeChoice.scope("unknown") == .numberAndName)
        #expect(ChromeChoice.level("strong") == .strong && ChromeChoice.level("subtle") == .numberAndGraph)
        #expect(ChromeChoice.scope("everything") == .everything)
    }

    @Test func nothingStoredUsesSteelAndStoredColourIsKept() {
        #expect(ChromeChoice.icons(nil) == .steel && ChromeChoice.icons("unknown") == .steel)
        #expect(ChromeChoice.icons("colour") == .colour)
    }

    /// Only the big numbers and the graph's line and dot are metal; text, the tab line and symbols are flat steel, the
    /// bar flat without its light and edges.
    @Test(arguments: [ChromeTheme.dark, .light, .wine])
    func numberAndGraphKeepsMetalOnTheBigNumberAndTheGraphLineOnly(theme: ChromeTheme) {
        let style = ChromeStyle(theme: theme, level: .numberAndGraph, finish: .silver, scope: .numberAndName)
        #expect(!style.big.layers.allSatisfy(isFlat) && !isFlat(style.wire) && !isFlat(style.dot))
        for fill in [style.small, style.word, style.name, style.tabLine] {
            #expect(fill.layers.count == 1 && fill.layers.allSatisfy(isFlat))
            #expect(fill.layers.first?.stops.first?.color == theme.steel)
        }
        #expect(isFlat(style.icon) && isFlat(style.glyph) && style.icon.stops.first?.color == theme.steel)
        #expect((style.barShades + [style.barRest]).allSatisfy(isFlat))
        #expect(style.barSweep.stops.allSatisfy { $0.color.opacity == 0 })
        #expect(style.barTopEdge.opacity == 0 && style.barBottomEdge.opacity == 0)
    }

    /// The flat parts' steel is the look's steel token.
    @Test func flatSteelIsTheSteelToken() {
        for (theme, look) in [(ChromeTheme.dark, WindowLook.dark), (.light, .light), (.wine, .extra)] {
            let token = UIColor(AresiumColor.steel.color(look))
                .resolvedColor(with: UITraitCollection(userInterfaceStyle: look == .light ? .light : .dark))
            #expect(UIColor(theme.steel.color).cgColor.components?.prefix(3).map { ($0 * 255).rounded() }
                    == token.cgColor.components?.prefix(3).map { ($0 * 255).rounded() })
        }
    }
}
