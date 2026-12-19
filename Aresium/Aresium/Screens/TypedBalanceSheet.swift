import SwiftUI

/// An account's typed balance: what the sheet does over the account's name and what to type, the balance and its day as
/// plain rows on the wall with a hairline under each (no boxes), the day as plain text that opens a calendar under it,
/// the note on a balance in the red, why it cannot be saved yet, and Remove for a balance typed before. Cancel and Save
/// are plain words in the header, without the toolbar's glass, as the pages' back chevron; Save is dimmed while there
/// is nothing to save, and asks first where the balance replaces the one saved for another day.
struct TypedBalanceSheet: View {
    @Bindable var model: TypedBalanceModel
    @FocusState private var typing: Bool
    @State private var confirmsRemove = false
    /// The saved balance Save asks about replacing (`TypedBalanceModel.replaces`) while the question shows.
    @State private var asksReplace: TypedBalance?
    /// The calendar is open under the day.
    @State private var picksDay = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    title.padding(.top, 8)
                    Text("Type the booked balance at the end of that day, without pending payments. From it and the account’s payments, Aresium works out the balance.")
                        .font(.system(.subheadline)).foregroundStyle(AresiumColor.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                    fields.padding(.top, 22)
                    Text("For an account in the red, type a minus before the amount.")
                        .font(.system(.footnote)).foregroundStyle(AresiumColor.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)
                    status.padding(.top, 14)
                    if model.editsSaved { remove.padding(.top, 24) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .makesWay(!model.hasChanges && model.working == nil)
            .background { AresiumWall() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    DiscardingCancel(asks: model.hasChanges, question: Text("Discard this balance?")) { dismiss() }
                        .tint(AresiumColor.steel)
                        .disabled(model.working != nil)
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .topBarTrailing) { save }
                    .sharedBackgroundVisibility(.hidden)
            }
            .confirmationDialog(Text("Remove the typed balance?"), isPresented: $confirmsRemove, titleVisibility: .visible) {
                Button(role: .destructive) {
                    Task { if await model.remove() { dismiss() } }
                } label: { Text("Remove balance") }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The account’s balance then comes from its files alone, or stays unknown.")
            }
            // Replace is the question's ordinary answer: a plain button in the sheet's ink.
            .alert(Text(verbatim: asksReplace.map { TypedBalanceModel.replaceQuestion($0) } ?? ""),
                   isPresented: Binding(get: { asksReplace != nil }, set: { if !$0 { asksReplace = nil } }),
                   presenting: asksReplace) { replaced in
                Button {
                    Task { if await model.save(replacing: replaced) { dismiss() } }
                } label: { Text("Replace") }
                .accessibilityIdentifier("replaceTypedBalance")
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("An account keeps one typed balance.")
            }
        }
        .tint(AresiumColor.ink)
        .presentationBackground { AresiumWall() }
        .interactiveDismissDisabled(model.hasChanges || model.working != nil)
        .task {
            await model.load()
            #if DEBUG
            // Screenshots: `-typedBalanceAmount <text>` types an amount once the sheet has loaded (Cancel then asks);
            // `-typedBalanceStale` makes the shown revision stale, so Save meets the store's refusal.
            if let amount = LaunchArguments.value("-typedBalanceAmount") { model.amountText = amount }
            if LaunchArguments.current.contains("-typedBalanceStale") { model.debugStale() }
            #endif
        }
    }

    /// What the sheet does over the account's name, under the header's two words (a title between them would not fit
    /// in German).
    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(model.editsSaved ? "Edit balance" : "Type balance")
                .font(.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.muted)
            Text(verbatim: model.name).font(.system(.title2, weight: .semibold)).foregroundStyle(AresiumColor.ink)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// The balance (euros, a sign allowed: the numbers-and-punctuation keyboard has the minus) and the day, today unless
    /// an earlier one is picked; a tap anywhere on the balance's row puts the cursor in it.
    private var fields: some View {
        VStack(alignment: .leading, spacing: 0) {
            row(label: Text("Balance")) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    TextField("", text: $model.amountText,
                              prompt: Text(verbatim: TypedBalanceAmount.field(0)).foregroundStyle(AresiumColor.dim))
                        .keyboardType(.numbersAndPunctuation).submitLabel(.done).onSubmit { typing = false }
                        .multilineTextAlignment(.trailing)
                        .font(.system(.title3, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(AresiumColor.ink)
                        .autocorrectionDisabled()
                        .accessibilityLabel(Text("Balance"))
                        .focused($typing)
                    Text(verbatim: ReceiptAmount.euro).font(.system(.body, weight: .medium))
                        .foregroundStyle(AresiumColor.muted)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { typing = true }
            hairline
            Button {
                typing = false
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { picksDay.toggle() }
            } label: {
                row(label: Text("Date")) {
                    Text(verbatim: day).font(.system(.body)).foregroundStyle(AresiumColor.ink)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Date"))
            .accessibilityValue(Text(verbatim: day))
            .accessibilityAddTraits(picksDay ? [.isButton, .isSelected] : .isButton)
            .accessibilityIdentifier("typedBalanceDay")
            if picksDay {
                DatePicker(String(localized: "Date"), selection: $model.date, in: ...model.latestDate,
                           displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .environment(\.locale, AppLanguage.current.locale)
                    .transition(.opacity)
                    .onChange(of: model.date) {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { picksDay = false }
                    }
            }
            hairline
        }
        .disabled(!model.editable)
    }

    /// A row of the form: its name at the start, its value at the end; under each other at the accessibility sizes.
    private func row<Value: View>(label: Text, @ViewBuilder value: () -> Value) -> some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                             : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            label.font(.system(.body)).foregroundStyle(AresiumColor.ink)
                .fixedSize(horizontal: !stacked, vertical: true)
            value().frame(maxWidth: .infinity, alignment: stacked ? .leading : .trailing)
        }
        .frame(minHeight: 52)
        .padding(.vertical, 4)
    }

    private var hairline: some View {
        Rectangle().fill(AresiumColor.rowLine).frame(height: 0.5).accessibilityHidden(true)
    }

    /// The day as the language writes it in full ("17. Dezember 2026").
    private var day: String {
        DayWording.unbroken(model.date.formatted(Date.FormatStyle(date: .long, time: .omitted,
                                                                  locale: AppLanguage.current.locale)))
    }

    /// Why it can't save yet, or the store's refusal.
    @ViewBuilder private var status: some View {
        if let problem = model.problem {
            FormProblem(text: problem)
        } else if model.loaded, let missing = model.hint {
            Label { Text(verbatim: missing) } icon: { Image(systemName: "exclamationmark.circle") }
                .font(.system(.footnote)).foregroundStyle(AresiumColor.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Save, the header's plain word: semibold in ink, dimmed while there is nothing to save, a spinner while it saves.
    /// Where the balance replaces the one saved for another day, it asks first.
    private var save: some View {
        Button {
            typing = false
            if let replaced = model.replaces {
                asksReplace = replaced
            } else {
                Task { if await model.save() { dismiss() } }
            }
        } label: {
            if model.working == .save {
                ProgressView().tint(AresiumColor.ink)
            } else {
                Text("Save").scaledFont(17, weight: .semibold)
                    .foregroundStyle(model.canSave ? AresiumColor.ink : AresiumColor.dim)
            }
        }
        .disabled(!model.canSave && model.working != .save)
        .allowsHitTesting(model.working == nil)
        .accessibilityIdentifier("saveTypedBalance")
    }

    /// Remove, a plain red word at the start; it asks first.
    private var remove: some View {
        Button(role: .destructive) {
            confirmsRemove = true
        } label: {
            BusyLabel(text: Text("Remove balance"), busy: model.working == .remove, tint: FormButtonStyle.dangerInk)
                .font(.system(.body))
                .foregroundStyle(FormButtonStyle.dangerInk)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .whileWorking(model.working != nil, tapped: model.working == .remove)
        .accessibilityIdentifier("removeTypedBalance")
    }
}
