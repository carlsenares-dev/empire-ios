import SwiftUI

/// The window for a file that asks something. One Aresium does not know: the engine's readings one after the other, then
/// the column check; Back (beside No, after a No) shows the reading before. One that can be read: its first payments,
/// what is open and Import. Cancel at every step leaves the file out; it cannot be swiped away by
/// accident.
struct FileCheckSheet: View {
    @State var model: FileCheckModel
    let palette: Palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// At the accessibility text sizes the question follows the payments in the scroll, so the payments come first.
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var scroll = ScrollPosition(edge: .top)

    var body: some View {
        NavigationStack {
            Group {
                if model.step == .columns, let columns = model.columns {
                    ColumnCheckPage(model: columns, palette: palette, whatChanged: model.whatChanged,
                                    back: model.canGoBack ? { step { model.back() } } : nil,
                                    goOn: { step { model.goOn(from: columns) } }) { dismiss() }
                        .transition(.opacity)
                } else {
                    paymentsPage
                }
            }
            .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
            .navigationTitle(Text("Check the file"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        model.cancel()
                        dismiss()
                    }
                }
                .sharedBackgroundVisibility(.hidden)                // a plain word, as the other sheets' Cancel
            }
        }
        .tint(AresiumColor.ink)
        .presentationBackground(AresiumColor.ground)
        .interactiveDismissDisabled()
        .task { if await !model.appeared() { dismiss() } }
        #if DEBUG
        .task {
            // Screenshots: `-sampleReading 2` shows the second reading, `-sampleReading columns` the column check.
            guard let wanted = LaunchArguments.value("-sampleReading") else { return }
            let target = Int(wanted)
            while model.step != .columns, model.number.map({ $0 != target }) ?? false { model.no() }
        }
        #endif
    }

    // MARK: a reading, or the file's currency alone

    private var paymentsPage: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let change = model.whatChanged { FileCheckChange(text: change) }
                    FileCheckFileRow(name: model.file.name, palette: palette)
                        .padding(.top, 16)
                    if let overlap {
                        FileCheckOverlap(words: overlap)
                    } else {
                        Text(verbatim: opening)
                            .font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink2).lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 14).padding(.horizontal, 4)
                    }
                    payments(sharedBy: overlap)
                        .id(model.number)
                        .transition(.opacity)
                    if let types = model.question?.unknownTypes, !types.isEmpty {
                        FileCheckTypes(types: types, home: model.currency.total)
                    }
                    if let stop = model.stop { FileCheckStop(stop: stop, home: model.currency.total, choices: choices) }
                    if let problem = model.problem { FormProblem(text: problem).padding(.top, 14) }
                    FileCheckCurrency(lines: model.currency, isReading: model.isReading, changeRows: model.changeRows,
                                      changeHome: model.changeHome)
                        .padding(.top, 8)
                    if let account = model.account {
                        FileCheckAccount(line: account, isReading: model.isReading, pick: model.changeAccount)
                    } else if let name = model.overlap?.goesTo {
                        FileCheckNumberedAccount(name: name)
                    }
                    if typeSize.isAccessibilitySize {
                        question.padding(.horizontal, -18).padding(.top, 24)
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            // A new question is read from its beginning.
            .scrollPosition($scroll)
            .onChange(of: model.asks) { scroll.scrollTo(edge: .top) }
            if !typeSize.isAccessibilitySize {
                question.overlay(alignment: .top) { Rectangle().fill(AresiumColor.rowLine).frame(height: 1) }
            }
        }
    }

    private var opening: String {
        switch model.asked {
        case let .confirm(request): return ImportWording.asks(request.question)
        case .dates: return String(localized: "The dates in this file can be read in two ways. This is how your payments would look:")
        case .layout: break
        }
        if case .agreed = model.step { return String(localized: "Please check this file before it is imported.") }
        return String(localized: "Aresium doesn’t know this bank yet. This is how your payments would look:")
    }

    /// The reading's first payments, and under them what changed from the one before; in the question about payments another
    /// account has some of those.
    private func payments(sharedBy overlap: OverlapWords?) -> some View {
        let rows = overlap?.payments
            ?? model.payments.map { PreviewPayment($0, written: model.dateReading == nil ? nil : $0.writtenDate) }
        return VStack(alignment: .leading, spacing: 0) {
            if !rows.isEmpty {
                SettingsSection(overlap == nil ? heading : String(localized: "Some of them")) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, payment in
                        if index > 0 { TileRowDivider() }
                        FileCheckPaymentRow(payment: payment, palette: palette, home: model.currency.total, wraps: overlap != nil)
                    }
                }
            }
            if let reading = model.dateReading {
                Text(verbatim: FileCheckWording.days(reading))
                    .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12).padding(.horizontal, 4)
            }
            FileCheckNotes(question: model.question)
            if let change = model.change {
                Label {
                    Text(verbatim: change)
                } icon: {
                    Image(systemName: "arrow.left.arrow.right").scaledFont(11, weight: .semibold)
                        .foregroundStyle(AresiumColor.muted)
                }
                .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12).padding(.horizontal, 4)
            }
        }
    }

    /// "Suggestion 2 of 3" while there are several readings; "First payments" with one.
    private var heading: String {
        let count = model.count
        guard count > 1, let number = model.number else { return String(localized: "First payments") }
        return String(localized: "Suggestion \(number) of \(count)")
    }

    /// The question and its answers, kept at the bottom: No (with Back before it after a No) and Yes side by side when
    /// they fit, Yes keeping its half; else Yes over the others.
    @ViewBuilder private var question: some View {
        if let overlap {
            VStack(spacing: 10) {
                FileCheckOverlapButtons(words: overlap, yes: { say(isSame: true) }, no: { say(isSame: false) })
                if model.canGoBack { backButton }
            }
            .disabled(model.isReading)
            .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 10)
        } else if model.stop != nil {
            VStack(spacing: 10) {
                FileCheckStopButtons(choices: choices, account: model.account?.question, changeAccount: model.changeAccount,
                                     changeColumns: { step { model.changeColumns() } }, importAnyway: importAnyway)
                if model.canGoBack || model.hasNextSuggestion {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { backAndNext }
                        VStack(spacing: 10) { backAndNext }
                    }
                }
            }
            .disabled(model.isReading)
            .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 10)
        } else if model.step == .confirm {
            yesButton(Text("Import"))
                .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 10)
        } else if case .agreed = model.step {
            VStack(spacing: 10) {
                yesButton(Text("Import"))
                backButton
            }
            .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 10)
        } else {
            readingQuestion
        }
    }

    private var readingQuestion: some View {
        VStack(alignment: .leading, spacing: 12) {
            FileCheckQuestionText(text: FileCheckWording.asks(model.mostlyIncoming, home: model.currency.total))
                .accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                EqualWidthRow {
                    backAndNo
                    looksRight
                }
                VStack(spacing: 10) {
                    looksRight
                    backAndNo
                }
                VStack(spacing: 10) {
                    looksRight
                    if model.canSayNo { noButton() }
                    if model.canGoBack { backButton }
                }
            }
        }
        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 10)
    }

    /// Under the buttons of a reading that doesn't fit: Back, and the next one where there is one.
    @ViewBuilder private var backAndNext: some View {
        if model.canGoBack { backButton }
        if model.hasNextSuggestion { noButton(Text("Next suggestion")) }
    }

    /// No, with Back before it once there is a reading to go back to (the two share No's place).
    @ViewBuilder private var backAndNo: some View {
        if !model.canSayNo {
            backButton
        } else if model.canGoBack {
            HStack(spacing: 10) {
                backButton
                noButton()
            }
        } else {
            noButton()
        }
    }

    /// A step to another reading, faded as No's.
    private func step(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { change() }
    }

    private var choices: FileCheckChoices { FileCheckChoices(model.question, canChangeColumns: model.question?.columns != nil) }

    private var overlap: OverlapWords? { model.overlap.map { OverlapWords($0) } }

    private func importNow() { Task { if await model.yes() { dismiss() } } }
    private func importAnyway() { Task { if await model.importAnyway() { dismiss() } } }

    private func say(isSame: Bool) {
        guard let overlap = model.overlap else { return }
        Task { if await model.say(isSame ? overlap.beginsAccount ? .sameAccount : .leaveOut : .other) { dismiss() } }
    }

    /// Yes to a reading; Continue where a question about stored payments comes next.
    @ViewBuilder private var looksRight: some View {
        if model.canContinue {
            Button { step { model.goOn() } } label: { Text("Continue").wrapsInButton() }.buttonStyle(FormButtonStyle(accent: nil))
        } else {
            yesButton(Text("Yes, import"))
        }
    }

    private func yesButton(_ words: Text) -> some View {
        Button(action: importNow) { words.wrapsInButton() }
        .buttonStyle(FormButtonStyle(accent: nil))
        .disabled(!model.canConfirm)
    }

    private func noButton(_ words: Text = Text("No")) -> some View {
        Button {
            step { model.no() }
        } label: {
            words
        }
        .buttonStyle(LookWordButtonStyle())
        .disabled(model.isReading)
    }

    private var backButton: some View {
        Button {
            step { model.back() }
        } label: {
            Text("Back")
        }
        .buttonStyle(LookWordButtonStyle())
        .disabled(model.isReading)
    }
}

// MARK: - pieces (the column check uses them too)

/// On top of a file that asks again: what changed since the person said Yes.
struct FileCheckChange: View {
    let text: String

    var body: some View {
        Text(verbatim: text).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.ink)
            .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            .padding(.top, 16).padding(.horizontal, 4)
    }
}

/// The words over the buttons.
struct FileCheckQuestionText: View {
    let text: String

    var body: some View {
        Text(verbatim: text).font(Font.system(.body, weight: .semibold)).foregroundStyle(AresiumColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

/// What to know about a file besides its first payments, under them (`FileCheckWording.notes`).
struct FileCheckNotes: View {
    let question: FileQuestion?

    var body: some View {
        ForEach(question.map { FileCheckWording.notes($0) } ?? [], id: \.self) { note in
            Text(verbatim: note)
                .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12).padding(.horizontal, 4)
        }
    }
}

/// The kinds of payment in PayPal's file that Aresium doesn't know: they count, so the person sees them first.
struct FileCheckTypes: View {
    let types: [PaypalRowReport.UnknownType]
    let home: HomeCurrency

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Aresium doesn’t know these kinds of payment. They count as payments:")
                .font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.ink).lineSpacing(3)
            ForEach(Array(types.enumerated()), id: \.offset) { _, type in
                Text(verbatim: FileCheckWording.unknownType(type, home: home))
                    .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 16).padding(.horizontal, 4)
    }
}

/// The file: a document symbol in steel and its name.
struct FileCheckFileRow: View {
    let name: String
    let palette: Palette

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.text").scaledFont(20).foregroundStyle(AresiumColor.steel)
                .frame(width: 28).accessibilityHidden(true)
            Text(verbatim: name).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.ink)
                .lineLimit(2).truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 4)
    }
}

/// A payment in the payment rows' family: who (or the text), a muted line with the
/// whole date (so a day and month the wrong way round show at once) and the text, and the amount in the money style.
/// At the accessibility text sizes the words wrap and the amount goes under them, so the payment can still be read.
/// `busy`: the row was tapped and its work runs (the receipt question, Join with a payment): a small spinner stands in
/// the amount's place until it ends.
struct FileCheckPaymentRow: View {
    let payment: PreviewPayment
    let palette: Palette
    /// The currency written without its code.
    var home = HomeCurrency.current
    var busy = false
    /// Its words go on on another line instead of being cut off.
    var wraps = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let large = typeSize.isAccessibilitySize
        HStack(alignment: large ? .top : .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: payment.title).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.ink)
                    .lineLimit(wraps ? nil : large ? 3 : 1)
                Text(verbatim: ([payment.date] + [payment.detail].compactMap { $0 }).joined(separator: ", "))
                    .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.muted).lineLimit(wraps ? nil : large ? 4 : 1)
                if large { amount.padding(.top, 2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !large { amount }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private var amount: some View {
        Text(verbatim: ForeignMoney.payment(payment.amount, currency: payment.currency, home: home)).font(Font.system(.subheadline, weight: .semibold).monospacedDigit())
            .foregroundStyle(AresiumColor.ink).fixedSize()
            .opacity(busy ? 0 : 1)
            .overlay(alignment: .trailing) {
                if busy { ProgressView().tint(AresiumColor.ink2) }
            }
    }
}

