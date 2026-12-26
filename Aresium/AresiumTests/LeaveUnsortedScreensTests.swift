import Foundation
import Testing
@testable import Aresium

/// Leave unsorted in quick sort, and the two parts of Not sorted's list.
@MainActor
@Suite(.serialized)
struct LeaveUnsortedScreensTests {
    private typealias L = LeftUnsorted
    private let newcomer = ("20.10.2025", LeftUnsorted.shop, "Einkauf neu", -300)

    // MARK: quick sort

    @Test func theButtonLeavesTheCardAndUndoBringsItBack() async throws {
        let (phone, store) = try await L.imported()
        let before = try await phone.export()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        let card = try #require(flow.card)
        #expect(card.group.name == L.shop && card.ids.count == 2 && card.leftIDs.isEmpty)
        await flow.leave()
        #expect(flow.problem == nil && flow.outcomes == [.left(payments: 2)] && !flow.isLeaving)
        #expect(flow.card?.group.name == L.kiosk && flow.progress == "2 of 2", "the next card; nothing counts as sorted")
        #expect(try await L.sources(card.ids, in: phone) == [.left])
        #expect(store.quickSortTally.names == 1 && store.quickSortTally.payments == 1, "only what is still to go through")
        #expect(QuickSortWording.offerTitle(store.quickSortTally) == "1 payment not sorted")
        #expect(QuickSortFlow(store: store).groups.map(\.name) == [L.kiosk], "it doesn't come up the next time")

        flow.skip()
        #expect(flow.isFinished && flow.canUndo && !flow.canSkip)
        #expect(flow.summaryTitle == "Nothing sorted" && flow.summaryLine == "1 skipped, 2 left unsorted")
        await flow.undo()
        #expect(flow.problem == nil && flow.position == 0 && flow.cameBack && !flow.canUndo)
        #expect(flow.card?.ids == card.ids && flow.leftPayments == 0 && flow.skipped == 0)
        #expect(try await phone.export() == before)
    }

    @Test func theLastCardLeftCanBeUndoneToo() async throws {
        let (phone, store) = try await L.imported()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        await flow.card?.sort(try await L.name("household", phone))
        await flow.leave()
        #expect(flow.isFinished && flow.card == nil && flow.canUndo && flow.lastSaved == 1)
        #expect(flow.summaryTitle == "2 payments sorted")
        #expect(flow.summaryLine == "From 1 name, 1 left unsorted. Nothing more to go through.")
        await flow.undo()
        #expect(flow.position == 1 && flow.card?.group.name == L.kiosk && flow.sortedPayments == 2, "only the last one")
        #expect(try await L.sources(L.ids(L.kiosk, in: phone), in: phone) == [.none])
        await flow.leave()
        await flow.leave()                                  // no card any more: nothing happens
        #expect(flow.outcomes == [.sorted(payments: 2), .left(payments: 1)])

        // Once those have a category too, everything is sorted.
        _ = try await store.switchCategory(ids: try await L.ids(L.kiosk, in: phone), to: try await L.name("groceries", phone))
        #expect(flow.summaryLine == "From 1 name, 1 left unsorted. Everything is sorted.")
    }

    @Test func aNamesNextPaymentComesUpAndTakesTheEarlierOnesAlong() async throws {
        let (phone, store) = try await L.imported()
        let earlier = try await L.leave(L.shop, in: phone, store)
        _ = try await phone.importFiles([PhoneTest.vrBank([newcomer, ("21.10.2025", L.shop, "Retoure", 700)], name: "next.csv")])
        await store.reload()
        let before = try await phone.export()
        let new = try await L.payment("Einkauf neu", in: phone).id
        let group = try #require(store.quickSortGroups.first { $0.ids == [new] })
        #expect(group.count == 1 && group.cents == 300, "the card is about the new payment")
        let flow = QuickSortFlow(store: store, groups: [group])
        let card = try #require(flow.card)
        #expect(card.ids == [new] && card.leftIDs == earlier, "over every month, not the refund's side")
        let refund = try #require(store.quickSortGroups.first { $0.nameKey == group.nameKey && $0.side == .income })
        #expect(QuickSort.left(with: refund, in: store.dashboard).isEmpty)

        await card.sort(try await L.name("household", phone))
        #expect(card.saveError == nil && flow.sortedPayments == 3 && flow.isFinished)
        #expect(try await L.sources(earlier, in: phone) == [.single])
        #expect(try await L.sources([new], in: phone) == [.manual])
        await flow.undo()
        #expect(try await phone.export() == before, "one undo for all of them")
        #expect(flow.card?.leftIDs == earlier)
    }

    @Test func aBarePaymentServiceStaysAlone() async throws {
        let paypal = PaymentServiceNameTests.paypal
        let (phone, store) = try await L.imported([
            ("01.10.2025", paypal, "PP.1001.PP . Guthaben", -1_000),
            ("02.10.2025", paypal, "PP.1002.PP . Guthaben", -2_000),
        ])
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        let first = try #require(flow.card)
        #expect(first.group.isAlone)
        await flow.leave()
        #expect(try await phone.ledger.payments().filter { $0.categorySource == .left }.map(\.id) == Array(first.ids))
        let second = try #require(flow.card)
        #expect(second.ids != first.ids && second.leftIDs.isEmpty)
        await second.sort(try await L.name("household", phone))
        #expect(try await L.sources(first.ids, in: phone) == [.left])
    }

    @Test func whatChangedMeanwhileIsNotLeft() async throws {
        let (phone, store) = try await L.imported()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        let card = try #require(flow.card), sorted = try #require(card.ids.first)
        try await phone.ledger.setCategory(sorted, category: "household", source: .manual)
        let before = try await phone.export()
        await flow.leave()
        #expect(flow.problem == "The payments changed meanwhile. Try again.")
        #expect(try await phone.export() == before && flow.position == 0 && !flow.canUndo && flow.canSkip)
        #expect(flow.card?.ids == card.ids.subtracting([sorted]), "the card shows what is still to sort")
        await flow.leave()
        #expect(flow.problem == nil && flow.outcomes == [.left(payments: 1)])
        #expect(try await phone.ledger.allStoredPayment(sorted)?.category == "household")
    }

    /// Nothing of the card is left to sort when it was all left unsorted elsewhere: it passes by itself.
    @Test func aCardLeftElsewherePasses() async throws {
        let (phone, store) = try await L.imported()
        let flow = QuickSortFlow(store: store), other = QuickSortFlow(store: store)
        await flow.prepare()
        flow.skip()
        #expect(other.card?.group.name == L.shop)
        await flow.leave()
        other.skip()
        #expect(other.outcomes == [.skipped, .gone] && other.isFinished)
        #expect(try await L.sources(L.ids(L.kiosk, in: phone), in: phone) == [.left])
    }

    @Test func theListsCardGoesWhenNothingIsToGoThrough() async throws {
        let (phone, store) = try await L.imported()
        let route = store.route(category: CategoryName.uncategorised, side: .expenses, scope: .month("2025-10"))
        #expect(store.offersQuickSort(on: route))
        try await L.leave(L.shop, in: phone, store)
        #expect(!store.offersQuickSort(on: route), "only single payments are to sort")
        try await L.leave(L.kiosk, in: phone, store)
        #expect(!store.offersQuickSort(on: route) && store.quickSortGroups.isEmpty)
        #expect(store.paymentList(route).rows.count == 2, "they are all still there")
        #expect(QuickSortRest(tally: store.quickSortTally, dashboard: store.dashboard) == .unsorted)
    }

    /// As the offer after an import: what comes in is still being sorted.
    @Test func theListsCardWaitsForAnImport() async throws {
        let (phone, store) = try await L.imported()
        let imports = ImportStore(dashboard: store, background: PhoneActivity(), bannerScheduler: ImportTestTimer().schedule)
        let route = store.route(category: CategoryName.uncategorised, side: .expenses, scope: .month("2025-10"))
        #expect(store.offersQuickSort(on: route))
        let storing = TestSuspension()
        phone.beforeStore = { try await storing.sleep() }
        imports.debugImport([PhoneTest.vrBank([newcomer], name: "next.csv")])
        let importing = Task { await imports.importAndWait() }
        await storing.entered()
        #expect(imports.isBusy && !store.offersQuickSort(on: route))
        phone.beforeStore = nil
        storing.release()
        await importing.value
        #expect(!imports.isBusy && store.offersQuickSort(on: route), "back once it is done")
        #expect(store.quickSortGroups.first?.count == 3)
    }

    // MARK: the list

    private func row(_ id: String, day: Int, amount: Double, key: String, left: Bool = false) -> TransactionRow {
        var transaction = Transaction(id: id, date: String(format: "2025-10-%02d", day), day: day, month: "2025-10", amount: amount,
                                      categoryName: CategoryName.uncategorised, tags: [], place: "Shop " + key, city: "",
                                      categoriesIn: [CategoryName.uncategorised], incomeBuckets: [])
        transaction.nameKey = key
        if left { transaction.leftUnsorted = true }
        return TransactionRow(transaction: transaction, tagged: false)
    }

    /// Shop a has payments in both parts, on days they share.
    private var mixed: [TransactionRow] {
        [row("a4", day: 9, amount: -4, key: "a"), row("l2", day: 9, amount: -20, key: "a", left: true),
         row("b1", day: 9, amount: -1, key: "b"), row("a3", day: 5, amount: -3, key: "a"),
         row("l1", day: 5, amount: -10, key: "a", left: true), row("l3", day: 5, amount: -30, key: "c", left: true)]
    }

    @Test func theLeftOnesFollowWithTheirOwnDays() throws {
        let list = PaymentList(rows: mixed, dividesLeft: true) { _ in false }
        #expect(list.parts.map(\.leftUnsorted) == [false, true])
        #expect(list.parts.map { $0.rows.map(\.id) } == [["a4", "b1", "a3"], ["l2", "l1", "l3"]])
        #expect(list.rows.map(\.id) == ["a4", "b1", "a3", "l2", "l1", "l3"], "one order, as the page shows them")
        #expect(list.entries.map(\.id) == list.rows.map(\.id), "a slide selects in that order")
        #expect(list.parts[0].dayTotals == ["2025-10-09": -5], "each part's days add up its own payments")
        #expect(list.parts[1].dayTotals == ["2025-10-05": -40])
        #expect(list.total == ListTotal(amount: -68, payments: 6), "the page's figure covers both")
        #expect(list.sumKeys == ["a"] && list.canSum && !list.allSummed)
    }

    @Test func aNameAddsUpWithinItsPart() throws {
        let list = PaymentList(rows: mixed, dividesLeft: true) { $0 == "a" }
        // As in every list, a sum stands at the last of its payments.
        #expect(list.entries.map(\.id) == ["b1", "sum:a", "sum-left:a", "l3"])
        #expect(Set(list.entries.map(\.id)).count == list.entries.count, "no id twice, though the name is")
        let sums = list.entries.compactMap { if case let .summed(sum) = $0 { sum } else { nil } }
        #expect(sums.map(\.total) == [-7, -30] && sums.map(\.leftUnsorted) == [false, true])
        #expect(sums.map(\.key) == ["a", "a"], "Separate and Add up are about the name")
        #expect(list.parts.allSatisfy { !$0.headsDays } && list.allSummed)
        #expect(list.total == ListTotal(amount: -68, payments: 6))
        // One payment to sort and one left are no sum.
        let single = PaymentList(rows: [row("a1", day: 3, amount: -1, key: "a"), row("l1", day: 2, amount: -2, key: "a", left: true)],
                                 dividesLeft: true) { _ in true }
        #expect(!single.canSum && single.entries.map(\.id) == ["a1", "l1"])
    }

    @Test func aListWithNothingLeftIsOnePart() {
        let rows = mixed.filter { $0.transaction.leftUnsorted != true }
        let list = PaymentList(rows: rows, dividesLeft: true) { _ in false }
        #expect(list.parts.count == 1 && list.parts[0].leftUnsorted == false && list.rows.map(\.id) == rows.map(\.id))
        let only = PaymentList(rows: mixed.filter { $0.transaction.leftUnsorted == true }, dividesLeft: true) { _ in false }
        #expect(only.parts.map(\.leftUnsorted) == [true], "the heading shows without anything to sort above it")
        #expect(PaymentList(rows: mixed) { _ in false }.parts.count == 1, "any other list stays one")
        #expect(PaymentList.empty.parts.isEmpty && PaymentList.empty.rows.isEmpty)
    }

    @Test(arguments: [DashboardSide.expenses, .income]) func theStoresListHasBothParts(side: DashboardSide) async throws {
        let sign = side == .income ? -1 : 1
        let (phone, store) = try await L.imported((L.rows + [newcomer]).map { ($0.0, $0.1, $0.2, $0.3 * sign) })
        let route = store.route(category: CategoryName.uncategorised, side: side, scope: .month("2025-10"))
        let before = store.paymentList(route)
        #expect(before.parts.count == 1 && before.rows.count == 3)
        let october = try await L.payment("Einkauf Oktober", in: phone).id
        _ = try await store.leaveUnsorted(ids: [october])
        let list = store.paymentList(route)
        #expect(list.parts.map(\.leftUnsorted) == [false, true] && list.parts[1].rows.map(\.id) == [october])
        #expect(list.total == before.total && Set(list.rows.map(\.id)) == Set(before.rows.map(\.id)))
        var selection = PaymentSelection(route: route)
        selection.toggleAll(in: store)
        #expect(selection.ids.count == 3 && selection.allTicked(in: store), "All covers both parts")

        // Sorting it there works as on any row, and the part goes.
        _ = try await store.switchCategory(ids: [october], to: try await L.name("household", phone))
        #expect(store.paymentList(route).parts.map(\.leftUnsorted) == [false])
    }

    /// Under a category it also has as an extra one, a payment left unsorted stands with the others.
    @Test func onlyNotSortedsListIsDivided() async throws {
        let (phone, store) = try await L.imported()
        let left = try await L.leave(L.shop, in: phone, store)
        let first = try #require(left.first)
        try await phone.ledger.setCategory(first, category: nil, extras: ["household"], source: .manual)
        #expect(try await L.sources(left, in: phone) == [.left], "an extra category gives it none of its own")
        await store.reload()
        let month = try #require(store.dashboard?.transactions.first { $0.id == first }?.month)
        let list = store.paymentList(category: try await L.name("household", phone), month: month, side: .expenses)
        #expect(list.rows.map(\.id) == [first] && list.parts.map(\.leftUnsorted) == [false])
    }

    /// What receipts account for of a withdrawal goes where the withdrawal is.
    @Test func aCoveredRowGoesWithItsWithdrawal() async throws {
        let (phone, store) = try await L.imported([("02.10.2025", "Geldautomat Fiktivbank", "Bargeldauszahlung", -10_000),
                                                   ("05.10.2025", L.kiosk, "Einkauf", -500)])
        let withdrawal = try await L.payment("Bargeldauszahlung", in: phone)
        try #require(withdrawal.category == nil)
        _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 4, date: "2025-10-12", what: "Basar",
                                                        category: "household"))
        await store.reload()
        let covered = try #require(store.dashboard?.transactions.first { $0.coveredBy != nil })
        #expect(covered.categoryName == CategoryName.uncategorised && covered.leftUnsorted == nil)
        _ = try await store.leaveUnsorted(ids: [withdrawal.id])
        let list = store.paymentList(category: CategoryName.uncategorised, month: "2025-10", side: .expenses)
        #expect(list.parts.map(\.leftUnsorted) == [false, true])
        #expect(Set(list.parts[1].rows.map(\.id)) == [withdrawal.id, covered.id])
    }

    // MARK: words

    @Test func theWordsInBothLanguages() {
        #expect(QuickSortWording.leave() == "Leave unsorted" && QuickSortWording.leave(language: .german) == "Nicht sortieren")
        #expect(QuickSortWording.leftHeading() == "Left unsorted")
        #expect(QuickSortWording.leftHeading(language: .german) == "Bewusst nicht sortiert")
        #expect(QuickSortWording.spokenLeave(3) == "Leave unsorted, 3 payments")
        #expect(QuickSortWording.spokenLeave(1, language: .german) == "Nicht sortieren, 1 Buchung")

        func line(_ count: Int, _ left: Int, _ remembers: Bool, _ language: AppLanguage = .english) -> String {
            QuickSortWording.tapLine(count, left: left, alone: false, remembers: remembers, language: language)
        }
        #expect(line(3, 5, true) == "Sort all 3 and the 5 left unsorted, and remember the name.")
        #expect(line(1, 5, true) == "Sort this payment and the 5 left unsorted, and remember the name.")
        #expect(line(3, 1, true) == "Sort all 3 and the one left unsorted, and remember the name.")
        #expect(line(3, 5, false) == "Sort all 3 and the 5 left unsorted.")
        #expect(line(1, 1, false) == "Sort this payment and the one left unsorted.")
        #expect(line(3, 0, true) == "Sort all 3 and remember the name.")
        #expect(line(3, 5, true, .german) == "Sortier alle 3 und die 5 bewusst nicht sortierten, und merk dir den Namen.")
        #expect(line(1, 1, true, .german) == "Sortier diese Buchung und die eine bewusst nicht sortierte, und merk dir den Namen.")
        #expect(line(1, 5, false, .german) == "Sortier diese Buchung und die 5 bewusst nicht sortierten.")

        func end(_ names: Int, _ skipped: Int, _ left: Int, _ rest: QuickSortRest, _ language: AppLanguage = .english) -> String {
            QuickSortWording.summaryLine(names: names, skipped: skipped, leftUnsorted: left, rest: rest, language: language)
        }
        #expect(end(9, 3, 5, .toSort) == "From 9 names, 3 skipped, 5 left unsorted")
        #expect(end(9, 3, 5, .toSort, .german) == "Von 9 Namen, 3 übersprungen, 5 bewusst nicht sortiert")
        #expect(end(9, 0, 5, .unsorted) == "From 9 names, 5 left unsorted. Nothing more to go through.")
        #expect(end(9, 0, 5, .unsorted, .german) == "Von 9 Namen, 5 bewusst nicht sortiert. Es gibt nichts mehr durchzugehen.")
        #expect(end(9, 0, 0, .nothing) == "From 9 names. Everything is sorted.")
        #expect(end(0, 0, 0, .unsorted) == "Nothing more to go through.")
    }
}
