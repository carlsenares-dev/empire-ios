import Foundation
import Testing
@testable import Aresium

/// The Month screen's model (`DashboardStore.monthRoot`) and its month's categories on each side
/// (`DashboardStore.monthCategories`): what they show for a month, every figure the store's own, and the pages they
/// lead to.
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

    /// The big figure's month is named under it unless the year list shows it as its chosen row: not while every year
    /// is closed, nor while another year is open.
    @Test func theFiguresMonthIsNamedWhileItsRowIsHidden() async throws {
        let (_, store) = try await T.store([
            T.payment("pay12", "2024-12-02", "1000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("pay1", "2025-01-02", "1000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("pay2", "2025-02-02", "1000.00", category: "salary", name: "Fiktiv Werke"),
        ], today: "2025-02-27")
        store.showCurrent(month: "2025-01")
        let root = store.monthRoot(language: .english)
        try #require(root.key == "2025-01" && root.chosen == "2025-01" && root.years.map(\.year) == [2025, 2024])
        #expect(root.showsChosenRow(opened: nil), "the chosen month's year opens with it")
        #expect(root.showsChosenRow(opened: 2025))
        #expect(!root.showsChosenRow(opened: 0), "every year closed")
        #expect(!root.showsChosenRow(opened: 2024), "another year open")
    }

    /// November and December 2024, January 2025: each year with its months, its result their results added up.
    @Test func theYearsWithTheirResults() async throws {
        let (_, store) = try await T.store([
            T.payment("pay11", "2024-11-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("food11", "2024-11-05", "-250.40", category: "groceries", name: "Fiktiv Markt"),
            T.payment("food12", "2024-12-05", "-300.30", category: "groceries", name: "Fiktiv Markt"),
            T.payment("pay1", "2025-01-02", "1000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("food1", "2025-01-05", "-1200.00", category: "groceries", name: "Fiktiv Markt"),
        ], today: "2025-01-30")
        let root = store.monthRoot(language: .english)
        #expect(root.years.map(\.year) == [2025, 2024])
        #expect(root.years.map { $0.months.map(\.key) } == [["2025-01"], ["2024-12", "2024-11"]])
        // 2025: 1,000 − 1,200; 2024: 749.60 − 300.30 = 449.30.
        #expect(root.years.map(\.total) == ["−€200", "+€449"])
        #expect(store.monthRoot(language: .german).years.map(\.total) == ["−200\u{a0}€", "+449\u{a0}€"])
    }

    @Test func aMonthPagesRowsFindTheirBarPieces() async throws {
        let (_, store) = try await T.store(Self.twoMonths)
        let page = store.monthCategories(month: "2025-09", side: .expenses, language: .english)
        let ranks = BarMatch.ranks(page.bar)
        #expect(!ranks.isEmpty && ranks.count == (page.bar?.segments.filter { $0.rank != nil }.count ?? -1))
        // Each piece of its own has its row, found by the category's name.
        let found = page.section.rows.compactMap { BarMatch.piece(of: $0, ranks: ranks)?.rank }
        #expect(found.sorted() == Array(0..<ranks.count))
    }

    @Test func aFinishedMonth() async throws {
        let (_, store) = try await T.store(Self.twoMonths)
        store.showCurrent(month: "2025-09")
        let root = store.monthRoot(language: .english)
        #expect(root.key == "2025-09" && root.title == "September 2025" && root.emptyMessage == nil)
        #expect(!root.running)
        #expect(root.statement == store.statement(.month("2025-09"), language: .english))
        let statement = try #require(root.statement)
        #expect(statement.income == "+€2,000" && statement.expenses == "−€400" && statement.result == "+€1,600")
        // The cards: each side's total without a sign.
        #expect(root.cards.map(\.side) == [.income, .expenses])
        #expect(root.cards.map(\.title) == ["Income", "Expenses"] && root.cards.map(\.amount) == ["€2,000", "€400"])
        #expect(root.cards.map(\.value) == [2000, 400] && root.cards.map(\.short.text) == ["€2,000", "€400"])
        #expect(root.cards.map(\.identifier) == ["incomeCard", "expensesCard"])
        // The list newest first, the running month "so far", the chosen one marked.
        #expect(root.months.map(\.key) == ["2025-10", "2025-09"] && root.chosen == "2025-09")
        #expect(root.months.map(\.name) == ["October so far", "September"])
        #expect(root.months.map(\.running) == [true, false])
        #expect(root.months.last?.result == "+€1,600" && root.months.last?.spoken == "September, result plus €1,600")
        // Expenses biggest first, each with its share; income the same, without a sign.
        let expenses = store.monthCategories(month: "2025-09", side: .expenses, language: .english)
        #expect(expenses.key == "2025-09" && expenses.title == "September 2025")
        #expect(expenses.section.rows.map(\.name) == ["Groceries", "Hobbies"])
        #expect(expenses.section.rows.map(\.share) == ["75%", "25%"])
        #expect(expenses.section.rows.map(\.amount) == ["€300", "€100"])
        #expect(expenses.section.rows.map(\.kind) == [.category, .category])
        #expect(expenses.section.note == nil && expenses.section.empty == nil)
        let income = store.monthCategories(month: "2025-09", side: .income, language: .english).section
        let today = store.rows(side: .income, scope: .month("2025-09"))
        #expect(income.rows.map(\.id) == today.map { .category($0.category.name) })
        #expect(income.rows.map(\.amount) == today.map { Money.total($0.total, language: .english) })
        #expect(income.rows.map(\.amount).contains("€2,000"))
        #expect(income.rows.map(\.share) == ["100%"])
        // Each row opens its category's payments in the month.
        for row in expenses.section.rows + income.rows {
            let route = row.route
            #expect(route.month == "2025-09" && row.id == .category(route.category))
            #expect(route.monthScreenPage == nil && route.isCategoryList)
        }
        #expect(expenses.section.rows.allSatisfy { $0.route.side == .expenses })
        #expect(income.rows.allSatisfy { $0.route.side == .income })
        #expect(expenses.paymentCount > 0)
        #expect(root.notices.isEmpty)
    }

    @Test func aRunningMonthInItsFirstDaysAndAfter() async throws {
        let november = Self.twoMonths.filter { $0.bookingDate.hasPrefix("2025-10") } + [
            T.payment("pay11", "2025-11-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("food11", "2025-11-02", "-40.00", category: "groceries", name: "Fiktiv Markt"),
        ]
        let clock = Clock("2025-11-03")
        let (_, store) = try await T.store(november, today: "2025-11-03", clock: { clock.now })
        // The first days: the month before, whole, with "November so far" above it in the list.
        let first = store.monthRoot(language: .english)
        #expect(first.key == "2025-10" && !first.running && first.title == "October 2025")
        #expect(first.months.map(\.key) == ["2025-11", "2025-10"] && first.chosen == "2025-10")
        #expect(first.months.map(\.name) == ["November so far", "October"])
        // Chosen by hand: the running month, "so far" under its number.
        store.showCurrent(month: "2025-11")
        let running = store.monthRoot(language: .english)
        #expect(running.key == "2025-11" && running.running && running.title == "November so far")
        #expect(running.statement == store.statement(.current, language: .english))
        #expect(running.chosen == "2025-11")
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
        #expect(later.key == "2025-11" && later.running && later.chosen == "2025-11")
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
        #expect(root.cards.map(\.amount) == ["1.000\u{a0}€", "12.346\u{a0}€"], "the cards without a sign")
        let expenses = store.monthCategories(month: "2025-10", side: .expenses, language: .german).section
        #expect(expenses.rows.first?.amount == "12.346\u{a0}€", "whole euros in the list, as today's")
        // The payment itself keeps its cents where it is listed (All payments, its day's page).
        let day = store.day("2025-10-04")
        #expect(day.expenses.rows.map { PaybackWording.rowAmount($0.transaction, language: .german) } == ["−12.345,67"])
    }

    @Test func aMonthWithoutIncome() async throws {
        let (_, store) = try await T.store([T.payment("food", "2025-10-05", "-40.00", category: "groceries")])
        let root = store.monthRoot(language: .english)
        let income = store.monthCategories(month: "2025-10", side: .income, language: .english).section
        let expenses = store.monthCategories(month: "2025-10", side: .expenses, language: .english).section
        #expect(income.rows.isEmpty && income.empty == "No income this month.")
        #expect(expenses.empty == nil && expenses.rows.map(\.name) == ["Groceries"])
        #expect(root.statement?.income == store.statement(.current, language: .english)?.income)
        #expect(root.cards.first?.amount == "€0")
        #expect(store.monthCategories(month: "2025-10", side: .income, language: .german).section.empty
                    == "Keine Einnahmen in diesem Monat.")
    }

    @Test func oneMonthOfDataListsItAlone() async throws {
        let (_, store) = try await T.store(Self.twoMonths.filter { $0.bookingDate.hasPrefix("2025-10") })
        let root = store.monthRoot(language: .english)
        #expect(root.key == "2025-10" && root.months.map(\.key) == ["2025-10"] && root.chosen == "2025-10")
    }

    @Test func twoMonthsOfDataNewestFirst() async throws {
        let (_, store) = try await T.store(Self.twoMonths)
        let root = store.monthRoot(language: .english)
        #expect(root.key == "2025-10" && root.running && root.title == "October so far")
        #expect(root.months.map(\.key) == ["2025-10", "2025-09"] && root.chosen == "2025-10")
        store.showCurrent(month: "2025-09")
        #expect(store.monthRoot(language: .english).chosen == "2025-09")
        store.showNewestMonth()
        #expect(store.monthRoot(language: .english).key == "2025-10")
    }

    // MARK: the list of months

    /// The six newest months, newest first; a chosen month among them stays in place, an older one goes above them.
    @Test func theListHasTheSixNewestAndAnOlderChosenMonthAboveThem() {
        let months = (1...9).reversed().map { index in
            MonthRoot.ListMonth(key: String(format: "2025-%02d", index), name: "\(index)", result: nil,
                                running: index == 9, spoken: "\(index)")
        }
        let newest = ["2025-09", "2025-08", "2025-07", "2025-06", "2025-05", "2025-04"]
        #expect(MonthRoot.listed(months, chosen: nil).map(\.key) == newest)
        #expect(MonthRoot.listed(months, chosen: "2025-06").map(\.key) == newest)
        #expect(MonthRoot.listed(months, chosen: "2025-02").map(\.key) == ["2025-02"] + newest)
        #expect(MonthRoot.listed(months, chosen: "2024-12").map(\.key) == newest, "a month not in the data: none added")
        #expect(MonthRoot.listed(Array(months.suffix(3)), chosen: "2025-01").map(\.key) == ["2025-03", "2025-02", "2025-01"])
    }

    /// Eight months of data: the list shows six and the year list all eight; choosing an older month puts it above them.
    @Test func moreMonthsThanTheListShows() async throws {
        let payments = (3...10).flatMap { month in
            [T.payment("pay\(month)", String(format: "2025-%02d-01", month), "2000.00", category: "salary"),
             T.payment("food\(month)", String(format: "2025-%02d-05", month), "-\(month)00.00", category: "groceries")]
        }
        let (_, store) = try await T.store(payments)
        let root = store.monthRoot(language: .english)
        #expect(root.months.map(\.key) == ["2025-10", "2025-09", "2025-08", "2025-07", "2025-06", "2025-05"])
        #expect(root.chosen == "2025-10")
        // Each result is the month's own, in whole euros with its sign.
        for month in root.months {
            let value = try #require(store.monthResult(month: month.key)).value
            #expect(month.result == Money.signedTotal(value, language: .english))
        }
        #expect(root.months[1].result == "+€1,100" && root.months[1].name == "September")
        store.showCurrent(month: "2025-03")
        let older = store.monthRoot(language: .english)
        #expect(older.months.map(\.key) == ["2025-03", "2025-10", "2025-09", "2025-08", "2025-07", "2025-06", "2025-05"])
        #expect(older.chosen == "2025-03")
        // The year list: every month, one year here, newest first.
        let years = store.allMonths(language: .english)
        #expect(years.map(\.year) == [2025] && years[0].months.count == 8)
        #expect(years[0].months.map(\.key) == store.listMonths(language: .english).map(\.key))
    }

    /// Across a new year: the list names another year's months with their year; the year list has a part per year,
    /// its months named without it.
    @Test func monthsOfAnotherYearCarryTheirYear() async throws {
        let (_, store) = try await T.store([
            T.payment("pay11", "2024-11-01", "1000.00", category: "salary"),
            T.payment("pay12", "2024-12-01", "1000.00", category: "salary"),
            T.payment("food12", "2024-12-04", "-1200.00", category: "groceries"),
            T.payment("pay1", "2025-01-02", "1000.00", category: "salary"),
        ], today: "2025-01-20")
        let root = store.monthRoot(language: .english)
        #expect(root.months.map(\.name) == ["January so far", "December 2024", "November 2024"])
        #expect(root.months.map(\.result) == ["+€1,000", "−€200", "+€1,000"])
        #expect(store.monthRoot(language: .german).months.map(\.name) == ["Januar bisher", "Dezember 2024", "November 2024"])
        let years = store.allMonths(language: .english)
        #expect(years.map(\.year) == [2025, 2024])
        #expect(years.map { $0.months.map(\.name) } == [["January so far"], ["December", "November"]])
    }

    // MARK: the big number

    /// The result's parts as the big number draws them, the currency where the language writes it.
    @Test func theHeroSplitsTheFormattedResult() {
        let english = MonthRoot.Hero(Money.signedTotal(897, language: .english))
        #expect([english.sign, english.prefix, english.number, english.suffix] == ["+", "€", "897", ""])
        let german = MonthRoot.Hero(Money.signedTotal(-11_346, language: .german))
        #expect([german.sign, german.prefix, german.number, german.suffix] == ["−", "", "11.346", "€"])
        let zero = MonthRoot.Hero(Money.signedTotal(0.2, language: .german))
        #expect([zero.sign, zero.prefix, zero.number, zero.suffix] == ["", "", "0", "€"])
        let cents = MonthRoot.Hero(Cents.signed(160_040, withCents: true, language: .english))
        #expect([cents.sign, cents.prefix, cents.number, cents.suffix] == ["+", "€", "1,600.40", ""])
        let none = MonthRoot.Hero("")
        #expect([none.sign, none.prefix, none.number, none.suffix] == ["", "", "", ""])
    }

    /// The cards' amounts follow the statement's rule: whole euros where they add up, else cents on all three.
    @Test func theCardsFollowTheStatementsCents() {
        let whole = StatementFigures(MonthResult(orZero: Totals(expense: 400, income: 2_000, categories: [],
                                                                incomeBuckets: []), soFar: false), language: .english)
        #expect(!whole.withCents && whole.incomeAmount == "€2,000" && whole.expensesAmount == "€400")
        let cents = StatementFigures(MonthResult(orZero: Totals(expense: 0.6, income: 1.4, categories: [],
                                                                incomeBuckets: []), soFar: false), language: .german)
        #expect(cents.withCents && cents.incomeAmount == "1,40\u{a0}€" && cents.expensesAmount == "0,60\u{a0}€")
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
        #expect(root.statement == nil && root.cards.isEmpty && root.months.isEmpty && root.chosen == nil)
    }

    /// Every import left out, but a left-out month still has cash: the list reaches it, as the Numbers screen's list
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
        #expect(root.months.map(\.key) == ["2025-09"], "the month with cash stays one tap away")
        #expect(root.months.first?.name == "Sep 2025, left out")
        store.showCurrent(month: "2025-09")
        let chosen = store.monthRoot(language: .english)
        #expect(chosen.key == "2025-09" && chosen.statement != nil && chosen.chosen == "2025-09")
        #expect(store.monthCategories(month: "2025-09", side: .expenses).paymentCount > 0)
    }

    /// An import removed with the only payments of its month: the month leaves the dashboard, and every page of that
    /// month alone goes with the pages over it (`DashboardPlace.closeMonths`); pages of a month still there, and pages
    /// that choose their own month, stay.
    @Test func aRemovedMonthClosesItsPages() async throws {
        let phone = try await PhoneCountingTests.backend()
        let september = ImportAttempt(file: PhoneTest.vrBank([("03.09.2025", "Fictional books", "Books", -1234)],
                                                             name: "september.csv"))
        let october = ImportAttempt(file: PhoneTest.vrBank([("03.10.2025", "Fictional market", "Groceries", -2000)],
                                                           name: "october.csv"))
        _ = try await phone.importFiles(attempts: [september, october])
        let store = DashboardStore(phone: phone)
        await store.reload()
        var offered = OfferedMonths()
        #expect(offered.gone(after: store.dashboard).isEmpty, "the first build only counts what it offers")
        #expect(offered.keys.isSuperset(of: ["2025-09", "2025-10"]))
        try await phone.deleteImport(september.id, plan: try await phone.deletionPlan(september.id))
        await store.reloadAfterImport()
        let months = Set(try #require(store.dashboard).months.map(\.key))
        #expect(!months.contains("2025-09") && months.contains("2025-10"))
        let gone = offered.gone(after: store.dashboard)
        #expect(gone == ["2025-09"])

        var kept = DashboardPlace()
        kept.path = [.monthCategories(month: "2025-10", side: .expenses), .allPayments(month: "2025-10"),
                     .dayPage("2025-10-03")]
        kept.closeMonths(gone: gone)
        #expect(kept.path.count == 3, "its month is still there")
        var closed = DashboardPlace()
        let category = store.categoryRoute("Groceries", side: .expenses, month: "2025-09")
        closed.path = [category, .account("vr", month: "2025-09"), .monthCategories(month: "2025-09", side: .income),
                       .allPayments(month: "2025-10"), .dayPage("2025-09-03")]
        closed.closeMonths(gone: gone)
        #expect(closed.path == [category, .account("vr", month: "2025-09")],
                "the category's and the account's pages choose a month they have; the month's page goes with all over it")
        // A category's page keeps its place; its month's payments go.
        var list = DashboardPlace()
        list.path = [category, store.route(category: "Groceries", side: .expenses, scope: .month("2025-09"))]
        list.closeMonths(gone: gone)
        #expect(list.path == [category])
    }

    /// The only import of a month between two others removed: the month stays in `Dashboard.months` (which runs from
    /// the first month to the last), but it is no longer offered, so its pages close.
    @Test func aRemovedMonthBetweenTwoOthersClosesItsPages() async throws {
        let phone = try await PhoneCountingTests.backend()
        let attempts = [("03.07.2025", "july.csv"), ("03.08.2025", "august.csv"), ("03.09.2025", "september.csv")]
            .map { day, name in
                ImportAttempt(file: PhoneTest.vrBank([(day, "Fictional market", "Groceries", -2000)], name: name))
            }
        _ = try await phone.importFiles(attempts: attempts)
        let store = DashboardStore(phone: phone)
        await store.reload()
        var offered = OfferedMonths()
        _ = offered.gone(after: store.dashboard)
        #expect(offered.keys.isSuperset(of: ["2025-07", "2025-08", "2025-09"]))
        try await phone.deleteImport(attempts[1].id, plan: try await phone.deletionPlan(attempts[1].id))
        await store.reloadAfterImport()
        #expect(try #require(store.dashboard).months.contains { $0.key == "2025-08" }, "still between the other two")
        let gone = offered.gone(after: store.dashboard)
        #expect(gone == ["2025-08"])

        var place = DashboardPlace()
        place.path = [.monthCategories(month: "2025-08", side: .expenses),
                      store.route(category: "Groceries", side: .expenses, scope: .month("2025-08"))]
        place.closeMonths(gone: gone)
        #expect(place.path.isEmpty)
        var other = DashboardPlace()
        other.path = [.monthCategories(month: "2025-09", side: .expenses)]
        other.closeMonths(gone: gone)
        #expect(other.path.count == 1)
    }

    /// A page of a month that was never offered (an empty month between two others) stays on a reload that removes no
    /// month; and a missing dashboard between two loads closes nothing.
    @Test func onlyAMonthOfferedBeforeIsGone() async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.importFiles(attempts: [
            ImportAttempt(file: PhoneTest.vrBank([("03.07.2025", "Fictional market", "Groceries", -2000)],
                                                 name: "july.csv")),
            ImportAttempt(file: PhoneTest.vrBank([("03.09.2025", "Fictional market", "Groceries", -2000)],
                                                 name: "september.csv"))])
        let store = DashboardStore(phone: phone)
        await store.reload()
        let dashboard = try #require(store.dashboard)
        #expect(dashboard.months.contains { $0.key == "2025-08" })
        var offered = OfferedMonths()
        _ = offered.gone(after: dashboard)
        #expect(!offered.keys.contains("2025-08"), "a month without payments is not offered")

        _ = try await phone.importFiles([PhoneTest.vrBank([("04.09.2025", "Fictional kiosk", "Snacks", -300)],
                                                          name: "more.csv")])
        await store.reloadAfterImport()
        let gone = offered.gone(after: store.dashboard)
        #expect(gone.isEmpty)
        var gap = DashboardPlace()
        gap.path = [DashboardRoute(name: PaymentNameRoute(key: "fictional market", title: "Fictional market"),
                                   month: "2025-08")]
        gap.closeMonths(gone: gone)
        #expect(gap.path.count == 1, "never offered, so not gone")

        let before = offered.keys
        #expect(offered.gone(after: nil).isEmpty && offered.keys == before, "between two loads: nothing changes")
    }

    /// Every page of one month names it (`DashboardRoute.singleMonth`); a page over the months, or one that chooses its
    /// own, names none.
    @Test func everyPageOfOneMonthNamesItsMonth() throws {
        let month = "2025-10"
        let name = PaymentNameRoute(key: "fictional market", title: "Fictional market")
        var notCounted = DashboardRoute(category: "Groceries", side: .expenses, month: month)
        notCounted.notCounted = true
        var foreign = DashboardRoute(category: "", side: .expenses, month: month)
        foreign.foreignCurrency = true
        let single: [DashboardRoute] = [
            DashboardRoute(category: "Groceries", side: .expenses, month: month),           // a category's payments
            notCounted, foreign,
            DashboardRoute(category: "", side: .expenses, month: month, cash: true),         // cash in the month
            DashboardRoute(name: name, month: month),
            DashboardRoute(monthPage: month, side: .expenses),
            .monthCategories(month: month, side: .income), .allPayments(month: month),
            .dayPage("2025-10-03")]
        #expect(single.map(\.singleMonth) == Array(repeating: month, count: single.count))
        let none: [DashboardRoute] = [
            .account("vr", month: month),
            .categoryPage("Groceries", side: .expenses, month: month, id: nil),
            DashboardRoute(category: "Groceries", side: .expenses),                         // the category over the months
            DashboardRoute(category: "", side: .expenses, cash: true), DashboardRoute(name: name),
            .overview(), .search, DashboardRoute(category: "", side: .expenses, fixedCosts: true)]
        #expect(none.allSatisfy { $0.singleMonth == nil })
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
        let expenses = store.monthCategories(month: "2025-10", side: .expenses, language: .english).section
        let notSorted = try #require(expenses.rows.first { $0.kind == .notSorted })
        #expect(notSorted.detail == "2 payments" && notSorted.amount == "€75")
        #expect(notSorted.route.category == CategoryName.uncategorised && notSorted.route.month == "2025-10")
        #expect(notSorted.route.monthScreenPage == nil && notSorted.route.isCategoryList, "today's list, to sort them")
        let incomeRows = store.monthCategories(month: "2025-10", side: .income, language: .english).section.rows
        let income = try #require(incomeRows.first { $0.kind == .notSorted })
        #expect(income.detail == "1 payment" && income.amount == "€30")
        #expect(income.route.side == .income)
        #expect(SelectionWording.payments(9, language: .german) == "9 Buchungen")
        #expect(SelectionWording.payments(1, language: .german) == "1 Buchung")
    }

    @Test func overlappingCategoriesGiveTheOneNote() async throws {
        let (_, store) = try await T.store([
            T.payment("pay", "2025-10-01", "1000.00", category: "salary"),
            T.payment("trip", "2025-10-04", "-300.00", category: "groceries", extra: ["hobbies"]),
            T.payment("club", "2025-10-05", "-100.00", category: "hobbies"),
        ])
        let expenses = store.monthCategories(month: "2025-10", side: .expenses, language: .english).section
        let shares = try #require(store.shares(side: .expenses, scope: .current, language: .english))
        #expect(shares.addsAboveWhole)
        #expect(expenses.note == ExpenseShares.note(language: .english))
        #expect(expenses.rows.map(\.share) == shares.shares.map(\.label))
        #expect(store.monthCategories(month: "2025-10", side: .income, language: .english).section.note == nil)
    }

    @Test func aSmallShareSaysLessThanOne() async throws {
        let (_, store) = try await T.store([
            T.payment("rent", "2025-10-01", "-1000.00", category: "other"),
            T.payment("gum", "2025-10-04", "-1.00", category: "groceries"),
        ])
        #expect(store.monthCategories(month: "2025-10", side: .expenses, language: .english).section.rows.map(\.share)
                    == ["100%", "<1%"])
    }

    /// The bar measures each side against the month's counted income, from the counted totals: September spent €400
    /// of €2,000; overlapping categories leave the side as one piece.
    @Test func theBarIsTheMonthsCountedTotals() async throws {
        let (_, store) = try await T.store(Self.twoMonths)
        let expenses = try #require(page(store, "2025-09", .expenses).bar)
        #expect(expenses.segments.map(\.part) == [.category("Groceries"), .category("Hobbies")])
        #expect(expenses.segments.map(\.fraction) == [0.15, 0.05] && expenses.empty == 0.8)
        #expect(expenses.caption == .left("€1,600"))
        let income = try #require(page(store, "2025-09", .income).bar)
        #expect(income.segments.map(\.fraction) == [1] && income.caption == .none)
        // October: Not sorted is a row of each side, and the bar still adds up to the side's total.
        let october = try #require(page(store, "2025-10", .expenses).bar)
        let totals = try #require(store.totals(.month("2025-10")))
        #expect(october.segments.reduce(0) { $0 + $1.cents } == Cents.of(totals.expense))
        #expect(!october.segments.contains { $0.part == .whole })

        let (_, overlapping) = try await T.store([
            T.payment("pay", "2025-10-01", "1000.00", category: "salary"),
            T.payment("trip", "2025-10-04", "-300.00", category: "groceries", extra: ["hobbies"]),
            T.payment("club", "2025-10-05", "-100.00", category: "hobbies"),
        ])
        let whole = try #require(page(overlapping, "2025-10", .expenses).bar)
        #expect(whole.segments.map(\.part) == [.whole] && whole.segments.map(\.cents) == [40_000])
        #expect(whole.caption == .left("€600"))
    }

    @Test func theBarsEdgeCasesOnAMonthsPage() async throws {
        // Spent more than came in.
        let (_, over) = try await T.store([
            T.payment("pay", "2025-09-01", "1000.00", category: "salary"),
            T.payment("rent", "2025-09-02", "-1123.00", category: "other"),
        ])
        let full = try #require(page(over, "2025-09", .expenses).bar)
        #expect(full.empty == 0 && full.caption == .over("€123"))
        // No income: the expenses alone, and no bar on the income side.
        let (_, none) = try await T.store([T.payment("food", "2025-10-05", "-40.00", category: "groceries")])
        #expect(page(none, "2025-10", .expenses).bar?.caption == .noIncome)
        #expect(page(none, "2025-10", .income).bar == nil)
    }

    @Test func cashAndNotCountedAreTodaysRows() async throws {
        let phone = try await PhoneSample.backend(empty: false, storage: PhoneTest.storage()).backend
        try await PhoneSample.addCash(phone)
        let store = DashboardStore(phone: phone)
        await store.reload()
        let key = try #require(store.monthKey(.current))
        let page = store.monthCategories(month: key, side: .expenses, language: .english)
        #expect(store.hasCash)
        let cash = try #require(page.section.rows.last)
        #expect(cash.kind == .cash && cash.id == .cash && cash.identifier == "cashRow")
        #expect(cash.amount == nil && cash.share == nil && cash.color == nil)
        #expect(cash.detail == CashRowWording.line(unaccounted: store.cashUnaccounted(.month(key)), language: .english))
        #expect(cash.route == store.cashRoute(.month(key)))
        #expect(page.notCounted.map(\.category.name) == store.notCounted(month: key).map(\.category.name))
        #expect(page.notCounted.map(\.amount) == store.notCounted(month: key).map(\.amount))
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
        let expenses = store.monthCategories(month: "2025-09", side: .expenses, language: .english).section
        #expect(store.hasCash)
        #expect(expenses.empty == "No spending this month.")
        #expect(expenses.rows.map(\.kind) == [.cash] && expenses.rows.map(\.id) == [.cash])
        #expect(expenses.rows.first?.route == store.cashRoute(.month("2025-09")))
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
        let september = store.monthCategories(month: "2025-09", side: .expenses, language: .english)
        #expect(store.monthPayments("2025-09").isEmpty)
        #expect(september.paymentCount == 0 && !september.notCounted.isEmpty)
        #expect(store.monthCategories(month: "2025-10", side: .income, language: .english).paymentCount > 0)
    }

    /// The Accounts tab's month: its accounts where they have it; "Accounts unavailable" where the engine's accounts
    /// check failed (no page, but a dashboard), as the Numbers screen says.
    @Test func accountsAreUnavailableOnlyWhenTheProjectionFails() async throws {
        let engine = try PhoneTest.engine()
        let input = DashboardSourceInput(transactions: [
            SourcePayment(id: "fictional", externalId: "fictional", date: "2025-10-02", amount: -12.34,
                          currency: "EUR", description: "Fictional books", tags: [])
        ], categories: [], today: "2025-10-30",
            phoneLedger: EnginePhoneLedger(importSpans: [], excludedPaymentIds: [], transferContext: [],
                                          accounts: [], balanceObservations: [], balanceBreaks: []))
        let failed = DashboardStore(sample: try await engine.dashboard(input))
        await failed.reload()
        #expect(failed.dashboard?.accounts?.error != nil && failed.accountsPage() == nil && failed.dashboard != nil)
        #expect(failed.currentMonth?.key == "2025-10")

        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.importFiles([PhoneTest.vrBank([("05.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -7_000)])])
        let store = DashboardStore(phone: phone)
        await store.reload()
        let page = try #require(store.accountsPage())
        #expect(page.accounts.months["2025-10"] != nil && store.currentMonth?.key == "2025-10")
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

    @Test func theCategoryTotalAddsTheSampleMonths() async throws {
        let phone = try await PhoneSample.backend(empty: false, storage: PhoneTest.storage()).backend
        let store = DashboardStore(phone: phone)
        await store.reload(language: .english)
        let dashboard = try #require(store.dashboard)
        let months = dashboard.selectableMonths
        #expect(months.count > 1)
        let total = months.reduce(0.0) { total, month in
            let row = store.rows(side: .expenses, scope: .month(month.key))
                .first { $0.category.name == "Groceries" }
            return total + (row?.total ?? 0)
        }
        let page = try #require(store.categoryPage("Groceries", side: .expenses, month: months.last?.key,
                                                   allMonths: true, language: .english))
        #expect(page.amount == Money.totalOrCents(total, language: .english))
        #expect(page.average != nil && page.monthName == "All months")
    }

    @Test func anEmptyMonthAddsNothingToTheCategoryTotal() async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        _ = try await phone.importFiles([PhoneTest.vrBank([
            ("05.08.2025", "NIMBO Supermarkt GmbH", "NIMBO", -1_000),
            ("05.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -2_000),
        ])])
        let store = DashboardStore(phone: phone)
        await store.reload(language: .english)
        #expect(store.categoryAmount("Groceries", side: .expenses, month: "2025-09") == 0)
        let page = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-10",
                                                   allMonths: true, language: .english))
        #expect(page.amount == "€30")
    }

    @Test func theMonthScreensRoutesNeverFallThroughToAList() {
        let routes: [DashboardRoute] = [.allPayments(month: "2025-10"), .dayPage("2025-10-05"),
                                        .monthCategories(month: "2025-10", side: .income),
                                        .categoryPage("Groceries", side: .expenses, month: "2025-10", id: "groceries")]
        #expect(routes.map(\.monthScreenPage) == [.allPayments, .day("2025-10-05"), .categories, .category])
        for route in routes {
            #expect(route.month == "2025-10", "each carries its month")
            #expect(!route.isCategoryList)
            #expect(route.name == nil && !route.cash && route.monthPage == nil)
        }
        #expect(routes[3].category == "Groceries" && routes[3].categoryID == "groceries")
        #expect(DashboardRoute.categoryPage("Groceries", side: .expenses, month: nil, id: nil).monthScreenPage == .category)
        #expect(routes[2].side == .income && routes[2] != .monthCategories(month: "2025-10", side: .expenses))
        #expect(DashboardRoute(category: "Groceries", side: .expenses, month: "2025-10").isCategoryList)
        #expect(Set(routes).count == 4 && routes[1] != .dayPage("2025-10-06"))
    }

    @Test func theDaysAndAccountsWords() {
        #expect(MonthPagesWording.weekday("2025-10-09", language: .english) == "Thursday")
        #expect(MonthPagesWording.weekday("2025-10-09", language: .german) == "Donnerstag")
        let heading = MonthPagesWording.dayHeading("2025-10-09", language: .english)
        #expect(heading.contains("Thursday") && heading.contains("October") && heading.contains("9") && !heading.contains("2025"))
        let german = MonthPagesWording.date("2025-10-09", language: .german)
        #expect(german.contains("Oktober") && german.contains("2025") && !german.contains("Donnerstag"))
        #expect(MonthPagesWording.date("2025-13-40") == "2025-13-40", "no day: the text as it is")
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
        let store = DashboardStore(phone: phone, widgetPublisher: WidgetSnapshotPublisher(store: files, gate: WidgetGate(allowsAmounts: true), reloadTimelines: {}))
        await store.reload(language: .english)
        _ = try await store.setPayback(from: "back", to: "trip", amount: 400)

        #expect(store.subtractPaybacks)
        let on = store.monthRoot(language: .english)
        try sameAsToday(on, store)
        #expect(on.statement?.income == "+€2,000" && on.statement?.expenses == "−€850" && on.statement?.result == "+€1,150")
        #expect(page(store, "2025-10", .expenses).section.rows.map(\.amount) == ["€600", "€250"])
        // The €400 back is linked on both sides of October: each side's page has the note.
        #expect(store.paybackNote(side: .expenses, scope: .current) == store.paybackNote(side: .income, scope: .current))
        #expect(paybacks(store, "2025-10") == ["excluding €400 paid back", "excluding €400 paid back"])
        #expect(page(store, "2025-10", .income).payback?.side == .income)
        let widgetOn = try #require(files.load())
        #expect(widgetOn.income == 2_000 && widgetOn.expense == 850 && widgetOn.result == 1_150)

        await store.setSubtractPaybacks(false)
        let off = store.monthRoot(language: .english)
        try sameAsToday(off, store)
        #expect(off.statement?.income == "+€2,400" && off.statement?.expenses == "−€1,250" && off.statement?.result == "+€1,150")
        #expect(page(store, "2025-10", .expenses).section.rows.map(\.amount) == ["€1,000", "€250"])
        #expect(paybacks(store, "2025-10") == ["including €400 paid back", "including €400 paid back"])
        let widgetOff = try #require(files.load())
        #expect(widgetOff.income == 2_400 && widgetOff.expense == 1_250 && widgetOff.result == 1_150)
    }

    /// Paid back across two months: each month's note is on its own side only, in English and in German, in whole
    /// euros where they say more than €0.
    @Test func paybackNotesNameTheirSideAcrossMonths() async throws {
        let (_, store) = try await T.store([
            T.payment("trip", "2025-09-30", "-120.00", category: "groceries", name: "Fiktiv Reise"),
            T.payment("pay", "2025-10-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("back", "2025-10-03", "50.00", category: "salary", name: "Fiktiv Freundin"),
        ])
        _ = try await store.setPayback(from: "back", to: "trip", amount: 50)
        #expect(paybacks(store, "2025-09") == ["excluding €50 paid back"])
        #expect(paybacks(store, "2025-09", .german) == ["ohne 50\u{a0}€ Rückzahlungen"])
        #expect(store.monthCategories(month: "2025-09", side: .expenses).payback?.side == .expenses)
        #expect(paybacks(store, "2025-10") == ["excluding €50 paid back"])
        #expect(paybacks(store, "2025-10", .german) == ["ohne 50\u{a0}€ Rückzahlungen"])
        #expect(store.monthCategories(month: "2025-10", side: .income).payback?.side == .income)
        // Less than half a euro keeps its cents; including when paid-back money is not taken off.
        #expect(MonthRoot.paybackLine(PaybackNote(linked: 0.4, subtracted: true), language: .english)
                    == "excluding €0.40 paid back")
        #expect(MonthRoot.paybackLine(PaybackNote(linked: 64.4, subtracted: false), language: .german)
                    == "mit 64\u{a0}€ Rückzahlungen")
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
        let october = page(store, "2025-10", .expenses)
        #expect(october.notCounted.map(\.category.name) == ["Savings & investing", "Own transfers"])
        #expect(october.foreignCurrency?.sums.map(\.code) == ["USD"])
        let groceries = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-10",
                                                        allMonths: true, language: .english))
        #expect(groceries.amount == "€90", "own transfers, savings and foreign currency are outside the total")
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
        #expect(root.key == world.dashboard.dashboard?.barMonths.last?.key && root.chosen == root.key)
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
        #expect(root.cards.map(\.amount) == [statement.incomeAmount, statement.expensesAmount])
        if !statement.withCents {
            #expect(root.cards.map(\.amount) == [Money.total(result.income, language: language),
                                                  Money.total(result.expense, language: language)])
        }
        for side in DashboardSide.allCases {
            let today = store.rows(side: side, scope: .month(key))
            let section = page(store, key, side).section
            let rows = section.rows.filter { $0.kind != .cash }
            #expect(rows.map(\.id) == today.map { .category($0.category.name) })
            #expect(rows.map(\.amount) == today.map { Money.total($0.total, language: language) })
        }
        #expect(page(store, key, .expenses).notCounted.map(\.amount) == store.notCounted(month: key).map(\.amount))
        #expect(page(store, key, .expenses).foreignCurrency == store.foreignCurrency(month: key))
    }

    private func page(_ store: DashboardStore, _ key: String, _ side: DashboardSide) -> MonthCategories {
        store.monthCategories(month: key, side: side, language: .english)
    }

    /// Each side's paid-back note of a month, expenses first.
    private func paybacks(_ store: DashboardStore, _ key: String, _ language: AppLanguage = .english) -> [String] {
        DashboardSide.allCases.compactMap { store.monthCategories(month: key, side: $0, language: language).payback?.text }
    }

    private final class Clock {
        var day: String
        init(_ day: String) { self.day = day }
        var now: Date { ReceiptDay.date(day)! }
    }
}

extension MonthRootTests {
    @Test func anAmountUnderOneEuroShowsItsCents() {
        #expect(Money.totalOrCents(0.12, language: .english) == "€0.12")
        #expect(Money.totalOrCents(0.12, language: .german) == "0,12\u{a0}€")
        #expect(Money.totalOrCents(0.6, language: .english) == "€0.60", "never rounded up to €1")
        #expect(Money.totalOrCents(1, language: .english) == "€1")
        #expect(Money.totalOrCents(130.4, language: .english) == "€130")
        #expect(Money.totalOrCents(0, language: .english) == "€0")
        #expect(Money.totalOrCents(0.004, language: .english) == "€0", "under half a cent is nothing")
    }
}
