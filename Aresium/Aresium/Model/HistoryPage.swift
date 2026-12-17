import Foundation

/// One year of the dashboard on one side, as History counts it. Its months are the year's months the dashboard counts
/// (`barMonths`: not left out) that have totals, the running month among them; the side's total and each category's
/// (or income bucket's) total are added up over exactly those months, in whole cents (`Cents.sum`) from the engine's
/// month totals. The side's total counts each payment once (`MonthData.expense`, `.income`); a payment in more than one
/// category counts in each of their totals, as it does in a month's.
nonisolated struct YearFigures: Equatable {
    struct Row: Equatable {
        /// The category's (or income bucket's) name on the dashboard.
        let name: String
        let cents: Int
    }

    let year: Int
    let side: DashboardSide
    /// `YYYY-MM`, oldest first.
    let months: [String]
    /// The running month, when it is among `months` (it is the newest then).
    let running: String?
    /// The side's counted total over `months`.
    let totalCents: Int
    /// Every category (or income bucket) of the side's list with money over `months`, largest first; a total of exactly
    /// zero is left out. Equal totals keep the order in which the months first list them.
    let rows: [Row]

    init(_ dashboard: Dashboard, year: Int, side: DashboardSide) {
        self.year = year
        self.side = side
        let months = Self.countedMonths(dashboard, year: year)
        self.months = months.map(\.key)
        running = months.last(where: \.partial)?.key
        let data = months.compactMap { dashboard.byMonth[$0.key] }
        totalCents = Cents.clamped(Cents.sum(data.map { side == .income ? $0.income : $0.expense }))
        let listed = Set((side == .income ? dashboard.incomeBuckets : dashboard.categories).map(\.name))
        var order: [String] = []
        var amounts: [String: [Double]] = [:]
        for month in data {
            for row in side == .income ? month.incomeBuckets : month.categories where listed.contains(row.name) {
                if amounts[row.name] == nil { order.append(row.name) }
                amounts[row.name, default: []].append(row.total)
            }
        }
        let rows = order.enumerated().map { index, name in
            (index: index, row: Row(name: name, cents: Cents.clamped(Cents.sum(amounts[name] ?? []))))
        }
        self.rows = rows.filter { $0.row.cents != 0 }
            .sorted { $0.row.cents != $1.row.cents ? $0.row.cents > $1.row.cents : $0.index < $1.index }
            .map(\.row)
    }

    /// The year's months History counts, oldest first: the dashboard's counted months of that year with totals.
    static func countedMonths(_ dashboard: Dashboard, year: Int) -> [Month] {
        dashboard.barMonths.filter { Int($0.key.prefix(4)) == year && dashboard.byMonth[$0.key] != nil }
    }

    /// The years that have such a month, newest first.
    static func years(_ dashboard: Dashboard) -> [Int] {
        let years = dashboard.barMonths.filter { dashboard.byMonth[$0.key] != nil }.compactMap { Int($0.key.prefix(4)) }
        return Array(Set(years)).sorted(by: >)
    }

    /// The year's average month on the side, by the engine's rule (`MonthlyAverage`): the months the side's average
    /// counts (finished, not left out, from its first month on, `eligible(in:)`) that are among this year's months, each
    /// with the side's total (one without money as 0). nil without the engine's average, when its months are not all
    /// there any more, and below two such months.
    func average(_ base: MonthlyAverage?, in dashboard: Dashboard) -> MonthlyAverage? {
        guard let counted = base?.eligible(in: dashboard.barMonths) else { return nil }
        let keys = counted.map(\.key).filter { months.contains($0) }
        return MonthlyAverage.of(months: keys) { key in
            dashboard.byMonth[key].map { side == .income ? $0.income : $0.expense } ?? 0
        }
    }
}

/// History (the second tab) on one side, for one year: the period it covers, its total, the average month, the note on
/// money paid back, the graph of the months, and the year's categories (or income sources) with their totals and their
/// shares of the year's total. Every figure is `YearFigures`' or the store's own.
struct HistoryPage {
    let side: DashboardSide
    /// Every year with months to show, newest first; more than one: the title offers them.
    let years: [Int]
    /// The year shown; nil without months (no dashboard yet, or nothing counted: then only the line that there is
    /// nothing, and Cash).
    let year: Int?
    /// "April to December 2026"; empty without months.
    let period: String
    /// The side's total over the year in whole euros, without a sign; nil without months.
    let total: String?
    /// After the total: "spent", "received".
    let caption: String
    /// "Avg. €1,565 a month": the year's average month (`YearFigures.average`); nil below two counted months.
    let average: String?
    /// The money in `average` ("€1,565"), which the line shows in ink.
    let averageAmount: String?
    /// VoiceOver's words for the average.
    let averageSpoken: String?
    /// "€946 fixed", after the average in the newest year: the fixed (or regular) payments running now a month, the way
    /// to their page; nil in another year, without an average, or without one running.
    let fixed: String?
    let fixedSpoken: String?
    /// The way to the fixed (or regular) payments at the end of the list, where the average line does not offer it.
    let fixedCostsLink: Bool
    /// "excluding €64 paid back": what the side's payments of the year's months had paid back.
    let payback: String?
    /// The year's months on the side, the running one dashed; the newest finished month marked.
    let graph: MonthGraph
    /// The year's rows (a category, Not sorted, then Cash on the expenses side), the note when the shares add up to more
    /// than 100 %, or the line that there is nothing.
    let section: MonthRoot.Section
    /// The year's newest month: a category opens on it.
    let lastMonth: String?

    /// "April to December 2026", "December 2026" for one month: the year's first and last month counted.
    static func period(_ months: [String], language: AppLanguage = .current) -> String {
        guard let first = months.first, let last = months.last else { return "" }
        let end = MonthRoot.title(last, language: language)
        guard first != last else { return end }
        return language.string("\(CurrentMonthWording.monthName(first, language: language)) to \(end)")
    }

    /// The words after the total.
    static func caption(_ side: DashboardSide, language: AppLanguage = .current) -> String {
        side == .income ? language.string("received") : language.string("spent")
    }

    /// The line where the side has no money to list.
    static func nothing(_ side: DashboardSide, language: AppLanguage = .current) -> String {
        side == .income ? language.string("No income recorded.") : language.string("No spending recorded.")
    }
}

extension DashboardStore {
    /// History on `side` for `year` (nil, or a year without months: the newest year).
    func historyPage(side: DashboardSide, year: Int?, language: AppLanguage = .current) -> HistoryPage {
        guard let dashboard, let shown = Self.historyYear(year, in: YearFigures.years(dashboard)) else {
            // No year to show: once there is a dashboard, the line that there is nothing, and Cash where there is cash
            // (its page has every month's).
            let rows = dashboard == nil ? [] : historyCashRow(side: side, language: language).map { [$0] } ?? []
            let empty = dashboard == nil ? nil : HistoryPage.nothing(side, language: language)
            return HistoryPage(side: side, years: [], year: nil, period: "", total: nil,
                               caption: HistoryPage.caption(side, language: language), average: nil, averageAmount: nil,
                               averageSpoken: nil,
                               fixed: nil, fixedSpoken: nil, fixedCostsLink: false, payback: nil,
                               graph: MonthGraph(points: [], chosen: nil),
                               section: MonthRoot.Section(side: side, rows: rows, note: nil, empty: empty), lastMonth: nil)
        }
        let years = YearFigures.years(dashboard)
        let figures = YearFigures(dashboard, year: shown, side: side)
        let average = figures.average(monthlyAverage(side: side), in: dashboard)
        let fixedCents = shown == years.first && average != nil ? AverageLine.fixedCents(fixedCosts(side: side)) : nil
        let list = fixedCosts(side: side)
        let hasFixedCosts = list.map { !($0.running.isEmpty && $0.ended.isEmpty && $0.takenOut.isEmpty) } ?? false
        let payback = paybackNote(side: side, months: figures.months)
        return HistoryPage(
            side: side, years: years, year: shown,
            period: HistoryPage.period(figures.months, language: language),
            total: Money.total(Double(figures.totalCents) / 100, language: language),
            caption: HistoryPage.caption(side, language: language),
            average: average.map { CategoryPage.average($0, language: language) },
            averageAmount: average.map { Money.total($0.amount, language: language) },
            averageSpoken: average.map { FixedCostWords.averageSpoken($0.cents, language: language) },
            fixed: fixedCents.map { FixedCostWords.fixedPart($0, side: side, language: language) },
            fixedSpoken: fixedCents.map { FixedCostWords.fixedSpoken($0, side: side, language: language) },
            fixedCostsLink: fixedCents == nil && hasFixedCosts,
            payback: payback.map { MonthRoot.paybackLine($0, language: language) },
            graph: historyGraph(side: side, months: figures.months),
            section: historySection(figures, language: language), lastMonth: figures.months.last)
    }

    /// The year asked for while it has months, else the newest.
    nonisolated static func historyYear(_ year: Int?, in years: [Int]) -> Int? {
        if let year, years.contains(year) { return year }
        return years.first
    }

    /// The year's points of the graph over every month (`startChart`), by their place among the dashboard's months, so
    /// a tap finds its month; the newest finished month marked (the running one where it is the only one).
    private func historyGraph(side: DashboardSide, months: [String]) -> MonthGraph {
        let points = startChart(side: side, scope: .overview).filter { point in
            monthKey(atChartIndex: point.index).map(months.contains) ?? false
        }
        let marked = points.last { !$0.running } ?? points.last
        return MonthGraph(points: points, chosen: marked?.index)
    }

    /// The year's rows as a month's page lists them, each with its share of the year's total; then Cash.
    private func historySection(_ figures: YearFigures, language: AppLanguage) -> MonthRoot.Section {
        let side = figures.side
        let meta = side == .income ? dashboard?.incomeBuckets ?? [] : dashboard?.categories ?? []
        let shares = ExpenseShares(figures.rows.map { CategoryTotal(name: $0.name, total: Double($0.cents) / 100) },
                                   total: Double(figures.totalCents) / 100, language: language)
        var rows: [MonthRoot.Row] = figures.rows.enumerated().compactMap { index, row in
            guard let category = meta.first(where: { $0.name == row.name }) else { return nil }
            return MonthRoot.Row(id: .category(row.name),
                                 kind: row.name == CategoryName.uncategorised ? .notSorted : .category,
                                 symbol: CategorySymbol.name(for: category.icon), color: category.color,
                                 name: CategoryName.shown(row.name, language: language), detail: nil,
                                 share: shares.shares.indices.contains(index) ? shares.shares[index].label : nil,
                                 amount: Money.total(Double(row.cents) / 100, language: language),
                                 route: categoryRoute(row.name, side: side, month: figures.months.last))
        }
        let empty = rows.isEmpty ? HistoryPage.nothing(side, language: language) : nil
        if let cash = historyCashRow(side: side, language: language) { rows.append(cash) }
        return MonthRoot.Section(side: side, rows: rows,
                                 note: shares.addsAboveWhole ? ExpenseShares.note(language: language) : nil, empty: empty)
    }

    /// Cash on the expenses side where the dashboard has cash: the way to its page over every month, with what that page
    /// counts (the cash without receipts in every month, as Overview's row had it), whatever year History shows.
    private func historyCashRow(side: DashboardSide, language: AppLanguage) -> MonthRoot.Row? {
        guard side == .expenses, hasCash else { return nil }
        return MonthRoot.Row(id: .cash, kind: .cash, symbol: "wallet.bifold", color: nil, name: language.string("Cash"),
                             detail: CashRowWording.line(unaccounted: cashUnaccounted(.overview), language: language),
                             share: nil, amount: nil, route: cashRoute(.overview))
    }
}
