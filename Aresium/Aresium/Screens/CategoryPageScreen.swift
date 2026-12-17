import SwiftUI

/// A category's page (`DashboardStore.categoryPage`): its steel symbol and name at the top with what it counts under
/// them; the chosen month's money in it as a smaller chrome number with the month's name; the category's average month
/// and the link to that month's payments; the chrome graph over the months with the chosen one marked; and the months to
/// choose from. Choosing a month (in the list or on the graph) changes the page in place.
struct CategoryPageScreen: View {
    let route: DashboardRoute
    let store: DashboardStore
    let open: (DashboardRoute) -> Void
    let back: () -> Void
    /// The month the page shows; nil: the store's choice (`categoryPage`).
    @State private var month: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var chosenMonth
    /// The payments link's chevron, growing with its words.
    @ScaledMetric(relativeTo: .subheadline) private var chevron: CGFloat = 10
    /// The height of a line of the average and the payments link.
    @ScaledMetric(relativeTo: .subheadline) private var linkLine: CGFloat = 20

    init(route: DashboardRoute, store: DashboardStore, open: @escaping (DashboardRoute) -> Void,
         back: @escaping () -> Void) {
        self.route = route
        self.store = store
        self.open = open
        self.back = back
        _month = State(initialValue: route.month)
    }

    var body: some View {
        if let page = store.categoryPage(route.category, side: route.side, month: month) {
            ChromePage(title: page.title, subtitle: page.subtitle, symbol: page.symbol, store: store, back: back) {
                content(page)
            }
        } else {
            ChromePage(title: CategoryName.shown(route.category), store: store, back: back) {
                Text("This category is no longer available.").font(.system(.body)).foregroundStyle(AresiumColor.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20).padding(.top, 40)
            }
        }
    }

    private func content(_ page: CategoryPage) -> some View {
        VStack(spacing: 0) {
            CategoryFigure(page: page, reduceMotion: reduceMotion).padding(.top, 16)
            // The link keeps its 44 pt tap height without spacing the lines apart: the room it adds round its words
            // overlaps what is above and under it.
            let room = max(0, (44 - linkLine) / 2)
            figuresLine(page).padding(.top, 4 - room).padding(.bottom, 2 - room).padding(.horizontal, 20)
            if let payback = page.payback {
                Text(verbatim: payback).font(.system(.caption)).foregroundStyle(AresiumColor.dim)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20).padding(.top, 4)
                    .accessibilityIdentifier("paybackNote")
            }
            if !page.graph.points.isEmpty {
                ChromeGraph(graph: page.graph) { index in
                    if let key = store.monthKey(atChartIndex: index), page.months.contains(where: { $0.key == key }) {
                        choose(key)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 18)
            }
            if !page.months.isEmpty {
                Text("Months").font(.system(.title2, weight: .bold)).tracking(-0.2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 36).padding(.top, 34).padding(.bottom, 8)
                MonthList(months: page.months, chosen: page.month, namespace: chosenMonth) { choose($0) }
                    .padding(.top, 6).padding(.horizontal, 20)
            }
        }
    }

    /// "Avg. €369 a month · 9 payments ›": the average where there is one, and the link to the month's payments where
    /// it has any; under each other where they do not fit on one line.
    @ViewBuilder private func figuresLine(_ page: CategoryPage) -> some View {
        let link = page.paymentsRoute.map { route in
            Button { open(route) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: CategoryPage.paymentsLink(page.payments))
                    Image(systemName: "chevron.right").font(.system(size: chevron, weight: .bold)).accessibilityHidden(true)
                }
                .foregroundStyle(AresiumColor.link)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: CategoryPage.paymentsLink(page.payments)))
            .accessibilityAddTraits([.isButton, .isLink])
            .accessibilityIdentifier("paymentsLink")
            .tourAnchor(.paymentsLink)
        }
        let average = page.average.map { average in
            Text(verbatim: average).foregroundStyle(AresiumColor.muted).accessibilityIdentifier("categoryAverage")
        }
        Group {
            if let average, let link {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        average.fixedSize()
                        Text(verbatim: " · ").foregroundStyle(AresiumColor.muted).accessibilityHidden(true).fixedSize()
                        link.fixedSize()
                    }
                    VStack(spacing: 0) {
                        average.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 44)
                        link
                    }
                }
            } else if let average {
                average.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
            } else if let link {
                link
            }
        }
        .font(.system(.subheadline))
    }

    private func choose(_ key: String) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) { month = key }
    }
}

/// The chosen month's money in the category as a smaller chrome number, without a sign, and the month's name under it.
/// A long amount at a large text size steps down to smaller sizes rather than leaving the screen.
private struct CategoryFigure: View {
    let page: CategoryPage
    let reduceMotion: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    var body: some View {
        VStack(spacing: 12) {
            if let amount = page.amount {
                ViewThatFits(in: .horizontal) {
                    ForEach([1.0, 0.8, 0.62, 0.48], id: \.self) { step in
                        ChromeFigure(hero: MonthRoot.Hero(amount), size: 60 * min(scale, 1.3) * step,
                                     reduceMotion: reduceMotion)
                    }
                }
                .padding(.horizontal, 20)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: page.monthName))
                .accessibilityValue(Text(verbatim: amount))
                .accessibilityIdentifier("categoryAmount")
            }
            if !page.monthName.isEmpty {
                Text(verbatim: page.monthName).font(.system(.body, weight: .medium)).foregroundStyle(AresiumColor.label)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20)
                    .accessibilityHidden(page.amount != nil)
                    .accessibilityIdentifier("categoryMonth")
            }
        }
    }
}
