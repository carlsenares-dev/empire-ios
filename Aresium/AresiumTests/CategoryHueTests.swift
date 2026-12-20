import Testing
@testable import Aresium

struct CategoryHueTests {
    @Test func aColourInTheBandKeepsItsDarkRGBAndLightLowersLightness() {
        let stored = "#668CB0"
        let pair = CategoryHue.of(stored)
        #expect(pair.dark == CategoryHue.RGB(0x668CB0))
        let dark = CategoryHue.oklch(pair.dark)
        let light = CategoryHue.oklch(pair.light)
        #expect(abs(dark.lightness - light.lightness - 0.125) < 0.003)
        #expect(abs(dark.angle - light.angle) < 2)
    }

    @Test func aGreyStaysGrey() {
        let pair = CategoryHue.of("#999999")
        #expect(pair.dark == CategoryHue.RGB(0x999999))
        #expect(CategoryHue.oklch(pair.light).chroma < 0.000001)
    }

    @Test func aNeonColourIsBroughtIntoTheBand() {
        let pair = CategoryHue.of("#00FF00")
        let dark = CategoryHue.oklch(pair.dark)
        let light = CategoryHue.oklch(pair.light)
        #expect(abs(dark.lightness - 0.82) < 0.003)
        #expect(dark.chroma < 0.153 && light.chroma < 0.153)
        #expect(abs(dark.lightness - light.lightness - 0.125) < 0.003)
    }

    @Test(arguments: [nil, "", "#123", "#ZZZZZZ", "+88888"] as [String?])
    func missingAndInvalidColoursUseSlate(_ stored: String?) {
        #expect(CategoryHue.of(stored) == CategoryHue(light: .init(0x707986), dark: .init(0x969FAC)))
    }

    @Test func paletteColoursDrawDifferently() {
        let categories = [
            "#349D62", "#A9C4FC", "#F1B77E", "#04C5B5", "#6880D4", "#A37693", "#37AAE3",
            "#9BD69C", "#CA723C", "#EB9DBB", "#B0B246", "#2196A7", "#D07EBE", "#D5848A",
            "#9D96D0", "#C19D74", "#D67069", "#9D9E42", "#9372C8", "#9CB485", "#4EBDF7",
            "#E9ADE3", "#A87DC7", "#B88FE6", "#74B3A2", "#9283DC", "#CAAD71", "#D99256",
            "#D6749C", "#C46183", "#40C5D9", "#BFABE6", "#5ACA94", "#A86AB6", "#4DA399",
            "#69CEE6", "#3B93D5", "#94C5A4", "#F0A8A7", "#99A9D8", "#C0727E", "#9A9FA6",
            "#767B80", "#B8BEC7",
        ]
        let own = ["#C78B28", "#6799B7", "#8B8C14", "#A8855D", "#7AB05A", "#77B6CA", "#7AABFC", "#70D9CC"]
        #expect(OwnCategoryLook.colors == own)
        let stored = Set(categories + own)
        let pairs = stored.map(CategoryHue.of)
        func pixel(_ rgb: CategoryHue.RGB) -> [Int] {
            [rgb.red, rgb.green, rgb.blue].map { Int(($0 * 255).rounded()) }
        }
        #expect(Set(pairs.map { pixel($0.light) }).count == stored.count)
        #expect(Set(pairs.map { pixel($0.dark) }).count == stored.count)
    }
}
