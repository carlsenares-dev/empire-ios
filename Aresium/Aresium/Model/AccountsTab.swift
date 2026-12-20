import Foundation

/// The Accounts tab: today's total over every account as the big number, the graph of the total at each month's end,
/// and each account with today's balance. Every figure is the engine's (`AccountsProjection`), never added up here: the
/// total is `latest.totalCents`, which the engine gives only while every account's balance is known today; without it
/// the tab says how many are known ("2 of 3 known", the engine's counts) rather than showing another number in its
/// place, and that there is no balance when none is.
struct AccountsTab: Equatable {
    struct Row: Identifiable, Equatable {
        /// The account's id in the projection.
        let id: String
        let name: String
        /// Today's balance in whole euros, cents under €1 (a minus below 0, `AccountsPage.balance`); nil: none today
        /// (the row offers to enter one).
        let balance: String?
        /// VoiceOver: the name and the balance, or that there is none.
        let spoken: String
    }

    /// Today's total in whole euros, cents under €1 (the engine's, as `AccountsPage.balance` writes it); nil while an
    /// account has no balance today.
    let total: String?
    /// "2 of 3 known" while some but not all accounts have a balance today (the engine's counts); nil otherwise.
    let known: String?
    /// The day the total is of ("17 December"), for VoiceOver.
    let day: String
    /// The total at each month's end, today's marked; a month without a known total is a gap, its name still under the
    /// line (every month of the projection is on its axis).
    let graph: MonthGraph
    /// The projection's accounts, in its order.
    let rows: [Row]
}

/// An account's page on one of the projection's months: its balance at the month's end ("Today" for the running month),
/// the month's change, where the balance comes from, the graph of its balance at each month's end with the month marked,
/// and the months to choose from with its balance at each one's end.
struct BankAccountPage: Equatable {
    let id: String
    let name: String
    /// The chosen month (`YYYY-MM`).
    let month: String
    /// The balance at the month's end in whole euros, cents under €1 (a minus below 0); nil: none for that month.
    let balance: String?
    /// "End of November 2026"; "Today" for the running month.
    let when: String
    /// "+€897 in November": the engine's change of the account in the month; nil when the month does not list it.
    let change: String?
    /// "From the file, 30 November", "Worked out from what you typed", "Balance unknown"; nil for a source the app does
    /// not know.
    let source: String?
    /// The account has a typed balance: the page offers to edit it.
    let editsTypedBalance: Bool
    /// The month lists the account without a balance (the running month: whenever it has none): the page offers to enter
    /// one for it. An earlier month only once the account has payments by then: before its first one the engine gives no
    /// month a balance, so one typed there would never show on it.
    let offersBalanceEntry: Bool
    /// The day the month's balance is of (the month's end; today for the running month), where the typed-balance sheet
    /// opens from the page; nil when the projection has no day for the month.
    let balanceDay: String?
    /// The projection's months, oldest first: a point of `graph` is at its month's place here.
    let keys: [String]
    let graph: MonthGraph
    /// Every month of the projection, newest first, the running one as "Today", each with the account's balance.
    let months: [MonthRoot.ListMonth]
}

@MainActor extension AccountsPage {
    /// The Accounts tab of these accounts.
    func tab() -> AccountsTab {
        let latest = accounts.latest
        let rows = latest.rows.map { row in
            let name = name(of: row.accountId)
            let balance = row.balanceCents.map { Self.balance($0, language: language) }
            return AccountsTab.Row(id: row.accountId, name: name, balance: balance,
                                   spoken: [name, balance ?? language.string("No balance")].joined(separator: ", "))
        }
        let series = totalSeries
        let today = keys.firstIndex(of: runningKey)
        let known = latest.totalCents == nil && latest.knownCount > 0
            ? language.string("\(latest.knownCount) of \(latest.accountCount) known") : nil
        return AccountsTab(total: latest.totalCents.map { Self.balance($0, language: language) }, known: known,
                           day: Self.day(latest.asOf, language: language),
                           graph: accountGraph(series, chosen: today ?? series.last?.index), rows: rows)
    }

    /// The account's page on `month` (nil, or a month the projection does not have: the running month, else the
    /// newest); nil when the projection does not know the account.
    func account(_ id: String, month: String?) -> BankAccountPage? {
        guard accounts.latest.rows.contains(where: { $0.accountId == id })
                || accounts.months.values.contains(where: { $0.rows.contains { $0.accountId == id } }),
              let key = month.flatMap({ accounts.months[$0] != nil ? $0 : nil })
                ?? (accounts.months[runningKey] != nil ? runningKey : keys.last) else { return nil }
        let row = row(id, in: key)
        let source: String? = row.flatMap { row in
            guard row.balanceCents != nil else { return language.string("Balance unknown") }
            switch row.source {
            case "bank":
                return row.sourceDay.flatMap { LedgerExport.isDay($0) ? $0 : nil }
                    .map { language.string("From the file, \(Self.day($0, language: language))") }
                    ?? language.string("From the file")
            case "typed": return language.string("Worked out from what you typed")
            default: return nil
            }
        }
        let series = accountSeries(id)
        let newestYear = keys.last.flatMap { Int($0.prefix(4)) }
        let months = keys.reversed().map { key in
            let balance = self.row(id, in: key)?.balanceCents.map { Self.balance($0, language: language) }
            let name = listName(key, year: newestYear)
            return MonthRoot.ListMonth(key: key, name: name, result: balance, running: key == runningKey,
                                       spoken: [name, balance ?? language.string("No balance")].joined(separator: ", "))
        }
        return BankAccountPage(
            id: id, name: name(of: id), month: key,
            balance: row?.balanceCents.map { Self.balance($0, language: language) },
            when: key == runningKey ? language.string("Today")
                : language.string("End of \(MonthRoot.title(key, language: language))"),
            change: row.map { language.string("\(Self.signed($0.changeCents, language: language)) in \(monthName(key))") },
            source: source,
            editsTypedBalance: typedBalances.contains(id) || row?.source == "typed",
            offersBalanceEntry: row.map { $0.balanceCents == nil && (key == runningKey || hasPayments(id, by: key)) }
                ?? (key == runningKey),
            balanceDay: accounts.months[key].map(\.asOf).flatMap { LedgerExport.isDay($0) ? $0 : nil }, keys: keys,
            graph: accountGraph(series, chosen: keys.firstIndex(of: key)), months: months)
    }

    /// The account's name as the bank's file gives it, else "Account".
    func name(of id: String) -> String { names[id] ?? language.string("Account") }

    /// The account changed in `key` or a month before it: it had payments by that month's end. The projection has no
    /// day of an account's first payment; a month whose payments add up to exactly 0 counts as none.
    private func hasPayments(_ id: String, by key: String) -> Bool {
        keys.contains { $0 <= key && (row(id, in: $0)?.changeCents ?? 0) != 0 }
    }

    /// A month in the account's list: "Today" for the running month, "…, left out", else its name, with its year where
    /// it is another than the newest month's.
    private func listName(_ key: String, year: Int?) -> String {
        if key == runningKey { return language.string("Today") }
        if let month = dashboardMonths[key], month.isLeftOut { return CurrentMonthWording.other(month, language: language) }
        guard let year, Int(key.prefix(4)) != year else { return CurrentMonthWording.monthName(key, language: language) }
        return MonthRoot.title(key, language: language)
    }
}

extension DashboardStore {
    /// The Accounts tab; nil while there is no dashboard or its accounts are unavailable (`accountsPage`).
    func accountsTab(language: AppLanguage = .current) -> AccountsTab? { accountsPage(language: language)?.tab() }

    /// An account's page on `month`; nil while the accounts are unavailable or do not know the account.
    func accountPage(_ id: String, month: String?, language: AppLanguage = .current) -> BankAccountPage? {
        accountsPage(language: language)?.account(id, month: month)
    }
}

@MainActor extension AccountsPage {
    /// A balance graph over the months from the first with a balance (`axis` from there), years on its axis over a long
    /// span (`MonthGraph.labels`).
    func accountGraph(_ series: [ChartPoint], chosen: Int?) -> MonthGraph {
        let shown = series.first.map { first in axis.filter { $0.index >= first.index } } ?? axis
        var graph = MonthGraph(points: series, chosen: chosen, axis: shown)
        graph.labels = MonthGraph.labels(shown) { keys.indices.contains($0) ? keys[$0] : nil }
        return graph
    }
}
