import Foundation

/// The words around an amount typed in a currency of its own: the euro has its own texts, every other currency is named
/// by its code, which fits into a sentence of either language. Pure, so tests pin both.
nonisolated enum HomeWords {
    /// A field's label: "Amount in euros", "Amount in CHF".
    static func amount(in code: String, language: AppLanguage = .current) -> String {
        isEuro(code) ? language.string("Amount in euros") : language.string("Amount in \(CountedCurrency.code(code))")
    }

    /// What Save waits for while the field is empty.
    static func typeCost(in code: String, language: AppLanguage = .current) -> String {
        isEuro(code) ? language.string("Type what it cost in euros.")
            : language.string("Type what it cost in \(CountedCurrency.code(code)).")
    }

    /// Why an amount with decimals can't be saved: "JPY has no decimals."
    static func noDecimals(in code: String, language: AppLanguage = .current) -> String {
        language.string("\(CountedCurrency.code(code)) has no decimals.")
    }

    private static func isEuro(_ code: String) -> Bool { HomeCurrency.euro.counts(code) }
}
