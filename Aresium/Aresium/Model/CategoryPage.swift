import Foundation

/// A category's page: its name and symbol, the chosen month's money in it with the month's name (or, from History, its
/// money over History's period with the period's name; or, from one month's payments, its money in every month added
/// up), the category's average month and the chosen month's payments, that month's paid-back note for the
/// category, the graph over the months with the chosen one marked, and the months to choose from. Every figure is the
/// store's own; the page chooses a month in place, or, over every month, opens it (`DashboardStore.categoryPage`,
/// `categoryMonthTap`).
struct CategoryPage {
    /// The category's name on the dashboard.
    let name: String
    /// As the page shows it (Not sorted in the app's language).
    let title: String
    let symbol: String
    let side: DashboardSide
    /// "Expenses", "Income": the side the page counts.
    let subtitle: String
    /// The chosen month (`YYYY-MM`); nil without a month to choose, and while the page counts a period.
    let month: String?
    /// The period the page counts while no month is chosen on it (History's year, or every year); nil on a month.
    let period: HistoryPeriod?
    /// The page adds up every month, each as its own page counts it, opened from one month's payments: `month` is that
    /// month, marked in the graph and the months, and a month there opens its own payments.
    let allMonths: Bool
    /// The category's money in the chosen month or over the period (or every month), whole euros (cents under €1)
    /// without a sign; nil for a month without totals.
    let amount: String?
    /// The line under the money: "November 2026", "December so far", "…, left out"; the period ("2026", "All years");
    /// "All months"; empty without either.
    let monthName: String
    /// "Ø €369": the category's average month; on a month by the engine's rule (`categoryAverage`), over a period by
    /// History's (`YearFigures.average(category:_:in:)`), so it belongs to the period's total; nil without one.
    let average: String?
    /// The average as VoiceOver reads it: "Average €369".
    let averageSpoken: String?
    /// How many payments the category has in the chosen month, and their list; none over a period or every month.
    let payments: Int
    let paymentsRoute: DashboardRoute?
    /// "excluding €12 paid back": the chosen month's, for this category; none over a period or every month.
    let payback: String?
    let graph: MonthGraph
    /// Every month that can be chosen, newest first, with the category's money in it.
    let months: [MonthRoot.ListMonth]
}

extension CategoryPage {
    /// Under the title: what the page counts.
    static func subtitle(_ side: DashboardSide, language: AppLanguage = .current) -> String {
        side == .income ? language.string("Income") : language.string("Expenses")
    }

    /// "9 payments", the link to the month's list.
    static func paymentsLink(_ count: Int, language: AppLanguage = .current) -> String {
        count == 1 ? language.string(LocalizedStringResource("1 payment of the month", defaultValue: "1 payment"))
            : language.string(LocalizedStringResource("%lld payments of the month", defaultValue: "\(count) payments"))
    }

    /// "Groceries in every month": the link at the end of the category's payments in one month to its page.
    static func allMonthsLink(_ name: String, language: AppLanguage = .current) -> String {
        language.string("\(name) in every month")
    }

    /// "Ø €369", the sign kept with the amount.
    static func average(_ average: MonthlyAverage, language: AppLanguage = .current) -> String {
        "Ø\u{a0}" + Money.total(average.amount, language: language)
    }

    /// "Average €369".
    static func averageSpoken(_ average: MonthlyAverage, language: AppLanguage = .current) -> String {
        language.string("Average \(Money.total(average.amount, language: language))")
    }
}

extension DashboardStore {
    /// A name's graph over the months (`NamePage.chart`), drawn as a category's, the month it was opened from marked as a
    /// category's chosen month.
    func nameGraph(_ page: NamePage, chosen key: String? = nil) -> MonthGraph {
        var graph = MonthGraph(points: MonthGraph.fromFirstMoney(page.chart), chosen: key.flatMap(chartIndex(ofMonth:)))
        graph.labels = MonthGraph.labels(graph.axis) { monthKey(atChartIndex: $0) }
        return graph
    }

    /// A category's graph from its first month with money, the chosen month marked.
    func categoryGraph(_ name: String, side: DashboardSide, chosen key: String?) -> MonthGraph {
        var graph = MonthGraph(points: MonthGraph.fromFirstMoney(categoryChart(name, side: side)),
                               chosen: key.flatMap(chartIndex(ofMonth:)))
        graph.labels = MonthGraph.labels(graph.axis) { monthKey(atChartIndex: $0) }
        return graph
    }

    /// The page of the category `name` on `side`: on `month` where it can be chosen; else over `period` (History's year,
    /// or every year) where History has it, with the category's total over the months History counts (`YearFigures`);
    /// else on the month Current shows, else the newest. `allMonths` (opened from `month`'s payments): the category's
    /// money in every month that can be chosen added up, each as its own page counts it, with `month` marked and no
    /// month's payments or paid-back note under it. nil when the dashboard has no such category.
    func categoryPage(_ name: String, side: DashboardSide, month: String?, period: HistoryPeriod? = nil,
                      allMonths: Bool = false, language: AppLanguage = .current) -> CategoryPage? {
        guard let dashboard, let category = category(name, side: side) else { return nil }
        let selectable = dashboard.selectableMonths
        let asked = month.flatMap { key in selectable.contains { $0.key == key } ? key : nil }
        let counted = asked == nil ? period.flatMap { Self.historyPeriod($0, in: YearFigures.years(dashboard)) } : nil
        let key: String? = counted != nil ? nil : [month, currentMonth?.key, selectable.last?.key].compactMap { $0 }
            .first { key in selectable.contains { $0.key == key } }
        let chosen = key.flatMap { key in selectable.first { $0.key == key } }
        // One month's payments and paid-back note belong under that month's money only.
        let paymentsMonth = allMonths ? nil : key
        let payments = paymentsMonth.map { transactions(category: name, month: $0, side: side).count } ?? 0
        let newestYear = selectable.last.flatMap { Int($0.key.prefix(4)) }
        let months: [MonthRoot.ListMonth] = selectable.reversed().map { month in
            let amount = totals(.month(month.key)).map { _ in
                Money.totalOrCents(categoryAmount(name, side: side, month: month.key), language: language)
            }
            let shown = MonthRoot.listName(month, listYear: newestYear, language: language)
            return MonthRoot.ListMonth(key: month.key, name: shown, result: amount, running: month.partial,
                                       spoken: amount.map { "\(shown), \($0)" } ?? shown)
        }
        let figures = counted.map { YearFigures(dashboard, period: $0, side: side) }
        let amount: String? = if allMonths {
            Money.totalOrCents(Double(Cents.clamped(Cents.sum(selectable.lazy.map {
                self.categoryAmount(name, side: side, month: $0.key)
            }))) / 100, language: language)
        } else if let figures {
            Money.totalOrCents(Double(figures.rows.first { $0.name == name }?.cents ?? 0) / 100, language: language)
        } else {
            key.flatMap { key in
                totals(.month(key)).map { _ in
                    Money.totalOrCents(categoryAmount(name, side: side, month: key), language: language)
                }
            }
        }
        let average: MonthlyAverage? = if let figures {
            figures.average(category: name, categoryAverage(name, side: side), in: dashboard)
        } else {
            categoryAverage(name, side: side)
        }
        return CategoryPage(
            name: name, title: CategoryName.shown(name, language: language),
            symbol: CategorySymbol.name(for: category.icon), side: side,
            subtitle: CategoryPage.subtitle(side, language: language), month: key, period: counted,
            allMonths: allMonths, amount: amount,
            monthName: allMonths ? language.string("All months")
                : counted.map { HistoryPage.period($0, language: language) }
                    ?? chosen.map { MonthRoot.pageTitle($0, language: language) } ?? "",
            average: average.map { CategoryPage.average($0, language: language) },
            averageSpoken: average.map { CategoryPage.averageSpoken($0, language: language) },
            payments: payments,
            paymentsRoute: paymentsMonth.flatMap {
                payments > 0 ? route(category: name, side: side, scope: .month($0)) : nil
            },
            payback: paymentsMonth.flatMap { paybackNote(side: side, scope: .month($0), category: name) }
                .map { MonthRoot.paybackLine($0, language: language) },
            graph: categoryGraph(name, side: side, chosen: key),
            months: months)
    }

    /// What a tap on the month `key` of a category's page (its row or its graph point) does: over every month (opened
    /// from `from`'s payments), it opens that month's payments of the category, and `from` goes back to that list
    /// underneath instead of opening it a second time, as a name's page does; elsewhere it chooses the month in place.
    /// nil for a month the page does not list.
    func categoryMonthTap(_ page: CategoryPage, month key: String, from: String?) -> CategoryMonthTap? {
        guard page.months.contains(where: { $0.key == key }) else { return nil }
        guard page.allMonths else { return .choose(key) }
        return key == from ? .back : .open(route(category: page.name, side: page.side, scope: .month(key)))
    }
}

/// What a month's row or graph point on a category's page does (`DashboardStore.categoryMonthTap`).
enum CategoryMonthTap: Equatable {
    /// Shows that month on the page itself.
    case choose(String)
    /// Opens that month's payments of the category.
    case open(DashboardRoute)
    /// Goes back to the page underneath: the month's payments the page was opened from.
    case back
}
