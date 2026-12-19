import SwiftUI

struct AccountsMonthScreen: View {
    #if DEBUG
    /// `-openTypeBalance` has opened its sheet in this launch.
    @MainActor private static var debugOpenedSheet = false
    #endif
    let store: DashboardStore
    /// The month the page opened on (Numbers' month).
    let month: String
    let palette: Palette
    let band: AresiumBand
    var typeBalance: (_ accountID: String, _ purpose: TypedBalanceModel.Purpose) -> Void = { _, _ in }
    /// The month picked on the page (a tap on the graph, VoiceOver's adjustable action); nil: the one it opened on.
    @State private var picked: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            DashboardStatus(store: store, palette: palette)
            WordmarkScrollView {
                if let page = store.accountsPage() {
                    // A month picked here that a later import took away falls back as Numbers' month does.
                    content(page, shown: page.opening(picked ?? month))
                } else if store.dashboard != nil {
                    EmptyMessage(text: String(localized: "Accounts unavailable"), palette: palette)
                        .accessibilityIdentifier("accountsUnavailable")
                }
            } band: { _ in band }
        }
        #if DEBUG
        .task {
            // Screenshots: `-openTypeBalance <text>` opens the typed-balance sheet of the first account whose name
            // contains the text, as its "Add balance" or its pen does.
            guard let text = LaunchArguments.value("-openTypeBalance"), !Self.debugOpenedSheet else { return }
            Self.debugOpenedSheet = true                    // once per launch
            for _ in 0..<80 where store.accountsPage() == nil { try? await Task.sleep(for: .milliseconds(100)) }
            try? await Task.sleep(for: .milliseconds(600))
            guard let page = store.accountsPage(), let accounts = page.accountsAt(page.opening(picked ?? month)),
                  let row = accounts.rows.first(where: { $0.name.localizedCaseInsensitiveContains(text) }) else { return }
            typeBalance(row.id, row.balance == nil ? .enter(day: accounts.day) : .edit)
        }
        #endif
    }

    private func content(_ page: AccountsPage, shown: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            chart(page, shown: shown)
            VStack(alignment: .leading, spacing: 4) {
                CapsLabel(text: page.range, color: palette.secondary)
                let header = page.header
                HeadingAmount(title: String(localized: "Accounts"), color: palette.secondary, amount: header.amount,
                              caption: header.caption, palette: palette)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, Spacing.wall).padding(.top, 6)
            if let card = page.card(shown) {
                MonthCard(card: card, palette: palette).padding(.horizontal, Spacing.card).padding(.top, 18)
            }
            if let accounts = page.accountsAt(shown) {
                AccountRows(accounts: accounts, palette: palette, typeBalance: typeBalance).padding(.top, Spacing.section)
            }
            if page.showsInvestments {
                VStack(alignment: .leading, spacing: Spacing.tight) {
                    CardHeading(title: String(localized: "Not included"), palette: palette)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Investments").font(TypeScale.rowTitle).foregroundStyle(palette.ink)
                        Text(verbatim: page.investmentsNote).font(TypeScale.secondary).foregroundStyle(palette.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Spacing.inner).padding(.vertical, 13)
                    .insetCard(palette)
                    .accessibilityElement(children: .combine)
                }
                .padding(.top, Spacing.section)
            }
        }
        .padding(.bottom, 12)
    }

    private func chart(_ page: AccountsPage, shown: String) -> some View {
        SeriesChart(points: page.chart, color: palette.accent, palette: palette, xTitle: String(localized: "Month"),
                    onPick: { index in if let key = page.key(at: index) { show(key) } },
                    axis: page.axis, marked: page.index(of: shown), signed: page.chartMode == .change,
                    bars: false)
            .frame(height: SeriesChart.dashboardHeight)
            // One element in place of the chart's own (Swift Charts reads an adjustable chart's value as "nan"): the
            // picked month and its point, as `AccountsPage.spoken(_:)` says it.
            .accessibilityRepresentation {
                Slider(value: Binding(get: { Double(page.keys.firstIndex(of: shown) ?? 0) },
                                      set: { if let key = page.key(at: Int($0.rounded())) { show(key) } }),
                       in: 0...Double(max(page.keys.count - 1, 1)), step: 1)
                    .accessibilityLabel(Text("Month"))
                    .accessibilityValue(Text(verbatim: page.spoken(shown)))
                    .accessibilityIdentifier("accountsChart")
            }
    }

    private func show(_ key: String) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { picked = key }
    }
}

/// The picked month's card (B1): Result, Savings & investing, Own transfers and Counted differently, a divider, and what
/// changed on the accounts; on the raised card of Numbers' two cards.
private struct MonthCard: View {
    let card: AccountsPage.Card
    let palette: Palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AresiumRadius.large, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: card.heading).font(TypeScale.heading).foregroundStyle(palette.ink).padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(card.lines.enumerated()), id: \.offset) { _, line in
                CardLine(line: line, strong: false, palette: palette).padding(.vertical, 9)
            }
            Rectangle().fill(palette.separator).frame(height: 0.5).padding(.vertical, 7)
            CardLine(line: card.onAccounts, strong: true, palette: palette).padding(.top, 8)
        }
        .padding(EdgeInsets(top: 16, leading: Spacing.inner, bottom: 16, trailing: Spacing.inner))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { RaisedCard(shape: shape, palette: palette) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("accountsCard")
    }
}

/// A line of the card: its words with a smaller grey line beneath, the signed amount at the right (below the words at the
/// accessibility sizes, `RowColumns`). The last line is a little stronger.
private struct CardLine: View {
    let line: AccountsPage.Line
    let strong: Bool
    let palette: Palette

    var body: some View {
        RowColumns {
            VStack(alignment: .leading, spacing: 3) {
                WholeWords(line.title).font(strong ? AppFont.text(15, weight: .semibold) : TypeScale.rowTitle)
                if let detail = line.detail {
                    Text(verbatim: detail).font(TypeScale.secondary).foregroundStyle(palette.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        } amount: {
            Text(verbatim: line.amount).font(AppFont.amount(strong ? 17 : 15, weight: strong ? .bold : .medium))
                .fixedSize()
        }
        .foregroundStyle(palette.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: line.spoken))
    }
}

private struct AccountRows: View {
    let accounts: AccountsPage.Accounts
    let palette: Palette
    let typeBalance: (_ accountID: String, _ purpose: TypedBalanceModel.Purpose) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            Text(verbatim: accounts.heading).font(TypeScale.heading).foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Spacing.wall)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(accounts.rows.enumerated()), id: \.element.id) { offset, row in
                    if offset > 0 { CardDivider(palette: palette) }
                    // "Add balance": the month's end; the pen: the saved balance.
                    AccountRow(row: row, palette: palette, enter: { typeBalance(row.id, .enter(day: accounts.day)) },
                               edit: { typeBalance(row.id, .edit) })
                }
            }
            .insetCard(palette)
        }
    }
}

private struct AccountRow: View {
    let row: AccountsPage.Row
    let palette: Palette
    let enter: () -> Void
    let edit: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        RowColumns {
            VStack(alignment: .leading, spacing: 2) {
                WholeWords(row.name).font(TypeScale.rowTitle).foregroundStyle(palette.ink)
                if row.balance != nil || row.editsTypedBalance { source }
            }
            .fixedSize(horizontal: false, vertical: true)
        } amount: {
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                if let balance = row.balance {
                    Text(verbatim: balance).font(TypeScale.rowAmount).foregroundStyle(palette.ink)
                        .fixedSize()
                } else {
                    Button(action: enter) {
                        Label { Text("Add balance") } icon: { Image(systemName: "plus") }
                            .labelStyle(.titleAndIcon)
                            .font(TypeScale.secondaryStrong).foregroundStyle(palette.accent)
                            .lineLimit(1).fixedSize()
                            .padding(.horizontal, 12).frame(minHeight: 32)
                            .background(palette.accent.opacity(palette.dark ? 0.16 : 0.10), in: Capsule())
                            .contentShape(Capsule())
                            .minimumTapArea()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: [row.name, String(localized: "Add balance")].joined(separator: ", ")))
                    .accessibilityIdentifier("typeBalance-\(row.id)")
                }
                if row.balance != nil || row.moved {
                    Text(verbatim: row.change).font(AppFont.amount(13, weight: .regular)).foregroundStyle(palette.secondary)
                        .fixedSize()
                        .accessibilityLabel(Text(verbatim: row.spokenChange))
                }
            }
        }
        .padding(.horizontal, Spacing.inner).padding(.vertical, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("account-\(row.id)")
    }

    @ViewBuilder private var source: some View {
        if row.editsTypedBalance {
            Button(action: edit) {
                // The pen ends the words' last line, as they wrap at the larger sizes.
                Group {
                    if let line = row.sourceLine {
                        Text("\(Text(verbatim: line)) \(Text(Image(systemName: "pencil")))")
                    } else {
                        Text(Image(systemName: "pencil"))
                    }
                }
                .font(TypeScale.secondary).foregroundStyle(palette.secondary)
                .contentShape(Rectangle())
                .minimumTapArea()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: [row.sourceLine, String(localized: "Edit your typed balance")]
                .compactMap { $0 }.joined(separator: ", ")))
            .accessibilityIdentifier("typedBalance-\(row.id)")
        } else if let line = row.sourceLine {
            Text(verbatim: line).font(TypeScale.secondary).foregroundStyle(palette.secondary)
        }
    }
}
