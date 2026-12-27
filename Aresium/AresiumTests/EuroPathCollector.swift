import Foundation
import Testing
@testable import Aresium

/// Everything a euro user sees and has, as text: section, key, text. Each text comes from the app's function a screen
/// calls, not from the formatter behind it. When such a function gets another name or another parameter, its call here
/// follows; a key never changes.
@MainActor
final class EuroPathCollector {
    typealias Sections = [String: [String: String]]

    private static let languages: [AppLanguage] = [.english, .german]
    private static let values: [Double] = [0, 0.004, 0.005, 0.5, -0.5, 12.345, -12345.67, 1234567.89]

    private var sections: Sections = [:]
    private var section = ""
    /// Random ids of the open store and what stands for them.
    private var labels: [String: String] = [:]

    static func collect() async throws -> Sections {
        try #require(Calendar.current.identifier == .gregorian, "the tour's file follows the simulator's calendar")
        let collector = EuroPathCollector()
        try await collector.once()
        try await collector.fresh()
        try await collector.tour()
        try await collector.migrated()
        try await collector.restored()
        return collector.sections
    }

    // MARK: recording

    private func put(_ key: String, _ text: String?) {
        let key = plain(key)
        if sections[section]?[key] != nil { Issue.record("\(section) \(key) recorded twice") }
        sections[section, default: [:]][key] = plain(text ?? "nil")
    }

    /// The text without random ids and without the separator that is no printable character.
    private func plain(_ text: String) -> String {
        let id = /[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}/
        return text.replacing(id) { match in
            let id = String(match.output).uppercased()
            if let label = labels[id] { return label }
            let label = "x\(labels.values.count { $0.hasPrefix("x") } + 1)"
            labels[id] = label
            return label
        }.replacingOccurrences(of: "\u{1F}", with: "|")
    }

    private func label(_ ids: [String], _ prefix: String) {
        for (index, id) in ids.enumerated() where UUID(uuidString: id) != nil { labels[id.uppercased()] = "\(prefix)\(index + 1)" }
    }

    private static func json(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    private static func tree(_ value: some Encodable) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(value))
    }

    /// The JSON in pieces, so a difference names its place: an object by its keys down to `depth`, a list of things with
    /// ids by those ids with their order beside them, anything else whole.
    private func put(_ key: String, tree value: JSONValue, depth: Int) throws {
        switch value {
        case let .object(fields) where depth > 0 && !fields.isEmpty:
            for (name, field) in fields.sorted(by: { $0.key < $1.key }) { try put("\(key).\(name)", tree: field, depth: depth - 1) }
        case let .array(items) where depth > 0 && !items.isEmpty:
            let ids = items.map { item -> String? in
                if case let .object(fields) = item, case let .string(id)? = fields["id"] { id } else { nil }
            }
            guard ids.allSatisfy({ $0 != nil }) else { return put(key, try Self.json(value)) }
            put(key + ".order", ids.compactMap { $0 }.joined(separator: " "))
            var seen: [String: Int] = [:]
            for (id, item) in zip(ids.compactMap { $0 }, items) {
                seen[id, default: 0] += 1
                put("\(key).\(id)" + (seen[id] == 1 ? "" : "#\(seen[id]!)"), try Self.json(item))
            }
        default: put(key, try Self.json(value))
        }
    }

    // MARK: the four stores

    private static func now() throws -> Date { try #require(ReceiptDay.date(EuroPathStore.today)) }

    private static func open(_ storage: PhoneStorage) async throws -> PhoneBackend {
        let ledger = try await Task.detached { try storage.open() }.value
        let phone = PhoneBackend(ledger: ledger, engine: try PhoneTest.engine(), defaults: PhoneTest.defaults())
        phone.today = { EuroPathStore.today }
        try await phone.load()
        return phone
    }

    private func migrated() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: EuroPathStore.storeFile, to: storage.storeURL)
        try await record("migrated", try await Self.open(storage))
    }

    private func fresh() async throws {
        let storage = PhoneTest.storage(), now = try Self.now()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let phone = try await Self.open(storage)
        try await AppLanguage.$scoped.withValue(.english) {
            for id in TourData.chosen { try await phone.ledger.choose(id) }
            let statement = try #require(AccountsSample.files(.break, now: now).first)
            for file in [TourData.bankFile(now: now, calendar: ReceiptDay.calendar), ForeignCurrencySample.file(now: now), statement] {
                let result = try #require(try await phone.importFiles([file]).first)
                #expect(!result.failed && result.added > 0, "\(file.name)")
            }
        }
        try await record("fresh", phone)
    }

    private func restored() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let phone = try await Self.open(storage)
        try await phone.restore(try Data(contentsOf: EuroPathStore.exportFile))
        #expect(phone.restoreRefreshProblem == nil)
        try await record("restored", phone)
    }

    /// The tour names its own category in the app's language, so each language has its own world.
    private func tour() async throws {
        let parent = PhoneTest.storage().root, now = try Self.now()
        defer { try? FileManager.default.removeItem(at: parent) }
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        for language in Self.languages {
            try await AppLanguage.$scoped.withValue(language) {
                let world = try await TourWorld.make(in: parent, now: now, makeEngine: { try PhoneTest.engine() })
                try await record("tour", world.phone, languages: [language], rows: language == .english)
                world.delete()
            }
        }
    }

    private func record(_ name: String, _ phone: PhoneBackend, languages: [AppLanguage] = languages,
                        rows: Bool = true) async throws {
        section = name
        labels = [:]
        let payments = try await phone.ledger.allStoredPayments(), receipts = try await phone.ledger.receipts()
        let imports = try await phone.ledger.importRecords()
        label(payments.map(\.id), "p")
        label(receipts.map(\.id), "r")
        label(imports.reversed().map(\.id.uuidString), "i")
        let own = try await phone.ledger.chosen().map(\.id).filter(ChosenCategory.isCustom)
        label(own.map { String($0.dropFirst("custom-".count)) }, "c")
        if rows { try await storedRows(phone, payments, receipts, imports) }

        let now = try Self.now()
        let store = DashboardStore(phone: phone, clock: { now })
        for language in languages {
            try await AppLanguage.$scoped.withValue(language) {
                await store.reload(language: language)
                #expect(store.error == nil)
                store.showCurrent(month: String(EuroPathStore.today.prefix(7)))
                let dashboard = try #require(store.dashboard)
                try dashboardFields(dashboard, language)
                month(store, dashboard, language)
                history(store, dashboard, language)
                categories(store, dashboard, language)
                accounts(store, language)
                names(store, dashboard, language)
                cash(dashboard, language)
                try review(dashboard, language)
            }
        }
    }

    // MARK: what is stored

    private static func fields(_ pairs: KeyValuePairs<String, String?>) -> String {
        pairs.map { "\($0.key)=\($0.value ?? "nil")" }.joined(separator: "; ")
    }

    private func storedRows(_ phone: PhoneBackend, _ payments: [LedgerPayment], _ receipts: [LedgerReceipt],
                            _ imports: [LedgerImport]) async throws {
        for payment in payments {
            let key = "payment.\(payment.id)"
            put(key + ".category", Self.fields([
                "category": payment.category, "source": payment.categorySource.rawValue,
                "extras": payment.extraCategories.joined(separator: ","), "ownName": payment.ownName]))
            put(key + ".booking", Self.fields([
                "day": payment.bookingDate, "amount": payment.amount, "currency": payment.currency,
                "counterparty": payment.counterparty, "account": payment.account, "source": payment.source,
                "balance": payment.balance, "bankBalance": payment.bankBalance]))
            put(key + ".key", payment.key)
            put(key + ".imports", (payment.importIDs ?? []).map(\.uuidString).map(plain).sorted().joined(separator: " "))
            put(key + ".links", (payment.paysBack ?? []).map { "\($0.payment)=\($0.amount)" }.joined(separator: " "))
            put(key + ".checkAgainst", (payment.checkAgainst ?? []).joined(separator: " "))
        }
        for receipt in receipts {
            put("receipt.\(receipt.id)", Self.fields([
                "date": receipt.date, "time": receipt.time, "shop": receipt.shop, "shopAsRead": receipt.shopAsRead,
                "total": receipt.total, "currency": receipt.currency, "euroAmount": receipt.euroAmount,
                "method": receipt.method.rawValue, "kind": receipt.kind.rawValue, "direction": receipt.direction.rawValue,
                "category": receipt.category, "source": receipt.categorySource.rawValue, "payment": receipt.paymentID,
                "declined": receipt.declined.joined(separator: ","), "paidFrom": receipt.paidFrom]))
        }
        for record in imports {
            put("import.\(record.id.uuidString)", Self.fields([
                "account": record.account, "file": record.fileName, "earlier": "\(record.earlier)", "new": "\(record.newCount)",
                "already": "\(record.alreadyCount)", "marked": "\(record.markedCount)", "leftOut": "\(record.isLeftOut)",
                "breakFirst": record.balanceBreakFirstDay, "breakLast": record.balanceBreakLastDay]))
        }
        let ledger = phone.ledger
        put("deletionGaps", try await ledger.deletionGaps()
            .map { "\($0.account) \($0.currency) \($0.firstDay) \($0.lastDay)" }.sorted().joined(separator: "\n"))
        put("accounts", try await ledger.accounts().map { try Self.json($0) }.sorted().joined(separator: "\n"))
        put("learned", try await ledger.learned().map { "\($0.key)=\($0.value)" }.sorted().joined(separator: "\n"))
        put("chosen", try await ledger.chosen().map { "\($0.id) \($0.name ?? "")" }.joined(separator: "\n"))
        put("shopNames", try await ledger.shopNames().map { "\($0.read)=\($0.name)" }.sorted().joined(separator: "\n"))
        put("nameRules", try await ledger.paymentNames().map { "\($0.merchant)=\($0.name)" }.sorted().joined(separator: "\n"))
        put("layouts", try await ledger.layouts().map { try Self.json($0) }.joined(separator: "\n"))
        put("fixedCostMarks", try await ledger.fixedCostMarks().map(\.id).map(plain).sorted().joined(separator: "\n"))
    }

    private func dashboardFields(_ dashboard: Dashboard, _ language: AppLanguage) throws {
        let key = "\(language.code).dashboard"
        guard case let .object(fields) = try Self.tree(dashboard) else { return }
        for (name, field) in fields.sorted(by: { $0.key < $1.key }) {
            try put("\(key).\(name)", tree: field, depth: name == "byMonth" || name == "accounts" ? 2 : 1)
        }
        put(key + ".accountNames", dashboard.accountNames.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: "\n"))
        put(key + ".typedBalanceAccounts", dashboard.typedBalanceAccounts.sorted().joined(separator: "\n"))
        put(key + ".everyImportLeftOut", "\(dashboard.everyImportLeftOut)")
        put("\(language.code).widget", try WidgetSnapshot(dashboard: dashboard).map { try Self.json($0) })
    }

    // MARK: the pages

    private func put(_ key: String, _ rows: [MonthRoot.Row]) {
        put(key, rows.map { row in
            [row.name, row.amount, row.share, row.detail].map { $0 ?? "nil" }.joined(separator: " | ")
        }.joined(separator: "\n"))
    }

    private func put(_ key: String, _ months: [MonthRoot.ListMonth]) {
        put(key, months.map { "\($0.key) | \($0.name) | \($0.result ?? "nil") | \($0.spoken)" }.joined(separator: "\n"))
    }

    private func put(_ key: String, graph: MonthGraph, _ language: AppLanguage) {
        let points = graph.points.map { "\($0.label) \(MonthGraph.preciseAmount($0.value, language: language))" }
        put(key, (points + ["grid " + graph.grid.map { graph.gridLabel($0, language: language) }.joined(separator: " ")])
            .joined(separator: "\n"))
    }

    private func put(_ key: String, _ total: ListTotal?, _ language: AppLanguage) {
        put(key, total.map { "\(PaymentDays.totalText($0.amount, language: language)), \($0.payments) payments" })
    }

    private func put(_ key: String, figures: StatementFigures?) {
        put(key, figures.map {
            Self.fields(["income": $0.income, "expenses": $0.expenses, "result": $0.result, "incomeAmount": $0.incomeAmount,
                         "expensesAmount": $0.expensesAmount, "withCents": "\($0.withCents)", "soFar": "\($0.soFar)"])
        })
    }

    private func put(_ key: String, _ cards: [MonthRoot.Card]) {
        put(key, cards.map { "\($0.title) | \($0.amount) | \($0.short.text)" }.joined(separator: "\n"))
    }

    private func put(_ key: String, _ bar: IncomeBar?, _ language: AppLanguage) {
        put(key + ".bar", bar.map { bar in
            (bar.segments.map { "\($0.part) \($0.cents) \($0.fraction)" }
                + ["empty \(bar.empty)", "income \(bar.incomeMark.map(String.init) ?? "nil")"]).joined(separator: "\n")
        })
        put(key + ".barCaption", bar.flatMap { IncomeBarWording.spoken($0.caption, language: language) })
    }

    private func month(_ store: DashboardStore, _ dashboard: Dashboard, _ language: AppLanguage) {
        let page = "\(language.code).month"
        for year in store.allMonths(language: language) {
            put("\(page).years.\(year.year)", year.total)
            put("\(page).years.\(year.year).months", year.months)
        }
        let opened = store.currentMonth?.key
        for month in dashboard.selectableMonths {
            store.showCurrent(month: month.key)
            let root = store.monthRoot(language: language), key = "\(page).\(month.key)"
            put(key + ".title", root.title)
            put(key + ".cards", root.cards)
            put(key + ".figures", figures: root.statement)
            put(key + ".hero", root.statement.map { figures in
                let hero = MonthRoot.Hero(figures.result)
                return [hero.sign, hero.prefix, hero.number, hero.suffix].joined(separator: "|")
            })
            for side in DashboardSide.shown {
                let list = store.monthCategories(month: month.key, side: side, language: language)
                let key = "\(key).\(side.rawValue)"
                put(key + ".rows", list.section.rows)
                put(key + ".note", [list.section.note, list.section.empty, list.payback?.text].map { $0 ?? "nil" }
                    .joined(separator: " | "))
                put(key, list.bar, language)
            }
            put(key + ".notCounted", store.notCounted(month: month.key).map {
                "\($0.category.name) | \(Money.total($0.amount, language: language)) | \($0.caption(language: language))"
            }.joined(separator: "\n"))
            if let foreign = store.foreignCurrency(month: month.key) {
                put(key + ".foreign", ([ForeignCurrencyRow.title(language: language), ForeignCurrencyRow.caption(language: language)]
                    + foreign.sums.map { $0.text(language: language) }).joined(separator: "\n"))
                put(key + ".foreign.payments", store.foreignCurrencyList(month: month.key).rows.map {
                    "\($0.transaction.place) \(PaybackWording.rowAmount($0.transaction, language: language))"
                }.joined(separator: "\n"))
            } else {
                put(key + ".foreign", nil)
            }
            lists(store, month.key, key, language)
        }
        opened.map(store.showCurrent)
    }

    /// All payments of a month, its days, and each category's list with its day totals.
    private func lists(_ store: DashboardStore, _ month: String, _ key: String, _ language: AppLanguage) {
        let all = store.monthPayments(month)
        put(key + ".payments.total", all.total, language)
        put(key + ".payments.count", "\(all.count)")
        put(key + ".payments.days", all.days.map { day in
            "\(day.date) \(Money.precise(day.income.total, language: language)) \(Money.precise(day.expenses.total, language: language))"
        }.joined(separator: "\n"))
        put(key + ".payments.rows", all.days.flatMap { $0.income.rows + $0.expenses.rows }.map {
            "\($0.id) \(ReceiptRowWording.title($0.transaction, language: language)) \(PaybackWording.rowAmount($0.transaction, language: language))"
        }.joined(separator: "\n"))
        for side in DashboardSide.shown {
            for row in store.rows(side: side, scope: .month(month)) {
                let list = store.paymentList(category: row.category.name, month: month, side: side)
                let key = "\(key).\(side.rawValue).list.\(row.category.name)"
                put(key, list.total, language)
                put(key + ".days", list.dayTotals.map { days in
                    days.sorted { $0.key < $1.key }
                        .map { "\($0.key) \(PaymentDays.totalText($0.value, language: language))" }.joined(separator: "\n")
                })
            }
        }
    }

    private func history(_ store: DashboardStore, _ dashboard: Dashboard, _ language: AppLanguage) {
        for side in DashboardSide.shown {
            let periods = store.historyPage(side: side, period: nil, language: language).periods
            for period in periods + (periods.contains(.all) ? [] : [.all]) {
                let page = store.historyPage(side: side, period: period, language: language)
                let name = if case let .year(year) = period { "\(year)" } else { "all" }
                let key = "\(language.code).history.\(side.rawValue).\(name)"
                put(key + ".total", "\(page.total ?? "nil") \(page.caption) \(page.period)")
                put(key + ".average", [page.average, page.averageAmount, page.averageSpoken].map { $0 ?? "nil" }.joined(separator: " | "))
                put(key + ".fixed", [page.fixed, page.fixedAmount, page.fixedSpoken].map { $0 ?? "nil" }.joined(separator: " | "))
                put(key + ".payback", page.payback)
                put(key + ".rows", page.section.rows)
                put(key + ".graph", graph: page.graph, language)
            }
            let fixed = store.fixedCostPage(side: side, language: language), key = "\(language.code).fixed.\(side.rawValue)"
            put(key, fixed.map { "\($0.total) \($0.year)" })
            put(key + ".rows", fixed.map { page in
                (page.running.map { "running \($0.spoken)" } + page.ended.map { "ended \($0.spoken)" }
                    + page.takenOut.map { "takenOut \($0.spoken)" }).joined(separator: "\n")
            })
        }
    }

    private func categories(_ store: DashboardStore, _ dashboard: Dashboard, _ language: AppLanguage) {
        let months = Array(dashboard.selectableMonths.map(\.key).suffix(2))
        for side in DashboardSide.shown {
            for category in side == .income ? dashboard.incomeBuckets : dashboard.categories {
                let key = "\(language.code).category.\(side.rawValue).\(category.name)"
                func put(_ part: String, _ page: CategoryPage?) {
                    self.put("\(key).\(part)", page.map {
                        [$0.amount, $0.monthName, $0.average, $0.averageSpoken, $0.payback, "\($0.payments)"]
                            .map { $0 ?? "nil" }.joined(separator: " | ")
                    })
                }
                for month in months { put(month, store.categoryPage(category.name, side: side, month: month, language: language)) }
                put("year", store.categoryPage(category.name, side: side, month: nil, period: .year(2025), language: language))
                let all = store.categoryPage(category.name, side: side, month: nil, allMonths: true, language: language)
                put("all", all)
                if let all {
                    self.put(key + ".months", all.months)
                    self.put(key + ".graph", graph: all.graph, language)
                }
            }
        }
    }

    private func accounts(_ store: DashboardStore, _ language: AppLanguage) {
        let key = "\(language.code).accounts"
        guard let page = store.accountsPage(language: language), let tab = store.accountsTab(language: language)
        else { return put(key, nil) }
        put(key, [tab.total, tab.known, tab.day ?? tab.caption].map { $0 ?? "nil" }.joined(separator: " | "))
        put(key + ".rows", tab.rows.map { "\($0.id) | \($0.name) | \($0.balance ?? "nil") | \($0.spoken)" }.joined(separator: "\n"))
        put(key + ".graph", graph: tab.graph, language)
        put(key + ".header", "\(page.header.amount ?? "nil") \(page.header.caption ?? "nil")")
        for month in page.keys {
            func text(_ line: AccountsPage.Line) -> String { "\(line.title) | \(line.amount) | \(line.detail ?? "nil") | \(line.spoken)" }
            put("\(key).card.\(month)", page.card(month).map {
                ([$0.heading] + $0.lines.map(text) + [text($0.onAccounts)]).joined(separator: "\n")
            })
            put("\(key).at.\(month)", page.accountsAt(month).map { at in
                ([at.heading] + at.rows.map {
                    "\($0.name) | \($0.balance ?? "nil") | \($0.sourceLine ?? "nil") | \($0.change) | \($0.spokenChange)"
                }).joined(separator: "\n")
            })
            let row = page.numbersRow(month)
            put("\(key).numbers.\(month)", [row.total, row.caption, row.change, row.spoken, row.prompt]
                .map { $0 ?? "nil" }.joined(separator: " | "))
        }
        for account in tab.rows {
            guard let one = store.accountPage(account.id, month: nil, language: language) else { continue }
            put("\(key).account.\(account.id)", "\(one.name) | \(one.balance ?? "nil") | \(one.when)")
            put("\(key).account.\(account.id).months", one.months)
            put("\(key).account.\(account.id).graph", graph: one.graph, language)
        }
    }

    private func names(_ store: DashboardStore, _ dashboard: Dashboard, _ language: AppLanguage) {
        for (id, group) in (dashboard.nameGroups ?? [:]).sorted(by: { $0.key < $1.key }) {
            let key = "\(language.code).name.\(id)"
            put(key, NameWording.summary(group, language: language))
            put(key + ".months", store.namePage(id).map { page in
                page.months.map { month in
                    let amount = month.total == 0 && month.other > 0
                        ? NameWording.otherSide(month.other, spends: page.spends, language: language)
                        : Money.totalOrCents(month.total, language: language)
                    let list = month.listTotal.map { PaymentDays.totalText($0.amount, language: language) } ?? "nil"
                    return "\(month.month.key) \(amount) \(list)"
                }.joined(separator: "\n")
            })
            put(key + ".period", store.namePeriod(id).map { period in
                [period.spent, period.received, period.spentAverage?.amount, period.receivedAverage?.amount]
                    .map { $0.map { Money.total($0, language: language) } ?? "nil" }.joined(separator: " | ")
            })
        }
        put("\(language.code).names.ranking", store.nameRanking.map {
            $0.rows.map { "\($0.name) \($0.words(language: language))" }.joined(separator: "\n")
        })
    }

    private func cash(_ dashboard: Dashboard, _ language: AppLanguage) {
        let key = "\(language.code).cash"
        guard let view = dashboard.cash else { return put(key, nil) }
        let page = CashPage(cash: view)
        for month in page.monthKeys {
            let tally = page.month(month)
            put("\(key).\(month)", "\(Money.totalOrCents(tally.unaccounted, language: language)) \(CashWording.unaccounted(language))")
            put("\(key).\(month).breakdown", !tally.showsBreakdown ? nil : [
                "\(CashWording.withdrawn(language)) \(Money.precise(tally.withdrawn, language: language))",
                "\(CashWording.received(language)) \(Money.precise(tally.received, language: language))",
                "\(CashWording.spent(language)) \(Money.precise(tally.spent, language: language))"].joined(separator: "\n"))
            put("\(key).\(month).line", CashRowWording.monthLine(tally, language: language))
            put("\(key).\(month).rowLine", CashRowWording.line(unaccounted: tally.unaccounted, language: language))
            for movement in page.movements(in: month) {
                put("\(key).movement.\(movement.id)", [
                    CashWording.title(movement, language: language),
                    CashWording.line(movement.kind, category: movement.category, language: language),
                    Money.transaction(movement.amount, language: language),
                    movement.left.map { CashWording.left($0, language: language) },
                    CashWording.paidFrom(movement, in: page, language: language)
                ].map { $0 ?? "nil" }.joined(separator: " | "))
            }
        }
        put(key + ".sources", page.sources(onOrBefore: EuroPathStore.today).map {
            "\(CashWording.choice($0, language: language)) \(CashWording.left($0.left, language: language))"
        }.joined(separator: "\n"))
    }

    private func review(_ dashboard: Dashboard, _ language: AppLanguage) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        let now = try #require(calendar.date(from: DateComponents(year: 2025, month: 10, day: 30, hour: 12)))
        let imported = try #require(calendar.date(from: DateComponents(year: 2025, month: 11, day: 1, hour: 12)))
        let accounts = dashboard.reviewAccounts ?? [:]
        func plan(locked: Bool, complete: Bool) -> String {
            var history = MessageHistory()
            if complete { for account in accounts.values.joined() { history.accountImports[account] = imported } }
            var context = MessageContext()
            (context.storeOpen, context.locked, context.language) = (true, locked, language)
            var preferences = MessagePreferences()
            (preferences.enabled, preferences.importReminder) = (true, false)
            return MessagePlan.requests(preferences: preferences, history: history, context: context, dashboard: dashboard,
                                        accountsByMonth: accounts, now: now, calendar: calendar)
                .map { "\($0.identifier) \(Int($0.date.timeIntervalSince1970)) \($0.title): \($0.body) \($0.url)" }.joined(separator: "\n")
        }
        put("\(language.code).review.complete", plan(locked: false, complete: true))
        put("\(language.code).review.incomplete", plan(locked: false, complete: false))
        put("\(language.code).review.locked", plan(locked: true, complete: true))
    }

    // MARK: once

    private func once() async throws {
        section = "once"
        labels = [:]
        put("engine.version", try await PhoneTest.engine().version())
        for language in Self.languages {
            try AppLanguage.$scoped.withValue(language) {
                for value in Self.values { amounts(value, language) }
                for value in [9999.49, 9999.5, 99950, 999950, 1240000, 999950000] {
                    short(value, language)
                }
                for (value, name) in Self.values.map({ ($0, "\($0)") }) { try receiptAmounts(value, name, language) }
                figures(language)
                grids(language)
                try pages(language)
            }
        }
        for text in ["12", "12,5", "12,50", "12.50", "1.234,56", "1,234.56", "1.234", "1,234", "1 234,56", "1\u{a0}234,56",
                     "€12.50", "12,50 €", "€ 12", "-12,50", "−12,50", "+12,50", "-€5", "€-5", "0", "0,00", "0,004", "", " ", "abc",
                     "12,345", "12€50", "1.2.3", "12 EUR", "CHF 12", ",5", "5,", "1234567,89", "99999999999999999"] {
            put("typed.receipt.\"\(text)\"", ReceiptAmount.typed(text).map { "\($0)" })
            put("typed.balance.\"\(text)\"", TypedBalanceAmount.cents(text).map { "\($0)" })
        }
    }

    private func short(_ value: Double, _ language: AppLanguage) {
        let parts = ShortAmount.parts(value, language: language)
        put("\(language.code).short.\(value)", "\(parts.lead)|\(parts.number)|\(parts.unit)")
    }

    private func amounts(_ value: Double, _ language: AppLanguage) {
        let code = language.code, cents = Cents.of(value)
        put("\(code).money.total.\(value)", Money.total(value, language: language))
        put("\(code).money.precise.\(value)", Money.precise(value, language: language))
        put("\(code).money.transaction.\(value)", Money.transaction(value, language: language))
        put("\(code).money.signedTotal.\(value)", Money.signedTotal(value, language: language))
        put("\(code).money.totalOrCents.\(value)", Money.totalOrCents(value, language: language))
        for withCents in [false, true] {
            let name = withCents ? "cents" : "whole"
            put("\(code).cents.signed.\(name).\(value)", Cents.signed(cents, withCents: withCents, language: language))
            put("\(code).cents.unsigned.\(name).\(value)", Cents.unsigned(cents, withCents: withCents, language: language))
        }
        put("\(code).cents.signedEuros.\(value)", Cents.signed(euros: Cents.whole(cents), language: language))
        short(value, language)
        put("\(code).account.balance.\(value)", AccountsPage.balance(cents, language: language))
        put("\(code).account.preciseBalance.\(value)", AccountsPage.preciseBalance(cents, language: language))
        put("\(code).account.signed.\(value)", AccountsPage.signed(cents, language: language))
        put("\(code).account.preciseSigned.\(value)", AccountsPage.preciseSigned(cents, language: language))
        put("\(code).account.spokenPrecise.\(value)", AccountsPage.spokenPrecise(cents, language: language))
        put("\(code).graph.amount.\(value)", MonthGraph.amount(value, language: language))
        put("\(code).graph.preciseAmount.\(value)", MonthGraph.preciseAmount(value, language: language))
        put("\(code).receipt.field.\(value)", ReceiptAmount.field(value, language: language))
    }

    /// The euro amounts the platform's own currency format writes today.
    private func receiptAmounts(_ value: Double, _ name: String, _ language: AppLanguage) throws {
        let code = language.code
        put("\(code).cash.left.\(name)", CashWording.left(value, language: language))
        put("\(code).receipt.difference.\(name)", ReceiptWording.difference(
            ReceiptCandidate(id: "fictional", why: .amountDiffers, days: 1, difference: value), sameAmount: 1, language: language))
        let payment = LedgerPayment(id: "fictional", account: "fictional", source: "bank", externalId: "fictional",
                                    bookingDate: "2025-10-13", amount: "-10.00", currency: "EUR", text: "Fictional",
                                    category: nil, categorySource: .none, extraCategories: [], sequence: 1, bankBalance: name)
        let fields = ImportPresentation.fields(payment, comparing: [], language: language)
        put("\(code).import.balance.\(name)", fields.first { $0.id == .balance }.map { "\($0.label) \($0.value)" })
        put("\(code).receipt.euros.\(name)", ReceiptPageWording.homeAmount(Self.receipt(currency: "CHF", euros: name), language: language))
    }

    private static func receipt(currency: String, euros: String? = nil) -> LedgerReceipt {
        LedgerReceipt(id: "fictional", date: "2025-10-13", time: nil, shop: "Fictional", total: "1234.50", currency: currency,
                      euroAmount: euros, method: .cash, category: nil, categorySource: .none, rows: [], from: "text",
                      paymentID: nil, created: Date(timeIntervalSince1970: 0))
    }

    private func figures(_ language: AppLanguage) {
        let pairs: [(income: Double, expense: Double)] = [
            (0, 0), (0.004, 0), (0.005, 0), (0.5, 0), (0, 0.5), (100.5, 50.5), (100.4, 50.6), (12.345, 0.5),
            (1234567.89, 12345.67), (12345.67, 1234567.89), (2000, 2000.3)]
        for pair in pairs {
            let key = "\(language.code).figures.\(pair.income)-\(pair.expense)"
            let totals = Totals(expense: pair.expense, income: pair.income, categories: [], incomeBuckets: [])
            for soFar in [false, true] {
                let month = MonthResult(orZero: totals, soFar: soFar)
                put(key + (soFar ? ".soFar" : ""), figures: StatementFigures(month, language: language))
                put(key + (soFar ? ".soFar" : "") + ".line", month.oneLine(from: .expenses, language: language))
            }
            for withCents in [false, true] {
                put("\(key).\(withCents ? "cents" : "whole")", IncomeBar(
                    side: .expenses, income: Cents.of(pair.income), expenses: Cents.of(pair.expense),
                    rows: [IncomeBar.Row(name: "Fictional", cents: Cents.of(pair.expense), color: nil)], withCents: withCents,
                    language: language), language)
            }
        }
    }

    private func grids(_ language: AppLanguage) {
        let series: [(String, [Double])] = [
            ("cents", [0.004, 0.02, 0.03]), ("small", [0.5, 1.2, 2.4]), ("ten", [0, 12.345]), ("month", [310.2, 980.5, 1500]),
            ("million", [0, 1234567.89]), ("signed", [-12345.67, 0.5, 5000]), ("debt", [-0.5, -12.345])]
        for (name, values) in series {
            let points = values.enumerated().map { ChartPoint(index: $0.offset, label: "\($0.offset)", value: $0.element) }
            put("\(language.code).grid.\(name)", graph: MonthGraph(points: points, chosen: nil), language)
        }
    }

    private func pages(_ language: AppLanguage) throws {
        let code = language.code
        for (name, currency) in [("euro", "EUR"), ("foreign", "CHF")] {
            let detail = TransactionDetail(
                id: "fictional", place: "Fictional", amount: -1234.5, currency: currency, bookingDate: "2025-10-13",
                valueDate: nil, balance: 9876.5, category: "", categoryColor: "", tags: [], categorySource: nil,
                categorized: false, description: "Fictional text", counterparty: "Fictional", account: nil, iban: nil,
                source: "bank", externalId: "fictional", raw: .null)
            put("\(code).payment.\(name).amount", PaymentAmount.big(detail, language: language))
            let balance = PaymentPage(detail, language: language).rows
                .first { $0.label == language.string("Balance after") }
            put("\(code).payment.\(name).balanceAfter", balance.map { "\($0.label) \($0.value)" })
            put("\(code).receipt.\(name).total", ReceiptPageWording.amount(Self.receipt(currency: currency), language: language))
        }
    }
}
