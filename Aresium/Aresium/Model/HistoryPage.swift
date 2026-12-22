import Foundation

/// What History shows: one year, or every year at once.
nonisolated enum HistoryPeriod: Hashable, Sendable {
    case year(Int)
    case all
}

/// A period of the dashboard on one side, as History counts it (one year, or every year). Its months are the period's
/// months the dashboard counts (`barMonths`: not left out) that have totals, the running month among them; the side's
/// total and each category's (or income bucket's) total are added up over exactly those months, in whole cents
/// (`Cents.sum`) from the engine's month totals. The side's total counts each payment once (`MonthData.expense`,
/// `.income`); a payment in more than one category counts in each of their totals, as it does in a month's.
nonisolated struct YearFigures: Equatable {
    struct Row: Equatable {
        /// The category's (or income bucket's) name on the dashboard.
        let name: String
        let cents: Int
    }

    let period: HistoryPeriod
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
        self.init(dashboard, period: .year(year), side: side)
    }

    init(_ dashboard: Dashboard, period: HistoryPeriod, side: DashboardSide) {
        self.period = period
        self.side = side
        let months = Self.countedMonths(dashboard, period: period)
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
        countedMonths(dashboard, period: .year(year))
    }

    /// The period's months History counts, oldest first: the dashboard's counted months with totals (of the year).
    static func countedMonths(_ dashboard: Dashboard, period: HistoryPeriod) -> [Month] {
        dashboard.barMonths.filter { month in
            guard dashboard.byMonth[month.key] != nil else { return false }
            if case let .year(year) = period { return Int(month.key.prefix(4)) == year }
            return true
        }
    }

    /// The years that have such a month, newest first.
    static func years(_ dashboard: Dashboard) -> [Int] {
        let years = dashboard.barMonths.filter { dashboard.byMonth[$0.key] != nil }.compactMap { Int($0.key.prefix(4)) }
        return Array(Set(years)).sorted(by: >)
    }

    /// The period's average month on the side, by the engine's rule (`MonthlyAverage`). A year: the months the side's
    /// average counts (finished, not left out, from its first month on, `eligible(in:)`) that are among the year's
    /// months, each with the side's total (one without money as 0). Every year: the engine's average itself. nil
    /// without the engine's average, when its months are not all there any more, and below two such months.
    func average(_ base: MonthlyAverage?, in dashboard: Dashboard) -> MonthlyAverage? {
        average(base, in: dashboard) { key in
            dashboard.byMonth[key].map { side == .income ? $0.income : $0.expense } ?? 0
        }
    }

    /// A category's (or income bucket's) average month over the period by the same rule. `base` is its average by the
    /// engine's rule (`DashboardStore.categoryAverage`), which every year uses as it is; a year counts the months the
    /// side's average counts inside it, each with the category's total (one without it as 0).
    func average(category name: String, _ base: MonthlyAverage?, in dashboard: Dashboard) -> MonthlyAverage? {
        average(base, in: dashboard) { key in
            dashboard.byMonth[key].flatMap { month in
                (side == .income ? month.incomeBuckets : month.categories).first { $0.name == name }?.total
            } ?? 0
        }
    }

    private func average(_ base: MonthlyAverage?, in dashboard: Dashboard,
                         total: (String) -> Double) -> MonthlyAverage? {
        guard let base, let counted = base.eligible(in: dashboard.barMonths) else { return nil }
        guard case .year = period else { return base.count >= 2 ? base : nil }
        let keys = counted.map(\.key).filter { months.contains($0) }
        return MonthlyAverage.of(months: keys, total: total)
    }
}

/// History (the second tab) on one side, for one year or every year: the period it covers, its total, the average
/// month, the note on money paid back, the graph of the months, and the period's categories (or income sources) with
/// their totals and their shares of the period's total. Every figure is `YearFigures`' or the store's own.
struct HistoryPage {
    let side: DashboardSide
    /// Every year with months to show, newest first; more than one: the title offers them and every year.
    let years: [Int]
    /// The period shown; nil without months (no dashboard yet, or nothing counted: then only the line that there is
    /// nothing, and Cash).
    let shown: HistoryPeriod?
    /// The year shown; nil for every year and without months.
    let year: Int?
    /// "2026", "All years"; empty without months.
    let period: String
    /// The side's total over the period in whole euros, without a sign; nil without months.
    let total: String?
    /// What the total counts: "spent", "received" (VoiceOver's words after it; the side's tab says it on screen).
    let caption: String
    /// "Ø €1,565": the period's average month (`YearFigures.average`), as a category page writes it
    /// (`CategoryPage.average`); nil below two counted months.
    let average: String?
    /// The money in `average` ("€1,565").
    let averageAmount: String?
    /// VoiceOver's words for the average.
    let averageSpoken: String?
    /// "€946 fixed", in the newest year and over every year: the fixed (or regular) payments running now a month, the
    /// way to their page; nil in another year, without an average, or without one running.
    let fixed: String?
    /// The money in `fixed` ("€946").
    let fixedAmount: String?
    let fixedSpoken: String?
    /// The way to the fixed (or regular) payments at the end of the list, where the figures above do not offer it.
    let fixedCostsLink: Bool
    /// "excluding €64 paid back": what the side's payments of the period's months had paid back.
    let payback: String?
    /// The period's months on the side, the running one dashed; the newest finished month marked; over every year each
    /// year's label at its first month.
    let graph: MonthGraph
    /// The period's rows (a category, Not sorted, then Cash on the expenses side), the note when the shares add up to
    /// more than 100 %, or the line that there is nothing.
    let section: MonthRoot.Section
    /// The period's newest month: a category opens on it.
    let lastMonth: String?

    /// What the period's menu offers: each year, newest first, then every year (with more than one year).
    var periods: [HistoryPeriod] { years.map(HistoryPeriod.year) + (years.count > 1 ? [.all] : []) }

    /// "2026"; "All years".
    static func period(_ period: HistoryPeriod, language: AppLanguage = .current) -> String {
        switch period {
        case let .year(year): String(year)
        case .all: language.string("All years")
        }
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

extension DashboardPlace {
    /// The period History shows from this place: every year, or its year (nil: the newest).
    var historyPeriod: HistoryPeriod? { allYears ? .all : year.map(HistoryPeriod.year) }
}

extension DashboardStore {
    /// History on `side` for `year` (nil, or a year without months: the newest year).
    func historyPage(side: DashboardSide, year: Int?, language: AppLanguage = .current) -> HistoryPage {
        historyPage(side: side, period: year.map(HistoryPeriod.year), language: language)
    }

    /// History on `side` for `period` (`historyPeriod(_:in:)`: nil, or a year without months, the newest year).
    func historyPage(side: DashboardSide, period: HistoryPeriod?, language: AppLanguage = .current) -> HistoryPage {
        guard let dashboard, let shown = Self.historyPeriod(period, in: YearFigures.years(dashboard)) else {
            // No year to show: once there is a dashboard, the line that there is nothing, and Cash where there is cash
            // (its page has every month's).
            let rows = dashboard == nil ? [] : historyCashRow(side: side, language: language).map { [$0] } ?? []
            let empty = dashboard == nil ? nil : HistoryPage.nothing(side, language: language)
            return HistoryPage(side: side, years: [], shown: nil, year: nil, period: "", total: nil,
                               caption: HistoryPage.caption(side, language: language), average: nil, averageAmount: nil,
                               averageSpoken: nil, fixed: nil, fixedAmount: nil, fixedSpoken: nil, fixedCostsLink: false,
                               payback: nil, graph: MonthGraph(points: [], chosen: nil),
                               section: MonthRoot.Section(side: side, rows: rows, note: nil, empty: empty), lastMonth: nil)
        }
        let years = YearFigures.years(dashboard)
        let figures = YearFigures(dashboard, period: shown, side: side)
        let average = figures.average(monthlyAverage(side: side), in: dashboard)
        // What runs now a month belongs to the newest year, and to every year.
        let now = shown == .all || shown == years.first.map(HistoryPeriod.year)
        let fixedCents = now && average != nil ? AverageLine.fixedCents(fixedCosts(side: side)) : nil
        let list = fixedCosts(side: side)
        let hasFixedCosts = list.map { !($0.running.isEmpty && $0.ended.isEmpty && $0.takenOut.isEmpty) } ?? false
        let payback = paybackNote(side: side, months: figures.months)
        let year: Int? = if case let .year(year) = shown { year } else { nil }
        return HistoryPage(
            side: side, years: years, shown: shown, year: year,
            period: HistoryPage.period(shown, language: language),
            total: Money.totalOrCents(Double(figures.totalCents) / 100, language: language),
            caption: HistoryPage.caption(side, language: language),
            average: average.map { CategoryPage.average($0, language: language) },
            averageAmount: average.map { Money.total($0.amount, language: language) },
            averageSpoken: average.map { FixedCostWords.averageSpoken($0.cents, language: language) },
            fixed: fixedCents.map { FixedCostWords.fixedPart($0, side: side, language: language) },
            fixedAmount: fixedCents.map { Money.total(Double($0) / 100, language: language) },
            fixedSpoken: fixedCents.map { FixedCostWords.fixedSpoken($0, side: side, language: language) },
            fixedCostsLink: fixedCents == nil && hasFixedCosts,
            payback: payback.map { MonthRoot.paybackLine($0, language: language) },
            graph: historyGraph(side: side, months: figures.months, byYear: shown == .all),
            section: historySection(figures, language: language), lastMonth: figures.months.last)
    }

    /// The period asked for while it has months: every year with more than one year (else the one), a year while it has
    /// months; else the newest year. nil without a year.
    nonisolated static func historyPeriod(_ period: HistoryPeriod?, in years: [Int]) -> HistoryPeriod? {
        guard let newest = years.first else { return nil }
        switch period {
        case .all: return years.count > 1 ? .all : .year(newest)
        case let .year(year)?: return .year(years.contains(year) ? year : newest)
        case nil: return .year(newest)
        }
    }

    /// The year asked for while it has months, else the newest.
    nonisolated static func historyYear(_ year: Int?, in years: [Int]) -> Int? {
        if let year, years.contains(year) { return year }
        return years.first
    }

    /// The period's points of the graph over every month (`startChart`), by their place among the dashboard's months,
    /// so a tap finds its month; the newest finished month marked (the running one where it is the only one). `byYear`
    /// (every year): the axis labels each year at its first month.
    private func historyGraph(side: DashboardSide, months: [String], byYear: Bool) -> MonthGraph {
        let points = startChart(side: side, scope: .overview).filter { point in
            monthKey(atChartIndex: point.index).map(months.contains) ?? false
        }
        let marked = points.last { !$0.running } ?? points.last
        var graph = MonthGraph(points: points, chosen: marked?.index)
        if byYear { graph.labels = Self.yearLabels(points.map { (index: $0.index, month: monthKey(atChartIndex: $0.index)) }) }
        return graph
    }

    /// Where a tap on a month of the page's graph leads: that month's page on the side; nil for a month History doesn't
    /// count (left out), which has no point.
    func historyMonth(_ page: HistoryPage, atChartIndex index: Int) -> DashboardRoute? {
        guard page.graph.points.contains(where: { $0.index == index }) else { return nil }
        return monthKey(atChartIndex: index).map { .monthCategories(month: $0, side: page.side) }
    }

    /// Each year's label ("2025") at its first point, every second year where there are more than six.
    nonisolated static func yearLabels(_ points: [(index: Int, month: String?)]) -> [Int: String] {
        var firsts: [(index: Int, year: String)] = []
        for point in points {
            guard let month = point.month else { continue }
            let year = String(month.prefix(4))
            if firsts.last?.year != year { firsts.append((point.index, year)) }
        }
        let kept = firsts.count > 6 ? firsts.enumerated().filter { $0.offset.isMultiple(of: 2) }.map(\.element) : firsts
        return Dictionary(kept.map { ($0.index, $0.year) }, uniquingKeysWith: { first, _ in first })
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
                                 amount: Money.totalOrCents(Double(row.cents) / 100, language: language),
                                 route: categoryRoute(row.name, side: side, month: figures.months.last,
                                                      period: figures.period))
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
