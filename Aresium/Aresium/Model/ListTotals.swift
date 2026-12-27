import Foundation

/// A payment list's own figure at its top, in the big chrome as the other pages' totals (`PaymentListTotal`): money in
/// less money out over the payments listed, counted as their day headings count them, and how many payments that is.
/// None for a list of one payment, whose row already shows the same amount (`PaymentDays.shownTotal`).
nonisolated struct ListTotal: Equatable {
    /// Money in less money out.
    let amount: Double
    /// How many payments it adds up.
    let payments: Int

    /// The figure for a list of `rows` rows, or nil while it has fewer than two (`PaymentDays.shownTotal`).
    static func shown(_ amount: Double, payments: Int, rows: Int) -> ListTotal? {
        rows > 1 && payments > 1 ? ListTotal(amount: amount, payments: payments) : nil
    }

    /// The figure over a list's payments (`transactions`, a summed row's each): their amounts as their days' totals
    /// count them (`Transaction.listedAmount`), a covered row's adjustment included; none while nothing counts, or for
    /// fewer than two rows or payments (`shown`).
    @MainActor static func over(_ transactions: [Transaction]) -> ListTotal? {
        let counted = transactions.compactMap(\.listedAmount)
        guard !counted.isEmpty else { return nil }
        return shown(counted.reduce(0, +), payments: payments(in: transactions), rows: transactions.count)
    }

    /// How many payments a list's figure adds up: each payment once, leaving out a covered row (the adjustment the
    /// engine makes on a withdrawal for cash a receipt accounts for, not a payment) and a payment that counts on no
    /// side (its amount is not in the figure).
    @MainActor static func payments(in transactions: [Transaction]) -> Int {
        Set(transactions.lazy.filter { $0.coveredBy == nil && $0.listedAmount != nil }.map(\.id)).count
    }

    /// What a list of payments that all count on no side says in its figure's place: "2 payments, not counted".
    static func notCounted(_ payments: Int, language: AppLanguage = .current) -> String {
        language.string("\(payments) payments, not counted")
    }
}

extension PaymentList {
    /// The list's figure: every row's amount as its day's total counts it, a summed row by its payments
    /// (`ListTotal.over`); none for a list of one payment, nor for one whose payments all count on no side, whose
    /// figure would be a zero (`PaymentListCount` says how many it lists instead).
    var total: ListTotal? { ListTotal.over(entries.flatMap(\.transactions)) }
}

extension PaymentListEntry {
    /// The payments the entry shows: its row's, or each of a summed row's.
    var transactions: [Transaction] {
        switch self {
        case let .payment(row, _): [row.transaction]
        case let .summed(sum): sum.rows.map(\.transaction)
        }
    }
}

extension MonthPayments {
    /// All payments' figure: the days' totals added up (money in less money out), over the payments they count
    /// (`ListTotal.payments(in:)`: each once, without the covered rows).
    var total: ListTotal? {
        let listed = days.flatMap { $0.income.rows + $0.expenses.rows }.map(\.transaction)
        let amount = days.reduce(0) { $0 + $1.income.total - $1.expenses.total }
        return ListTotal.shown(amount, payments: ListTotal.payments(in: listed), rows: listed.count)
    }
}

extension NamePage.MonthAmount {
    /// The figure at the top of the name's month page, as a category's month list has its own (`ListTotal.over`).
    var listTotal: ListTotal? { ListTotal.over(rows.map(\.transaction)) }
}

extension NameSearch {
    /// The search's figure over the names found: their figures added up (money in less money out) and their payments,
    /// leaving out names whose payments do not count. A single counted name needs a total only when its row is hidden.
    nonisolated static func total(_ results: [NameSearchResult], shown: Int? = nil) -> ListTotal? {
        let counted = results.filter { !$0.notCounted }
        if counted.count == 1, let only = counted.first, let shown, !results.prefix(shown).contains(only) {
            return ListTotal(amount: only.moneyIn - only.moneyOut, payments: only.count)
        }
        return ListTotal.shown(counted.reduce(0) { $0 + $1.moneyIn - $1.moneyOut },
                               payments: counted.reduce(0) { $0 + $1.count }, rows: counted.count)
    }
}
