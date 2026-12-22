import Foundation
import Testing
@testable import Aresium

/// History (`YearFigures`, `DashboardStore.historyPage`): one set of months per year (counted, with totals, the running
/// one included), the side's total and each category's added up over exactly those months in whole cents, the average
/// by the engine's rule over the year's finished months, the shares of the year's total, the paid-back note of the
/// year, the graph of the year's months and where its rows lead.
@MainActor
@Suite(.serialized)
struct HistoryPageTests {
    private typealias T = NumbersTest

    // MARK: - the year's months and totals

    @Test func aYearsTotalsAddUpItsMonthsInWholeCents() {
        let dashboard = Self.dashboard([
            "2025-01": Self.data(expense: 800.10, ["Rent": 800, "Groceries": 0.10]),
            "2025-02": Self.data(expense: 800.20, ["Rent": 800, "Groceries": 0.20]),
            "2025-03": Self.data(expense: 800.30, ["Rent": 800, "Groceries": 0.30]),
        ])
        let year = YearFigures(dashboard, year: 2025, side: .expenses)
        #expect(year.months == ["2025-01", "2025-02", "2025-03"] && year.running == nil)
        #expect(year.totalCents == 240_060, "no binary rest: 0.10 + 0.20 + 0.30 is 60 cents")
        #expect(year.rows == [YearFigures.Row(name: "Rent", cents: 240_000), YearFigures.Row(name: "Groceries", cents: 60)])
    }

    @Test func onlyTheYearsCountedMonthsWithTotalsCount() {
        // 2024 has two months; in 2025 February is left out, March has no totals (a gap) and April still runs.
        let months = [T.month("2024-11"), T.month("2024-12"), T.month("2025-01"), T.month("2025-02", leftOut: true),
                      T.month("2025-03"), T.month("2025-04", partial: true)]
        let dashboard = Self.dashboard([
            "2024-11": Self.data(expense: 100, ["Groceries": 100]),
            "2024-12": Self.data(expense: 200, ["Groceries": 200]),
            "2025-01": Self.data(expense: 50, ["Groceries": 50]),
            "2025-02": Self.data(expense: 999, ["Groceries": 999]),
            "2025-04": Self.data(expense: 10, ["Groceries": 10]),
        ], months: months)
        let year = YearFigures(dashboard, year: 2025, side: .expenses)
        #expect(year.months == ["2025-01", "2025-04"])
        #expect(year.running == "2025-04", "the running month counts, marked as running")
        #expect(year.totalCents == 6_000 && year.rows == [YearFigures.Row(name: "Groceries", cents: 6_000)])
        let before = YearFigures(dashboard, year: 2024, side: .expenses)
        #expect(before.months == ["2024-11", "2024-12"] && before.running == nil && before.totalCents == 30_000)
        #expect(YearFigures.years(dashboard) == [2025, 2024])
        // A year without such a month has none, and no money.
        let none = YearFigures(dashboard, year: 2023, side: .expenses)
        #expect(none.months.isEmpty && none.totalCents == 0 && none.rows.isEmpty)
    }

    @Test func aMonthTheEngineDoesNotCountIsLeftOutOfTheYear() {
        // The engine lists March but does not count it (`barMonthKeys`): it adds nothing to the year.
        let months = [T.month("2025-01"), T.month("2025-02"), T.month("2025-03")]
        let dashboard = Self.dashboard([
            "2025-01": Self.data(expense: 10, ["Groceries": 10]),
            "2025-02": Self.data(expense: 20, ["Groceries": 20]),
            "2025-03": Self.data(expense: 40, ["Groceries": 40]),
        ], months: months, counted: ["2025-01", "2025-02"])
        let year = YearFigures(dashboard, year: 2025, side: .expenses)
        #expect(year.months == ["2025-01", "2025-02"] && year.totalCents == 3_000)
    }

    @Test func incomeCountsTheIncomeSourcesAndTheOnceCountedIncome() {
        let dashboard = Self.dashboard([
            "2025-01": Self.data(expense: 300, income: 1_000, ["Groceries": 300], buckets: ["Salary": 1_000]),
            "2025-02": Self.data(expense: 300, income: 1_250, ["Groceries": 300],
                                 buckets: ["Salary": 1_000, "Gifts": 250]),
        ])
        let year = YearFigures(dashboard, year: 2025, side: .income)
        #expect(year.totalCents == 225_000)
        #expect(year.rows == [YearFigures.Row(name: "Salary", cents: 200_000), YearFigures.Row(name: "Gifts", cents: 25_000)])
    }

    @Test func rowsAreLargestFirstEqualOnesKeepTheirOrderAndZeroOrUnlistedOnesGo() {
        // A payment in two categories counts in both (the side's total counts it once); a refund can bring a category to
        // exactly 0; a name the side's list does not have (a transfer) is not one of its rows.
        let dashboard = Self.dashboard([
            "2025-01": Self.data(expense: 100, ["Hobbies": 40, "Groceries": 40, "Rent": 20, "Transfer": 500]),
            "2025-02": Self.data(expense: 30, ["Rent": -20, "Groceries": 30, "Hobbies": 30]),
        ])
        let year = YearFigures(dashboard, year: 2025, side: .expenses)
        #expect(year.rows.map(\.name) == ["Hobbies", "Groceries"], "Hobbies came first in January")
        #expect(year.rows.map(\.cents) == [7_000, 7_000])
        #expect(year.totalCents == 13_000)
    }

    @Test func theYearShownIsTheOneAskedForWhileItHasMonths() {
        #expect(DashboardStore.historyYear(nil, in: [2025, 2024]) == 2025)
        #expect(DashboardStore.historyYear(2024, in: [2025, 2024]) == 2024)
        #expect(DashboardStore.historyYear(2023, in: [2025, 2024]) == 2025, "a year with no months any more: the newest")
        #expect(DashboardStore.historyYear(2025, in: []) == nil)
    }

    // MARK: - the average

    @Test func theAverageCountsTheYearsFinishedMonthsTheEngineCounts() throws {
        let months = [T.month("2024-12"), T.month("2025-01"), T.month("2025-02"), T.month("2025-03"),
                      T.month("2025-04", partial: true)]
        let dashboard = Self.dashboard([
            "2024-12": Self.data(expense: 900, ["Groceries": 900]),
            "2025-01": Self.data(expense: 100, ["Groceries": 100]),
            "2025-02": Self.data(expense: 150.01, ["Groceries": 150.01]),
            "2025-03": Self.data(expense: 0, income: 500),
            "2025-04": Self.data(expense: 999, ["Groceries": 999]),
        ])
        // The engine counted December to March; March had no spending and counts as 0.
        let base = MonthlyAverage(cents: 28_750, count: 4, first: "2024-12", last: "2025-03")
        let year = YearFigures(dashboard, year: 2025, side: .expenses)
        let average = try #require(year.average(base, in: dashboard))
        #expect(average.count == 3 && average.first == "2025-01" && average.last == "2025-03")
        #expect(average.cents == 8_334, "(100 + 150.01 + 0) / 3, half a cent away from zero")
        #expect(year.months == ["2025-01", "2025-02", "2025-03", "2025-04"] && year.totalCents == 124_901)
        // The year before has one such month: no average.
        #expect(YearFigures(dashboard, year: 2024, side: .expenses).average(base, in: dashboard) == nil)
        // No engine average, or one whose months are not all there any more: none.
        #expect(year.average(nil, in: dashboard) == nil)
        let gone = MonthlyAverage(cents: 1, count: 5, first: "2024-11", last: "2025-03")
        #expect(year.average(gone, in: dashboard) == nil)
    }

    @Test func theRunningMonthIsNeverInTheAverage() throws {
        let months = [T.month("2025-01"), T.month("2025-02", partial: true)]
        let dashboard = Self.dashboard([
            "2025-01": Self.data(expense: 100, ["Groceries": 100]),
            "2025-02": Self.data(expense: 50, ["Groceries": 50]),
        ], months: months)
        let base = MonthlyAverage(cents: 10_000, count: 1, first: "2025-01", last: "2025-01")
        let year = YearFigures(dashboard, year: 2025, side: .expenses)
        #expect(year.totalCents == 15_000, "the running month counts in the total")
        #expect(year.average(base, in: dashboard) == nil, "one finished month is not an average")
    }

    // MARK: - the words

    @Test func thePeriodIsTheYearOrAllYears() {
        #expect(HistoryPage.period(.year(2026), language: .english) == "2026")
        #expect(HistoryPage.period(.year(2026), language: .german) == "2026")
        #expect(HistoryPage.period(.all, language: .english) == "All years")
        #expect(HistoryPage.period(.all, language: .german) == "Alle Jahre")
        #expect(HistoryPage.caption(.expenses, language: .german) == "ausgegeben")
        #expect(HistoryPage.caption(.income, language: .english) == "received")
    }

    // MARK: - the store's page

    @Test func theNewestYearOnTheExpensesSide() async throws {
        let (_, store) = try await T.store(Self.twoYears(), today: "2025-03-20")
        let page = store.historyPage(side: .expenses, year: nil, language: .english)
        #expect(page.years == [2025, 2024] && page.year == 2025 && page.lastMonth == "2025-03")
        #expect(page.period == "2025" && page.shown == .year(2025))
        // January 80.10, February 60.20 and the running March 10.
        #expect(page.total == "€150" && page.caption == "spent")
        let base = try #require(store.monthlyAverage(side: .expenses))
        #expect(base.eligible(in: try #require(store.dashboard).barMonths)?.map(\.key).contains("2025-03") == false)
        #expect(page.average == "Ø\u{a0}€70" && page.averageAmount == "€70", "(80.10 + 60.20) / 2")
        // The graph: the year's months by their place among every month, the newest finished one marked.
        #expect(page.graph.points.map { store.monthKey(atChartIndex: $0.index) } == ["2025-01", "2025-02", "2025-03"])
        #expect(page.graph.points.map { ($0.value * 100).rounded() } == [8_010, 6_020, 1_000])
        #expect(page.graph.points.map(\.running) == [false, false, true])
        #expect(page.graph.chosen == store.chartIndex(ofMonth: "2025-02"))
        // The rows: each category's year with its share of the year's total; a tap opens it on the year's last month.
        let rows = page.section.rows
        #expect(rows.map(\.name) == ["Groceries", "Hobbies"])
        #expect(rows.map(\.amount) == ["€120", "€30"] && rows.map(\.share) == ["80%", "20%"])
        #expect(rows.map(\.route) == [store.categoryRoute("Groceries", side: .expenses, month: "2025-03", period: page.shown),
                                      store.categoryRoute("Hobbies", side: .expenses, month: "2025-03", period: page.shown)])
        #expect(page.shown != nil && rows.first?.route.period == page.shown, "the page counts History's period")
        #expect(rows.first?.route.monthScreenPage == .category && rows.first?.route.month == "2025-03")
        #expect(page.section.note == nil && page.section.empty == nil && page.payback == nil)
    }

    @Test func anOlderYearHasItsOwnMonthsAverageAndLastMonth() async throws {
        let (_, store) = try await T.store(Self.twoYears(), today: "2025-03-20")
        let page = store.historyPage(side: .expenses, year: 2024, language: .german)
        #expect(page.year == 2024 && page.period == "2024" && page.lastMonth == "2024-12")
        #expect(page.total == "300\u{a0}€" && page.caption == "ausgegeben")
        #expect(page.average == "Ø\u{a0}150\u{a0}€")
        #expect(page.fixed == nil, "what runs now a month is not part of an older year")
        #expect(page.section.rows.map(\.route.month) == ["2024-12"])
        #expect(page.graph.points.map { store.monthKey(atChartIndex: $0.index) } == ["2024-11", "2024-12"])
        #expect(page.graph.chosen == store.chartIndex(ofMonth: "2024-12"))
        // A year that has no months any more shows the newest.
        #expect(store.historyPage(side: .expenses, year: 2019).year == 2025)
    }

    /// A tap on a month without a point: each page shows that month where it can, and never the month beside it.
    @Test func aMonthWithoutAPointOpensOnlyWhereItCanShow() async throws {
        // February is left out with money of its own, March has none, May is left out without any.
        let months = [T.month("2025-01"), T.month("2025-02", leftOut: true), T.month("2025-03"), T.month("2025-04"),
                      T.month("2025-05", leftOut: true), T.month("2025-06")]
        let store = DashboardStore(sample: Self.dashboard([
            "2025-01": Self.data(expense: 50, ["Groceries": 50]),
            "2025-02": Self.data(expense: 999, ["Groceries": 999]),
            "2025-04": Self.data(expense: 10, ["Groceries": 10]),
            "2025-06": Self.data(expense: 20, ["Groceries": 20]),
        ], months: months))
        await store.reload()
        let history = store.historyPage(side: .expenses, year: 2025, language: .english)
        #expect(history.graph.points.map(\.index) == [0, 3, 5])
        let routes = (0..<7).map { store.historyMonth(history, atChartIndex: $0) }
        #expect(routes == [.monthCategories(month: "2025-01", side: .expenses), nil, nil,
                           .monthCategories(month: "2025-04", side: .expenses), nil,
                           .monthCategories(month: "2025-06", side: .expenses), nil], "only the months History counts")
        // A category's page lists February (left out, with money) and March, and chooses them; May it does not list.
        let category = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-04", language: .english))
        let taps = try months.indices.map { index in
            store.categoryMonthTap(category, month: try #require(store.monthKey(atChartIndex: index)), from: nil)
        }
        #expect(taps == [.choose("2025-01"), .choose("2025-02"), .choose("2025-03"), .choose("2025-04"), nil,
                         .choose("2025-06")])
        let february = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-02", language: .english))
        #expect(february.month == "2025-02" && february.graph.chosen == nil)
    }

    // MARK: - every year

    @Test func allYearsAddUpEveryYearsMonths() {
        let months = [T.month("2024-11"), T.month("2024-12"), T.month("2025-01"), T.month("2025-02", leftOut: true),
                      T.month("2025-03"), T.month("2025-04", partial: true)]
        let dashboard = Self.dashboard([
            "2024-11": Self.data(expense: 100.10, ["Groceries": 100.10]),
            "2024-12": Self.data(expense: 200.20, ["Rent": 150, "Groceries": 50.20]),
            "2025-01": Self.data(expense: 50.30, ["Groceries": 50.30]),
            "2025-02": Self.data(expense: 999, ["Groceries": 999]),
            "2025-04": Self.data(expense: 10, ["Hobbies": 10]),
        ], months: months)
        let all = YearFigures(dashboard, period: .all, side: .expenses)
        let years = YearFigures.years(dashboard).map { YearFigures(dashboard, year: $0, side: .expenses) }
        #expect(all.months == years.reversed().flatMap(\.months), "every counted month with totals, oldest first")
        #expect(all.months == ["2024-11", "2024-12", "2025-01", "2025-04"] && all.running == "2025-04")
        #expect(all.totalCents == years.map(\.totalCents).reduce(0, +), "the sum of the years")
        #expect(all.totalCents == 36_060)
        for row in all.rows {
            let perYear = years.compactMap { $0.rows.first { $0.name == row.name }?.cents }.reduce(0, +)
            #expect(row.cents == perYear, "\(row.name): the sum of its years")
        }
        #expect(all.rows == [YearFigures.Row(name: "Groceries", cents: 20_060), YearFigures.Row(name: "Rent", cents: 15_000),
                             YearFigures.Row(name: "Hobbies", cents: 1_000)])
    }

    @Test func allYearsAverageIsTheEnginesOwn() throws {
        let months = [T.month("2024-12"), T.month("2025-01"), T.month("2025-02"), T.month("2025-03", partial: true)]
        let dashboard = Self.dashboard([
            "2024-12": Self.data(expense: 900, ["Groceries": 900]),
            "2025-01": Self.data(expense: 100, ["Groceries": 100]),
            "2025-02": Self.data(expense: 150, ["Groceries": 150]),
            "2025-03": Self.data(expense: 999, ["Groceries": 999]),
        ], months: months)
        let base = MonthlyAverage(cents: 38_333, count: 3, first: "2024-12", last: "2025-02")
        let all = YearFigures(dashboard, period: .all, side: .expenses)
        let engine = try #require(all.average(base, in: dashboard))
        #expect(engine.cents == base.cents && engine.count == base.count && engine.first == base.first
                && engine.last == base.last)
        #expect(all.average(nil, in: dashboard) == nil)
        #expect(all.average(MonthlyAverage(cents: 100, count: 1, first: "2025-02", last: "2025-02"), in: dashboard) == nil,
                "one month is not an average")
        let gone = MonthlyAverage(cents: 1, count: 5, first: "2024-08", last: "2025-02")
        #expect(all.average(gone, in: dashboard) == nil, "its months are not all there any more")
        // A year keeps its own average over its own finished months.
        let year = try #require(YearFigures(dashboard, year: 2025, side: .expenses).average(base, in: dashboard))
        #expect(year.cents == 12_500 && year.count == 2)
    }

    @Test func theStoresAllYearsPage() async throws {
        var payments = Self.twoYears()
        payments.append(T.payment("trip", "2024-12-10", "-300.00", category: "groceries", name: "Fiktiv Reise"))
        payments.append(T.payment("back", "2024-12-20", "64.00", category: "salary", name: "Fiktiv Freundin"))
        let (_, store) = try await T.store(payments, today: "2025-03-20")
        _ = try await store.setPayback(from: "back", to: "trip", amount: 64)
        let page = store.historyPage(side: .expenses, period: .all, language: .english)
        let years = [2025, 2024].map { store.historyPage(side: .expenses, year: $0, language: .english) }
        #expect(page.shown == .all && page.year == nil && page.period == "All years")
        #expect(page.periods == [.year(2025), .year(2024), .all])
        // 2024: 100 + 200 + 300 - 64 paid back; 2025: 80.10 + 60.20 + 10.
        #expect(years.map(\.total) == ["€150", "€536"] && page.total == "€686")
        // The engine's average over the finished months, November to February (March still runs), counted by hand:
        // 100 + (200 + 300 - 64) + (50.10 + 30) + 60.20 = 676.30 over 4 months, €169.08.
        let base = try #require(store.monthlyAverage(side: .expenses))
        #expect(base.count == 4 && base.first == "2024-11" && base.last == "2025-02")
        #expect((16_907...16_908).contains(base.cents))
        #expect(page.average == "Ø\u{a0}€169" && page.averageAmount == "€169")
        #expect(page.payback == "excluding €64 paid back" && page.lastMonth == "2025-03")
        let keys = page.graph.points.map { store.monthKey(atChartIndex: $0.index) }
        #expect(keys == ["2024-11", "2024-12", "2025-01", "2025-02", "2025-03"])
        let november = try #require(store.chartIndex(ofMonth: "2024-11"))
        let january = try #require(store.chartIndex(ofMonth: "2025-01"))
        #expect(page.graph.labels == [november: "2024", january: "2025"])
        #expect(page.section.rows.allSatisfy { $0.route.month == "2025-03" }, "a category opens on the newest month")
        let fixed = AverageLine.fixedCents(store.fixedCosts(side: .expenses))
        #expect(page.fixedAmount == fixed.map { Money.total(Double($0) / 100, language: .english) })
        // A year still has its own figures, and no year labels on its graph.
        #expect(years[1].period == "2024" && years[1].graph.labels == nil && years[1].fixedAmount == nil)
    }

    @Test func allYearsWithOneYearIsThatYear() {
        #expect(DashboardStore.historyPeriod(.all, in: [2025, 2024]) == .all)
        #expect(DashboardStore.historyPeriod(.all, in: [2025]) == .year(2025))
        #expect(DashboardStore.historyPeriod(.year(2019), in: [2025, 2024]) == .year(2025))
        #expect(DashboardStore.historyPeriod(nil, in: [2025, 2024]) == .year(2025))
        #expect(DashboardStore.historyPeriod(.all, in: []) == nil)
        #expect(DashboardStore.yearLabels([(0, "2023-12"), (1, "2024-01"), (2, "2024-02"), (3, nil), (4, "2025-01")])
                == [0: "2023", 1: "2024", 4: "2025"])
    }

    @Test func theIncomeSideCountsTheIncomeSources() async throws {
        let (_, store) = try await T.store(Self.twoYears(), today: "2025-03-20")
        let page = store.historyPage(side: .income, year: nil, language: .english)
        #expect(page.total == "€3,000" && page.caption == "received")
        #expect(page.average == "Ø\u{a0}€1,000")
        #expect(page.section.rows.map(\.amount) == ["€3,000"] && page.section.rows.map(\.share) == ["100%"])
        #expect(page.section.rows.allSatisfy { $0.route.side == .income })
        #expect(page.graph.points.map(\.value) == [1_000, 1_000, 1_000])
        let fixed = AverageLine.fixedCents(store.fixedCosts(side: .income))
        #expect(page.fixed == fixed.map { FixedCostWords.fixedPart($0, side: .income, language: .english) })
    }

    @Test func thePaidBackNoteIsTheYearsOwn() async throws {
        var payments = Self.twoYears()
        payments.append(T.payment("trip", "2024-12-10", "-300.00", category: "groceries", name: "Fiktiv Reise"))
        payments.append(T.payment("back", "2024-12-20", "64.00", category: "salary", name: "Fiktiv Freundin"))
        let (_, store) = try await T.store(payments, today: "2025-03-20")
        _ = try await store.setPayback(from: "back", to: "trip", amount: 64)
        #expect(store.historyPage(side: .expenses, year: 2024, language: .english).payback == "excluding €64 paid back")
        #expect(store.historyPage(side: .expenses, year: 2025, language: .english).payback == nil)
        #expect(store.historyPage(side: .expenses, year: 2024, language: .german).payback == "ohne 64\u{a0}€ Rückzahlungen")
    }

    @Test func noDashboardNoMonths() async throws {
        let (_, store) = try await T.store([], today: "2025-03-20")
        let page = store.historyPage(side: .expenses, year: nil, language: .english)
        #expect(page.year == nil && page.total == nil && page.period.isEmpty && page.average == nil)
        #expect(page.graph.points.isEmpty && page.section.rows.isEmpty)
    }

    /// Every import left out, a cash entry kept: no year to show, but the line that there is nothing and Cash, to its
    /// page over every month.
    @Test func withoutACountedYearTheLineAndCashStay() async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.importFiles([PhoneTest.vrBank([("03.09.2025", "Fictional books", "Books", -1234)])])
        for file in try await phone.export().imports { try await phone.setImportLeftOut(file.id, to: true) }
        _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 4.03, date: "2025-09-04",
                                                       what: "Fictional books"))
        let store = DashboardStore(phone: phone)
        await store.reload()
        #expect(store.hasCash)
        let page = store.historyPage(side: .expenses, year: nil, language: .english)
        #expect(page.year == nil && page.years.isEmpty && page.total == nil && page.graph.points.isEmpty)
        #expect(page.section.empty == "No spending recorded.")
        #expect(page.section.rows.map(\.kind) == [.cash])
        #expect(page.section.rows.first?.route == store.cashRoute(.overview))
        #expect(page.section.rows.first?.detail
                    == CashRowWording.line(unaccounted: store.cashUnaccounted(.overview), language: .english))
        let income = store.historyPage(side: .income, year: nil, language: .english)
        #expect(income.section.rows.isEmpty && income.section.empty == "No income recorded.")
        #expect(store.historyPage(side: .expenses, year: nil, language: .german).section.empty == "Keine Ausgaben erfasst.")
    }

    /// The Cash row opens the Cash page over every month, so its line counts every month's cash without receipts, in
    /// whichever year History shows.
    @Test func theCashRowCountsEveryMonthAsItsPageDoes() async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.importFiles([PhoneTest.vrBank([
            ("02.12.2024", "Geldautomat Fiktivbank", "Bargeldauszahlung", -10_000),
            ("05.12.2024", "Fictional books", "Books", -2_000),
            ("02.09.2025", "Geldautomat Fiktivbank", "Bargeldauszahlung", -5_000),
            ("05.09.2025", "Fictional books", "Books", -1_234),
        ])])
        let store = DashboardStore(phone: phone)
        await store.reload()
        #expect(store.cashUnaccounted(.overview) == 150)
        for year in [2025, 2024] {
            let page = store.historyPage(side: .expenses, year: year, language: .english)
            #expect(page.year == year)
            let cash = try #require(page.section.rows.last)
            #expect(cash.kind == .cash && cash.route == store.cashRoute(.overview))
            #expect(cash.detail == "€150.00 without receipts", "every month's, as the page it opens")
        }
    }

    @Test func allYearsCountsTheRegularIncomeAndTheFixedCosts() async throws {
        var payments = Self.twoYears()
        for (id, day) in [("r11", "2024-11-02"), ("r12", "2024-12-02"), ("r1", "2025-01-02"), ("r2", "2025-02-02"),
                          ("r3", "2025-03-02")] {
            payments.append(T.payment(id, day, "-800.00", category: "groceries", name: "Fiktiv Vermieter"))
        }
        let (_, store) = try await T.store(payments, today: "2025-03-20")
        let income = store.historyPage(side: .income, period: .all, language: .english)
        // Five salaries of €1,000 (November 2024 to March 2025).
        #expect(income.shown == .all && income.total == "€5,000" && income.caption == "received")
        #expect(income.section.rows.map(\.amount) == ["€5,000"] && income.section.rows.map(\.share) == ["100%"])
        // Counted by hand, not by the store's own list: the salary every month, the rent every month.
        #expect(income.fixedAmount == "€1,000")
        #expect(store.historyPage(side: .expenses, period: .all, language: .english).fixedAmount == "€800")
    }

    @Test func moneyPaidBackInTheNextYearCountsOnceOverAllYears() async throws {
        var payments = Self.twoYears()
        payments.append(T.payment("trip", "2024-12-10", "-300.00", category: "groceries", name: "Fiktiv Reise"))
        payments.append(T.payment("back", "2025-01-20", "64.00", category: "salary", name: "Fiktiv Freundin"))
        let (_, store) = try await T.store(payments, today: "2025-03-20")
        _ = try await store.setPayback(from: "back", to: "trip", amount: 64)
        let page = store.historyPage(side: .expenses, period: .all, language: .english)
        // 100 + 200 + 300 + 50.10 + 30 + 60.20 + 10, less the 64 paid back once, whichever year holds it.
        #expect(page.total == "€686" && page.payback == "excluding €64 paid back")
        // The 64 comes off the trip it pays back, in December 2024: that year carries the note and is the less for it
        // (100 + 200 + 300 - 64); 2025 has no note and its whole spend (50.10 + 30 + 60.20 + 10).
        let years = [2025, 2024].map { store.historyPage(side: .expenses, year: $0, language: .english) }
        #expect(years[0].payback == nil && years[0].total == "€150")
        #expect(years[1].payback == "excluding €64 paid back" && years[1].total == "€536")
    }

    @Test func allYearsLabelsNeverTouch() {
        // December 2023 to December 2025: 2023's one month lies beside 2024's first; the newer year keeps its label.
        #expect(ChartAxis.spaced([0: "2023", 1: "2024", 13: "2025"], from: 0, to: 24, width: 300, label: { _ in 28 })
                == [1, 13])
        #expect(ChartAxis.spaced([0: "2023", 12: "2024", 24: "2025"], from: 0, to: 24, width: 300, label: { _ in 28 })
                == [0, 12, 24])
        // Seven years on a narrow chart: the shown labels keep their room, the newest among them.
        let many = Dictionary(uniqueKeysWithValues: (0..<7).map { ($0 * 12, String(2019 + $0)) })
        let shown = ChartAxis.spaced(many, from: 0, to: 72, width: 120, label: { _ in 28 }).sorted()
        let xs = shown.map { CGFloat($0) / 72 * 120 }
        #expect(shown == [0, 24, 48, 72] && zip(xs, xs.dropFirst()).allSatisfy { $1 - $0 >= 36 })
        // The page's own labels pass through unchanged where they fit.
        #expect(DashboardStore.yearLabels([(0, "2024-11"), (1, "2024-12"), (2, "2025-01")]) == [0: "2024", 2: "2025"])
    }

    // MARK: - made-up data

    /// Two years: November and December 2024, January to March 2025 (March runs on the 20th).
    private static func twoYears() -> [LedgerPayment] {
        [
            T.payment("g11", "2024-11-05", "-100.00", category: "groceries", name: "Fiktiv Markt"),
            T.payment("s11", "2024-11-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("g12", "2024-12-05", "-200.00", category: "groceries", name: "Fiktiv Markt"),
            T.payment("s12", "2024-12-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("g1", "2025-01-05", "-50.10", category: "groceries", name: "Fiktiv Markt"),
            T.payment("h1", "2025-01-06", "-30.00", category: "hobbies", name: "Fiktiv Verein"),
            T.payment("s1", "2025-01-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("g2", "2025-02-05", "-60.20", category: "groceries", name: "Fiktiv Markt"),
            T.payment("s2", "2025-02-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("g3", "2025-03-05", "-10.00", category: "groceries", name: "Fiktiv Markt"),
            T.payment("s3", "2025-03-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
        ]
    }

    private static let categories = [
        Category(name: "Rent", icon: "house", color: "#123456", kind: .spend),
        Category(name: "Groceries", icon: "cart", color: "#123456", kind: .spend),
        Category(name: "Hobbies", icon: "star", color: "#123456", kind: .spend),
        Category(name: "Salary", icon: "banknote", color: "#123456", kind: .income),
        Category(name: "Gifts", icon: "gift", color: "#123456", kind: .income),
    ]

    private static func data(expense: Double, income: Double = 0, _ rows: KeyValuePairs<String, Double> = [:],
                             buckets: KeyValuePairs<String, Double> = [:]) -> MonthData {
        MonthData(expense: expense, income: income, categories: rows.map { CategoryTotal(name: $0.key, total: $0.value) },
                  incomeBuckets: buckets.map { CategoryTotal(name: $0.key, total: $0.value) }, endBalance: nil,
                  dayExpense: [], dayExpenseRunning: [], dayIncome: [], dayBalance: [])
    }

    /// `months` nil: one finished month per key of `byMonth`. `counted` nil: every month the engine lists.
    private static func dashboard(_ byMonth: [String: MonthData], months: [Month]? = nil,
                                  counted: [String]? = nil) -> Dashboard {
        let months = months ?? byMonth.keys.sorted().map { NumbersTest.month($0) }
        return Dashboard(version: 2, months: months, categories: Array(categories.prefix(3)),
                         incomeBuckets: Array(categories.suffix(2)), transactions: [],
                         overview: Overview(expense: [], income: [], balance: [], barMonthKeys: counted),
                         total: Totals(expense: 0, income: 0, categories: [], incomeBuckets: []), byMonth: byMonth,
                         spend: [:], income: [:], pick: CategoryChoices(spend: [], income: []))
    }
}
