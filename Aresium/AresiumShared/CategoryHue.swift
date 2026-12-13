import Foundation

nonisolated enum CategoryHue: String, CaseIterable, Sendable {
    case rose, red, orange, amber, yellow, lime, green, teal, cyan, blue, indigo, violet, magenta, slate

    /// Where the hue stands on the OKLCH colour wheel, in degrees (slate has none).
    var angle: Double? {
        switch self {
        case .rose: 8
        case .red: 30
        case .orange: 52
        case .amber: 70
        case .yellow: 84
        case .lime: 128
        case .green: 150
        case .teal: 182
        case .cyan: 214
        case .blue: 252
        case .indigo: 280
        case .violet: 305
        case .magenta: 342
        case .slate: nil
        }
    }

    var light: String {
        switch self {
        case .rose: "B75C6F"
        case .red: "B95F51"
        case .orange: "B26430"
        case .amber: "A76902"
        case .yellow: "987004"
        case .lime: "5F812B"
        case .green: "36884D"
        case .teal: "038779"
        case .cyan: "088599"
        case .blue: "3E7CBD"
        case .indigo: "6E71C0"
        case .violet: "8D68B5"
        case .magenta: "AD5F91"
        case .slate: "707986"
        }
    }

    var dark: String {
        switch self {
        case .rose: "DF8395"
        case .red: "E18577"
        case .orange: "D98C5B"
        case .amber: "CE9249"
        case .yellow: "C19941"
        case .lime: "86A958"
        case .green: "62AE74"
        case .teal: "25B09F"
        case .cyan: "20ACC6"
        case .blue: "66A2E3"
        case .indigo: "9298E6"
        case .violet: "B28EDB"
        case .magenta: "D385B7"
        case .slate: "969FAC"
        }
    }

    static let greyChroma = 0.09

    static let drawnApart: [String: CategoryHue] = ["26E07A": .teal, "4FC3F7": .blue, "10DBAE": .lime]

    /// The hue a stored colour (`#RRGGBB`) is drawn in: one of `drawnApart`, else the nearest on the wheel, slate for greys,
    /// for none (nil) and for anything that isn't such a colour.
    static func of(_ stored: String?) -> CategoryHue {
        guard let stored else { return .slate }
        let digits = (stored.hasPrefix("#") ? String(stored.dropFirst()) : stored).uppercased()
        if let apart = drawnApart[digits] { return apart }
        guard let (chroma, angle) = oklch(stored), chroma >= greyChroma else { return .slate }
        func distance(_ hue: CategoryHue) -> Double {
            guard let centre = hue.angle else { return .infinity }
            let apart = abs(centre - angle).truncatingRemainder(dividingBy: 360)
            return min(apart, 360 - apart)
        }
        return allCases.min { distance($0) < distance($1) } ?? .slate
    }

    /// A `#RRGGBB` colour's chroma and hue angle in OKLCH (Björn Ottosson's Oklab, from sRGB); nil if it is no such colour.
    static func oklch(_ stored: String) -> (chroma: Double, angle: Double)? {
        let digits = stored.hasPrefix("#") ? String(stored.dropFirst()) : stored
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        func linear(_ shift: UInt32) -> Double {
            let part = Double((value >> shift) & 0xFF) / 255
            return part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
        }
        let (r, g, b) = (linear(16), linear(8), linear(0))
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        let angle = atan2(bb, a) * 180 / .pi
        return (hypot(a, bb), angle < 0 ? angle + 360 : angle)
    }
}
