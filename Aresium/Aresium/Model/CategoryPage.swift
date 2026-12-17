import Foundation

/// A category's page: its name and symbol, the chosen month's money in it with the month's name, the category's average
/// month and the chosen month's payments, that month's paid-back note for the category, the graph over the months with
/// the chosen one marked, and the months to choose from. Every figure is the store's own; the page chooses a month in
/// place (`DashboardStore.categoryPage`).
struct CategoryPage {
    /// The category's name on the dashboard.
    let name: String
    /// As the page shows it (Not sorted in the app's language).
    let title: String
    let symbol: String
    let side: DashboardSide
    /// "Expenses per month", "Income per month".
    let subtitle: String
    /// The chosen month (`YYYY-MM`); nil without a month to choose.
    let month: String?
    /// The category's money in the chosen month, whole euros without a sign; nil for a month without totals.
    let amount: String?
    /// "November 2026", "December so far", "… · Left out"; empty without a month.
    let monthName: String
    /// "Avg. €369 a month": the category's average month by the engine's rule (`categoryAverage`); nil without one.
    let average: String?
    /// How many payments the category has in the chosen month, and their list.
    let payments: Int
    let paymentsRoute: DashboardRoute?
    /// "excluding €12 paid back": the chosen month's, for this category.
    let payback: String?
    let graph: MonthGraph
    /// Every month that can be chosen, newest first, with the category's money in it.
    let months: [MonthRoot.ListMonth]
}

extension CategoryPage {
    /// Under the title: what the page counts.
    static func subtitle(_ side: DashboardSide, language: AppLanguage = .current) -> String {
        side == .income ? language.string("Income per month") : language.string("Expenses per month")
    }

    /// "9 payments", the link to the month's list.
    static func paymentsLink(_ count: Int, language: AppLanguage = .current) -> String {
        count == 1 ? language.string(LocalizedStringResource("1 payment of the month", defaultValue: "1 payment"))
            : language.string(LocalizedStringResource("%lld payments of the month", defaultValue: "\(count) payments"))
    }

    /// "Avg. €369 a month".
    static func average(_ average: MonthlyAverage, language: AppLanguage = .current) -> String {
        language.string("Avg. \(Money.total(average.amount, language: language)) a month")
    }
}

extension DashboardStore {
    /// The page of the category `name` on `side`, on `month` where it can be chosen (else the month Current shows, else
    /// the newest); nil when the dashboard has no such category.
    func categoryPage(_ name: String, side: DashboardSide, month: String?,
                      language: AppLanguage = .current) -> CategoryPage? {
        guard let dashboard, let category = category(name, side: side) else { return nil }
        let selectable = dashboard.selectableMonths
        let key = [month, currentMonth?.key, selectable.last?.key].compactMap { $0 }
            .first { key in selectable.contains { $0.key == key } }
        let chosen = key.flatMap { key in selectable.first { $0.key == key } }
        let payments = key.map { transactions(category: name, month: $0, side: side).count } ?? 0
        let newestYear = selectable.last.flatMap { Int($0.key.prefix(4)) }
        let months: [MonthRoot.ListMonth] = selectable.reversed().map { month in
            let amount = totals(.month(month.key)).map { _ in
                Money.total(categoryAmount(name, side: side, month: month.key), language: language)
            }
            let shown = MonthRoot.listName(month, listYear: newestYear, language: language)
            return MonthRoot.ListMonth(key: month.key, name: shown, result: amount, running: month.partial,
                                       spoken: amount.map { "\(shown), \($0)" } ?? shown)
        }
        return CategoryPage(
            name: name, title: CategoryName.shown(name, language: language),
            symbol: CategorySymbol.name(for: category.icon), side: side,
            subtitle: CategoryPage.subtitle(side, language: language), month: key,
            amount: key.flatMap { key in
                totals(.month(key)).map { _ in Money.total(categoryAmount(name, side: side, month: key), language: language) }
            },
            monthName: chosen.map { MonthRoot.pageTitle($0, language: language) } ?? "",
            average: categoryAverage(name, side: side).map { CategoryPage.average($0, language: language) },
            payments: payments,
            paymentsRoute: key.flatMap { payments > 0 ? route(category: name, side: side, scope: .month($0)) : nil },
            payback: key.flatMap { paybackNote(side: side, scope: .month($0), category: name) }
                .map { MonthRoot.paybackLine($0, language: language) },
            graph: MonthGraph(points: categoryChart(name, side: side), chosen: key.flatMap(chartIndex(ofMonth:))),
            months: months)
    }
}
