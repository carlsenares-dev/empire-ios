import Foundation

/// A Month card's amount, short enough that both cards keep one size for every month: below €10,000 whole euros (an
/// amount under €1 with its cents, `Money.totalOrCents`); from there in thousands with one decimal ("126,6 Tsd. €",
/// "€126.6K"); from a million in millions, with two decimals below ten ("1,24 Mio. €", "€1.24M") and one from there;
/// from a billion likewise in billions. Each unit starts where the one below it would round up to a thousand of it. The
/// number and its unit stand apart, so the card can set the unit in smaller type.
nonisolated enum ShortAmount {
    struct Parts: Equatable {
        /// Before the number: in English the currency ("€") once the unit is shown, else nothing.
        var lead = ""
        var number: String
        /// After the number: in German the unit and the currency (" Tsd. €"), in English the unit ("K").
        var unit = ""
        /// The amount as one text.
        var text: String { lead + number + unit }
    }

    static func parts(_ value: Double, language: AppLanguage = .current) -> Parts {
        let size = abs(value)
        // From €9,999.50 whole euros would read 10,000, so the short form starts there.
        guard size >= 9_999.5 else { return Parts(number: Money.totalOrCents(size, language: language)) }
        let (scale, unit): (Double, String) = if size >= 999_950_000 {
            (1e9, language.string(LocalizedStringResource("Card amount: billions", defaultValue: "B")))
        } else if size >= 999_950 {
            (1e6, language.string(LocalizedStringResource("Card amount: millions", defaultValue: "M")))
        } else {
            (1e3, language.string(LocalizedStringResource("Card amount: thousands", defaultValue: "K")))
        }
        let scaled = size / scale
        let formatter = NumberFormatter()
        formatter.locale = language.locale
        formatter.numberStyle = .decimal
        formatter.roundingMode = .halfUp
        let digits = scale > 1e3 && scaled < 9.995 ? 2 : 1
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        let number = formatter.string(from: NSNumber(value: scaled)) ?? String(scaled)
        return language == .german ? Parts(number: number, unit: "\u{a0}" + unit + "\u{a0}€")
            : Parts(lead: "€", number: number, unit: unit)
    }
}
