import Foundation

/// What the Month screen shows for the month Current shows (`DashboardStore.currentMonth`): its result as the big
/// number, the month's name under it, the cards for Income and Expenses, the notices, and the months to choose from.
/// Every figure comes from the store and its number types (`StatementFigures`, `MonthResult`); nothing is added up here
/// or in the screen.
struct MonthRoot {
    /// A month in the Month screen's list (and in its year list): its name and its result.
    struct ListMonth: Identifiable, Equatable {
        let key: String
        /// "December so far", "November", "December 2025" (another year than the newest month's), "Oct 2026, left out".
        let name: String
        /// The month's result in whole euros with its sign ("+€897"); nil without totals.
        let result: String?
        /// The month still runs: it stands quieter than the others.
        let running: Bool
        /// VoiceOver: the name and the result with its sign as a word.
        let spoken: String
        var id: String { key }
    }

    /// The months of one year in the year list, newest first.
    struct ListYear: Identifiable, Equatable {
        let year: Int
        let months: [ListMonth]
        /// The year's result: its months' results added up, signed, in whole euros ("+€3,200"); nil while none has one.
        var total: String? = nil
        var id: Int { year }
    }

    /// One of the two cards under the big number.
    struct Card: Identifiable, Equatable {
        let side: DashboardSide
        let title: String
        /// The side's total without a sign, in whole euros unless the statement shows cents.
        let amount: String
        /// The side's total as a number, euros with cents, without a sign.
        let value: Double
        /// The total as the Month screen's card shows it (`ShortAmount`).
        let short: ShortAmount.Parts
        var id: DashboardSide { side }

        init(side: DashboardSide, title: String, amount: String, value: Double, language: AppLanguage = .current) {
            self.side = side
            self.title = title
            self.amount = amount
            self.value = value
            short = ShortAmount.parts(value, language: language)
        }

        /// The card's test and screenshot name.
        var identifier: String { side == .income ? "incomeCard" : "expensesCard" }
    }

    /// The result's parts as the big number draws them: the sign, the currency before or after the digits as the
    /// language writes it, the digits. Read from the formatted amount, so the currency is `Money`'s.
    struct Hero: Equatable {
        /// "+", "−" or nothing (zero).
        let sign: String
        let prefix: String
        let number: String
        let suffix: String

        init(_ formatted: String) {
            var rest = Substring(formatted)
            if let first = rest.first, ["+", "−", "-"].contains(first) {
                sign = first == "-" ? "−" : String(first)
                rest = rest.dropFirst()
            } else {
                sign = ""
            }
            guard let start = rest.firstIndex(where: \.isNumber), let last = rest.lastIndex(where: \.isNumber) else {
                prefix = ""
                number = String(rest).trimmingCharacters(in: .whitespacesAndNewlines)
                suffix = ""
                return
            }
            prefix = String(rest[..<start]).trimmingCharacters(in: .whitespacesAndNewlines)
            number = String(rest[start...last])
            suffix = String(rest[rest.index(after: last)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// A quiet row under the cards, each with one action.
    enum Notice: Equatable, Identifiable {
        /// No category chosen yet: the category list.
        case chooseCategories
        /// Payments an import held back as maybe already there: the check.
        case paymentsToCheck(Int)
        /// Every import with bank payments is left out: Imports.
        case everyImportLeftOut
        /// After an update (`CountedTwice`): their list.
        case countedTwice(Int)

        var id: String {
            switch self {
            case .chooseCategories: "chooseCategories"
            case .paymentsToCheck: "paymentsToCheck"
            case .everyImportLeftOut: "openImports"
            case .countedTwice: "countedTwice"
            }
        }

        func title(language: AppLanguage = .current) -> String {
            switch self {
            case .chooseCategories: ChooseCategoriesWording.cardTitle(language: language)
            case let .paymentsToCheck(count): ImportPresentation.openChecks(count, language: language)
            case .everyImportLeftOut: language.string("No bank payment counts")
            case let .countedTwice(count): language.string("\(count) payments counted twice")
            }
        }

        func line(language: AppLanguage = .current) -> String {
            switch self {
            case .chooseCategories: ChooseCategoriesWording.cardLine(language: language)
            case .paymentsToCheck: ImportPresentation.checkLine(language: language)
            case .everyImportLeftOut:
                language.string("Every import with bank payments is left out. Open Imports to take one back in.")
            case let .countedTwice(count):
                count == 1 ? language.string("Now it counts once. Some past months can show less spending.")
                    : language.string("Now each counts once. Some past months can show less spending.")
            }
        }

        /// The action's words, in the link colour.
        func action(language: AppLanguage = .current) -> String {
            switch self {
            case .chooseCategories: language.string("Choose categories")
            case .paymentsToCheck: language.string("Check payments")
            case .everyImportLeftOut: language.string("Open Imports")
            case .countedTwice: language.string("See payments")
            }
        }
    }

    /// One row of Expenses or Income: a category, Not sorted, or Cash.
    struct Row: Identifiable {
        enum Kind: Equatable { case category, notSorted, cash }
        /// What the row is: a category by its name, or Cash, which no category's name can stand for.
        enum ID: Hashable {
            case category(String)
            case cash
        }

        let id: ID
        let kind: Kind
        /// The category's SF Symbol (drawn in lines, in steel or in its colour).
        let symbol: String
        /// The category's stored colour (`CategoryHue`); nil for Cash.
        let color: String?
        let name: String
        /// Under the name: Not sorted's "9 payments this month", Cash's line.
        let detail: String?
        /// The category's part of the side's counted total ("25 %", "<1 %"); none on Cash.
        let share: String?
        /// Whole euros, without a sign on either side. None on Cash, whose line says what it counts.
        let amount: String?
        let route: DashboardRoute

        /// The row's test and screenshot name.
        var identifier: String {
            switch id {
            case let .category(name): "row-\(name)"
            case .cash: "cashRow"
            }
        }

        /// What the guided tour points at on it: a category, by its name on the dashboard; nothing on Not sorted and Cash.
        var tourTarget: TourTarget? {
            guard kind == .category, case let .category(name) = id else { return nil }
            return .category(name)
        }
    }

    struct Section {
        let side: DashboardSide
        let rows: [Row]
        /// Under the list: the one note when the shares add up to more than 100 %.
        let note: String?
        /// The side has no category with money this month: one quiet line in place of the categories (the Cash row, if
        /// there is one, still under it, as today's list has it).
        let empty: String?
    }

    /// A paid-back note under a side's categories, naming its side: each side counts the links of its own payments, which may
    /// lie in another month than the other side's.
    struct PaybackLine: Identifiable, Equatable {
        let side: DashboardSide
        let text: String
        var id: DashboardSide { side }
    }

    /// `YYYY-MM`; nil while there is no month to show.
    let key: String?
    /// Under the big number: the month's name and year ("November 2026"), "December so far" while it runs, "…, left
    /// out" for a left-out month; without a month, what is missing; empty before the first dashboard.
    let title: String
    /// Without a month: why (as today's start screen says it).
    let emptyMessage: String?
    let statement: StatementFigures?
    /// The month still runs: its numbers can still change.
    let running: Bool
    /// Income, then Expenses; none without a month.
    let cards: [Card]
    var notices: [Notice]
    /// The list under "Months": the six newest months that can be chosen, newest first, and the chosen month above them
    /// when it is older. Without a shown month, every month that can be chosen, so none is out of reach.
    let months: [ListMonth]
    /// The chosen month's key, as the list marks it.
    let chosen: String?
    /// The Month screen's list: every month that can be chosen by year, newest first, each year with its result.
    let years: [ListYear]

    /// How many months the list shows.
    static let listed = 6
}

/// A month's page on one side (the Month screen's cards lead to it): Income and Expenses to switch between with their
/// totals, the side's paid-back note, its bar against the month's income, its rows (a category, Not sorted, Cash) with
/// their shares, what was not counted, foreign currency and the way to All payments. Always of its own month, whatever
/// the Month screen shows.
struct MonthCategories {
    /// `YYYY-MM`
    let key: String
    /// "November 2026", "December so far", "…, left out".
    let title: String
    let side: DashboardSide
    /// Income, then Expenses, each with its total as the Month screen's cards show it (empty without totals).
    let tabs: [MonthRoot.Card]
    let section: MonthRoot.Section
    let payback: MonthRoot.PaybackLine?
    /// The side's money against the month's income (`IncomeBar`); nil where there is nothing to measure.
    let bar: IncomeBar?
    let notCounted: [NotCountedRow]
    let foreignCurrency: ForeignCurrencyRow?
    /// The payments All payments lists, a payment on both sides once: the count on its row.
    let paymentCount: Int
}

/// What `monthRoot` built last: for the store's revision, the month shown, the day the app opened on, the language and the
/// payments that were counted twice.
struct MonthRootCache {
    let revision: Int
    let month: String?
    let openedOn: String?
    let language: AppLanguage
    let countedTwice: Set<String>
    /// Its notices: only the payments counted twice, for which every payment is looked at. The others are read anew each time.
    let root: MonthRoot
}

extension MonthRoot {
    /// A paid-back note under the side it belongs to ("excluding €64 paid back", "including €64 paid back"): whole
    /// euros, with cents where whole euros would say €0.
    static func paybackLine(_ note: PaybackNote, language: AppLanguage = .current) -> String {
        let cents = Cents.of(note.linked)
        let euros = Cents.unsigned(cents, withCents: Cents.whole(cents) == 0, language: language)
        return note.subtracted ? language.string("excluding \(euros) paid back")
            : language.string("including \(euros) paid back")
    }

    /// The title: the month's full name and year ("December 2026"), whatever its state.
    static func title(_ key: String, language: AppLanguage = .current) -> String {
        guard let date = WidgetFormatting.monthDate(key) else { return key }
        let calendar = WidgetFormatting.calendar
        return date.formatted(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale,
                                               calendar: calendar, timeZone: calendar.timeZone).month(.wide).year())
    }

    /// A month's name as a page names it: "December so far" while it runs, "…, left out" when left out, else its
    /// name and year.
    static func pageTitle(_ month: Month, language: AppLanguage = .current) -> String {
        month.partial || month.isLeftOut ? CurrentMonthWording.other(month, language: language)
            : title(month.key, language: language)
    }

    /// A month's name in a list: "December so far" while it runs, "…, left out" when left out, else its name, with
    /// its year where `year` is another than the list's own (`nil`: always without).
    static func listName(_ month: Month, listYear year: Int?, language: AppLanguage = .current) -> String {
        if month.partial || month.isLeftOut { return CurrentMonthWording.other(month, language: language) }
        guard let year, Int(month.key.prefix(4)) != year else {
            return CurrentMonthWording.monthName(month.key, language: language)
        }
        return title(month.key, language: language)
    }

    /// The months the Month screen lists out of `months` (newest first): the `count` newest, and the chosen month
    /// above them when it is older.
    static func listed(_ months: [ListMonth], chosen: String?, count: Int = listed) -> [ListMonth] {
        let newest = Array(months.prefix(count))
        guard let chosen, !newest.contains(where: { $0.key == chosen }),
              let row = months.first(where: { $0.key == chosen }) else { return newest }
        return [row] + newest
    }
}

extension DashboardStore {
    /// The Month screen for Current's month. `paymentsToCheck`: what an import holds back for a check (`ImportStore`).
    /// Built once per revision, month, opening day, language and payments counted twice; the other notices are read anew
    /// each time.
    func monthRoot(paymentsToCheck: Int = 0, language: AppLanguage = .current) -> MonthRoot {
        var notices: [MonthRoot.Notice] = []
        if waitsForCategories { notices.append(.chooseCategories) }
        if paymentsToCheck > 0 { notices.append(.paymentsToCheck(paymentsToCheck)) }
        if everyImportLeftOut { notices.append(.everyImportLeftOut) }
        let countedTwice = phone?.countedTwice.payments ?? []
        let month = currentMonth?.key
        var root: MonthRoot
        if let built = builtMonthRoot, built.revision == revision, built.month == month, built.openedOn == openedOn,
           built.language == language, built.countedTwice == countedTwice {
            root = built.root
        } else {
            root = buildMonthRoot(language: language)
            if let twice = phone?.countedTwice.notice(in: dashboard) { root.notices = [.countedTwice(twice.ids.count)] }
            builtMonthRoot = MonthRootCache(revision: revision, month: month, openedOn: openedOn, language: language,
                                            countedTwice: countedTwice, root: root)
        }
        root.notices = notices + root.notices
        return root
    }

    /// Every month that can be chosen, newest first, named for a list whose year is the newest month's.
    func listMonths(byYear: Bool = false, language: AppLanguage = .current) -> [MonthRoot.ListMonth] {
        let months = (dashboard?.selectableMonths ?? []).reversed()
        let newestYear = months.first.flatMap { Int($0.key.prefix(4)) }
        return months.map { month in
            let result = monthResult(month: month.key)
            return MonthRoot.ListMonth(
                key: month.key,
                name: MonthRoot.listName(month, listYear: byYear ? nil : newestYear, language: language),
                result: result.map { Money.signedTotal($0.value, language: language) }, running: month.partial,
                spoken: result.map { ResultWording.spoken(month, result: $0, language: language) }
                    ?? CurrentMonthWording.other(month, language: language))
        }
    }

    /// Every month that can be chosen, by year, newest first; each year's months named without it, each year's result
    /// its months' results added up in cents.
    func allMonths(language: AppLanguage = .current) -> [MonthRoot.ListYear] {
        let rows = listMonths(byYear: true, language: language)
        var years: [MonthRoot.ListYear] = []
        for row in rows {
            let year = Int(row.key.prefix(4)) ?? 0
            if let last = years.last, last.year == year {
                years[years.count - 1] = MonthRoot.ListYear(year: year, months: last.months + [row])
            } else {
                years.append(MonthRoot.ListYear(year: year, months: [row]))
            }
        }
        return years.map { year in
            let results = year.months.compactMap { monthResult(month: $0.key).map { Cents.of($0.value) } }
            return MonthRoot.ListYear(year: year.year, months: year.months, total: results.isEmpty ? nil
                : Money.signedTotal(Double(MonthRoot.yearCents(results)) / 100, language: language))
        }
    }

    private func buildMonthRoot(language: AppLanguage) -> MonthRoot {
        let scope = DashboardScope.current
        let all = listMonths(language: language)
        guard let month = month(scope), let key = monthKey(scope) else {
            // Before the first dashboard there is nothing to name yet (the loading line says why). Without a shown month
            // (every import left out), the months that can still be chosen stay in the list, as Numbers lists them.
            return MonthRoot(key: nil, title: dashboard == nil ? "" : language.string("No payments"),
                             emptyMessage: dashboard == nil ? nil : emptyMessage(language: language), statement: nil,
                             running: false, cards: [], notices: [], months: all, chosen: nil,
                             years: allMonths(language: language))
        }
        let statement = statement(scope, language: language)
        let cards = statement.map { figures in
            [MonthRoot.Card(side: .income, title: language.string("Income"), amount: figures.incomeAmount,
                           value: figures.incomeValue, language: language),
             MonthRoot.Card(side: .expenses, title: language.string("Expenses"), amount: figures.expensesAmount,
                           value: figures.expensesValue, language: language)]
        } ?? []
        let listed = MonthRoot.listed(all, chosen: key)
        return MonthRoot(key: key, title: MonthRoot.pageTitle(month, language: language), emptyMessage: nil,
                         statement: statement, running: month.partial, cards: cards, notices: [], months: listed,
                         chosen: key, years: allMonths(language: language))
    }

    private func emptyMessage(language: AppLanguage) -> String {
        everyImportLeftOut ? language.string("No payments in the numbers.") : language.string("No payments recorded.")
    }

    /// A month's page on `side`, of that month whatever Current shows.
    func monthCategories(month key: String, side: DashboardSide, language: AppLanguage = .current) -> MonthCategories {
        let scope = DashboardScope.month(key)
        let shown = dashboard?.months.first { $0.key == key }
        let payback = paybackNote(side: side, scope: scope).map {
            MonthRoot.PaybackLine(side: side, text: MonthRoot.paybackLine($0, language: language))
        }
        let statement = statement(scope, language: language)
        let tabs = [MonthRoot.Card(side: .income, title: language.string("Income"), amount: statement?.incomeAmount ?? "",
                                   value: statement?.incomeValue ?? 0, language: language),
                    MonthRoot.Card(side: .expenses, title: language.string("Expenses"),
                                   amount: statement?.expensesAmount ?? "",
                                   value: statement?.expensesValue ?? 0, language: language)]
        return MonthCategories(key: key,
                               title: shown.map { MonthRoot.pageTitle($0, language: language) }
                                   ?? MonthRoot.title(key, language: language),
                               side: side, tabs: tabs, section: monthSection(side, scope: scope, language: language),
                               payback: payback,
                               bar: incomeBar(side, scope: scope, withCents: statement?.withCents ?? false,
                                              language: language),
                               notCounted: notCounted(month: key), foreignCurrency: foreignCurrency(month: key),
                               paymentCount: monthPayments(key).count)
    }

    /// The side's bar against the month's income, from the month's counted totals and the side's rows in cents.
    func incomeBar(_ side: DashboardSide, scope: DashboardScope, withCents: Bool,
                   language: AppLanguage = .current) -> IncomeBar? {
        guard let totals = totals(scope) else { return nil }
        let rows = rows(side: side, scope: scope).map {
            IncomeBar.Row(name: $0.category.name, cents: Cents.of($0.total), color: $0.category.color)
        }
        return IncomeBar(side: side, income: Cents.of(totals.income), expenses: Cents.of(totals.expense), rows: rows,
                         withCents: withCents, language: language)
    }

    /// A side's rows, largest first as the engine counted (`rows(side:scope:)`), Not sorted among them with its count,
    /// then Cash on the expenses side where the dashboard has cash. Without a category row the side says so, as today's
    /// list does, and Cash still follows.
    private func monthSection(_ side: DashboardSide, scope: DashboardScope, language: AppLanguage) -> MonthRoot.Section {
        let key = monthKey(scope) ?? ""
        let rows = rows(side: side, scope: scope)
        let shares = shares(side: side, scope: scope, language: language)
        var shown: [MonthRoot.Row] = rows.enumerated().map { index, row in
            let name = row.category.name
            let notSorted = name == CategoryName.uncategorised
            let count = notSorted ? transactions(category: name, month: key, side: side).count : 0
            // A category opens its payments in this month (Not sorted with the sorting there); its months are one tap
            // further, the link at the list's end.
            let route = route(category: name, side: side, scope: scope)
            return MonthRoot.Row(id: .category(name), kind: notSorted ? .notSorted : .category,
                                 symbol: CategorySymbol.name(for: row.category.icon), color: row.category.color,
                                 name: CategoryName.shown(name, language: language),
                                 detail: notSorted ? SelectionWording.payments(count, language: language) : nil,
                                 share: shares?.shares.indices.contains(index) == true ? shares?.shares[index].label : nil,
                                 amount: Money.totalOrCents(row.total, language: language), route: route)
        }
        if side == .expenses, hasCash {
            shown.append(MonthRoot.Row(id: .cash, kind: .cash, symbol: "wallet.bifold", color: nil,
                                       name: language.string("Cash"),
                                       detail: CashRowWording.line(unaccounted: cashUnaccounted(scope), language: language),
                                       share: nil, amount: nil, route: cashRoute(scope)))
        }
        let empty = rows.isEmpty
            ? (side == .income ? language.string("No income this month.") : language.string("No spending this month."))
            : nil
        return MonthRoot.Section(side: side, rows: shown,
                                 note: shares?.addsAboveWhole == true ? ExpenseShares.note(language: language) : nil,
                                 empty: empty)
    }
}

extension MonthRoot {
    /// A year's result in cents: its months' results added up in `Int128`, so a year of huge months cannot overflow;
    /// it becomes euros only where it is written.
    nonisolated static func yearCents(_ months: [Int]) -> Int128 {
        months.reduce(Int128(0)) { $0 + Int128($1) }
    }
}
