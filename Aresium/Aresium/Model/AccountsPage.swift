import Foundation

nonisolated struct AccountsPage {
    /// What the graph draws: the accounts' total while today's is known, else their change since the first month
    /// (the total requires a known balance for every listed account).
    enum ChartMode: Equatable { case total, change }

    /// A line of the month's card: its words, its signed amount and a smaller line beneath.
    struct Line: Equatable {
        let title: String
        let amount: String
        var detail: String? = nil
        /// VoiceOver: the words, the amount with its sign as a word, the line beneath.
        let spoken: String
    }

    struct Card: Equatable {
        /// The month in capitals: "November", the running one "December so far".
        let heading: String
        /// Result, Savings & investing, Own transfers and Counted differently (the last two only when not zero).
        let lines: [Line]
        let onAccounts: Line
    }

    /// Where an account's balance comes from, as the row's grey line says it.
    enum Source: Equatable {
        /// A bank's file: "From the file, 30 October" (the day when the engine gives one).
        case file(day: String?)
        /// Counted on from a balance the person typed (the pen).
        case typed
        /// No balance: the contract carries no reason, so the row says only "Balance unknown".
        case unknown
        /// A balance whose source the app doesn't know (read leniently): no line.
        case unnamed
    }

    struct Row: Equatable, Identifiable {
        let id: String
        let name: String
        /// The balance at the month's end; nil: unknown (the row offers "Add balance").
        let balance: String?
        let source: Source
        /// The source's words; nil for `.unnamed`.
        let sourceLine: String?
        let editsTypedBalance: Bool
        /// The month's change, signed, under the balance or the button: there for unknown accounts too.
        let change: String
        let spokenChange: String
        var moved = true
    }

    struct Accounts: Equatable {
        /// "Accounts on 31 October", "Accounts on 30 November, 1 of 3 known".
        let heading: String
        /// The day the balances are of (`YYYY-MM-DD`: the month's end, today for the running month), where "Add balance"
        /// opens the typed-balance sheet; nil when the projection gives no day.
        let day: String?
        let rows: [Row]
    }

    /// The header beside "Accounts": today's total and its day, or the change since the first month.
    struct Header: Equatable {
        let amount: String?
        let caption: String?
    }

    let accounts: AccountsProjection
    /// The months, oldest first (`YYYY-MM`).
    let keys: [String]
    let names: [String: String]
    /// Latest evidence for each known balance at the dashboard cutoff.
    let balanceDays: [String: String]
    /// The accounts that have a typed balance (`Dashboard.typedBalanceAccounts`).
    let typedBalances: Set<String>
    /// The accounts missing from `accounts` as their payments are in another currency (`Dashboard.otherCurrencyAccounts`).
    let otherCurrency: Set<String>
    let dashboardMonths: [String: Month]
    /// The two categories' names as the person's categories show them (the engine's catalog).
    private let savings: String
    private let ownTransfers: String
    let language: AppLanguage

    /// nil: the accounts are unavailable (no projection, an engine failure such as `reconciliationMismatch`, or no month);
    /// the page then shows that state and never a part of the card.
    init?(_ accounts: AccountsProjection?, names: [String: String], typedBalances: Set<String> = [],
          lastBookingDays: [String: String] = [:], otherCurrency: Set<String> = [], months: [Month],
          savings: String, ownTransfers: String, language: AppLanguage = .current) {
        guard let accounts, accounts.error == nil, !accounts.months.isEmpty else { return nil }
        var days: [String: String] = [:]
        for row in accounts.latest.rows where row.balanceCents != nil {
            let source = row.sourceDay.flatMap { LedgerExport.isDay($0) && $0 <= accounts.latest.asOf ? $0 : nil }
            days[row.accountId] = [source, lastBookingDays[row.accountId]].compactMap { $0 }.max()
        }
        balanceDays = days
        self.accounts = accounts
        keys = accounts.months.keys.sorted()
        self.names = names
        self.typedBalances = typedBalances
        self.otherCurrency = otherCurrency
        dashboardMonths = Dictionary(months.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        self.savings = savings
        self.ownTransfers = ownTransfers
        self.language = language
    }

    /// Today's month, which is still running (its point is dashed, its card "so far").
    var runningKey: String { String(accounts.latest.asOf.prefix(7)) }

    /// The month a page opens on: the one asked for while the accounts have it, else the newest.
    func opening(_ key: String) -> String { accounts.months[key] != nil ? key : keys.last ?? key }

    /// The month before or after `key` (VoiceOver's adjustable action); nil at either end.
    func month(after key: String, by step: Int) -> String? {
        guard let index = keys.firstIndex(of: key), keys.indices.contains(index + step) else { return nil }
        return keys[index + step]
    }

    // MARK: - header, range, graph

    var chartMode: ChartMode { accounts.latest.totalCents == nil ? .change : .total }

    var header: Header {
        let latest = accounts.latest
        if let total = latest.totalCents {
            return Header(amount: Self.balance(total, language: language),
                          caption: language.string("on \(Self.day(latest.asOf, language: language))"))
        }
        guard let today = accounts.months[runningKey], today.asOf == latest.asOf, let first = keys.first else {
            return Header(amount: nil, caption: nil)
        }
        return Header(amount: Self.signed(today.changeSinceStartCents, language: language),
                      caption: language.string("since \(monthName(first))"))
    }

    var range: String {
        guard let first = keys.first, let last = keys.last else { return "" }
        return first == last ? title(first) : "\(title(first)) – \(title(last))"
    }

    /// The graph's points, one per month at its end: the total (or the change since the first month, `chartMode`), from
    /// the engine's `absolutePoints` and `changePoints`. A month left out of the numbers or without a known total has no
    /// point, and the line parts there (each `segment` is its own line); so does an unknown total the engine reports
    /// between two month ends (a break's first or last day).
    var chart: [ChartPoint] { series(chartMode) }

    /// The accounts' total at each month's end, as `chart` draws it in its total mode, whatever today's total is (a
    /// month without a known total is a gap); the running month's point is today's balance, drawn as the others.
    var totalSeries: [ChartPoint] { series(.total, marksRunning: false) }

    private func series(_ mode: ChartMode, marksRunning: Bool = true) -> [ChartPoint] {
        var points: [ChartPoint] = []
        var segment = 0
        var previousEnd: String?
        for (index, key) in keys.enumerated() {
            guard let month = accounts.months[key] else { continue }
            if mode == .total, let previousEnd, accounts.absolutePoints.contains(where: {
                $0.asOf > previousEnd && $0.asOf < month.asOf && $0.totalCents == nil
            }) {
                segment += 1
            }
            previousEnd = month.asOf
            guard let cents = pointCents(key, mode: mode) else {
                segment += 1
                continue
            }
            points.append(ChartPoint(index: index, label: shortTitle(key), value: Double(cents) / 100, title: title(key),
                                     running: marksRunning && key == runningKey, segment: segment))
        }
        return points
    }

    /// A month's point on the graph: the engine's total or change at the month's end; nil for a month left out of the
    /// numbers, an unknown total, or no point at that day.
    private func pointCents(_ key: String, mode: ChartMode? = nil) -> Int? {
        guard let month = accounts.months[key], dashboardMonths[key]?.isLeftOut != true else { return nil }
        switch mode ?? chartMode {
        case .total: return accounts.absolutePoints.first { $0.asOf == month.asOf }?.totalCents
        case .change: return accounts.changePoints.first { $0.asOf == month.asOf }?.changeSinceStartCents
        }
    }

    // MARK: - one account

    /// The account's row of a month (its balance at the month's end, the month's change, where the balance comes from);
    /// nil when the month or the account is not in the projection.
    func row(_ id: String, in key: String) -> AccountsProjection.BalanceRow? {
        accounts.months[key]?.rows.first { $0.accountId == id }
    }

    /// One account's balance at each month's end (`months[key].rows`), a point per month of the projection; a month
    /// without a balance for it (unknown, or the account not there yet) or left out of the numbers is a gap, and the
    /// line parts there. The running month's point is today's balance, drawn as the others.
    func accountSeries(_ id: String) -> [ChartPoint] {
        ChartBalances.points(keys.map { key -> Double? in
            guard dashboardMonths[key]?.isLeftOut != true, let cents = row(id, in: key)?.balanceCents else { return nil }
            return Double(cents) / 100
        }) { index, value, segment in
            ChartPoint(index: index, label: shortTitle(keys[index]), value: value, title: title(keys[index]),
                       segment: segment)
        }
    }

    /// Every month under the graph, a point or not, so a gap keeps its name and can still be picked.
    var axis: [ChartPoint] {
        keys.enumerated().map { index, key in ChartPoint(index: index, label: shortTitle(key), value: 0, title: title(key)) }
    }

    func index(of key: String) -> Int? { keys.firstIndex(of: key) }

    func spoken(_ key: String) -> String {
        let name = Self.format(key, language: language) { $0.month(.wide).year() } ?? key
        guard let cents = pointCents(key) else { return name }
        let amount = chartMode == .change ? ResultWording.spoken(Double(cents) / 100, language: language)
            : Self.balance(cents, language: language)
        return [name, amount].joined(separator: ", ")
    }

    func key(at index: Int) -> String? { keys.indices.contains(index) ? keys[index] : nil }

    // MARK: - the month's card

    func card(_ key: String) -> Card? {
        guard let month = accounts.months[key] else { return nil }
        var lines = [line(language.string("Result"), month.resultCents)]
        var savingsLine = line(savings, month.savingsAndInvestingCents)
        if month.savingsAndInvestingOutCents != 0 && month.savingsAndInvestingInCents != 0 {
            let paidIn = Self.preciseAmount(month.savingsAndInvestingOutCents, language: language)
            let paidOut = Self.preciseAmount(month.savingsAndInvestingInCents, language: language)
            savingsLine = line(savings, month.savingsAndInvestingCents,
                               detail: language.string("\(paidIn) paid in, \(paidOut) paid out"))
        }
        lines.append(savingsLine)
        if month.ownTransfersCents != 0 {
            let out = Self.preciseAmount(month.ownTransfersOutCents, language: language)
            let incoming = Self.preciseAmount(month.ownTransfersInCents, language: language)
            lines.append(line(ownTransfers, month.ownTransfersCents,
                              detail: language.string("\(out) out, \(incoming) in")))
        }
        let cash = month.receiptAndCashEntriesCents + month.coveredCashCents
        let differently = month.paybackAdjustmentCents + cash + month.paypalFoldingTimingCents
        if differently != 0 {
            var parts: [String] = []
            if month.paybackAdjustmentCents != 0 {
                parts.append(language.string("\(Self.preciseSigned(month.paybackAdjustmentCents, language: language)) paid back"))
            }
            if cash != 0 { parts.append(language.string("\(Self.preciseSigned(cash, language: language)) cash")) }
            if month.paypalFoldingTimingCents != 0 {
                let timing = Self.preciseSigned(month.paypalFoldingTimingCents, language: language)
                parts.append(language.string("\(timing) PayPal, another month"))
            }
            lines.append(line(language.string("Counted differently"), differently, detail: parts.joined(separator: ", ")))
        }
        if let card = month.paypalCardAdjustmentCents, card != 0 {
            lines.append(line(language.string("PayPal purchases by card"), card))
        }
        // "From … to …" only when both ends are known and lie exactly the booked change apart. The ends come from balance
        // anchors (a file's closing, a typed balance), the booked change from the bookings: anchors that disagree (a break
        // between them, statements that don't add up) would put ends beneath the line that contradict it. The running
        // month is held to the same rule.
        var fromTo: String?
        if let opening = month.openingCents, let closing = month.totalCents, closing - opening == month.bookedChangeCents {
            let from = Self.preciseBalance(opening, language: language)
            let to = Self.preciseBalance(closing, language: language)
            fromTo = language.string("From \(from) to \(to)")
        }
        return Card(heading: cardHeading(key), lines: lines,
                    onAccounts: line(language.string("On the accounts"), month.bookedChangeCents, detail: fromTo))
    }

    private func line(_ title: String, _ cents: Int, detail: String? = nil) -> Line {
        let spoken = [title, Self.spokenPrecise(cents, language: language), detail].compactMap { $0 }
        return Line(title: title, amount: Self.preciseSigned(cents, language: language), detail: detail,
                    spoken: spoken.joined(separator: ", "))
    }

    private func cardHeading(_ key: String) -> String {
        let name = monthName(key)
        if dashboardMonths[key]?.isLeftOut == true { return language.string("\(name), left out") }
        return key == runningKey ? language.string("\(name) so far") : name
    }

    // MARK: - the accounts at the month's end

    func accountsAt(_ key: String) -> Accounts? {
        guard let month = accounts.months[key] else { return nil }
        let day = Self.day(month.asOf, language: language)
        let heading = month.knownCount < month.accountCount
            ? language.string("Accounts on \(day), \(month.knownCount) of \(month.accountCount) known")
            : language.string("Accounts on \(day)")
        let monthName = monthName(key)
        let rows = month.rows.map { row in
            let source: Source
            if row.balanceCents == nil {
                source = .unknown
            } else {
                switch row.source {
                case "bank": source = .file(day: row.sourceDay.flatMap { LedgerExport.isDay($0) ? $0 : nil })
                case "typed": source = .typed
                default: source = .unnamed
                }
            }
            let change = Self.spokenPrecise(row.changeCents, language: language)
            return Row(id: row.accountId, name: names[row.accountId] ?? language.string("Account"),
                       balance: row.balanceCents.map { Self.preciseBalance($0, language: language) }, source: source,
                       sourceLine: sourceLine(source),
                       editsTypedBalance: source == .typed || typedBalances.contains(row.accountId),
                       change: Self.preciseSigned(row.changeCents, language: language),
                       spokenChange: language.string("\(change) in \(monthName)"), moved: row.changeCents != 0)
        }
        return Accounts(heading: heading, day: LedgerExport.isDay(month.asOf) ? month.asOf : nil, rows: rows)
    }

    private func sourceLine(_ source: Source) -> String? {
        switch source {
        case let .file(day?): language.string("From the file, \(Self.day(day, language: language))")
        case .file(nil): language.string("From the file")
        case .typed: language.string("Worked out from what you typed")
        case .unknown: language.string("Balance unknown")
        case .unnamed: nil
        }
    }

    /// "Without Bank: another currency", "Without Bank, PayPal and 2 more: another currency": the accounts the total and
    /// its graph leave out, by name; nil without any.
    var withoutLine: String? {
        let left = otherCurrency.map { names[$0] ?? language.string("Account") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        guard !left.isEmpty else { return nil }
        let named = left.count > 2 ? left.prefix(2) + [language.string("\(left.count - 2) more")] : left
        return language.string("Without \(named.formatted(.list(type: .and).locale(language.locale))): another currency")
    }

    // MARK: - Numbers' Accounts row

    struct NumbersRow: Equatable {
        let total: String
        let caption: String?
        let change: String?
        let spoken: String
        /// While today's total is unknown, the calm way to it in place of "—" and "1 of 3 known": "Add
        /// balances for Bank and PayPal" (the accounts without a balance today); the row still opens the Accounts page.
        var prompt: String? = nil
    }

    /// "Add a balance for PayPal", "Add balances for Bank and PayPal": the accounts without a known balance, by name.
    func balancePrompt(_ ids: [String]) -> String? {
        let shown = ids.map { names[$0] ?? language.string("Account") }
        guard !shown.isEmpty else { return nil }
        let list = shown.formatted(.list(type: .and).locale(language.locale))
        return shown.count == 1 ? language.string("Add a balance for \(list)") : language.string("Add balances for \(list)")
    }

    func numbersRow(_ key: String) -> NumbersRow {
        let latest = accounts.latest
        let total: String, caption: String?, spokenTotal: String
        if let cents = latest.totalCents {
            total = Self.balance(cents, language: language)
            caption = language.string("on \(Self.shortDay(latest.asOf, language: language))")
            spokenTotal = [total, Self.day(latest.asOf, language: language)].joined(separator: ", ")
        } else {
            total = "—"
            caption = latest.accountCount > 0 ? language.string("\(latest.knownCount) of \(latest.accountCount) known") : nil
            spokenTotal = [language.string("Balance unknown"), caption].compactMap { $0 }.joined(separator: ", ")
        }
        var change: String?, spokenChange: String?
        if let month = accounts.months[key] {
            let name = monthName(key)
            change = language.string("\(Self.signed(month.bookedChangeCents, language: language)) in \(name)")
            spokenChange = language.string("\(ResultWording.spoken(Double(month.bookedChangeCents) / 100, language: language)) in \(name)")
        }
        // The accounts without a balance today; where today's point lists none, those of the row's month.
        let unknown = latest.rows.isEmpty ? accounts.months[key]?.rows ?? [] : latest.rows
        let prompt = latest.totalCents == nil ? balancePrompt(unknown.filter { $0.balanceCents == nil }.map(\.accountId)) : nil
        let spoken = [language.string("Accounts"), spokenTotal, spokenChange, prompt].compactMap { $0 }.joined(separator: ", ")
        return NumbersRow(total: total, caption: caption, change: change, spoken: spoken, prompt: prompt)
    }

    // MARK: - words

    private func title(_ key: String) -> String {
        if let month = dashboardMonths[key] { return month.title(language) }
        return Self.format(key, language: language) { $0.month(.abbreviated).year() } ?? key
    }

    private func shortTitle(_ key: String) -> String {
        if let month = dashboardMonths[key] { return month.shortTitle(language) }
        return Self.format(key, language: language) { $0.month(.abbreviated) } ?? key
    }

    /// "November"; with its year where it isn't today's.
    func monthName(_ key: String) -> String {
        guard key.prefix(4) != runningKey.prefix(4) else { return CurrentMonthWording.monthName(key, language: language) }
        return Self.format(key, language: language) { $0.month(.wide).year() } ?? key
    }

    private static func format(_ key: String, language: AppLanguage,
                               _ style: (Date.FormatStyle) -> Date.FormatStyle) -> String? {
        guard let date = WidgetFormatting.monthDate(key) else { return nil }
        return written(date, language: language, style)
    }

    private static func written(_ date: Date, language: AppLanguage,
                                _ style: (Date.FormatStyle) -> Date.FormatStyle) -> String {
        let calendar = WidgetFormatting.calendar
        return date.formatted(style(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale,
                                                     calendar: calendar, timeZone: calendar.timeZone)))
    }

    /// A day as the page names it: "2 December" / "2. Dezember"; the text as given when it is no day.
    static func day(_ value: String, language: AppLanguage = .current, year: Bool = false) -> String {
        guard let date = WidgetFormatting.date(value) else { return value }
        return DayWording.unbroken(written(date, language: language) {
            year ? $0.day().month(.wide).year() : $0.day().month(.wide)
        })
    }

    /// The same, shorter for Numbers' row: "2 Dec" / "2. Dez.".
    static func shortDay(_ value: String, language: AppLanguage = .current) -> String {
        guard let date = WidgetFormatting.date(value) else { return value }
        return DayWording.unbroken(written(date, language: language) { $0.day().month(.abbreviated) })
    }

    // MARK: - amounts

    /// A balance in whole units, with cents under one (`Money.totalOrCents`), the minus before the amount below 0: an
    /// amount below 0 is never shown as 0 where the currency has cents, so it always keeps its minus ("−€0.25").
    static func balance(_ cents: Int, currency: HomeCurrency = .current, language: AppLanguage = .current) -> String {
        let amount = Money.totalOrCents(Double(cents.magnitude) / 100, currency: currency, language: language)
        return cents < 0 && !Cents.readsZero(cents, currency: currency) ? "−" + amount : amount
    }

    static func signed(_ cents: Int, currency: HomeCurrency = .current, language: AppLanguage = .current) -> String {
        Money.signedTotal(Double(cents) / 100, currency: currency, language: language)
    }

    static func preciseBalance(_ cents: Int, currency: HomeCurrency = .current,
                               language: AppLanguage = .current) -> String {
        let amount = preciseAmount(cents, currency: currency, language: language)
        return cents < 0 && !Cents.readsZero(cents, currency: currency) ? "−" + amount : amount
    }

    static func preciseSigned(_ cents: Int, currency: HomeCurrency = .current,
                              language: AppLanguage = .current) -> String {
        let amount = preciseAmount(cents, currency: currency, language: language)
        return Cents.readsZero(cents, currency: currency) ? amount : (cents < 0 ? "−" : "+") + amount
    }

    static func preciseAmount(_ cents: Int, currency: HomeCurrency = .current,
                              language: AppLanguage = .current) -> String {
        Money.precise(Double(abs(cents)) / 100, currency: currency, language: language)
    }

    static func spokenPrecise(_ cents: Int, currency: HomeCurrency = .current,
                              language: AppLanguage = .current) -> String {
        let amount = preciseAmount(cents, currency: currency, language: language)
        guard !Cents.readsZero(cents, currency: currency) else { return amount }
        return cents > 0 ? language.string("plus \(amount)") : language.string("minus \(amount)")
    }
}

extension DashboardStore {
    /// The Accounts page of the dashboard shown; nil while there is none or its accounts are unavailable.
    func accountsPage(language: AppLanguage = .current) -> AccountsPage? {
        guard let dashboard else { return nil }
        let catalog = phone?.catalog
        let savings = catalog?.category(CategoryCatalog.savings)?.name(in: language)
            ?? language.string("Savings & investing")
        let ownTransfers = catalog?.category(CategoryCatalog.ownTransfers)?.name(in: language)
            ?? language.string("Own transfers")
        return AccountsPage(dashboard.accounts, names: dashboard.accountNames,
                            typedBalances: dashboard.typedBalanceAccounts, lastBookingDays: dashboard.lastBookingDays,
                            otherCurrency: dashboard.otherCurrencyAccounts, months: dashboard.months, savings: savings,
                            ownTransfers: ownTransfers, language: language)
    }
}
