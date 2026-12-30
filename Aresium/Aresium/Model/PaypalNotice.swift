import Foundation

/// One comparison across all files of a selection, including a pause for the file check window.
struct PaypalComparison {
    let today: String
    private(set) var before: [PaypalNotice]?
    private(set) var notices: [PaypalNotice] = []

    mutating func finish(with after: [PaypalNotice]?) {
        notices = []
        guard let before, let after else { return }
        notices = after.compactMap { notice in notice.without(before.first { $0.kind == notice.kind }?.ids ?? []) }
    }

    /// Close during a pause for another file also acknowledges what this selection has shown so far.
    mutating func close() {
        before = before.map { PaypalNotice.combined($0 + notices) }
        notices.removeAll()
    }
}

/// The import result and its list refer to the same bank payments, even when a later file changes the dashboard.
nonisolated struct PaypalNotice: Identifiable, Equatable, Sendable {
    enum Kind: Hashable, CaseIterable, Sendable {
        /// The purchase in PayPal's file counts, the bank payment doesn't.
        case pairs
        /// It counts, and so does something in PayPal's file that could be the same money: a purchase, or for money from
        /// PayPal the sale it came from.
        case mayCountTwice
        /// Out of the totals although PayPal's file has nothing for it.
        case leftOut

        /// Whether the dashboard shows the payment as this kind says.
        func applies(to row: Transaction) -> Bool {
            if self == .pairs { return row.paypalMark == .purchaseCounts }
            guard !row.isForeignCurrency, row.coveredBy == nil, row.paypalMark == nil else { return false }
            return switch self {
            // Even without the import that matched it, until it is corrected.
            case .mayCountTwice: !row.countsOnNoSide && row.countedAmount != 0
            case .leftOut: row.paypalTopUp == true && row.paypalMatched == false
            case .pairs: true
            }
        }
    }

    let kind: Kind
    private(set) var ids: Set<String>
    /// Of `pairs`: each bank payment's purchase. A purchase can have more than one payment.
    private(set) var purchases: [String: String] = [:]
    /// Of `pairs`: the payments the person had sorted, by hand or with a receipt, into a category that counts; whether the
    /// purchase counts in that category, or in one chosen for it.
    private(set) var sorted: [String: Bool] = [:]
    var id: Kind { kind }

    init(kind: Kind, ids: Set<String>) {
        self.kind = kind
        self.ids = ids
    }

    init(pairs purchases: [String: String], sorted: [String: Bool]) {
        kind = .pairs
        ids = Set(purchases.keys)
        self.purchases = purchases
        self.sorted = sorted
    }

    /// The import's result stays until the person closes it: something they sorted counts another way now, or may count wrong.
    var waits: Bool { kind != .pairs || !sorted.isEmpty }

    static func combined(_ notices: [PaypalNotice]) -> [PaypalNotice] {
        guard notices.count > 1 else { return notices }
        return Kind.allCases.compactMap { kind in
            var same = notices.filter { $0.kind == kind }[...]
            guard var all = same.popFirst() else { return nil }
            for notice in same {
                all.ids.formUnion(notice.ids)
                all.purchases.merge(notice.purchases) { $1 }
                all.sorted.merge(notice.sorted) { $1 }
            }
            return all
        }
    }

    /// Nil when none is left.
    func without(_ others: Set<String>) -> PaypalNotice? {
        guard !others.isDisjoint(with: ids) else { return self }
        var rest = self
        rest.ids.subtract(others)
        rest.purchases = purchases.filter { !others.contains($0.key) }
        rest.sorted = sorted.filter { !others.contains($0.key) }
        return rest.ids.isEmpty ? nil : rest
    }

    func remaining(in dashboard: Dashboard) -> PaypalNotice? {
        let kept = Set(dashboard.transactions.compactMap { ids.contains($0.id) && kind.applies(to: $0) ? $0.id : nil })
        guard var rest = without(ids.subtracting(kept)), !kept.isEmpty else { return nil }
        if kind == .pairs {
            // A file that came later can pair them otherwise.
            for pair in dashboard.pairs ?? [] where kept.contains(pair.bank) { rest.purchases[pair.bank] = pair.purchase }
        }
        return rest
    }

    func message(language: AppLanguage = .current) -> String {
        switch kind {
        case .pairs:
            // Not one for every bank payment: a purchase can be paid in parts.
            let line = language.string("You paid for \(Set(purchases.values).count) purchases with PayPal. They are in your bank’s file too, so each counts once.")
            return sorted.isEmpty || sorted.values.contains(false) ? line : line + " " + language.string("Your categories stay.")
        case .mayCountTwice:
            return language.string("\(ids.count) payments may count twice: from your bank’s file and from PayPal’s.")
        case .leftOut:
            return language.string("\(ids.count) bank payments to PayPal don’t count: PayPal’s file has no match for them.")
        }
    }

    /// Above its list, which has `rows`.
    func guidance(for rows: [TransactionRow] = [], language: AppLanguage = .current) -> String {
        switch kind {
        case .pairs:
            language.string("The purchase at PayPal counts, not the payment from your bank. Does one belong to a different purchase, for example because someone else pays from this account too? Then let it count.")
        case .mayCountTwice:
            language.string("If a purchase already counts in PayPal’s file, open the bank payment and change its category to Own transfers.")
                + (rows.contains { $0.transaction.amount > 0 }
                    ? " " + language.string("Money that came from PayPal belongs in Own transfers if the sale is in PayPal’s file.") : "")
        case .leftOut:
            language.string("Check them in PayPal. If a purchase is missing from your PayPal files, for example because another PayPal account paid for it, open the payment and choose its category: then it counts. If the whole purchase already counts, as with instalments, Pay Later or a part paid from your balance, leave the payment as it is.")
        }
    }

    /// The payments outside a pair that `dashboard` names. Whoever put one into Own transfers by hand (`decided`) has said
    /// that it doesn't count.
    static func alone(in dashboard: Dashboard, decided: Set<String>) -> [PaypalNotice] {
        var twice = Set<String>(), leftOut = Set<String>()
        for row in dashboard.transactions {
            if row.paypalMatched == true, row.paypalTopUp != true, Kind.mayCountTwice.applies(to: row) {
                twice.insert(row.id)
            } else if !decided.contains(row.id), Kind.leftOut.applies(to: row) {
                leftOut.insert(row.id)
            }
        }
        return [PaypalNotice(kind: .mayCountTwice, ids: twice), PaypalNotice(kind: .leftOut, ids: leftOut)].filter { !$0.ids.isEmpty }
    }

    func rows(in dashboard: Dashboard) -> [TransactionRow] {
        dashboard.transactions.filter { ids.contains($0.id) && kind.applies(to: $0) }
            .sorted { $0.date > $1.date }
            .map { TransactionRow(transaction: $0, tagged: false) }
    }
}

extension PhoneBackend {
    /// A notice is evidence about an import, never a condition for saving it. An unavailable comparison stays quiet.
    func paypalPayments(today: String) async -> [PaypalNotice]? {
        guard let catalog else { return nil }
        for _ in 0..<3 {
            do {
                return try await ledger.paypalPayments(engine: engine, catalog: catalog, today: today,
                                                       preferences: dashboardPreferences)
            } catch BatchChangeError.changed {
                continue
            } catch {
                return nil
            }
        }
        return nil
    }
}
