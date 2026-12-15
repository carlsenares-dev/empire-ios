import Foundation

nonisolated struct CategorySummary: Equatable {
    let month: String
    let total: String
    let average: String?
    let spoken: String

    /// The month's amount against the average ("€53 over the average of €369"); nil for the running month, a month the
    /// average does not count, and below `AverageComparison.leastMonths` months.
    var comparison: AverageComparison? = nil

    /// With a comparison, VoiceOver reads the comparison's words after the total.
    init(month: Month, total: Double, side: DashboardSide, average: MonthlyAverage?,
         comparison: AverageComparison? = nil, language: AppLanguage = .current) {
        self.month = ResultWording.month(month, language: language)
        self.total = Money.total(total, language: language)
        self.average = average.map { Money.total($0.amount, language: language) }
        self.comparison = comparison
        let caption = side == .expenses ? language.string("spent") : language.string("received")
        let after = comparison.map { [$0.words] }
            ?? average.map { [FixedCostWords.averageSpoken($0.cents, language: language)] } ?? []
        spoken = ([self.month, "\(self.total) \(caption)"] + after).joined(separator: ", ")
    }

    /// The caps line over the average.
    static func averageTitle(language: AppLanguage = .current) -> String { language.string("Average") }
}

extension MonthlyAverage {
    /// A baseline (a category's or a name's average month) over the months this average counts (`eligible(in:)`), every
    /// one of them, one without money as 0; nil when they are not all there any more.
    nonisolated func over(_ months: [Month], total: (String) -> Double) -> MonthlyAverage? {
        eligible(in: months).flatMap { MonthlyAverage.of(months: $0.map(\.key), total: total) }
    }
}

extension DashboardStore {
    /// A category's average month on a side, over the months that side's average counts (nil until it is built, and below
    /// two finished months).
    func categoryAverage(_ name: String, side: DashboardSide) -> MonthlyAverage? {
        guard let dashboard, let base = monthlyAverage(side: side) else { return nil }
        let totals = Dictionary(months(category: name, side: side).map { ($0.month.key, $0.total) }) { first, _ in first }
        return base.over(dashboard.barMonths) { totals[$0] ?? 0 }
    }

    /// The top of a category's page: the month Current shows (`currentMonth`) and the category's average month.
    func categorySummary(_ name: String, side: DashboardSide) -> CategorySummary? {
        guard let month = month(.current) else { return nil }
        let total = months(category: name, side: side).first { $0.month.key == month.key }?.total ?? 0
        return CategorySummary(month: month, total: total, side: side, average: categoryAverage(name, side: side))
    }

    /// The top of a category's page for any month the dashboard offers (`selectableMonths`): its total, the category's
    /// average month and the comparison of the two. The running month says "so far" and has no comparison.
    func categorySummary(_ name: String, side: DashboardSide, month key: String,
                         language: AppLanguage = .current) -> CategorySummary? {
        guard let dashboard, let month = dashboard.selectableMonths.first(where: { $0.key == key }) else { return nil }
        let total = categoryAmount(name, side: side, month: key)
        let average = categoryAverage(name, side: side)
        let comparison = AverageComparison(amount: total, month: key, average: average, months: dashboard.barMonths,
                                           language: language)
        return CategorySummary(month: month, total: total, side: side, average: average, comparison: comparison,
                               language: language)
    }
}
