import SwiftUI

/// What a list's rows have open: the windows their long press opens, the row swiped open, the name's page to show once
/// a payment's page has closed.
@MainActor @Observable
final class PaymentRowMenu {
    /// A payment's change sheet from its row's long press: the sheet its page's Change opens, on a store of its own.
    var changing: TransactionDetailStore?
    var renamesPage: String?
    /// A receipt's or entry's Edit from its row's long press: the window its page's Edit opens.
    var receiptEdit: ReceiptPageModel?
    /// The row swiped open (one at a time).
    var openRow: String?
    /// The name's page asked for on a payment's page: shown once that page has closed.
    var pendingName: DashboardRoute?
    /// The row whose page, change sheet or Edit window is open (or was, until it closed).
    var lastOpened: String?
    /// The summed rows that show their payments (`SummedPayments.id`).
    var openSums: Set<String> = []
    /// What a row's or the selection's action did, with Undo; or a line saying why it could not.
    var undo: UndoOffer?

    /// Change category: the change sheet at once; it fills as the payment loads, and its Save and the shop question work
    /// as from the page (the tour's switch step, the learned shop, the dashboard built again).
    func change(_ transaction: Transaction, in store: DashboardStore) {
        let detail = store.transactionDetailStore(for: transaction)
        lastOpened = transaction.id
        changing = detail
        Task { await detail.beginRecategorisationFromRow() }
    }

    /// Count this one too: at once in the category the payment has, else the window asks for one first.
    func countToo(_ transaction: Transaction, in store: DashboardStore) {
        changeCount(in: store) {
            if let result = try await store.countToo(transaction.id) { return result }
            let detail = store.transactionDetailStore(for: transaction)
            detail.onCounted = { [weak self] in self?.offer($0) }
            self.lastOpened = transaction.id
            self.changing = detail
            await detail.beginRecategorisationFromRow(countingToo: true)
            return nil
        }
    }

    func countOnce(_ transaction: Transaction, in store: DashboardStore) {
        changeCount(in: store) { try await store.countOnce(transaction.id) }
    }

    private func changeCount(in store: DashboardStore, _ change: @escaping () async throws -> BatchChangeResult?) {
        Task {
            do {
                if let result = try await change() { offer(result) }
            } catch {
                // The rows were out of date: with the new ones the next try works.
                if error as? BatchChangeError == .changed { await store.reloadAfterTransactionChange() }
                if let message = PaypalPairWording.failure(error) { undo = UndoOffer(message: message) }
            }
        }
    }

    private func offer(_ result: BatchChangeResult) {
        undo = .offer(result.message, result.undo) { [weak self] in self?.undo = $0 }
    }

    func rename(_ transaction: Transaction, open: (Transaction) -> Void) {
        renamesPage = transaction.id
        open(transaction)
    }

    /// Edit: the receipt's or entry's window, filled from what is stored. If it cannot open (the receipt is gone), the
    /// row's page opens instead and says why.
    func edit(_ transaction: Transaction, in store: DashboardStore, openPage: @escaping () -> Void) {
        guard let phone = store.phone, case let .receipt(id) = store.page(for: transaction) else { return }
        let page = ReceiptPageModel(id: id, phone: phone) { await store.reloadAfterTransactionChange() }
        lastOpened = transaction.id
        receiptEdit = page
        Task {
            await page.beginEdit()
            if page.editing == nil {
                receiptEdit = nil
                openPage()
            }
        }
    }
}

/// One row of a payment list: the tap opens its page, the long press what its page offers, the swipe left the name's
/// page (`allFrom`; nil on a name's own page, whose rows all have that name). The label is a month's row
/// (`LookPaymentLabel`) or, on the Cash page, a movement's (`CashMovementRow`).
struct PaymentRow<Label: View>: View {
    let transaction: Transaction
    let store: DashboardStore
    @Bindable var menu: PaymentRowMenu
    var shortcuts = true
    /// The name's page this row is on (its rows offer no "All from" of it).
    var namePage: String? = nil
    var allFrom: ((DashboardRoute) -> Void)? = nil
    /// The list's month, which "All" keeps (`DashboardRoute.paymentsMonth`).
    @Environment(\.paymentsMonth) private var listMonth
    var addUp: (() -> Void)? = nil
    /// Screenshots only: the row shown so far left, as halfway through a swipe.
    var shownAt: CGFloat? = nil
    var swipes = true
    var selection: SelectionMark? = nil
    let open: (Transaction) -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button { open(transaction) } label: {
            label()
                .selectionMark(selection)
                // The lifted row in Apple's context menu: the row with rounded corners.
                .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous))
        }
        .buttonStyle(.plain)
        .selectionTraits(selection)
        .contextMenu { if shortcuts { items } }
        .rowSwipe(swipeActions, id: transaction.id, open: $menu.openRow, shownAt: shownAt)
        // Around the row's place, not its sliding content: at the tour's swipe steps the ring stays still and the
        // actions the swipe shows lie inside it, where they take taps.
        .tourAnchor(.payment(transaction.id))
    }

    private var nameRoute: DashboardRoute? {
        allFrom == nil ? nil : store.nameRoute(for: transaction, namePage: namePage, month: listMonth)
    }

    /// The swipe: Add up (in a category's list, when the name has more payments there), then "All from <name>" at the
    /// edge, which a full swipe does; each an icon and a short word, for VoiceOver what it does.
    private var swipeActions: [RowSwipeAction] {
        guard shortcuts, swipes else { return [] }
        var actions: [RowSwipeAction] = []
        if let addUp { actions.append(.addUp(addUp)) }
        if let allFrom, let route = nameRoute { actions.append(.all(route, open: allFrom)) }
        return actions
    }

    /// The long press: what the row's page offers, each opening the window that page's button opens, each entry a short
    /// verb or phrase (the row itself, lifted above the menu, shows the name), with Add up as the swipe has it. None (a
    /// covered row) shows no menu.
    @ViewBuilder private var items: some View {
        let actions = (addUp == nil ? store.rowActions(for: transaction, namePage: namePage)
                                    : store.rowActions(for: .payment(TransactionRow(transaction: transaction, tagged: false),
                                                                     addsUp: true)))
            .filter { $0 != .allFromName || allFrom != nil }
        ForEach(actions, id: \.self) { action in
            switch action {
            case .changeCategory:
                Button("Change category", systemImage: "tag") { menu.change(transaction, in: store) }
            case .countToo:
                Section {
                    Button(PaypalPairWording.countToo(), systemImage: PaypalPairSymbol.countToo) { menu.countToo(transaction, in: store) }
                } header: {
                    Text(verbatim: PaypalPairWording.counts())
                }
            case .countOnce:
                Button(PaypalPairWording.countOnce(), systemImage: PaypalPairSymbol.countOnce) { menu.countOnce(transaction, in: store) }
            case .rename:
                Button("Rename", systemImage: "pencil") { menu.rename(transaction, open: open) }
            case .allFromName:
                Button("All with this name", systemImage: "rectangle.stack") {
                    if let route = nameRoute { allFrom?(route) }
                }
            case .edit:
                Button("Edit", systemImage: "pencil") { menu.edit(transaction, in: store) { open(transaction) } }
            case .addUp:
                Button(SumWording.addUp(), systemImage: SumSymbol.addUp) { addUp?() }
            case .separate:
                EmptyView()                   // a summed row's (`SummedPaymentRow`)
            }
        }
    }
}

extension RowSwipeAction {
    /// VoiceOver names what the action does in the long press's words; the row itself reads the name.
    static func all(_ route: DashboardRoute, open: @escaping (DashboardRoute) -> Void) -> RowSwipeAction {
        RowSwipeAction(label: String(localized: "All"), systemImage: "rectangle.stack",
                       accessibilityName: String(localized: "All with this name")) { open(route) }
    }

    static func addUp(_ perform: @escaping () -> Void) -> RowSwipeAction {
        RowSwipeAction(label: SumWording.addUp(), systemImage: SumSymbol.addUp, accessibilityName: SumWording.addUp(),
                       quiet: true, perform: perform)
    }

    static func separate(_ perform: @escaping () -> Void) -> RowSwipeAction {
        RowSwipeAction(label: SumWording.separate(), systemImage: SumSymbol.separate,
                       accessibilityName: SumWording.separate(), quiet: true, perform: perform)
    }
}

extension PaymentRow where Label == LookPaymentLabel {
    init(day row: DayPayments.Row, store: DashboardStore, palette: Palette, menu: PaymentRowMenu,
         shortcuts: Bool = true, allFrom: ((DashboardRoute) -> Void)? = nil, open: @escaping (Transaction) -> Void) {
        self.init(transaction: row.transaction, store: store, menu: menu, shortcuts: shortcuts, allFrom: allFrom,
                  swipes: false, open: open) {
            LookPaymentLabel(row: row, store: store)
        }
    }

    init(row: TransactionRow, store: DashboardStore, palette: Palette, menu: PaymentRowMenu, shortcuts: Bool = true,
         namePage: String? = nil, allFrom: ((DashboardRoute) -> Void)? = nil, addUp: (() -> Void)? = nil,
         shownAt: CGFloat? = nil, selection: SelectionMark? = nil, dated: Bool = false, showsCategory: Bool = true,
         open: @escaping (Transaction) -> Void) {
        self.init(transaction: row.transaction, store: store, menu: menu, shortcuts: shortcuts, namePage: namePage,
                  allFrom: allFrom, addUp: addUp, shownAt: shownAt, selection: selection, open: open) {
            LookPaymentLabel(listed: row, store: store, dated: dated, showsCategory: showsCategory)
        }
    }
}

#if DEBUG
extension PaymentList {
    /// Screenshots: `-sampleSwipe <points> -swipeRow <text>` on a category's list: the first row whose name contains the
    /// text, a summed row too (any row with `-swipeRow` left out), and how far left it shows.
    func debugSwipe() -> (id: String, points: CGFloat)? {
        guard let points = LaunchArguments.value("-sampleSwipe").flatMap(Double.init) else { return nil }
        let text = LaunchArguments.value("-swipeRow") ?? ""
        guard let entry = entries.first(where: { text.isEmpty || $0.title.localizedCaseInsensitiveContains(text) })
        else { return nil }
        return (entry.id, CGFloat(points))
    }
}
#endif

/// A row's page: a bank payment's (`TransactionDetailSheet`), or a receipt's or entry's, or a covered
/// row's receipts.
struct PaymentPageSheet: View {
    let transaction: Transaction
    let store: DashboardStore
    let palette: Palette
    var namePage: String? = nil
    /// A bank payment's page opens with its name's field ready (the row's long press → Rename).
    var renames = false
    /// The month of the list it was opened from, which its "All from" line keeps.
    var month: String? = nil
    var openName: ((DashboardRoute) -> Void)? = nil

    var body: some View {
        switch store.page(for: transaction) {
        case let .receipt(id):
            if let phone = store.phone {
                ReceiptPageSheet(model: ReceiptPageModel(id: id, phone: phone) {
                    await store.reloadAfterTransactionChange()
                }, palette: palette, nameLine: openName == nil ? nil : { store.receiptNameLine(receiptID: id, namePage: namePage, month: month) },
                openName: openName)
            }
        case let .covered(receiptIDs):
            // A withdrawal's covered row: the receipts that took its cash.
            if let phone = store.phone {
                CoveredReceiptsSheet(phone: phone, receiptIDs: receiptIDs, palette: palette) {
                    await store.reloadAfterTransactionChange()
                }
            }
        case .payment:
            TransactionDetailSheet(store: store.transactionDetailStore(for: transaction), palette: palette,
                                   namePage: namePage, startsRenaming: renames, month: month, openName: openName)
        }
    }
}

extension View {
    func paymentListSheets(_ menu: PaymentRowMenu, store: DashboardStore, palette: Palette,
                           selection: Binding<Transaction?>, namePage: String? = nil, showsUndo: Bool = true,
                           pick: @escaping (DashboardRoute) -> Void) -> some View {
        modifier(PaymentListSheets(menu: menu, store: store, palette: palette, selection: selection, namePage: namePage,
                                   showsUndo: showsUndo, pick: pick))
    }
}

private struct PaymentListSheets: ViewModifier {
    @Bindable var menu: PaymentRowMenu
    let store: DashboardStore
    let palette: Palette
    @Binding var selection: Transaction?
    let namePage: String?
    /// False where the list places the undo bar itself.
    let showsUndo: Bool
    let pick: (DashboardRoute) -> Void
    /// The list's month (`DashboardRoute.paymentsMonth`), read here, where the list is, for the page it opens.
    @Environment(\.paymentsMonth) private var month

    func body(content: Content) -> some View {
        content
            .undoBar(Binding(get: { showsUndo ? menu.undo : nil }, set: { menu.undo = $0 }), accent: nil)
            .onChange(of: store.phone?.importEdit) { menu.undo = nil }
            .sheet(isPresented: Binding(get: { menu.changing?.showsRecategorisation == true },
                                        set: { if !$0 { menu.changing?.showsRecategorisation = false } }),
                   onDismiss: { menu.changing = nil }) {
                if let changing = menu.changing { RecategoriseSheet(window: changing, palette: palette) }
            }
            .sheet(isPresented: Binding(get: {
                menu.receiptEdit.map { $0.editing != nil || $0.showsEditResult } ?? false
            }, set: { if !$0 { menu.receiptEdit?.endEdit() } }),
                   onDismiss: { menu.receiptEdit = nil }) {
                if let page = menu.receiptEdit {
                    if page.showsEditResult { ReceiptPageSheet(model: page, palette: palette) }
                    else { ReceiptEditSheet(page: page, palette: palette) }
                }
            }
            .sheet(item: $selection, onDismiss: pageClosed) { transaction in
                PaymentPageSheet(transaction: transaction, store: store, palette: palette, namePage: namePage,
                                 renames: menu.renamesPage == transaction.id, month: month) { route in
                    menu.pendingName = route
                    selection = nil
                }
            }
            .asksForWindow { [selection?.id] }
            .onChange(of: selection?.id, initial: true) { _, id in
                if let id { menu.lastOpened = id }
            }
    }

    private func pageClosed() {
        menu.renamesPage = nil
        guard let route = menu.pendingName else { return }
        menu.pendingName = nil
        pick(route)
    }
}

