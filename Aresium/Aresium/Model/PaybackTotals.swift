import Foundation

nonisolated struct PaybackNote: Equatable, Sendable {
    let linked: Double
    let subtracted: Bool

    func text(language: AppLanguage = .current) -> String {
        let euros = Money.precise(linked, language: language)
        return subtracted ? language.string("Excludes \(euros) paid back") : language.string("Includes \(euros) paid back")
    }
}

/// The euros linked as paid back, per side and month, and per category within them. A payment counts once in its month's
/// headline and under each category it is listed in, as its amount does.
nonisolated struct PaybackTotals: Sendable {
    private var months: [DashboardSide: [String: Int]] = [:]
    private var categories: [DashboardSide: [String: [String: Int]]] = [:]
    /// Read from the dashboard itself, so the note always agrees with the numbers beside it.
    private(set) var subtracted = true

    init(dashboard: Dashboard) {
        for row in dashboard.transactions where row.receiptId == nil && row.coveredBy == nil {
            let linked = Paybacks.linked(row)
            guard linked > 0 else { continue }
            let side: DashboardSide = row.amount < 0 ? .expenses : .income
            months[side, default: [:]][row.month] = Paybacks.addingCents(linked, to: months[side]?[row.month] ?? 0)
            for name in side == .expenses ? row.categoriesIn : row.incomeBuckets {
                categories[side, default: [:]][name, default: [:]][row.month] =
                    Paybacks.addingCents(linked, to: categories[side]?[name]?[row.month] ?? 0)
            }
            if row.counted == nil { subtracted = false }
        }
    }

    /// `month` nil: every month. `category` nil: the side's headline.
    func linked(side: DashboardSide, month: String?, category: String? = nil) -> Double {
        let values = category.map { categories[side]?[$0] ?? [:] } ?? months[side] ?? [:]
        return Double(month.map { values[$0] ?? 0 } ?? values.values.reduce(0) { Paybacks.addingCents($1, to: $0) }) / 100
    }

    /// The same over the months `keys` (each counted once, however often it is listed).
    func linked(side: DashboardSide, months keys: [String], category: String? = nil) -> Double {
        let values = category.map { categories[side]?[$0] ?? [:] } ?? months[side] ?? [:]
        return Double(Set(keys).reduce(0) { Paybacks.addingCents(values[$1] ?? 0, to: $0) }) / 100
    }
}

extension DashboardStore {
    /// The note beside a scope's total, or a category's. Shown when a link affects the total.
    func paybackNote(side: DashboardSide, scope: DashboardScope, category: String? = nil) -> PaybackNote? {
        guard let totals = paybackTotals() else { return nil }
        let month = scope.isMonth ? monthKey(scope) : nil
        if scope.isMonth && month == nil { return nil }
        let linked = totals.linked(side: side, month: month, category: category)
        return linked > 0 ? PaybackNote(linked: linked, subtracted: totals.subtracted) : nil
    }

    /// The note beside a total over the months `keys` (History's year).
    func paybackNote(side: DashboardSide, months keys: [String]) -> PaybackNote? {
        guard let totals = paybackTotals() else { return nil }
        let linked = totals.linked(side: side, months: keys)
        return linked > 0 ? PaybackNote(linked: linked, subtracted: totals.subtracted) : nil
    }

    /// The links of the dashboard shown, built once per revision; nil without the phone's store or a dashboard.
    private func paybackTotals() -> PaybackTotals? {
        guard phone != nil, let dashboard else { return nil }
        if builtPaybackTotals?.revision != revision {
            builtPaybackTotals = (revision, PaybackTotals(dashboard: dashboard))
        }
        return builtPaybackTotals?.totals
    }
}
