import Foundation

/// One comparison across all files of a selection, including a pause for the file check window.
struct PaypalComparison {
    let today: String
    private(set) var before: Set<String>?
    private(set) var notices: [PaypalNotice] = []

    mutating func finish(with after: Set<String>?) {
        notices = []
        guard let before, let after else { return }
        let added = after.subtracting(before)
        if !added.isEmpty { notices.append(PaypalNotice(kind: .sortedByHand, ids: added)) }
    }

    /// Close during a pause for another file also acknowledges what this selection has shown so far.
    mutating func close() {
        for notice in notices { before?.formUnion(notice.ids) }
        notices.removeAll()
    }
}

/// The import result and its list refer to the same bank payments, even when a later file changes the dashboard.
struct PaypalNotice: Identifiable, Equatable {
    enum Kind: Hashable, CaseIterable { case sortedByHand }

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
        let kept = Set(dashboard.transactions.compactMap { ids.contains($0.id) && Self.stillCounts($0) ? $0.id : nil })
        return kept.isEmpty ? nil : PaypalNotice(kind: kind, ids: kept)
    }

    func message(language: AppLanguage = .current) -> String {
        switch kind {
        case .sortedByHand:
            language.string("\(ids.count) bank payments to PayPal that you sorted yourself still count. If the purchases count in PayPal’s file too, they count twice.")
        }
    }

    func guidance(language: AppLanguage = .current) -> String {
        switch kind {
        case .sortedByHand:
            language.string("If a purchase already counts in PayPal’s file, open the bank payment and change its category to Own transfers.")
        }
    }

    func rows(in dashboard: Dashboard) -> [TransactionRow] {
        dashboard.transactions.filter { ids.contains($0.id) && Self.stillCounts($0) }
            .sorted { $0.date > $1.date }
            .map { TransactionRow(transaction: $0, tagged: false) }
    }

    nonisolated static func stillCounts(_ row: Transaction) -> Bool {
        !row.isForeignCurrency && row.coveredBy == nil && !row.categoriesIn.isEmpty && row.countedAmount < 0
    }
}

extension PhoneBackend {
    /// A notice is evidence about an import, never a condition for saving it. An unavailable comparison stays quiet.
    func sortedPaypalPayments(today: String) async -> Set<String>? {
        guard let catalog else { return nil }
        for _ in 0..<3 {
            do {
                return try await ledger.sortedPaypalPayments(engine: engine, catalog: catalog, today: today,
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
