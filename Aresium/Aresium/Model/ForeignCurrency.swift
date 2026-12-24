import Foundation

/// Amounts in a currency other than the home currency, with its code and its own decimals, in the app's language.
nonisolated enum ForeignMoney {
    /// A payment's amount: in the home currency (or without one) as `Money` writes it, in any other with its code.
    static func payment(_ value: Double, currency: String?, home: HomeCurrency = .current,
                        language: AppLanguage = .current) -> String {
        guard let currency, currency != home.code else {
            return Money.transaction(value, currency: home, language: language)
        }
        return signed(value, code: currency, language: language)
    }

    static func signed(_ value: Double, code: String, language: AppLanguage = .current) -> String {
        (value < 0 ? "−" : "+") + amount(abs(value), code: code, language: language)
    }

    static func amount(_ value: Double, code: String, language: AppLanguage = .current) -> String {
        let code = key(code)
        if isCode(code) {
            return value.formatted(.currency(code: code).presentation(.isoCode).locale(language.currencyLocale))
        }
        return value.formatted(.number.precision(.fractionLength(2)).locale(language.locale)) + after(code)
    }

    /// A sum (`ForeignCurrencyRow.Sum`), written as `amount` writes one payment's.
    static func amount(_ value: Decimal, code: String, language: AppLanguage = .current) -> String {
        let code = key(code)
        if isCode(code) {
            return value.formatted(.currency(code: code).presentation(.isoCode).locale(language.currencyLocale))
        }
        return value.formatted(.number.precision(.fractionLength(2)).locale(language.locale)) + after(code)
    }

    static func decimal(_ value: Double) -> Decimal {
        Decimal(string: value.description, locale: Locale(identifier: "en_US_POSIX")) ?? .nan
    }

    /// After text that is no code: the text, or "¤", the sign for a currency not given.
    private static func after(_ code: String) -> String { "\u{a0}" + (code.isEmpty ? "¤" : code) }

    /// The code a payment's currency is counted under: trimmed, and in capitals when it is three letters ("chf" is CHF).
    static func key(_ code: String) -> String {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        return isCode(trimmed) ? trimmed.uppercased() : trimmed
    }

    private static func isCode(_ text: String) -> Bool {
        text.count == 3 && text.allSatisfy { $0.isASCII && $0.isLetter }
    }
}

/// The month's payments not in euros as a row of "Not counted": "Foreign currency", what that means, and the sum of each
/// currency in that currency, never a euro number.
nonisolated struct ForeignCurrencyRow: Equatable {
    /// One currency's payments in the month: what came in minus what went out, added as decimals
    /// (`ForeignMoney.decimal`), so no rounding comes from adding up, every minor digit the currency has stays (the
    /// Bahraini dinar has three, the Chilean UF four), and no amount, however large, can crash the adding.
    struct Sum: Equatable, Identifiable {
        let code: String
        let amount: Decimal
        var id: String { code }

        func text(language: AppLanguage = .current) -> String {
            let text = ForeignMoney.amount(amount.magnitude, code: code, language: language)
            return amount > 0 ? "+" + text : text
        }
    }

    /// By code, A to Z.
    let sums: [Sum]

    /// nil without a payment not in euros.
    init?(payments: [Transaction]) {
        var amounts: [String: Decimal] = [:]
        for payment in payments {
            guard let mark = payment.uncountedCurrency else { continue }
            amounts[ForeignMoney.key(mark.code), default: 0] += ForeignMoney.decimal(payment.amount)
        }
        guard !amounts.isEmpty else { return nil }
        sums = amounts.keys.sorted().map { Sum(code: $0, amount: amounts[$0]!) }
    }

    /// "Foreign currency" / "Fremdwährung": the row's name, and its list's title.
    static func title(language: AppLanguage = .current) -> String { language.string("Foreign currency") }

    /// "Not in euros, so in no total", "Not in GBP, so in no total": the row's line.
    static func caption(home: HomeCurrency = .current, language: AppLanguage = .current) -> String {
        home == .euro ? language.string("Not in euros, so in no total")
            : language.string("Not in \(home.code), so in no total")
    }

    /// The row's tile and its list's header icon: a globe in the quiet grey of Own transfers.
    static func tile(catalog: CategoryCatalog? = nil, language: AppLanguage = .current) -> Category {
        let color = catalog?.look(CategoryCatalog.ownTransfers).color ?? "#B8BEC7" // Engine's Own transfers.
        return Category(name: title(language: language), icon: "Globe", color: color, kind: .transfer)
    }
}

extension Transaction {
    nonisolated func foreignLine(language: AppLanguage = .current) -> String {
        [CategoryName.shown(categoryName, language: language), accountName].compactMap { $0 }
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
