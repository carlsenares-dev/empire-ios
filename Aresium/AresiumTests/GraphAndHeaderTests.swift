import Foundation
import SwiftUI
import Testing
@testable import Aresium

@MainActor
struct ChartReadingTests {
    private static func points(_ count: Int) -> [ChartPoint] {
        (0..<count).map { ChartPoint(index: $0, label: String($0 + 1), value: Double($0) * 10) }
    }

    @Test func theNearestPointFollowsTheFinger() {
        let points = Self.points(31)
        #expect(ChartReading.nearest(to: 14.2, in: points)?.index == 14)
        #expect(ChartReading.nearest(to: 14.7, in: points)?.index == 15)
        // Halfway between two days: the later one, so a finger moving right never waits a point behind.
        #expect(ChartReading.nearest(to: 14.5, in: points)?.index == 15)
        // Beyond either end of the plot: the first or the last point.
        #expect(ChartReading.nearest(to: -3, in: points)?.index == 0)
        #expect(ChartReading.nearest(to: 40, in: points)?.index == 30)
        #expect(ChartReading.nearest(to: 3, in: []) == nil)
        #expect(ChartReading.nearest(to: .nan, in: points) == nil)
    }

    @Test func theNearestPointOnAGraphWithGaps() {
        // A name's or category's months start at their own index; only points that are there count.
        let points = [2, 5, 6].map { ChartPoint(index: $0, label: "M\($0)", value: 1) }
        #expect(ChartReading.nearest(to: 3.4, in: points)?.index == 2)
        #expect(ChartReading.nearest(to: 3.6, in: points)?.index == 5)
        #expect(ChartReading.nearest(to: 0, in: points)?.index == 2)
        let one = [ChartPoint(index: 0, label: "Feb", value: 12.34)]
        #expect(ChartReading.nearest(to: 0.9, in: one)?.index == 0, "a graph of one month always reads it")
    }

    /// A tap on the months' initials takes the month standing there, a point or not; on the plot the nearest point's.
    @Test func aTapOnTheInitialsTakesTheMonthStandingThere() {
        func months(_ indices: some Sequence<Int>) -> [ChartPoint] {
            indices.map { ChartPoint(index: $0, label: "M\($0)", value: 1) }
        }
        func tap(_ x: Double, onInitials: Bool = true, _ points: [Int], of axis: some Sequence<Int>) -> Int? {
            ChartReading.tapped(at: x, onInitials: onInitials, points: months(points), axis: months(axis))
        }
        // No point in the middle (4) nor at either end (2, 7): their own month, and beyond an end the last one there.
        let points = [3, 5, 6], axis = 2...7
        #expect([2, 4, 7].map { tap($0, points, of: axis) } == [2, 4, 7])
        #expect(tap(4.4, points, of: axis) == 4 && tap(3.6, points, of: axis) == 4)
        #expect(tap(-3, points, of: axis) == 2 && tap(40, points, of: axis) == 7)
        #expect([2, 4, 7].map { tap($0, onInitials: false, points, of: axis) } == [3, 5, 6], "the plot reads its points")
        // On the border between two months: the later one, as on the plot.
        #expect(tap(3.5, points, of: axis) == 4 && tap(4.5, points, of: axis) == 5 && tap(5.5, points, of: axis) == 6)
        // A gap the axis has no initial for is no neighbour's either.
        #expect(tap(4, points, of: points) == 4)
        // One month only, with a point or without.
        #expect([-1, 0.4, 0.9].map { tap($0, [0], of: [0]) } == [0, 0, 0] && tap(0.9, [], of: [0]) == 0)
        // Every month with a point: the same month on the initials as on the plot.
        for step in -8...48 {
            let x = Double(step) / 8
            #expect(tap(x, [0, 1, 2, 3, 4], of: 0...4) == tap(x, onInitials: false, [0, 1, 2, 3, 4], of: 0...4), "\(x)")
        }
        #expect(tap(3, [], of: []) == nil && tap(.nan, points, of: axis) == nil)
        #expect(tap(.infinity, points, of: axis) == 7 && tap(-.infinity, points, of: axis) == 2)
    }

    @Test func theChipNamesTheDayAndTheAmount() {
        let day = ChartPoint(index: 13, label: "14", value: 1234.5,
                             title: ChartReading.dayTitles(month: "2025-10", count: 31, language: .english)[13])
        #expect(ChartReading.chip(day, language: .english).title == "Tue 14 Oct")
        #expect(ChartReading.chip(day, language: .english).amount == "€1,234.50")
        let german = ChartPoint(index: 13, label: "14", value: 1234.5,
                                title: ChartReading.dayTitles(month: "2025-10", count: 31, language: .german)[13])
        #expect(ChartReading.chip(german, language: .german).title == "Di. 14. Okt.")
        #expect(ChartReading.chip(german, language: .german).amount == "1.234,50\u{a0}€")
        #expect(ChartReading.line(day, language: .english) == "Tue 14 Oct, €1,234.50")
        // Without a title the chip shows the axis's label; the first day of a month is day 1.
        #expect(ChartReading.chip(ChartPoint(index: 0, label: "Sep", value: 0), language: .english).title == "Sep")
        #expect(ChartReading.chip(ChartPoint(index: 0, label: "Sep", value: 0), language: .english).amount == "€0.00")
        #expect(ChartReading.dayTitles(month: "2025-10", count: 31, language: .english).first == "Wed 1 Oct")
        #expect(ChartReading.dayTitles(month: "2025-10", count: 31, language: .english).last == "Fri 31 Oct")
        #expect(ChartReading.dayTitles(month: "2025-02", count: 28, language: .german).last == "Fr. 28. Feb.")
        #expect(ChartReading.dayTitles(month: "not a month", count: 3, language: .english) == ["1", "2", "3"])
        #expect(ChartReading.dayTitles(month: "2025-10", count: 0).isEmpty)
    }

    @Test func theStoreGivesEveryPointItsChipTitle() async throws {
        let store = DashboardStore(sample: try! Dashboard.sample())
        await store.reload()
        let dashboard = try #require(store.dashboard)
        let days = store.startChart(side: .expenses, current: true)
        #expect(days.first?.label == "1")
        #expect(days.map(\.title) == ChartReading.dayTitles(month: "2025-10", count: days.count))
        #expect(days.first?.title == "Wed 1 Oct")
        let months = store.startChart(side: .expenses, current: false)
        #expect(months.map(\.title) == dashboard.months.map { $0.title() })
        #expect(months.map(\.label) == dashboard.months.map { $0.shortTitle() }, "the axis keeps its short names")
        #expect(store.categoryChart("Groceries", side: .expenses).map(\.title) == dashboard.months.map { $0.title() })
    }
}

/// A month's page: the start screen's pieces over one month (`DashboardScope.month`).
@MainActor
struct MonthPageTests {
    private func store() async -> DashboardStore {
        let store = DashboardStore(sample: try! Dashboard.sample())
        await store.reload()
        return store
    }

    @Test func aMonthsPageCountsThatMonth() async throws {
        let store = await store()
        let dashboard = try #require(store.dashboard)
        let september = try #require(dashboard.byMonth["2025-09"])
        let scope = DashboardScope.month("2025-09")
        #expect(store.monthKey(scope) == "2025-09")
        #expect(store.totals(scope)?.expense == september.expense)
        #expect(store.totals(scope)?.income == september.income)
        #expect(store.rows(side: .expenses, scope: scope).map(\.category.name) == september.categories.map(\.name))
        #expect(store.rows(side: .expenses, scope: scope).map(\.total) == september.categories.map(\.total))
        #expect(store.rows(side: .income, scope: scope).map(\.total) == september.incomeBuckets.map(\.total))
        #expect(store.startChart(side: .expenses, scope: scope).map(\.value) == september.dayExpense)
        #expect(store.startChart(side: .income, scope: scope).map(\.value) == september.dayIncome)
        #expect(store.startChart(side: .expenses, scope: scope).count == september.dayExpense.count)
        #expect(store.startChart(side: .expenses, scope: scope)[4].title == "Fri 5 Sep")
        #expect(store.rangeLabel(scope) == "September 2025")
        // It differs from Current's month, which stays October.
        #expect(store.totals(.current)?.expense != september.expense)
        #expect(store.rangeLabel(.current) == "October 2025")
    }

    @Test func aMonthsCategoryOpensThatMonthsPayments() async throws {
        let store = await store()
        let scope = DashboardScope.month("2025-09")
        let name = try #require(store.rows(side: .expenses, scope: scope).first?.category.name)
        let route = store.route(category: name, side: .expenses, scope: scope)
        #expect(route == DashboardRoute(category: name, side: .expenses, month: "2025-09"))
        #expect(!store.transactions(category: name, month: "2025-09", side: .expenses).isEmpty)
        #expect(store.cashRoute(scope) == DashboardRoute(category: "", side: .expenses, month: "2025-09", cash: true))
        #expect(store.cashUnaccounted(scope) == 0, "the server sample has no cash")
    }

    /// Current and Overview read as before through the scope: the start screen is the same pieces.
    @Test func currentAndOverviewAreUnchanged() async throws {
        let store = await store()
        let dashboard = try #require(store.dashboard)
        #expect(store.totals(.current)?.expense == dashboard.byMonth["2025-10"]?.expense)
        #expect(store.totals(.overview)?.income == dashboard.total.income)
        #expect(store.rangeLabel(.overview) == "August 2025 – October 2025")
        #expect(store.route(category: "Groceries", side: .expenses, scope: .overview)
                == .categoryPage("Groceries", side: .expenses, month: nil, id: nil))
        #expect(store.route(category: "Groceries", side: .expenses, scope: .current).month == "2025-10")
        #expect(store.startChart(side: .income, scope: .overview).map(\.value) == dashboard.overview.income)
        #expect(DashboardScope(current: true) == .current && DashboardScope(current: false) == .overview)
        #expect(DashboardScope.month("2025-09").isMonth && DashboardScope.current.isMonth && !DashboardScope.overview.isMonth)
        // A month the dashboard no longer has: nothing to count, its key's name.
        #expect(store.totals(.month("2024-01")) == nil)
        #expect(store.rows(side: .expenses, scope: .month("2024-01")).isEmpty)
        #expect(store.startChart(side: .expenses, scope: .month("2024-01")).isEmpty)
    }

    @Test func aReviewMonthMovesCurrentButNotAMonthsPage() async throws {
        let store = await store()
        store.showReview(month: "2025-08")
        #expect(store.monthKey(.current) == "2025-08")
        #expect(store.monthKey(.month("2025-09")) == "2025-09")
        store.showReview(month: nil)
        #expect(store.monthKey(.current) == "2025-10")
    }
}

/// The route to a month's page: a tap on a month of Overview's graph.
@MainActor
struct MonthRouteTests {
    @Test func aTapOnOverviewsGraphOpensThatMonthsPage() async throws {
        let store = DashboardStore(sample: try! Dashboard.sample())
        await store.reload()
        let route = try #require(store.monthPage(atChartIndex: 1, side: .income))
        #expect(route == DashboardRoute(monthPage: "2025-09", side: .income))
        #expect(route.monthPage == "2025-09" && route.side == .income)
        // Not a month's payment list, a Cash page or a name's page: those read `month`, `cash` and `name`.
        #expect(route.month == nil && !route.cash && route.name == nil)
        #expect(route != DashboardRoute(category: "", side: .income, month: "2025-09"))
        #expect(store.monthPage(atChartIndex: 3, side: .expenses) == nil, "past the last month")
        #expect(store.monthPage(atChartIndex: -1, side: .expenses) == nil)
        #expect(store.monthKey(atChartIndex: 0) == "2025-08")
    }

    /// The tour's category step waits for a month's payments; a month's page pushed from the graph is not that.
    @Test func theToursCategoryStepIsNotTakenByAMonthsPage() async throws {
        let parent = FileManager.default.temporaryDirectory.appending(path: "aresium-56-tour-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: parent) }
        let now = Calendar.current.date(from: DateComponents(year: 2025, month: 10, day: 27, hour: 12))!
        let tour = TourModel(layout: .graph, graphMoves: true) {
            try await TourWorld.make(in: parent, now: now, makeEngine: { try PhoneTest.engine() })
        }
        await tour.start(at: .category)
        #expect(tour.phase == .running)
        defer { tour.end() }
        var place = tour.place
        place.current = false
        tour.update(place)
        place.path.append(DashboardRoute(monthPage: "2025-09", side: .expenses))
        tour.update(place)
        #expect(tour.step == .category)
        #expect(tour.graphMoves)
    }
}

/// Settings → Dashboard → "Graph moves away when scrolling": on by default, kept, and the numbers that line up the two
/// pages when a scroll comes to rest.
struct GraphMotionSettingTests {
    private static func defaults() -> UserDefaults {
        let name = "aresium.tests.graphMoves.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func itIsOnByDefault() {
        #expect(GraphMotionSetting.movesByDefault)
        #expect(GraphMotionSetting.moves(in: Self.defaults()))
        #expect(GraphMotionSetting.key.hasPrefix("aresium."))
        #expect(GraphMotionSetting.key != DashboardLayout.key)
    }

    @Test(arguments: [false, true])
    func theChoiceIsKept(moves: Bool) {
        let defaults = Self.defaults()
        defaults.set(moves, forKey: GraphMotionSetting.key)
        #expect(GraphMotionSetting.moves(in: defaults) == moves)
    }

    /// The switch and the dashboard use `@AppStorage` with the key and the default: they read and write the same value,
    /// and a new launch reads it.
    @MainActor @Test func theSwitchAndTheDashboardAgree() {
        let defaults = Self.defaults()
        let stored = AppStorage(wrappedValue: GraphMotionSetting.movesByDefault, GraphMotionSetting.key, store: defaults)
        #expect(stored.wrappedValue, "nothing saved yet: on")
        stored.wrappedValue = false
        #expect(!GraphMotionSetting.moves(in: defaults))
        #expect(!AppStorage(wrappedValue: GraphMotionSetting.movesByDefault, GraphMotionSetting.key,
                            store: defaults).wrappedValue)
    }

}

@MainActor
struct MonthGraphSpanTests {
    private func months(_ values: [Double]) -> [ChartPoint] {
        values.enumerated().map { ChartPoint(index: $0.offset, label: "M", value: $0.element) }
    }

    /// Index 0 is January 2017.
    private func key(_ index: Int) -> String? {
        String(format: "%04d-%02d", 2017 + index / 12, index % 12 + 1)
    }

    @Test func aGraphStartsAtItsFirstMonthWithMoney() {
        #expect(MonthGraph.fromFirstMoney(months([0, 0, 0, 12, 0, 30])).map(\.index) == [3, 4, 5])
        #expect(MonthGraph.fromFirstMoney(months([0, 0])).map(\.index) == [0, 1], "no money at all: every month")
        #expect(MonthGraph.fromFirstMoney(months([5, 0])).map(\.index) == [0, 1])
    }

    @Test func overTwoYearsTheAxisNamesYearsAtTheirFirstMonth() {
        #expect(MonthGraph.labels(months(Array(repeating: 1, count: 24)), month: key) == nil, "two years: month names")
        let tenYears = Array(months(Array(repeating: 1, count: 120)).dropFirst(2))     // March 2017 to December 2026
        let labels = MonthGraph.labels(tenYears, month: key)
        #expect(labels?[2] == "2017", "the first year at the axis's first month")
        #expect(labels?[24] == "2019")
        #expect(labels?[12] == nil, "every second year of ten")
        #expect(labels?.count == 5)
    }
}
