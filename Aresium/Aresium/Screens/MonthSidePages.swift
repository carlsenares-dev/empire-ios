import SwiftUI

// MARK: - A month's page

/// A month's page, as a card on the Month screen opens it, on the card's side: Income | Expenses with their totals to
/// switch between, the side's bar against the month's income with the line under it, All payments as the first row,
/// its rows (a category, Not sorted, Cash) with their amounts and shares, the note when the shares add up to more than
/// 100 %, what was not counted, and the side's paid-back note at the end. Always of its own month
/// (`DashboardStore.monthCategories`).
struct MonthSideScreen: View {
    let month: String
    let store: DashboardStore
    let open: (DashboardRoute) -> Void
    let back: () -> Void
    @State private var side: DashboardSide
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabLine
    @Environment(\.chrome) private var chrome
    /// Tap to match: the piece and row that stand out for a moment (`show(_:)`).
    @State private var matched: IncomeBar.Part?

    init(month: String, side: DashboardSide, store: DashboardStore, open: @escaping (DashboardRoute) -> Void,
         back: @escaping () -> Void) {
        self.month = month
        self.store = store
        self.open = open
        self.back = back
        _side = State(initialValue: side)
    }

    var body: some View {
        let page = store.monthCategories(month: month, side: side)
        ChromePage(title: page.title, store: store, back: back) {
            VStack(spacing: 0) {
                if let total = page.tabs.first(where: { $0.side == side }), !total.amount.isEmpty {
                    PageFigure(amount: Money.totalOrCents(total.value))
                        .padding(.horizontal, 20).padding(.top, 8)
                }
                SideTabs(tabs: page.tabs.map { .init(side: $0.side, title: $0.title) }, chosen: side, namespace: tabLine,
                         reduceMotion: reduceMotion) { chosen in
                    withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) { side = chosen }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                if let bar = page.bar {
                    IncomeBarView(bar: bar, matched: matched, tapPiece: { show($0) })
                        .padding(.horizontal, 20).padding(.top, 26)
                }
                VStack(alignment: .leading, spacing: 0) {
                    if page.paymentCount > 0 {
                        // Every payment of the month, both sides, as a row like the categories under it.
                        SideRow(symbol: "list.bullet", name: MonthRootWording.allPayments(),
                                amount: page.paymentCount.formatted(.number.locale(AppLanguage.current.locale))) {
                            open(.allPayments(month: page.key))
                        }
                        .accessibilityIdentifier("allPayments")
                    }
                    section(page.section, ranks: BarMatch.ranks(page.bar))
                }
                .padding(.top, 14).padding(.horizontal, 20)
                notCounted(page)
                if let payback = page.payback {
                    // The side's paid-back money, small at the page's end.
                    Text(verbatim: payback.text).font(.system(.caption)).foregroundStyle(AresiumColor.dim)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20).padding(.top, 24)
                        .accessibilityIdentifier("paybackNote-\(payback.side.rawValue)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sensoryFeedback(.selection, trigger: side)
        .onChange(of: side) { matched = nil }
        .task(id: matched) {
            guard matched != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.4)) { matched = nil }
        }
    }

    /// Tap to match: `part`'s piece and its row stand out for two seconds.
    private func show(_ part: IncomeBar.Part) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.25)) { matched = part }
    }

    @ViewBuilder private func section(_ section: MonthRoot.Section, ranks: [String: Int]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let empty = section.empty {
                // No category with money: the line, then Cash where there is cash, as the list has it.
                Text(verbatim: empty).font(.system(.callout)).foregroundStyle(AresiumColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
            }
            ForEach(section.rows) { row in
                let piece = BarMatch.piece(of: row, ranks: ranks)
                SideRow(symbol: row.symbol, color: row.color, name: row.name, detail: row.detail, amount: row.amount,
                        share: row.share, sortHint: row.kind == .notSorted) {
                    if let piece { show(piece.part) }
                    open(row.route)
                }
                    .background {
                        if let piece, matched == piece.part {
                            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.1))
                                .padding(.horizontal, -10)
                        }
                    }
                    .accessibilityIdentifier(row.identifier)
                    .tourAnchor(row.tourTarget)
            }
            if let note = section.note {
                Text(verbatim: note).font(.system(.footnote)).foregroundStyle(AresiumColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .accessibilityIdentifier("overlapNote")
            }
        }
    }

    /// Savings and own transfers (they count in no total, their amounts in a quieter ink), then foreign currency with
    /// each currency's sum in its own currency.
    @ViewBuilder private func notCounted(_ page: MonthCategories) -> some View {
        if !page.notCounted.isEmpty || page.foreignCurrency != nil {
            VStack(alignment: .leading, spacing: 0) {
                Text("Not counted").font(.system(.title2, weight: .bold)).tracking(-0.2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 4)
                ForEach(page.notCounted) { row in
                    SideRow(symbol: CategorySymbol.name(for: row.category.icon), color: row.category.color,
                            name: row.category.shownName, detail: row.caption(), amount: Money.total(row.amount),
                            quiet: true) {
                        open(store.notCountedRoute(row, month: page.key, side: .expenses))
                    }
                    .accessibilityIdentifier("notCounted-\(row.meaning)")
                }
                if let foreign = page.foreignCurrency {
                    let tile = ForeignCurrencyRow.tile(catalog: store.phone?.catalog)
                    SideRow(symbol: CategorySymbol.name(for: tile.icon), color: tile.color, name: tile.name,
                            detail: ForeignCurrencyRow.caption(),
                            amount: foreign.sums.map { $0.text() }.joined(separator: "\n"), quiet: true) {
                        open(store.foreignCurrencyRoute(month: page.key, side: .expenses))
                    }
                    .accessibilityIdentifier("notCounted-foreignCurrency")
                }
            }
            .padding(.top, 34).padding(.horizontal, 20)
        }
    }
}

/// How a month's page matches its bar's pieces to its rows: a tap on a piece makes its row stand out, a tap on a row
/// its piece. Only the categories with a piece of their own match, not those summed in the rest.
enum BarMatch {
    /// The rank of each category with a piece of its own in `bar` (the largest 0), by its name on the dashboard.
    static func ranks(_ bar: IncomeBar?) -> [String: Int] {
        var ranks: [String: Int] = [:]
        for segment in bar?.segments ?? [] {
            if case let .category(name) = segment.part, let rank = segment.rank { ranks[name] = rank }
        }
        return ranks
    }

    /// `row`'s piece of the bar and its rank, where its category has a piece of its own.
    static func piece(of row: MonthRoot.Row, ranks: [String: Int]) -> (part: IncomeBar.Part, rank: Int)? {
        guard case let .category(name) = row.id, let rank = ranks[name] else { return nil }
        return (.category(name), rank)
    }
}

/// Income | Expenses as two centred columns, each its name over its total where it has one (a month's page; History's
/// has names only); the chosen one's name in ink and its total in the small chrome, the other's in grey. A hairline
/// under both, and the chrome's tab line under the chosen one, which moves to the other when it is chosen (a fade with
/// Reduce Motion). Under each other at the accessibility sizes. `SwitchTabs` takes any two or more choices the same way.
typealias SideTabs = SwitchTabs<DashboardSide>

struct SwitchTabs<Value: Hashable & RawRepresentable>: View where Value.RawValue == String {
    /// One column: its side, its name and its total.
    struct Tab: Identifiable {
        let side: Value
        let title: String
        var amount: String? = nil
        var id: Value { side }

        init(side: Value, title: String, amount: String? = nil) {
            self.side = side
            self.title = title
            self.amount = amount
        }
    }

    let tabs: [Tab]
    let chosen: Value
    let namespace: Namespace.ID
    let reduceMotion: Bool
    /// The start of each column's identifier: "side" gives "side-income" and "side-expenses".
    var identifier = "side"
    /// What VoiceOver calls the whole switch (a picker's label); nil: the columns alone.
    var label: String? = nil
    let choose: (Value) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var valueSize: CGFloat = 25

    /// The tab line's length and thickness.
    private static var line: CGSize { CGSize(width: 88, height: 3) }

    @ViewBuilder var body: some View {
        if let label {
            columns.accessibilityElement(children: .contain).accessibilityLabel(Text(verbatim: label))
        } else {
            columns
        }
    }

    private var columns: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6))
            : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            ForEach(tabs) { tab in
                column(tab)
            }
        }
        .background(alignment: .bottom) {
            if !typeSize.isAccessibilitySize {
                Rectangle().fill(AresiumColor.sideTrack).frame(height: 0.5).accessibilityHidden(true)
            }
        }
    }

    private func column(_ tab: Tab) -> some View {
        let isChosen = tab.side == chosen
        return Button { choose(tab.side) } label: {
            VStack(spacing: 6) {
                // A name alone is the column's only word, so it is as large as a row's.
                Text(verbatim: tab.title)
                    .font(.system(tab.amount == nil ? .body : .footnote, weight: isChosen ? .semibold : .medium))
                    .foregroundStyle(isChosen ? AresiumColor.ink : AresiumColor.side)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let total = tab.amount { amount(total, chosen: isChosen) }
            }
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(alignment: .bottom) {
                if isChosen {
                    tabLine.offset(y: 1.25)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: tab.title))
        .accessibilityValue(Text(verbatim: tab.amount ?? ""))
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("\(identifier)-\(tab.side.rawValue)")
    }

    @ViewBuilder private func amount(_ amount: String, chosen: Bool) -> some View {
        let text = Text(verbatim: amount).font(.system(size: min(valueSize, 25 * 2), weight: .semibold))
            .monospacedDigit().tracking(-0.4)
            .contentTransition(reduceMotion ? .opacity : .numericText())
            .fixedSize()
        if chosen { text.chromeText(\.small) } else { text.foregroundStyle(AresiumColor.side) }
    }

    @ViewBuilder private var tabLine: some View {
        let line = TabLine(size: Self.line)
        if reduceMotion {
            line.transition(.opacity)
        } else {
            line.matchedGeometryEffect(id: "tabLine", in: namespace)
        }
    }
}

/// The chrome's tab line: a short rounded bar in the tab line's metal.
private struct TabLine: View {
    let size: CGSize
    @Environment(\.chrome) private var chrome

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AresiumRadius.line, style: .continuous)
        ZStack {
            ForEach(Array(chrome.tabLine.layers.enumerated()), id: \.offset) { _, layer in
                shape.fill(layer.style(in: size))
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }
}

/// A row of a month's page: the symbol in lines, the name (with a line under it where the row has one), the amount
/// with the share under it in grey, and a chevron; the whole row is the button. The amount goes under the name where
/// both do not fit side by side, as at the accessibility sizes. VoiceOver reads the name and the amount, then the
/// share or the line.
struct SideRow: View {
    let symbol: String
    var color: String? = nil
    let name: String
    var detail: String? = nil
    var amount: String? = nil
    var share: String? = nil
    /// An amount that counts in no total: in a quieter ink.
    var quiet = false
    var sortHint = false
    var action: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let action {
            // The row's own element replaces the button's, so it carries the button's action itself.
            described(Button(action: action) { row.contentShape(Rectangle()) }.buttonStyle(LookPressStyle()))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { action() }
        } else {
            described(row)
        }
    }

    private func described(_ content: some View) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: [name, amount?.replacingOccurrences(of: "\n", with: ", ")]
                .compactMap { $0 }.joined(separator: ", ")))
            .accessibilityValue(Text(verbatim: [share, detail].compactMap { $0 }.joined(separator: ", ")))
            .accessibilityHint(sortHint ? Text("Sort") : Text(verbatim: ""))
    }

    @ViewBuilder private var row: some View {
        if typeSize.isAccessibilitySize { stacked } else { sideBySide }
    }

    private var sideBySide: some View {
        HStack(spacing: 13) {
            LookSymbol(name: symbol, color: color, drawn: .row)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).font(.system(.callout, weight: sortHint ? .semibold : .regular))
                    .fixedSize(horizontal: false, vertical: true)
                    .wrapsBetweenWords()
                if let detail { detailText(detail) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            figures(alignment: .trailing).fixedSize()
            if action != nil { chevron }
        }
        .padding(.vertical, 7)
        .frame(minHeight: 54)
    }

    /// At the accessibility sizes the symbol stands over the name, so a long word has the row's width.
    private var stacked: some View {
        HStack(alignment: .top, spacing: 13) {
            if !typeSize.isAccessibilitySize { LookSymbol(name: symbol, color: color, drawn: .row) }
            VStack(alignment: .leading, spacing: 4) {
                if typeSize.isAccessibilitySize { LookSymbol(name: symbol, color: color, drawn: .row) }
                Text(verbatim: name).font(.system(.callout, weight: sortHint ? .semibold : .regular))
                    .fixedSize(horizontal: false, vertical: true)
                    .wrapsBetweenWords()
                if let detail { detailText(detail) }
                figures(alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if action != nil { chevron }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 54)
    }

    private func detailText(_ text: String) -> some View {
        Text(verbatim: text).font(.system(.footnote)).foregroundStyle(AresiumColor.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func figures(alignment: HorizontalAlignment) -> some View {
        if amount != nil || share != nil {
            VStack(alignment: alignment, spacing: 1) {
                if let amount {
                    Text(verbatim: amount).font(.system(.callout, weight: .medium)).monospacedDigit()
                        .multilineTextAlignment(alignment == .trailing ? .trailing : .leading)
                        .foregroundStyle(quiet ? AresiumColor.muted : AresiumColor.ink)
                }
                if let share {
                    Text(verbatim: share).font(.system(.caption)).monospacedDigit().foregroundStyle(AresiumColor.muted)
                }
            }
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").scaledFont(11, weight: .bold)
            .foregroundStyle(AresiumColor.rowChevron)
            .padding(.leading, 4)
            .accessibilityHidden(true)
    }
}

/// A quiet link on a line of its own at the page's margin: its words and a chevron ("All payments ›").
struct MoreLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(verbatim: title).font(.system(.body)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").scaledFont(13, weight: .semibold)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(AresiumColor.more)
            .padding(.horizontal, 20).frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isLink)
    }
}

/// The month's pages' words that have no other home (pure, so tests pin them).
enum MonthRootWording {
    /// The link to the month's payments by day.
    static func allPayments(language: AppLanguage = .current) -> String {
        language.string(LocalizedStringResource("All payments of the month", defaultValue: "All payments"))
    }

    /// The share column's head.
    static func share(language: AppLanguage = .current) -> String { language.string("Share") }

    /// The amount column's head.
    static func amount(language: AppLanguage = .current) -> String { language.string("Amount") }
}

extension SwitchTabs.Tab where Value == DashboardSide {
    init(_ card: MonthRoot.Card) { self.init(side: card.side, title: card.title, amount: card.amount) }
}
