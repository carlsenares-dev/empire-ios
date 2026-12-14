import Foundation
import Testing
@testable import Aresium

@MainActor
struct NamePeriodTests {
    private func group(_ months: [String: (spent: Double, received: Double)]) -> PaymentNameGroup {
        let row = Transaction(id: "n1", date: "2025-09-02", day: 2, month: "2025-09", amount: -130,
                              categoryName: "Groceries", tags: [], place: "Fiktiv Markt", city: "",
                              categoriesIn: ["Groceries"], incomeBuckets: [], nameKey: "merchant:fiktiv markt")
        return PaymentNameGroup(rows: [row], amounts: PaymentNameAmounts(),
                                months: months.mapValues { PaymentNameAmounts(moneyOut: $0.spent, moneyIn: $0.received) })
    }

    private let months = ["2025-06", "2025-07", "2025-08", "2025-09", "2025-10"]
    private let counted: [DashboardSide: [String]] = [.expenses: ["2025-06", "2025-07", "2025-08", "2025-09"],
                                                      .income: ["2025-06", "2025-07", "2025-08", "2025-09"]]
    private var shop: PaymentNameGroup {
        group(["2025-06": (100, 0), "2025-07": (150, 20), "2025-08": (0, 0), "2025-09": (130, 0), "2025-10": (40, 0)])
    }

    @Test func spentAndReceivedOverThePeriodFromTheNamesMonths() {
        let all = NamePeriod(group: shop, months: months, counted: counted)
        #expect(all.spent == 420 && all.received == 20 && all.months == months)
        let summer = NamePeriod(group: shop, months: ["2025-08", "2025-07"], counted: counted)
        #expect(summer.spent == 150 && summer.received == 20 && summer.months == ["2025-07", "2025-08"])
    }

    @Test func theAverageCountsThePeriodsEligibleMonthsIncludingZero() {
        let all = NamePeriod(group: shop, months: months, counted: counted)
        // (100 + 150 + 0 + 130) / 4: the running October is in the period but not in the average.
        #expect(all.spentAverage?.cents == 9_500 && all.spentAverage?.count == 4)
        #expect(all.receivedAverage?.cents == 500)
        let late = NamePeriod(group: shop, months: ["2025-07", "2025-08", "2025-09"], counted: counted)
        #expect(late.spentAverage?.cents == 9_333 && late.spentAverage?.first == "2025-07")
    }

    @Test func fewerThanTwoEligibleMonthsOrNoAverageYetGiveNoAverage() {
        let short = NamePeriod(group: shop, months: ["2025-09", "2025-10"], counted: counted)
        #expect(short.spent == 170 && short.spentAverage == nil && short.receivedAverage == nil)
        let building = NamePeriod(group: shop, months: months, counted: [:])
        #expect(building.spent == 420 && building.spentAverage == nil && building.receivedAverage == nil)
    }

    @Test func theStoreGivesANamesPeriod() async throws {
        let (_, store) = try await NumbersTest.store(AverageData.payments())
        let market = try AverageData.key(store, payment: "g9")
        let all = try #require(store.namePeriod(market))
        #expect(all.spent == 540 && all.received == 0 && all.spentAverage?.cents == 12_500)
        let summer = try #require(store.namePeriod(market, months: "2025-07"..."2025-08"))
        #expect(summer.months == ["2025-07", "2025-08"] && summer.spent == 270 && summer.spentAverage?.cents == 13_500)
        #expect(store.namePeriod("merchant:nobody") == nil)
        let workKey = try AverageData.key(store, payment: "p9")
        let work = try #require(store.namePeriod(workKey))
        #expect(work.received == 5_000 && work.spent == 0 && work.receivedAverage?.cents == 100_000)
    }
}

@MainActor
struct NameRankingTests {
    private func group(_ name: String, _ months: [String: (spent: Double, received: Double)],
                       category: String = "Other") -> PaymentNameGroup {
        let row = Transaction(id: name, date: "2025-09-02", day: 2, month: "2025-09", amount: -1, categoryName: category,
                              tags: [], place: name, city: "", categoriesIn: [category], incomeBuckets: [],
                              nameKey: "merchant:" + name)
        return PaymentNameGroup(rows: [row], amounts: PaymentNameAmounts(),
                                months: months.mapValues { PaymentNameAmounts(moneyOut: $0.spent, moneyIn: $0.received) })
    }

    private var groups: [String: PaymentNameGroup] {
        ["a": group("Alpha", ["2025-10": (50, 0)]),
         "b": group("beta", ["2025-01": (200, 0), "2024-10": (999, 0)]),
         "c": group("Gamma", ["2025-05": (0, 300)], category: "Salary"),
         "d": group("Delta", ["2025-06": (0, 300)]),
         "e": group("Echo", ["2025-03": (50, 0)]),
         "f": group("Foxtrot", ["2024-10": (500, 0)]),
         "g": group("Golf", ["2025-02": (10, 1_000)]),
         "z": group("Zulu", ["2025-02": (0, 0)])]
    }

    @Test func theWindowIsTwelveCalendarMonthsEndingWithTheNewestMonthWithData() {
        let ranking = NameRanking(groups: [:], newest: "2025-10")
        #expect(ranking.window.count == 12 && ranking.window.first == "2024-11" && ranking.window.last == "2025-10")
        let january = NameRanking(groups: [:], newest: "2025-01")
        #expect(january.window.first == "2024-02" && january.window.last == "2025-01")
        #expect(NameRanking(groups: groups, newest: nil).rows.isEmpty, "no data, no window")
    }

    @Test func rankedByMoneyOutThenOnlyMoneyInByMoneyInTiesByName() {
        let ranking = NameRanking(groups: groups, newest: "2025-10")
        // beta's €999 and Foxtrot's €500 lie before the window; Zulu has nothing in it.
        #expect(ranking.rows.map(\.name) == ["beta", "Alpha", "Echo", "Golf", "Delta", "Gamma"])
        #expect(ranking.rows.map(\.amount) == [200, 50, 50, 10, 300, 300])
        #expect(ranking.rows.map(\.side) == [.expenses, .expenses, .expenses, .expenses, .income, .income])
        let golf = ranking.rows.first { $0.name == "Golf" }
        #expect(golf?.moneyOut == 10 && golf?.moneyIn == 1_000, "money out decides the side, however much came in")
        #expect(ranking.rows.first { $0.name == "Gamma" }?.categoryName == "Salary")
    }

    @Test func topFiveAndTheFullList() {
        let ranking = NameRanking(groups: groups, newest: "2025-10")
        #expect(NameRanking.topCount == 5 && ranking.top.map(\.key) == ["b", "a", "e", "g", "d"])
        #expect(ranking.rows.count == 6)
    }

    @Test func eachRowSaysTheSideItWasRankedBy() {
        let ranking = NameRanking(groups: groups, newest: "2025-10")
        #expect(ranking.rows.first?.words(language: .english) == "€200 spent")
        #expect(ranking.rows.first?.words(language: .german) == "200\u{a0}€ ausgegeben")
        #expect(ranking.rows.last?.words(language: .english) == "€300 received")
        #expect(ranking.rows.last?.words(language: .german) == "300\u{a0}€ erhalten")
    }

    @Test func theStoreRanksTheDashboardsNamesWithTheRunningMonth() async throws {
        let (_, store) = try await NumbersTest.store(AverageData.payments())
        let ranking = try #require(store.nameRanking)
        #expect(ranking.window.last == "2025-10", "the running month is in the window")
        #expect(ranking.rows.map(\.name) == ["Fiktiv Markt", "Fiktiv Hobby", "Fiktiv Werke"])
        #expect(ranking.rows.map(\.amount) == [540, 60, 5_000])
        #expect(ranking.rows.map(\.side) == [.expenses, .expenses, .income])
    }
}
