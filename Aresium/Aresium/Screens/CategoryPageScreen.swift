import SwiftUI

/// A category's page (`DashboardStore.categoryPage`): its steel symbol and name at the top with what it counts under
/// them; the chosen month's money in it (from History: its money over History's period; from a month's payments: its
/// money over every month) as a smaller chrome number with one line, the month's or the period's name; the chrome graph
/// over the months with the chosen one marked; under it the category's average month and the link to that month's
/// payments; and the months to choose from. Choosing a month (in the list or on the graph) changes the page in place;
/// over every month it opens that month's payments instead (`DashboardStore.categoryMonthTap`).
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

    init(route: DashboardRoute, store: DashboardStore, open: @escaping (DashboardRoute) -> Void,
         back: @escaping () -> Void) {
        self.route = route
        self.store = store
        self.open = open
        self.back = back
        // From History the page counts History's period until a month is chosen on it.
        _month = State(initialValue: route.period == nil ? route.month : nil)
    }

    var body: some View {
        if let page = store.categoryPage(route.category, side: route.side, month: month, period: route.period,
                                         allMonths: route.fromMonth != nil) {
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

    /// The money and its one line, then the graph; under it, as History has them, the average and the month's payments,
    /// then what was paid back; then the months.
    private func content(_ page: CategoryPage) -> some View {
        VStack(spacing: 0) {
            CategoryFigure(page: page, reduceMotion: reduceMotion).padding(.top, 16)
            if !page.graph.points.isEmpty {
                ChromeGraph(graph: page.graph) { index in
                    if let key = store.monthKey(atChartIndex: index) { tap(key, on: page) }
                }
                .padding(.horizontal, 20).padding(.top, 22)
            }
            figuresLine(page)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 6)
            if let payback = page.payback {
                Text(verbatim: payback).font(.system(.footnote)).foregroundStyle(AresiumColor.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.top, 2)
                    .accessibilityIdentifier("paybackNote")
            }
            if !page.months.isEmpty {
                Text("Months").font(.system(.title2, weight: .bold)).tracking(-0.2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 36).padding(.top, 34).padding(.bottom, 8)
                MonthList(months: page.months, chosen: page.month, namespace: chosenMonth) { tap($0, on: page) }
                    .padding(.top, 6).padding(.horizontal, 20)
            }
        }
    }

    /// "Ø €369" and "9 payments ›": the average where there is one, and the link to the month's payments where
    /// it has any; under each other where they do not fit on one line.
    @ViewBuilder private func figuresLine(_ page: CategoryPage) -> some View {
        let link = page.paymentsRoute.map { payments in
            Button { open(payments) } label: {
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
            Text(verbatim: average).foregroundStyle(AresiumColor.muted)
                .accessibilityLabel(Text(verbatim: page.averageSpoken ?? average))
                .accessibilityIdentifier("categoryAverage")
        }
        Group {
            if let average, let link {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        average.fixedSize()
                        link.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        average.fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 44)
                        link
                    }
                }
            } else if let average {
                average.fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
            } else if let link {
                link
            }
        }
        .font(.system(.subheadline))
    }

    /// A month's row or graph point: chosen in place; over every month, that month's payments (the month the page was
    /// opened from goes back to its list underneath).
    private func tap(_ key: String, on page: CategoryPage) {
        switch store.categoryMonthTap(page, month: key, from: route.fromMonth) {
        case let .choose(key):
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) { month = key }
        case let .open(payments): open(payments)
        case .back: back()
        case nil: break
        }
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
