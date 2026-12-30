import SwiftUI

struct ColumnCheckPage: View {
    @State var model: ColumnCheckModel
    let palette: Palette
    /// Why the file asks again (`FileCheckModel.whatChanged`).
    var whatChanged: String?
    /// Back to the last reading (nil: the column check came at once, there is none).
    var back: (() -> Void)?
    /// On to a question about stored payments.
    let goOn: () -> Void
    /// After Import: the window closes.
    let close: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let whatChanged { FileCheckChange(text: whatChanged) }
                    FileCheckFileRow(name: model.file.name, palette: palette)
                        .padding(.top, 16)
                    Text("Show Aresium where things are in your file. The payments below follow your answers.")
                        .font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink2).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14).padding(.horizontal, 4)
                    SettingsSection(String(localized: "Where is what")) {
                        question(Text("Which column is the date?"), meaning: .date, optional: false)
                        SettingsDivider()
                        amountQuestion
                        if model.draft.amountInTwoColumns {
                            SettingsDivider()
                            question(Text("Which column is money out?"), meaning: .debit, optional: false)
                            SettingsDivider()
                            question(Text("Which column is money in?"), meaning: .credit, optional: false)
                        }
                        SettingsDivider()
                        question(Text("Which column is the name?"), meaning: .counterparty, optional: true)
                        if model.asksCurrencyColumn {
                            SettingsDivider()
                            question(Text("Which column is the currency?"), meaning: .currency, optional: model.allowsNoCurrency)
                        }
                        SettingsDivider()
                        question(Text("Which column is the payment text?"), meaning: .text, optional: true)
                    }
                    SettingsSection(String(localized: "How it is written")) {
                        formatRow(Text("Dates"), example: LayoutDraft.example(of: model.draft.dateFormat)) {
                            Picker(selection: Binding(get: { model.draft.dateFormat }, set: { model.setDateFormat($0) })) {
                                ForEach(LayoutDraft.dateFormats, id: \.self) {
                                    Text(verbatim: LayoutDraft.example(of: $0)).tag($0)
                                }
                            } label: { EmptyView() }
                        }
                        SettingsDivider()
                        formatRow(Text("Amounts"), example: LayoutDraft.example(ofNumberFormat: model.draft.numberFormat)) {
                            Picker(selection: Binding(get: { model.draft.numberFormat }, set: { model.setNumberFormat($0) })) {
                                ForEach(LayoutDraft.numberFormats, id: \.self) {
                                    Text(verbatim: LayoutDraft.example(ofNumberFormat: $0)).tag($0)
                                }
                            } label: { EmptyView() }
                        }
                    }
                    SettingsSection(String(localized: "First payments")) {
                        if model.preview.isEmpty {
                            Text(model.draft.missing.isEmpty ? String(localized: "Nothing to show yet.")
                                                              : String(localized: "Answer the date and the amount first."))
                                .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.muted)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ForEach(Array(model.preview.enumerated()), id: \.offset) { index, payment in
                            if index > 0 { TileRowDivider() }
                            FileCheckPaymentRow(payment: PreviewPayment(payment), palette: palette, home: model.currency.total)
                        }
                    }
                    FileCheckNotes(question: model.question)
                    if let stop = model.stop { FileCheckStop(stop: stop, home: model.currency.total, choices: choices) }
                    if let problem = model.previewProblem { FormProblem(text: problem).padding(.top, 12) }
                    FileCheckCurrency(lines: model.currency, isReading: model.isReading, changeRows: model.changeRows,
                                      changeHome: model.changeHome)
                        .padding(.top, 8)
                    if let account = model.account {
                        FileCheckAccount(line: account, isReading: model.isReading, pick: model.changeAccount)
                    }
                    if typeSize.isAccessibilitySize { mostlyIncoming.padding(.top, 24) }
                }
                .padding(.horizontal, 18).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            actions
        }
    }

    /// Only where the columns make most payments money in: over Import, or in the scroll at the accessibility text sizes.
    @ViewBuilder private var mostlyIncoming: some View {
        if model.stop == nil, let incoming = model.question?.mostlyIncoming {
            FileCheckQuestionText(text: FileCheckWording.mostlyIncoming(incoming, home: model.currency.total))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Import, with Back before it as No sits before Yes in the readings: side by side when they fit, else Import first.
    private var actions: some View {
        VStack(spacing: 10) {
            if !typeSize.isAccessibilitySize { mostlyIncoming }
            if model.stop != nil {
                FileCheckStopButtons(choices: choices, account: model.account?.question, changeAccount: model.changeAccount,
                                     changeColumns: {}, importAnyway: model.canContinue ? goOn : importNow)
                    .disabled(model.isReading)
                if let back { backButton(back) }
            } else if let back {
                ViewThatFits(in: .horizontal) {
                    EqualWidthRow {
                        backButton(back)
                        importButton
                    }
                    VStack(spacing: 10) {
                        importButton
                        backButton(back)
                    }
                }
            } else {
                importButton
            }
        }
        .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 10)
        .overlay(alignment: .top) { Rectangle().fill(AresiumColor.rowLine).frame(height: 1) }
    }

    private var importButton: some View {
        Button(action: model.canContinue ? goOn : importNow) { Text(model.canContinue ? "Continue" : "Import").wrapsInButton() }
            .buttonStyle(FormButtonStyle(accent: nil))
            .disabled(!model.canImport && !model.canContinue)
    }

    /// The columns are changed right here.
    private var choices: FileCheckChoices { FileCheckChoices(model.question, canChangeColumns: false) }

    private func importNow() { Task { if await model.confirm() { close() } } }

    private func backButton(_ back: @escaping () -> Void) -> some View {
        Button(action: back) { Text("Back") }
            .buttonStyle(LookWordButtonStyle())
    }

    // MARK: questions

    /// One question: the menu of columns beside it when they fit (under it when not: long bank headers, the largest
    /// text sizes), and the chosen column's first values below, so the person sees what they picked.
    private func question(_ title: Text, meaning: ColumnMeaning, optional: Bool) -> some View {
        let chosen = model.chosen(meaning)
        let menu = Menu {
            Picker(selection: Binding(get: { chosen?.index }, set: { model.choose(meaning, column: $0) })) {
                ForEach(model.choices(for: meaning)) { Text(verbatim: $0.label).tag(Optional($0.index)) }
                if optional { Text("None").tag(Int?.none) }
            } label: { EmptyView() }
        } label: {
            MenuChip(text: chosen?.name ?? (optional ? String(localized: "None") : String(localized: "Pick one")),
                     quiet: chosen == nil)
        }
        .accessibilityLabel(title)
        return questionRow(title, menu: menu, samples: chosen?.samples)
    }

    /// The amount: one column, or money out and money in from two (then asked one by one).
    private var amountQuestion: some View {
        let chosen = model.chosen(.amount)
        let two = model.draft.amountInTwoColumns
        let menu = Menu {
            Picker(selection: Binding<Int?>(get: { two ? -1 : chosen?.index }, set: { choice in
                if choice == -1 { model.useTwoAmountColumns() } else { model.choose(.amount, column: choice) }
            })) {
                ForEach(model.choices) { Text(verbatim: $0.label).tag(Optional($0.index)) }
                Text("Two columns: money out and money in").tag(Optional(-1))
            } label: { EmptyView() }
        } label: {
            MenuChip(text: two ? String(localized: "Two columns") : chosen?.name ?? String(localized: "Pick one"),
                     quiet: !two && chosen == nil)
        }
        .accessibilityLabel(Text("Which column is the amount?"))
        return questionRow(Text("Which column is the amount?"), menu: menu, samples: two ? nil : chosen?.samples)
    }

    /// The question's words are the menu's label for VoiceOver, so they are read once, with the answer.
    private func questionRow(_ title: Text, menu: some View, samples: String?) -> some View {
        let styled = title.font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.ink)
            .accessibilityHidden(true)
        return VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    styled.lineLimit(1)
                    Spacer(minLength: 8)
                    menu
                }
                VStack(alignment: .leading, spacing: 8) {
                    styled.fixedSize(horizontal: false, vertical: true)
                    menu
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let samples, !samples.isEmpty {
                Text(verbatim: samples).font(Font.system(.caption, weight: .regular).monospacedDigit())
                    .foregroundStyle(AresiumColor.muted).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 11)
    }

    /// How dates or amounts are written: the examples as a menu, beside the title when they fit, under it when not.
    private func formatRow<Choices: View>(_ title: Text, example: String,
                                          @ViewBuilder choices: () -> Choices) -> some View {
        let styled = title.font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink).accessibilityHidden(true)
        let menu = Menu { choices() } label: { MenuChip(text: example, mono: true) }.accessibilityLabel(title)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                styled.lineLimit(1)
                Spacer(minLength: 8)
                menu
            }
            VStack(alignment: .leading, spacing: 8) {
                styled.fixedSize(horizontal: false, vertical: true)
                menu
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 11).frame(minHeight: 54)
    }
}

/// width when there is room; narrower (on two lines at most) at the largest text sizes, never wider than the screen.
struct MenuChip: View {
    let text: String
    var quiet = false
    var mono = false

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: text)
                .font(mono ? Font.system(.footnote, weight: .medium).monospacedDigit() : Font.system(.footnote, weight: .semibold))
                .foregroundStyle(quiet ? AresiumColor.muted : AresiumColor.ink).lineLimit(2)
            Image(systemName: "chevron.up.chevron.down").scaledFont(10, weight: .semibold)
                .foregroundStyle(AresiumColor.muted)
        }
        .padding(.horizontal, 11).padding(.vertical, 5).frame(minHeight: 32)
        .background(AresiumColor.fill, in: RoundedRectangle(cornerRadius: AresiumRadius.small, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: AresiumRadius.small, style: .continuous).strokeBorder(AresiumColor.rowLine))
        .fixedSize(horizontal: false, vertical: true)
    }
}
