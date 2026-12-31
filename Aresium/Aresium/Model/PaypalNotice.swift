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

/// Bank payments to PayPal that the person may have to look at. The import result and its list refer to the same ones, even
/// when a later file changes the dashboard.
nonisolated struct PaypalNotice: Identifiable, Equatable, Sendable {
    enum Kind: Hashable, CaseIterable, Sendable {
        /// It counts, and so does something in PayPal's file that could be the same money: a purchase, or for money from
        /// PayPal the sale it came from.
        case mayCountTwice
        /// Out of the totals although PayPal's file has nothing for it.
        case leftOut

        /// Whether the dashboard shows the payment as this kind says.
        func applies(to row: Transaction) -> Bool {
            guard !row.isForeignCurrency, row.coveredBy == nil, row.paypalMark == nil else { return false }
            return switch self {
            // Even without the import that matched it, until it is corrected.
            case .mayCountTwice: !row.countsOnNoSide && row.countedAmount != 0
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

    /// Nil when none is left.
    func without(_ others: Set<String>) -> PaypalNotice? {
        let rest = ids.subtracting(others)
        return rest.isEmpty ? nil : PaypalNotice(kind: kind, ids: rest)
    }

    func remaining(in dashboard: Dashboard) -> PaypalNotice? {
        let kept = Set(dashboard.transactions.compactMap { ids.contains($0.id) && kind.applies(to: $0) ? $0.id : nil })
        return kept.isEmpty ? nil : PaypalNotice(kind: kind, ids: kept)
    }

    func message(language: AppLanguage = .current) -> String {
        switch kind {
        case .mayCountTwice: language.string("\(ids.count) payments may count twice")
        case .leftOut: language.string("Check \(ids.count) payments to PayPal")
        }
    }

    /// Above its list.
    func guidance(language: AppLanguage = .current) -> String {
        switch kind {
        case .mayCountTwice: language.string("Is the same purchase or sale in Aresium twice? Tap the payment and choose Own transfers.")
        case .leftOut: language.string("They don’t count. Is a whole purchase missing? Tap its payment and choose a category.")
        }
    }

    /// Those that `dashboard` names. Whoever put one into Own transfers by hand (`decided`) has said that it doesn't count.
    static func all(in dashboard: Dashboard, decided: Set<String>) -> [PaypalNotice] {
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
