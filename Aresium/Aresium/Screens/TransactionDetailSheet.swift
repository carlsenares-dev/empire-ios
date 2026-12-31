import SwiftUI

struct TransactionDetailSheet: View {
    @State var store: TransactionDetailStore
    let palette: Palette
    /// The name's page this page was opened from (its "All from" line would lead back there, so it shows none).
    var namePage: String? = nil
    var startsRenaming = false
    /// The month of the list it was opened from: "All from" opens the name in that month where it has others there.
    var month: String? = nil
    var openName: ((DashboardRoute) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var linked: [String] = []

    var body: some View {
        NavigationStack(path: $linked) {
            PaymentDetailPage(store: store, palette: palette, namePage: namePage, month: month,
                              startsRenaming: startsRenaming,
                              openName: openName, isRoot: true, close: { dismiss() }, openLinked: openLinked)
        }
        .onChange(of: store.dashboardStore.phone?.importEdit) { _, edit in
            guard let edit else { return }
            if edit.removed.contains(store.paymentID) {
                dismiss()
            } else if let index = linked.firstIndex(where: edit.removed.contains) {
                linked.removeSubrange(index...)
            }
        }
        .lookFont(14).foregroundStyle(AresiumColor.ink).tint(AresiumColor.ink)
    }

    /// A link's card: the other payment's page; one already open (this sheet's first page, or one pushed) is gone back
    /// to, so following links never stacks the same two pages over and over.
    private func openLinked(_ id: String) {
        if id == store.paymentID {
            linked = []
        } else if let index = linked.firstIndex(of: id) {
            linked = Array(linked.prefix(through: index))
        } else {
            linked.append(id)
        }
    }
}

/// The pages a payment's links open, named by the sheet's first page before its own windows (`.sheet`, `.alert`). Named
/// after them, in a sheet that comes from a page of another stack, iOS 26 builds an open window's content again with every
/// change and takes away what it asks (alerts, dialogs, menus) before it can be answered.
private struct LinkedPages: ViewModifier {
    let isRoot: Bool
    let dashboardStore: DashboardStore
    let palette: Palette
    let openName: ((DashboardRoute) -> Void)?
    let close: () -> Void
    let openLinked: (String) -> Void

    func body(content: Content) -> some View {
        if isRoot {
            content.navigationDestination(for: String.self) { id in
                LinkedPaymentPage(id: id, dashboardStore: dashboardStore, palette: palette, openName: openName, close: close,
                                  openLinked: openLinked)
            }
        } else {
            content
        }
    }
}

private struct LinkedPaymentPage: View {
    @State private var store: TransactionDetailStore?
    let palette: Palette
    let openName: ((DashboardRoute) -> Void)?
    let close: () -> Void
    let openLinked: (String) -> Void

    init(id: String, dashboardStore: DashboardStore, palette: Palette, openName: ((DashboardRoute) -> Void)?,
         close: @escaping () -> Void, openLinked: @escaping (String) -> Void) {
        _store = State(initialValue: dashboardStore.bankPayment(id).map { dashboardStore.transactionDetailStore(for: $0) })
        self.palette = palette
        self.openName = openName
        self.close = close
        self.openLinked = openLinked
    }

    var body: some View {
        if let store {
            PaymentDetailPage(store: store, palette: palette, openName: openName, isRoot: false, close: close,
                              openLinked: openLinked)
        } else {
            VStack(spacing: 0) {
                SheetPageTitle(title: String(localized: "Payment")).padding(.horizontal, Spacing.wall).padding(.top, 20)
                EmptyMessage(text: String(localized: "This payment is no longer there."), palette: palette)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background { Wall(palette: palette) }
            .sheetTitle(String(localized: "Payment"))
        }
    }
}

/// One payment's page in the sheet's stack: everything the page shows and does (the name's field, the change window,
/// the receipt, the links of money paid back), with its own bar.
private struct PaymentDetailPage: View {
    @Bindable var store: TransactionDetailStore
    let palette: Palette
    var namePage: String? = nil
    /// The month of the list the payment was opened from (`TransactionDetailSheet.month`).
    var month: String? = nil
    var startsRenaming = false
    var openName: ((DashboardRoute) -> Void)? = nil
    /// The sheet's first page (the DEBUG launch arguments act on it only).
    let isRoot: Bool
    /// Done: the whole sheet closes, from any page.
    let close: () -> Void
    /// A link's card: the other payment's page.
    let openLinked: (String) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nameEditor: PaymentRenameModel?
    @State private var nameSelection: TextSelection?
    /// The field selects all of the name once it has the keyboard (a selection set before that is dropped).
    @State private var selectsName = false
    @FocusState private var nameFocused: Bool
    #if DEBUG
    /// Screenshots: `-openOriginal` opens the bank's own row at once and shows the page's end.
    @State private var originalExpanded = LaunchArguments.current.contains("-openOriginal")
    #else
    @State private var originalExpanded = false
    #endif
    #if DEBUG
    @State private var receiptRowsOpen = LaunchArguments.current.contains("-openReceiptText")
    #else
    @State private var receiptRowsOpen = false
    #endif

    var body: some View {
        @Bindable var paybacks = store.paybacks
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SheetPageTitle(title: String(localized: "Payment")).padding(.horizontal, Spacing.wall).padding(.bottom, 14)
                if store.isLoading { ProgressView("Loading…").frame(maxWidth: .infinity).padding(30) }
                if let error = store.loadError {
                    Text(error).foregroundStyle(FormButtonStyle.dangerInk).padding(.vertical)
                        .padding(.horizontal, Spacing.wall)
                    Button("Retry") { Task { await store.load() } }.padding(.horizontal, Spacing.wall)
                }
                if let detail = store.detail { record(detail) }
            }.padding(.vertical, 20)
        }
        .defaultScrollAnchor(showsEnd ? .bottom : .top)
        .tourScrollsToTarget()
        .background { Wall(palette: palette) }
        .tourSpotlight()
        .undoBar($paybacks.undo, accent: nil)
        .onChange(of: store.dashboardStore.phone?.importEdit) { paybacks.undo = nil }
        .tourCard()
        .sheetTitle(String(localized: "Payment"))
        .toolbar { toolbar }
        .modifier(LinkedPages(isRoot: isRoot, dashboardStore: store.dashboardStore, palette: palette, openName: openName,
                              close: close, openLinked: openLinked))
        .sheet(isPresented: Binding(get: {
            store.receiptEditor.map { $0.editing != nil || $0.showsEditResult } ?? false
        }, set: { if !$0 { store.closeReceiptEditor() } })) {
            if let page = store.receiptEditor {
                if page.showsEditResult { ReceiptPageSheet(model: page, palette: palette) }
                else { ReceiptEditSheet(page: page, palette: palette) }
            }
        }
        .sheet(isPresented: $store.showsRecategorisation) {
            RecategoriseSheet(window: store, palette: palette)
        }
        .sheet(item: $paybacks.window) { window in
            PaybackSheet(window: window, store: store.dashboardStore, palette: palette)
        }
        .makesWay(isRoot && nameEditor == nil)
        // While the name is edited the page closes only with Save or Cancel, so nothing typed is lost by a swipe.
        .interactiveDismissDisabled(nameEditor != nil && (nameEditor?.hasChanges == true || store.isSaving
                                                          || nameEditor?.asks == true))
        .alert(renameQuestionTitle, isPresented: renameQuestionShown, presenting: nameEditor?.question) { question in
            Button("All \(question.allCount)") { Task { await nameEditor?.answer(all: true) } }
            Button("Only this one", role: .cancel) { Task { await nameEditor?.answer(all: false) } }
        } message: { question in
            Text("With All, new payments from \(question.bankName) get the name too.")
        }
        .alert(bankNameTitle, isPresented: bankNameShown, presenting: nameEditor?.bankNameQuestion) { question in
            Button("All \(question.count)") { Task { await nameEditor?.answerBankName(.all) } }
            if question.onlyThis != nil {
                Button("Only this one") { Task { await nameEditor?.answerBankName(.onlyThis) } }
            }
            Button("Cancel", role: .cancel) { Task { await nameEditor?.answerBankName(.cancel) } }
        } message: { question in
            Text("“\(question.shopName)” is your name for every payment from \(question.bankName).")
        }
        .onChange(of: nameEditor?.isDone == true) { _, done in if done { endRename() } }
        // A link made, changed or removed (here, on a payment opened from a link, or undone) builds the dashboard
        // again: the page reads its payment again, quietly.
        .onChange(of: store.dashboardStore.revision) { Task { await store.refresh() } }
        .task { await store.paybacks.load() }
        .task {
            if store.detail == nil { await store.load() }
            if startsRenaming { beginRename() }
            // Sample-only routing for repeatable simulator screenshots, like the
            // existing -sampleCategory / -sampleMonth launch arguments.
            #if DEBUG
            guard isRoot else { return }
            let arguments = LaunchArguments.current
            // The change sheet open (read-only or editable sample): `-sampleRecategorise switch|add`, `-samplePick <category>`
            // chooses one in it.
            if let index = arguments.firstIndex(of: "-sampleRecategorise"), arguments.indices.contains(index + 1) {
                store.beginRecategorisation()
                store.mode = arguments[index + 1] == "add" ? .add : .switchCategory
                if let pick = LaunchArguments.value("-samplePick") { store.select(pick) }
                if let text = LaunchArguments.value("-categorySearch") { store.picks.search(text) }
                if let pick = LaunchArguments.value("-otherCategoryPick") { store.pickFromOtherSide(pick) }
                await debugNewCategory()
                if arguments.contains("-sampleAddSave"), !store.isSample {
                    try? await Task.sleep(for: .milliseconds(900))
                    await store.save()
                    if let answer = LaunchArguments.value("-sampleRemoveAnswer"), store.removeCurrentQuestion != nil {
                        try? await Task.sleep(for: .milliseconds(900))
                        await store.answerRemoveCurrent(remove: answer == "remove")
                    }
                }
            }
            // Phone sample: a Switch to this category at once (the "also the N others" question follows).
            if !store.isSample, let index = arguments.firstIndex(of: "-samplePhoneSwitch"),
               arguments.indices.contains(index + 1) {
                store.beginRecategorisation()
                store.select(arguments[index + 1])
                // After the sheet has come up: a question asked while it still slides in is not shown.
                try? await Task.sleep(for: .milliseconds(900))
                await store.save()
            }
            // Phone sample: the joined receipt's Edit at once (`-editReceipt`).
            if !store.isSample, arguments.contains("-editReceipt"), store.receipt != nil {
                await store.editReceipt()
                store.receiptEditor?.debugType(total: LaunchArguments.value("-editReceiptTotal"))
            }
            // Phone sample: the name's field open at once (`-openRename`; `-renameText`, `-renameSave`,
            // `-renameBankName` in it), or the "All from" line tapped (`-openAllFrom`).
            if arguments.contains("-openRename") {
                beginRename()
                await debugFillName()
            }
            if arguments.contains("-openAllFrom"), let openName, let line = store.nameRoute(namePage: namePage) {
                try? await Task.sleep(for: .milliseconds(600))
                openName(line.route)
            }
            await debugPayback()
            #endif
        }
    }

    #if DEBUG
    private func debugNewCategory() async {
        let created = await store.newCategory.debugLaunch(begin: store.beginNewCategory) { await store.createCategory() }
        guard created, LaunchArguments.current.contains("-newCategorySave") else { return }
        try? await Task.sleep(for: .milliseconds(600))
        await store.save()
        guard let answer = LaunchArguments.value("-newCategoryAnswer"), store.followUp != nil else { return }
        try? await Task.sleep(for: .milliseconds(900))
        store.answer(answer == "all" ? .all : .onlySelected)
    }
    #endif

    #if DEBUG
    private func debugPayback() async {
        let arguments = LaunchArguments.current
        guard !store.isSample, arguments.contains("-openPayback") || arguments.contains("-editPayback")
                || arguments.contains("-openLinked") else { return }
        for _ in 0..<60 where store.detail == nil || !store.paybacks.isLoaded {
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard let detail = store.detail else { return }
        let links = PaybackSectionContent(detail: detail, state: store.paybacks.state).links
        try? await Task.sleep(for: .milliseconds(600))
        if arguments.contains("-openPayback") { store.paybacks.begin(detail: detail) }
        if arguments.contains("-editPayback"), let link = links.first { store.paybacks.edit(link, detail: detail) }
        if arguments.contains("-openLinked"), let link = links.first { openLinked(link.payment) }
    }
    #endif

    /// DEBUG `-openOriginal`: the page opens at its end, where the bank's own row is.
    private var showsEnd: Bool {
        #if DEBUG
        isRoot && (LaunchArguments.current.contains("-openOriginal") || LaunchArguments.current.contains("-scrollToPayback"))
        #else
        false
        #endif
    }

    // MARK: the bar

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if let editor = nameEditor {
            // While the name is edited: Cancel and Save, as in every iOS edit (the page's Done would leave the edit).
            ToolbarItem(placement: .cancellationAction) {
                DiscardingCancel(asks: editor.hasChanges, question: Text("Discard your changes?")) { endRename() }
                    .disabled(store.isSaving)
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .confirmationAction) {
                // The spinner in the word's place while it saves; the word muted by hand while it cannot save (the
                // bar's glass button shows no difference by itself).
                Button { Task { await editor.save() } } label: {
                    if editor.working == .save {
                        ProgressView().tint(AresiumColor.ink)
                    } else {
                        Text("Save").fontWeight(.semibold).foregroundStyle(editor.canSave ? AresiumColor.ink : AresiumColor.muted)
                    }
                }
                .disabled(!editor.canSave)
                .whileWorking(store.isSaving, tapped: editor.working == .save)
                .accessibilityIdentifier("saveName")
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                Button { close() } label: { Text("Done").fontWeight(.semibold).foregroundStyle(AresiumColor.ink) }
            }
            .sharedBackgroundVisibility(.hidden)                    // a plain word, as every Done in the app
        }
    }

    /// The name's field opens with the name selected and the keyboard up.
    private func beginRename() {
        guard store.offersRename, !store.isSaving, nameEditor == nil else { return }
        nameEditor = PaymentRenameModel(store: store)
        selectsName = true
        nameFocused = true
    }

    /// Once the field has the keyboard: all of the name selected, so typing replaces it.
    private func selectName() async {
        guard selectsName, nameFocused, let editor = nameEditor else { return }
        selectsName = false
        await Task.yield()
        nameSelection = TextSelection(range: editor.text.startIndex..<editor.text.endIndex)
    }

    private func endRename() {
        nameFocused = false
        nameEditor = nil
        nameSelection = nil
        selectsName = false
    }

    /// The title: the name, with its pen while it can be edited where it stands; the bank's name small under an own name.
    @ViewBuilder private func title(_ detail: TransactionDetail) -> some View {
        if let editor = nameEditor, let info = store.renameInfo {
            nameField(editor, info: info)
        } else {
            VStack(alignment: .center, spacing: 3) {
                if store.offersRename {
                    // A tap on the name or on its pen: nothing else on the title takes taps.
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Button { beginRename() } label: {
                            WholeWords(detail.place).lookFont(22, weight: .bold).foregroundStyle(AresiumColor.ink)
                                .multilineTextAlignment(.center)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityHint(Text("Rename"))
                        .accessibilityIdentifier("paymentName")
                        PenButton(label: Text("Rename"), palette: palette) { beginRename() }
                            .accessibilityIdentifier("renamePayment")
                    }
                } else {
                    WholeWords(detail.place).lookFont(22, weight: .bold).multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                }
                if let bankName = detail.bankName {
                    Text(bankName).aresiumType(.note).foregroundStyle(AresiumColor.ink2)
                        .accessibilityLabel(Text("Bank’s name: \(bankName)"))
                }
            }
        }
    }

    /// The name as a field where the title stands (its text in the title's place, a field's box around it), what renaming
    /// changes, and "Use the bank’s name" while an own name shows.
    private func nameField(_ editor: PaymentRenameModel, info: PaymentRenameInfo) -> some View {
        @Bindable var editor = editor
        let shape = RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TextField(text: $editor.text, selection: $nameSelection,
                          prompt: Text(verbatim: info.bankName).foregroundStyle(AresiumColor.muted)) {
                    Text("Name")
                }
                .lookFont(22, weight: .bold).foregroundStyle(AresiumColor.ink)
                .focused($nameFocused)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { Task { await editor.save() } }
                .onChange(of: editor.text) { _, _ in editor.limitText() }
                .onChange(of: nameFocused) { _, _ in Task { await selectName() } }
                .accessibilityIdentifier("nameField")
                if !editor.text.isEmpty {
                    // The field's clear button, as UIKit's: back to the bank's name as the placeholder.
                    Button { editor.text = "" } label: {
                        Image(systemName: "xmark.circle.fill").scaledFont(17).foregroundStyle(AresiumColor.muted)
                            .minimumTapArea()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Clear"))
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(AresiumColor.fill, in: shape)
            .overlay(shape.strokeBorder(AresiumColor.rowLine))
            .contentShape(shape)
            .onTapGesture { nameFocused = true }
            .padding(.horizontal, -10)          // the name stays where it stood; the box reaches into the margin
            .disabled(store.isSaving)
            VStack(alignment: .leading, spacing: 3) {
                Text("Your bank’s name: \(info.bankName)").foregroundStyle(AresiumColor.ink2)
                Text("Only the name you see changes. Categories and sorting stay as they are.")
                    .foregroundStyle(AresiumColor.muted)
            }
            .lookFont(12.5)
            .fixedSize(horizontal: false, vertical: true)
            if let error = store.saveError, !store.showsRecategorisation {
                Text(error).lookFont(13).foregroundStyle(FormButtonStyle.dangerInk)
                    .accessibilityIdentifier("renameError")
            }
            if info.ownName != nil {
                Button { Task { await editor.useBankName() } } label: {
                    BusyLabel(text: Text("Use the bank’s name"), busy: editor.working == .bankName)
                }
                .buttonStyle(.plain).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.steel)
                .frame(minHeight: 44)
                .whileWorking(store.isSaving, tapped: editor.working == .bankName)
                .padding(.top, 2)
                .accessibilityIdentifier("useBankName")
            }
        }
        .padding(.bottom, 10)
    }

    /// As the category change asks: the count is on the button, so the sentence reads right for one payment or many.
    private var renameQuestionTitle: Text {
        guard let question = nameEditor?.question else { return Text(verbatim: "") }
        return Text("Also the other payments from \(question.bankName)?")
    }

    private var renameQuestionShown: Binding<Bool> {
        // A button answers first, so the dismissal that follows finds nothing left to answer.
        Binding(get: { nameEditor?.question != nil }, set: { shown in
            if !shown, nameEditor?.question != nil { Task { await nameEditor?.answer(all: false) } }
        })
    }

    private var bankNameTitle: Text {
        guard let question = nameEditor?.bankNameQuestion else { return Text(verbatim: "") }
        return Text("Use the bank’s name for all \(question.count) payments?")
    }

    private var bankNameShown: Binding<Bool> {
        Binding(get: { nameEditor?.bankNameQuestion != nil }, set: { shown in
            if !shown, nameEditor?.bankNameQuestion != nil { Task { await nameEditor?.answerBankName(.cancel) } }
        })
    }

    #if DEBUG
    /// Screenshots: `-renameText <text>` types a name, `-renameSave` then saves (the question, when it asks),
    /// `-renameBankName` taps "Use the bank’s name".
    private func debugFillName() async {
        guard let editor = nameEditor else { return }
        try? await Task.sleep(for: .milliseconds(700))
        if let text = LaunchArguments.value("-renameText") {
            editor.text = text
            nameSelection = nil
        }
        try? await Task.sleep(for: .milliseconds(900))
        if LaunchArguments.current.contains("-renameSave") { await editor.save() }
        if LaunchArguments.current.contains("-renameBankName") { await editor.useBankName() }
    }
    #endif

    // MARK: the page

    /// The payment's badge, name, amount and day at the top, its details in one block, what can be done with it as rows
    /// in another (`rowBlock`: plain rows on the wall with hairlines).
    @ViewBuilder private func record(_ detail: TransactionDetail) -> some View {
        let page = PaymentPage(detail)
        VStack(spacing: 6) {
            PaymentBadge(detail: detail, category: badgeCategory(detail), palette: palette).padding(.bottom, 6)
            title(detail).tourAnchor(.paymentName)
            PageFigure(amount: PaymentAmount.big(detail), size: 34).padding(.top, 2)
            if let bill = detail.paypalCardBill {
                Text(verbatim: bill.bookedLine()).aresiumType(.note).foregroundStyle(AresiumColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(page.date).aresiumType(.note).foregroundStyle(AresiumColor.ink2)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Spacing.wall).padding(.bottom, 24)
        lines(of: detail, page: page)
            .padding(.horizontal, Spacing.inner).padding(.vertical, 2)
            .rowBlock(palette)
        if let receipt = store.receipt {
            receiptSection(receipt).padding(.horizontal, Spacing.inner).padding(.vertical, 14)
                .rowBlock(palette, rule: true).padding(.top, 16)
        }
        VStack(alignment: .leading, spacing: 0) {
            if detail.paypalMark == .purchaseCounts {
                countRow(PaypalPairWording.countToo(), symbol: PaypalPairSymbol.countToo, identifier: "countToo") { await store.countToo() }
            } else if detail.paypalMark == .apart {
                countRow(PaypalPairWording.countOnce(), symbol: PaypalPairSymbol.countOnce, identifier: "countOnce") { await store.countOnce() }
            }
            if let openName, let line = store.nameRoute(namePage: namePage, month: month), let name = line.route.name {
                Button { openName(line.route) } label: {
                    AllFromLine(name: name, group: line.group, palette: palette,
                                month: line.route.month)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("allFromName")
                .overlay(alignment: .top) { CardDivider(palette: palette, inset: Spacing.actionText) }
            }
            if let bill = detail.paypalCardBill {
                PaypalCardBillSection(bill: bill, open: openLinked)
                    .overlay(alignment: .top) { CardDivider(palette: palette, inset: Spacing.actionText) }
            }
            PaybackSection(detail: detail, links: store.paybacks, palette: palette, open: openLinked)
                .overlay(alignment: .top) { CardDivider(palette: palette, inset: Spacing.actionText) }
            if let rows = detail.originalRows {
                original(rows, title: page.originalTitle)
                    .overlay(alignment: .top) { CardDivider(palette: palette, inset: Spacing.actionText) }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: AresiumRadius.large, style: .continuous))
        .rowBlock(palette)
        .padding(.top, 16)
    }

    /// Whether the payment counts beside its purchase in PayPal's file: a tap changes it at once, or asks for a category.
    private func countRow(_ title: String, symbol: String, identifier: String, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            ActionRow(symbol: symbol, title: title, palette: palette) {
                if store.isSaving { ProgressView().tint(AresiumColor.ink2) }
            }
        }
        .buttonStyle(.plain)
        .disabled(store.isSaving)
        .accessibilityIdentifier(identifier)
    }

    /// The payment's category, for its badge: its icon and colour as its rows show them.
    private func badgeCategory(_ detail: TransactionDetail) -> Category? {
        store.dashboardStore.category(detail.category, side: detail.amount < 0 ? .expenses : .income)
            ?? store.dashboardStore.category(detail.category, side: detail.amount < 0 ? .income : .expenses)
    }

    /// "As in your bank’s file": a row that opens the bank's own fields below it, in the bank file's figures.
    private func original(_ rows: [DetailRow], title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { originalExpanded.toggle() }
            } label: {
                ActionRow(symbol: "doc.text", title: title, palette: palette) {
                    Image(systemName: "chevron.right").scaledFont(12, weight: .semibold)
                        .foregroundStyle(AresiumColor.muted)
                        .rotationEffect(.degrees(originalExpanded ? 90 : 0))
                }
            }
            .buttonStyle(.plain)
            .accessibilityValue(originalExpanded ? Text("Shown") : Text("Hidden"))
            if originalExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(rows) { row in
                        VStack(alignment: .leading, spacing: 3) {
                            WholeWords(row.label).foregroundStyle(AresiumColor.muted)
                            Text(row.value).foregroundStyle(AresiumColor.ink2)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .lookNumberFont(11).textSelection(.enabled)
                .padding(.leading, Spacing.actionText).padding(.trailing, Spacing.inner).padding(.bottom, 14)
            }
        }
    }

    /// The page's rows: the label beside its value, the labels in one column as wide as the longest and clearly apart
    /// from the values (German's "Verwendungszweck" fills it); at the accessibility text sizes each label above its value.
    @ViewBuilder private func lines(of detail: TransactionDetail, page: PaymentPage) -> some View {
        let lines = Line.all(detail: detail, page: page)
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(lines) { line in
                    VStack(alignment: .leading, spacing: 5) {
                        LookName(line.label, .note, ink: AresiumColor.ink2)    // smaller rather than broken inside a word
                        value(line, detail: detail, page: page)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 11)
                    .overlay(alignment: .bottom) { if line.id != lines.last?.id { divider } }
                }
            }
        } else {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 24, verticalSpacing: 0) {
                ForEach(lines) { line in
                    GridRow {
                        label(line).fixedSize().padding(.vertical, 12)
                        value(line, detail: detail, page: page).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 12)
                    }
                    if line.id != lines.last?.id { divider.gridCellUnsizedAxes(.horizontal) }
                }
            }
        }
    }

    private func label(_ line: Line) -> some View {
        Text(line.label).aresiumType(.note).foregroundStyle(AresiumColor.ink2)
    }

    @ViewBuilder private func value(_ line: Line, detail: TransactionDetail, page: PaymentPage) -> some View {
        Group {
            switch line {
            case .category:
                if !store.changesCategory {
                    VStack(alignment: .leading, spacing: 3) {
                        CategoryChip(name: detail.category, palette: palette)
                        if detail.paypalMark != nil, let reason = page.categoryReason {
                            Text(verbatim: reason).lookFont(12.5).foregroundStyle(AresiumColor.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("categoryReason")
                        }
                    }
                } else {
                    HStack(alignment: .center, spacing: 4) {
                        Button { store.beginRecategorisation() } label: {
                            CategoryChip(name: detail.category, palette: palette).minimumTapArea()
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(Text("Change category"))
                        .accessibilityIdentifier("categoryChip")
                        PenButton(label: Text("Change category"), palette: palette) { store.beginRecategorisation() }
                            .accessibilityIdentifier("changeCategory")
                    }
                    .tourAnchor(.change)
                }
            case .tags:
                // The extra categories: a tap opens Add, or Switch if the payment is a transfer.
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(detail.tags, id: \.self) { name in
                        let chip = CategoryChip(name: name, palette: palette)
                        if !store.changesCategory {
                            chip
                        } else {
                            Button { store.beginRecategorisation(mode: .add) } label: { chip.minimumTapArea() }
                                .buttonStyle(.plain)
                                .accessibilityHint(Text("Change category"))
                        }
                    }
                }
            case .account:
                if let account = page.account {
                    VStack(alignment: .leading, spacing: 3) {
                        if let name = account.name { Text(name) }
                        if let iban = account.iban {
                            Text(verbatim: iban).lookNumberFont(12, weight: .regular).foregroundStyle(AresiumColor.ink2)
                        }
                        if let note = account.note {
                            Text(note).lookFont(12.5).foregroundStyle(AresiumColor.ink2)
                        }
                    }
                }
            case let .row(row):
                Text(row.value)
            }
        }.lookFont(15, weight: .regular).foregroundStyle(AresiumColor.ink).textSelection(.enabled)
    }

    private var divider: some View { Rectangle().fill(AresiumColor.rowLine).frame(height: 0.5) }

    private func receiptSection(_ receipt: LedgerReceipt) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Receipt").font(Font.system(.headline)).foregroundStyle(AresiumColor.ink)
            Text(verbatim: ReceiptPageWording.title(receipt)).lookFont(13.5)
            Text(verbatim: ReceiptPageWording.line(receipt, withState: false)).lookFont(12.5)
                .foregroundStyle(AresiumColor.ink2)
            if !receipt.rows.isEmpty {
                ReceiptTextDisclosure(rows: receipt.rows, isExpanded: $receiptRowsOpen).padding(.horizontal, -4)
                    .padding(.top, 6)
            }
            if let error = store.saveError, !store.showsRecategorisation {
                Text(error).lookFont(12.5).foregroundStyle(FormButtonStyle.dangerInk)
            }
            // 44 pt to tap each, and apart, as Unjoin acts at once.
            HStack(spacing: 24) {
                Button { Task { await store.editReceipt() } } label: { Text("Edit").linkTapArea() }
                Button { Task { await store.unjoinReceipt() } } label: { Text("Unjoin").linkTapArea() }
            }
            .buttonStyle(.plain).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.steel).disabled(store.isSaving)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private enum Line: Identifiable {
        case category, tags, account
        case row(DetailRow)

        var id: String {
            switch self {
            case .category: "category"
            case .tags: "tags"
            case .account: "account"
            case let .row(row): "row:" + row.label
            }
        }

        var label: String {
            switch self {
            case .category: String(localized: "Category")
            case .tags: String(localized: "Also in")
            case .account: String(localized: "Account")
            case let .row(row): row.label
            }
        }

        static func all(detail: TransactionDetail, page: PaymentPage) -> [Line] {
            [.category] + (detail.tags.isEmpty ? [] : [.tags])
                + (page.account == nil ? [] : [.account]) + page.rows.map(Line.row)
        }
    }
}

/// The link at the end of one month's list to the same payments over every month ("All from REWE", "Groceries in every
/// month"): the words in the link colour with a chevron, at least 44 pt high. The chevron is part of the text, held to the
/// last word by a no-break space, so it ends the last line however the words wrap.
struct AllMonthsLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            let chevron = Text(Image(systemName: "chevron.right")).font(.system(.caption2, weight: .bold))
            Text("\(Text(verbatim: title + "\u{00A0}"))\(chevron)")
                .font(.system(.subheadline, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(AresiumColor.link)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(.isLink)
    }
}

struct AllFromLine: View {
    /// The name the line opens: it reads as that page's header does, the name as its payment rows write it
    /// (`PaymentNameRoute.shownTitle`), not the bank's text.
    let name: PaymentNameRoute
    let group: PaymentNameGroup
    let palette: Palette
    /// A link to the name in one month: its title says the month; the name's figures over every month would not fit it.
    var month: String? = nil

    var body: some View {
        ActionRow(symbol: "rectangle.stack",
                  title: NameWording.allFrom(name.shownTitle(newest: group.newestPayment), month: month),
                  line: month == nil ? NameWording.summary(group) : nil,
                  palette: palette) {
            Image(systemName: "chevron.right").scaledFont(12, weight: .semibold).foregroundStyle(AresiumColor.muted)
        }
        .contentShape(RoundedRectangle(cornerRadius: AresiumRadius.large, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A row of the payment's actions: a symbol, bare in steel, the title (and a line under it), and what stands at the
/// right (a chevron); at least 44 pt high.
struct ActionRow<Trailing: View>: View {
    let symbol: String
    let title: String
    var line: String? = nil
    let palette: Palette
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).scaledFont(17, weight: .medium)
                .foregroundStyle(AresiumColor.steel)
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                WholeWords(title).font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink).lineLimit(typeSize.lines(2))
                if let line {
                    Text(verbatim: line).aresiumType(.note).foregroundStyle(AresiumColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, Spacing.inner).padding(.vertical, 11)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

struct PenButton: View {
    let label: Text
    let palette: Palette
    let action: () -> Void
    /// Small beside the text it changes, and growing with it at the larger text sizes.
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 15

    var body: some View {
        Button(action: action) {
            Image(systemName: "pencil").font(.system(size: size, weight: .medium)).foregroundStyle(AresiumColor.muted)
                .minimumTapArea()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A category's name on the payment page, the change window's heading and a receipt's page: its words in steel, no
/// chip around them, as the look's links.
struct CategoryChip: View {
    let name: String
    let palette: Palette
    var body: some View {
        WholeWords(CategoryName.shown(name)).aresiumType(.bodyStrong).foregroundStyle(AresiumColor.steel)
    }
}

/// The payment page's large mark: its category's bare symbol, steel or its colour as Display says, as its rows show
/// it; without a known category, the name's first letter in the second ink.
struct PaymentBadge: View {
    let detail: TransactionDetail
    let category: Category?
    let palette: Palette
    @Environment(\.categoryIcons) private var style
    @Environment(\.chrome) private var chrome
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 36

    var body: some View {
        let side = min(size, 60) * 1.6
        Group {
            if let category {
                Image(systemName: CategorySymbol.name(for: category.icon))
                    .symbolVariant(.fill)
                    .font(.system(size: min(size, 60), weight: .semibold))
                    .foregroundStyle(style == .colour ? AnyShapeStyle(CategoryHue.of(category.color).color)
                                                      : chrome.glyph.style(in: CGSize(width: side, height: side)))
            } else {
                Text(verbatim: String(detail.place.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
                    .font(.system(size: min(size, 60), weight: .semibold)).foregroundStyle(AresiumColor.ink2)
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

enum PaymentAmount {
    static func big(_ detail: TransactionDetail, language: AppLanguage = .current) -> String {
        if let bill = detail.paypalCardBill { return bill.countedAmount(language: language) }
        guard HomeCurrency.current.counts(detail.currency) else {
            return ForeignMoney.signed(detail.amount, code: detail.currency, language: language)
        }
        return (detail.amount < 0 ? "−" : "+") + Money.precise(abs(detail.amount), language: language)
    }
}
