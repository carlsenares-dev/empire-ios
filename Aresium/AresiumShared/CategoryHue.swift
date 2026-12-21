import Foundation

nonisolated struct CategoryHue: Equatable, Sendable {
    struct RGB: Hashable, Sendable {
        let red: Double
        let green: Double
        let blue: Double

        init(_ value: UInt32) {
            self.init(red: Double((value >> 16) & 255) / 255,
                      green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
        }

        init(red: Double, green: Double, blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }

        init?(_ stored: String) {
            let digits = stored.hasPrefix("#") ? stored.dropFirst() : stored[...]
            guard digits.utf8.count == 6,
                  digits.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }),
                  let value = UInt32(digits, radix: 16) else { return nil }
            self.init(value)
        }
    }

    let light: RGB
    let dark: RGB

    static let slate = CategoryHue(light: RGB(0x707986), dark: RGB(0x969FAC))

    /// The stored colour, adjusted for contrast and brought into the sRGB gamut in each appearance.
    static func of(_ stored: String?) -> CategoryHue {
        guard let stored, let rgb = RGB(stored) else { return .slate }
        let colour = oklch(rgb)
        let neutral = colour.chroma < 0.04
        let lightness = min(0.82, max(neutral ? 0.55 : 0.62, colour.lightness))
        let chroma = min(neutral ? 0.02 : 0.15, colour.chroma)
        let dark = lightness == colour.lightness && chroma == colour.chroma ? rgb : srgb(lightness, chroma, colour.angle)
        return CategoryHue(light: srgb(lightness - 0.125, chroma, colour.angle), dark: dark)
    }

    private static func srgb(_ lightness: Double, _ chroma: Double, _ angle: Double) -> RGB {
        let radians = angle * .pi / 180
        func channels(at chroma: Double) -> [Double] {
            let a = chroma * cos(radians), b = chroma * sin(radians)
            let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
            let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
            let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
            return [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                    -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s]
        }
        let full = channels(at: chroma)
        let rgb: [Double]
        if full.allSatisfy({ (0.0...1.0).contains($0) }) {
            rgb = full
        } else {
            var low = 0.0, high = chroma
            for _ in 0..<24 {
                let middle = (low + high) / 2
                if channels(at: middle).allSatisfy({ (0.0...1.0).contains($0) }) {
                    low = middle
                } else {
                    high = middle
                }
            }
            rgb = channels(at: low)
        }
        func encode(_ channel: Double) -> Double {
            channel <= 0.0031308 ? 12.92 * channel : 1.055 * pow(channel, 1 / 2.4) - 0.055
        }
        return RGB(red: encode(rgb[0]), green: encode(rgb[1]), blue: encode(rgb[2]))
    }

    /// The lightness, chroma and hue angle in OKLCH (Björn Ottosson's Oklab, from sRGB).
    static func oklch(_ colour: RGB) -> (lightness: Double, chroma: Double, angle: Double) {
        func linear(_ part: Double) -> Double {
            part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
        }
        let (r, g, b) = (linear(colour.red), linear(colour.green), linear(colour.blue))
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        let angle = atan2(bb, a) * 180 / .pi
        let lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        return (lightness, hypot(a, bb), angle < 0 ? angle + 360 : angle)
    }
}
