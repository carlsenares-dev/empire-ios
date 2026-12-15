import Foundation

/// The next fixed costs (or regular income) due: running entries whose next date is today or later, soonest first, ties
/// by name, the first three. One whose date has passed without its payment (overdue) is left out here; the full page
/// keeps it.
nonisolated struct FixedCostPreview {
    static let count = 3

    let entries: [FixedCostEntry]

    /// `running`: a side's running entries (`FixedCostList.running`); `today`: `YYYY-MM-DD`.
    init(running: [FixedCostEntry], today: String) {
        entries = Array(running.filter { $0.nextDue >= today }.sorted { first, second in
            if first.nextDue != second.nextDue { return first.nextDue < second.nextDue }
            let names = first.name.compare(second.name, options: [.caseInsensitive, .diacriticInsensitive])
            return names == .orderedSame ? first.id < second.id : names == .orderedAscending
        }.prefix(Self.count))
    }
}

extension DashboardStore {
    /// Today from the store's clock; without one (the tour, previews, tests without one) the day of the dashboard's
    /// newest payment, as those show the newest month as now. nil while the side's fixed costs are built.
    func fixedCostPreview(side: DashboardSide) -> FixedCostPreview? {
        guard let list = fixedCosts(side: side),
              let day = today ?? dashboard?.transactions.map(\.date).max() else { return nil }
        return FixedCostPreview(running: list.running, today: day)
    }
}
