import SwiftUI

/// The window for a file that asks something. One Aresium does not know: the engine's readings one after the other, then
/// the column check; Back (beside No, after a No) shows the reading before. One that only leaves its currency open: its
/// first payments, the currency and Import. Cancel at every step leaves the file out; it cannot be swiped away by
/// accident.
struct FileCheckSheet: View {
    @State var model: FileCheckModel
    let palette: Palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// At the accessibility text sizes the question follows the payments in the scroll, so the payments come first.
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            Group {
                if model.step == .columns, let columns = model.columns {
                    ColumnCheckPage(model: columns, palette: palette, homeChange: model.homeChange,
                                    back: model.canGoBack ? { step { model.back() } } : nil) { dismiss() }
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
                    if let change = model.homeChange { FileCheckHomeChange(text: change) }
                    FileCheckFileRow(name: model.file.name, palette: palette)
                        .padding(.top, 16)
                    Text(verbatim: opening)
                        .font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink2).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14).padding(.horizontal, 4)
                    payments
                        .id(model.number)
                        .transition(.opacity)
                    if let problem = model.problem { FormProblem(text: problem).padding(.top, 14) }
                    FileCheckCurrency(lines: model.currency, isReading: model.isReading, changeRows: model.changeRows,
                                      changeHome: model.changeHome)
                        .padding(.top, 8)
                    if typeSize.isAccessibilitySize {
                        question.padding(.horizontal, -18).padding(.top, 24)
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            if !typeSize.isAccessibilitySize {
                question.overlay(alignment: .top) { Rectangle().fill(AresiumColor.rowLine).frame(height: 1) }
            }
        }
    }

    private var opening: String {
        model.step == .currency ? ImportWording.namesNoCurrency()
            : String(localized: "Aresium doesn’t know this bank yet. This is how your payments would look:")
    }

    /// The reading's first payments, and under them what changed from the one before.
    private var payments: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !model.payments.isEmpty {
                SettingsSection(heading) {
                    ForEach(Array(model.payments.enumerated()), id: \.offset) { index, payment in
                        if index > 0 { TileRowDivider() }
                        FileCheckPaymentRow(payment: PreviewPayment(payment), palette: palette, home: model.currency.total)
                    }
                }
            }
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
        let count = model.readings.count
        guard count > 1, let number = model.number else { return String(localized: "First payments") }
        return String(localized: "Suggestion \(number) of \(count)")
    }

    /// The question and its answers, kept at the bottom: No (with Back before it after a No) and Yes side by side when
    /// they fit, Yes keeping its half; else Yes over the others.
    @ViewBuilder private var question: some View {
        if model.step == .currency {
            yesButton(Text("Import"))
                .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 10)
        } else {
            readingQuestion
        }
    }

    private var readingQuestion: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Does this look right?").font(Font.system(.body, weight: .semibold)).foregroundStyle(AresiumColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                EqualWidthRow {
                    backAndNo
                    yesButton(Text("Yes, import"))
                }
                VStack(spacing: 10) {
                    yesButton(Text("Yes, import"))
                    backAndNo
                }
                VStack(spacing: 10) {
                    yesButton(Text("Yes, import"))
                    noButton
                    if model.canGoBack { backButton }
                }
            }
        }
        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 10)
    }

    /// No, with Back before it once there is a reading to go back to (the two share No's place).
    @ViewBuilder private var backAndNo: some View {
        if model.canGoBack {
            HStack(spacing: 10) {
                backButton
                noButton
            }
        } else {
            noButton
        }
    }

    /// A step to another reading, faded as No's.
    private func step(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { change() }
    }

    private func yesButton(_ words: Text) -> some View {
        Button {
            Task { if await model.yes() { dismiss() } }
        } label: {
            words
        }
        .buttonStyle(FormButtonStyle(accent: nil))
        .disabled(!model.canConfirm)
    }

    private var noButton: some View {
        Button {
            step { model.no() }
        } label: {
            Text("No")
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

/// On top of a file that asks again, as the store adds up in something else since the person answered.
struct FileCheckHomeChange: View {
    let text: String

    var body: some View {
        Text(verbatim: text).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.ink)
            .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let large = typeSize.isAccessibilitySize
        HStack(alignment: large ? .top : .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: payment.title).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.ink)
                    .lineLimit(large ? 3 : 1)
                Text(verbatim: ([payment.date] + [payment.detail].compactMap { $0 }).joined(separator: ", "))
                    .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.muted).lineLimit(large ? 4 : 1)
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

