import SwiftUI

struct ReceiptPageView: View {
    @State var model: ReceiptPageModel
    let palette: Palette
    /// The "All from <name>" card's name and payments, read as the page draws (an Edit may change the shop); nil: no
    /// card (a page opened where no name's page can be shown, as Settings → Receipts).
    var nameLine: (() -> NameLine?)? = nil
    /// The card's tap: the list this page was opened from closes it and shows the name's page.
    var openName: ((DashboardRoute) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var confirmsDelete = false
    @State private var choosingPayment = false
    @State private var choosingSource = false
    #if DEBUG
    @State private var rowsOpen = LaunchArguments.current.contains("-openReceiptText")
    #else
    @State private var rowsOpen = false
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let notice = model.notice { ReceiptFeedback(line: notice).padding(.bottom, 14) }
                if let receipt = model.receipt { page(receipt) }
                else if let problem = model.problem { FormProblem(text: problem) }
                else { ProgressView().tint(AresiumColor.ink2).frame(maxWidth: .infinity).padding(30) }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
        .navigationTitle(isEntry ? Text("Cash entry") : Text("Receipt")).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                // In the bar the spinner stands in the word's place while Edit's window loads, as in Apple's bars. The
                // word is greyed by hand: under the sheet's tint iOS 26 draws a disabled bar button in full ink.
                Button { Task { await model.beginEdit() } } label: {
                    if model.working == .edit {
                        ProgressView().tint(AresiumColor.ink)
                    } else {
                        Text("Edit").foregroundStyle(model.isWorking || model.receipt == nil ? AresiumColor.muted : AresiumColor.ink)
                    }
                }
                .disabled(model.receipt == nil)
                .whileWorking(model.isWorking, tapped: model.working == .edit)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .navigationDestination(isPresented: $choosingPayment) { ReceiptJoinList(model: model, palette: palette).settingsBack() }
        .navigationDestination(isPresented: $choosingSource) {
            PaidFromList(sources: { model.cash == nil ? nil : model.sources }, day: model.receipt?.date ?? "",
                         selected: model.receipt?.paidFrom) { source in
                Task { await model.setPaidFrom(source) }
            }
            .settingsBack()
        }
        .sheet(isPresented: Binding(get: { model.editing != nil }, set: { if !$0 { model.endEdit() } })) {
            ReceiptEditSheet(page: model, palette: palette)
        }
        .confirmationDialog(isEntry ? Text("Delete this entry?") : Text("Delete this receipt?"), isPresented: $confirmsDelete,
                            titleVisibility: .visible) {
            Button(role: .destructive) { Task { await model.delete() } } label: {
                isEntry ? Text("Delete entry") : Text("Delete receipt")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if !isEntry { Text("Its bank payment, if it has one, counts as before.") }
            else if model.receipt?.direction == .in { Text("What was paid from it is taken from other cash again.") }
            else { Text("It no longer counts in its category.") }
        }
        .task {
            if model.receipt == nil { await model.load() }
            #if DEBUG
            // Screenshots: `-openPaidFrom` opens Paid from once the page has loaded.
            if LaunchArguments.current.contains("-openPaidFrom"), model.hasPaidFrom { choosingSource = true }
            // Screenshots: `-editReceipt` opens Edit at once (`-editReceiptTotal <text>` types a new total in it).
            if LaunchArguments.current.contains("-editReceipt"), model.editing == nil {
                await model.beginEdit()
                model.debugType(total: LaunchArguments.value("-editReceiptTotal"))
            }
            // Screenshots: `-tapWork category|unjoin|delete` taps that button once the page has loaded (with
            // `-holdWork` its spinner stays).
            switch LaunchArguments.value("-tapWork") {
            case "category":
                if let other = model.choices.first(where: { $0.id != model.receipt?.category }) {
                    await model.setCategory(other.id)
                }
            case "unjoin": await model.unjoin()
            case "delete": await model.delete()
            default: break
            }
            #endif
        }
        .onChange(of: model.phone.importEdit) {
            choosingPayment = false
            choosingSource = false
            Task { await model.load() }
        }
        .onChange(of: model.isDeleted) { _, deleted in if deleted { dismiss() } }
    }

    /// A hand entry (Add cash), not a scanned receipt.
    private var isEntry: Bool { model.receipt?.kind == .manual }

    @ViewBuilder private func page(_ receipt: LedgerReceipt) -> some View {
        VStack(spacing: 7) {
            Text(verbatim: ReceiptPageWording.title(receipt)).font(Font.system(.title2, weight: .bold)).foregroundStyle(AresiumColor.ink)
            PageFigure(amount: ReceiptPageWording.amount(receipt), size: 34)
            Text(verbatim: PaymentWording.date(receipt.date) ?? receipt.date).font(Font.system(.footnote, weight: .medium))
                .foregroundStyle(AresiumColor.ink2)
        }
        .multilineTextAlignment(.center)
        .padding(.bottom, 20)
        if let openName, let line = nameLine?(), let name = line.route.name {
            Button { openName(line.route) } label: { AllFromLine(name: name, group: line.group, palette: palette, month: line.route.month) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("allFromName")
                .padding(.bottom, 12)
        }
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 0) {
            if receipt.direction == .in {
                // Cash received: what it still holds, after what was paid from it.
                if model.knowsWhatIsLeft {
                    line(String(localized: "Left")) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: ReceiptPageWording.left(receipt, movement: model.movement))
                            Text(verbatim: ReceiptPageWording.standing(receipt)).font(Font.system(.footnote, weight: .medium))
                                .foregroundStyle(AresiumColor.ink2)
                        }
                    }
                }
            } else {
                line(String(localized: "Paid by")) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: ReceiptPageWording.method(receipt.method))
                        if let note = ReceiptPageWording.methodNote(receipt) {
                            Text(verbatim: note)
                                .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                        }
                        if let cost = ReceiptPageWording.homeAmount(receipt) {
                            Text(verbatim: cost).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                        }
                    }
                }
            }
            if model.hasPaidFrom {
                line(String(localized: "Paid from")) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: model.paidFromChoice)
                        if let from = model.paidFromLine {
                            Text(verbatim: from).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Button { choosingSource = true } label: {
                            BusyLabel(text: Text("Change"), busy: model.working == .paidFrom).linkTapArea()
                        }
                        .buttonStyle(.plain).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.steel)
                        .whileWorking(model.isWorking, tapped: model.working == .paidFrom)
                    }
                }
            }
            if receipt.state != .joined {
                line(String(localized: "Category")) {
                    VStack(alignment: .leading, spacing: 8) {
                        WholeWords(CategoryName.shown(model.categoryName ?? CategoryName.uncategorised))
                        Menu {
                            Picker(String(localized: "Category"), selection: Binding(
                                get: { receipt.category },
                                set: { category in Task { await model.setCategory(category) } })) {
                                ForEach(model.choices) { choice in Text(verbatim: choice.name).tag(choice.id) }
                            }
                        } label: {
                            BusyLabel(text: Text("Change"), busy: model.working == .category).linkTapArea()
                        }
                        .buttonStyle(.plain).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.steel)
                        .whileWorking(model.isWorking, tapped: model.working == .category)
                    }
                }
            }
            if model.paymentLeftOut {
                FormNote(text: String(localized: "The linked payment is outside the numbers."))
            }
            if let payment = model.payment {
                line(String(localized: "Bank payment")) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: payment.place)
                        Text(verbatim: [PaymentWording.date(payment.bookingDate) ?? payment.bookingDate,
                                        ForeignMoney.payment(payment.amountValue, currency: payment.countedCurrency)]
                                        .joined(separator: ", "))
                            .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                        Button { Task { await model.unjoin() } } label: {
                            BusyLabel(text: Text("Unjoin"), busy: model.working == .unjoin).linkTapArea()
                        }
                        .buttonStyle(.plain).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.steel)
                        .whileWorking(model.isWorking, tapped: model.working == .unjoin)
                    }
                }
            }
        }
        .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink)
        if let problem = model.problem { FormProblem(text: problem).padding(.top, 14) }
        if !receipt.rows.isEmpty {
            ReceiptTextDisclosure(rows: receipt.rows, isExpanded: $rowsOpen).padding(.top, 20).padding(.horizontal, -4)
        }
        VStack(spacing: 10) {
            if receipt.state == .waiting, receipt.kind == .receipt {
                Button {
                    choosingPayment = true
                } label: {
                    Text("Join with a payment…")
                }
                .buttonStyle(LookWordButtonStyle())
                .disabled(model.isWorking)
            }
            Button(role: .destructive) {
                confirmsDelete = true
            } label: {
                BusyLabel(text: isEntry ? Text("Delete entry") : Text("Delete receipt"), busy: model.working == .delete,
                          tint: FormButtonStyle.dangerInk)
                    .foregroundStyle(FormButtonStyle.dangerInk)
            }
            .buttonStyle(FormButtonStyle(kind: .destructive, accent: nil, busy: model.working == .delete))
            .whileWorking(model.isWorking, tapped: model.working == .delete)
        }
        .padding(.top, 28)
    }

    /// One labelled row; at the accessibility text sizes the label stands above its value.
    @ViewBuilder private func line(_ label: String, @ViewBuilder value: () -> some View) -> some View {
        if typeSize.isAccessibilitySize {
            GridRow {
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: label).font(Font.system(.caption, weight: .semibold)).foregroundStyle(AresiumColor.muted)
                    value()
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
                .gridCellColumns(2)
            }
        } else {
            GridRow {
                Text(verbatim: label).font(Font.system(.caption, weight: .semibold)).foregroundStyle(AresiumColor.muted)
                    .fixedSize().padding(.vertical, 10)
                value().frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
            }
        }
        Rectangle().fill(AresiumColor.rowLine).frame(height: 1).gridCellUnsizedAxes(.horizontal)
    }
}

struct ReceiptEditSheet: View {
    let page: ReceiptPageModel
    let palette: Palette

    var body: some View {
        NavigationStack {
            Group {
                switch page.editing?.phase {
                case .checking(let check)?:
                    ReceiptCheckView(model: check, palette: palette) { await page.saveEdit(check) }
                case .asking(let question)?:
                    ReceiptQuestionView(question: question, palette: palette, problem: page.problem,
                                        answer: { paymentID in await page.answerEdit(question, with: paymentID) },
                                        later: { page.endEdit() })
                case .entry(let entry)?:
                    CashEntryView(model: entry) { await page.saveEntry(entry) }
                case nil:
                    Color.clear
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The question has Later (ReceiptQuestionView).
                if case .checking(let check)? = page.editing?.phase {
                    ToolbarItem(placement: .cancellationAction) {
                        DiscardingCancel(asks: check.hasSomethingToDiscard, question: Text("Discard your changes?")) {
                            page.endEdit()
                        }
                        .disabled(check.isSaving)
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else if case .entry(let entry)? = page.editing?.phase {
                    ToolbarItem(placement: .cancellationAction) {
                        DiscardingCancel(asks: entry.hasChanges, question: Text("Discard your changes?")) {
                            page.endEdit()
                        }
                        .disabled(entry.isSaving)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
        }
        .tint(AresiumColor.ink)
        .presentationBackground(AresiumColor.ground)
        .interactiveDismissDisabled(!isAsking)
    }

    private var isAsking: Bool {
        if case .asking? = page.editing?.phase { true } else { false }
    }

    private var title: Text {
        switch page.editing?.phase {
        case .asking?: Text("Receipt")
        case .entry?: Text("Edit entry")
        default: Text("Edit receipt")
        }
    }
}

/// The receipt's page as a sheet (from a dashboard row), with Done.
struct ReceiptPageSheet: View {
    let model: ReceiptPageModel
    let palette: Palette
    var nameLine: (() -> NameLine?)? = nil
    var openName: ((DashboardRoute) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ReceiptPageView(model: model, palette: palette, nameLine: nameLine, openName: openName)
                .makesWay()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { dismiss() } label: { Text("Done", tableName: "Shared") }
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
        }
        .tint(AresiumColor.ink)
        .presentationBackground(AresiumColor.ground)
    }
}

/// "Join with a payment…": the bank payments that may be this receipt's; a tap joins it.
struct ReceiptJoinList: View {
    let model: ReceiptPageModel
    let palette: Palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.drawnLook) private var look

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SettingsNote(text: String(localized: "Payments from the receipt’s day to a week later. Tap the one this receipt belongs to."))
                    .padding(.top, 16)
                if let list = model.joinList {
                    let options = list.options
                    if options.isEmpty, list.refusal == nil {
                        Text("No bank payment fits yet. The receipt waits for the bank statement.")
                            .font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink2).padding(.top, 22).padding(.horizontal, look.headingInset)
                    } else if !options.isEmpty {
                        SettingsSection(String(localized: "Bank payments")) {
                            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                                if index > 0 { TileRowDivider() }
                                let tapped = model.working == .join(option.payment.id)
                                Button {
                                    Task {
                                        if await model.join(option.payment.id) { dismiss() }
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 0) {
                                        FileCheckPaymentRow(payment: PreviewPayment(option.payment), palette: palette,
                                                            busy: tapped)
                                        if let difference = list.difference(option) {
                                            Text(verbatim: difference).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                                                .padding(.leading, 64).padding(.trailing, 14).padding(.bottom, 10)
                                                .padding(.top, -4)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain).whileWorking(model.isWorking, tapped: tapped)
                            }
                        }
                        .padding(.top, 22)
                    }
                } else if model.problem == nil {
                    ProgressView().tint(AresiumColor.ink2).frame(maxWidth: .infinity).padding(30)
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 24)
        }
        .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
        .navigationTitle(Text("Join with a payment")).navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let feedback {
                ReceiptFeedback(line: feedback)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(AresiumColor.ground)
            }
        }
        .task { if !(await model.loadJoinOptions()) { dismiss() } }
    }

    private var feedback: String? {
        model.problem ?? model.joinList.flatMap { list in
            list.refusal.map { ReceiptWording.refused($0, hasOptions: !list.options.isEmpty) }
        }
    }
}

/// A list of receipts, each opening its page: Settings → Receipts (all, with where each stands), and a withdrawal's
/// "Covered by receipts" row (the receipts that took its cash).
struct ReceiptListView: View {
    let phone: PhoneBackend
    let palette: Palette
    /// Only these receipts (a covered row's); nil: all.
    var only: [String]? = nil
    let changed: () async -> Void
    @Environment(\.drawnLook) private var look
    @State private var receipts: [LedgerReceipt]?
    @State private var problem: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SettingsNote(text: only == nil
                             ? String(localized: "Receipts you scanned or picked and cash you entered, newest first. Aresium keeps what it read from a receipt, never the photo.")
                             : String(localized: "This cash was spent with these receipts and entries, so it is counted with them."))
                    .padding(.top, 16)
                if let receipts {
                    if receipts.isEmpty {
                        Text("No receipts yet. Import → Scan receipt or Choose receipt photo adds one.")
                            .font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink2).padding(.top, 22).padding(.horizontal, look.headingInset)
                    } else {
                        SettingsSection(String(localized: "Receipts")) {
                            ForEach(Array(receipts.enumerated()), id: \.element.id) { index, receipt in
                                if index > 0 { TileRowDivider() }
                                NavigationLink {
                                    ReceiptPageView(model: ReceiptPageModel(id: receipt.id, phone: phone) {
                                        await changed()
                                    }, palette: palette)
                                    .settingsBack()
                                } label: {
                                    ReceiptSummaryRow(receipt: receipt, palette: palette, showsState: true)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 22)
                    }
                } else if let problem {
                    FormProblem(text: problem).padding(.top, 16)
                } else {
                    ProgressView().tint(AresiumColor.ink2).frame(maxWidth: .infinity).padding(30)
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 24)
        }
        .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
        .navigationTitle(only == nil ? Text("Receipts") : Text("Accounted for")).navigationBarTitleDisplayMode(.inline)
        .onAppear { Task { await load() } }          // also back from a page that changed or deleted one
        .onChange(of: phone.importEdit) { Task { await load() } }
    }

    private func load() async {
        do {
            let all = try await phone.receipts()
            receipts = only.map { ids in all.filter { ids.contains($0.id) } } ?? all
        } catch {
            problem = error.ledgerFailureMessage
        }
    }
}

/// A withdrawal's "Covered by receipts" row as a sheet, with Done.
struct CoveredReceiptsSheet: View {
    let phone: PhoneBackend
    let receiptIDs: [String]
    let palette: Palette
    let changed: () async -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ReceiptListView(phone: phone, palette: palette, only: receiptIDs, changed: changed)
                .makesWay()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { dismiss() } label: { Text("Done", tableName: "Shared") }
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
        }
        .tint(AresiumColor.ink)
        .presentationBackground(AresiumColor.ground)
    }
}

extension View {
    /// A text action's tap area: at least 44 points each way, its words where they stand.
    func linkTapArea() -> some View {
        frame(minWidth: 44, minHeight: 44, alignment: .leading).contentShape(Rectangle())
    }
}
