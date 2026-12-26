import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.serialized)
struct QuickSortSuggestionTests {
    private static let rows = [("05.08.2025", "FIKTIV TIERBEDARF FIKTIVSTADT", "Einkauf", -3_000), ("05.09.2025", "FIKTIV TIERBEDARF FIKTIVSTADT", "Einkauf", -3_100),
                               ("05.10.2025", "FIKTIV TIERBEDARF FIKTIVSTADT", "Einkauf", -3_200),
                               ("06.10.2025", "LUMORA DROGERIE FIKTIVSTADT", "Einkauf", -1_900), ("07.10.2025", "LUMORA DROGERIE FIKTIVSTADT", "Einkauf", -1_800),
                               ("08.10.2025", "Fiktiva Muster", "Danke", -1_000), ("09.10.2025", "Fiktiva Muster", "Danke nochmal", -1_100)]

    private func setup(chosen: [String] = ["groceries", "salary"], _ rows: [(String, String, String, Int)] = rows)
        async throws -> (PhoneBackend, DashboardStore) {
        let phone = try await PhoneCountingTests.backend(chosen: chosen)
        _ = try await phone.importFiles([PhoneTest.vrBank(rows)])
        let store = DashboardStore(phone: phone)
        await store.reload()
        return (phone, store)
    }

    // MARK: the sorting

    @Test func theFirstTileIsWhatAresiumWouldChoose() async throws {
        let (phone, store) = try await setup()
        let flow = QuickSortFlow(store: store)
        #expect(flow.card?.suggested == nil && !flow.isPrepared, "the tiles wait")
        await flow.prepare()
        #expect(flow.isPrepared)
        let card = try #require(flow.card)
        #expect(card.title.contains("FIKTIV TIERBEDARF") && card.suggested == "Pets")
        #expect(card.choices.first?.name == "Pets" && card.shownChoices.filter { $0.name == "Pets" }.count == 1)
        #expect(card.choices.first?.icon == phone.catalog?.look("pets").icon, "its own look, though it isn't ticked")
        #expect(card.choices.contains { $0.name == "Groceries" } && !phone.summary.chosen.contains { $0.id == "pets" })
        // A person no list knows: no tile more.
        flow.skip(); flow.skip()
        #expect(flow.card?.title == "Fiktiva Muster" && flow.card?.suggested == nil)
        #expect(flow.card?.choices.first?.name != "Pets")
    }

    @Test func oneTapTicksItAndSortsAndUndoTakesBothBack() async throws {
        let (phone, store) = try await setup()
        let before = try await phone.ledger.batchSnapshot()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        try await #require(flow.card).sort("Pets")
        #expect(flow.problem == nil && flow.sortedPayments == 3 && flow.position == 1)
        let list = try await phone.categories()
        #expect(list.isChosen("pets") && list.chosen.last?.id == "pets" && phone.summary.chosen.map(\.id) == ["groceries", "salary", "pets"])
        #expect(try await phone.paymentCount(in: "pets") == 3)
        let learned = try await phone.ledger.learned()
        #expect(learned.values.contains("pets"), "and the name is learned")
        #expect(store.dashboard?.categories.contains { $0.name == "Pets" } == true)

        await flow.undo()
        #expect(flow.problem == nil && flow.position == 0 && flow.card?.suggested == "Pets", "the card is back with its suggestion")
        let after = try await phone.ledger.batchSnapshot()
        #expect(after == before, "list, payments and learned names as before")
        #expect(phone.summary.chosen.map(\.id) == ["groceries", "salary"])
        // And again, now kept.
        try await #require(flow.card).sort("Pets")
        #expect(try await phone.paymentCount(in: "pets") == 3)
    }

    /// Ticked but not sorted yet (an earlier card's tap ticked it): the same tile, first and marked, and nothing is ticked twice.
    @Test func aTickedOneIsMovedToTheFront() async throws {
        let (phone, store) = try await setup()
        try await phone.ledger.choose("drugstore")
        try await phone.refresh()
        await store.reloadAfterTransactionChange()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        flow.skip()
        let card = try #require(flow.card)
        #expect(card.title.contains("LUMORA DROGERIE") && card.suggested == "Drugstore" && card.choices.first?.name == "Drugstore")
        #expect(card.choices.filter { $0.name == "Drugstore" }.count == 1)
        await card.sort("Drugstore")
        let drugstore = try await phone.paymentCount(in: "drugstore")
        #expect(drugstore == 2 && phone.summary.chosen.filter { $0.id == "drugstore" }.count == 1)
        await flow.undo()
        #expect(phone.summary.chosen.contains { $0.id == "drugstore" }, "it was ticked before, so it stays")
    }

    /// Its name typed as a new category is the same choice, in either language and whether its tile shows or not.
    @Test(arguments: ["Pets", "haustiere"], [true, false])
    func itsNameTypedIsTheSameAsItsTile(_ typed: String, itsTileShows: Bool) async throws {
        let (phone, store) = try await setup()
        let before = try await phone.ledger.batchSnapshot()
        if !itsTileShows { phone.beforeWork = { work in if work == .suggestions { throw BatchChangeError.changed } } }
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        let card = try #require(flow.card)
        try #require(card.suggested == (itsTileShows ? "Pets" : nil) && card.ids.count == 3)
        let observer = await phone.ledger.batchObserver()
        let revision = observer.token.revision
        card.beginNewCategory()
        card.newCategory.name = typed
        await card.createAndSort()
        #expect(observer.token.revision == revision + 1, "ticked and sorted in one save")
        #expect(flow.problem == nil && card.saveError == nil && card.newCategory.problem == nil)
        #expect(flow.outcomes == [.sorted(payments: 3)] && flow.canUndo && flow.progress == "2 of 3, 3 sorted")
        #expect(phone.summary.chosen.map(\.id) == ["groceries", "salary", "pets"])
        let sorted = try await phone.ledger.payments().filter { $0.category == "pets" }
        #expect(Set(sorted.map(\.id)) == card.ids && sorted.allSatisfy { $0.categorySource == .manual })

        await flow.undo()
        #expect(flow.problem == nil && flow.position == 0 && flow.card?.ids == card.ids)
        #expect(try await phone.ledger.batchSnapshot() == before, "the payments, the learned name and the tick")
        #expect(phone.summary.chosen.map(\.id) == ["groceries", "salary"])
    }

    /// The name of one that belongs to the other direction: offered for this one in the same save, and taken back with it.
    @Test func theNameOfOneFromTheOtherSideTicksAndOffersItInOneSave() async throws {
        let (phone, store) = try await setup(chosen: ["groceries"])
        let before = try await phone.ledger.batchSnapshot()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        let card = try #require(flow.card)
        try #require(card.group.side == .spend)
        card.beginNewCategory()
        card.newCategory.name = try #require(phone.catalog?.category("salary")?.name.en)
        await card.createAndSort()
        #expect(flow.problem == nil && card.saveError == nil && flow.outcomes == [.sorted(payments: 3)])
        let list = try await phone.categories()
        #expect(list.isChosen("salary") && list.hasOtherSide("salary"))
        #expect(try await phone.paymentCount(in: "salary") == 3)
        await flow.undo()
        #expect(flow.problem == nil && flow.position == 0)
        #expect(try await phone.ledger.batchSnapshot() == before)
    }

    /// One of Aresium's own unticked between the look at the typed name and its making: made for the card, it is ticked again and
    /// sorts no other shop's payments.
    @Test func makingACategoryOnACardSortsNothingElse() async throws {
        let (phone, store) = try await setup()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        flow.skip(); flow.skip()
        let card = try #require(flow.card)
        try #require(card.title == "Fiktiva Muster")
        card.beginNewCategory()
        card.newCategory.name = "Pets"
        #expect(await card.createCategory(sorting: false) == "Pets")
        #expect(try await phone.categories().isChosen("pets"))
        #expect(try await phone.paymentCount(in: "pets") == 0)
    }

    /// Another tile than the suggestion ticks nothing.
    @Test func anotherTileLeavesTheSuggestionUnticked() async throws {
        let (phone, store) = try await setup()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        try await #require(flow.card).sort("Groceries")
        #expect(phone.summary.chosen.map(\.id) == ["groceries", "salary"])
        #expect(try await phone.paymentCount(in: "groceries") == 3)
    }

    /// The last change wins: an undo after something else was saved is refused and takes nothing back.
    @Test func aLaterChangeKeepsTheTick() async throws {
        let (phone, store) = try await setup()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        try await #require(flow.card).sort("Pets")
        try await phone.choose("rent")
        await flow.undo()
        #expect(flow.problem == "Cannot undo because the data changed.")
        #expect(phone.summary.chosen.map(\.id) == ["groceries", "salary", "pets", "rent"])
        #expect(try await phone.paymentCount(in: "pets") == 3)
    }

    @Test func undoDisablesTilesAndCategoryCreationDisablesUndo() async throws {
        let (phone, store) = try await setup()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        try await #require(flow.card).sort("Pets")
        let next = try #require(flow.card)
        #expect(flow.canUndo && flow.canUseTiles)

        let dashboard = TestSuspension()
        phone.beforeWork = { work in if work == .dashboard { try await dashboard.sleep() } }
        next.newCategory.name = "Fictional crafts"
        let creating = Task { await next.createCategory() }
        await dashboard.entered()
        #expect(next.newCategory.isMaking && !flow.canUndo && !flow.canSkip)
        await flow.undo()
        #expect(flow.position == 1)
        dashboard.release()
        _ = await creating.value

        // Creating a category changes the ledger and makes the old undo stale. Sort the next card first.
        phone.beforeWork = nil
        await next.sort("Groceries")
        phone.beforeWork = { work in if work == .dashboard { try await dashboard.sleep() } }
        let undoing = Task { await flow.undo() }
        await dashboard.entered()
        #expect(flow.isUndoing && !flow.canUseTiles && !flow.canUndo && !flow.canSkip)
        dashboard.release()
        await undoing.value
        #expect(flow.position == 1 && flow.canUseTiles)
    }

    @Test func theMostFrequentResultOfTheCardsDirection() async throws {
        let (phone, _) = try await setup()
        let list = try await phone.categories()
        func suggestion(_ fits: [String], side: CategorySide = .spend, of other: PhoneCategoryList? = nil) -> String? {
            let byID = Dictionary(uniqueKeysWithValues: fits.enumerated().map { ("p\($0.offset)", $0.element) })
            return QuickSort.suggestion(for: Set(byID.keys).union(["without"]), side: side, fits: byID.merging(["other": "rent"]) { a, _ in a },
                                        list: other ?? list)
        }
        #expect(suggestion(["pets", "gifts", "pets"]) == "pets")
        #expect(suggestion(["gifts", "pets"]) == "pets", "as many each: the first in the engine's order")
        #expect(suggestion([]) == nil)
        #expect(suggestion(["groceries", "groceries", "salary"], side: .income) == "salary", "money in isn't offered Groceries")
        #expect(suggestion(["groceries"], side: .income) == nil)
        #expect(suggestion([CategoryCatalog.savings], side: .income) == CategoryCatalog.savings)
        #expect(suggestion(["friends"], side: .income) == "friends", "offered both ways from its tick on")
        let offered = PhoneCategoryList(catalog: list.catalog, chosen: [ChosenCategory(id: "groceries", order: 0, otherSide: true)])
        #expect(suggestion(["groceries"], side: .income, of: offered) == "groceries")
    }

    /// A payment with money paid back linked to it is never suggested a transfer category, as in the automatic sorts.
    @Test func aLinkedPaymentIsNotMeantForATransfer() async throws {
        let phone = try await PhoneCountingTests.backend()
        func payment(_ id: String, _ who: String, _ amount: String, paysBack: [LedgerPayback]? = nil) -> LedgerPayment {
            LedgerPayment(id: id, account: "fictional", source: "bank", externalId: id, bookingDate: "2025-10-05", amount: amount,
                          currency: "EUR", text: "Sparplan", counterparty: who, category: nil, categorySource: .none,
                          extraCategories: [], sequence: Int(id.filter(\.isNumber)) ?? 0, paysBack: paysBack)
        }
        try await phone.ledger.restore(LedgerExport(schema: 10, exported: "2025-10-30",
            accounts: [LedgerAccount(id: "fictional", name: "Fictional bank")],
            payments: [payment("p1", "Quarz Sparkonto", "-50.00"), payment("p2", "Quarz Sparkonto", "-50.00"),
                       payment("p3", "Erika Beispiel", "20.00", paysBack: [LedgerPayback(payment: "p2", amount: "20.00")])],
            categories: [ChosenCategory(id: "groceries", order: 0)], learned: [], layouts: [], receipts: [], nameRules: []),
            catalog: #require(phone.catalog))
        let suggestions = try await phone.sortingSuggestions()
        #expect(suggestions.fits["p1"] == CategoryCatalog.savings)
        #expect(suggestions.linked == ["p2", "p3"])
        let store = DashboardStore(phone: phone)
        await store.reload()
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        let card = try #require(flow.card)
        #expect(card.ids == ["p1", "p2"])
        #expect(card.suggested == nil)
        #expect(card.choices.contains { $0.name == "Savings & investing" }, "a deliberate Switch is still offered")
    }

    @Test func suggestionsThatTakeTooLongStartWithTheNextCard() async throws {
        let (_, store) = try await setup()
        let flow = QuickSortFlow(store: store)
        await flow.prepare(patience: .zero)
        #expect(flow.isPrepared)
        flow.skip()
        #expect(flow.card?.suggested == "Drugstore")
        #expect(QuickSortFlow(store: DashboardStore()).card == nil)
    }

    @Test func leaveUnsortedWaitsForThemAsTheTilesDo() async throws {
        let (phone, store) = try await setup()
        let before = try await phone.ledger.batchSnapshot()
        let flow = QuickSortFlow(store: store)
        #expect(flow.canSkip && !flow.canLeave && !flow.canUseTiles)
        await flow.leave()
        #expect(flow.outcomes.isEmpty && flow.problem == nil)
        #expect(try await phone.ledger.batchSnapshot() == before, "nothing is saved")
        await flow.prepare()
        #expect(flow.canLeave && flow.canUseTiles)
        await flow.leave()
        #expect(flow.outcomes == [.left(payments: 3)] && flow.card?.suggested == "Drugstore")
    }

    /// A card left while the dry run still works makes that run useless: it starts over, for the cards to come.
    @Test func aCardLeftMeanwhileCostsNoSuggestions() async throws {
        let (phone, store) = try await setup()
        let flow = QuickSortFlow(store: store)
        let running = TestSuspension()
        var runs = 0
        phone.beforeWork = { work in
            guard work == .suggestions else { return }
            runs += 1
            guard runs == 1 else { return }
            try await running.sleep()
            throw BatchChangeError.changed
        }
        let preparing = Task { await flow.prepare(patience: .zero) }
        await running.entered()
        while !flow.isPrepared { await Task.yield() }
        await flow.leave()
        #expect(flow.outcomes == [.left(payments: 3)] && flow.card?.suggested == nil)
        running.release()
        await preparing.value
        #expect(runs == 2)
        await flow.undo()
        #expect(flow.card?.suggested == "Pets")
        flow.skip()
        #expect(flow.card?.suggested == "Drugstore")
    }

    @Test func theDryRunGivesUpWhenEverythingKeepsChanging() async throws {
        let (phone, store) = try await setup()
        let flow = QuickSortFlow(store: store)
        var runs = 0
        phone.beforeWork = { work in
            guard work == .suggestions else { return }
            runs += 1
            throw BatchChangeError.changed
        }
        await flow.prepare()
        #expect(runs == 4 && flow.isPrepared && flow.canLeave)
        #expect(flow.card?.suggested == nil)
    }

    // MARK: the picker

    @Test func useTheOnesThatFitAlsoWhenOthersAreTicked() async throws {
        let (phone, _) = try await setup()
        let picker = CategoryPickerModel(phone: phone, sleep: { _ in try await Task.sleep(for: .seconds(3_600)) }) {}
        await picker.load()
        #expect(picker.chosenCount == 2 && Set(picker.fitting) == ["pets", "drugstore"] && !picker.asksOnDone)
        #expect(ChooseCategoriesWording.useFitting(15, language: .english) == "Tick the 15 categories that fit")
        #expect(ChooseCategoriesWording.useFitting(15, language: .german) == "Die 15 passenden Kategorien wählen")
        #expect(ChooseCategoriesWording.useFitting(1, language: .english) == "Tick the category that fits")
        #expect(ChooseCategoriesWording.useFitting(1, language: .german) == "Die passende Kategorie wählen")
        // One ticked by hand: one less. Then the button ticks the rest, and Done closes without asking.
        await picker.toggle("pets")
        #expect(picker.fitting == ["drugstore"])
        await picker.tickFitting()
        #expect(picker.fitting.isEmpty && picker.chosenCount == 4)
        #expect(await picker.closes() && !picker.asksToUseFitting)
        let pets = try await phone.paymentCount(in: "pets"), drugstore = try await phone.paymentCount(in: "drugstore")
        #expect(pets == 3 && drugstore == 2)
        #expect(phone.summary.unsorted == 2 && picker.fitting.isEmpty)
    }

    /// Nothing ticked: the button is there too, and Done still asks.
    @Test func withNothingTickedDoneStillAsks() async throws {
        let (phone, _) = try await setup(chosen: [])
        let picker = CategoryPickerModel(phone: phone) {}
        await picker.load()
        #expect(picker.fitting.count == 2 && picker.asksOnDone)
        #expect(!(await picker.closes()) && picker.asksToUseFitting && picker.fittingAsked == 2)
    }
}
