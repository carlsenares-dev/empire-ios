import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.ownHomeCurrency)
struct LeaveUnsortedDisplayOutsideTests {
    @Test(arguments: DashboardSide.allCases, [true, false])
    func partitioningKeepsTheMoneyAndShowsEachPaymentExactlyOnce(side: DashboardSide, sums: Bool) async throws {
        let shop = "Fiktiv Glas"
        let sign = side == .expenses ? -1 : 1
        let date = "2025-10-02"
        let (phone, store) = try await LeaveUnsortedFixture.setup([
            LeaveUnsortedFixture.payment("p1", shop, amount: String(sign * 10)),
            LeaveUnsortedFixture.payment("p2", shop, amount: String(sign * 20)),
            LeaveUnsortedFixture.payment("p3", shop, amount: String(sign * 30)),
            LeaveUnsortedFixture.payment("p4", shop, amount: String(sign * 40)),
            LeaveUnsortedFixture.payment("grocer", "Fiktiv Markt", amount: "-13.00", category: "groceries", source: .manual),
        ])
        store.sums.setEverywhere(sums)
        let route = DashboardRoute(category: CategoryName.uncategorised, side: side, month: "2025-10")
        let before = store.paymentList(route)
        let dashboardBefore = try #require(store.dashboard)
        let monthBefore = try #require(dashboardBefore.byMonth["2025-10"])
        let groceries = try #require(try await phone.categories().name(of: "groceries"))
        let count = phone.summary.unsorted
        #expect(count == 4 && before.parts.count == 1)
        #expect(before.total == ListTotal(amount: Double(sign * 100), payments: 4))
        let all: Set<String> = ["p1", "p2", "p3", "p4"]
        let left: Set<String> = ["p3", "p4"]
        _ = try await store.leaveUnsorted(ids: left)
        let after = store.paymentList(route)
        let dashboardAfter = try #require(store.dashboard)
        let monthAfter = try #require(dashboardAfter.byMonth["2025-10"])

        #expect(dashboardAfter.total.expense == dashboardBefore.total.expense)
        #expect(dashboardAfter.total.income == dashboardBefore.total.income)
        #expect(monthAfter.expense == monthBefore.expense && monthAfter.income == monthBefore.income)
        #expect(monthAfter.dayExpense == monthBefore.dayExpense && monthAfter.dayIncome == monthBefore.dayIncome)
        #expect(amounts(monthAfter.categories) == amounts(monthBefore.categories))
        #expect(amounts(monthAfter.incomeBuckets) == amounts(monthBefore.incomeBuckets))
        let onSide = amounts(side == .expenses ? monthAfter.categories : monthAfter.incomeBuckets)
        #expect(onSide[CategoryName.uncategorised] == 100)
        #expect(amounts(monthAfter.categories)[groceries] == 13)
        #expect(phone.summary.unsorted == count)
        #expect(after.total == before.total)
        try #require(after.parts.count == 2)
        #expect(after.parts.map(\.leftUnsorted) == [false, true])
        #expect(Set(after.parts[0].rows.map(\.id)) == all.subtracting(left))
        #expect(Set(after.parts[1].rows.map(\.id)) == left)
        #expect(after.rows.count == all.count)
        #expect(after.rows.map(\.id) == after.parts.flatMap { $0.rows.map(\.id) })
        #expect(after.entries.map(\.id) == after.parts.flatMap { $0.entries.map(\.id) })
        let actualIDs = after.entries.flatMap(\.transactions).map(\.id)
        #expect(Set(actualIDs) == all && actualIDs.count == all.count)
        #expect(Set(after.entries.map(\.id)).count == after.entries.count)

        let key = try #require(after.rows.first?.transaction.nameKey)
        #expect(after.sumKeys == [key] && after.allSummed == sums)
        if sums {
            #expect(before.entries.map(\.id) == ["sum:" + key])
            #expect(after.entries.map(\.id) == ["sum:" + key, "sum-left:" + key])
        } else {
            #expect(after.parts.allSatisfy { $0.headsDays })
            #expect(after.parts[0].dayTotals == [date: Double(sign * 30)])
            #expect(after.parts[1].dayTotals == [date: Double(sign * 70)])
            let daySum = (after.parts[0].dayTotals?[date] ?? 0) + (after.parts[1].dayTotals?[date] ?? 0)
            #expect(before.parts.first?.dayTotals?[date] == daySum)
        }

        var selection = PaymentSelection(route: route)
        selection.toggleAll(in: store)
        #expect(selection.ids == all && selection.allTicked(in: store))
        let visualOrder = after.entries.map { store.selectionIDs(for: $0) }
        var slide = try #require(SlideSelection(rows: visualOrder, ticked: [], anchor: 0))
        slide.move(to: visualOrder.count - 1)
        #expect(slide.ticked == all)
    }

    private func amounts(_ totals: [CategoryTotal]) -> [String: Double] {
        totals.reduce(into: [:]) { $0[$1.name, default: 0] += $1.total }
    }

    @Test func aCoveredRowFollowsItsWithdrawalAndNeverBecomesACardOrASelection() async throws {
        let withdrawal = LeaveUnsortedFixture.payment("w1", "Geldautomat Fiktivbank", day: "2025-10-01",
                                                      amount: "-100.00", text: "Bargeldauszahlung")
        let cash = LeaveUnsortedFixture.receipt(method: .cash, category: "groceries", source: .manual)
        let (phone, store) = try await LeaveUnsortedFixture.setup([withdrawal], receipts: [cash.receipt(id: "r1")])
        let dashboard = try #require(store.dashboard)
        let covered = try #require(dashboard.transactions.first { $0.coveredBy?.contains("r1") == true })
        #expect(dashboard.total.expense == 100 && covered.leftUnsorted == nil)
        #expect(Set(store.quickSortGroups.flatMap(\.ids)) == ["w1"])
        let result = try await store.leaveUnsorted(ids: ["w1"])
        let after = try #require(store.dashboard)
        #expect(after.total.expense == 100)
        #expect(after.transactions.first { $0.id == "w1" }?.leftUnsorted == true)
        #expect(after.transactions.first { $0.id == covered.id }?.leftUnsorted == true)
        #expect(try await phone.ledger.allStoredPayments().map(\.id) == ["w1"])
        #expect(store.quickSortGroups.isEmpty)
        let list = store.paymentList(category: CategoryName.uncategorised, month: "2025-10", side: .expenses)
        let part = try #require(list.parts.first)
        #expect(list.parts.count == 1 && part.leftUnsorted)
        #expect(Set(part.rows.map(\.id)) == ["w1", covered.id])
        #expect(store.selectableRows(in: list).map(\.id) == ["w1"])
        #expect(try await result.undo.perform() == .undone)
        let undone = try #require(store.dashboard?.transactions.first { $0.id == covered.id })
        #expect(undone.leftUnsorted == nil && undone.coveredBy == covered.coveredBy)
    }

    @Test func theEndCountsSortedPaymentsSkippedCardsAndLeftPaymentsSeparately() async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let (phone, store) = try await LeaveUnsortedFixture.setup([
                LeaveUnsortedFixture.payment("a1", "Fiktiv Glas", amount: "-30.00"),
                LeaveUnsortedFixture.payment("b1", "Fiktiv Papier"),
                LeaveUnsortedFixture.payment("c1", "Fiktiv Keramik"),
                LeaveUnsortedFixture.payment("c2", "Fiktiv Keramik"),
            ])
            let groups = store.quickSortGroups
            let sorted = try #require(groups.first { $0.ids == ["a1"] })
            let skipped = try #require(groups.first { $0.ids == ["b1"] })
            let left = try #require(groups.first { $0.ids == ["c1", "c2"] })
            let flow = QuickSortFlow(store: store, groups: [sorted, skipped, left])
            await flow.prepare()
            let card = try #require(flow.card)
            let groceries = try #require(try await phone.categories().name(of: "groceries"))
            await card.sort(groceries)
            try #require(card.saveError == nil)
            flow.skip()
            await flow.leave()
            #expect(flow.card == nil)
            #expect(flow.outcomes == [.sorted(payments: 1), .skipped, .left(payments: 2)])
            #expect(flow.sortedPayments == 1 && flow.skipped == 1 && flow.leftPayments == 2)
            #expect(flow.summaryTitle.contains("1") && flow.summaryTitle.contains("sorted"))
            #expect(flow.summaryLine.contains("1 skipped") && flow.summaryLine.contains("2 left unsorted"))
            #expect(!flow.summaryLine.contains("Everything is sorted."))
            #expect(try await phone.ledger.allStoredPayment("b1")?.categorySource == CategorySource.none)
            #expect(QuickSortFlow(store: store).card?.ids == ["b1"])
        }
    }

    @Test(arguments: [AppLanguage.english, .german])
    func theWordsTellLeftAndSkippedApartAndOnlyCallACategorisedLedgerSorted(language: AppLanguage) async throws {
        let german = language == .german
        let (_, store) = try await LeaveUnsortedFixture.setup([
            LeaveUnsortedFixture.payment("left", "Fiktiv Glas", source: .left),
        ])
        let onlyLeft = try #require(store.dashboard)
        let leftRest = QuickSortRest(tally: store.quickSortTally, dashboard: onlyLeft)
        guard case .unsorted = leftRest else {
            Issue.record("Payments left unsorted must still count as unsorted at the end")
            return
        }
        let (_, empty) = try await LeaveUnsortedFixture.setup([
            LeaveUnsortedFixture.payment("sorted", "Fiktiv Glas", category: "groceries", source: .single),
        ])
        let allSorted = try #require(empty.dashboard)
        let noRest = QuickSortRest(tally: empty.quickSortTally, dashboard: allSorted)
        guard case .nothing = noRest else {
            Issue.record("A fully categorised ledger has no remaining payments to sort")
            return
        }
        let (_, active) = try await LeaveUnsortedFixture.setup([
            LeaveUnsortedFixture.payment("active", "Fiktiv Glas"),
        ])
        let toSort = QuickSortRest(tally: active.quickSortTally, dashboard: active.dashboard)
        guard case .toSort = toSort else {
            Issue.record("An available card must count as remaining work")
            return
        }

        #expect(QuickSortWording.leave(language: language) == (german ? "Nicht sortieren" : "Leave unsorted"))
        #expect(QuickSortWording.leftHeading(language: language) == (german ? "Bewusst nicht sortiert" : "Left unsorted"))
        let spoken = QuickSortWording.spokenLeave(5, language: language)
        #expect(spoken.contains("5"))
        #expect(spoken.localizedCaseInsensitiveContains(german ? "sortier" : "unsorted"))
        let line = QuickSortWording.tapLine(3, left: 5, alone: false, remembers: true, language: language)
        #expect(line.contains("3") && line.contains("5"))
        #expect(line.localizedCaseInsensitiveContains(german ? "merk" : "remember"))
        #expect(line.localizedCaseInsensitiveContains(german ? "nicht sortiert" : "left unsorted"))

        let everythingSorted = german ? "Alles ist sortiert." : "Everything is sorted."
        #expect(QuickSortWording.summaryLine(names: 9, skipped: 0, rest: noRest, language: language).contains(everythingSorted))
        let leftOnly = QuickSortWording.summaryLine(names: 0, skipped: 0, leftUnsorted: 5, rest: leftRest, language: language)
        #expect(!leftOnly.contains(everythingSorted) && leftOnly.contains("5"))
        #expect(leftOnly.localizedCaseInsensitiveContains(german ? "durchzugehen" : "go through"))
        let mixed = QuickSortWording.summaryLine(names: 9, skipped: 3, leftUnsorted: 5, rest: toSort, language: language)
        #expect(mixed.contains(german ? "Von 9 Namen" : "From 9 names"))
        #expect(mixed.contains(german ? "3 übersprungen" : "3 skipped"))
        #expect(mixed.contains("5") && mixed.localizedCaseInsensitiveContains(german ? "nicht sortiert" : "left unsorted"))
        #expect(!mixed.contains(everythingSorted))
    }
}
