import SwiftUI

/// History, the second tab's root under its large title: Expenses | Income, the chosen one on clear glass; the year's
/// period, its total and its average month (with the way to the fixed payments), the note on money paid back; the
/// chrome graph of the year's months, where a tap opens that month's page on the side; the categories notice; the year's
/// categories (or income sources) as a month's page lists them, each with its share of the year and the way to its
/// page on the year's last month, then Cash; the fixed payments' page at the end where the average line does not lead
/// to it. More than one year: the period's menu offers them. Every figure comes from `DashboardStore.historyPage`.
struct HistoryScreen: View {
    let store: DashboardStore
    /// History's place: the side and the year it shows, kept while another tab shows.
    @Binding var place: DashboardPlace
    let open: (DashboardRoute) -> Void
    let chooseCategories: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var chosenSide
    #if DEBUG
    @State private var launched = false
    #endif

    var body: some View {
        let page = store.historyPage(side: place.side, year: place.year)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LookStatus(store: store).padding(.horizontal, LookSpace.margin - 4)
                HistorySides(chosen: place.side, namespace: chosenSide) { side in
                    withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) { place.side = side }
                }
                .padding(.horizontal, 20).padding(.top, 10)
                if page.year != nil {
                    HistorySummary(page: page, reduceMotion: reduceMotion, chooseYear: chooseYear) {
                        open(.fixedCosts(page.side))
                    }
                    .padding(.horizontal, 20).padding(.top, 24)
                    if !page.graph.points.isEmpty {
                        // The graph has the year's months only: a tap opens that month's page on the side.
                        ChromeGraph(graph: page.graph, choose: { index in
                            if let key = store.monthKey(atChartIndex: index) {
                                open(.monthCategories(month: key, side: page.side))
                            }
                        }, identifier: "historyGraph")
                        .padding(.horizontal, 20).padding(.top, 22)
                    }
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
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, LookSpace.section)
        }
        .refreshable { await store.reload() }
        .scrollBounceBehavior(.always)
        .foregroundStyle(AresiumColor.ink)
        .background { AresiumWall() }
        .sensoryFeedback(.selection, trigger: place.side)
        .sensoryFeedback(.selection, trigger: place.year)
        #if DEBUG
        .task {
            // Screenshots, once per launch: `-historyYear <YYYY>` shows that year, `-historySide income` the income side.
            guard !launched else { return }
            launched = true
            if let year = LaunchArguments.value("-historyYear").flatMap(Int.init) { place.year = year }
            if LaunchArguments.value("-historySide") == "income" { place.side = .income }
        }
        #endif
    }

    private func chooseYear(_ year: Int) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) { place.year = year }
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
                        share: row.share) { open(row.route) }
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

/// Expenses | Income as one control: two halves in a hairline capsule, the chosen one on a clear glass capsule that
/// moves to the other when it is chosen (a fade with Reduce Motion); the chosen name in ink, the other in grey. Under
/// each other at the accessibility sizes.
private struct HistorySides: View {
    let chosen: DashboardSide
    let namespace: Namespace.ID
    let choose: (DashboardSide) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let sides: [DashboardSide] = [.expenses, .income]

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(Self.sides, id: \.self) { side in
                half(side)
            }
        }
        .padding(2)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(AresiumColor.segmentEdge, lineWidth: 0.5)
        }
        .accessibilityElement(children: .contain)
    }

    private func half(_ side: DashboardSide) -> some View {
        let isChosen = side == chosen
        let title = side == .income ? String(localized: "Income") : String(localized: "Expenses")
        return Button { choose(side) } label: {
            Text(verbatim: title).font(.system(.subheadline, weight: isChosen ? .semibold : .medium))
                .foregroundStyle(isChosen ? AresiumColor.ink : AresiumColor.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .wrapsBetweenWords()
                .padding(.horizontal, 12).padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 44)      // the tap height, at every text size
                .background {
                    if isChosen { glass }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("historySide-\(side.rawValue)")
    }

    @ViewBuilder private var glass: some View {
        let capsule = Capsule().fill(.clear).glassEffect(.clear, in: Capsule())
        if reduceMotion {
            capsule.transition(.opacity)
        } else {
            capsule.matchedGeometryEffect(id: "chosenSide", in: namespace)
        }
    }
}

/// The year's period, its total in the big chrome with what it counts after it, the average month with the way to the
/// fixed payments, and the paid-back note.
private struct HistorySummary: View {
    let page: HistoryPage
    let reduceMotion: Bool
    let chooseYear: @MainActor (Int) -> Void
    let openFixedCosts: () -> Void
    @Environment(\.windowLook) private var look
    /// The fixed part's chevron, growing with its words.
    @ScaledMetric(relativeTo: .subheadline) private var chevron: CGFloat = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            period
            if let total = page.total { totalLine(total) }
            averageLine
            if let payback = page.payback {
                Text(verbatim: payback).font(.system(.caption)).foregroundStyle(AresiumColor.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .wrapsBetweenWords()
                    .accessibilityIdentifier("paybackNote")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "April to December 2026"; with more than one year, the way to the others: a chevron after it and the years in its
    /// menu.
    @ViewBuilder private var period: some View {
        let words = Text(verbatim: page.period).font(.system(.subheadline, weight: .medium))
            .foregroundStyle(AresiumColor.muted)
            .fixedSize(horizontal: false, vertical: true)
            .wrapsBetweenWords()
        if page.years.count > 1, let shown = page.year {
            Menu {
                Picker(selection: Binding(get: { shown }, set: chooseYear)) {
                    ForEach(page.years, id: \.self) { year in Text(verbatim: String(year)).tag(year) }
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

    /// "€13,723 spent": one element for VoiceOver, the period and the total.
    private func totalLine(_ total: String) -> some View {
        ChromeTotal(amount: total, caption: page.caption, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: page.period))
            .accessibilityValue(Text(verbatim: "\(total) \(page.caption)"))
            .accessibilityIdentifier("historyTotal")
    }

    /// "Avg. €1,565 a month · €946 fixed ›": the amount in ink; the fixed part leads to its page.
    @ViewBuilder private var averageLine: some View {
        let average = page.average.map { line in
            Text(emphasised(line, figure: page.averageAmount ?? ""))
                .accessibilityLabel(Text(verbatim: page.averageSpoken ?? line))
                .accessibilityIdentifier("historyAverage")
        }
        let fixed = page.fixed.map { words in
            Button(action: openFixedCosts) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: words).foregroundStyle(AresiumColor.muted)
                    Image(systemName: "chevron.right").font(.system(size: chevron, weight: .bold))
                        .foregroundStyle(AresiumColor.chevron)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: page.fixedSpoken ?? words))
            .accessibilityAddTraits([.isButton, .isLink])
            .accessibilityIdentifier("fixedCostsLine")
        }
        Group {
            if let average, let fixed {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        average.fixedSize()
                        Text(verbatim: " · ").foregroundStyle(AresiumColor.muted).accessibilityHidden(true).fixedSize()
                        fixed.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        average.fixedSize(horizontal: false, vertical: true).wrapsBetweenWords()
                        fixed
                    }
                }
                // The link keeps its 44 pt tap height without spacing the lines apart.
                .padding(.vertical, -12)
            } else if let average {
                average.fixedSize(horizontal: false, vertical: true).wrapsBetweenWords()
            }
        }
        .font(.system(.subheadline))
        .padding(.top, 2)
    }

    /// `text` in the line's grey with `figure` in it in ink.
    private func emphasised(_ text: String, figure: String) -> AttributedString {
        var line = AttributedString(text)
        line.foregroundColor = AresiumColor.muted.color(look)
        if !figure.isEmpty, let range = line.range(of: figure) {
            line[range].foregroundColor = AresiumColor.ink.color(look)
            line[range].font = .system(.subheadline, weight: .medium).monospacedDigit()
        }
        return line
    }
}
