import Foundation

/// One comparison across all files of a selection, including a pause for the file check window.
struct PaypalComparison {
    let today: String
    private(set) var before: [PaypalNotice.Kind: Set<String>]?
    private(set) var notices: [PaypalNotice] = []

    mutating func finish(with after: [PaypalNotice.Kind: Set<String>]?) {
        notices = []
        guard let before, let after else { return }
        notices = PaypalNotice.Kind.allCases.compactMap { kind in
            let added = after[kind, default: []].subtracting(before[kind, default: []])
            return added.isEmpty ? nil : PaypalNotice(kind: kind, ids: added)
        }
    }

    /// Close during a pause for another file also acknowledges what this selection has shown so far.
    mutating func close() {
        for notice in notices { before?[notice.kind, default: []].formUnion(notice.ids) }
        notices.removeAll()
    }
}

/// The import result and its list refer to the same bank payments, even when a later file changes the dashboard.
struct PaypalNotice: Identifiable, Equatable {
    nonisolated enum Kind: Hashable, CaseIterable, Sendable {
        /// Sorted by hand, so it still counts beside the purchase in PayPal's file.
        case sortedByHand
        /// Out of the totals although PayPal's file has nothing for it.
        case leftOut

        /// Whether the dashboard shows the payment as this kind says.
        func applies(to row: Transaction) -> Bool {
            guard !row.isForeignCurrency, row.coveredBy == nil else { return false }
            return switch self {
            // Even without the import that matched it, until it is corrected.
            case .sortedByHand: !row.categoriesIn.isEmpty && row.countedAmount < 0
            case .leftOut: row.paypalTopUp == true && row.paypalMatched == false
            }
        }
    }

    let kind: Kind
    let ids: Set<String>
    var id: Kind { kind }

    static func combined(_ notices: [PaypalNotice]) -> [PaypalNotice] {
        guard notices.count > 1 else { return notices }
        return Kind.allCases.compactMap { kind in
            let ids = Set(notices.filter { $0.kind == kind }.flatMap(\.ids))
            return ids.isEmpty ? nil : PaypalNotice(kind: kind, ids: ids)
        }
    }

    func remaining(in dashboard: Dashboard) -> PaypalNotice? {
        let kept = Set(dashboard.transactions.compactMap { ids.contains($0.id) && kind.applies(to: $0) ? $0.id : nil })
        return kept.isEmpty ? nil : PaypalNotice(kind: kind, ids: kept)
    }

    func message(language: AppLanguage = .current) -> String {
        switch kind {
        case .sortedByHand:
            language.string("\(ids.count) bank payments to PayPal that you sorted yourself still count. If the purchases count in PayPal’s file too, they count twice.")
        case .leftOut:
            language.string("\(ids.count) bank payments to PayPal don’t count: PayPal’s file has no match for them.")
        }
    }

    func guidance(language: AppLanguage = .current) -> String {
        switch kind {
        case .sortedByHand:
            language.string("If a purchase already counts in PayPal’s file, open the bank payment and change its category to Own transfers.")
        case .leftOut:
            language.string("Check them in PayPal. If a purchase is missing from your PayPal files, for example because another PayPal account paid for it, open the payment and choose its category: then it counts. If the whole purchase already counts, as with instalments, Pay Later or a part paid from your balance, leave the payment as it is.")
        }
    }

    func rows(in dashboard: Dashboard) -> [TransactionRow] {
        dashboard.transactions.filter { ids.contains($0.id) && kind.applies(to: $0) }
            .sorted { $0.date > $1.date }
            .map { TransactionRow(transaction: $0, tagged: false) }
    }
}

extension PhoneBackend {
    /// A notice is evidence about an import, never a condition for saving it. An unavailable comparison stays quiet.
    func paypalPayments(today: String) async -> [PaypalNotice.Kind: Set<String>]? {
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
