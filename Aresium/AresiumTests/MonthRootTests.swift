import Foundation
import Testing
@testable import Aresium

/// The Month screen's model (`DashboardStore.monthRoot`): what it shows for a month, every figure the store's own, and
/// the pages it leads to.
@MainActor
@Suite(.serialized)
struct MonthRootTests {
    private typealias T = NumbersTest

    /// September and October 2025; "today" the 30th, so October still runs.
    private static let twoMonths = [
        T.payment("pay9", "2025-09-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
        T.payment("food9", "2025-09-05", "-300.00", category: "groceries", name: "Fiktiv Markt"),
        T.payment("club9", "2025-09-09", "-100.00", category: "hobbies", name: "Fiktiv Verein"),
        T.payment("pay10", "2025-10-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
        T.payment("food10", "2025-10-05", "-400.00", category: "groceries", name: "Fiktiv Markt"),
        T.payment("odd10", "2025-10-06", "-50.00", category: nil, name: "Fiktiv Kiosk"),
        T.payment("odd10b", "2025-10-07", "-25.00", category: nil, name: "Fiktiv Kiosk"),
        T.payment("gift10", "2025-10-08", "30.00", category: nil, name: "Fiktiv Freundin"),
    ]

    // MARK: a month

    @Test func aFinishedMonth() async throws {
        let (_, store) = try await T.store(Self.twoMonths)
        store.showCurrent(month: "2025-09")
        let root = store.monthRoot(language: .english)
        #expect(root.key == "2025-09" && root.title == "September 2025" && root.emptyMessage == nil)
        #expect(!root.running && root.caption == nil)
        #expect(root.statement == store.statement(.month("2025-09"), language: .english))
        let statement = try #require(root.statement)
        #expect(statement.income == "+€2,000" && statement.expenses == "−€400" && statement.result == "+€1,600")
        // The menu newest first, with today's month words; "Newest month" leads back to October.
        #expect(root.menu.map(\.key) == ["2025-10", "2025-09"])
        let months = try #require(store.dashboard?.selectableMonths)
        #expect(root.menu.map(\.title) == months.reversed().map { ResultWording.month($0, language: .english) })
        #expect(root.newest == "2025-10")
        #expect(root.otherMonth?.key == "2025-10" && root.otherMonth?.title == "October so far")
        // Expenses biggest first, each with its share; income with "+".
        #expect(root.expenses.rows.map(\.name) == ["Groceries", "Hobbies"])
        #expect(root.expenses.rows.map(\.share) == ["75%", "25%"])
        #expect(root.expenses.rows.map(\.amount) == ["€300", "€100"])
        #expect(root.expenses.rows.map(\.kind) == [.category, .category])
        #expect(root.expenses.note == nil && root.expenses.empty == nil)
        let income = store.rows(side: .income, scope: .month("2025-09"))
        #expect(root.income.rows.map(\.id) == income.map { .category($0.category.name) })
        #expect(root.income.rows.map(\.amount) == income.map { "+" + Money.total($0.total, language: .english) })
        #expect(root.income.rows.map(\.amount).contains("+€2,000"))
        #expect(root.income.rows.allSatisfy { $0.share == nil })
        // Each row leads to its category's page of the month, as today's rows do.
        for row in root.expenses.rows {
            let route = row.route
            #expect(route.month == "2025-09" && route.side == .expenses && row.id == .category(route.category))
            #expect(route.monthScreenPage == nil)
        }
        #expect(root.showsAllPayments)
        #expect(root.notices.isEmpty)
    }

    @Test func aRunningMonthInItsFirstDaysAndAfter() async throws {
        let november = Self.twoMonths.filter { $0.bookingDate.hasPrefix("2025-10") } + [
            T.payment("pay11", "2025-11-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("food11", "2025-11-02", "-40.00", category: "groceries", name: "Fiktiv Markt"),
        ]
        let clock = Clock("2025-11-03")
        let (_, store) = try await T.store(november, today: "2025-11-03", clock: { clock.now })
        // The first days: the month before, whole, with "November so far" one tap away.
        let first = store.monthRoot(language: .english)
        #expect(first.key == "2025-10" && !first.running && first.caption == nil)
        #expect(first.otherMonth?.key == "2025-11" && first.otherMonth?.title == "November so far")
        // Chosen by hand: the running month, "so far" above its statement, no rule and no weight on the result.
        store.showCurrent(month: "2025-11")
        let running = store.monthRoot(language: .english)
        #expect(running.key == "2025-11" && running.running && running.caption == "November so far")
        #expect(running.statement == store.statement(.current, language: .english))
        #expect(running.otherMonth?.key == "2025-10" && running.otherMonth?.title == "October")
        #expect(running.newest == nil, "the newest month is the one shown")
        // The choice holds until the app leaves; then the same rule again.
        await store.reloadAfterTransactionChange()
        #expect(store.monthRoot(language: .english).key == "2025-11")
        store.appLeft()
        store.appReturned()
        #expect(store.monthRoot(language: .english).key == "2025-10")
        // From the 8th, the running month by itself.
        clock.day = "2025-11-08"
        store.appLeft()
        store.appReturned()
        let later = store.monthRoot(language: .english)
        #expect(later.key == "2025-11" && later.running && later.otherMonth == nil)
    }

    @Test func aNegativeResult() async throws {
        let (_, store) = try await T.store([
            T.payment("pay", "2025-10-01", "1000.00", category: "salary"),
            T.payment("bill", "2025-10-04", "-12345.67", category: "other", name: "Fiktiv Werkstatt"),
        ])
        let root = store.monthRoot(language: .german)
        let statement = try #require(root.statement)
        #expect(statement.result.hasPrefix("−") && statement.result == store.statement(.current, language: .german)?.result)
        // Whole euros that add up (1.000 − 12.346 = −11.346) stay whole, as `StatementFigures` sets them.
        #expect(!statement.withCents && statement.expenses == "−12.346\u{a0}€" && statement.result == "−11.346\u{a0}€")
        #expect(root.expenses.rows.first?.amount == "12.346\u{a0}€", "whole euros in the list, as today's")
        // The payment itself keeps its cents where it is listed (All payments, its day's page).
        let day = store.day("2025-10-04")
        #expect(day.expenses.rows.map { PaybackWording.rowAmount($0.transaction, language: .german) } == ["−12.345,67"])
    }

    @Test func aMonthWithoutIncome() async throws {
        let (_, store) = try await T.store([T.payment("food", "2025-10-05", "-40.00", category: "groceries")])
        let root = store.monthRoot(language: .english)
        #expect(root.income.rows.isEmpty && root.income.empty == "No income this month.")
        #expect(root.expenses.empty == nil && root.expenses.rows.map(\.name) == ["Groceries"])
        #expect(root.statement?.income == store.statement(.current, language: .english)?.income)
        #expect(store.monthRoot(language: .german).income.empty == "Keine Einnahmen in diesem Monat.")
    }

    @Test func oneMonthOfDataHasNoMenuAndNoOtherMonth() async throws {
        let (_, store) = try await T.store(Self.twoMonths.filter { $0.bookingDate.hasPrefix("2025-10") })
        let root = store.monthRoot(language: .english)
        #expect(root.key == "2025-10" && root.menu.isEmpty && root.newest == nil && root.otherMonth == nil)
    }

    @Test func twoMonthsOfDataNewestFirst() async throws {
        let (_, store) = try await T.store(Self.twoMonths)
        let root = store.monthRoot(language: .english)
        #expect(root.key == "2025-10" && root.running && root.caption == "October so far")
        #expect(root.menu.map(\.key) == ["2025-10", "2025-09"] && root.newest == nil)
        #expect(root.otherMonth == nil, "no clock: the newest month, nothing else one tap away")
        store.showCurrent(month: "2025-09")
        #expect(store.monthRoot(language: .english).newest == "2025-10")
        store.showNewestMonth()
        #expect(store.monthRoot(language: .english).key == "2025-10")
    }

    // MARK: notices

    @Test func everyImportLeftOut() async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.importFiles([PhoneTest.vrBank([("03.09.2025", "Fictional books", "Books", -1234)])])
        for file in try await phone.export().imports { try await phone.setImportLeftOut(file.id, to: true) }
        let store = DashboardStore(phone: phone)
        await store.reload()
        let root = store.monthRoot(language: .english)
        #expect(root.key == nil && root.title == "No payments" && root.emptyMessage == "No payments in the numbers.")
        #expect(root.notices == [.everyImportLeftOut])
        let notice = try #require(root.notices.first)
        #expect(notice.title(language: .english) == "No bank payment counts")
        #expect(notice.action(language: .english) == "Open Imports" && notice.id == "openImports")
        #expect(notice.action(language: .german) == "Importe öffnen")
        #expect(root.statement == nil && !root.showsAllPayments && root.menu.isEmpty)
    }

    /// Every import left out, but a left-out month still has cash: the menu reaches it, as the Numbers screen's list
    /// does, and choosing it shows its month.
    @Test func everyImportLeftOutStillReachesAMonthWithCash() async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.importFiles([PhoneTest.vrBank([("03.09.2025", "Fictional books", "Books", -1234)])])
        for file in try await phone.export().imports { try await phone.setImportLeftOut(file.id, to: true) }
        _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 4.03, date: "2025-09-04",
                                                       what: "Fictional books"))
        let store = DashboardStore(phone: phone)
        await store.reload()
        #expect(store.currentMonth == nil, "the left-out month is not shown by itself")
        let months = try #require(store.dashboard?.selectableMonths).map(\.key)
        #expect(months == ["2025-09"])
        let root = store.monthRoot(language: .english)
        #expect(root.key == nil && root.emptyMessage == "No payments in the numbers.")
        #expect(root.menu.map(\.key) == ["2025-09"], "the month with cash stays one tap away")
        store.showCurrent(month: "2025-09")
        let chosen = store.monthRoot(language: .english)
        #expect(chosen.key == "2025-09" && chosen.statement != nil && chosen.showsAllPayments)
        #expect(chosen.menu.isEmpty, "one month: nothing else to choose")
    }

    @Test func categoriesNotChosenAndPaymentsToCheck() async throws {
        let phone = try await PhoneTest.backend(chosen: [])
        _ = try await phone.importFiles([PhoneTest.vrBank([("03.10.2025", "Fictional books", "Books", -1234)])])
        let store = DashboardStore(phone: phone)
        await store.reload()
        #expect(store.waitsForCategories)
        let root = store.monthRoot(paymentsToCheck: 3, language: .english)
        #expect(root.notices == [.chooseCategories, .paymentsToCheck(3)])
        #expect(root.notices.map(\.id) == ["chooseCategories", "paymentsToCheck"])
        #expect(root.notices[0].title(language: .english) == ChooseCategoriesWording.cardTitle(language: .english))
        #expect(root.notices[1].title(language: .english) == ImportPresentation.openChecks(3, language: .english))
        #expect(root.notices.map { $0.action(language: .english) } == ["Choose categories", "Check payments"])
        #expect(store.monthRoot(language: .english).notices == [.chooseCategories], "nothing held back, no check")
    }

    // MARK: rows

    @Test func notSortedOnBothSidesWithItsCount() async throws {
        let (_, store) = try await T.store(Self.twoMonths)
        let root = store.monthRoot(language: .english)
        let notSorted = try #require(root.expenses.rows.first { $0.kind == .notSorted })
        #expect(notSorted.detail == "2 payments this month" && notSorted.amount == "€75")
        #expect(notSorted.route.category == CategoryName.uncategorised && notSorted.route.month == "2025-10")
        let income = try #require(root.income.rows.first { $0.kind == .notSorted })
        #expect(income.detail == "1 payment this month" && income.amount == "+€30")
        #expect(income.route.side == .income)
        #expect(MonthRoot.paymentsThisMonth(9, language: .german) == "9 Zahlungen diesen Monat")
        #expect(MonthRoot.paymentsThisMonth(1, language: .german) == "1 Zahlung diesen Monat")
    }

    @Test func overlappingCategoriesGiveTheOneNote() async throws {
        let (_, store) = try await T.store([
            T.payment("pay", "2025-10-01", "1000.00", category: "salary"),
            T.payment("trip", "2025-10-04", "-300.00", category: "groceries", extra: ["hobbies"]),
            T.payment("club", "2025-10-05", "-100.00", category: "hobbies"),
        ])
        let root = store.monthRoot(language: .english)
        let shares = try #require(store.shares(side: .expenses, scope: .current, language: .english))
        #expect(shares.addsAboveWhole)
        #expect(root.expenses.note == ExpenseShares.note(language: .english))
        #expect(root.expenses.rows.map(\.share) == shares.shares.map(\.label))
        #expect(root.income.note == nil)
    }

    @Test func aSmallShareSaysLessThanOne() async throws {
        let (_, store) = try await T.store([
            T.payment("rent", "2025-10-01", "-1000.00", category: "other"),
            T.payment("gum", "2025-10-04", "-1.00", category: "groceries"),
        ])
        #expect(store.monthRoot(language: .english).expenses.rows.map(\.share) == ["100%", "<1%"])
    }

    @Test func cashAndNotCountedAreTodaysRows() async throws {
        let phone = try await PhoneSample.backend(empty: false, storage: PhoneTest.storage()).backend
        try await PhoneSample.addCash(phone)
        let store = DashboardStore(phone: phone)
        await store.reload()
        let key = try #require(store.monthKey(.current))
        let root = store.monthRoot(language: .english)
        #expect(store.hasCash)
        let cash = try #require(root.expenses.rows.last)
        #expect(cash.kind == .cash && cash.id == .cash && cash.identifier == "cashRow")
        #expect(cash.amount == nil && cash.share == nil)
        #expect(cash.detail == CashRowWording.line(unaccounted: store.cashUnaccounted(.current), language: .english))
        #expect(cash.route == store.cashRoute(.current))
        #expect(root.notCounted.map(\.category.name) == store.notCounted(month: key).map(\.category.name))
        #expect(root.notCounted.map(\.amount) == store.notCounted(month: key).map(\.amount))
    }

    /// A month without spending still has the Cash row, under the empty line, as today's list draws it; and a
    /// category named like Cash's row stays a category.
    @Test func cashShowsInAMonthWithoutSpending() async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.importFiles([PhoneTest.vrBank([("01.09.2025", "Fiktiv Werke GmbH", "Gehalt", 200_000),
                                                           ("05.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -7_000)])])
        _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 4.03, date: "2025-10-04",
                                                       what: "Fictional books"))
        let store = DashboardStore(phone: phone)
        await store.reload()
        store.showCurrent(month: "2025-09")
        let root = store.monthRoot(language: .english)
        #expect(root.key == "2025-09" && store.hasCash)
        #expect(root.expenses.empty == "No spending this month.")
        #expect(root.expenses.rows.map(\.kind) == [.cash] && root.expenses.rows.map(\.id) == [.cash])
        #expect(root.expenses.rows.first?.route == store.cashRoute(.current))
        #expect(MonthRoot.Row.ID.category("cash") != .cash)
    }

    // MARK: what the links show

    /// "All payments ›" only where the page lists rows: a month of only savings and own transfers has them under Not
    /// counted, and no link.
    @Test func allPaymentsOnlyWhereThePageListsRows() async throws {
        let (_, store) = try await T.store([
            T.payment("save9", "2025-09-10", "-500.00", category: "savings-investing", name: "Fiktiv Depot"),
            T.payment("pay10", "2025-10-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
        ], chosen: ["other", "groceries", "salary", "savings-investing"])
        store.showCurrent(month: "2025-09")
        let september = store.monthRoot(language: .english)
        #expect(september.key == "2025-09" && store.monthPayments("2025-09").isEmpty)
        #expect(!september.showsAllPayments && !september.notCounted.isEmpty)
        store.showCurrent(month: "2025-10")
        #expect(store.monthRoot(language: .english).showsAllPayments)
    }

    /// "Konten ›" where the accounts have the month; "Accounts unavailable" where the engine's accounts check failed,
    /// as the Numbers screen says; nothing without accounts.
    @Test func theAccountsLinkAsTheNumbersScreenHasIt() async throws {
        let engine = try PhoneTest.engine()
        let input = DashboardSourceInput(transactions: [
            SourcePayment(id: "fictional", externalId: "fictional", date: "2025-10-02", amount: -12.34,
                          currency: "EUR", description: "Fictional books", tags: [])
        ], categories: [], today: "2025-10-30",
            phoneLedger: EnginePhoneLedger(importSpans: [], excludedPaymentIds: [], transferContext: [],
                                          accounts: [], balanceObservations: [], balanceBreaks: []))
        let failed = DashboardStore(sample: try await engine.dashboard(input))
        await failed.reload()
        #expect(failed.dashboard?.accounts?.error != nil && failed.accountsPage() == nil)
        let root = failed.monthRoot(language: .english)
        #expect(root.key == "2025-10" && root.accounts == .unavailable)

        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.importFiles([PhoneTest.vrBank([("05.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -7_000)])])
        let store = DashboardStore(phone: phone)
        await store.reload()
        let page = try #require(store.accountsPage())
        #expect(page.accounts.months["2025-10"] != nil)
        #expect(store.monthRoot(language: .english).accounts == .month)
    }

    // MARK: the pages it leads to

    /// All payments has every payment of the month that a day's list shows, on its own day, newest day first, both
    /// sides. (That each day shows its page's rows as rendered: `MonthLookTests`.)
    @Test func allPaymentsHasEveryListedPaymentOfTheMonth() async throws {
        let phone = try await PhoneSample.backend(empty: false, storage: PhoneTest.storage()).backend
        try await PhoneSample.addCash(phone)
        let store = DashboardStore(phone: phone)
        await store.reload()
        let dashboard = try #require(store.dashboard)
        let expenseNames = Set(dashboard.categories.map(\.name)), incomeNames = Set(dashboard.incomeBuckets.map(\.name))
        var checked = 0
        for month in dashboard.months.map(\.key) {
            let payments = store.monthPayments(month)
            #expect(payments.days.map(\.date) == payments.days.map(\.date).sorted(by: >), "newest day first")
            for side in DashboardSide.allCases {
                let names = side == .expenses ? expenseNames : incomeNames
                let expected = dashboard.transactions.filter { payment in
                    payment.month == month
                        && !(side == .expenses ? payment.categoriesIn : payment.incomeBuckets).filter(names.contains).isEmpty
                }
                let listed = payments.days.flatMap { day in day[side].rows.map { (day.date, $0.transaction) } }
                #expect(Set(listed.map(\.1.id)) == Set(expected.map(\.id)), "\(month) \(side)")
                #expect(listed.allSatisfy { $0.0 == $0.1.date }, "each on its own day")
                checked += listed.count
            }
        }
        #expect(checked > 50)
        #expect(Set(dashboard.months.map(\.key)).contains { store.monthPayments($0).days.contains { !$0.income.rows.isEmpty } })
    }

    @Test func theMonthScreensRoutesNeverFallThroughToAList() {
        let routes: [DashboardRoute] = [.allPayments(month: "2025-10"), .dayPage("2025-10-05"),
                                        .monthAccounts(month: "2025-10")]
        #expect(routes.map(\.monthScreenPage) == [.allPayments, .day("2025-10-05"), .accounts])
        for route in routes {
            #expect(route.month == "2025-10", "each carries its month")
            #expect(!route.isCategoryList)
            #expect(route.name == nil && !route.cash && route.monthPage == nil && route.accountsMonth == nil)
        }
        #expect(DashboardRoute(category: "Groceries", side: .expenses, month: "2025-10").isCategoryList)
        #expect(Set(routes).count == 3 && routes[1] != .dayPage("2025-10-06"))
    }

    @Test func theDaysAndAccountsWords() {
        #expect(MonthPagesWording.weekday("2025-10-09", language: .english) == "Thursday")
        #expect(MonthPagesWording.weekday("2025-10-09", language: .german) == "Donnerstag")
        let heading = MonthPagesWording.dayHeading("2025-10-09", language: .english)
        #expect(heading.contains("Thursday") && heading.contains("October") && heading.contains("9") && !heading.contains("2025"))
        let german = MonthPagesWording.date("2025-10-09", language: .german)
        #expect(german.contains("Oktober") && german.contains("2025") && !german.contains("Donnerstag"))
        #expect(MonthPagesWording.date("2025-13-40") == "2025-13-40", "no day: the text as it is")
        #expect(AccountsWording.balance("€1.00", language: .english) == "Balance €1.00")
        #expect(AccountsWording.balance("1,00\u{a0}€", language: .german) == "Kontostand 1,00\u{a0}€")
    }

    // MARK: figures as today's screens

    /// The statement, the rows and Not counted are today's: the month's result as today's Numbers and the widget have
    /// it, the categories' totals as today's lists, with paid-back money taken off or not.
    @Test func theFiguresAreTodaysWithPaybacksOnAndOff() async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("build/MonthRootTests/" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = WidgetSnapshotStore(directory: root)
        let phone = try await PhoneCountingTests.backend()
        try await phone.ledger.restore(LedgerExport(schema: 10, exported: "2025-10-30",
            accounts: [LedgerAccount(id: T.account, name: "Fictional Bank")],
            payments: [T.payment("pay", "2025-10-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
                       T.payment("trip", "2025-10-10", "-1000.00", category: "groceries", name: "Fiktiv Reise"),
                       T.payment("shop", "2025-10-12", "-250.00", category: "other", name: "Fiktiv Laden"),
                       T.payment("back", "2025-10-20", "400.00", category: "salary", name: "Fiktiv Freundin")],
            categories: ["other", "groceries", "salary"].enumerated().map { ChosenCategory(id: $0.element, order: $0.offset) },
            learned: [], layouts: []), catalog: #require(phone.catalog))
        try await phone.refresh()
        let store = DashboardStore(phone: phone, widgetPublisher: WidgetSnapshotPublisher(store: files, reloadTimelines: {}))
        await store.reload(language: .english)
        _ = try await store.setPayback(from: "back", to: "trip", amount: 400)

        #expect(store.subtractPaybacks)
        let on = store.monthRoot(language: .english)
        try sameAsToday(on, store)
        #expect(on.statement?.income == "+€2,000" && on.statement?.expenses == "−€850" && on.statement?.result == "+€1,150")
        #expect(on.expenses.rows.map(\.amount) == ["€600", "€250"])
        // The €400 back is linked on both sides of October: each side's note names its side.
        #expect(store.paybackNote(side: .expenses, scope: .current) == store.paybackNote(side: .income, scope: .current))
        #expect(on.paybackNotes.map(\.text) == ["Expenses exclude €400.00 paid back", "Income excludes €400.00 paid back"])
        #expect(on.paybackNotes.map(\.side) == [.expenses, .income])
        let widgetOn = try #require(files.load())
        #expect(widgetOn.income == 2_000 && widgetOn.expense == 850 && widgetOn.result == 1_150)

        await store.setSubtractPaybacks(false)
        let off = store.monthRoot(language: .english)
        try sameAsToday(off, store)
        #expect(off.statement?.income == "+€2,400" && off.statement?.expenses == "−€1,250" && off.statement?.result == "+€1,150")
        #expect(off.expenses.rows.map(\.amount) == ["€1,000", "€250"])
        #expect(off.paybackNotes.map(\.text) == ["Expenses include €400.00 paid back", "Income includes €400.00 paid back"])
        let widgetOff = try #require(files.load())
        #expect(widgetOff.income == 2_400 && widgetOff.expense == 1_250 && widgetOff.result == 1_150)
    }

    /// Paid back across two months: each month's note names only its own side, in English and in German.
    @Test func paybackNotesNameTheirSideAcrossMonths() async throws {
        let (_, store) = try await T.store([
            T.payment("trip", "2025-09-30", "-120.00", category: "groceries", name: "Fiktiv Reise"),
            T.payment("pay", "2025-10-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("back", "2025-10-03", "50.00", category: "salary", name: "Fiktiv Freundin"),
        ])
        _ = try await store.setPayback(from: "back", to: "trip", amount: 50)
        store.showCurrent(month: "2025-09")
        #expect(store.monthRoot(language: .english).paybackNotes.map(\.text) == ["Expenses exclude €50.00 paid back"])
        #expect(store.monthRoot(language: .german).paybackNotes.map(\.text) == ["Ausgaben ohne 50,00\u{a0}€ Rückzahlungen"])
        store.showCurrent(month: "2025-10")
        #expect(store.monthRoot(language: .english).paybackNotes.map(\.text) == ["Income excludes €50.00 paid back"])
        #expect(store.monthRoot(language: .german).paybackNotes.map(\.text) == ["Einnahmen ohne 50,00\u{a0}€ Rückzahlungen"])
    }

    /// The model is built once per revision, month and language; a change of any of them builds it anew.
    @Test func theMonthIsBuiltOncePerRevision() async throws {
        let (_, store) = try await T.store(Self.twoMonths)
        let first = store.monthRoot(language: .english)
        let built = try #require(store.builtMonthRoot)
        #expect(built.revision == store.revision && built.month == "2025-10" && built.language == .english)
        #expect(store.monthRoot(language: .english).title == first.title)
        #expect(store.builtMonthRoot?.revision == built.revision)
        store.showCurrent(month: "2025-09")
        #expect(store.monthRoot(language: .english).key == "2025-09" && store.builtMonthRoot?.month == "2025-09")
        #expect(store.monthRoot(language: .german).title == "September 2025" && store.builtMonthRoot?.language == .german)
        await store.reload(language: .english)
        #expect(store.monthRoot(language: .english).key == "2025-09")
        #expect(store.builtMonthRoot?.revision == store.revision)
    }

    /// PayPal's purchases folded into their bank payments, own transfers and savings, foreign currency: each where
    /// today's screens have it.
    @Test func theFiguresAreTodaysWithPaypalTransfersAndForeignCurrency() async throws {
        let account = "DE68000000000000000006", deposit = "DE41000000000000000007"   // made-up test accounts
        func bank(_ rows: [(String, String, String, Int, String)], iban: String) -> ImportFile {
            var lines = ["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
            for (day, who, text, cents, currency) in rows {
                let amount = String(format: "%d,%02d", abs(cents) / 100, abs(cents) % 100)
                lines.append("\(iban);\(day);\(day);\(who);Kartenzahlung;\(text);\(amount);\(currency);\(cents < 0 ? "S" : "H");")
            }
            return ImportFile(name: "fictional-\(iban.suffix(4)).csv", data: Data((lines.joined(separator: "\n") + "\n").utf8))
        }
        let paypal = ImportFile(name: "fictional-paypal.csv", data: Data("""
        Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben
        01.10.2025,Fiktiv Stream,Allgemeine Zahlung,EUR,"-9,99","-9,99",FICTIONAL-SUB-10,Debit
        01.10.2025,Fiktiv Stream,Bankgutschrift auf PayPal-Konto,EUR,"9,99","9,99",FICTIONAL-FUND-10,Credit
        """.utf8))
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries", "salary", "rent"])
        phone.today = { "2025-10-30" }
        _ = try await phone.importFiles([paypal, bank([
            ("01.10.2025", "Fiktiv Werke GmbH", "Gehalt", 240_000, "EUR"),
            ("02.10.2025", "PayPal Europe S.a.r.l. et Cie S.C.A", "PP.1003.PP . Ihr Einkauf bei Fiktiv Stream", -999, "EUR"),
            ("02.10.2025", "Tagesgeld", "Umbuchung", -40_000, "EUR"),
            ("05.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -9_000, "EUR"),
            ("08.10.2025", "Fictional Diner", "Card payment", -2_500, "USD"),
            ("12.10.2025", "Fiktiv Hausverwaltung", "Miete", -70_000, "EUR"),
            ("16.10.2025", "Quarz Sparkonto", "Sparrate", -20_000, "EUR"),
        ], iban: account)])
        _ = try await phone.importFiles([bank([("02.10.2025", "Girokonto", "Umbuchung", 40_000, "EUR")], iban: deposit)])
        let store = DashboardStore(phone: phone)
        await store.reload(language: .english)
        let root = store.monthRoot(language: .english)
        try sameAsToday(root, store)
        #expect(root.key == "2025-10")
        #expect(root.notCounted.map(\.category.name) == ["Savings & investing", "Own transfers"])
        #expect(root.foreignCurrency?.sums.map(\.code) == ["USD"])
        // The PayPal purchase counts once, in its bank payment's place.
        let month = try #require(store.result(.current))
        #expect(Cents.of(month.expense) == 79_999)
    }

    @Test func theTourShowsItsNewestMonth() async throws {
        let parent = PhoneTest.storage().root
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let now = try #require(Calendar.current.date(from: DateComponents(year: 2025, month: 11, day: 3, hour: 12)))
        let world = try await TourWorld.make(in: parent, now: now, makeEngine: { try PhoneTest.engine() })
        defer { world.delete() }
        let root = world.dashboard.monthRoot(language: .english)
        #expect(world.dashboard.openedOn == nil, "the tour's store has no clock")
        #expect(root.key == world.dashboard.dashboard?.barMonths.last?.key && root.newest == nil)
        try sameAsToday(root, world.dashboard)
    }

    // MARK: helpers

    /// Every figure the Month screen shows is the one today's screens show for the month.
    private func sameAsToday(_ root: MonthRoot, _ store: DashboardStore) throws {
        let key = try #require(root.key)
        let language = AppLanguage.english
        let result = try #require(store.result(.month(key)))
        let statement = try #require(root.statement)
        #expect(statement == StatementFigures(result, language: language))
        if !statement.withCents {
            #expect(statement.income == "+" + Money.total(result.income, language: language))
            #expect(statement.expenses == "−" + Money.total(result.expense, language: language))
            #expect(statement.result == Money.signedTotal(result.value, language: language))
        }
        for side in DashboardSide.allCases {
            let today = store.rows(side: side, scope: .month(key))
            let section = side == .income ? root.income : root.expenses
            let rows = section.rows.filter { $0.kind != .cash }
            #expect(rows.map(\.id) == today.map { .category($0.category.name) })
            #expect(rows.map(\.amount) == today.map {
                side == .income ? Cents.signed(Cents.of($0.total), withCents: false, language: language)
                    : Money.total($0.total, language: language)
            })
        }
        #expect(root.notCounted.map(\.amount) == store.notCounted(month: key).map(\.amount))
        #expect(root.foreignCurrency == store.foreignCurrency(month: key))
    }

    private final class Clock {
        var day: String
        init(_ day: String) { self.day = day }
        var now: Date { ReceiptDay.date(day)! }
    }
}
