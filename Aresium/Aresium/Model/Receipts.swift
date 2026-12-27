import Foundation

/// A stored receipt as a value (also its shape in an export, schema version 2; schema 3 adds `direction`, `kind`,
/// `paidFrom` and `shopAsRead`, which an older file leaves out and which then take their defaults).
nonisolated struct LedgerReceipt: Codable, Equatable, Sendable, Identifiable {
    let id: String
    /// The purchase day, `YYYY-MM-DD`; its time `HH:MM` when the receipt printed one.
    var date: String
    var time: String?
    var shop: String?
    var total: String
    /// ISO 4217 ("EUR").
    var currency: String
    /// A cash receipt in another currency: what it cost in `homeAmountCurrency` (decimal string).
    var euroAmount: String?
    var method: ReceiptMethod
    var category: String?
    var categorySource: CategorySource
    /// The receipt's lines as read, top to bottom.
    var rows: [String]
    /// "code" when the register's QR code was read, else "text".
    var from: String
    /// The bank payment it is joined to.
    var paymentID: String?
    /// Payments the person said are not this receipt's (never offered for it again).
    var declined: [String] = []
    var created: Date
    var direction: ReceiptDirection = .out
    /// A scanned or picked receipt, or a cash entry typed by hand.
    var kind: ReceiptKind = .receipt
    /// Cash out: the withdrawal payment or received-cash entry it was paid from, when the person chose one (nil:
    /// automatic, the engine's rule).
    var paidFrom: String?
    /// The shop's name as the engine read it, when it was read: a later change of the shop teaches Aresium the name for
    /// it (`ShopNames`), also after saving.
    var shopAsRead: String?
    /// Schema 13: the currency of `euroAmount` (ISO 4217); nil: euros.
    var homeAmountCurrency: String?

    /// Whether its category is remembered for its shop: a receipt's is, a cash entry's typed by hand is not.
    var teachesShop: Bool { kind == .receipt }

    private enum CodingKeys: String, CodingKey {
        case id, date, time, shop, total, currency, euroAmount, method, category, categorySource, rows, from, paymentID,
             declined, created, direction, kind, paidFrom, shopAsRead, homeAmountCurrency
    }

    init(id: String, date: String, time: String?, shop: String?, total: String, currency: String, euroAmount: String?,
         method: ReceiptMethod, category: String?, categorySource: CategorySource, rows: [String], from: String,
         paymentID: String?, declined: [String] = [], created: Date, direction: ReceiptDirection = .out,
         kind: ReceiptKind = .receipt, paidFrom: String? = nil, shopAsRead: String? = nil,
         homeAmountCurrency: String? = nil) {
        self.id = id
        self.date = date
        self.time = time
        self.shop = shop
        self.total = total
        self.currency = currency
        self.euroAmount = euroAmount
        self.method = method
        self.category = category
        self.categorySource = categorySource
        self.rows = rows
        self.from = from
        self.paymentID = paymentID
        self.declined = declined
        self.created = created
        self.direction = direction
        self.kind = kind
        self.paidFrom = paidFrom
        self.shopAsRead = shopAsRead
        self.homeAmountCurrency = homeAmountCurrency
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        date = try container.decode(String.self, forKey: .date)
        time = try container.decodeIfPresent(String.self, forKey: .time)
        shop = try container.decodeIfPresent(String.self, forKey: .shop)
        total = try container.decode(String.self, forKey: .total)
        currency = try container.decode(String.self, forKey: .currency)
        euroAmount = try container.decodeIfPresent(String.self, forKey: .euroAmount)
        method = try container.decode(ReceiptMethod.self, forKey: .method)
        category = try container.decodeIfPresent(String.self, forKey: .category)
        categorySource = try container.decode(CategorySource.self, forKey: .categorySource)
        rows = try container.decode([String].self, forKey: .rows)
        from = try container.decode(String.self, forKey: .from)
        paymentID = try container.decodeIfPresent(String.self, forKey: .paymentID)
        declined = try container.decodeIfPresent([String].self, forKey: .declined) ?? []
        created = try container.decode(Date.self, forKey: .created)
        direction = try container.decodeIfPresent(ReceiptDirection.self, forKey: .direction) ?? .out
        kind = try container.decodeIfPresent(ReceiptKind.self, forKey: .kind) ?? .receipt
        paidFrom = try container.decodeIfPresent(String.self, forKey: .paidFrom)
        shopAsRead = try container.decodeIfPresent(String.self, forKey: .shopAsRead)
        homeAmountCurrency = try container.decodeIfPresent(String.self, forKey: .homeAmountCurrency)
    }

    /// Only schema 3 can say these (a file of schema 2 or 1 never does).
    var usesSchema3: Bool { direction != .out || kind != .receipt || paidFrom != nil || shopAsRead != nil }

    var totalValue: Double { Double(total) ?? 0 }
    func isIn(_ home: HomeCurrency) -> Bool { home.counts(currency) }
    /// The currency `euroAmount` was typed in.
    var costCurrency: String { CountedCurrency.code(homeAmountCurrency ?? HomeCurrency.euro.code) }

    /// Where it stands: joined to its bank payment, waiting for it (card), or paid in cash.
    var state: ReceiptState {
        if method == .cash { return .cash }
        return paymentID == nil ? .waiting : .joined
    }

    /// The amount the dashboard counts it with, in the home currency: the total, or for a cash receipt in another
    /// currency the amount typed for it, while that is in the home currency; nil for any other (a card receipt counts
    /// once joined, as its bank payment).
    func homeAmount(in home: HomeCurrency) -> Double? {
        if isIn(home) { return totalValue }
        guard method == .cash, home.code == costCurrency else { return nil }
        return euroAmount.flatMap(Double.init)
    }
}

/// Which way the money went (the engine's `direction`): out (a purchase) or in (cash received, entered by hand).
nonisolated enum ReceiptDirection: String, Codable, Equatable, Sendable {
    case out
    case `in`
}

/// Where a receipt came from (the engine's `kind`): scanned or picked, or typed by hand.
nonisolated enum ReceiptKind: String, Codable, Equatable, Sendable {
    case receipt
    case manual
}

/// Where a receipt stands.
nonisolated enum ReceiptState: String, Equatable, Sendable {
    /// Joined to its bank payment: only the payment counts.
    case joined
    /// A card receipt waiting for its bank payment: it counts on its own meanwhile.
    case waiting
    /// Paid in cash: it counts in its category and is taken out of the withdrawals.
    case cash
}

nonisolated enum ReceiptAmount {
    static let euro = "EUR"
    /// The engine's limit for a payment: a pasted account number or reference is no amount.
    static let limit = 1_000_000_000.0

    /// An amount as the store keeps it: with two decimals, and the third where there is one and its currency has it.
    static func stored(_ value: Double, currency: String = euro) -> String {
        if HomeCurrency.digits(of: CountedCurrency.code(currency)).decimals == 3, hasThirdDecimal(value) {
            return String(format: "%.3f", (value * 1_000).rounded() / 1_000)
        }
        return String(format: "%.2f", (value * 100).rounded() / 100)
    }

    static func hasThirdDecimal(_ value: Double) -> Bool { (value * 1_000).rounded().remainder(dividingBy: 10) != 0 }

    /// The amount typed, above zero; nil for anything else.
    static func typed(_ text: String, currency: HomeCurrency = .current) -> Double? {
        guard case let .value(value) = read(text, currency: currency) else { return nil }
        return value
    }

    /// What a typed amount says. Letters and signs around it are passed over ("£12" is 12), but two numbers in one field
    /// aren't one amount ("12.3415.50", "£12 £345"). A total in a currency that isn't the home currency is read as `.euro`:
    /// with cents, whatever its own decimals, unless it has three.
    static func read(_ text: String, currency: HomeCurrency = .current) -> TypedAmount {
        guard !text.allSatisfy(\.isWhitespace) else { return .empty }
        guard let kept = TypedBalanceAmount.number(in: text) else { return .noNumber }
        // The last separator with one or two digits after it is the decimal one; the others group thousands. In a currency
        // with three decimals it is that with three digits too, unless the same one stands before it ("1.234.567").
        let separators = kept.indices.filter { kept[$0] == "," || kept[$0] == "." }
        var normal = kept, decimals = 0
        let after = separators.last.map { kept.distance(from: $0, to: kept.endIndex) - 1 } ?? 0
        guard after <= 3 else { return .noNumber }
        let isThousandths = currency.decimals == 3 && !separators.dropLast().contains { kept[$0] == kept[separators.last!] }
        if let last = separators.last, after <= (isThousandths ? 3 : 2) {
            guard let whole = TypedBalanceAmount.grouped(kept[..<last], decimal: kept[last]) else { return .noNumber }
            let cents = kept[kept.index(after: last)...]
            normal = whole + "." + String(cents)
            decimals = cents.count
        } else {
            guard let whole = TypedBalanceAmount.grouped(Substring(kept), decimal: nil) else { return .noNumber }
            normal = whole
        }
        guard let value = Double(normal), value < limit else { return .noNumber }
        if decimals > currency.decimals { return .noDecimals }
        let parts = currency.decimals == 3 ? 1_000.0 : 100
        let rounded = (value * parts).rounded() / parts
        return value > 0 ? .value(rounded) : .noNumber
    }

    /// An amount as the field holds it: the currency's decimals, no grouping, no symbol.
    static func field(_ value: Double, currency: HomeCurrency = .current, language: AppLanguage = .current) -> String {
        value.formatted(.number.precision(.fractionLength(currency.decimals)).grouping(.never).locale(language.locale))
    }

    /// A saved amount as its field shows it. One with decimals in a currency that has none keeps them in sight.
    static func shown(_ value: Double, currency: HomeCurrency, language: AppLanguage = .current) -> String {
        field(value, currency: currency.decimals > 0 || value == value.rounded() ? currency : .euro, language: language)
    }

    /// What a field holds, to tell whether it was changed: the amount, however it is written, else the text. Read with two
    /// decimals also in a currency without any, so that a change between those alone changes no amount.
    static func meaning(_ text: String, currency: HomeCurrency = .euro) -> String {
        typed(text, currency: currency.decimals == 3 ? currency : .euro).map { String($0) } ?? text
    }

    /// The empty field's hint: "0.00", or "0" without decimals.
    static func placeholder(currency: HomeCurrency = .current, language: AppLanguage = .current) -> String {
        field(0, currency: currency, language: language)
    }

    /// An amount in the currency printed on it, as the platform writes it ("CHF 25.00", "US$25.00").
    static func foreignAsPrinted(_ value: Double, currency: String, language: AppLanguage = .current) -> String {
        value.formatted(.currency(code: currency.isEmpty ? euro : currency).locale(language.currencyLocale))
    }
}

/// What a typed amount says (`ReceiptAmount.read`).
nonisolated enum TypedAmount: Equatable {
    case value(Double)
    case empty
    /// No amount above zero can be read.
    case noNumber
    /// An amount with decimals, in a currency that has none.
    case noDecimals
}
