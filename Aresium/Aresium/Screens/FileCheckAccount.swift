import SwiftUI

/// "Account: Monzo · 12 new, 3 already there", with Change, which opens the list of accounts; the same in the readings, the
/// column check and the short sheet. The words wrap; Change goes under them where the two don't fit side by side.
struct FileCheckAccount: View {
    let line: AccountLine
    /// The file is being read again.
    let isReading: Bool
    let pick: (AccountPick) -> Void
    @State private var picks = false
    fileprivate static let font = Font.system(.subheadline, weight: .semibold)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    words
                    Text(verbatim: "·").font(Self.font).foregroundStyle(AresiumColor.muted).accessibilityHidden(true)
                    change
                }
                VStack(alignment: .leading, spacing: 0) {
                    // As far from what is above as the words beside Change, which are centred on its tap area.
                    words.fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                    change
                }
            }
            .disabled(isReading)
            if let problem = line.problem() { FormProblem(text: problem).padding(.top, 6) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .sheet(isPresented: $picks) { AccountListSheet(question: line.question, pick: pick) }
    }

    private var words: some View { Text(verbatim: line.text()).font(Self.font).foregroundStyle(AresiumColor.ink) }

    private var change: some View {
        Button { picks = true } label: {
            Text(line.question.chosen == nil ? "Choose" : "Change").font(Self.font).foregroundStyle(AresiumColor.ink).underline()
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Change the account"))
        .accessibilityIdentifier("changeAccount")
    }
}

/// The same line for a file whose number says which account it is from: there is nothing to change.
struct FileCheckNumberedAccount: View {
    let name: String

    var body: some View {
        Text(verbatim: AccountLine.text(name)).font(FileCheckAccount.font).foregroundStyle(AresiumColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 4)
    }
}

/// The accounts a file can go to, each with its last booked day, and a new one with its name. A tap chooses and closes the
/// window, Cancel leaves everything as it was.
struct AccountListSheet: View {
    let question: AccountQuestion
    let pick: (AccountPick) -> Void
    @State private var name: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.drawnLook) private var look

    init(question: AccountQuestion, pick: @escaping (AccountPick) -> Void) {
        self.question = question
        self.pick = pick
        let name = if case let .new(name)? = question.chosen { name } else { question.newName }
        _name = State(initialValue: name)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !question.choices.isEmpty {
                        SettingsSection(String(localized: "Your accounts")) {
                            ForEach(Array(question.choices.enumerated()), id: \.element.id) { index, choice in
                                if index > 0 { SettingsDivider(symbols: false) }
                                row(choice)
                            }
                        }
                    }
                    SettingsSection(String(localized: "New account")) { nameField }
                    Button { choose(.new(name)) } label: { Text("Use a new account").wrapsInButton() }
                        .buttonStyle(FormButtonStyle(accent: nil))
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .padding(.top, 14)
                        .accessibilityIdentifier("newAccount")
                }
                .padding(.horizontal, 18).padding(.bottom, 34)
            }
            .settingsRowsOnWall()
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
            .navigationTitle(Text("Account"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }.sharedBackgroundVisibility(.hidden)
            }
        }
        .tint(AresiumColor.ink)
        .presentationBackground(AresiumColor.ground)
    }

    private var nameField: some View {
        TextField("", text: $name, prompt: Text("Name of the account").foregroundStyle(AresiumColor.muted))
            .textContentType(.name).textInputAutocapitalization(.words).autocorrectionDisabled()
            .lookField()
            .accessibilityLabel(Text("Name of the account"))
    }

    private func row(_ choice: AccountQuestion.Choice) -> some View {
        let isChosen = question.chosen == .stored(choice.id)
        return Button { choose(.stored(choice.id)) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: choice.name).font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink)
                    Text(verbatim: AccountLine.detail(choice)).font(Font.system(.footnote, weight: .medium))
                        .foregroundStyle(AresiumColor.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if isChosen { SettingsCheckmark(tint: look.ink).accessibilityHidden(true) }
            }
            .padding(.horizontal, 16).padding(.vertical, 11).frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsRowStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func choose(_ pick: AccountPick) {
        self.pick(pick)
        dismiss()
    }
}
