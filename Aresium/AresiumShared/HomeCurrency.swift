import Foundation
import Synchronization

/// The currency a store adds up in. Payments in any other currency are listed, never converted. Amounts are counted in
/// hundredths of the currency, also where it has no decimals.
nonisolated struct HomeCurrency: Hashable, Sendable {
    /// ISO 4217, in capitals.
    let code: String
    /// The digits after the decimal separator: 0 or 2 (3 only in `digits(of:)`).
    let decimals: Int

    /// nil unless the engine can count in it (its `HOME_CURRENCIES`); spaces around the code and its case don't matter.
    init?(_ code: String) {
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let decimals = Self.table[code] else { return nil }
        self.init(code: code, decimals: decimals)
    }

    private init(code: String, decimals: Int) {
        self.code = code
        self.decimals = decimals
    }

    static let euro = HomeCurrency(code: "EUR", decimals: 2)

    /// How amounts in this currency are typed: by its own decimals, or like euros where they aren't known. The currencies
    /// with three decimals are never a home currency; this is only for typing.
    static func digits(of code: String) -> HomeCurrency {
        thousandths.contains(code) ? HomeCurrency(code: code, decimals: 3) : HomeCurrency(code) ?? .euro
    }

    /// The engine's codes with three decimals, also where the platform writes fewer (IQD).
    private static let thousandths: Set<String> = ["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"]

    /// Every home currency, by code.
    static let all = table.map { HomeCurrency(code: $0.key, decimals: $0.value) }.sorted { $0.code < $1.code }

    /// The region's currency, or the euro where there is no region or its currency can't be a home currency.
    static func of(region: Locale.Region?) -> HomeCurrency {
        guard let region else { return .euro }
        var components = Locale.Components(languageCode: .english)
        components.region = region
        return Locale(components: components).currency.flatMap { HomeCurrency($0.identifier) } ?? .euro
    }

    // MARK: the one the app adds up in now

    /// What the app adds up in now: the euro until `show(_:)` names another.
    static var current: HomeCurrency { scoped ?? screen.currency }

    /// From now on amounts are written and read in this currency.
    static func show(_ currency: HomeCurrency) { screen.show(currency) }

    /// Holds what `show(_:)` was told last.
    nonisolated final class Screen: Sendable {
        private let shown = Mutex(HomeCurrency.euro)
        var currency: HomeCurrency { shown.withLock { $0 } }
        fileprivate func show(_ currency: HomeCurrency) { shown.withLock { $0 = currency } }
    }

    /// The app has this one. Tests give code that calls `show` one of its own, as they run side by side:
    /// `HomeCurrency.$screen.withValue(HomeCurrency.Screen()) { … }`.
    @TaskLocal static var screen = Screen()

    /// Tests: the currency `current` gives inside `HomeCurrency.$scoped.withValue(…) { … }`, for that code only (tests
    /// run side by side; `show` would change it for all of them). The app never sets it.
    @TaskLocal static var scoped: HomeCurrency?

    // MARK: how it is written

    /// "Swiss Franc" / "Schweizer Franken".
    func name(language: AppLanguage = .current) -> String { Self.name(of: code, language: language) }

    /// The platform's name for a currency's code: in the language, else in English, else the code.
    static func name(of code: String, language: AppLanguage = .current) -> String {
        language.locale.localizedString(forCurrencyCode: code)
            ?? AppLanguage.english.locale.localizedString(forCurrencyCode: code) ?? code
    }

    /// "£", "CHF", "kr".
    func symbol(language: AppLanguage = .current) -> String { mark(language: language).symbol }

    /// The symbol, and what stands between it and the number: nothing in "£5", a no-break space in "CHF 5" and "5 £".
    struct Mark: Equatable, Sendable {
        let symbol: String
        let space: String
    }

    /// As the platform writes the currency in the language, kept once read.
    func mark(language: AppLanguage = .current) -> Mark {
        let key = MarkKey(code: code, language: language)
        if let known = Self.marks.withLock({ $0[key] }) { return known }
        let mark = platformMark(language: language)
        Self.marks.withLock { $0[key] = mark }
        return mark
    }

    private func platformMark(language: AppLanguage) -> Mark {
        let text = 1.formatted(.currency(code: code).presentation(.narrow).locale(language.currencyLocale).attributed)
        guard let place = text.runs.first(where: { $0.numberSymbol == .currency })?.range else {
            return Mark(symbol: code, space: "\u{a0}")
        }
        let around = language == .german ? text.characters[..<place.lowerBound].reversed().map { $0 }
            : text.characters[place.upperBound...].map { $0 }
        return Mark(symbol: String(text.characters[place]), space: String(around.prefix { $0.isWhitespace }))
    }

    private struct MarkKey: Hashable {
        let code: String
        let language: AppLanguage
    }
    private static let marks = Mutex<[MarkKey: Mark]>([:])

    /// Half the smallest amount shown: anything smaller reads as zero.
    var smallestShown: Double { decimals == 0 ? 0.5 : 0.005 }

    /// The symbol of the Coins category: a coin with the currency's sign, or a banknote where there is none.
    var coinsSymbol: String {
        if self == .euro { return "eurosign.circle" }
        return switch symbol(language: .english) {
        case "£": "sterlingsign.circle"
        case "$": "dollarsign.circle"
        case "¥": "yensign.circle"
        case "₹": "indianrupeesign.circle"
        case "CHF": "francsign.circle"
        default: "banknote"
        }
    }

    // MARK: the table

    /// The engine's `HOME_CURRENCIES` with their decimals. The widget can't ask the engine, so they are written here.
    private static let table: [String: Int] = {
        let whole = """
        BIF CLP DJF GNF ISK JPY KMF KRW PYG RWF UGX VND VUV XAF XOF XPF
        """
        let hundredths = """
        AED AMD AOA ARS AUD AWG AZN BAM BBD BDT BMD BND BOB BRL BSD BTN BWP BYN BZD CAD CDF CHF CNY CRC CUP CVE
        CZK DKK DOP DZD EGP ERN ETB EUR FJD FKP GBP GEL GHS GIP GMD GTQ GYD HKD HNL HTG ILS INR JMD KES KGS KHR
        KYD KZT LKR LRD LSL MAD MDL MKD MNT MOP MRU MUR MVR MWK MXN MYR MZN NAD NGN NIO NOK NPR NZD PAB PEN PGK
        PHP PLN QAR RON RUB SAR SBD SCR SDG SEK SGD SHP SLE SRD SSP STN SVC SZL THB TJS TMT TOP TRY TTD TWD TZS
        UAH USD UYU UZS VED VES WST XCD XCG ZAR ZMW ZWG
        """
        func codes(_ text: String, decimals: Int) -> [(String, Int)] {
            text.split(whereSeparator: \.isWhitespace).map { (String($0), decimals) }
        }
        return Dictionary(uniqueKeysWithValues: codes(whole, decimals: 0) + codes(hundredths, decimals: 2))
    }()
}
