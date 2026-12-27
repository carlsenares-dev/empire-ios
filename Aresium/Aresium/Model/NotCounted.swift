import Foundation

extension Transaction {
    nonisolated func isNotCounted(_ transfers: Set<String>) -> Bool {
        countsOnNoSide && !isForeignCurrency && transfers.contains(categoryName)
    }

    nonisolated var countsOnNoSide: Bool { coveredBy == nil && categoriesIn.isEmpty && incomeBuckets.isEmpty }
}

extension Dashboard {
    /// The names this dashboard gives the categories that count on neither side.
    nonisolated var transferNames: Set<String> { Set(categories.filter { $0.kind == .transfer }.map(\.name)) }
}

/// One of the two categories in a month that has payments in it: one positive number and what it says.
nonisolated struct NotCountedRow: Identifiable {
    enum Meaning: Equatable {
        /// Savings & investing: more was paid in than taken out (or as much).
        case paidIn
        /// Savings & investing: more was taken out.
        case takenOut
        /// Own transfers.
        case between
    }

    let category: Category
    let amount: Double
    let meaning: Meaning
    var id: String { category.name }

    /// `isSavings`: paid in minus taken out. Own transfers: the larger of the two monthly sums. One-sided transfers
    /// in opposite directions can offset each other. Integer cents, as the name's page counts.
    init(category: Category, isSavings: Bool, payments: [Transaction]) {
        self.category = category
        var out = 0, incoming = 0
        for payment in payments {
            let cents = Int((abs(payment.amount) * 100).rounded())
            if payment.amount < 0 { out += cents } else { incoming += cents }
        }
        amount = Double(isSavings ? abs(out - incoming) : max(out, incoming)) / 100
        meaning = isSavings ? (incoming > out ? .takenOut : .paidIn) : .between
    }

    /// "Paid in, not spent", "Taken out, not earned", "Between your accounts".
    func caption(language: AppLanguage = .current) -> String {
        switch meaning {
        case .paidIn: language.string("Paid in, not spent")
        case .takenOut: language.string("Taken out, not earned")
        case .between: language.string("Between your accounts")
        }
    }
}

/// A payment that counts nowhere on its name's page, with the category it is in.
nonisolated struct NotCountedPayment: Identifiable {
    let transaction: Transaction
    let category: Category
    var id: String { transaction.id }

    func day(language: AppLanguage = .current) -> String { ReceiptPageWording.shortDate(transaction.date, language: language) }

    func line(language: AppLanguage = .current) -> String {
        if transaction.paypalTopUp == true, let matched = transaction.paypalMatched {
            return matched ? language.string("PayPal top-up: the purchase counts")
                : language.string("No match in PayPal’s file: doesn’t count")
        }
        return [CategoryName.shown(category.name, language: language), transaction.accountName].compactMap { $0 }
            .joined(separator: ", ")
    }
}

/// The months' rows built since the dashboard last changed, all at once on the first month asked for.
struct NotCountedCache {
    var revision = -1
    var months: [String: [NotCountedRow]] = [:]
    var foreign: [String: ForeignCurrencyRow] = [:]
}

extension DashboardStore {
    /// A month's "Not counted": Savings & investing, then Own transfers, each only with payments in that month.
    func notCounted(month: String) -> [NotCountedRow] {
        guard buildNotCounted() else { return [] }
        return builtNotCounted.months[month] ?? []
    }

    func foreignCurrency(month: String) -> ForeignCurrencyRow? {
        guard buildNotCounted() else { return nil }
        return builtNotCounted.foreign[month]
    }

    /// The rows of every month, built once per dashboard; false without a dashboard.
    private func buildNotCounted() -> Bool {
        guard let dashboard else { return false }
        if builtNotCounted.revision != revision {
            let foreign = Dictionary(grouping: dashboard.transactions.filter { $0.isForeignCurrency && $0.coveredBy == nil },
                                     by: \.month)
            builtNotCounted = NotCountedCache(revision: revision,
                                              months: Self.notCounted(in: dashboard, ownTransfers: ownTransferNames),
                                              foreign: foreign.compactMapValues { ForeignCurrencyRow(payments: $0) })
        }
        return true
    }

    private static func notCounted(in dashboard: Dashboard, ownTransfers: Set<String>) -> [String: [NotCountedRow]] {
        let transfers = dashboard.categories.filter { $0.kind == .transfer }
        let names = Set(transfers.map(\.name))
        let payments = dashboard.transactions.filter { $0.isNotCounted(names) }
        // What one puts aside comes before what only changed accounts.
        let ordered = transfers.filter { !ownTransfers.contains($0.name) } + transfers.filter { ownTransfers.contains($0.name) }
        return Dictionary(grouping: payments, by: \.month).mapValues { month in
            let byCategory = Dictionary(grouping: month, by: \.categoryName)
            return ordered.compactMap { category in
                byCategory[category.name].map {
                    NotCountedRow(category: category, isSavings: !ownTransfers.contains(category.name), payments: $0)
                }
            }
        }
    }

    /// Own transfers' names in both languages: it has no personal name, and a dashboard built before a change of the
    /// app's language still shows the other one.
    private var ownTransferNames: Set<String> {
        guard let own = phone?.catalog?.category(CategoryCatalog.ownTransfers) else { return ["Own transfers"] }
        return [own.name.en, own.name.de]
    }

    /// Whether a payment with this category counts on neither side (its page and change window write the amount in ink).
    /// A payment not in the home currency counts on neither side in any category (`TransactionDetailStore.countsOnNoSide`).
    func countsOnNoSide(category: String?) -> Bool {
        category.map { dashboard?.transferNames.contains($0) == true } ?? false
    }

    /// A row's list: that month's payments of the category, out and in together. `side` is the page it was opened from,
    /// which only keeps the list's wall.
    func notCountedRoute(_ row: NotCountedRow, month: String, side: DashboardSide) -> DashboardRoute {
        var route = route(category: row.category.name, side: side, scope: .month(month))
        route.notCounted = true
        return route
    }

    func foreignCurrencyRoute(month: String, side: DashboardSide) -> DashboardRoute {
        var route = DashboardRoute(category: "", side: side, month: month)
        route.foreignCurrency = true
        return route
    }

    /// A month's payments not in the home currency, whatever their category, oldest first as any month's list.
    func foreignCurrencyPayments(month: String) -> [TransactionRow] {
        (dashboard?.transactions ?? []).filter { $0.month == month && $0.isForeignCurrency && $0.coveredBy == nil }
            .sorted(by: Transaction.listOrder).map { TransactionRow(transaction: $0, tagged: false) }
    }
}
