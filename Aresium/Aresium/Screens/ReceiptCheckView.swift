import SwiftUI

/// "Does this look right?": what was read, the fields to check first, Save. Also the window that edits a saved receipt.
struct ReceiptCheckView: View {
    @Bindable var model: ReceiptCheckModel
    let palette: Palette
    let save: () async -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var typing: TextBox?
    private enum TextBox: String, Hashable { case shop, total, home = "euros" }
    /// Where Done above the number pad is, so Save stays clear of it.
    @State private var doneTop: CGFloat?
    #if DEBUG
    /// Screenshots: `-openReceiptText` opens "As on the receipt".
    @State private var rowsOpen = LaunchArguments.current.contains("-openReceiptText")
    #else
    @State private var rowsOpen = false
    #endif

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    intro
                    if model.editing != nil {
                        section(String(localized: "The receipt"), fields: ReceiptCheckModel.Field.allCases, notes: false)
                    } else if model.nothingRead {
                        section(String(localized: "The receipt"), fields: ReceiptCheckModel.Field.allCases, notes: false)
                    } else {
                        if !model.fieldsToCheck.isEmpty {
                            section(String(localized: "Please check"), fields: model.fieldsToCheck, notes: true)
                        }
                        if !model.fieldsRead.isEmpty {
                            section(String(localized: "Read from the receipt"), fields: model.fieldsRead, notes: true)
                        }
                    }
                    // Its own card, without a heading (its row says Category).
                    VStack(spacing: 0) { categoryRow }.padding(.top, 22)
                    if !model.reading.rows.isEmpty {
                        ReceiptTextDisclosure(rows: model.reading.rows, isExpanded: $rowsOpen).padding(.top, 20)
                    }
                    if typeSize.isAccessibilitySize { question.padding(.horizontal, -18).padding(.top, 24) }
                }
                .padding(.horizontal, 18).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            if !typeSize.isAccessibilitySize {
                question.overlay(alignment: .top) { Rectangle().fill(AresiumColor.rowLine).frame(height: 1) }
                    .clearOfKeyboardDone(doneTop)
            }
        }
        .numberPadDone(typing == .total || typing == .home, top: $doneTop) { typing = nil }
        .alert(Text(verbatim: model.formerCostQuestion ?? ""), isPresented: $model.asksAboutFormerCost) {
            Button("Save") { Task { await save() } }
            Button("Cancel", role: .cancel) {}
        }
        #if DEBUG
        .task {
            // Screenshots: `-typeIn shop|total|euros` puts the cursor in that field once the window shows.
            // Several, comma-separated, move on every 2 s (as Return does).
            let fields = (LaunchArguments.value("-typeIn") ?? "").split(separator: ",").compactMap { TextBox(rawValue: String($0)) }
            for (index, field) in fields.enumerated() {
                try? await Task.sleep(for: .seconds(index == 0 ? 1 : 2))
                typing = field
            }
        }
        #endif
    }

    /// What the window shows, and the quiet line that says every value can be changed.
    private var intro: some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if model.nothingRead { Text("Enter the details from your receipt.") }
                else { Text("Check the receipt details.") }
            }
            .font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink2).lineSpacing(3)

        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 4).padding(.top, 16)
    }

    // MARK: the fields

    private func section(_ title: String, fields: [ReceiptCheckModel.Field], notes: Bool) -> some View {
        SettingsSection(title) {
            ForEach(Array(fields.enumerated()), id: \.element) { index, field in
                if index > 0 { SettingsDivider() }
                VStack(alignment: .leading, spacing: 0) {
                    row(field)
                    if notes, let note = model.note(field) { line(note, symbol: Self.symbol(model.mark(field))) }
                    if notes, field == .total, let note = model.currencyNote { line(note, symbol: Self.symbol(.unsure)) }
                    if field == .total { homeAmountRow }
                }
            }
        }
        .padding(.top, 22)
    }

    /// A small line under a field.
    private func line(_ text: String, symbol: String) -> some View {
        Label {
            Text(verbatim: text)
        } icon: {
            Image(systemName: symbol)
        }
        .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16).padding(.bottom, 12).padding(.top, -4)
    }

    private static func symbol(_ mark: ReceiptCheckModel.Mark) -> String {
        switch mark {
        case .missing: "exclamationmark.circle"
        case .corrected: "checkmark.circle"
        case .sure, .unsure: "questionmark.circle"
        }
    }

    @ViewBuilder private func row(_ field: ReceiptCheckModel.Field) -> some View {
        switch field {
        case .shop:
            FieldRow(label: String(localized: "Shop")) {
                TextField("", text: $model.shop, prompt: Text("Name on the receipt").foregroundStyle(AresiumColor.muted))
                    .textInputAutocapitalization(.words).autocorrectionDisabled()
                    .submitLabel(.next)
                    .onSubmit { typing = .total }
                    .accessibilityLabel(Text("Shop"))
                    .focused($typing, equals: .shop)
                    .fieldBox { typing = .shop }
            }
        case .date:
            FieldRow(label: String(localized: "Date")) {
                DayField(title: String(localized: "Date"), date: $model.date, range: ...Date.now)
            }
        case .total:
            FieldRow(label: String(localized: "Total")) {
                HStack(spacing: 8) {
                    TextField("", text: $model.totalText,
                              prompt: Text(verbatim: ReceiptAmount.placeholder(currency: model.totalDigits)).foregroundStyle(AresiumColor.muted))
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        .font(Font.system(.subheadline, weight: .semibold).monospacedDigit())
                        .accessibilityLabel(Text("Total"))
                        .focused($typing, equals: .total)
                        .fieldBox { typing = .total }
                        .frame(maxWidth: 150)
                    currencyMenu
                }
            }
        case .method:
            FieldRow(label: String(localized: "Paid by")) {
                Picker(String(localized: "Paid by"), selection: $model.method) {
                    Text("Card").tag(ReceiptMethod?.some(.card))
                    Text("Cash").tag(ReceiptMethod?.some(.cash))
                }
                .pickerStyle(.segmented).frame(maxWidth: 190)
            }
        }
    }

    /// The total's currency, beside it: any receipt's can be changed (an undecided "kr" must be chosen).
    private var currencyMenu: some View {
        Menu {
            Picker(selection: $model.currency) {
                if model.currency == nil { Text("Choose").tag(String?.none) }
                ForEach(model.currencyChoices, id: \.self) { code in Text(verbatim: code).tag(String?.some(code)) }
            } label: { EmptyView() }
        } label: {
            MenuChip(text: model.currency ?? String(localized: "Choose"), quiet: model.currency == nil, mono: true)
        }
        .accessibilityLabel(Text("Currency"))
        .accessibilityValue(Text(verbatim: model.currency ?? ""))
        .accessibilityHint(Text("Change"))
    }

    /// Under the total: what it cost at home, for another currency paid in cash.
    @ViewBuilder private var homeAmountRow: some View {
        if model.showsHomeAmount {
            let label = HomeWords.amount(in: model.homeAmountCurrency)
            SettingsDivider()
            FieldRow(label: label) {
                HStack(spacing: 8) {
                    TextField("", text: $model.homeText,
                              prompt: Text(verbatim: ReceiptAmount.placeholder(currency: model.homeAmountDigits)).foregroundStyle(AresiumColor.muted))
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).font(Font.system(.subheadline, weight: .semibold).monospacedDigit())
                        .accessibilityLabel(Text(verbatim: label))
                        .focused($typing, equals: .home)
                        .fieldBox { typing = .home }
                        .frame(maxWidth: 150)
                    Text(verbatim: model.homeAmountCurrency).font(Font.system(.footnote, weight: .medium).monospacedDigit()).foregroundStyle(AresiumColor.muted)
                }
            }
        }
    }

    private var categoryRow: some View {
        CategoryMenuRow(selection: $model.category, choices: model.choices, newCategory: model.newCategory) {
            await model.createCategory()
        }
    }

    // MARK: the question

    private var question: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let problem = model.problem { FormProblem(text: problem) }
            else if let missing = model.missing {
                Label { Text(verbatim: missing) } icon: { Image(systemName: "exclamationmark.circle") }
                    .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2).padding(.horizontal, 4)
            } else if let again = model.matchesAgainNote {
                Label { Text(verbatim: again) } icon: { Image(systemName: "arrow.triangle.2.circlepath") }
                    .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2).padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Does this look right?").font(Font.system(.body, weight: .semibold)).foregroundStyle(AresiumColor.ink)
                .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            Button {
                if model.confirmsSave() { Task { await save() } }
            } label: {
                BusyLabel(text: Text("Save"), busy: model.isSaving)
            }
            .buttonStyle(FormButtonStyle(accent: nil, busy: model.isSaving))
            .disabled(!model.canSave && !model.isSaving)
            .allowsHitTesting(!model.isSaving)
        }
        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 10)
    }
}

extension View {
    /// A text field's box in a form row (the column check's chips and the bank name's field: the field fill and a thin
    /// line), so it reads as something to type in; `focus` puts the cursor in the field when the box around it is tapped.
    func fieldBox(focus: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: AresiumRadius.small, style: .continuous)
        return padding(.horizontal, 10).padding(.vertical, 6).frame(minHeight: 36)
            .background(AresiumColor.fill, in: shape)
            .overlay(shape.strokeBorder(AresiumColor.rowLine))
            .contentShape(shape)
            .onTapGesture(perform: focus)
    }
}

/// A form row: the label on the left in the Settings rows' ink, the control on the right.
struct FieldRow<Control: View>: View {
    let label: String
    @ViewBuilder let control: () -> Control
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                                                  : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Text(verbatim: label).font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink)
                .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
            control().frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink).tint(AresiumColor.ink)
        .padding(.horizontal, 16).frame(minHeight: 50).padding(.vertical, 3)
    }
}

/// "As on the receipt": the read lines, folded, in the numbers' font (what is kept instead of a photo).
struct ReceiptTextDisclosure: View {
    let rows: [String]
    @Binding var isExpanded: Bool

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    Text(verbatim: row).font(Font.system(.caption, weight: .regular).monospacedDigit()).foregroundStyle(AresiumColor.ink2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .textSelection(.enabled).padding(.top, 12)
        } label: {
            Text("As on the receipt").font(Font.system(.footnote, weight: .semibold)).foregroundStyle(AresiumColor.ink)
        }
        .tint(AresiumColor.ink2)
        .padding(.horizontal, 4)
    }
}

// MARK: - the question

struct ReceiptFeedback: View {
    let line: String

    var body: some View {
        FormProblem(text: line)
            .onChange(of: line, initial: true) { _, line in
                AccessibilityNotification.Announcement(line).post()
            }
    }
}

struct ReceiptQuestionView: View {
    let question: ReceiptQuestion
    let palette: Palette
    var problem: String?
    let answer: (String?) async -> Void
    /// Later: closes the question without an answer (what a swipe down does where the question is shown).
    let later: () -> Void
    /// The answer being kept: a payment's id, or `.some(nil)` for None of these.
    @State private var answering: String??

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Is this the same payment?").font(Font.system(.title3, weight: .bold)).foregroundStyle(AresiumColor.ink)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4).padding(.top, 16)
                    .accessibilityAddTraits(.isHeader)
                Text("Link the matching payment so it counts once.")
                    .font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink2).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4).padding(.top, 8)
                SettingsSection(String(localized: "Receipt")) {
                    ReceiptSummaryRow(receipt: question.receipt, palette: palette)
                }
                .padding(.top, 22)
                SettingsSection(String(localized: "Bank payments")) {
                    ForEach(Array(question.options.enumerated()), id: \.element.id) { index, option in
                        if index > 0 { TileRowDivider() }
                        let tapped = answering == .some(option.payment.id)
                        Button {
                            Task { await choose(option.payment.id) }
                        } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                FileCheckPaymentRow(payment: PreviewPayment(option.payment), palette: palette, busy: tapped)
                                if let difference = ReceiptWording.difference(option.candidate, sameAmount: sameAmount,
                                                                              receiptCurrency: question.receipt.currency) {
                                    Text(verbatim: difference).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.leading, 64).padding(.trailing, 14).padding(.bottom, 10).padding(.top, -4)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .whileWorking(answering != nil, tapped: tapped)
                    }
                }
                .padding(.top, 22)
                Button {
                    Task { await choose(nil) }
                } label: {
                    BusyLabel(text: Text("None of these"), busy: answering == .some(nil))
                }
                .buttonStyle(LookWordButtonStyle())
                .whileWorking(answering != nil, tapped: answering == .some(nil))
                .padding(.top, 18)
                FormNote(text: String(localized: "Until linked, the receipt counts on its own."))
                    .padding(.top, 10)
            }
            .padding(.horizontal, 18).padding(.bottom, 24)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let feedback {
                ReceiptFeedback(line: feedback)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(AresiumColor.ground)
            }
        }
        .interactiveDismissDisabled(answering != nil)
        .scrollIndicators(.hidden)
        .settingsRowsOnWall()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Later", action: later).tint(AresiumColor.ink).disabled(answering != nil)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        #if DEBUG
        .task {
            // Screenshots: `-tapLater` taps Later on the first question shown (the next queued one then shows);
            // `-tapAnswer first|none` answers once the question shows (with `-holdWork` the spinner stays).
            if LaunchArguments.current.contains("-tapLater"), !Self.tappedLater {
                Self.tappedLater = true
                try? await Task.sleep(for: .seconds(2))
                later()
            }
            guard let tap = LaunchArguments.value("-tapAnswer") else { return }
            try? await Task.sleep(for: .seconds(1))
            await choose(tap == "none" ? nil : question.options.first?.payment.id)
        }
        #endif
    }

    #if DEBUG
    private static var tappedLater = false
    #endif

    private var feedback: String? {
        problem ?? question.refusal.map { ReceiptWording.refused($0, hasOptions: true) }
    }

    /// How many of the payments have the receipt's exact amount.
    private var sameAmount: Int { question.options.filter { $0.candidate?.why == .severalSame }.count }

    private func choose(_ paymentID: String?) async {
        guard answering == nil else { return }
        answering = .some(paymentID)
        #if DEBUG
        await DebugLaunch.holdWork()
        #endif
        await answer(paymentID)
        answering = nil
    }
}

/// A receipt as a payment row: the shop, its date and Card or Cash, the amount in its currency.
struct ReceiptSummaryRow: View {
    let receipt: LedgerReceipt
    let palette: Palette
    var showsState = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let large = typeSize.isAccessibilitySize
        HStack(alignment: large ? .top : .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: ReceiptPageWording.title(receipt)).font(Font.system(.subheadline, weight: .semibold))
                    .foregroundStyle(AresiumColor.ink).lineLimit(large ? 3 : 1)
                // Where it stands may take a second line ("Wartet auf den Kontoauszug").
                Text(verbatim: ReceiptPageWording.line(receipt, withState: showsState))
                    .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.muted).lineLimit(large ? 4 : showsState ? 2 : 1)
                    .fixedSize(horizontal: false, vertical: true)
                if large { amount.padding(.top, 2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !large { amount }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private var amount: some View {
        Text(verbatim: Self.total(receipt)).font(Font.system(.subheadline, weight: .semibold).monospacedDigit())
            .foregroundStyle(AresiumColor.ink).fixedSize()
    }

    /// The total with its sign, one in another currency as printed on the receipt.
    static func total(_ receipt: LedgerReceipt, language: AppLanguage = .current) -> String {
        let sign = receipt.direction == .in ? 1.0 : -1.0, home = HomeCurrency.current
        if receipt.isIn(home) { return Money.transaction(sign * receipt.totalValue, currency: home, language: language) }
        return (sign < 0 ? "−" : "+")
            + ReceiptAmount.foreignAsPrinted(receipt.totalValue, currency: receipt.currency, language: language)
    }
}

/// After a bank import: "Is this the same payment?" for a waiting card receipt, in a sheet of its own. Later or a swipe
/// down closes it without an answer: the receipt waits (asked again only after the next import), and the next queued
/// question, if any, opens after it (ContentView).
struct ReceiptQuestionSheet: View {
    let question: ReceiptQuestion
    let phone: PhoneBackend
    let palette: Palette
    /// After an answer: the dashboard is built again.
    let answered: (ReceiptAnswer) async -> Void
    @State private var problem: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            let shown = phone.receiptQuestions.first { $0.presentationID == question.presentationID } ?? question
            ReceiptQuestionView(question: shown, palette: palette, problem: problem, answer: { paymentID in
                problem = nil
                do {
                    let result = try await phone.answer(shown, with: paymentID)
                    await answered(result)
                } catch {
                    problem = error.ledgerFailureMessage
                }
            }, later: { dismiss() })
            .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
            .navigationTitle(Text("Receipt")).navigationBarTitleDisplayMode(.inline)
        }
        .tint(AresiumColor.ink)
        .presentationBackground(AresiumColor.ground)
    }
}
