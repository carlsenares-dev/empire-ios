import SwiftUI

struct NameScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let route: PaymentNameRoute
    let store: DashboardStore
    let palette: Palette
    let band: AresiumBand
    /// The graph above the months, drawn as a category's page draws it (`DashboardLayout.showsMonthsGraph`).
    var showsGraph = true
    /// The rows' long press (`DashboardStack.shortcuts`): the payments under "Not counted".
    var shortcuts = true
    let pick: (DashboardRoute) -> Void
    @State private var opened: Transaction?
    @State private var menu = PaymentRowMenu()

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                if let page = store.namePage(route.key) {
                    content(page)
                } else if store.dashboard != nil {
                    EmptyMessage(text: String(localized: "No payments with this name any more."), palette: palette)
                }
            }
            .refreshable { await store.reload() }.scrollBounceBehavior(.always)
        }
        .paymentListSheets(menu, store: store, palette: palette, selection: $opened, namePage: route.key, pick: pick)
    }

    private func content(_ page: NamePage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            totals(page).padding(.horizontal, Spacing.wall).padding(.top, 6).padding(.bottom, 12)
            if store.offersSums {
                NameSumSwitch(key: route.key, sums: store.sums, palette: palette)
                    .padding(.horizontal, Spacing.card).padding(.top, 2).padding(.bottom, 8)
            }
            if showsGraph && page.count > 0 {
                SeriesChart(points: page.chart, color: page.inOneCategory ? palette.categoryLine(page.category.color) : palette.accent,
                            palette: palette, xTitle: String(localized: "Month"),
                            onPick: { index in
                                guard let months = store.dashboard?.months, months.indices.contains(index) else { return }
                                open(months[index].key, page: page)
                            }, showsXTitle: false)
                .frame(height: SeriesChart.dashboardHeight)
            }
            // Newest first and without the repeated tile, as a category's months, on one card.
            if !page.months.isEmpty {
                LookSectionHead(String(localized: "Months")).padding(.horizontal, LookSpace.margin)
                    .padding(.top, 14).padding(.bottom, Spacing.tight)
                VStack(spacing: 0) {
                    ForEach(Array(page.months.reversed().enumerated()), id: \.element.id) { offset, row in
                        if offset > 0 { CardDivider(palette: palette) }
                        Button { open(row.month.key, page: page) } label: {
                            ValueRow(title: row.month.title(), category: nil, total: row.total, palette: palette,
                                     amount: otherSide(row, page: page), quiet: row.month.partial)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, LookSpace.margin - Spacing.inner)
            }
            LazyVStack(spacing: 0) {
                if !page.notCounted.isEmpty {
                    NotCountedHeading(palette: palette).padding(.top, 18).padding(.bottom, 2)
                    ForEach(page.notCounted) { payment in
                        PaymentRow(transaction: payment.transaction, store: store, menu: menu, shortcuts: shortcuts,
                                   namePage: route.key) {
                            opened = $0
                        } label: {
                            NotCountedPaymentLabel(payment: payment, palette: palette)
                        }
                    }
                }
            }
            .padding(.horizontal, LookSpace.margin)
        }
    }

    /// The count and the time span over the money out (and in, when there is any), as the start screen's heading.
    private func totals(_ page: NamePage) -> some View {
        let both = page.moneyOut > 0 && page.moneyIn > 0
        return VStack(alignment: .leading, spacing: 4) {
            LookText(NameWording.pageLine(count: page.count > 0 ? page.count : page.notCounted.count,
                                                 range: page.range), .note, ink: AresiumColor.ink2)
            if page.count == 0 {
                EmptyView()
            } else if page.moneyOut > 0 || (page.moneyIn == 0 && page.spends) {
                amount(String(localized: "Spent"), page.moneyOut, size: 21)
            }
            if page.count > 0, page.moneyIn > 0 || (page.moneyOut == 0 && !page.spends) {
                amount(String(localized: "Received"), page.moneyIn, size: both ? 17 : 21)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func amount(_ title: String, _ value: Double, size: CGFloat) -> some View {
        ChromeTotal(amount: Money.precise(value), caption: title, reduceMotion: reduceMotion)
    }

    /// A month with only money the other way (a refund of a name that spends): its row writes that money, signed and
    /// coloured as its payment's row, where the empty bar would say nothing.
    private func otherSide(_ row: NamePage.MonthAmount, page: NamePage) -> Text? {
        guard row.total == 0, row.other > 0 else { return nil }
        return Text(verbatim: NameWording.otherSide(row.other, spends: page.spends))
            .foregroundStyle(palette.ink)
    }

    /// A month's row or graph point: that month's payments of the name, on a page of their own (a month without any
    /// has no row, and its point opens nothing).
    private func open(_ month: String, page: NamePage) {
        guard page.month(month) != nil else { return }
        pick(DashboardRoute(name: route, month: month))
    }
}

struct NameMonthScreen: View {
    let route: PaymentNameRoute
    /// `YYYY-MM`.
    let month: String
    let store: DashboardStore
    let palette: Palette
    let band: AresiumBand
    /// The rows' long press and swipe (`DashboardStack.shortcuts`).
    var shortcuts = true
    let pick: (DashboardRoute) -> Void
    @State private var opened: Transaction?
    @State private var menu = PaymentRowMenu()

    var body: some View {
        let rows = store.namePage(shownRoute.key)?.month(month)?.rows ?? []
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    // Each day over its first payment, as every payment list names them.
                    let days = rows.map { String($0.transaction.date.prefix(10)) }
                    let totals = PaymentDays.totals(rows.map { (day: String($0.transaction.date.prefix(10)),
                                                                amount: $0.transaction.listedAmount) })
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if let day = PaymentDays.heading(at: index, days: days) {
                            PaymentDayHeading(date: day, total: PaymentDays.totalText(totals[day] ?? 0))
                                .padding(.top, index == 0 ? 0 : 16)
                        }
                        PaymentRow(row: row, store: store, palette: palette, menu: menu, shortcuts: shortcuts,
                                   allFrom: pick) {
                            opened = $0
                        }
                    }
                    if rows.isEmpty && store.dashboard != nil {
                        EmptyMessage(text: String(localized: "No transactions this month."), palette: palette)
                    }
                }
                .padding(.horizontal, LookSpace.margin).padding(.top, 8)
            }
            .refreshable { await store.reload() }.scrollBounceBehavior(.always)
            .closesRowSwipe($menu.openRow)          // as the month's list: a scroll closes an open row
        }
        .paymentListSheets(menu, store: store, palette: palette, selection: $opened, pick: pick)
    }

    /// While a payment opened here has just taken the whole name elsewhere (its shop renamed), the page already shows
    /// the new name's payments under the open window; the stack follows once it closes (`DashboardPlace.follow(_:in:)`).
    private var shownRoute: PaymentNameRoute {
        guard let dashboard = store.dashboard, dashboard.nameGroups?[route.key] == nil, let id = menu.lastOpened,
              let next = route.following(dashboard.transactions.first { $0.id == id }, groups: dashboard.nameGroups)
        else { return route }
        return next
    }
}
