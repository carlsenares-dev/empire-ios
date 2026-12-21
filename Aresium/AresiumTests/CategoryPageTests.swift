import Foundation
import Testing
@testable import Aresium

/// A category's page (`DashboardStore.categoryPage`): the chosen month's money, the average by the engine's rule, the
/// month's payments and their list, the paid-back note of that month and category, the graph and the months to choose
/// from; and the routes that lead to it.
@MainActor
@Suite(.serialized)
struct CategoryPageTests {
    private typealias T = NumbersTest

    // MARK: the figures

    @Test func aFinishedMonthsFiguresAreTheStoresOwn() async throws {
        let (_, store) = try await T.store(AverageData.payments())
        let page = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-09", language: .english))
        #expect(page.name == "Groceries" && page.title == "Groceries" && page.side == .expenses)
        #expect(page.symbol == CategorySymbol.name(for: try #require(store.category("Groceries", side: .expenses)).icon))
        #expect(page.subtitle == "Expenses")
        #expect(page.month == "2025-09" && page.monthName == "September 2025")
        #expect(page.amount == "€130")
        #expect(page.amount == Money.total(store.categoryAmount("Groceries", side: .expenses, month: "2025-09"),
                                           language: .english))
        // June to September count (October runs): (100 + 150 + 120 + 130) / 4.
        #expect(page.average == "Ø\u{a0}€125" && page.averageSpoken == "Average €125")
        #expect(store.categoryAverage("Groceries", side: .expenses)?.cents == 12_500)
        #expect(page.payments == 1 && page.payments == store.transactions(category: "Groceries", month: "2025-09",
                                                                           side: .expenses).count)
        #expect(page.paymentsRoute == store.route(category: "Groceries", side: .expenses, scope: .month("2025-09")))
        #expect(page.paymentsRoute?.month == "2025-09" && page.paymentsRoute?.monthScreenPage == nil)
        #expect(page.payback == nil)
        // The months to choose from, newest first, each with the category's money in it.
        #expect(page.months.map(\.key) == ["2025-10", "2025-09", "2025-08", "2025-07", "2025-06"])
        #expect(page.months.map(\.name) == ["October so far", "September", "August", "July", "June"])
        #expect(page.months.map(\.result) == ["€40", "€130", "€120", "€150", "€100"])
        #expect(page.months.map(\.running) == [true, false, false, false, false])
        #expect(page.months[1].spoken == "September, €130")
        // The graph: the category's points over the months, the chosen month marked.
        #expect(page.graph.points.map(\.value) == store.categoryChart("Groceries", side: .expenses).map(\.value))
        #expect(page.graph.points.map(\.value) == [100, 150, 120, 130, 40])
        #expect(page.graph.chosen == store.chartIndex(ofMonth: "2025-09"))
        #expect(page.graph.grid == [100, 200] && page.graph.top == 250)
    }

    @Test func choosingAMonthChangesTheFigures() async throws {
        let (_, store) = try await T.store(AverageData.payments())
        let running = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-10", language: .english))
        #expect(running.amount == "€40" && running.monthName == "October so far")
        #expect(running.graph.chosen == store.chartIndex(ofMonth: "2025-10"))
        #expect(running.average == "Ø\u{a0}€125", "the average stays the category's")
        let july = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-07", language: .german))
        #expect(july.amount == "150\u{a0}€" && july.monthName == "Juli 2025" && july.average == "Ø\u{a0}125\u{a0}€")
        #expect(july.subtitle == "Ausgaben")
    }

    @Test func fromHistoryThePageCountsThePeriod() async throws {
        let (_, store) = try await T.store(AverageData.payments())
        // Groceries in the months History counts in 2025, June to the running October, added up by hand:
        // €100 + €150 + €120 + €130 + €40 = €540.
        let year = try #require(store.categoryPage("Groceries", side: .expenses, month: nil, period: .year(2025),
                                                   language: .english))
        #expect(year.amount == "€540" && year.monthName == "2025" && year.period == .year(2025))
        #expect(year.month == nil && year.graph.chosen == nil)
        #expect(year.payments == 0 && year.paymentsRoute == nil && year.payback == nil)
        // The average's months, June to September, all lie in 2025: (100 + 150 + 120 + 130) / 4.
        #expect(year.average == "Ø\u{a0}€125")
        // Every year, with one year only: that year, the same €540.
        let all = try #require(store.categoryPage("Groceries", side: .expenses, month: nil, period: .all,
                                                  language: .german))
        #expect(all.amount == "540\u{a0}€" && all.monthName == "2025" && all.average == "Ø\u{a0}125\u{a0}€")
        // A month chosen on the page: that month, as opened from a month's page.
        let july = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-07", period: .year(2025),
                                                   language: .english))
        #expect(july.amount == "€150" && july.monthName == "July 2025" && july.period == nil && july.month == "2025-07")
    }

    /// Two years, November 2024 to March 2025, every month finished; Hobbies only from January 2025 on.
    private static func twoYears() -> [LedgerPayment] {
        [
            NumbersTest.payment("p11", "2024-11-05", "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("g11", "2024-11-06", "-100.00", category: "groceries", name: "Fiktiv Markt"),
            NumbersTest.payment("p12", "2024-12-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("g12", "2024-12-03", "-200.00", category: "groceries", name: "Fiktiv Markt"),
            NumbersTest.payment("p1", "2025-01-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("g1", "2025-01-03", "-90.00", category: "groceries", name: "Fiktiv Markt"),
            NumbersTest.payment("h1", "2025-01-10", "-60.00", category: "hobbies", name: "Fiktiv Hobby"),
            NumbersTest.payment("p2", "2025-02-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("g2", "2025-02-03", "-120.00", category: "groceries", name: "Fiktiv Markt"),
            NumbersTest.payment("h2", "2025-02-12", "-30.00", category: "hobbies", name: "Fiktiv Hobby"),
            NumbersTest.payment("p3", "2025-03-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("g3", "2025-03-02", "-90.00", category: "groceries", name: "Fiktiv Markt"),
        ]
    }

    @Test func overAPeriodTheAverageCountsThePeriodsMonths() async throws {
        let (_, store) = try await T.store(Self.twoYears())
        // The expenses' average counts every month, November 2024 to March 2025.
        let side = try #require(store.monthlyAverage(side: .expenses))
        #expect(side.first == "2024-11" && side.last == "2025-03" && side.count == 5)
        // 2025: January to March, (60 + 30 + 0) / 3 = 30, beside the year's 60 + 30 + 0 = 90.
        let year = try #require(store.categoryPage("Hobbies", side: .expenses, month: nil, period: .year(2025),
                                                   language: .english))
        #expect(year.amount == "€90" && year.average == "Ø\u{a0}€30" && year.averageSpoken == "Average €30")
        // 2024: November and December, before Hobbies' first month with money (January 2025): no average.
        let before = try #require(store.categoryPage("Hobbies", side: .expenses, month: nil, period: .year(2024),
                                                     language: .english))
        #expect(before.amount == "€0" && before.average == nil && before.averageSpoken == nil)
        // Every year: the category's own average from its first month with money, (60 + 30 + 0) / 3 = 30, beside 90.
        let all = try #require(store.categoryPage("Hobbies", side: .expenses, month: nil, period: .all,
                                                  language: .english))
        #expect(all.amount == "€90" && all.average == "Ø\u{a0}€30" && all.averageSpoken == "Average €30")
        // Groceries: 2024 (100 + 200) / 2 = 150 beside 300; 2025 (90 + 120 + 90) / 3 = 100 beside 300.
        let groceries2024 = try #require(store.categoryPage("Groceries", side: .expenses, month: nil,
                                                            period: .year(2024), language: .english))
        #expect(groceries2024.amount == "€300" && groceries2024.average == "Ø\u{a0}€150")
        let groceries2025 = try #require(store.categoryPage("Groceries", side: .expenses, month: nil,
                                                            period: .year(2025), language: .german))
        #expect(groceries2025.amount == "300\u{a0}€" && groceries2025.average == "Ø\u{a0}100\u{a0}€")
    }

    @Test func onAMonthTheAverageIsTheCategorysOwn() async throws {
        let (_, store) = try await T.store(Self.twoYears())
        // From January, its first month with money: (60 + 30 + 0) / 3 = 30, whichever month is chosen, also with
        // History's year passed along.
        #expect(store.categoryAverage("Hobbies", side: .expenses)?.cents == 3_000)
        let february = try #require(store.categoryPage("Hobbies", side: .expenses, month: "2025-02", language: .english))
        #expect(february.amount == "€30" && february.average == "Ø\u{a0}€30" && february.period == nil)
        let january = try #require(store.categoryPage("Hobbies", side: .expenses, month: "2025-01", period: .year(2025),
                                                      language: .english))
        #expect(january.amount == "€60" && january.average == "Ø\u{a0}€30" && january.averageSpoken == "Average €30")
        let november = try #require(store.categoryPage("Groceries", side: .expenses, month: "2024-11",
                                                       language: .english))
        #expect(november.amount == "€100" && november.average == "Ø\u{a0}€120", "(100 + 200 + 90 + 120 + 90) / 5")
    }

    @Test func aMonthThatCannotBeChosenOpensTheMonthShown() async throws {
        let (_, store) = try await T.store(AverageData.payments())
        let shown = try #require(store.currentMonth?.key)
        #expect(store.categoryPage("Groceries", side: .expenses, month: nil)?.month == shown)
        #expect(store.categoryPage("Groceries", side: .expenses, month: "2024-01")?.month == shown)
        store.showCurrent(month: "2025-08")
        #expect(store.categoryPage("Groceries", side: .expenses, month: nil)?.month == "2025-08")
    }

    @Test func aMonthWithoutPaymentsInTheCategory() async throws {
        let (_, store) = try await T.store(AverageData.payments())
        let page = try #require(store.categoryPage("Hobbies", side: .expenses, month: "2025-09", language: .english))
        #expect(page.amount == "€0" && page.payments == 0 && page.paymentsRoute == nil)
        #expect(page.average == "Ø\u{a0}€20", "from July, its first month with money: August and September count at €0")
        #expect(page.months.map(\.result) == ["€0", "€0", "€0", "€60", "€0"])
    }

    @Test func noAverageWithFewerThanTwoFinishedMonths() async throws {
        let (_, store) = try await T.store(AverageData.payments().filter { ["g9", "p9", "g10", "p10"].contains($0.id) })
        let page = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-09", language: .english))
        #expect(store.categoryAverage("Groceries", side: .expenses) == nil)
        #expect(page.average == nil && page.amount == "€130" && page.payments == 1)
    }

    @Test func theIncomeSide() async throws {
        let (_, store) = try await T.store(AverageData.payments())
        let salary = try #require(store.rows(side: .income, scope: .month("2025-09")).first?.category.name)
        let page = try #require(store.categoryPage(salary, side: .income, month: "2025-09", language: .english))
        #expect(page.subtitle == "Income" && page.amount == "€1,000", "no sign on either side")
        #expect(page.average == "Ø\u{a0}€1,000")
        #expect(page.paymentsRoute?.side == .income)
        #expect(CategoryPage.subtitle(.income, language: .german) == "Einnahmen")
    }

    @Test func aCategoryThatIsNotThereHasNoPage() async throws {
        let (_, store) = try await T.store(AverageData.payments())
        #expect(store.categoryPage("Fictional nothing", side: .expenses, month: "2025-09") == nil)
        #expect(store.categoryPage("Groceries", side: .income, month: "2025-09") == nil, "not an income source")
    }

    @Test func thePaymentsLinksWords() {
        #expect(CategoryPage.paymentsLink(1, language: .english) == "1 payment")
        #expect(CategoryPage.paymentsLink(9, language: .english) == "9 payments")
        #expect(CategoryPage.paymentsLink(1, language: .german) == "1 Buchung")
        #expect(CategoryPage.paymentsLink(9, language: .german) == "9 Buchungen")
    }

    // MARK: paid back

    /// The note is the chosen month's and the category's: none on another category or another month.
    @Test func thePaidBackNoteIsTheMonthsAndTheCategorys() async throws {
        let (_, store) = try await T.store([
            T.payment("pay8", "2025-08-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("trip", "2025-09-04", "-300.00", category: "groceries", name: "Fiktiv Reise"),
            T.payment("club", "2025-09-05", "-100.00", category: "hobbies", name: "Fiktiv Verein"),
            T.payment("pay9", "2025-09-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("back", "2025-09-20", "64.00", category: "salary", name: "Fiktiv Freundin"),
            T.payment("food10", "2025-10-05", "-40.00", category: "groceries", name: "Fiktiv Markt"),
        ])
        _ = try await store.setPayback(from: "back", to: "trip", amount: 64)
        let september = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-09",
                                                        language: .english))
        #expect(september.payback == "excluding €64 paid back")
        #expect(september.amount == "€236", "the paid-back money taken off, as the month's rows count")
        #expect(store.categoryPage("Hobbies", side: .expenses, month: "2025-09", language: .english)?.payback == nil)
        #expect(store.categoryPage("Groceries", side: .expenses, month: "2025-10", language: .english)?.payback == nil)
        #expect(store.categoryPage("Groceries", side: .expenses, month: "2025-09", language: .german)?.payback
                    == "ohne 64\u{a0}€ Rückzahlungen")
    }

    // MARK: over every month

    /// No line of one month under the figure over every month: neither its payments nor its paid-back note.
    @Test func overEveryMonthNoMonthsPaymentsOrPaidBackNote() async throws {
        let (_, store) = try await T.store([
            T.payment("pay8", "2025-08-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("food8", "2025-08-05", "-50.00", category: "groceries", name: "Fiktiv Markt"),
            T.payment("trip", "2025-09-04", "-300.00", category: "groceries", name: "Fiktiv Reise"),
            T.payment("pay9", "2025-09-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("back", "2025-09-20", "64.00", category: "salary", name: "Fiktiv Freundin"),
            T.payment("food10", "2025-10-05", "-40.00", category: "groceries", name: "Fiktiv Markt"),
        ])
        _ = try await store.setPayback(from: "back", to: "trip", amount: 64)
        let every = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-09", allMonths: true,
                                                    language: .english))
        #expect(every.payments == 0 && every.paymentsRoute == nil && every.payback == nil)
        // The figure stays the month pages' figures added up: 50 + 236 + 40.
        #expect(every.amount == "€326" && every.monthName == "All months" && every.average != nil)
        // The month's own page is as it was.
        let month = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-09",
                                                    language: .english))
        #expect(month.amount == "€236" && month.monthName == "September 2025")
        #expect(month.payments == 1 && month.payback == "excluding €64 paid back")
        #expect(month.paymentsRoute == store.route(category: "Groceries", side: .expenses, scope: .month("2025-09")))
    }

    /// A month's row or graph point: over every month it opens that month's payments, and the month the page was
    /// opened from goes back to its list; on a month's page it chooses the month in place.
    @Test func overEveryMonthAMonthOpensItsPayments() async throws {
        let (_, store) = try await T.store(AverageData.payments())
        let every = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-09", allMonths: true,
                                                    language: .english))
        #expect(every.allMonths)
        #expect(store.categoryMonthTap(every, month: "2025-09", from: "2025-09") == .back)
        let august = DashboardRoute(category: "Groceries", side: .expenses, month: "2025-08", categoryID: "groceries")
        #expect(store.categoryMonthTap(every, month: "2025-08", from: "2025-09") == .open(august))
        #expect(august.isCategoryList)
        #expect(store.categoryMonthTap(every, month: "2024-01", from: "2025-09") == nil, "not a month of the page")
        let month = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-09",
                                                    language: .english))
        #expect(!month.allMonths)
        #expect(store.categoryMonthTap(month, month: "2025-08", from: nil) == .choose("2025-08"))
    }

    // MARK: the routes

    @Test func everyCategoryRowAndTheWidgetOpenTheMonthsPayments() async throws {
        let (_, store) = try await T.store(AverageData.payments())
        let rows = store.monthCategories(month: "2025-09", side: .expenses, language: .english).section.rows
        let groceries = try #require(rows.first { $0.id == .category("Groceries") })
        #expect(groceries.route == DashboardRoute(category: "Groceries", side: .expenses, month: "2025-09",
                                                  categoryID: "groceries"))
        #expect(groceries.route.monthScreenPage == nil && groceries.route.isCategoryList)
        let income = store.monthCategories(month: "2025-09", side: .income, language: .english).section.rows
        let salary = try #require(income.first?.id)
        guard case let .category(name) = salary else { Issue.record("\(salary)"); return }
        #expect(income.first?.route == store.route(category: name, side: .income, scope: .month("2025-09")))
        #expect(income.first?.route.isCategoryList == true && income.first?.route.month == "2025-09")
        // The widget's link opens the category's payments in the month shown.
        let widget = try #require(store.widgetCategoryRoute("Groceries"))
        #expect(widget.isCategoryList && widget.month == store.currentMonth?.key)
        #expect(widget.category == "Groceries" && widget.categoryID == "groceries" && widget.side == .expenses)
    }

    // MARK: the graph's scale

    @Test func theGraphsGridLinesAreRoundAndItsTopLeavesRoom() {
        #expect(scale([422, 369, 300]) == "500 [200.0, 400.0]")
        #expect(scale([1703]) == "2500 [1000.0, 2000.0]")
        #expect(scale([150, 40]) == "250 [100.0, 200.0]")
        #expect(scale([100]) == "125 [50.0, 100.0]")
        #expect(scale([2.3]) == "5 [2.0, 4.0]", "the upper line stays under the top")
        for values in [[], [0, 0], [-5], [.nan]] as [[Double]] {
            #expect(scale(values) == "1 []", "no money: no lines")
        }
        // The top is above the highest point and the upper line.
        for highest in stride(from: 0.5, through: 50_000, by: 37.3) {
            let (top, grid) = MonthGraph.scale([highest])
            #expect(top >= highest * 1.1 * (1 - 1e-12) && top > (grid.last ?? 0), "\(highest)")
        }
    }

    private func scale(_ values: [Double]) -> String {
        let (top, grid) = MonthGraph.scale(values)
        return "\(top.formatted(.number.grouping(.never).locale(Locale(identifier: "en")))) \(grid)"
    }

    @Test func aChosenMonthWithoutAPointMarksNone() {
        let points = [ChartPoint(index: 0, label: "Sep", value: 10), ChartPoint(index: 2, label: "Nov", value: 20)]
        #expect(MonthGraph(points: points, chosen: 2).chosen == 2)
        #expect(MonthGraph(points: points, chosen: 1).chosen == nil, "a month left out has no point")
        #expect(MonthGraph(points: points, chosen: nil).chosen == nil)
    }
}
