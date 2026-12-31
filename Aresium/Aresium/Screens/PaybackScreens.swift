import SwiftUI

/// The payment's page's section (after its rows and receipt, before the bank's own row): each link as a card that opens
/// the other payment, with the pen that changes its amount or removes it (also on the card's long press); one line on what
/// still counts; and, while something of the payment is free, the quiet action that makes a link. Nothing where the payment
/// cannot take part. The tour's paid back step rings all of it (`.payback`).
struct PaybackSection: View {
    let detail: TransactionDetail
    let links: PaybackLinks
    let palette: Palette
    /// The other payment's page, pushed on the page's own stack.
    let open: (String) -> Void

    var body: some View {
        let content = PaybackSectionContent(detail: detail, state: links.state)
        let waits = !links.isLoaded && content.action == nil && HomeCurrency.current.counts(detail.currency)
            && (Paybacks.cents(detail.paybackRest) ?? 0) > 0
        if !content.isEmpty || waits {
            // Rows of the payment's actions card; the links and their summary above the action.
            VStack(alignment: .leading, spacing: 0) {
                if content.heading != nil || !content.links.isEmpty || content.summary != nil {
                    VStack(alignment: .leading, spacing: 8) {
                        if let heading = content.heading {
                            Text(verbatim: heading).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                                .accessibilityAddTraits(.isHeader)
                        }
                        ForEach(content.links) { link in
                            linkRow(link, direction: content.direction)
                        }
                        if let summary = content.summary {
                            Text(verbatim: summary).font(Font.system(.footnote)).foregroundStyle(AresiumColor.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("paybackSummary")
                        }
                    }
                    .padding(.horizontal, Spacing.inner).padding(.vertical, 12)
                }
                if let action = content.action {
                    Button { links.begin(detail: detail) } label: {
                        ActionRow(symbol: "link", title: action, palette: palette) { EmptyView() }
                    }
                    .buttonStyle(.plain)
                    .disabled(links.isWorking)
                    .accessibilityIdentifier("paybackAction")
                } else if waits {
                    Color.clear.frame(height: 52).accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .tourAnchor(content.isEmpty ? nil : .payback)
        }
    }

    /// A link: the card opens the other payment; the pen beside it (as beside the name and the category) opens its
    /// amount with Remove link; the card's long press has both.
    private func linkRow(_ link: PaybackDetailLink, direction: PaybackDirection) -> some View {
        HStack(alignment: .center, spacing: 4) {
            if link.dormant == true {
                PaybackLinkCard(link: link, palette: palette)
                Button("Remove link", role: .destructive) {
                    Task { await links.remove(link, direction: direction) }
                }
                .frame(minHeight: 44)
            } else {
                Button { open(link.payment) } label: {
                    PaybackLinkCard(link: link, palette: palette)
                        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous))
                }
                .buttonStyle(.plain)
                .buttonElement { open(link.payment) }
                .accessibilityLabel(Text(verbatim: PaybackWording.spokenLink(link, direction: direction)))
                .accessibilityIdentifier("paybackLink")
                .contextMenu {
                    Button("Change amount", systemImage: "pencil") { links.edit(link, detail: detail) }
                    Button("Remove link", systemImage: "minus.circle", role: .destructive) {
                        Task { await links.remove(link, direction: direction) }
                    }
                }
                PenButton(label: Text(verbatim: PaybackWording.changeLink()), palette: palette) {
                    links.edit(link, detail: detail)
                }
                .accessibilityIdentifier("changePayback")
            }
        }
    }
}

/// A link on a payment's page, in the "All from" card's look: the other payment's name, its day and own amount, the
/// linked amount and the chevron of a row that opens a page.
struct PaybackLinkCard: View {
    let link: PaybackDetailLink
    let palette: Palette

    var body: some View {
        PaymentLinkCardLabel(title: link.place,
                             line: link.dormant == true ? String(localized: "Payback paused") : PaybackWording.linkLine(link),
                             amount: PaybackWording.linkedAmount(link), showsChevron: link.dormant != true)
    }
}

struct PaymentLinkCardLabel: View {
    let title: String
    let line: String
    let amount: String
    let showsChevron: Bool
    var wraps = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = wraps && typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(.system(.subheadline, weight: .semibold)).lineLimit(wraps ? nil : 1)
                Text(verbatim: line).font(.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.muted)
                    .lineLimit(wraps ? nil : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                Text(verbatim: amount).font(.system(.subheadline, weight: .semibold).monospacedDigit()).fixedSize()
                if showsChevron {
                    Image(systemName: "chevron.right").scaledFont(11, weight: .medium).foregroundStyle(AresiumColor.muted)
                        .accessibilityHidden(true)
                }
            }
        }
        .foregroundStyle(AresiumColor.ink)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(minHeight: wraps ? 44 : nil)
        .contentShape(RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous))
    }
}

// MARK: - the window

struct PaybackSheet: View {
    @Bindable var window: PaybackWindow
    let store: DashboardStore
    let palette: Palette

    var body: some View {
        NavigationStack {
            if window.isEditing {
                PaybackAmountStep(window: window, store: store, palette: palette, isRoot: true)
            } else {
                PaybackChoice(window: window, store: store, palette: palette)
                    .navigationDestination(isPresented: $window.showsAmount) {
                        PaybackAmountStep(window: window, store: store, palette: palette, isRoot: false)
                    }
            }
        }
        // As the change window: the bar keeps the system's font; the content sets the app's.
        .environment(\.font, nil)
        .tint(AresiumColor.ink)
        .interactiveDismissDisabled(window.isWorking)
        .task { await window.load() }
    }
}

/// The choice: this side, the question, the search, then the suggestions or the search's results to tick; the summary of
/// how the money goes at the bottom while anything is ticked.
private struct PaybackChoice: View {
    @Bindable var window: PaybackWindow
    let store: DashboardStore
    let palette: Palette
    @FocusState private var searching: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let summary = window.summary
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heading
                Text(verbatim: PaybackWording.question(direction: window.direction, several: window.isSeveral))
                    .font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                if let problem = window.problem {
                    Text(verbatim: problem).font(Font.system(.footnote, weight: .medium)).foregroundStyle(FormButtonStyle.dangerInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                }
                SearchField(text: $window.query, prompt: SearchPage.prompt(), palette: palette, focused: $searching)
                    .padding(.top, 14)
                list.padding(.top, 14)
            }
            .padding(20)
            .font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink)
        }
        .scrollDismissesKeyboard(.immediately)
        // How the money goes, under the list (it never moves the rows being ticked), fading in and out. Not while the
        // search has the keyboard: above it the panel would cover the results being ticked; it shows again as the
        // keyboard goes (a scroll, or Search).
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let summary, !searching {
                PaybackPlanPanel(summary: summary, palette: palette)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: summary == nil || searching)
        .background { Wall(palette: palette) }
        .sheetTitle(PaybackWording.windowTitle(direction: window.direction))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }.sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .confirmationAction) { confirm }.sharedBackgroundVisibility(.hidden)
        }
        // The search waits a moment after the last key (each search reads the store's payments).
        .task(id: window.query) {
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            await window.search()
        }
        #if DEBUG
        .task { await debugLaunch() }
        #endif
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            SheetPageTitle(title: PaybackWording.windowTitle(direction: window.direction))
            Text(verbatim: window.heading.title).font(Font.system(.title3, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: window.heading.amount).font(Font.system(.body, weight: .bold).monospacedDigit())
                .foregroundStyle(AresiumColor.ink)
            if let leftOut = window.heading.leftOut {
                Text(verbatim: leftOut).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
                    .accessibilityIdentifier("paybackLeftOut")
            }
        }
    }

    /// Next to the amount (one payment on each side), else Link: muted until it can, as the change window's Save.
    @ViewBuilder private var confirm: some View {
        if window.confirmsByAmount {
            Button { window.next() } label: {
                Text("Next").foregroundStyle(window.canNext ? AresiumColor.ink : AresiumColor.muted)
            }
            .disabled(!window.canNext)
            .accessibilityIdentifier("paybackNext")
        } else {
            Button { Task { await window.link() } } label: {
                if window.isWorking {
                    ProgressView().tint(AresiumColor.ink)
                } else {
                    Text("Link").foregroundStyle(window.canLink ? AresiumColor.ink : AresiumColor.muted)
                }
            }
            .disabled(!window.canLink)
            .accessibilityIdentifier("linkPaybacks")
        }
    }

    @ViewBuilder private var list: some View {
        let typed = window.query.trimmingCharacters(in: .whitespacesAndNewlines)
        if typed.isEmpty {
            if let choices = window.choices {
                let suggested = window.suggestions ?? []
                let found = choices.count - suggested.count
                if found > 0 { rows(Array(choices.prefix(found))).padding(.bottom, 14) }
                Text(verbatim: PaybackWording.suggestedHeading()).font(Font.system(.footnote, weight: .semibold))
                    .foregroundStyle(AresiumColor.muted)
                    .padding(.horizontal, 4).padding(.bottom, 2)
                    .accessibilityAddTraits(.isHeader)
                if suggested.isEmpty {
                    EmptyMessage(text: PaybackWording.noSuggestion(), palette: palette)
                } else {
                    rows(suggested)
                }
            } else {
                ProgressView().tint(AresiumColor.ink2).frame(maxWidth: .infinity).padding(24)
            }
        } else if let results = window.results, window.resultsQuery == typed {
            if results.isEmpty {
                EmptyMessage(text: PaybackWording.noMatch(typed), palette: palette)
            } else {
                rows(results)
            }
        } else {
            ProgressView().tint(AresiumColor.ink2).frame(maxWidth: .infinity).padding(24)
        }
    }

    /// Rows to tick, as a selecting list's: the circle at the left edge, the row lightly highlighted while ticked.
    private func rows(_ suggestions: [PaybackSuggestion]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(suggestions) { suggestion in
                let mark = SelectionMark(ticked: window.isTicked(suggestion.id), palette: palette)
                Button { window.toggle(suggestion) } label: {
                    PaybackChoiceRow(suggestion: suggestion, store: store, palette: palette)
                        .selectionMark(mark)
                }
                .buttonStyle(.plain)
                .selectionTraits(mark)
                .accessibilityIdentifier("paybackChoice")
            }
        }
        .padding(.horizontal, -8)
    }

    #if DEBUG
    private func debugLaunch() async {
        if let text = LaunchArguments.value("-paybackSearch") {
            try? await Task.sleep(for: .milliseconds(500))
            window.query = text
        }
        guard let texts = LaunchArguments.value("-paybackPick")?.split(separator: ",").map(String.init) else { return }
        var picked = 0
        for _ in 0..<40 {
            let shown = window.query.isEmpty ? window.choices : window.results
            if let shown {
                try? await Task.sleep(for: .milliseconds(500))
                for text in texts {
                    if let hit = shown.first(where: { $0.transaction.place.localizedCaseInsensitiveContains(text) }),
                       !window.isTicked(hit.id) {
                        window.toggle(hit)
                        picked += 1
                    }
                }
                break
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard picked > 0 else { return }
        let arguments = LaunchArguments.current
        if window.canNext, !arguments.contains("-paybackStay") {
            try? await Task.sleep(for: .milliseconds(300))
            window.next()
        } else if arguments.contains("-paybackLink") {
            try? await Task.sleep(for: .milliseconds(700))
            await window.link()
        }
    }
    #endif
}

/// A suggestion or result: its category's tile, its name, its day and what fits ("29 Oct, half"), what it has free when
/// part of it is linked already, and its own amount signed as a payment row. At the accessibility sizes the amount stands
/// under the words (`RowColumns`), the name and its line wrap in whole words and the tile stays by the name's first line.
private struct PaybackChoiceRow: View {
    let suggestion: PaybackSuggestion
    let store: DashboardStore
    let palette: Palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let transaction = suggestion.transaction
        let category = store.categoryLook(named: transaction.categoryName)
        let large = typeSize.isAccessibilitySize
        HStack(alignment: large ? .top : .center, spacing: 12) {
            CategoryTile(icon: category?.icon ?? "Tag", color: category?.color, palette: palette)
            RowColumns {
                VStack(alignment: .leading, spacing: 2) {
                    WholeWords(transaction.place).font(Font.system(.subheadline, weight: .semibold))
                        .lineLimit(typeSize.lines(1))
                    line.font(Font.system(.footnote, weight: .medium)).lineLimit(typeSize.lines(1))
                }
                .fixedSize(horizontal: false, vertical: true)
            } amount: {
                let amount = Money.transaction(transaction.amount)
                let font = Font.system(.subheadline, weight: .semibold).monospacedDigit()
                // Under the words one word, which gets smaller rather than break inside the number; beside them whole.
                if large {
                    WholeWords(amount).font(font).foregroundStyle(AresiumColor.ink)
                } else {
                    Text(verbatim: amount).font(font).foregroundStyle(AresiumColor.ink).fixedSize()
                }
            }
        }
        .foregroundStyle(AresiumColor.ink)
        // No trailing room of its own: the selection's look keeps the same room right of the amount as left of the
        // circle (`selectionMark`).
        .padding(.leading, 12).padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// The day in the quiet ink; what fits and what it has free a little stronger.
    private var line: Text {
        let day = PaybackWording.day(suggestion.transaction.date)
        var strong: [String] = []
        if let fit = suggestion.fit { strong.append(PaybackWording.fit(fit)) }
        let own = Paybacks.cents(abs(suggestion.transaction.amount)) ?? 0
        if Paybacks.cents(suggestion.state.rest) ?? 0 < own { strong.append(PaybackWording.free(suggestion.state.rest)) }
        guard !strong.isEmpty else { return Text(verbatim: day).foregroundStyle(AresiumColor.muted) }
        let rest = Text(verbatim: strong.joined(separator: ", ")).foregroundStyle(AresiumColor.ink2)
        return Text("\(Text(verbatim: day + ", ").foregroundStyle(AresiumColor.muted))\(rest)")
    }
}

private struct PaybackPlanPanel: View {
    let summary: PaybackPlanSummary
    let palette: Palette
    /// More expenses than this scroll inside the panel.
    static let shownRows = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if summary.rows.count > PaybackPlanPanel.shownRows {
                // About three and a half rows, so the cut says there is more.
                ScrollView { rows }.frame(height: 140).scrollBounceBehavior(.basedOnSize)
            } else {
                rows
            }
            Rectangle().fill(AresiumColor.rowLine).frame(height: 1).padding(.vertical, 10).accessibilityHidden(true)
            Text(verbatim: summary.paidBack).font(Font.system(.subheadline, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("paybackPlanTotal")
            if let left = summary.left {
                Text(verbatim: left).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
                    .accessibilityIdentifier("paybackPlanLeft")
            }
        }
        .foregroundStyle(AresiumColor.ink)
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Rectangle().fill(AresiumColor.ground)
                .overlay(alignment: .top) { Rectangle().fill(AresiumColor.rowLine).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(summary.rows) { row in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: row.name).font(Font.system(.footnote, weight: .semibold)).lineLimit(1)
                        Text(verbatim: row.line).font(Font.system(.caption, weight: .medium)).foregroundStyle(AresiumColor.muted).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: Money.precise(row.amount)).font(Font.system(.footnote, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Paybacks.cents(row.amount) ?? 0 > 0 ? AresiumColor.ink : AresiumColor.muted)
                        .fixedSize()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: row.spoken))
                .accessibilityIdentifier("paybackPlanRow")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The amount: the two payments (the one that came in over the expense it pays back), the question, the field with the
/// suggestion's amount (or the link's), the most it can take, then Link (Save while a link is changed) in the bar.
private struct PaybackAmountStep: View {
    @Bindable var window: PaybackWindow
    let store: DashboardStore
    let palette: Palette
    /// A link being changed opens here: Cancel in the bar, Remove link under the field.
    let isRoot: Bool
    @FocusState private var typing: Bool
    @State private var doneTop: CGFloat?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let pick = window.pick {
                    pair(pick)
                    Text(verbatim: PaybackWording.amountQuestion()).font(Font.system(.subheadline, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 24)
                    field.padding(.top, 10)
                    Text(verbatim: PaybackWording.maximum(pick.maximum)).font(Font.system(.footnote, weight: .medium))
                        .foregroundStyle(window.check == .tooMuch ? AnyShapeStyle(FormButtonStyle.dangerInk) : AnyShapeStyle(AresiumColor.muted))
                        .padding(.top, 8)
                        .accessibilityIdentifier("paybackMaximum")
                    if let refused = window.refusedTyping {
                        Text(verbatim: refused).font(Font.system(.footnote, weight: .medium)).foregroundStyle(FormButtonStyle.dangerInk)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                            .accessibilityIdentifier("paybackRefusedTyping")
                    } else if let after = window.afterAmount {
                        Text(verbatim: after).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                            .accessibilityIdentifier("paybackAfterAmount")
                    }
                    if let problem = window.problem {
                        Text(verbatim: problem).font(Font.system(.footnote, weight: .medium)).foregroundStyle(FormButtonStyle.dangerInk)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 10)
                    }
                    if window.isEditing {
                        Button(role: .destructive) { Task { await window.remove() } } label: {
                            Text("Remove link").font(Font.system(.subheadline, weight: .semibold))
                                .foregroundStyle(AresiumColor.ink)
                        }
                        .buttonStyle(LookWordButtonStyle(destructive: true))
                        .disabled(window.isWorking)
                        .padding(.top, 28)
                        .accessibilityIdentifier("removePayback")
                    }
                } else {
                    ProgressView().tint(AresiumColor.ink2).frame(maxWidth: .infinity).padding(30)
                }
            }
            .padding(20)
            .font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink)
        }
        .scrollDismissesKeyboard(.interactively)
        .background { Wall(palette: palette) }
        .navigationTitle(Text("Amount")).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isRoot {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }.sharedBackgroundVisibility(.hidden)
            }
            ToolbarItem(placement: .confirmationAction) {
                // Muted while it cannot link (nothing typed, too much, unchanged), as the change window's Save.
                Button { Task { await window.confirm() } } label: {
                    if window.isWorking {
                        ProgressView().tint(AresiumColor.ink)
                    } else {
                        (window.isEditing ? Text("Save") : Text("Link"))
                            .foregroundStyle(window.canConfirm ? AresiumColor.ink : AresiumColor.muted)
                    }
                }
                .disabled(!window.canConfirm)
                .accessibilityIdentifier("confirmPayback")
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .numberPadDone(typing, top: $doneTop) { typing = false }
        .task(id: window.pick?.other.id) {
            // The field ready once the step has come in (a field focused while it slides in loses the keyboard).
            guard window.pick != nil else { return }
            try? await Task.sleep(for: .milliseconds(450))
            #if DEBUG
            if let text = LaunchArguments.value("-paybackAmount") { window.debugType(text) }
            if LaunchArguments.current.contains("-paybackKeyboardDown") { return }
            #endif
            typing = true
        }
    }

    /// The payment that came in over the expense it pays back, as rows of a list in one card.
    private func pair(_ pick: PaybackPick) -> some View {
        // This side's one payment: the page's (its detail), or a selection's of one.
        let this = window.payment.map { PaybackParty(detail: $0, store: store) }
            ?? window.group?.payments.first.map { PaybackParty(transaction: $0.transaction, store: store) }
        let other: PaybackParty? = PaybackParty(transaction: pick.other, store: store)
        let (incoming, expense) = window.direction == .moneyIn ? (this, other) : (other, this)
        let shape = RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous)
        return VStack(spacing: 0) {
            if let incoming { PaybackPartyRow(party: incoming, palette: palette) }
            Rectangle().fill(AresiumColor.rowLine).frame(height: 1).padding(.horizontal, 12).accessibilityHidden(true)
            if let expense { PaybackPartyRow(party: expense, palette: palette) }
        }
    }

    private var field: some View {
        let shape = RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous)
        return HStack(spacing: 8) {
            TextField(text: $window.amountText, prompt: Text(verbatim: ReceiptAmount.placeholder()).foregroundStyle(AresiumColor.muted)) {
                Text("Amount")
            }
            .keyboardType(.decimalPad)
            .font(Font.system(.title3, weight: .semibold).monospacedDigit()).foregroundStyle(AresiumColor.ink)
            .focused($typing)
            .accessibilityIdentifier("paybackAmount")
            Text(verbatim: HomeCurrency.current.symbol()).font(Font.system(.body, weight: .medium).monospacedDigit()).foregroundStyle(AresiumColor.muted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14).frame(minHeight: 48)
        .background(AresiumColor.fill, in: shape)
        .overlay(shape.strokeBorder(window.check == .tooMuch ? AnyShapeStyle(FormButtonStyle.dangerInk) : AnyShapeStyle(AresiumColor.rowLine)))
        .contentShape(shape)
        .onTapGesture { typing = true }
        .disabled(window.isWorking)
    }
}

/// One of the two payments of a link, as the amount step shows it.
private struct PaybackParty {
    let name: String
    let date: String
    let amount: Double
    let category: Category?

    init(detail: TransactionDetail, store: DashboardStore) {
        name = detail.place
        date = detail.bookingDate
        amount = detail.amount
        category = store.categoryLook(named: detail.category)
    }

    init(transaction: Transaction, store: DashboardStore) {
        name = transaction.place
        date = transaction.date
        amount = transaction.amount
        category = store.categoryLook(named: transaction.categoryName)
    }
}

private struct PaybackPartyRow: View {
    let party: PaybackParty
    let palette: Palette

    var body: some View {
        HStack(spacing: 12) {
            CategoryTile(icon: party.category?.icon ?? "Tag", color: party.category?.color, palette: palette)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: party.name).font(Font.system(.subheadline, weight: .semibold)).lineLimit(1)
                Text(verbatim: PaybackWording.day(party.date)).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: Money.transaction(party.amount)).font(Font.system(.subheadline, weight: .semibold).monospacedDigit())
                .foregroundStyle(AresiumColor.ink).fixedSize()
        }
        .foregroundStyle(AresiumColor.ink)
        .padding(.horizontal, 12).padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}
