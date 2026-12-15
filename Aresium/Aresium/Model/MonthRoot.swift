import Foundation

/// What the Month screen shows for the month Current shows (`DashboardStore.currentMonth`): the title and its menu,
/// the statement, the links and notes under it, the notices, Expenses and Income with their rows, what was not
/// counted. Every figure comes from the store and its number types (`StatementFigures`, `ExpenseShares`, the rows'
/// totals); nothing is added up here or in the screen.
struct MonthRoot {
    /// A month of the title's menu.
    struct MenuMonth: Identifiable, Equatable {
        let key: String
        let title: String
        var id: String { key }
    }

    /// A filled panel above Expenses, each with one action.
    enum Notice: Equatable, Identifiable {
        /// No category chosen yet: the category list.
        case chooseCategories
        /// Payments an import held back as maybe already there: the check.
        case paymentsToCheck(Int)
        /// Every import with bank payments is left out: Imports.
        case everyImportLeftOut

        var id: String {
            switch self {
            case .chooseCategories: "chooseCategories"
            case .paymentsToCheck: "paymentsToCheck"
            case .everyImportLeftOut: "openImports"
            }
        }

        func title(language: AppLanguage = .current) -> String {
            switch self {
            case .chooseCategories: ChooseCategoriesWording.cardTitle(language: language)
            case let .paymentsToCheck(count): ImportPresentation.openChecks(count, language: language)
            case .everyImportLeftOut: language.string("No bank payment counts")
            }
        }

        func line(language: AppLanguage = .current) -> String {
            switch self {
            case .chooseCategories: ChooseCategoriesWording.cardLine(language: language)
            case .paymentsToCheck: ImportPresentation.checkLine(language: language)
            case .everyImportLeftOut:
                language.string("Every import with bank payments is left out. Open Imports to take one back in.")
            }
        }

        /// The action's words, in the link colour.
        func action(language: AppLanguage = .current) -> String {
            switch self {
            case .chooseCategories: language.string("Choose categories")
            case .paymentsToCheck: language.string("Check payments")
            case .everyImportLeftOut: language.string("Open Imports")
            }
        }
    }

    /// One row of Expenses or Income: a category, Not sorted, or Cash.
    struct Row: Identifiable {
        enum Kind: Equatable { case category, notSorted, cash }

        let id: String
        let kind: Kind
        /// The category's SF Symbol (drawn filled, in ink).
        let symbol: String
        let name: String
        /// Under the name: Not sorted's "9 payments this month", Cash's line.
        let detail: String?
        /// Expenses only: the category's part of the month's expenses ("25 %", "<1 %").
        let share: String?
        /// Whole euros; "+" on income. None on Cash, whose line says what it counts.
        let amount: String?
        let route: DashboardRoute
    }

    struct Section {
        let side: DashboardSide
        let rows: [Row]
        /// Under the list: the one note when the shares add up to more than 100 %.
        let note: String?
        /// The side has no money this month: one quiet line in place of the rows.
        let empty: String?
    }

    /// `YYYY-MM`; nil while there is no month to show.
    let key: String?
    /// The month's name and year as the title ("December 2026"); without a month, what is missing; empty before the
    /// first dashboard.
    let title: String
    /// Without a month: why (as today's start screen says it).
    let emptyMessage: String?
    /// The title's menu, newest first; empty when there is only one month to choose.
    let menu: [MenuMonth]
    /// The menu's "Newest month": the running month's key while another one is shown.
    let newest: String?
    /// Above the statement: "December so far" while the month runs, "… · Left out" for a left-out month.
    let caption: String?
    let statement: StatementFigures?
    /// The month still runs: no rule, no weight on the result.
    let running: Bool
    /// "December so far ›" (the newest month while an older one shows; in a month's first days, the other way round).
    let otherMonth: MenuMonth?
    /// "Konten ›": the accounts page knows this month.
    let showsAccounts: Bool
    /// The paid-back notes under the statement (expenses', then income's when it says something else).
    let paybackNotes: [String]
    let notices: [Notice]
    let expenses: Section
    let income: Section
    let notCounted: [NotCountedRow]
    let foreignCurrency: ForeignCurrencyRow?
    /// "All payments ›": the month has payments.
    let showsAllPayments: Bool
}

extension MonthRoot {
    /// "9 payments this month" under Not sorted.
    static func paymentsThisMonth(_ count: Int, language: AppLanguage = .current) -> String {
        count == 1 ? language.string("1 payment this month") : language.string("\(count) payments this month")
    }

    /// The title: the month's full name and year ("December 2026"), whatever its state.
    static func title(_ key: String, language: AppLanguage = .current) -> String {
        guard let date = WidgetFormatting.monthDate(key) else { return key }
        let calendar = WidgetFormatting.calendar
        return date.formatted(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale,
                                               calendar: calendar, timeZone: calendar.timeZone).month(.wide).year())
    }
}

extension DashboardStore {
    /// The Month screen for Current's month. `paymentsToCheck`: what an import holds back for a check (`ImportStore`).
    func monthRoot(paymentsToCheck: Int = 0, language: AppLanguage = .current) -> MonthRoot {
        let scope = DashboardScope.current
        var notices: [MonthRoot.Notice] = []
        if waitsForCategories { notices.append(.chooseCategories) }
        if paymentsToCheck > 0 { notices.append(.paymentsToCheck(paymentsToCheck)) }
        if everyImportLeftOut { notices.append(.everyImportLeftOut) }
        guard let month = month(scope), let key = monthKey(scope) else {
            // Before the first dashboard there is nothing to name yet (the loading line says why).
            return MonthRoot(key: nil, title: dashboard == nil ? "" : language.string("No payments"),
                             emptyMessage: dashboard == nil ? nil : emptyMessage(language: language),
                             menu: [], newest: nil, caption: nil, statement: nil, running: false, otherMonth: nil,
                             showsAccounts: false, paybackNotes: [], notices: notices,
                             expenses: MonthRoot.Section(side: .expenses, rows: [], note: nil, empty: nil),
                             income: MonthRoot.Section(side: .income, rows: [], note: nil, empty: nil),
                             notCounted: [], foreignCurrency: nil, showsAllPayments: false)
        }
        let selectable = dashboard?.selectableMonths ?? []
        let menu = selectable.count > 1
            ? selectable.reversed().map { MonthRoot.MenuMonth(key: $0.key, title: ResultWording.month($0, language: language)) }
            : []
        let newest = dashboard?.barMonths.last.flatMap { $0.key == key ? nil : $0.key }
        let caption = month.partial || month.isLeftOut ? CurrentMonthWording.other(month, language: language) : nil
        let other = otherMonth(scope).map {
            MonthRoot.MenuMonth(key: $0.key, title: CurrentMonthWording.other($0, language: language))
        }
        // A payback links a payment back to an expense: in one month both sides name the same euros, said once.
        var notes: [String] = []
        for side in [DashboardSide.expenses, .income] {
            if let note = paybackNote(side: side, scope: scope)?.text(language: language), !notes.contains(note) {
                notes.append(note)
            }
        }
        let payments = dashboard?.transactions.contains { $0.month == key } == true
        return MonthRoot(key: key, title: MonthRoot.title(key, language: language), emptyMessage: nil, menu: menu,
                         newest: newest, caption: caption, statement: statement(scope, language: language),
                         running: month.partial, otherMonth: other,
                         showsAccounts: accountsPage(language: language)?.accounts.months[key] != nil,
                         paybackNotes: notes, notices: notices,
                         expenses: monthSection(.expenses, month: key, language: language),
                         income: monthSection(.income, month: key, language: language),
                         notCounted: notCounted(month: key), foreignCurrency: foreignCurrency(month: key),
                         showsAllPayments: payments)
    }

    private func emptyMessage(language: AppLanguage) -> String {
        everyImportLeftOut ? language.string("No payments in the numbers.") : language.string("No payments recorded.")
    }

    /// A side's rows, largest first as the engine counted (`rows(side:scope:)`), Not sorted among them with its count,
    /// then Cash on the expenses side where the dashboard has cash.
    private func monthSection(_ side: DashboardSide, month key: String, language: AppLanguage) -> MonthRoot.Section {
        let scope = DashboardScope.current
        let rows = rows(side: side, scope: scope)
        let shares = side == .expenses ? shares(side: side, scope: scope, language: language) : nil
        var shown: [MonthRoot.Row] = rows.enumerated().map { index, row in
            let name = row.category.name
            let notSorted = name == CategoryName.uncategorised
            let count = notSorted ? transactions(category: name, month: key, side: side).count : 0
            let amount = side == .income
                ? Cents.signed(Cents.of(row.total), withCents: false, language: language)
                : Money.total(row.total, language: language)
            return MonthRoot.Row(id: name, kind: notSorted ? .notSorted : .category,
                                 symbol: CategorySymbol.name(for: row.category.icon),
                                 name: CategoryName.shown(name, language: language),
                                 detail: notSorted ? MonthRoot.paymentsThisMonth(count, language: language) : nil,
                                 share: shares?.shares.indices.contains(index) == true ? shares?.shares[index].label : nil,
                                 amount: amount, route: route(category: name, side: side, scope: scope))
        }
        if side == .expenses, hasCash {
            shown.append(MonthRoot.Row(id: "cash", kind: .cash, symbol: "wallet.bifold", name: language.string("Cash"),
                                       detail: CashRowWording.line(unaccounted: cashUnaccounted(scope), language: language),
                                       share: nil, amount: nil, route: cashRoute(scope)))
        }
        let total = totals(scope).map { side == .income ? $0.income : $0.expense } ?? 0
        let empty = rows.isEmpty && Cents.of(total) == 0
            ? (side == .income ? language.string("No income this month.") : language.string("No spending this month."))
            : nil
        return MonthRoot.Section(side: side, rows: shown,
                                 note: shares?.addsAboveWhole == true ? ExpenseShares.note(language: language) : nil,
                                 empty: empty)
    }
}
