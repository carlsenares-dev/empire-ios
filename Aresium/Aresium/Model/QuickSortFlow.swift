import Foundation
import Observation

@MainActor @Observable
final class QuickSortFlow: Identifiable {
    /// What became of a card.
    enum Outcome: Equatable {
        case sorted(payments: Int)
        /// Its payments stay Not sorted on purpose and don't come up again.
        case left(payments: Int)
        case skipped
        /// Nothing of it was Not sorted any more when its turn came (sorted elsewhere meanwhile): passed by itself.
        case gone
    }

    let id = UUID()
    let store: DashboardStore
    /// The cards, biggest first, as they were when the flow opened; the order never changes under the person.
    let groups: [QuickSortGroup]
    /// One per card gone past, in order: the current card is `outcomes.count`.
    private(set) var outcomes: [Outcome] = []
    /// The card shown; nil at the end.
    private(set) var card: QuickSortCard?
    /// The last card saved, sorted or left unsorted: the one Undo brings back.
    private(set) var lastSaved: Int?
    @ObservationIgnored private var lastUndo: BatchUndo?
    private(set) var isUndoing = false
    private(set) var isLeaving = false
    /// Why an undo or a card's choice could not be done ("Cannot undo because the data changed."); goes with the next tap.
    private(set) var problem: String?
    /// The card came back with Undo: it slides in from the left, not the right.
    private(set) var cameBack = false
    @ObservationIgnored private var suggestions: (fits: [String: String], linked: Set<String>) = ([:], [])
    /// The first card's tiles wait for the suggestions, so none moves away under a finger. Leave unsorted waits with them: a
    /// save would make the dry run start over.
    private(set) var isPrepared = false

    init(store: DashboardStore, groups: [QuickSortGroup]? = nil) {
        self.store = store
        self.groups = groups ?? store.quickSortGroups
        showCard()
    }

    /// The dry run behind the suggestions, as the flow opens: once, not with every dashboard. Without an answer after
    /// `patience` the first card shows its tiles as they are, and the suggestions start with the next card.
    func prepare(patience: Duration = .milliseconds(1500)) async {
        guard !isPrepared else { return }
        guard let phone = store.phone else { isPrepared = true; return }
        let limit = Task {
            try? await Task.sleep(for: patience)
            if !Task.isCancelled { isPrepared = true }
        }
        suggestions = (try? await phone.sortingSuggestions()) ?? ([:], [])
        limit.cancel()
        guard !isPrepared else { return }
        if card != nil, !isBusy { showCard() }
        isPrepared = true
    }

    var position: Int { outcomes.count }
    var isFinished: Bool { position >= groups.count }
    var sortedPayments: Int {
        outcomes.reduce(0) { total, outcome in
            if case let .sorted(payments) = outcome { return total + payments }
            return total
        }
    }
    var sortedNames: Int {
        Set(zip(groups, outcomes).filter { if case .sorted = $0.1 { true } else { false } }.map(\.0.nameID)).count
    }
    var skipped: Int { outcomes.filter { $0 == .skipped }.count }
    var leftPayments: Int {
        outcomes.reduce(0) { total, outcome in
            if case let .left(payments) = outcome { return total + payments }
            return total
        }
    }
    /// How far through the cards, 0 to 1.
    var fraction: Double { groups.isEmpty ? 1 : Double(position) / Double(groups.count) }

    /// "3 of 12, 41 sorted" (at the end, the last card's number).
    var progress: String {
        QuickSortWording.progress(card: min(position + 1, max(groups.count, 1)), of: groups.count, sorted: sortedPayments)
    }

    /// Something is being saved: no other tap counts, and the sheet stays.
    var isBusy: Bool { isUndoing || isLeaving || card?.isSaving == true || card?.newCategory.isMaking == true }
    var canUseTiles: Bool { isPrepared && !isUndoing && !isLeaving }
    var canUndo: Bool { lastSaved != nil && !isBusy }
    var canSkip: Bool { card != nil && !isBusy }
    var canLeave: Bool { canSkip && isPrepared }

    /// Skip: this name stays Not sorted and comes up again the next time; the next card.
    func skip() {
        guard canSkip else { return }
        problem = nil
        cameBack = false
        outcomes.append(.skipped)
        showCard()
    }

    /// Leave unsorted: the card's payments stay Not sorted and don't come up here again; the next card.
    func leave() async {
        guard canLeave, let card else { return }
        isLeaving = true
        problem = nil
        defer { isLeaving = false }
        do {
            let result = try await card.whileShown { try await store.leaveUnsorted(ids: card.ids, expectedRevision: $0) }
            saved(result.undo, as: .left(payments: result.changed.total))
        } catch BatchChangeError.changed {
            showAgain()
        } catch {
            problem = error.ledgerFailureMessage
        }
    }

    /// Undo: the last card sorted or left unsorted is as before (its learned name forgotten too) and shows again; the
    /// cards after it come again in order. Refused when the data changed since: the line says so, and nothing is undone.
    func undo() async {
        guard canUndo, let index = lastSaved, let undo = lastUndo else { return }
        isUndoing = true
        problem = nil
        defer { isUndoing = false }
        lastSaved = nil
        lastUndo = nil
        do {
            let outcome = try await undo.perform()
            guard outcome == .undone else {
                problem = outcome.message
                return
            }
            cameBack = true
            outcomes.removeSubrange(index...)
            showCard()
        } catch {
            problem = error.ledgerFailureMessage
        }
    }

    /// A card was sorted (`QuickSortCard.save`) or left unsorted: counted, its undo kept, the next card.
    private func saved(_ undo: BatchUndo, as outcome: Outcome) {
        problem = nil
        cameBack = false
        lastSaved = position
        lastUndo = undo
        outcomes.append(outcome)
        showCard()
    }

    /// The card no longer showed what is there, so its choice was not saved: it comes again as its payments are now, or the
    /// next one (or the end) when nothing of it is to sort any more. Only the same card can be tried again.
    private func showAgain() {
        let refused = position
        cameBack = false
        showCard()
        problem = position == refused ? String(localized: "The payments changed meanwhile. Try again.")
            : String(localized: "The payments changed meanwhile.")
    }

    /// The card at the current place, made from its payments as they are now, passing by itself any with nothing to sort any
    /// more.
    private func showCard() {
        let live = store.quickSortGroups
        while position < groups.count {
            if let group = QuickSort.live(groups[position], among: live, in: store.dashboard) {
                card = QuickSortCard(group: group, store: store, fits: suggestions.fits, linked: suggestions.linked,
                                     outdated: { [weak self] in self?.showAgain() }) { [weak self] result, applied in
                    self?.saved(result.undo, as: .sorted(payments: result.changed.total + (applied?.changed.total ?? 0)))
                }
                return
            }
            outcomes.append(.gone)
        }
        card = nil
    }

    /// The end's words: "84 payments sorted", "From 9 names, 3 skipped, 5 left unsorted".
    var summaryTitle: String { QuickSortWording.summaryTitle(sorted: sortedPayments) }
    var summaryLine: String {
        QuickSortWording.summaryLine(names: sortedNames, skipped: skipped, leftUnsorted: leftPayments,
                                     rest: QuickSortRest(tally: store.quickSortTally, dashboard: store.dashboard))
    }
}

@MainActor @Observable
final class QuickSortCard: CategoryWindow, Identifiable {
    /// Its payments to sort, as they were when the card showed.
    let group: QuickSortGroup
    /// The name's payments left unsorted before, which go along with a tile (`QuickSort.left`).
    let leftIDs: Set<String>
    /// Both as they were then: what a choice counts for.
    private let basis: QuickSortBasis
    let dashboardStore: DashboardStore
    let picks = CategoryPicks()
    /// Their side's categories, read once when the card shows: the grid keeps its tiles while the dashboard is built
    /// again under it (a category made here or picked from the other side comes in through `picks`).
    let offered: [Category]
    let suggested: String?
    private let suggestedID: String?
    private(set) var isSaving = false
    private(set) var saveError: String?
    @ObservationIgnored private let outdated: () -> Void
    @ObservationIgnored private let done: (BatchChangeResult, BatchChangeResult?) -> Void

    /// `outdated`: the card no longer shows what is there, so nothing was saved.
    init(group: QuickSortGroup, store: DashboardStore, fits: [String: String] = [:], linked: Set<String> = [],
         outdated: @escaping () -> Void, done: @escaping (BatchChangeResult, BatchChangeResult?) -> Void) {
        self.group = group
        leftIDs = QuickSort.left(with: group, in: store.dashboard)
        basis = QuickSort.basis(of: group.ids, left: leftIDs, in: store.dashboard)
        dashboardStore = store
        self.outdated = outdated
        self.done = done
        let ids = group.ids
        let choices = store.offeredCategories(for: ids)
        let list = store.phone.flatMap { phone in
            phone.catalog.map { PhoneCategoryList(catalog: $0, chosen: phone.summary.chosen) }
        }
        picks.list = list
        if let list, let id = QuickSort.suggestion(for: ids, side: group.side, fits: fits, list: list, linked: linked),
           let category = list.dashboardCategory(id), (list.id(named: category.name) ?? id) == id {
            suggestedID = id
            suggested = category.name
            offered = [category] + choices.filter { $0.name != category.name }
        } else {
            suggestedID = nil
            suggested = nil
            offered = choices
        }
        picks.begin(mode: .switchCategory, extras: [])
    }

    var id: String { group.id }
    var ids: Set<String> { group.ids }

    /// The name as its newest payment's row shows it ("Cash spent" for a hand entry without a shop).
    var title: String {
        ReceiptRowWording.title(group.newest, movement: dashboardStore.cashMovement(group.newest.receiptId))
    }

    var heading: CategoryWindowHeading? {
        CategoryWindowHeading(title: title, amount: group.signedTotal, current: CategoryName.uncategorised,
                              currentColor: CategoryCatalog.fallbackLook(named: currentCategory, in: picks.list?.catalog).color,
                              selection: true)
    }
    var loadError: String? { nil }
    func retryLoad() async {}
    var paymentSide: CategorySide? { group.side }
    var currentCategory: String? { CategoryName.uncategorised }
    var isSample: Bool { dashboardStore.isSample }
    var canSave: Bool { !isSaving && !newCategory.isMaking && target != nil && !ids.isEmpty }
    var question: RecategorisationQuestion? { nil }
    func answerRemoveCurrent(remove: Bool) async {}
    func leaveQuestion(_ id: UUID) {}
    func answer(_ answer: CategoryFollowUpAnswer) {}

    func working(_ work: () async throws -> Void) async {
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        do { try await work() } catch BatchChangeError.changed { outdated() } catch { saveError = error.ledgerFailureMessage }
    }

    /// The one way a choice for the card is saved, a tile's and Leave unsorted's: only while the card shows what is there.
    /// Otherwise it throws `changed`, with nothing saved. When something else was saved in between, it looks again and
    /// tries again, so a change that doesn't touch the card refuses nothing.
    func whileShown(_ save: (LedgerRevision) async throws -> BatchChangeResult) async throws -> BatchChangeResult {
        for _ in 0..<5 {
            let revision = try await shownRevision()
            do { return try await save(revision) } catch BatchChangeError.changed { continue }
        }
        throw BatchChangeError.changed
    }

    private func shownRevision() async throws -> LedgerRevision {
        guard let revision = await dashboardStore.caughtUpRevision(),
              QuickSort.basis(of: ids, left: leftIDs, in: dashboardStore.dashboard) == basis else { throw BatchChangeError.changed }
        return revision
    }

    /// Also before a category is made here, or one's offer from the other side taken back.
    func checkCategoryOptionsRevision() async throws { _ = try await shownRevision() }

    func handleCategoryOptionsError(_ error: any Error) -> Bool {
        guard error as? BatchChangeError == .changed else { return false }
        outdated()
        return true
    }

    /// A tile: every payment of the card into it, by hand, and their names learned for new imports (not from a payment that
    /// names only a payment service). The name's payments left unsorted go along in the same save and teach nothing. A
    /// follow-up takes the name's newcomers along; Savings and Own transfers have none (`CategoryChoice.question`).
    func sort(_ name: String) async {
        guard !isSaving, !newCategory.isMaking else { return }
        select(name)
        await save()
    }

    func sortFromOtherSide(_ name: String) async {
        guard !isSaving, !newCategory.isMaking else { return }
        pickFromOtherSide(name)
        guard target == name else { return }
        await save()
    }

    /// New category. The name of one of Aresium's own that isn't ticked yet is a tap on its tile, as if it were the suggested
    /// one: the save ticks it. Ticked before, it would sort these payments in a save the card knows nothing of. Any other name
    /// makes its category first, and that sorts nothing, also when a default was unticked since the look; when the card is
    /// refused then, the category stays and the name finds it the next time.
    func createAndSort() async {
        guard !isSaving, !newCategory.isMaking else { return }
        isSaving = true
        saveError = nil
        let own: String?
        do { own = try await offerUnticked(named: newCategory.name) } catch {
            // Without the categories nobody knows whether it is one of Aresium's own: nothing is made or sorted.
            isSaving = false
            saveError = error.ledgerFailureMessage
            return
        }
        isSaving = false
        if let own {
            newCategory.cancel()
            await sort(own)
        } else if await createCategory(sorting: false) != nil {
            await save()
        }
    }

    /// Offers Aresium's own category of this name here if it isn't ticked yet, and says how its tile is called; nil for every
    /// other name.
    private func offerUnticked(named typed: String) async throws -> String? {
        guard let list = try await dashboardStore.phone?.categories(), let id = try? list.reusableID(named: typed),
              !list.isListed(id), let tile = list.dashboardCategory(id) else { return nil }
        if id != suggestedID {
            let home = list.side(of: id)
            picks.cameHere(tile, unticked: id, fromOtherSide: home != nil && home != group.side)
        }
        return tile.name
    }

    func save() async {
        guard canSave, dashboardStore.phone != nil, let target else { return }
        await working {
            let result = try await whileShown { revision in
                try await dashboardStore.switchCategory(ids: ids, bringing: leftIDs, to: target, span: .allMonths,
                                                        learnImmediately: true,
                                                        ticking: target == suggested ? suggestedID : picks.unticked[target]?.id,
                                                        expectedRevision: revision,
                                                        offerOnOtherSide: picks.pickedOtherSide.intersection([target]))
            }
            var applied: BatchChangeResult?
            if let followUp = result.followUp,
               QuickSort.takesFollowUp(followUp.ids, of: group, in: dashboardStore.dashboard) {
                // Its own payments are sorted either way; a failure here leaves only the newcomers Not sorted.
                applied = try? await followUp.apply()
            }
            done(result, applied)
        }
    }

    func retrySave() async { await save() }
}
