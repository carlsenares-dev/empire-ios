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

    @Test func noPeriodTrapsOnAnyAmount() {
        // Two months beyond Int's cents add up past Int.max: the sums are wide, so neither total nor average traps.
        let huge = group(["2025-06": (1e30, 0), "2025-07": (1e30, 0), "2025-08": (500_000_000_000_000, 0)])
        let period = NamePeriod(group: huge, months: months, counted: counted)
        #expect(period.spent == Double(2 * Int128(Int.max) + 50_000_000_000_000_000) / 100)
        #expect(period.spentAverage?.cents == Cents.divided(2 * Int128(Int.max) + 50_000_000_000_000_000, by: 4))
        let trillions = NamePeriod(group: group(["2025-08": (500_000_000_000_000, 0)]), months: months, counted: counted)
        #expect(trillions.spent == 500_000_000_000_000 && trillions.spentAverage?.cents == 12_500_000_000_000_000)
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

    @Test func noRankingTrapsOnAnyAmount() {
        let huge = ["a": group("Alpha", ["2025-09": (1e30, 0), "2025-10": (1e30, 0)]),
                    "b": group("Beta", ["2025-10": (500_000_000_000_000, 0)])]
        let ranking = NameRanking(groups: huge, newest: "2025-10")
        #expect(ranking.rows.map(\.name) == ["Alpha", "Beta"])
        #expect(ranking.rows.map(\.amount) == [Double(2 * Int128(Int.max)) / 100, 500_000_000_000_000])
    }

    @Test func theWindowEndsWithALeftOutNewestMonthThatHasAResult() async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.importFiles([
            PhoneTest.vrBank([("03.10.2024", "Fiktiv Alt", "Books", -9900)], name: "old.csv"),
            PhoneTest.vrBank([("03.09.2025", "Fiktiv Buch", "Books", -5678)], name: "september.csv"),
            PhoneTest.vrBank([("03.10.2025", "Fiktiv Buch", "Books", -8000)], name: "october.csv"),
        ])
        for file in try await phone.export().imports where file.fileName == "october.csv" {
            try await phone.setImportLeftOut(file.id, to: true)
        }
        let store = DashboardStore(phone: phone)
        await store.reload()
        let old = try #require(store.dashboard?.transactions.first { $0.date == "2024-10-03" }?.nameKey)
        // October is left out and has nothing else: no data, so the window ends with September and takes in October 2024.
        let without = try #require(store.nameRanking)
        #expect(without.window.first == "2024-10" && without.window.last == "2025-09")
        #expect(without.rows.contains { $0.key == old })

        // A cash payment in left-out October gives the month a result: the newest month with data is October.
        _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 25, date: "2025-10-05", what: "Fiktiv Kiosk"))
        await store.reload()
        let dashboard = try #require(store.dashboard)
        let october = try #require(dashboard.months.first { $0.key == "2025-10" })
        #expect(october.isLeftOut && dashboard.hasLeftOutResult(october) && dashboard.barMonths.last?.key == "2025-09")
        let ranking = try #require(store.nameRanking)
        #expect(ranking.window.first == "2024-11" && ranking.window.last == "2025-10")
        let kiosk = try #require(dashboard.transactions.first { $0.date == "2025-10-05" }?.nameKey)
        #expect(ranking.rows.first { $0.key == kiosk }?.moneyOut == 25, "October's cash counts")
        #expect(!ranking.rows.contains { $0.key == old }, "October 2024 is outside the window now")
    }

    @Test func theRankingIsBuiltOncePerDashboardAndAgainWhenItChanges() async throws {
        let (phone, store) = try await NumbersTest.store(AverageData.payments())
        let first = try #require(store.nameRanking)
        #expect(store.builtNameRanking?.revision == store.revision && store.builtNameRanking?.ranking == first)
        // Read again on the same dashboard, the ranking comes from the cache: a marker put there is what it gives.
        let marker = NameRanking(groups: [:], newest: "2020-01")
        store.builtNameRanking = (store.revision, marker)
        #expect(store.nameRanking == marker)
        // A new dashboard builds it again, with the new payment.
        let revision = store.revision
        _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 1_000, date: "2025-10-05",
                                                        what: "Fiktiv Kiosk"))
        await store.reload()
        #expect(store.revision != revision)
        let changed = try #require(store.nameRanking)
        #expect(changed != marker && changed != first && changed.rows.first?.amount == 1_000)
        #expect(changed.rows.dropFirst().map(\.name) == first.rows.map(\.name))
        #expect(store.builtNameRanking?.revision == store.revision)
    }

    @Test func noRankingWithoutNameGroups() async throws {
        // The bundled sample is no phone dashboard: it has no name groups, so there is no ranking (not an empty one).
        let store = DashboardStore(sample: try Dashboard.sample())
        #expect(store.nameRanking == nil, "before the dashboard is there")
        await store.reload()
        #expect(store.dashboard != nil && store.dashboard?.nameGroups == nil)
        #expect(store.nameRanking == nil)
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
