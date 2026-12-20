import Foundation

/// A month's payments of both directions, by day, newest day first: each day exactly as its day's page lists it
/// (`DashboardStore.day(_:)`), so its rows, their marks, the covered rows, cash and foreign currency, and the day's totals
/// are the day page's own.
struct MonthPayments {
    /// `YYYY-MM`
    let month: String
    /// The days with a payment on either side.
    let days: [DayPayments]
    var isEmpty: Bool { days.isEmpty }

    /// Payments listed on both sides count once in the link to this month.
    var count: Int {
        Set(days.flatMap { day in day.expenses.rows.map(\.id) + day.income.rows.map(\.id) }).count
    }
}

extension DashboardStore {
    func monthPayments(_ key: String) -> MonthPayments {
        // The days the month's payments fall on; `day(_:)` lists each one as the day's page does.
        let dates = Set((dashboard?.transactions ?? []).lazy.filter { $0.month == key }.map(\.date))
        let days = dates.sorted(by: >).map { day($0) }.filter { !$0.expenses.rows.isEmpty || !$0.income.rows.isEmpty }
        return MonthPayments(month: key, days: days)
    }
}
