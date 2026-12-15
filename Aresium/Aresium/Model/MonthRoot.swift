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
        /// What the row is: a category by its name, or Cash, which no category's name can stand for.
        enum ID: Hashable {
            case category(String)
            case cash
        }

        let id: ID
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

        /// The row's test and screenshot name.
        var identifier: String {
            switch id {
            case let .category(name): "row-\(name)"
            case .cash: "cashRow"
            }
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

    /// A paid-back note under the statement, naming its side: each side counts the links of its own payments, which may
    /// lie in another month than the other side's.
    struct PaybackLine: Identifiable, Equatable {
        let side: DashboardSide
        let text: String
        var id: DashboardSide { side }
    }

    /// The way to the month's accounts under the statement.
    enum AccountsLink: Equatable {
        /// The accounts have this month: "Konten ›".
        case month
        /// The engine's accounts check failed: "Accounts unavailable", as the Numbers screen says.
        case unavailable
        /// No accounts, or none for this month.
        case none
    }

    /// `YYYY-MM`; nil while there is no month to show.
    let key: String?
    /// The month's name and year as the title ("December 2026"); without a month, what is missing; empty before the
    /// first dashboard.
    let title: String
    /// Without a month: why (as today's start screen says it).
    let emptyMessage: String?
    /// The title's menu, newest first; empty when there is only the shown month to choose. Without a shown month,
    /// every month that can be chosen (a left-out month with cash or receipts), so none is out of reach.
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
    let accounts: AccountsLink
    /// The paid-back notes under the statement: expenses', then income's, each naming its side.
    let paybackNotes: [PaybackLine]
    var notices: [Notice]
    let expenses: Section
    let income: Section
    let notCounted: [NotCountedRow]
    let foreignCurrency: ForeignCurrencyRow?
    /// "All payments ›": the page will list rows (a month of only transfers, savings or foreign currency has its
    /// payments under Not counted, and no link to a page without them).
    let showsAllPayments: Bool
}

/// What `monthRoot` built last: for the store's revision, the month shown, the day the app opened on and the language.
struct MonthRootCache {
    let revision: Int
    let month: String?
    let openedOn: String?
    let language: AppLanguage
    /// Without its notices, which are read anew each time.
    let root: MonthRoot
}

extension MonthRoot {
    /// "9 payments this month" under Not sorted.
    static func paymentsThisMonth(_ count: Int, language: AppLanguage = .current) -> String {
        count == 1 ? language.string("1 payment this month") : language.string("\(count) payments this month")
    }

    /// A paid-back note naming its side ("Expenses exclude €64.00 paid back").
    static func paybackLine(_ note: PaybackNote, side: DashboardSide, language: AppLanguage = .current) -> String {
        let euros = Money.precise(note.linked, language: language)
        return switch (side, note.subtracted) {
        case (.expenses, true): language.string("Expenses exclude \(euros) paid back")
        case (.income, true): language.string("Income excludes \(euros) paid back")
        case (.expenses, false): language.string("Expenses include \(euros) paid back")
        case (.income, false): language.string("Income includes \(euros) paid back")
        }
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
    /// Built once per revision, month, opening day and language; the notices are read anew each time.
    func monthRoot(paymentsToCheck: Int = 0, language: AppLanguage = .current) -> MonthRoot {
        var notices: [MonthRoot.Notice] = []
        if waitsForCategories { notices.append(.chooseCategories) }
        if paymentsToCheck > 0 { notices.append(.paymentsToCheck(paymentsToCheck)) }
        if everyImportLeftOut { notices.append(.everyImportLeftOut) }
        let month = currentMonth?.key
        var root: MonthRoot
        if let built = builtMonthRoot, built.revision == revision, built.month == month, built.openedOn == openedOn,
           built.language == language {
            root = built.root
        } else {
            root = buildMonthRoot(language: language)
            builtMonthRoot = MonthRootCache(revision: revision, month: month, openedOn: openedOn, language: language,
                                            root: root)
        }
        root.notices = notices
        return root
    }

    private func buildMonthRoot(language: AppLanguage) -> MonthRoot {
        let scope = DashboardScope.current
        let selectable = dashboard?.selectableMonths ?? []
        let menuMonths = selectable.reversed().map {
            MonthRoot.MenuMonth(key: $0.key, title: ResultWording.month($0, language: language))
        }
        guard let month = month(scope), let key = monthKey(scope) else {
            // Before the first dashboard there is nothing to name yet (the loading line says why). Without a shown month
            // (every import left out), the months that can still be chosen stay in the menu, as Numbers lists them.
            return MonthRoot(key: nil, title: dashboard == nil ? "" : language.string("No payments"),
                             emptyMessage: dashboard == nil ? nil : emptyMessage(language: language),
                             menu: menuMonths, newest: nil, caption: nil, statement: nil, running: false,
                             otherMonth: nil, accounts: .none, paybackNotes: [], notices: [],
                             expenses: MonthRoot.Section(side: .expenses, rows: [], note: nil, empty: nil),
                             income: MonthRoot.Section(side: .income, rows: [], note: nil, empty: nil),
                             notCounted: [], foreignCurrency: nil, showsAllPayments: false)
        }
        let newest = dashboard?.barMonths.last.flatMap { $0.key == key ? nil : $0.key }
        let caption = month.partial || month.isLeftOut ? CurrentMonthWording.other(month, language: language) : nil
        let other = otherMonth(scope).map {
            MonthRoot.MenuMonth(key: $0.key, title: CurrentMonthWording.other($0, language: language))
        }
        let notes = DashboardSide.allCases.compactMap { side in
            paybackNote(side: side, scope: scope).map {
                MonthRoot.PaybackLine(side: side, text: MonthRoot.paybackLine($0, side: side, language: language))
            }
        }
        return MonthRoot(key: key, title: MonthRoot.title(key, language: language), emptyMessage: nil,
                         menu: selectable.count > 1 ? menuMonths : [], newest: newest, caption: caption,
                         statement: statement(scope, language: language), running: month.partial, otherMonth: other,
                         accounts: accountsLink(month: key), paybackNotes: notes, notices: [],
                         expenses: monthSection(.expenses, month: key, language: language),
                         income: monthSection(.income, month: key, language: language),
                         notCounted: notCounted(month: key), foreignCurrency: foreignCurrency(month: key),
                         showsAllPayments: !monthPayments(key).isEmpty)
    }

    /// As the Numbers screen: the link where the accounts have the month, "Accounts unavailable" where the engine's
    /// accounts check failed (`AccountsPage` is nil for the same projection), nothing without accounts.
    private func accountsLink(month key: String) -> MonthRoot.AccountsLink {
        guard let accounts = dashboard?.accounts else { return .none }
        guard accounts.error == nil, !accounts.months.isEmpty else { return .unavailable }
        return accounts.months[key] != nil ? .month : .none
    }

    private func emptyMessage(language: AppLanguage) -> String {
        everyImportLeftOut ? language.string("No payments in the numbers.") : language.string("No payments recorded.")
    }

    /// A side's rows, largest first as the engine counted (`rows(side:scope:)`), Not sorted among them with its count,
    /// then Cash on the expenses side where the dashboard has cash. Without a category row the side says so, as today's
    /// list does, and Cash still follows.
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
            return MonthRoot.Row(id: .category(name), kind: notSorted ? .notSorted : .category,
                                 symbol: CategorySymbol.name(for: row.category.icon),
                                 name: CategoryName.shown(name, language: language),
                                 detail: notSorted ? MonthRoot.paymentsThisMonth(count, language: language) : nil,
                                 share: shares?.shares.indices.contains(index) == true ? shares?.shares[index].label : nil,
                                 amount: amount, route: route(category: name, side: side, scope: scope))
        }
        if side == .expenses, hasCash {
            shown.append(MonthRoot.Row(id: .cash, kind: .cash, symbol: "wallet.bifold", name: language.string("Cash"),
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
