import SwiftUI

/// The Overview's quiet line under a side's total, in the total's column: the average of the finished months, then what
/// of it is fixed (or regular), which opens the fixed costs page. One line while it fits; otherwise the fixed part takes
/// a second line of its own (never a smaller font). The fixed part takes taps over 44 pt and is a button for VoiceOver.
struct AverageLineView: View {
    let line: AverageLine
    let palette: Palette
    let open: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                average
                if line.fixed != nil {
                    Text(verbatim: ", ").font(Font.system(.footnote)).foregroundStyle(AresiumColor.ink2)
                        .accessibilityHidden(true)
                    fixed
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                average
                fixed
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var average: some View {
        Text(verbatim: line.average).font(Font.system(.footnote)).foregroundStyle(AresiumColor.ink2)
            .accessibilityLabel(Text(verbatim: line.averageSpoken))
    }

    @ViewBuilder private var fixed: some View {
        if let words = line.fixed {
            Button(action: open) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(verbatim: words).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink)
                    Image(systemName: "chevron.right").scaledFont(9, weight: .semibold)
                        .foregroundStyle(AresiumColor.muted)
                }
                .minimumTapArea()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: line.fixedSpoken ?? words))
            .accessibilityIdentifier("fixedCostsLine")
        }
    }
}

struct FixedCostsScreen: View {
    let side: DashboardSide
    let store: DashboardStore
    let palette: Palette
    let band: AresiumBand
    /// The rows' long press (`DashboardStack.shortcuts`).
    var shortcuts = true
    let pick: (DashboardRoute) -> Void
    @State private var undo: UndoOffer?
    /// A change on its way (the save and the rebuild): a second long press waits.
    @State private var changing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if DEBUG
    @State private var launchActionsDone = false
    #endif

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    content
                }
                .refreshable { await store.reload() }.scrollBounceBehavior(.always)
                #if DEBUG
                .task { await debugLaunch(proxy) }
                #endif
            }
        }
        .undoBar($undo, accent: nil)
        .onChange(of: store.phone?.importEdit) { undo = nil }
    }

    @ViewBuilder private var content: some View {
        if let page = store.fixedCostPage(side: side) {
            if page.isEmpty {
                LookText(FixedCostWords.empty(side), .note, ink: AresiumColor.muted)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity).padding(.horizontal, 30).padding(.vertical, 40)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    total(page).padding(.horizontal, LookSpace.margin).padding(.top, 6).padding(.bottom, 8)
                    LazyVStack(alignment: .leading, spacing: 0) {
                        rows(page.running)
                        section(FixedCostWords.endedHeading(), page.ended)
                        section(FixedCostWords.takenOutHeading(), page.takenOut)
                    }
                    .padding(.horizontal, LookSpace.margin).padding(.top, 8)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: store.revision)
                    LookText(FixedCostWords.howFound(), .note, ink: AresiumColor.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, LookSpace.margin).padding(.top, 18)
                }
            }
        }
    }

    /// The page's total as the other pages' (`ChromeTotal`): the monthly total with "a month" after it, and under it
    /// what it makes a year. The page's name says the side. VoiceOver reads it as one.
    private func total(_ page: FixedCostPage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ChromeTotal(amount: page.total, caption: FixedCostWords.perMonth(), reduceMotion: reduceMotion)
            LookText(page.year, .note, ink: AresiumColor.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func section(_ heading: String, _ rows: [FixedCostPage.Row]) -> some View {
        if !rows.isEmpty {
            LookSectionHead(heading).padding(.top, 28).padding(.bottom, 4)
            self.rows(rows)
        }
    }

    private func rows(_ rows: [FixedCostPage.Row]) -> some View {
        ForEach(rows) { row in
            Button { open(row) } label: {
                FixedCostRow(row: row, side: side, palette: palette)
                    // The lifted row in Apple's context menu: the row with rounded corners, as a payment's.
                    .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous))
            }
            .buttonStyle(LookPressStyle())
            .contextMenu {
                if shortcuts {
                    Button(FixedCostWords.change(row.change, side: side),
                           systemImage: row.change == .takeOut ? "minus.circle" : "plus.circle") { change(row) }
                }
            }
            .accessibilityLabel(Text(verbatim: row.spoken))
            .accessibilityAction(named: Text(verbatim: FixedCostWords.change(row.change, side: side))) { change(row) }
            .transition(.opacity)
        }
    }

    /// A row's tap: the name's page of its newest payment, as "All with this name" opens it.
    private func open(_ row: FixedCostPage.Row) {
        let newest = row.entry.newest
        if let route = store.nameRoute(for: newest) {
            pick(route)
        } else if let key = newest.nameKey {
            pick(DashboardRoute(name: PaymentNameRoute(key: key, title: newest.place)))
        }
    }

    /// The long press: taken out (or counted again) at once, one save and one rebuild; the undo bar says it with Undo.
    private func change(_ row: FixedCostPage.Row) {
        guard !changing else { return }
        changing = true
        Task {
            defer { changing = false }
            do {
                let batch = try await store.setNotFixed(row.entry, row.change == .takeOut)
                undo = UndoOffer(message: FixedCostWords.done(row.change, name: row.name, side: side)) {
                    do {
                        let outcome = try await batch.perform()
                        if outcome == .unavailable { undo = UndoOffer(message: outcome.message) }
                    } catch {
                        if let message = error.ledgerFailureMessage { undo = UndoOffer(message: message) }
                    }
                }
            } catch is BatchChangeError {
                undo = UndoOffer(message: FixedCostWords.changedMeanwhile())
            } catch {
                if let message = error.ledgerFailureMessage { undo = UndoOffer(message: message) }
            }
        }
    }

    #if DEBUG
    /// Screenshots (with `-samplePhone -openFixedCosts expenses|income`): `-fixedCostOut <text>` takes the first running
    /// or ended entry whose name contains the text out, as its long press does (the undo bar shows it); `-scrollToEnd`
    /// shows the page's end (Ended, Not counted, the line on how they are found).
    private func debugLaunch(_ proxy: ScrollViewProxy) async {
        guard !launchActionsDone else { return }
        launchActionsDone = true
        for _ in 0..<80 where store.fixedCosts(side: side) == nil { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .milliseconds(600))
        if LaunchArguments.current.contains("-scrollToEnd") { proxy.scrollToWordmark() }
        guard let text = LaunchArguments.value("-fixedCostOut"), let page = store.fixedCostPage(side: side) else { return }
        if let row = (page.running + page.ended).first(where: { $0.name.localizedCaseInsensitiveContains(text) }) {
            change(row)
        }
    }
    #endif
}

/// One fixed cost as the payment lists draw a row (`LookPaymentLabel`): the category's bare symbol, the name with the
/// quiet line under it (how often and the next day due, or the last once ended, and for one that is not monthly its
/// share a month, on one line where it fits, else on a second) and the amount in ink. Ended and taken-out rows are
/// quieter: the symbol faded, the name in the second ink, the amount in the muted one.
private struct FixedCostRow: View {
    let row: FixedCostPage.Row
    let side: DashboardSide
    let palette: Palette
    @Environment(\.dynamicTypeSize) private var typeSize
    /// How far the symbol's 28 pt box stands above the name's line, so their centres meet.
    @ScaledMetric(relativeTo: .body) private var symbolLift: CGFloat = 3

    var body: some View {
        let symbol = LookSymbol(name: CategorySymbol.name(for: row.entry.category.icon), color: row.entry.category.color)
            .opacity(row.quiet ? 0.5 : 1)
        // The amount on the name's line (`RowColumns`), so the quiet line under it has the row's whole width. The symbol
        // centred on the name's line.
        HStack(alignment: .top, spacing: 12) {
            symbol.alignmentGuide(.top) { $0[.top] + symbolLift }
            VStack(alignment: .leading, spacing: 2) {
                RowColumns(alignment: .firstTextBaseline, spacing: 8) {
                    LookName(row.name, .body, ink: row.quiet ? AresiumColor.ink2 : AresiumColor.ink)
                        .lineLimit(typeSize.lines(1))
                } amount: {
                    amount.fixedSize()
                }
                ViewThatFits(in: .horizontal) {
                    Text(verbatim: row.oneLine).lineLimit(1)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: row.line).lineLimit(typeSize.lines(1))
                        if let share = row.share { Text(verbatim: share).lineLimit(typeSize.lines(1)) }
                    }
                }
                .aresiumType(.note).foregroundStyle(AresiumColor.ink2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, typeSize.isAccessibilitySize ? 12 : 8)
        .frame(minHeight: LookSpace.row)
        .contentShape(Rectangle())
    }

    private var amount: some View {
        LookText(row.amount, .bodyStrong, ink: row.quiet ? AresiumColor.muted : AresiumColor.ink).monospacedDigit()
    }
}
