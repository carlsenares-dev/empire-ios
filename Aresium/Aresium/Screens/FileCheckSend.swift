import SwiftUI

/// The card: "Help Aresium learn your bank", the bank's name and Send, "What is sent?" and Not now; then one line with
/// how it went.
struct BankFormatCardView: View {
    @Bindable var card: BankFormatCard
    let palette: Palette
    /// Not now: the result closes, and this layout is never offered again.
    let notNow: () -> Void
    @State private var showsDetails = false
    @FocusState private var typing: Bool

    var body: some View {
        Group {
            switch card.shown {
            case .asking, .sending:
                form
            case .sent:
                outcome("checkmark.circle", tint: AnyShapeStyle(AresiumColor.ink),
                        Text("Thank you. Aresium learns your bank with the next update."))
            case .kept:
                outcome("clock", tint: AnyShapeStyle(AresiumColor.ink2),
                        Text("Not sent yet. Aresium sends it by itself as soon as it can."))
            case let .refused(message):
                outcome("exclamationmark.circle", tint: AnyShapeStyle(FormProblem.ink), Text(verbatim: message))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: card.shown)
        .sheet(isPresented: $showsDetails) { SharedFormatSheet(shared: card.shared) }
        #if DEBUG
        .task {
            // Screenshots: `-openFormatDetails` opens "What is sent?", `-formatFocus` the keyboard on the name.
            if LaunchArguments.current.contains("-openFormatDetails") { showsDetails = true }
            if LaunchArguments.current.contains("-formatFocus") { typing = true }
        }
        #endif
    }

    private var form: some View {
        let sending = card.shown == .sending
        return VStack(alignment: .leading, spacing: 0) {
            Text("Help Aresium learn your bank").font(Font.system(.subheadline, weight: .semibold))
                .foregroundStyle(AresiumColor.ink).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Only how its file is laid out goes to us, never a payment.").font(Font.system(.footnote, weight: .medium))
                .foregroundStyle(AresiumColor.ink2).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 3)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    field
                    sendButton.fixedSize(horizontal: true, vertical: false)
                }
                VStack(spacing: 8) {
                    field
                    sendButton
                }
            }
            .padding(.top, 12)
            .disabled(sending)
            if let problem = card.problem {
                FormProblem(text: problem).padding(.top, 8)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 24) {
                    detailsLink
                    Spacer(minLength: 0)
                    notNowButton
                }
                VStack(alignment: .leading, spacing: 10) {
                    detailsLink
                    notNowButton
                }
            }
            .buttonStyle(.plain)
            .padding(.top, 12)
        }
    }

    private var detailsLink: some View {
        Button { typing = false; showsDetails = true } label: { Text("What is sent?").minimumTapArea() }
            .font(Font.system(.footnote, weight: .semibold)).foregroundStyle(AresiumColor.ink2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var notNowButton: some View {
        Button(action: notNow) { Text("Not now").minimumTapArea() }
            .font(Font.system(.footnote, weight: .bold)).foregroundStyle(AresiumColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .disabled(card.shown == .sending)
    }

    /// The bank's name, in the look of the login's fields: the keyboard's Send sends.
    private var field: some View {
        TextField("", text: $card.bank, prompt: Text("Name of the bank").foregroundStyle(AresiumColor.muted))
            .font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink)
            .textContentType(.organizationName).textInputAutocapitalization(.words).autocorrectionDisabled()
            .submitLabel(.send).onSubmit(send)
            .focused($typing)
            .padding(.horizontal, 14).frame(minHeight: 50)
            .background(AresiumColor.fill, in: RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous).strokeBorder(AresiumColor.rowLine))
            .accessibilityLabel(Text("Name of the bank"))
    }

    private var sendButton: some View {
        Button(action: send) {
            BusyLabel(text: Text("Send"), busy: card.shown == .sending)
        }
        .buttonStyle(LookWordButtonStyle())
        .disabled(!card.canSend && card.shown != .sending)
        .allowsHitTesting(card.shown != .sending)
    }

    private func send() {
        guard card.canSend else { return }
        typing = false
        Task { await card.send() }
    }

    private func outcome(_ symbol: String, tint: AnyShapeStyle, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: symbol).foregroundStyle(tint).accessibilityHidden(true)
            text.font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.opacity)
    }
}

/// "What is sent?": the format exactly as Send sends it, in plain words: the bank's name, every column of the file with
/// what it holds, how dates and amounts are written (and any other setting), the app's version and language.
struct SharedFormatSheet: View {
    let shared: SharedFormat
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    FormNote(text: String(localized: "Only how your bank’s file is laid out: its column names, what each one holds and how dates and amounts are written. Never a payment, an amount, an IBAN or a name."))
                        .padding(.top, 16)
                    SettingsSection(String(localized: "Bank")) {
                        line(Text("Name"), value: shared.bank.isEmpty ? Text("Not typed yet") : Text(verbatim: shared.bank),
                             quiet: shared.bank.isEmpty)
                    }
                    SettingsSection(String(localized: "Columns")) {
                        ForEach(Array(shared.columns.enumerated()), id: \.offset) { index, column in
                            if index > 0 { SettingsDivider() }
                            line(Text(verbatim: column.name),
                                 value: column.meaning.map { Text(verbatim: $0) } ?? Text("Not used"),
                                 quiet: column.meaning == nil)
                        }
                    }
                    SettingsSection(String(localized: "How it is written (example)")) {
                        ForEach(Array(shared.lines.enumerated()), id: \.offset) { index, item in
                            if index > 0 { SettingsDivider() }
                            line(Text(verbatim: item.title), value: Text(verbatim: item.value), quiet: false)
                        }
                    }
                    SettingsSection(String(localized: "Sent with it")) {
                        line(Text("App version"), value: Text(verbatim: shared.appVersion), quiet: false)
                        SettingsDivider()
                        line(Text("Language"), value: Text(verbatim: shared.language), quiet: false)
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
            .settingsRowsOnWall()                               // its lines as rows on the wall, as in Settings
            .navigationTitle(Text("What is sent"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }.sharedBackgroundVisibility(.hidden)
            }
        }
        .tint(AresiumColor.ink)
        .presentationBackground(AresiumColor.ground)
    }

    /// A name and its value side by side, the value under the name when they do not fit.
    private func line(_ title: Text, value: Text, quiet: Bool) -> some View {
        let name = title.font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink)
        let shown = value.font(Font.system(.subheadline, weight: .medium)).foregroundStyle(quiet ? AresiumColor.muted : AresiumColor.ink2)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                name.lineLimit(1)
                Spacer(minLength: 8)
                shown.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 3) {
                name.fixedSize(horizontal: false, vertical: true)
                shown.fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 50)
        .accessibilityElement(children: .combine)
    }
}
