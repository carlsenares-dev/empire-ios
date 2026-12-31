import Foundation
import Observation

enum RecategorisationMode: String, CaseIterable {
    case switchCategory = "Switch", add = "Add"

    /// The segment's word in the app's language (the raw value is the website's English word).
    nonisolated func title(language: AppLanguage = .current) -> String {
        switch self {
        case .switchCategory: language.string("Switch")
        case .add: language.string("Add")
        }
    }
}

/// What the window asks, one question at a time: before saving, whether the payments also leave their category; after it,
/// the shop's other payments, in the same words for one payment and a selection (`CategoryQuestionWording`).
enum RecategorisationQuestion: Identifiable {
    case remove(RemoveCurrentQuestion)
    case merchant(id: UUID, wording: CategoryQuestionWording)

    var id: UUID {
        switch self {
        case let .remove(question): question.id
        case let .merchant(id, _): id
        }
    }
}

@MainActor @Observable
final class TransactionDetailStore: CategoryWindow {
    private(set) var detail: TransactionDetail?
    private(set) var isLoading = false
    private(set) var loadError: String?
    private(set) var isSaving = false
    private(set) var saveError: String?
    var showsRecategorisation = false
    let picks = CategoryPicks()
    /// After saving: the shop's other payments, asked before the sheet closes.
    private(set) var followUp: MerchantFollowUp?
    /// The receipt joined to this payment (its page's Receipt section).
    private(set) var receipt: LedgerReceipt?
    /// Rename information from the store, including when own names are hidden.
    private(set) var renameInfo: PaymentRenameInfo?
    var canRename: Bool { renameInfo?.canRename == true }
    private(set) var receiptEditor: ReceiptPageModel?
    let paybacks: PaybackLinks
    private let transaction: Transaction
    let dashboardStore: DashboardStore
    private var retryDropCurrent = false
    private var editorRevision: LedgerRevision?
    private var needsEditorReload = false
    private(set) var removeCurrentQuestion: RemoveCurrentQuestion?
    var question: RecategorisationQuestion? {
        if let removeCurrentQuestion { return .remove(removeCurrentQuestion) }
        return followUp.map { .merchant(id: $0.id, wording: $0.wording) }
    }
    private var retryAnsweredRemoval = false
    /// The window asks for the category this payment counts in, beside its purchase in PayPal's file.
    private(set) var countsToo = false
    /// After "Count this one too" or "Count once", with its Undo; nil: the page's own undo bar says it.
    @ObservationIgnored var onCounted: ((BatchChangeResult) -> Void)?

    init(transaction: Transaction, dashboardStore: DashboardStore) {
        self.transaction = transaction
        self.dashboardStore = dashboardStore
        paybacks = PaybackLinks(paymentID: transaction.id, dashboardStore: dashboardStore)
    }

    private var phone: PhoneBackend? { dashboardStore.phone }

    var isSample: Bool { dashboardStore.isSample }

    /// The categories offered for this payment's direction (Add leaves out Own transfers and Savings & investing, which
    /// are no extras; one this payment has from before stays, so it can be taken off).
    var offered: [Category] {
        guard let detail else { return [] }
        return (dashboardStore.dashboard?.recategorisationChoices(amount: detail.amount) ?? []).filter {
            if countsToo { return picks.list?.isAlwaysThere($0.name) != true }     // those don't count
            return mode != .add || picks.list?.isAlwaysThere($0.name) != true || detail.tags.contains($0.name)
        }
    }
    var heading: CategoryWindowHeading? {
        detail.map { CategoryWindowHeading(title: $0.place, current: $0.category, currentColor: $0.categoryColor,
                                           reason: PaymentPage($0).categoryReason) }
    }
    var currentCategory: String? { detail?.category }
    var countsOnNoSide: Bool {
        transaction.isForeignCurrency || dashboardStore.countsOnNoSide(category: currentCategory)
    }
    var line: String { countsToo ? PaypalPairWording.chooseCategory() : CategoryWindowWording.modeLine(mode) }
    /// Its category can be changed: there are others, and it says what the payment counts as.
    var changesCategory: Bool {
        !choices.isEmpty && detail?.paypalMark != .purchaseCounts
    }
    func retryLoad() async { await beginRecategorisationFromRow(countingToo: countsToo) }
    func working(_ work: () async throws -> Void) async {
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        do { try await work() } catch { recordSaveError(error) }
    }

    private func recordSaveError(_ error: any Error) {
        needsEditorReload = (error as? BatchChangeError) == .changed
        saveError = error.ledgerFailureMessage
    }

    func handleCategoryOptionsError(_ error: any Error) -> Bool {
        guard (error as? BatchChangeError) == .changed else { return false }
        recordSaveError(error)
        return true
    }

    func checkCategoryOptionsRevision() async throws {
        guard let phone, let editorRevision,
              await phone.ledger.batchObserver().token == editorRevision else { throw BatchChangeError.changed }
    }

    /// Creating a category or changing its availability is a separate edit made in this window. Read what it
    /// changed before binding another save to the new revision.
    func categoryOptionsChanged() async {
        guard let phone, let previous = detail,
              let updated = try? await phone.transactionDetail(id: previous.id), phone === self.phone else { return }
        detail = updated
        if previous.category != updated.category || previous.tags != updated.tags {
            beginRecategorisation(mode: mode, countingToo: countsToo)
        } else {
            editorRevision = updated.ledgerRevision
        }
    }

    var canSave: Bool {
        guard !isSaving, !newCategory.isMaking, let detail else { return false }
        return mode == .add || (target != nil && target != detail.category)
    }
    var canRetrySave: Bool {
        needsEditorReload ? !isLoading && !isSaving && !newCategory.isMaking : canSave
    }
    var canRemoveCurrent: Bool {
        !isSaving && !newCategory.isMaking && detail?.category != CategoryName.uncategorised
            && extras.contains { $0 != detail?.category && !(detail?.tags.contains($0) ?? false) }
    }

    /// The payment's side: money in is income's, money out spending's (where its window's categories come from).
    var paymentSide: CategorySide? { detail.map { CategorySide(amount: $0.amount) } }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        let phone = phone
        do {
            let loaded: TransactionDetail
            if isSample { loaded = try TransactionDetail.sample(for: transaction) }
            else {
                guard let phone else { throw LedgerError.notFound }
                loaded = try await phone.transactionDetail(id: transaction.id)
                guard phone === self.phone else { return }
            }
            detail = loaded
            if let phone {
                picks.list = try await phone.categories()
                receipt = try? await phone.receipt(joinedTo: loaded.id)
                renameInfo = try await phone.renameInfo(id: loaded.id)
                // The change window's choices come from the dashboard: one made since it was built is offered too.
                await dashboardStore.reloadIfCategoriesChanged()
            }
        } catch {
            guard phone === self.phone else { return }
            loadError = error.ledgerFailureMessage
        }
    }

    func refresh() async {
        guard detail != nil, let phone = phone else { return }
        if !isLoading, !isSaving, !showsRecategorisation,
           let reloaded = try? await phone.transactionDetail(id: transaction.id) {
            detail = reloaded
        }
        await paybacks.load()
    }

    /// The page's load, which also reads what a rename needs (`renameInfo`). Phone samples use their real temporary
    /// ledger.
    func prepareRename() async {
        if detail == nil { await load() }
    }

    /// The payment this page is for (the row it was opened from).
    var paymentID: String { transaction.id }

    var offersRename: Bool { canRename && dashboardStore.offersRename(for: transaction) }

    /// The page's "All from <name>" line: the payments of the name shown now (a rename on this page moves it), when
    /// there are others (`DashboardStore.shownNameGroup`, as the row's long press and swipe).
    /// From a list of one `month`, the name in that month where it has others there (`NameLink`).
    func nameRoute(namePage: String? = nil, month: String? = nil) -> (route: DashboardRoute, group: PaymentNameGroup)? {
        guard let detail, let key = detail.nameKey ?? transaction.nameKey, key != namePage,
              let group = dashboardStore.shownNameGroup(id: transaction.id, key: key) else { return nil }
        let route = NameLink.route(PaymentNameRoute(key: key, title: detail.place), month: month,
                                   paymentsInMonth: month.map { dashboardStore.namePayments(key, month: $0) } ?? 0)
        return (route, group)
    }

    /// Saves the chosen scope and rebuilds the dashboard/widget. Errors and busy state mirror category changes.
    func rename(to name: String, scope: PaymentNameScope) async {
        await rename([PaymentNameStep(name: name, scope: scope)])
    }

    /// Saves each step in turn (All N+1 also drops this payment's own name; back to the bank's name may drop two), then
    /// rebuilds the dashboard and the widget once.
    func rename(_ steps: [PaymentNameStep]) async {
        guard canRename, !isSaving, !steps.isEmpty, let phone = phone else { return }
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        do {
            #if DEBUG
            await DebugLaunch.holdWork()
            #endif
            for step in steps { detail = try await phone.rename(id: transaction.id, name: step.name, scope: step.scope) }
            renameInfo = try await phone.renameInfo(id: transaction.id)
            await dashboardStore.reloadAfterTransactionChange()
            dashboardStore.onRenamed?()
        } catch { saveError = error.ledgerFailureMessage }
    }

    func beginRecategorisation(mode: RecategorisationMode = .switchCategory, countingToo: Bool = false) {
        guard countingToo || changesCategory, !isSaving, let detail else { return }
        // Its pair can have ended while the window was open: then it is an ordinary change.
        countsToo = countingToo && detail.paypalMark == .purchaseCounts
        picks.begin(mode: countsOnNoSide ? .switchCategory : mode, extras: detail.tags)
        editorRevision = detail.ledgerRevision
        needsEditorReload = false
        saveError = nil
        removeCurrentQuestion = nil
        followUp = nil
        showsRecategorisation = true
    }

    func beginRecategorisationFromRow(countingToo: Bool = false) async {
        countsToo = countingToo
        showsRecategorisation = true
        if detail == nil { await load() }
        guard detail != nil else { return }                      // the sheet shows the load error
        guard countingToo || changesCategory else {              // the page would show no Change either
            showsRecategorisation = false
            return
        }
        beginRecategorisation(countingToo: countingToo)
    }

    /// "Count this one too": at once in the category the payment has, or once the window has one for it.
    func countToo() async {
        await changeCount { store, id, revision in
            if let result = try await store.countToo(id, expectedRevision: revision) { return result }
            self.isSaving = false
            self.beginRecategorisation(countingToo: true)
            return nil
        }
    }

    func countOnce() async {
        await changeCount { try await $0.countOnce($1, expectedRevision: $2) }
    }

    private func changeCount(_ change: (DashboardStore, String, LedgerRevision) async throws -> BatchChangeResult?) async {
        guard !isSaving, let detail, let revision = detail.ledgerRevision else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            if let result = try await change(dashboardStore, detail.id, revision) { await counted(result) }
        } catch {
            if let message = PaypalPairWording.failure(error) { paybacks.undo = UndoOffer(message: message) }
            await reloadDetail()
        }
    }

    private func counted(_ result: BatchChangeResult) async {
        if let onCounted { onCounted(result) } else { paybacks.offer(result.message, result.undo) }
        await reloadDetail()
    }

    private func reloadDetail() async {
        guard let phone, let updated = try? await phone.transactionDetail(id: transaction.id), phone === self.phone else { return }
        detail = updated
    }

    /// The window's Save.
    func save() async { await save(dropCurrent: false, answeredRemoval: false) }

    func save(dropCurrent: Bool) async {
        await save(dropCurrent: dropCurrent, answeredRemoval: false)
    }

    func answerRemoveCurrent(remove: Bool) async {
        guard removeCurrentQuestion != nil else { return }
        removeCurrentQuestion = nil
        await save(dropCurrent: remove, answeredRemoval: true)
    }

    private func save(dropCurrent: Bool, answeredRemoval: Bool) async {
        guard canSave, let detail, !dropCurrent || (mode == .add && !extras.isEmpty) else { return }
        guard !isSample else {
            saveError = String(localized: "Not available with sample data")
            return
        }
        let asksRemoval = mode == .add && !dropCurrent && !answeredRemoval && canRemoveCurrent
        retryDropCurrent = dropCurrent
        retryAnsweredRemoval = answeredRemoval
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        let phone = phone
        do {
            guard let phone, let editorRevision else { throw BatchChangeError.changed }
            try await checkCategoryOptionsRevision()
            if asksRemoval {
                removeCurrentQuestion = RemoveCurrentQuestion(category: detail.category, categories: extras)
                return
            }
            let offers = picks.pickedOtherSide.intersection(picks.savedNames)
            if countsToo {
                guard let target, let result = try await dashboardStore.countToo(detail.id, in: target, offerOnOtherSide: offers,
                                                                                 expectedRevision: editorRevision)
                else { throw BatchChangeError.changed }
                showsRecategorisation = false
                await counted(result)
                return
            }
            let result: SwitchResult
            if mode == .switchCategory, let target {
                result = try await phone.switchCategory(id: detail.id, to: target, expectedRevision: editorRevision,
                                                        offerOnOtherSide: offers)
            } else {
                result = try await phone.saveTags(id: detail.id, categories: extras, dropCurrent: dropCurrent,
                                                  expectedRevision: editorRevision, offerOnOtherSide: offers)
            }
            guard phone === self.phone else { return }
            self.detail = result.detail
            let followUp = result.followUp
            // The merchant's other payments: asked in the open sheet, which closes with the answer.
            if let followUp { self.followUp = followUp } else { showsRecategorisation = false }
            await dashboardStore.reloadAfterTransactionChange()
            if followUp == nil { dashboardStore.onRecategorised?() }
        } catch {
            guard phone === self.phone else { return }
            recordSaveError(error)
        }
    }

    func retrySave() async {
        if needsEditorReload {
            await load()
            if loadError == nil { beginRecategorisation(mode: mode, countingToo: countsToo) }
        } else {
            await save(dropCurrent: retryDropCurrent, answeredRemoval: retryAnsweredRemoval)
        }
    }

    /// The Receipt section's Unjoin: the receipt waits for its bank payment again (and counts on its own); a category
    /// this payment took from it goes.
    func unjoinReceipt() async {
        guard let receipt, let phone = phone, !isSaving else { return }
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        do {
            try await phone.unjoin(receipt: receipt.id)
            self.receipt = nil
            await dashboardStore.reloadAfterTransactionChange()
            if let id = detail?.id { detail = try await phone.transactionDetail(id: id) }
        } catch {
            saveError = error.ledgerFailureMessage
        }
    }

    /// The Receipt section's Edit: the check window filled from the joined receipt (`ReceiptPageModel.beginEdit`). After
    /// a change the dashboard is built again and this page shows the payment as it is now (a new total or day may have
    /// unjoined the receipt).
    func editReceipt() async {
        guard let receipt, let phone = phone, !isSaving else { return }
        saveError = nil
        let editor = ReceiptPageModel(id: receipt.id, phone: phone) { [weak self] in await self?.receiptChanged() }
        receiptEditor = editor
        await editor.beginEdit()
        if editor.editing == nil {
            saveError = editor.problem
            receiptEditor = nil
        }
    }

    func closeReceiptEditor() {
        receiptEditor?.endEdit()
        receiptEditor = nil
    }

    private func receiptChanged() async {
        await dashboardStore.reloadAfterTransactionChange()
        guard let phone = phone, let id = detail?.id else { return }
        if let reloaded = try? await phone.transactionDetail(id: id) { detail = reloaded }
        receipt = try? await phone.receipt(joinedTo: id)
    }

    /// The answer to "Also the N other payments from <shop>?" from the dialog: taken at once (so a dismissal that follows
    /// a button finds nothing left to answer), then carried out.
    func answer(_ answer: CategoryFollowUpAnswer) {
        guard let followUp else { return }
        self.followUp = nil
        Task { await finish(followUp, answer: answer) }
    }

    func leaveQuestion(_ id: UUID) {
        guard question?.id == id else { return }
        if removeCurrentQuestion != nil { removeCurrentQuestion = nil } else { answer(.onlySelected) }
    }

    func answerFollowUp(_ answer: CategoryFollowUpAnswer) async {
        guard let followUp else { return }
        self.followUp = nil
        await finish(followUp, answer: answer)
    }

    private func finish(_ followUp: MerchantFollowUp, answer: CategoryFollowUpAnswer) async {
        guard answer != .onlySelected else {
            showsRecategorisation = false
            dashboardStore.onRecategorised?()
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await followUp.apply(answer)
            showsRecategorisation = false
            await dashboardStore.reloadAfterTransactionChange()
            dashboardStore.onRecategorised?()
        } catch {
            saveError = error.ledgerFailureMessage
        }
    }
}
