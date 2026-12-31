import SwiftUI

/// The question about PayPal purchases paid by card, in the import's result and in Month's window: what may count twice,
/// what is asked, what each answer does, and the answers. With several accounts each one is an answer.
struct PaypalCardQuestionContent: View {
    /// A window of its own shows it a step larger than the import's result, which has other lines around it.
    enum Place { case result, window }

    let question: PaypalCardQuestion
    var place = Place.result
    let answer: (PaypalCardQuestion.Choice, LedgerRevision?) async throws -> Void
    @Environment(\.locale) private var locale
    /// The answer that was tapped and is being taken.
    @State private var working: PaypalCardQuestion.Choice?
    @State private var problem: String?

    private var language: AppLanguage { .preferred([locale.identifier]) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: question.heading(language: language))
                .font(.system(place == .window ? .body : .subheadline, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: question.reason(language: language))
                .font(place == .window ? .system(.subheadline) : .system(.footnote, weight: .medium))
                .foregroundStyle(AresiumColor.ink2).lineSpacing(2)
                .padding(.top, 4)
            Text(verbatim: question.question(language: language))
                .font(.system(place == .window ? .body : .subheadline, weight: .semibold))
                .padding(.top, place == .window ? 20 : 12)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(question.notes(language: language), id: \.self) { note in
                    Text(verbatim: note).font(.system(.footnote, weight: .medium)).lineSpacing(2)
                }
            }
            .foregroundStyle(AresiumColor.ink2)
            .padding(.top, 4)
            answers.padding(.top, place == .window ? 18 : 12)
            if let problem { FormProblem(text: problem).padding(.top, 8) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(AresiumColor.ink)
        .disabled(working != nil)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paypalCardQuestion")
    }

    @ViewBuilder private var answers: some View {
        if let single = question.single {
            // No before Yes, as in the other questions; one over the other where they don't fit.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    no.fixedSize(horizontal: true, vertical: false)
                    yes(single)
                }
                VStack(spacing: 10) {
                    yes(single)
                    no
                }
            }
        } else {
            VStack(spacing: 8) {
                ForEach(question.accounts) { account in
                    row(.account(account.id), detail: account.billLine(currency: question.currency, language: language))
                }
                row(.no, detail: PaypalCardQuestion.noDetail(language: language))
            }
        }
    }

    private func yes(_ account: PaypalCardQuestion.Account) -> some View {
        let choice = PaypalCardQuestion.Choice.account(account.id)
        return Button { choose(choice) } label: {
            BusyLabel(text: Text(verbatim: question.title(for: choice, language: language)), busy: working == choice)
                .wrapsInButton()
        }
        .buttonStyle(FormButtonStyle(accent: nil))
        .accessibilityIdentifier("paypalCardYes")
    }

    private var no: some View {
        Button { choose(.no) } label: {
            Text(verbatim: question.title(for: .no, language: language)).frame(minWidth: 84)
        }
        .buttonStyle(LookWordButtonStyle())
        .accessibilityIdentifier("paypalCardNo")
    }

    private func row(_ choice: PaypalCardQuestion.Choice, detail: String) -> some View {
        Button { choose(choice) } label: {
            PaypalCardOptionLabel(title: question.title(for: choice, language: language), detail: detail) {
                if working == choice { ProgressView().tint(AresiumColor.ink2) }
            }
            .padding(.horizontal, 14).padding(.vertical, 9).frame(minHeight: 50)
        }
        .buttonStyle(PaypalCardOutlineStyle())
        .accessibilityIdentifier(choice == .no ? "paypalCardNo" : "paypalCardAccount")
    }

    private func choose(_ choice: PaypalCardQuestion.Choice) {
        working = choice
        problem = nil
        Task {
            defer { working = nil }
            do { try await answer(choice, question.revision) }
            catch { problem = error.localizedDescription }
        }
    }
}

/// An answer of two lines, outlined as `FormButtonStyle`'s second kind.
private struct PaypalCardOutlineStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        configuration.label
            .background { shape.fill(AresiumColor.press).opacity(configuration.isPressed ? 1 : 0) }
            .overlay { shape.strokeBorder(AresiumColor.rowLine) }
            .contentShape(shape)
    }
}

/// An account to choose, with its latest card bill under it, or none; the same in the question and in Settings.
private struct PaypalCardOptionLabel<Mark: View>: View {
    let title: String
    let detail: String?
    @ViewBuilder let mark: Mark

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink)
                if let detail {
                    Text(verbatim: detail).font(.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            mark
        }
        .contentShape(Rectangle())
    }
}

/// The question behind Month's line. Later, or a swipe down, leaves it unanswered.
struct PaypalCardMonthSheet: View {
    let store: DashboardStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                if let question = store.paypalCardQuestion {
                    PaypalCardQuestionContent(question: question, place: .window) { choice, revision in
                        try await store.answerPaypalCard(choice, matching: revision)
                        dismiss()
                    }
                    .padding(.horizontal, Spacing.wall).padding(.top, 8).padding(.bottom, 24)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Later") { dismiss() } }.sharedBackgroundVisibility(.hidden)
            }
            .makesWay()
        }
        .tint(AresiumColor.ink)
        .presentationBackground(AresiumColor.ground)
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .onChange(of: store.paypalCardQuestion == nil) { _, gone in if gone { dismiss() } }
    }
}

/// Settings → Lists, under money paid back: what was answered, and the way to its page.
struct PaypalCardSettingRow: View {
    let setting: PaypalCardSetting
    let dashboard: DashboardStore
    @Environment(\.locale) private var locale

    var body: some View {
        let language = AppLanguage.preferred([locale.identifier])
        NavigationLink {
            PaypalCardSettingsScreen(dashboard: dashboard)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: PaypalCardSetting.title(language: language))
                        .font(.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink)
                    Text(verbatim: setting.state(language: language))
                        .font(.system(.caption)).foregroundStyle(AresiumColor.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").scaledFont(12, weight: .semibold).foregroundStyle(AresiumColor.ink3)
                    .accessibilityHidden(true)
            }
            .settingsSymbol("creditcard")
            .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsRowStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cardPurchasesPaidFrom")
    }
}

/// The question's answers with the chosen one ticked. A tap takes another at once, as on the other choice pages.
struct PaypalCardSettingsScreen: View {
    let dashboard: DashboardStore
    @Environment(\.locale) private var locale
    @Environment(\.drawnLook) private var look
    @State private var working: PaypalCardSetting.Option.ID?
    @State private var problem: String?

    var body: some View {
        let language = AppLanguage.preferred([locale.identifier])
        SettingsPage(title: PaypalCardSetting.title(language: language)) {
            if let setting = dashboard.paypalCardSetting {
                SettingsSection(PaypalCardQuestion.whichAccount(language: language)) {
                    ForEach(Array(setting.options(language: language).enumerated()), id: \.element.id) { index, option in
                        if index > 0 { SettingsDivider(symbols: false) }
                        row(option, revision: setting.revision)
                    }
                }
                .padding(.top, 22)
                SettingsNote(text: PaypalCardSetting.explanation(language: language)).padding(.top, 14)
                if let problem { FormProblem(text: problem).padding(.top, 14) }
            }
        }
    }

    private func row(_ option: PaypalCardSetting.Option, revision: LedgerRevision?) -> some View {
        Button { choose(option, revision: revision) } label: {
            PaypalCardOptionLabel(title: option.title, detail: option.detail) {
                if working == option.id { ProgressView().tint(AresiumColor.ink2) }
                else if option.isChosen { SettingsCheckmark(tint: look.accent(Palette.appAccent) ?? look.ink).accessibilityHidden(true) }
            }
            .padding(.horizontal, 16).padding(.vertical, 11).frame(minHeight: 50)
        }
        .buttonStyle(SettingsRowStyle())
        .disabled(working != nil)
        .accessibilityAddTraits(option.isChosen ? .isSelected : [])
        .accessibilityIdentifier(option.account == nil ? "paypalCardNo" : "paypalCardAccount")
    }

    private func choose(_ option: PaypalCardSetting.Option, revision: LedgerRevision?) {
        guard !option.isChosen else { return }
        working = option.id
        problem = nil
        Task {
            defer { working = nil }
            do { try await dashboard.answerPaypalCard(option.choice, matching: revision) }
            catch { problem = error.localizedDescription }
        }
    }
}

/// On a card bill's page: the PayPal purchases that made it count less, each with what it took off. A tap opens it.
struct PaypalCardBillSection: View {
    let bill: PaypalCardBill
    let open: (String) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let language = AppLanguage.preferred([locale.identifier])
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: PaypalCardBill.heading(language: language))
                .font(.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(bill.purchases) { purchase in
                    Button { open(purchase.payment) } label: {
                        PaymentLinkCardLabel(title: purchase.place, line: bill.purchaseLine(purchase, language: language),
                                             amount: bill.deductionAmount(purchase, language: language),
                                             showsChevron: true, wraps: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("paypalCardPurchase")
                }
            }
            Text(verbatim: PaypalCardBill.note(language: language))
                .font(.system(.footnote)).foregroundStyle(AresiumColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.inner).padding(.vertical, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paypalCardBill")
    }
}
