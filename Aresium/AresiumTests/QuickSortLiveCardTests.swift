import Foundation
import SwiftUI
import Testing
@testable import Aresium

/// A quick sort card shows its payments as they are now, and its choice counts only for what it shows.
@MainActor
@Suite(.serialized)
struct QuickSortLiveCardTests {
    private typealias L = LeftUnsorted
    private static let tryAgain = "The payments changed meanwhile. Try again."

    /// The ways a card's choice is made.
    nonisolated enum Way: CaseIterable, Sendable { case tile, fromTheOtherSide, newCategory, nameOfOneNotTicked, leave }

    /// What can happen to a card's payments while it shows.
    nonisolated enum Change: CaseIterable, Sendable { case oneSorted, oneRenamed, oneLeft, moneyPaidBack, theLeftOneSorted }

    private struct Opened {
        let phone: PhoneBackend
        let store: DashboardStore
        let flow: QuickSortFlow
        let august, september, october, refund: String
    }

    /// The flow at the shop's card: September and October to sort, August left unsorted before.
    private func opened() async throws -> Opened {
        let (phone, store) = try await L.imported([
            ("02.08.2025", L.shop, "Einkauf August", -1_500),
            ("02.09.2025", L.shop, "Einkauf September", -1_000),
            ("02.10.2025", L.shop, "Einkauf Oktober", -2_000),
            ("05.10.2025", L.kiosk, "Einkauf", -500),
            ("06.10.2025", "Erika Beispiel", "Anteil", 700),
        ], chosen: ["groceries", "household", "salary"])
        let august = try await L.payment("Einkauf August", in: phone).id
        _ = try await store.leaveUnsorted(ids: [august])
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        let opened = Opened(phone: phone, store: store, flow: flow, august: august,
                            september: try await L.payment("Einkauf September", in: phone).id,
                            october: try await L.payment("Einkauf Oktober", in: phone).id,
                            refund: try await L.payment("Anteil", in: phone).id)
        let card = try #require(flow.card)
        try #require(card.ids == [opened.september, opened.october] && card.leftIDs == [august] && card.group.cents == 3_000)
        return opened
    }

    private func choose(_ way: Way, _ opened: Opened) async throws {
        let card = try #require(opened.flow.card)
        switch way {
        case .tile:
            await card.sort(try await L.name("household", opened.phone))
        case .fromTheOtherSide:
            let salary = try await L.name("salary", opened.phone)
            try #require(card.otherSideChoices.contains { $0.name == salary })
            await card.sortFromOtherSide(salary)
        case .newCategory, .nameOfOneNotTicked:
            card.beginNewCategory()
            card.newCategory.name = way == .newCategory ? "Fiktives Hobby" : "Pets"
            await card.createAndSort()
        case .leave:
            await opened.flow.leave()
        }
        #expect(card.saveError == nil && card.newCategory.problem == nil)
    }

    // MARK: only what it shows

    /// The change is in the ledger only: the dashboard the card was made from doesn't know it yet.
    @Test(arguments: Way.allCases, Change.allCases)
    func aCardThatIsNoLongerTrueSavesNothingAndComesAgain(_ way: Way, _ change: Change) async throws {
        let opened = try await opened()
        let phone = opened.phone, flow = opened.flow, old = try #require(flow.card)
        switch change {
        case .oneSorted: try await phone.ledger.setCategory(opened.september, category: "groceries", source: .manual)
        case .oneRenamed: _ = try await phone.rename(id: opened.september, name: "Fiktiver Hofladen", scope: .payment)
        case .oneLeft: _ = try await phone.leaveUnsorted(ids: [opened.september])
        case .moneyPaidBack: _ = try await phone.setPayback(from: opened.refund, to: opened.september, amount: 7)
        case .theLeftOneSorted: try await phone.ledger.setCategory(opened.august, category: "groceries", source: .manual)
        }
        let before = try await phone.export()
        try await choose(way, opened)
        #expect(flow.problem == Self.tryAgain)
        #expect(try await phone.export() == before, "no payment, category or learned name")
        #expect(flow.outcomes.isEmpty && !flow.canUndo && flow.canLeave && flow.canUseTiles)

        let card = try #require(flow.card)
        #expect(card !== old && card.group.name == L.shop)
        switch change {
        case .oneSorted, .oneRenamed: #expect(card.ids == [opened.october] && card.leftIDs == [opened.august])
        case .oneLeft: #expect(card.ids == [opened.october] && card.leftIDs == [opened.august, opened.september])
        case .moneyPaidBack: #expect(card.ids == old.ids && card.leftIDs == old.leftIDs && card.group.cents == 2_300)
        case .theLeftOneSorted: #expect(card.ids == old.ids && card.leftIDs.isEmpty)
        }
        #expect(card.group.count == card.ids.count)

        // What it shows now can be sorted or left.
        try await choose(way, opened)
        #expect(flow.problem == nil && flow.outcomes.count == 1 && flow.canUndo)
        let sources = try await L.sources(card.ids, in: phone)
        #expect(sources == [way == .leave ? .left : .manual])
    }

    @Test(arguments: Way.allCases) func aChangeElsewhereRefusesNothing(_ way: Way) async throws {
        let opened = try await opened()
        let kiosk = try #require(try await L.ids(L.kiosk, in: opened.phone).first)
        try await opened.phone.ledger.setCategory(kiosk, category: "groceries", source: .manual)
        try await choose(way, opened)
        #expect(opened.flow.problem == nil && opened.flow.canUndo)
        #expect(opened.flow.outcomes == [way == .leave ? .left(payments: 2) : .sorted(payments: 3)])
        #expect(try await opened.phone.ledger.allStoredPayment(kiosk)?.category == "groceries")
    }

    /// A payment of the shop comes in under another spelling while the card shows. The shop now shows that newer name and is
    /// grouped under it, but the card's own payments are the same: the choice counts. The newcomer waits for its own card.
    @Test(arguments: Way.allCases) func aNewcomerInAnotherSpellingRefusesNothing(_ way: Way) async throws {
        let opened = try await opened()
        let spelling = L.shop + " Nord", card = try #require(opened.flow.card)
        _ = try await opened.phone.importFiles([PhoneTest.vrBank([("20.10.2025", spelling, "Einkauf neu", -300)], name: "next.csv")])
        await opened.store.reloadAfterImport()
        let now = try #require(opened.store.quickSortGroups.first { card.ids.isSubset(of: $0.ids) })
        try #require(now.count == 3 && now.name == spelling && now.nameKey != card.group.nameKey)
        try await choose(way, opened)
        #expect(opened.flow.problem == nil && opened.flow.canUndo)
        #expect(opened.flow.outcomes == [way == .leave ? .left(payments: 2) : .sorted(payments: 3)])
        let newcomer = try await L.payment("Einkauf neu", in: opened.phone)
        #expect(newcomer.category == nil && newcomer.categorySource == .none)
    }

    /// Two spellings share a card until a third one comes in, which makes two shops of them. The tile sorts what the card shows
    /// and leaves the newcomer: the card can't stand for both shops.
    @Test func aNewcomerThatDividesTheCardIsLeftAlone() async throws {
        let (phone, store) = try await L.imported([
            ("02.09.2025", L.shop, "Einkauf September", -1_000),
            ("02.10.2025", L.shop + " Nord", "Einkauf Oktober", -2_000),
        ])
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        let card = try #require(flow.card)
        try #require(card.ids.count == 2)
        _ = try await phone.importFiles([PhoneTest.vrBank([("20.10.2025", L.shop + " Ostpassage", "Einkauf neu", -300)], name: "next.csv")])
        await store.reloadAfterImport()
        let keys = Set((store.dashboard?.transactions ?? []).filter { card.ids.contains($0.id) }.map(\.nameKey))
        try #require(keys.count == 2)
        await card.sort(try await L.name("household", phone))
        #expect(flow.problem == nil && card.saveError == nil && flow.outcomes == [.sorted(payments: 2)])
        #expect(try await L.sources(card.ids, in: phone) == [.manual])
        #expect(try await L.payment("Einkauf neu", in: phone).category == nil)
    }

    /// The card shows the name of a newer payment that is sorted already. A third spelling comes in and counts the card's own
    /// payments to its shop: they are sorted, and the newcomer, of a shop the card never showed, is not.
    @Test func aNewcomerThatTakesTheCardToAnotherShopIsLeftAlone() async throws {
        let (phone, store) = try await L.imported([
            ("02.08.2025", L.shop, "Einkauf August", -1_500),
            ("02.09.2025", L.shop, "Einkauf September", -1_000),
            ("02.10.2025", L.shop + " Nord", "Einkauf Oktober", -2_000),
        ])
        let nord = try await L.payment("Einkauf Oktober", in: phone).id
        try await phone.ledger.setCategory(nord, category: "groceries", source: .single)
        await store.reload()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        let card = try #require(flow.card)
        try #require(card.ids.count == 2 && !card.ids.contains(nord))
        _ = try await phone.importFiles([PhoneTest.vrBank([("20.10.2025", L.shop + " Ostpassage", "Einkauf neu", -300)], name: "next.csv")])
        await store.reloadAfterImport()
        let keys = Set((store.dashboard?.transactions ?? []).filter { card.ids.contains($0.id) }.map(\.nameKey))
        try #require(keys.count == 1 && keys != [card.group.nameKey])
        await card.sort(try await L.name("household", phone))
        #expect(flow.problem == nil && card.saveError == nil && flow.outcomes == [.sorted(payments: 2)])
        #expect(try await L.payment("Einkauf neu", in: phone).category == nil)
    }

    /// The person gives the whole shop another name: the card comes again under it.
    @Test(arguments: [Way.tile, .leave]) func aNameThePersonGivesTheShopRefuses(_ way: Way) async throws {
        let opened = try await opened()
        _ = try await opened.store.rename(ids: [opened.september], to: "Fiktiver Hofladen", scope: .shops)
        let before = try await opened.phone.export()
        try await choose(way, opened)
        #expect(opened.flow.problem == Self.tryAgain && opened.flow.outcomes.isEmpty)
        #expect(try await opened.phone.export() == before)
        #expect(opened.flow.card?.title == "Fiktiver Hofladen" && opened.flow.card?.ids == [opened.september, opened.october])
    }

    /// Something is saved between the look at the card and its own save: it is looked at again.
    @Test(arguments: [true, false]) func aSaveInBetweenIsLookedAtToo(touchesTheCard: Bool) async throws {
        let opened = try await opened()
        let card = try #require(opened.flow.card)
        let other = touchesTheCard ? opened.september : try #require(try await L.ids(L.kiosk, in: opened.phone).first)
        var tries = 0
        func leave() async throws -> BatchChangeResult {
            try await card.whileShown { revision in
                tries += 1
                if tries == 1 { try await opened.phone.ledger.setCategory(other, category: "groceries", source: .manual) }
                return try await opened.store.leaveUnsorted(ids: card.ids, expectedRevision: revision)
            }
        }
        if touchesTheCard {
            await #expect(throws: BatchChangeError.changed) { _ = try await leave() }
            #expect(tries == 1)
            #expect(try await L.sources([opened.october], in: opened.phone) == [.none])
        } else {
            #expect(try await leave().changed.total == 2)
            #expect(tries == 2)
        }
        #expect(try await opened.phone.ledger.allStoredPayment(other)?.category == "groceries")
    }

    /// Another card, or the end, comes instead: there is nothing to try again.
    @Test(arguments: [Way.tile, .leave], [false, true])
    func theNextCardComesWhenNothingIsLeftOfIt(_ way: Way, orTheEnd: Bool) async throws {
        let opened = try await opened()
        var sorted: Set<String> = [opened.september, opened.october]
        if orTheEnd { sorted.formUnion(try await L.ids(L.kiosk, in: opened.phone).union([opened.refund])) }
        for id in sorted { try await opened.phone.ledger.setCategory(id, category: "groceries", source: .manual) }
        let before = try await opened.phone.export()
        try await choose(way, opened)
        let flow = opened.flow
        #expect(flow.problem == "The payments changed meanwhile." && !flow.canUndo)
        #expect(try await opened.phone.export() == before)
        if orTheEnd {
            #expect(flow.outcomes == [.gone, .gone, .gone] && flow.isFinished && flow.card == nil)
        } else {
            #expect(flow.outcomes == [.gone] && flow.card != nil && flow.card?.group.name != L.shop)
            flow.skip()
            #expect(flow.problem == nil, "the line goes with the next tap")
        }
    }

    /// A name Aresium doesn't have is made before the card is sorted. When something else changes the card right then, the
    /// category stays, and the same name leads to it the next time.
    @Test func aMadeCategoryStaysWhenItsCardIsRefusedAndIsNotMadeTwice() async throws {
        let opened = try await opened()
        let phone = opened.phone, flow = opened.flow
        func own() async throws -> [String] { try await phone.categories().chosen.map(\.id).filter(ChosenCategory.isCustom) }
        var changes = 0
        phone.beforeWork = { work in
            guard work == .dashboard, changes == 0 else { return }
            changes += 1
            try await phone.ledger.setCategory(opened.september, category: "groceries", source: .manual)
        }
        try await choose(.newCategory, opened)
        phone.beforeWork = nil
        let made = try await own()
        #expect(changes == 1 && made.count == 1)
        #expect(flow.problem == Self.tryAgain && flow.outcomes.isEmpty && flow.card?.ids == [opened.october])
        #expect(try await L.sources([opened.october], in: phone) == [.none])

        try await choose(.newCategory, opened)
        #expect(flow.problem == nil && flow.outcomes == [.sorted(payments: 2)] && flow.canUndo, "with the one left before")
        #expect(try await own() == made)
        #expect(try await phone.ledger.allStoredPayment(opened.october)?.category == made.first)
    }

    // MARK: as its turn comes

    @Test func aCardCountsWhatCameInBeforeItsTurn() async throws {
        let (phone, store) = try await L.imported()
        let flow = QuickSortFlow(store: store)
        _ = try await phone.importFiles([PhoneTest.vrBank([("20.10.2025", L.kiosk, "Einkauf spät", -300)], name: "next.csv")])
        await store.reloadAfterImport()
        flow.skip()
        let card = try #require(flow.card)
        #expect(card.group.name == L.kiosk && card.group.count == 2 && card.group.cents == 800)
        #expect(try await card.ids == L.ids(L.kiosk, in: phone))
    }

    @Test func aCardHasTheNameItsPaymentsHaveByItsTurn() async throws {
        let (phone, store) = try await L.imported()
        let flow = QuickSortFlow(store: store)
        let kiosk = try await L.ids(L.kiosk, in: phone)
        _ = try await store.rename(ids: kiosk, to: "Fiktiver Hofladen", scope: .payments)
        flow.skip()
        #expect(flow.card?.title == "Fiktiver Hofladen" && flow.card?.ids == kiosk)
    }

    // MARK: saved, whatever comes after

    /// The save went through and only the numbers could not be read again: it counts, and so does its undo.
    @Test(arguments: [Way.tile, .leave]) func aSavedChoiceCountsThoughTheNumbersCannotBeRead(_ way: Way) async throws {
        let opened = try await opened()
        let before = try await opened.phone.export()
        opened.phone.beforeRefresh = { throw BatchChangeError.changed }
        try await choose(way, opened)
        let flow = opened.flow
        #expect(flow.problem == nil && flow.canUndo && flow.card?.group.name != L.shop)
        #expect(flow.outcomes == [way == .leave ? .left(payments: 2) : .sorted(payments: 3)])
        #expect(try await L.sources([opened.september, opened.october], in: opened.phone) == [way == .leave ? .left : .manual])
        await flow.undo()
        #expect(flow.problem == nil && flow.position == 0 && flow.card?.ids == [opened.september, opened.october])
        opened.phone.beforeRefresh = nil
        #expect(try await opened.phone.export() == before)
    }

    /// The same for a payment of the name that came in while the card showed, which a tile takes along in a second save.
    @Test func theNewcomerCountsThenToo() async throws {
        let opened = try await opened()
        _ = try await opened.phone.importFiles([PhoneTest.vrBank([("20.10.2025", L.shop, "Einkauf neu", -300)], name: "next.csv")])
        await opened.store.reloadAfterImport()
        opened.phone.beforeRefresh = { throw BatchChangeError.changed }
        try await choose(.tile, opened)
        opened.phone.beforeRefresh = nil
        #expect(opened.flow.outcomes == [.sorted(payments: 4)])
        #expect(try await L.payment("Einkauf neu", in: opened.phone).category == "household")
    }

    // MARK: the end

    @Test func anUndoRefusedAtTheEndSaysWhy() async throws {
        let (phone, store) = try await L.imported()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        await flow.card?.sort(try await L.name("household", phone))
        await flow.leave()
        try #require(flow.isFinished && flow.canUndo)
        let shown = try ShownView(QuickSortSheet(flow: flow, palette: Palette(theme: .light)))
        defer { shown.close() }
        try await shown.wait("the end") { shown.control(id: "quickSortEndDone") != nil }
        #expect(shown.control(id: "quickSortProblem") == nil)

        try await phone.choose("rent")
        await flow.undo()
        #expect(flow.isFinished && flow.problem == "Cannot undo because the data changed.")
        try await shown.wait("the line") { shown.control(id: "quickSortProblem") != nil }
        #expect(shown.control(id: "quickSortProblem")?.accessibilityLabel == flow.problem)
        #expect(flow.outcomes == [.sorted(payments: 2), .left(payments: 1)], "nothing is undone")
    }
}
