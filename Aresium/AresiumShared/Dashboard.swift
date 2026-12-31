import Foundation

nonisolated struct LedgerRevision: Equatable, Sendable {
    let ledger: UUID
    let revision: UInt64
}

nonisolated struct Dashboard: Codable {
    let version: Int
    let months: [Month]
    let categories: [Category]
    let incomeBuckets: [Category]
    var transactions: [Transaction]
    let overview: Overview
    let total: Totals
    let byMonth: [String: MonthData]
    let spend: [String: Series]
    let income: [String: Series]
    let pick: CategoryChoices
    var cash: CashView? = nil

    var paybacksIgnored: [PaybackIgnored]? = nil
    var categoryChangedPaymentIds: [String]? = nil
    var suspendedPaybacks: [SuspendedPayback]? = nil
    /// The payments that stand in the bank's file and in PayPal's, by the bank's day. Worked out at every count, so another
    /// file, day or category can change them.
    var pairs: [PaypalPair]? = nil
    var accounts: AccountsProjection? = nil
    var paypalCard: [PaypalCard]? = nil

    var accountNames: [String: String] = [:]
    /// Latest admitted booking through the projection cutoff in the balance currency, by account.
    var lastBookingDays: [String: String] = [:]
    var typedBalanceAccounts: Set<String> = []
    /// The accounts whose payments are all in another currency than the home one: `accounts` has none of them. Always
    /// empty with the euro as home. Not part of its JSON.
    var otherCurrencyAccounts: Set<String> = []
    /// The bank and card accounts with an import that isn't left out (`accountNames` has all). Not part of its JSON.
    var countingAccounts: Set<String> = []
    var everyImportLeftOut = false
    var ledgerRevision: LedgerRevision? = nil
    var reviewAccounts: [String: Set<String>]? = nil

    /// The currency it was counted in: its amounts are only ever shown with this one's symbol. Not part of its JSON.
    var homeCurrency = HomeCurrency.euro
    /// PayPal purchases whose conversion is only partly in the numbers (never with the euro as home). Not part of its JSON.
    var splitPaypalPurchaseIds: Set<String> = []
    /// Rows whose name teaches nothing when they are sorted: no shop is known for them, or they are cash entered by hand
    /// (`PaymentNames.apply`). Not part of its JSON.
    var teachesNothingIds: Set<String> = []

    /// Built once with the dashboard, over all its months; an in-memory cache, not a wire field.
    var nameGroups: [String: PaymentNameGroup]? = nil

    // The read-only format can contain aggregate nameGroups. The phone's expanded-row cache
    // is built by PaymentNames.apply and must never decode or encode under that API key.
    private enum CodingKeys: String, CodingKey {
        case version, months, categories, incomeBuckets, transactions, overview, total, byMonth, spend, income, pick
        case cash, paybacksIgnored, categoryChangedPaymentIds, suspendedPaybacks, pairs, accounts, paypalCard
    }

    static func decode(_ data: Data) throws -> Dashboard {
        let dashboard = try JSONDecoder().decode(Dashboard.self, from: data)
        guard dashboard.version == 2 else { throw DashboardError.unsupportedVersion }
        return dashboard
    }

    static func sample() throws -> Dashboard {
        guard let url = Bundle.main.url(forResource: "dashboard.sample", withExtension: "json") else {
            throw DashboardError.missingSample
        }
        return try decode(Data(contentsOf: url))
    }
}

nonisolated struct CardPurchase: Codable, Equatable, Sendable {
    let payment: String
    let cents: Int
}

nonisolated struct PaypalCard: Codable, Equatable, Sendable {
    struct Bill: Codable, Equatable, Sendable {
        let payment: String
        let day: String
        let cents: Int
    }

    let account: String
    let purchases: Int
    let cents: Int
    let bill: Bill
}

/// One movement of money that stands in the bank's file and in PayPal's. Exactly one of `purchase` and `withdrawal` is there.
nonisolated struct PaypalPair: Codable, Equatable, Sendable {
    /// The bank's line: a debit to PayPal, which doesn't count, or a credit from it.
    let bank: String
    /// The row of PayPal's file that counts for the debit. Several debits can pay for one purchase.
    var purchase: String? = nil
    /// PayPal's row for the credit: both are moves between the person's own accounts.
    var withdrawal: String? = nil
    /// Neither row fits another one, and no other debit for the purchase was given another category.
    let unambiguous: Bool
}

/// What a row says about standing in the bank's file and in PayPal's.
nonisolated enum PaypalMark: String, Codable, Sendable {
    /// A bank payment to PayPal: the purchase in PayPal's file counts, this payment doesn't (`PaypalPair.purchase`).
    case purchaseCounts
    /// Money from PayPal to the bank, either of its two rows: a move between the person's own accounts.
    case ownTransfer
    /// A bank payment that the person lets count beside PayPal's file (`CategorySource.apart`).
    case apart
}

nonisolated struct CategoryChoices: Codable {
    let spend: [String]
    let income: [String]
}

extension Dashboard {
    /// Static sample dashboards predate phone coverage. Their months are all eligible.
    nonisolated var barMonthKeys: [String] { overview.barMonthKeys ?? months.filter { !$0.isLeftOut }.map(\.key) }

    nonisolated var barMonths: [Month] {
        let eligible = Set(barMonthKeys)
        return months.filter { eligible.contains($0.key) && !$0.isLeftOut }
    }

    nonisolated var selectableMonths: [Month] {
        let eligible = Set(barMonthKeys)
        return months.filter { $0.isLeftOut ? hasLeftOutResult($0) : eligible.contains($0.key) }
    }

    nonisolated func hasLeftOutResult(_ month: Month) -> Bool {
        guard month.isLeftOut, let data = byMonth[month.key] else { return false }
        return data.income != 0 || data.expense != 0
    }

    nonisolated var effectivelyUncategorisedPayments: Set<String> {
        let changed = Set(categoryChangedPaymentIds ?? [])
        return Set(transactions.lazy.filter {
            changed.contains($0.id) && $0.receiptId == nil && $0.coveredBy == nil
                && $0.categoryName == CategoryName.uncategorised
        }.map(\.id))
    }

    func recategorisationChoices(amount: Double) -> [Category] {
        (Self.picksIncome(amount: amount) ? pick.income : pick.spend).compactMap { name in
            categories.first { $0.name == name }
        }
    }

    /// Money in moves among the income list (`pick.income`), everything else among spending (`pick.spend`).
    static func picksIncome(amount: Double) -> Bool { amount > 0 }

}

nonisolated struct Month: Codable, Identifiable {
    let key: String
    let label: String
    let short: String
    let year: Int
    let month: Int
    let days: Int
    let partial: Bool
    enum Coverage: String, Codable { case normal, leftOut }
    var coverage: Coverage? = nil
    var isLeftOut: Bool { coverage == .leftOut }
    var id: String { key }

    func title(_ language: AppLanguage = .current) -> String {
        german(language, style: { $0.month(.abbreviated).year() }) ?? label
    }

    /// The chart's axis label: "Sep", or German "Sept".
    func shortTitle(_ language: AppLanguage = .current) -> String {
        german(language, style: { $0.month(.abbreviated) }) ?? short
    }

    private func german(_ language: AppLanguage, style: (Date.FormatStyle) -> Date.FormatStyle) -> String? {
        guard language == .german, let date = WidgetFormatting.monthDate(key) else { return nil }
        let calendar = WidgetFormatting.calendar
        return date.formatted(style(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale,
                                                     calendar: calendar, timeZone: calendar.timeZone)))
    }
}

nonisolated struct Category: Codable, Identifiable {
    enum Kind: String, Codable { case spend, income, transfer }
    let name: String
    let icon: String
    let color: String
    let kind: Kind
    var otherSide: Bool? = nil
    var id: String { name }
}

nonisolated struct Transaction: Codable, Identifiable {
    let id: String
    let date: String
    let day: Int
    let month: String
    let amount: Double
    let categoryName: String
    let tags: [String]
    var place: String
    let city: String
    let categoriesIn: [String]
    let incomeBuckets: [String]
    var counted: Double? = nil
    var paidBack: Double? = nil
    var cardPurchases: [CardPurchase]? = nil
    var paidBackBy: [PaymentLink]? = nil
    var paysBack: [PaymentLink]? = nil
    var countedAmount: Double { counted ?? amount }

    var receiptId: String? = nil
    var provisional: Bool? = nil
    var coveredBy: [String]? = nil
    var cashWithdrawal: Bool? = nil

    /// This payment's bank line when different from the shown name, and any own name's source.
    var bankName: String? = nil
    var isOwnName: Bool? = nil
    var ownNameSource: PaymentNameSource? = nil
    /// Opaque group identity; use as a dictionary key, never display it.
    var nameKey: String? = nil
    var purpose: String? = nil
    /// Original import order, so a fixed-cost series keeps its anchor after an older file is imported.
    var ledgerSequence: Int? = nil
    /// The original merchant key (or exact bank line), independent of display names and shop grouping.
    var fixedCostKey: String? = nil
    /// It names only a payment service, no shop (`ShopIdentities.namesOnlyService`): Quick Sort gives it a card of its own.
    var namesOnlyService: Bool? = nil
    /// Not sorted because the person left it so (`CategorySource.left`): quick sort leaves it out, and the list of what is
    /// not sorted has it under its own heading.
    var leftUnsorted: Bool? = nil
    var accountName: String? = nil
    var paypalTopUp: Bool? = nil
    /// Of a bank debit to PayPal on the days its file covers, or in a pair: whether a purchase of the file fits it. Of a bank
    /// credit from PayPal that the person sorted as income: true when the file has the withdrawal. Only `paypalMark` says that
    /// the purchase counts instead: a debit with a repayment or a cash entry has a match too, and no pair.
    var paypalMatched: Bool? = nil
    var paypalMark: PaypalMark? = nil
    var uncountedCurrency: CurrencyMark? = nil

    /// Its purchase counts, whatever category it has itself: another one would change nothing. Money from PayPal is a move
    /// between the person's own accounts only until they give it another category.
    var followsPair: Bool { paypalMark == .purchaseCounts }

    /// A card receipt counted on its own until its bank payment comes.
    var isWaitingReceipt: Bool { provisional == true }
    /// Not in the home currency (`uncountedCurrency`, whatever its code): shown in its own, never added to a total.
    var isForeignCurrency: Bool { uncountedCurrency != nil }
}

nonisolated struct CurrencyMark: Codable, Equatable, Sendable {
    /// The code a value that is no text is shown under.
    static let unreadable = "?"

    /// The currency's code as the bank gave it ("CHF", or text that is no code, "Franken"), or `unreadable`.
    let code: String

    init(_ code: String) { self.code = code }

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        code = (try? value.decode(String.self)) ?? Self.unreadable
    }

    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        try value.encode(code)
    }
}

nonisolated struct CashView: Codable, Equatable {
    /// By `YYYY-MM`: only months with a movement.
    let months: [String: CashMonth]
    /// What the withdrawals of every month still hold, added up by the engine in whole cents.
    let unaccounted: Double
    /// By date, oldest first (on one day, money in first).
    var movements: [CashMovement]
}

/// One month of cash, in positive amounts. `unaccounted`: what the month's withdrawals still hold after everything that
/// took from them (the number their category shows): in the wallet still, or spent without a receipt.
nonisolated struct CashMonth: Codable, Equatable {
    let withdrawn: Double
    let received: Double
    let spent: Double
    let unaccounted: Double

    static let none = CashMonth(withdrawn: 0, received: 0, spent: 0, unaccounted: 0)
}

/// One movement of the wallet.
nonisolated struct CashMovement: Codable, Equatable, Identifiable {
    enum Kind: String, Codable, Equatable {
        /// Cash from the bank (a payment).
        case withdrawal
        /// Cash received, entered by hand.
        case received
        /// A cash receipt.
        case receipt
        /// Cash spent, entered by hand.
        case manual
    }
    /// The payment's id (a withdrawal) or the receipt's.
    let id: String
    let date: String
    /// From the wallet's side: + in, − out.
    let amount: Double
    let kind: Kind
    var otherSide: Bool? = nil
    var place: String
    /// The category's name on the dashboard ("Uncategorised" for none).
    let category: String
    /// Money out: the sources it took from ([]: all from elsewhere); nil for money in.
    let paidFrom: [String]?
    /// Money in: the movements out that took from it; nil for money out.
    let coveredBy: [String]?
    /// Money in: what it still holds; nil for money out.
    let left: Double?

    var isSource: Bool { kind == .withdrawal || kind == .received }
    var month: String { String(date.prefix(7)) }
}

nonisolated struct Overview: Codable {
    let expense: [Double]
    let income: [Double]
    let balance: [Double?]
    var barMonthKeys: [String]? = nil
}

nonisolated struct CategoryTotal: Codable, Identifiable {
    let name: String
    let total: Double
    var id: String { name }
}

nonisolated struct Totals: Codable {
    let expense: Double
    let income: Double
    let categories: [CategoryTotal]
    let incomeBuckets: [CategoryTotal]

    /// A month's result: income less expenses in whole cents, so no binary rest of the two sums turns half a euro the
    /// wrong way. The app's `MonthResult` and the widget's snapshot both take it from here.
    static func result(income: Double, expense: Double) -> Double { ((income - expense) * 100).rounded() / 100 }
}

nonisolated struct MonthData: Codable {
    let expense: Double
    let income: Double
    let categories: [CategoryTotal]
    let incomeBuckets: [CategoryTotal]
    let endBalance: Double?
    let dayExpense: [Double]
    let dayExpenseRunning: [Double]
    let dayIncome: [Double]
    let dayBalance: [Double?]

    var totals: Totals {
        Totals(expense: expense, income: income, categories: categories, incomeBuckets: incomeBuckets)
    }
}

nonisolated struct Series: Codable {
    let months: [Double]
    let days: [String: [Double]]
}

nonisolated enum DashboardError: LocalizedError {
    case unsupportedVersion, missingSample
    var errorDescription: String? {
        switch self {
        case .unsupportedVersion: String(localized: LocalizedStringResource("This dashboard version is not supported.",
                                                                            table: "AresiumShared",
                                                                            locale: .appLanguage))
        case .missingSample: String(localized: LocalizedStringResource("The bundled sample dashboard is missing.",
                                                                       table: "AresiumShared",
                                                                       locale: .appLanguage))
        }
    }
}

/// Where a bank payment's own name was saved .
nonisolated enum PaymentNameSource: String, Codable, Sendable { case shop, payment }

/// Separate positive money out and in.
nonisolated struct PaymentNameAmounts: Codable, Equatable, Sendable {
    var moneyOut: Double = 0
    var moneyIn: Double = 0
}

/// All payments of one name, over every dashboard month; rows newest first.
nonisolated struct PaymentNameGroup: Codable {
    /// The counted ones: the only payments in `amounts` and `months`.
    let rows: [Transaction]
    let amounts: PaymentNameAmounts
    /// Every dashboard month, including months without a payment of this name.
    let months: [String: PaymentNameAmounts]
    /// Search spellings: shown names, every bank line and own name, including hidden own names. Phone mode only.
    var names: [String]? = nil
    var notCounted: [Transaction] = []
    /// The counted payments.
    var count: Int { rows.count }
    /// Every payment of the name, the counted ones first.
    var allRows: [Transaction] { rows + notCounted }
    var moneyOut: Double { amounts.moneyOut }
    var moneyIn: Double { amounts.moneyIn }
    /// What its payments that count nowhere came to, out and in; only shown as such, never added to `amounts`.
    var notCountedAmounts: PaymentNameAmounts {
        var out = 0, incoming = 0
        for row in notCounted {
            let cents = Int((abs(row.amount) * 100).rounded())
            if row.amount < 0 { out += cents } else { incoming += cents }
        }
        return PaymentNameAmounts(moneyOut: Double(out) / 100, moneyIn: Double(incoming) / 100)
    }
}

/// The engine's applied links (positive amounts), distinct from the ledger's decimal-string storage.
nonisolated struct PaymentLink: Codable, Equatable, Sendable {
    let payment: String
    let amount: Double
}

nonisolated struct PaybackIgnored: Codable, Equatable, Sendable {
    let from: String
    let to: String
    let reason: String
    let amount: Double?
}
