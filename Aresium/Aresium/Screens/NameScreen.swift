import SwiftUI

struct NameScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let route: PaymentNameRoute
    /// The month the page was opened from (that name's payments in one month): marked in the graph and the months.
    var month: String? = nil
    @Environment(\.dismiss) private var dismiss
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
    @Namespace private var monthList

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                if let page = store.namePage(route.key) {
                    content(page)
                } else if store.dashboard != nil {
                    // As a category's page says it is gone.
                    Text("No payments with this name any more.").font(.system(.body)).foregroundStyle(AresiumColor.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 20).padding(.top, 40)
                }
            }
            .refreshable { await store.reload() }.scrollBounceBehavior(.always)
        }
        .paymentListSheets(menu, store: store, palette: palette, selection: $opened, namePage: route.key, pick: pick)
    }

    private func content(_ page: NamePage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            totals(page).padding(.horizontal, Spacing.wall).padding(.top, 6).padding(.bottom, 12)
            // The chrome graph over the months, as a category's page draws it; a point opens its month.
            if showsGraph && page.count > 0 {
                ChromeGraph(graph: store.nameGraph(page, chosen: month)) { index in
                    if let key = store.monthKey(atChartIndex: index) { open(key, page: page) }
                }
                .padding(.horizontal, 20).padding(.top, 10)
            }
            // Newest first, as a category's months: each month's money of the name, a tap opens its payments.
            if !page.months.isEmpty {
                Text("Months").font(.system(.title2, weight: .bold)).tracking(-0.2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 36).padding(.top, 30).padding(.bottom, 8)
                MonthList(months: listMonths(page), chosen: month, namespace: monthList) { open($0, page: page) }
                    .padding(.top, 6).padding(.horizontal, 20)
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
        return VStack(spacing: 4) {
            LookText(NameWording.pageLine(count: page.count > 0 ? page.count : page.notCounted.count,
                                                 range: page.range), .note, ink: AresiumColor.ink2)
            if page.count == 0 {
                EmptyView()
            } else if page.moneyOut > 0 || (page.moneyIn == 0 && page.spends) {
                amount(String(localized: "Spent"), page.moneyOut, size: 42)
            }
            if page.count > 0, page.moneyIn > 0 || (page.moneyOut == 0 && !page.spends) {
                amount(String(localized: "Received"), page.moneyIn, size: both ? 32 : 42)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func amount(_ title: String, _ value: Double, size: CGFloat) -> some View {
        PageFigure(amount: Money.totalOrCents(value), caption: title, size: size)
    }

    /// The months as the month lists name them, newest first, each with the name's money in it; a month with only money
    /// the other way (a refund of a name that spends) shows that money, signed.
    private func listMonths(_ page: NamePage) -> [MonthRoot.ListMonth] {
        let newestYear = page.months.last.flatMap { Int($0.month.key.prefix(4)) }
        return page.months.reversed().map { row in
            let shown = MonthRoot.listName(row.month, listYear: newestYear)
            let amount = row.total == 0 && row.other > 0 ? NameWording.otherSide(row.other, spends: page.spends)
                : Money.totalOrCents(row.total)
            return MonthRoot.ListMonth(key: row.month.key, name: shown, result: amount, running: row.month.partial,
                                       spoken: "\(shown), \(amount)")
        }
    }

    /// A month's row or graph point: that month's payments of the name, on a page of their own (a month without any
    /// has no row, and its point opens nothing). The month the page was opened from goes back to that page underneath
    /// instead of pushing it a second time.
    private func open(_ key: String, page: NamePage) {
        guard page.month(key) != nil else { return }
        if key == month { dismiss() } else { pick(DashboardRoute(name: route, month: key)) }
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
        let shownMonth = store.namePage(shownRoute.key)?.month(month)
        let rows = shownMonth?.rows ?? []
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    // The month's figure of the name, as a category's month list opens with its own; none while
                    // none of its payments counts.
                    if let total = shownMonth?.listTotal {
                        PaymentListTotal(total: total).padding(.bottom, 16)
                    }
                    // Each day over its first payment, as every payment list names them.
                    let days = rows.map { String($0.transaction.date.prefix(10)) }
                    let totals = PaymentDays.totals(rows.map { (day: String($0.transaction.date.prefix(10)),
                                                                amount: $0.transaction.listedAmount) })
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if let day = PaymentDays.heading(at: index, days: days) {
                            PaymentDayHeading(date: day, total: totals[day].map { PaymentDays.totalText($0) }) {
                                pick(.dayPage(day))
                            }
                            .padding(.top, index == 0 ? 0 : PaymentDayHeading.gap)
                        }
                        // `namePage`: no "All with this name" for the name this page is of; its link is below.
                        PaymentRow(row: row, store: store, palette: palette, menu: menu, shortcuts: shortcuts,
                                   namePage: shownRoute.key, allFrom: pick) {
                            opened = $0
                        }
                    }
                    if rows.isEmpty && store.dashboard != nil {
                        EmptyMessage(text: String(localized: "No payments this month."), palette: palette)
                    }
                    // The name's months, one tap further.
                    AllMonthsLink(title: NameWording.allFrom(shownTitle)) { pick(DashboardRoute(name: shownRoute, from: month)) }
                        .padding(.top, 20)
                        .accessibilityIdentifier("nameMonthsLink")
                }
                .padding(.horizontal, LookSpace.margin).padding(.top, 8)
            }
            .refreshable { await store.reload() }.scrollBounceBehavior(.always)
            .closesRowSwipe($menu.openRow)          // as the month's list: a scroll closes an open row
        }
        .paymentListSheets(menu, store: store, palette: palette, selection: $opened, namePage: shownRoute.key, pick: pick)
    }

    private var shownTitle: String {
        shownRoute.shownTitle(newest: store.dashboard?.nameGroups?[shownRoute.key]?.newestPayment)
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
