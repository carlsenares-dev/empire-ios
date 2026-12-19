import SwiftUI

/// History, the second tab's root under its large title: Expenses | Income as a month's page has them; the period (a
/// year, or every year) and its total alone; the average month and the fixed payments as one quiet pair under the graph. Then the chrome graph of the period's months, where a tap opens that
/// month's page on the side; the categories notice; the period's categories (or income sources) as a month's page lists
/// them, each with its share of the period and the way to its page on the period's last month, then Cash; the fixed
/// payments' page at the end where nothing above leads to it; the note on money paid back as a footnote. More than one
/// year: the period's menu offers each year and every year. Every figure comes from `DashboardStore.historyPage`.
struct HistoryScreen: View {
    let store: DashboardStore
    /// History's place: the side and the period it shows, kept while another tab shows.
    @Binding var place: DashboardPlace
    let open: (DashboardRoute) -> Void
    let chooseCategories: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var chosenSide
    #if DEBUG
    @State private var launched = false
    #endif

    var body: some View {
        let page = store.historyPage(side: place.side, period: place.historyPeriod)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LookStatus(store: store).padding(.horizontal, LookSpace.margin - 4)
                SideTabs(tabs: Self.sides, chosen: place.side, namespace: chosenSide, reduceMotion: reduceMotion,
                         identifier: "historySide") { side in
                    withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) { place.side = side }
                }
                .padding(.horizontal, 20).padding(.top, 10)
                if page.shown != nil {
                    HistorySummary(page: page, reduceMotion: reduceMotion,
                                   choose: choosePeriod)
                        .padding(.horizontal, 20).padding(.top, 24)
                    if !page.graph.points.isEmpty {
                        // The graph has the period's months only: a tap opens that month's page on the side.
                        ChromeGraph(graph: page.graph, choose: { index in
                            if let key = store.monthKey(atChartIndex: index) {
                                open(.monthCategories(month: key, side: page.side))
                            }
                        }, identifier: "historyGraph")
                        .padding(.horizontal, 20).padding(.top, 22)
                    }
                    HistoryFigures(page: page) { open(.fixedCosts(page.side)) }
                        .padding(.horizontal, 20).padding(.top, 6)
                }
                if store.waitsForCategories {
                    NoticeRow(notice: .chooseCategories, act: chooseCategories)
                        .padding(.horizontal, 20).padding(.top, 8)
                }
                section(page.section).padding(.horizontal, 20).padding(.top, 6)
                if page.fixedCostsLink {
                    MoreLink(title: FixedCostWords.title(page.side)) { open(.fixedCosts(page.side)) }
                        .accessibilityIdentifier("fixedCostsLink")
                        .padding(.top, 12)
                }
                if let payback = page.payback {
                    Text(verbatim: payback).font(.system(.footnote)).foregroundStyle(AresiumColor.dim)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 20).padding(.top, 14)
                        .accessibilityIdentifier("paybackNote")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, LookSpace.section)
        }
        .refreshable { await store.reload() }
        .scrollBounceBehavior(.always)
        .foregroundStyle(AresiumColor.ink)
        .background { AresiumWall() }
        .sensoryFeedback(.selection, trigger: place.side)
        .sensoryFeedback(.selection, trigger: place.historyPeriod)
        #if DEBUG
        .task {
            // Screenshots, once per launch: `-historyYear <YYYY>|all` shows that year or every year, `-historySide
            // income` the income side.
            guard !launched else { return }
            launched = true
            let year = LaunchArguments.value("-historyYear")
            if year == "all" { place.allYears = true } else if let year = year.flatMap(Int.init) { place.year = year }
            if LaunchArguments.value("-historySide") == "income" { place.side = .income }
        }
        #endif
    }

    private func choosePeriod(_ period: HistoryPeriod) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) {
            switch period {
            case let .year(year):
                place.year = year
                place.allYears = false
            case .all:
                place.allYears = true
            }
        }
    }

    /// Expenses | Income, as a month's page switches between its sides (without totals: the year's is under them).
    private static var sides: [SideTabs.Tab] {
        [.init(side: .expenses, title: DashboardSide.expenses.title), .init(side: .income, title: DashboardSide.income.title)]
    }

    @ViewBuilder private func section(_ section: MonthRoot.Section) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let empty = section.empty, store.dashboard != nil {
                Text(verbatim: empty).font(.system(.callout)).foregroundStyle(AresiumColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
            }
            ForEach(section.rows) { row in
                SideRow(symbol: row.symbol, color: row.color, name: row.name, detail: row.detail, amount: row.amount,
                        share: row.share, asks: row.kind == .notSorted ? String(localized: "Sort") : nil) { open(row.route) }
                    .accessibilityIdentifier("history-\(row.identifier)")
            }
            if let note = section.note {
                Text(verbatim: note).font(.system(.footnote)).foregroundStyle(AresiumColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .accessibilityIdentifier("overlapNote")
            }
        }
    }
}

/// The period (its menu offers each year and every year where there is more than one year) and its total in the big
/// chrome.
private struct HistorySummary: View {
    let page: HistoryPage
    let reduceMotion: Bool
    let choose: @MainActor (HistoryPeriod) -> Void
    /// The period's chevron, growing with its words.
    @ScaledMetric(relativeTo: .subheadline) private var chevron: CGFloat = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            period
            if let total = page.total { totalLine(total) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "2026"; with more than one year, the way to the others and to every year: a chevron after it and the periods in
    /// its menu.
    @ViewBuilder private var period: some View {
        let words = Text(verbatim: page.period).font(.system(.subheadline, weight: .medium))
            .foregroundStyle(AresiumColor.muted)
            .fixedSize(horizontal: false, vertical: true)
            .wrapsBetweenWords()
        if page.periods.count > 1, let shown = page.shown {
            Menu {
                Picker(selection: Binding(get: { shown }, set: choose)) {
                    ForEach(page.periods, id: \.self) { period in
                        Text(verbatim: HistoryPage.period(period)).tag(period)
                    }
                } label: {
                    Text("Year")
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    words
                    Image(systemName: "chevron.down").font(.system(size: chevron, weight: .bold))
                        .foregroundStyle(AresiumColor.chevron)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // The menu keeps its 44 pt tap height without spacing the lines apart.
            .padding(.vertical, -13)
            .accessibilityLabel(Text("Year"))
            .accessibilityValue(Text(verbatim: page.period))
            .accessibilityIdentifier("historyYear")
        } else {
            words.accessibilityIdentifier("historyPeriod")
        }
    }

    /// The total alone in the big chrome (the side's tab above says what it counts); one element for VoiceOver, the
    /// period, the total and what it counts.
    private func totalLine(_ total: String) -> some View {
        ChromeTotal(amount: total, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: page.period))
            .accessibilityValue(Text(verbatim: "\(total) \(page.caption)"))
            .accessibilityIdentifier("historyTotal")
    }
}

/// The figures under the graph: the average month and the fixed payments as one quiet pair, "Ø €1,605" and "Fixed €186 ›"
/// (VoiceOver says the average per month). Nothing where there is neither.
private struct HistoryFigures: View {
    let page: HistoryPage
    let openFixedCosts: () -> Void
    /// The chevrons, growing with their words.
    @ScaledMetric(relativeTo: .subheadline) private var chevron: CGFloat = 10

    var body: some View {
        Group {
            if page.averageAmount != nil || page.fixedAmount != nil {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 24) { average; fixedShort }
                    VStack(alignment: .leading, spacing: 0) { average; fixedShort }
                }
            }
        }
        .font(.system(.subheadline))
    }

    /// "Ø €1,605": the sign in grey, the amount in ink.
    @ViewBuilder private var average: some View {
        if let amount = page.averageAmount {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: "Ø").foregroundStyle(AresiumColor.muted)
                Text(verbatim: amount).fontWeight(.medium).monospacedDigit().foregroundStyle(AresiumColor.ink)
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: page.averageSpoken ?? amount))
            .accessibilityIdentifier("historyAverage")
        }
    }

    /// "Fixed €186 ›" (on the income side "Regular"), the way to the fixed payments' page.
    @ViewBuilder private var fixedShort: some View {
        if let amount = page.fixedAmount {
            fixedLink {
                (page.side == .income ? Text("Regular") : Text("Fixed")).foregroundStyle(AresiumColor.muted)
                Text(verbatim: amount).fontWeight(.medium).monospacedDigit().foregroundStyle(AresiumColor.ink)
            }
        }
    }

    private func fixedLink<Words: View>(@ViewBuilder _ words: () -> Words) -> some View {
        Button(action: openFixedCosts) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                words()
                Image(systemName: "chevron.right").font(.system(size: chevron, weight: .bold))
                    .foregroundStyle(AresiumColor.chevron)
                    .accessibilityHidden(true)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: page.fixedSpoken ?? page.fixed ?? ""))
        .accessibilityAddTraits([.isButton, .isLink])
        .accessibilityIdentifier("fixedCostsLine")
    }
}
