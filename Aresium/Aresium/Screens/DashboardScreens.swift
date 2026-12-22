import SwiftUI

struct DashboardRoute: Hashable {
    var category: String
    let side: DashboardSide
    var month: String? = nil
    var cash = false
    var name: PaymentNameRoute? = nil
    var monthPage: String? = nil
    var search = false
    var fixedCosts = false
    /// Phone category pages follow personal names by their stable id.
    var categoryID: String? = nil
    var overview = false
    var notCounted = false
    var foreignCurrency = false
    /// A page the Month screen leads to, of the route's `month`.
    var monthScreenPage: MonthScreenPage? = nil
    /// A category's page from History: the period it counts until a month is chosen on it.
    var period: HistoryPeriod? = nil
    /// A name's page over the months opened from that name's payments in one month: the month it marks in its graph and
    /// its list of months, as a category's page marks the month it shows. A category's page opened from its payments in
    /// one month: that list is the page underneath.
    var fromMonth: String? = nil
}

/// The Month screen's own pages: its month's categories on one side, one category over the months, its month's payments
/// by day, one day's page, its month's accounts, and every month to choose from.
enum MonthScreenPage: Hashable {
    /// The route's month on the route's side: its categories, what was not counted, All payments.
    case categories
    /// The route's category on the route's side over the months, opening on the route's month (`categoryPage`).
    case category
    case allPayments
    /// `YYYY-MM-DD`
    case day(String)
    /// One account (its id in the projection) over the months, opening on the route's month (the Accounts tab's rows).
    case account(String)
}

extension DashboardRoute {
    init(monthPage key: String, side: DashboardSide) {
        self.init(category: "", side: side, monthPage: key)
    }

    /// Overview's page, opening on `side`.
    static func overview(_ side: DashboardSide = .expenses) -> DashboardRoute {
        DashboardRoute(category: "", side: side, overview: true)
    }

    static let search = DashboardRoute(category: "", side: .expenses, search: true)

    /// A month's payments by day (`MonthPayments`).
    static func allPayments(month: String) -> DashboardRoute {
        DashboardRoute(category: "", side: .expenses, month: month, monthScreenPage: .allPayments)
    }

    /// A day's page (`YYYY-MM-DD`), as All payments opens it.
    static func dayPage(_ date: String) -> DashboardRoute {
        DashboardRoute(category: "", side: .expenses, month: String(date.prefix(7)), monthScreenPage: .day(date))
    }

    /// A month's categories on one side, as the Month screen's cards open them.
    static func monthCategories(month: String, side: DashboardSide) -> DashboardRoute {
        DashboardRoute(category: "", side: side, month: month, monthScreenPage: .categories)
    }

    /// The month a page shows and nothing else: a Month screen's page of one month (its categories, its payments by day,
    /// one of its days, its accounts), and every other page of a month (a month's page, a category's payments in a
    /// month, Not counted's, foreign currency's, cash's, a name's month). nil for a page that shows more than one month or
    /// chooses its own (a category's or an account's page, the Accounts page of the older layouts, which
    /// falls back to another month by itself).
    var singleMonth: String? {
        switch monthScreenPage {
        case .categories, .allPayments: month
        case let .day(date): String(date.prefix(7))
        case .category, .account: nil
        case nil: monthPage ?? month
        }
    }

    /// The one month a list of payments shows (a category's, Not sorted's, Not counted's or another currency's payments
    /// in a month, cash in a month, a month's payments by day, a day's): a link from it to a name opens the name in that
    /// month (`NameLink`). nil on pages of more than one month and on a name's own pages, whose links open every month.
    var paymentsMonth: String? {
        guard name == nil, !search, !fixedCosts, !overview, monthPage == nil else { return nil }
        switch monthScreenPage {
        case .allPayments: return month
        case let .day(date): return String(date.prefix(7))
        case .categories, .category, .account: return nil
        case nil: return month
        }
    }

    /// The Month screen's page the route opens: its own `monthScreenPage`, and for a category with nothing else (no
    /// month, name or other page: `DashboardRoute(category:side:)`) the category's page over every month, as
    /// `categoryPage` without a month opens it.
    var screenPage: MonthScreenPage? {
        if let monthScreenPage { return monthScreenPage }
        if monthPage != nil { return .categories }
        let other = category.isEmpty || month != nil || cash || name != nil || monthPage != nil
            || search || fixedCosts || overview || notCounted || foreignCurrency
        return other ? nil : .category
    }

    /// An account's page (its id in the projection), opening on `month` (nil: today's).
    static func account(_ id: String, month: String? = nil) -> DashboardRoute {
        DashboardRoute(category: "", side: .expenses, month: month, monthScreenPage: .account(id))
    }

    /// A category's page: the category by its name on the dashboard (and its stable id where the phone's list has one),
    /// opening on `month`, or from History counting `period` until a month is chosen.
    static func categoryPage(_ name: String, side: DashboardSide, month: String?, id: String?,
                             period: HistoryPeriod? = nil) -> DashboardRoute {
        DashboardRoute(category: name, side: side, month: month, categoryID: id, monthScreenPage: .category,
                       period: period)
    }
}

extension EnvironmentValues {
    /// The month of the list of payments on screen (`DashboardRoute.paymentsMonth`), which its links to a name keep.
    @Entry var paymentsMonth: String? = nil
}

struct DashboardPlace {
    var path: [DashboardRoute] = [] {
        didSet { followSelection() }
    }
    var current = true
    var side = DashboardSide.expenses
    /// The year History shows; nil: the newest.
    var year: Int?
    /// History shows every year at once (in place of `year`).
    var allYears = false
    /// The payment whose detail is open.
    var payment: Transaction?
    var selection: PaymentSelection?
    var quickSort: QuickSortFlow?
    /// An account's balance being typed (the Accounts page's "Type balance").
    var typedBalance: TypedBalanceModel?
    var choosesCategories = false
    /// How many links have led into this place (`follow(_:in:)`): the pages take it as their identity, so a page a link
    /// opens starts as the link opens it, also where the same page was open already with a month chosen on it.
    private(set) var links = 0
    /// The tab's navigation stack, which takes this as its identity: another number is a new stack, built on the path as
    /// it then is (`DashboardCover.follow`).
    var stacks = 0

    /// Selecting belongs to the list on top: it follows that list (a category renamed meanwhile) and ends when another
    /// page is on top.
    private mutating func followSelection() {
        guard let selection else { return }
        if let top = path.last, top.isSameList(as: selection.route) {
            if top != selection.route { self.selection?.route = top }
        } else {
            self.selection = nil
        }
    }

    mutating func open(_ route: DashboardRoute) {
        if let name = route.name, route.month == nil,
           let index = path.lastIndex(where: { $0.name?.key == name.key && $0.month == nil }) {
            path.removeSubrange((index + 1)...)
        } else {
            path.append(route)
        }
    }

    /// A name renamed (`NamePageStep.follow`): every page of the name on the stack (the name's page and its month's) shows
    /// the new name in its place.
    mutating func follow(_ old: PaymentNameRoute, to new: PaymentNameRoute) {
        for index in path.indices where path[index].name?.key == old.key {
            path[index] = path[index].month.map { DashboardRoute(name: new, month: $0) } ?? DashboardRoute(name: new, from: path[index].fromMonth)
        }
    }

    /// The names a dashboard built again moved (`NameMoves`): each page of such a name takes the step a page takes after a
    /// payment opened on it moved (`NamePageStep`). It shows the name the payment goes by now; a month's page without
    /// payments of the name left goes, and the pages over it stay. A name's page that now shows a name whose page is over
    /// it already (pushed from the payment's page before the move was followed) is back on top, as opening it again would
    /// be (`open`).
    mutating func follow(_ moves: NameMoves, in dashboard: Dashboard?) {
        guard let dashboard, let groups = dashboard.nameGroups,
              path.contains(where: { $0.name.map { moves.payments[$0.key] != nil } ?? false }) else { return }
        for index in path.indices.reversed() {
            guard let name = path[index].name, let id = moves.payments[name.key] else { continue }
            let step = NamePageStep(after: dashboard.transactions.first { $0.id == id }, route: name,
                                    month: path[index].month, groups: groups)
            if step.back { path.remove(at: index) } else if let next = step.follow { follow(name, to: next) }
        }
        let names = path.indices.filter { path[$0].name != nil && path[$0].month == nil }
        let twice = names.first { lower in names.contains { $0 > lower && path[$0].name?.key == path[lower].name?.key } }
        if let twice { path.removeSubrange((twice + 1)...) }
    }

    /// Keep the open category pages on rename, and return calmly if their category was removed.
    mutating func followCategories(_ list: PhoneCategoryList) {
        for index in path.indices {
            guard let id = path[index].categoryID ?? list.id(named: path[index].category) else { continue }
            guard list.sortingIDs.contains(id), let name = list.name(of: id) else {
                path.removeSubrange(index...)
                return
            }
            path[index].categoryID = id
            path[index].category = name
        }
    }

    mutating func follow(_ link: AresiumURL, in store: DashboardStore) {
        current = true
        side = .expenses
        if link != .importData { links &+= 1 }
        switch link {
        case .start:
            store.showNewestMonth()
            path = []
        case .review(let month):
            store.showReview(month: month)
            path = []
        case .category(let name):
            store.showNewestMonth()
            path = store.widgetCategoryRoute(name).map { [$0] } ?? []
        case .importData: return
        }
        payment = nil                                           // a list opened now would show it again, as its start screen the day
    }

    /// One page back, as the header's arrow.
    mutating func back() {
        if !path.isEmpty { path.removeLast() }
    }

    /// Months gone from the dashboard (`OfferedMonths`): the first page of a single one of them goes with every page over
    /// it, so no page names a month whose figures are no more.
    mutating func closeMonths(gone months: Set<String>) {
        guard let index = path.firstIndex(where: { $0.singleMonth.map(months.contains) ?? false }) else { return }
        path.removeSubrange(index...)
    }
}

/// The months the dashboard offered to choose (`Dashboard.selectableMonths`) as it was last built, to tell which are
/// gone when it is built again (their imports removed). `Dashboard.months` cannot: it keeps every month from the first
/// to the last, also one whose only import was removed between two others. Only months offered before count as gone,
/// so a page of a month that was never offered (an empty month between two others) stays on any reload.
struct OfferedMonths {
    private(set) var keys: Set<String> = []

    /// The months offered before that `dashboard` no longer offers; it is then what was offered. A missing dashboard
    /// (between two loads) changes nothing.
    mutating func gone(after dashboard: Dashboard?) -> Set<String> {
        guard let dashboard else { return [] }
        let now = Set(dashboard.selectableMonths.map(\.key))
        defer { keys = now }
        return keys.subtracting(now)
    }
}

/// A tab’s root header: its title, and the gear to Settings; in Look
/// around "Done" before them, its way out.
struct RootBar {
    let title: String
    let openSettings: () -> Void
    var leave: (() -> Void)? = nil
}

/// One stack of the dashboard: its root and every page it pushes. The windows its pages ask for hang over the whole
/// dashboard once (`dashboardWindows`), however many stacks it has.
struct DashboardStack<Top: View, Root: View>: View {
    let store: DashboardStore
    let palette: Palette
    @Binding var place: DashboardPlace
    let band: AresiumBand
    var shortcuts = true
    var rowShortcuts: Bool? = nil
    private var rows: Bool { rowShortcuts ?? shortcuts }
    /// The root under the navigation bar; nil: under the header `top(nil)`, the bar hidden.
    var bar: RootBar? = nil
    /// The header (and any line under it) of the start screen (nil) or a pushed screen.
    @ViewBuilder let top: (DashboardRoute?) -> Top
    /// The start screen.
    @ViewBuilder let root: () -> Root
    @Environment(\.dashboardCover) private var cover

    var body: some View {
        NavigationStack(path: $place.path) {
            rootPage
                .navigationDestination(for: DashboardRoute.self) { route in
                    Group {
                        if let screenPage = route.screenPage {
                            // Before every page that reads `month`: a Month screen's page never falls through to a list.
                            monthScreenPage(screenPage, of: route)
                                .toolbar(.hidden, for: .navigationBar)
                                .backSwipe(shortcuts)
                                .tourSpotlight()
                        } else {
                            page(route)
                        }
                    }
                    .environment(\.paymentsMonth, route.paymentsMonth)
                    // A link that leads here again opens its page anew (`DashboardPlace.links`).
                    .id(place.links)
                }
        }
        .id(place.stacks)
    }

    @ViewBuilder private var rootPage: some View {
        if let bar {
            root()
                .background { Wall(palette: palette) }
                .safeAreaInset(edge: .top, spacing: 0) {
                    TabRootHeader(title: bar.title, openSettings: bar.openSettings, leave: bar.leave)
                        .background(alignment: .top) { HeaderGround() }
                }
                .toolbar(.hidden, for: .navigationBar)
                .tourSpotlight()
        } else {
            VStack(spacing: 0) {
                top(nil)
                root()
            }
            .background { Wall(palette: palette) }
            .toolbar(.hidden, for: .navigationBar)
            .tourSpotlight()
        }
    }

    /// A page pushed by any other route: under the chrome header, on the top's colour while the page scrolls under it,
    /// on the wall; the header gives way to the selection's while payments are selected.
    private func page(_ route: DashboardRoute) -> some View {
        pageContent(route)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    PageHeader(selection: $place.selection, route: route, store: store, palette: palette) { top(route) }
                    LookStatus(store: store).padding(.horizontal, LookSpace.margin)
                }
                .background(alignment: .top) { HeaderGround() }
            }
            .background { AresiumWall() }
            .toolbar(.hidden, for: .navigationBar)
            .backSwipe(shortcuts && place.selection == nil)
            .tourSpotlight()
    }

    @ViewBuilder private func pageContent(_ route: DashboardRoute) -> some View {
        if route.search {
            SearchScreen(store: store, palette: palette, band: band, pick: open)
        } else if route.fixedCosts {
            FixedCostsScreen(side: route.side, store: store, palette: palette, band: band,
                             shortcuts: rows, pick: open)
        } else if let name = route.name, let month = route.month {
            NameMonthScreen(route: name, month: month, store: store, palette: palette, band: band,
                            shortcuts: rows, pick: open)
        } else if let name = route.name {
            NameScreen(route: name, month: route.fromMonth, store: store, palette: palette, band: band,
                       showsGraph: true, shortcuts: rows, pick: open)
        } else if route.cash, let month = route.month {
            CashScreen(month: month, store: store, palette: palette, band: band, shortcuts: rows,
                       pick: open)
        } else if route.cash {
            CashMonthsScreen(store: store, palette: palette, band: band, pick: open)
        } else {
            // A category's payments in a month, or Not counted's, another currency's: a category without a month is
            // its page (`screenPage`).
            TransactionsScreen(route: route, store: store, palette: palette, band: band,
                               selection: $place.payment, selecting: $place.selection, rowMenus: rows,
                               pick: open, quickSort: { place.quickSort = QuickSortFlow(store: store) },
                               openCategories: { place.choosesCategories = true })
        }
    }

    /// The Month screen's pages, in its look: its month's categories on a side, its month's payments by day, a day's
    /// page, its month's accounts. Each opens the place's payment sheet only while it is the page on top.
    @ViewBuilder private func monthScreenPage(_ page: MonthScreenPage, of route: DashboardRoute) -> some View {
        let payment = Binding<Transaction?>(get: { place.path.last == route ? place.payment : nil },
                                            set: { place.payment = $0 })
        switch page {
        case .categories:
            MonthSideScreen(month: route.monthPage ?? route.month ?? "", side: route.side, store: store, open: open, back: back)
        case .category:
            CategoryPageScreen(route: route, store: store, open: open, back: back)
        case .allPayments:
            AllPaymentsScreen(month: route.month ?? "", store: store, palette: palette, shortcuts: rows, payment: payment,
                              open: open, back: back)
        case let .day(date):
            DayPageScreen(date: date, store: store, palette: palette, shortcuts: rows, payment: payment, open: open,
                          back: back)
        case let .account(id):
            AccountPageScreen(id: id, month: route.month, store: store, typeBalance: typeBalance, back: back)
        }
    }

    /// "Enter balance", "Add balance", Edit or the pen on an account: its sheet for that purpose, named as the pages name
    /// the account.
    private func typeBalance(_ accountID: String, _ purpose: TypedBalanceModel.Purpose) {
        guard cover?.link == nil else { return }
        let name = store.dashboard?.accountNames[accountID] ?? String(localized: "Account")
        place.typedBalance = TypedBalanceModel(accountID: accountID, name: name, store: store, purpose: purpose)
    }

    /// A page pushed (`DashboardPlace.open`), but not by a window that closes as a link waits: what came from outside wins.
    private func open(_ route: DashboardRoute) {
        if cover?.link == nil { place.open(route) }
    }

    /// One page back in this stack.
    private func back() { place.back() }
}

extension View {
    /// What hangs over a dashboard once, however many stacks it has (`DashboardStack`): its first load; the data's changes
    /// followed in every place (a category renamed or removed, a name moved, an import's payments taken away from a
    /// selection); and the quick sort and typed balance sheets over the place shown.
    func dashboardWindows(store: DashboardStore, palette: Palette, shown: Binding<DashboardPlace>, every: EveryPlace) -> some View {
        modifier(DashboardWindows(store: store, palette: palette, place: shown, every: every))
    }
}

private struct DashboardWindows: ViewModifier {
    let store: DashboardStore
    let palette: Palette
    @Binding var place: DashboardPlace
    let every: EveryPlace
    /// Names moved (`DashboardStore.nameMoves`) that the pages follow once no window is open: one opened on a name's page
    /// shows the new name under it (`NameMonthScreen.shownRoute`), and the page under a window stays the one it came from.
    @State private var moves: [NameMoves] = []
    /// The months the dashboard offered at its last build, whose pages close once one is gone.
    @State private var offered = OfferedMonths()
    @Environment(\.dashboardCover) private var cover

    func body(content: Content) -> some View {
        content
            .task { if store.dashboard == nil { await store.reload() } }
            .onChange(of: store.revision) {
                if let phone = store.phone, let catalog = phone.catalog {
                    let list = PhoneCategoryList(catalog: catalog, chosen: phone.summary.chosen)
                    every.change { $0.followCategories(list) }
                }
            }
            // Also as the dashboard first shows, so the months offered then count.
            .onChange(of: store.revision, initial: true) {
                let gone = offered.gone(after: store.dashboard)
                if !gone.isEmpty { every.change { $0.closeMonths(gone: gone) } }
            }
            .onChange(of: store.nameMoves) { _, moved in moves.append(moved) }
            .task(id: moves.isEmpty) {
                while !moves.isEmpty, !Task.isCancelled {
                    if cover?.windows.areOpen == true { try? await Task.sleep(for: .milliseconds(50)) } else { followMoves() }
                }
            }
            .onChange(of: store.phone?.importEdit) { _, edit in
                if let edit { every.change { $0.selection?.ids.subtract(edit.removed) } }
            }
            .sheet(item: $place.quickSort) { flow in
                QuickSortSheet(flow: flow, palette: palette)
            }
            .sheet(item: $place.typedBalance) { model in
                TypedBalanceSheet(model: model)
            }
            .asksForWindow { [place.quickSort?.id, place.typedBalance?.id] }
    }

    /// The moved names' pages in every place, in place, without the push animation.
    private func followMoves() {
        let moved = moves
        moves = []
        var quiet = SwiftUI.Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) {
            for each in moved { every.change { $0.follow(each, in: store.dashboard) } }
        }
    }
}

private struct PageHeader<Top: View>: View {
    @Binding var selection: PaymentSelection?
    let route: DashboardRoute
    let store: DashboardStore
    let palette: Palette
    @ViewBuilder let top: () -> Top
    /// The page header's height, kept while the selection's stands in its place.
    @State private var height: CGFloat = 0
    /// This page has selected: its header fades back in at Done (and not as the page is first pushed).
    @State private var hasSelected = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let selecting = selection?.belongs(to: route) == true
        let motion = SelectionMotion.animation(reduceMotion: reduceMotion)
        ZStack {
            if selecting {
                SelectionHeader(selection: $selection, store: store, palette: palette)
                    .frame(minHeight: height)
                    .fadesIn(motion)
                    .transition(.opacity)
            } else {
                top()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                    .fadesIn(hasSelected ? motion : nil)
                    .transition(.opacity)
            }
        }
        .onChange(of: selecting) { _, now in if now { hasSelected = true } }
    }
}

struct TransactionsScreen: View {
    let route: DashboardRoute
    /// A category's payments in a month: its page over every month, opening on that month (nil for the lists of no
    /// category: Not counted, other currencies, cash).
    private var allMonthsRoute: DashboardRoute? {
        guard let month = route.month, !route.category.isEmpty, !route.notCounted, !route.foreignCurrency, !route.cash,
              route.name == nil, store.category(route.category, side: route.side) != nil else { return nil }
        var link = store.categoryRoute(route.category, side: route.side, month: month)
        link.fromMonth = month                              // its link to this month's payments goes back to this list
        return link
    }
    let store: DashboardStore
    let palette: Palette
    let band: AresiumBand
    /// The payment whose detail is open (the dashboard's place).
    @Binding var selection: Transaction?
    @Binding var selecting: PaymentSelection?
    var rowMenus = true
    /// Shows a name's page on the dashboard's stack (the rows' swipe and long press, a payment page's line).
    var pick: (DashboardRoute) -> Void = { _ in }
    var quickSort: (() -> Void)? = nil
    var openCategories: (() -> Void)? = nil
    /// The rows' windows, the row swiped open and the summed rows shown open (`PaymentList.swift`).
    @State private var menu = PaymentRowMenu()
    @State private var changing: SelectionCategoryChange?
    @State private var renaming: SelectionRename?
    @State private var paybackReady = false
    @State private var openingPayback = false
    /// The read behind Paid back while it runs; it ends when selecting ends.
    @State private var paybackTask: Task<Void, Never>?
    @State private var paybackWindow: PaybackWindow?
    /// What an action on the selection did, with Undo (`UndoBar`); or a line saying why it could not.
    @State private var undo: UndoOffer?
    @State private var slide = SlideTracker()
    /// The list's scroll position, which the slide moves near the edges.
    @State private var scroll = ScrollPosition()
    /// Counts the rows a slide changed: a light haptic each.
    @State private var slideSteps = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if DEBUG
    @State private var launchActionsDone = false
    #endif

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                let list = store.paymentList(route)
                #if DEBUG
                let swiped = list.debugSwipe()
                #else
                let swiped: (id: String, points: CGFloat)? = nil
                #endif
                let ticking = listSelection
                let shortcuts = rowMenus && ticking == nil
                let showsCategory = route.category.isEmpty || route.foreignCurrency
                LazyVStack(spacing: 0) {
                    // A category's month opens with its figure, as the month's other pages do. A list of payments that
                    // count on no side (Not counted, other currencies) has no figure: it says how many it lists.
                    if route.notCounted || route.foreignCurrency {
                        if list.rows.count > 1 { PaymentListCount(payments: list.rows.count).padding(.bottom, 16) }
                    } else if route.month != nil, let total = list.total {
                        PaymentListTotal(total: total, showsCount: false).padding(.bottom, 16)
                    }
                    if let quickSort, store.offersQuickSort(on: route) {
                        QuickSortListCard(tally: store.quickSortTally, palette: palette, open: quickSort)
                            .opacity(ticking == nil ? 1 : SelectionLook.unavailable)
                            .allowsHitTesting(ticking == nil)
                            .accessibilityHidden(ticking != nil)
                            .padding(.bottom, 8)
                            .transition(.opacity)
                    } else if let openCategories, store.offersCategoriesCard(on: route) {
                        CategoriesCard(palette: palette, open: openCategories)
                            .opacity(ticking == nil ? 1 : SelectionLook.unavailable)
                            .allowsHitTesting(ticking == nil)
                            .accessibilityHidden(ticking != nil)
                            .padding(.bottom, 8)
                            .transition(.opacity)
                    }
                    let days = list.entries.map(\.listDay)
                    let totals = list.dayTotals
                    ForEach(Array(list.entries.enumerated()), id: \.element.id) { index, entry in
                        // The day over its first row, as the month's list of payments groups them, and its total on a
                        // day of two or more payments; none while a row adds up payments of several days: then each
                        // row shows its own day (`PaymentList.headsDays`).
                        if list.headsDays, let day = PaymentDays.heading(at: index, days: days) {
                            // While selecting, a plain heading: neither a tap nor VoiceOver opens the day's page.
                            PaymentDayHeading(date: day, total: totals?[day].map { PaymentDays.totalText($0) },
                                              open: ticking == nil ? { pick(.dayPage(day)) } : nil)
                            .padding(.top, index == 0 ? 0 : PaymentDayHeading.gap)
                        }
                        let mark = ticking.map { SelectionMark(ticked: $0.isTicked(entry, in: store), palette: palette) }
                        switch entry {
                        case let .payment(row, addsUp):
                            PaymentRow(row: row, store: store, palette: palette, menu: menu, shortcuts: shortcuts,
                                       allFrom: pick, addUp: addsUp && store.offersSums ? { addUp(row) } : nil,
                                       shownAt: swiped?.id == row.id ? swiped?.points : nil, selection: mark,
                                       dated: !list.headsDays, showsCategory: showsCategory) {
                                if ticking != nil { tick(entry) } else { selection = $0 }
                            }
                            .slideRow(entry.id, in: slide)
                            .transition(.opacity)
                        case let .summed(sum):
                            SummedPaymentGroup(sum: sum, store: store, palette: palette, menu: menu, shortcuts: shortcuts,
                                               separate: { separate(sum) }, allFrom: pick,
                                               shownAt: swiped?.id == sum.id ? swiped?.points : nil,
                                               selection: mark, showsCategory: showsCategory, select: { tick(entry) }) {
                                selection = $0
                            }
                            .slideRow(entry.id, in: slide)
                            .transition(.opacity)
                        }
                    }
                    if list.rows.isEmpty {
                        EmptyMessage(text: String(localized: "No payments this month."), palette: palette)
                    }
                    if let link = allMonthsRoute, ticking == nil {
                        AllMonthsLink(title: CategoryPage.allMonthsLink(CategoryName.shown(route.category))) { pick(link) }
                            .padding(.top, 20)
                            .accessibilityIdentifier("categoryMonthsLink")
                    }
                }
                .padding(.horizontal, LookSpace.margin).padding(.top, 8)
                .slideSelects(slide, enabled: ticking != nil)
            }
            .slideViewport(slide, position: $scroll)
            .refreshable { await store.reload() }.scrollBounceBehavior(.always)
            .closesRowSwipe($menu.openRow)
            .tourScrollsToTarget()
        }
        .sensoryFeedback(.selection, trigger: slideSteps)
        // What an action did (with Undo), or why it could not: above the selection's bar while it shows.
        .undoBar($undo, accent: nil)
        .onChange(of: store.phone?.importEdit) { undo = nil }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let ticking = listSelection {
                SelectionBar(state: SelectionBarState(summary: store.selectionSummary(ticking.live(in: store)),
                                                      ownNames: store.ownNames, side: route.side,
                                                      payback: paybackReady, notCounted: route.notCounted),
                             naming: renaming?.isWorking == true, linking: openingPayback, palette: palette,
                             category: openCategory, name: openName, payback: openPayback)
                    // As the header's: the inset's content took no animation coming in, so it fades in by itself.
                    .fadesIn(SelectionMotion.animation(reduceMotion: reduceMotion))
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea(.keyboard)
        .paymentListSheets(menu, store: store, palette: palette, selection: $selection, pick: pick)
        .sheet(item: $changing) { change in RecategoriseSheet(window: change, palette: palette) }
        .sheet(item: $paybackWindow) { window in PaybackSheet(window: window, store: store, palette: palette) }
        .selectionRenameAlerts($renaming, palette: palette)
        // Whether the ticked payments can be linked: read off the main thread a moment after the ticks stop (a slide
        // ticks many in a row). The item keeps its last state meanwhile, so it does not flicker with every tick.
        .task(id: paybackKey) {
            guard let key = paybackKey, !key.ids.isEmpty, store.phone != nil else {
                paybackReady = false
                return
            }
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }
            let group = try? await store.paybackGroup(ids: key.ids)
            guard !Task.isCancelled else { return }
            paybackReady = group != nil
        }
        // Selecting starts: a row swiped open closes and summed rows close, each standing for its payments.
        .onChange(of: listSelection != nil) { _, selecting in
            guard selecting else {
                paybackTask?.cancel()                   // Paid back's window opens for no selection that has ended
                return
            }
            menu.openRow = nil
            withAnimation(SelectionMotion.animation(reduceMotion: reduceMotion)) { menu.openSums = [] }
        }
        .onAppear(perform: connectSlide)
        .task {
            #if DEBUG
            guard !launchActionsDone else { return }
            launchActionsDone = true
            await debugSelection()
            let arguments = LaunchArguments.current
            if store.isSample, let index = arguments.firstIndex(of: "-sampleTransaction"),
               arguments.indices.contains(index + 1) {
                for _ in 0..<40 where store.dashboard == nil { try? await Task.sleep(for: .milliseconds(100)) }
                selection = store.dashboard?.transactions.first { $0.id == arguments[index + 1] }
            }
            // Phone sample (ids are made on import): the first payment of this list whose place contains the text.
            if !store.isSample, let index = arguments.firstIndex(of: "-samplePhoneTransaction"),
               arguments.indices.contains(index + 1) {
                for _ in 0..<40 where store.dashboard == nil { try? await Task.sleep(for: .milliseconds(100)) }
                let text = PhoneSample.launchName(arguments[index + 1])
                selection = store.paymentList(route).rows
                    .first { $0.transaction.place.localizedCaseInsensitiveContains(text) }?.transaction
            }
            if !store.isSample, let argument = LaunchArguments.value("-openName") {
                let text = PhoneSample.launchName(argument)
                for _ in 0..<40 where store.dashboard == nil { try? await Task.sleep(for: .milliseconds(100)) }
                if let row = store.paymentList(route).rows
                    .first(where: { $0.transaction.place.localizedCaseInsensitiveContains(text) }),
                   let name = store.nameRoute(for: row.transaction) {
                    pick(name)
                    if let month = LaunchArguments.value("-openNameMonth"), let page = name.name {
                        pick(DashboardRoute(name: page, month: month))
                    }
                }
            }
            if !store.isSample, let text = LaunchArguments.value("-sampleSumOpen") {
                for _ in 0..<40 where store.dashboard == nil { try? await Task.sleep(for: .milliseconds(100)) }
                if let delay = LaunchArguments.value("-sumsDelay").flatMap(Double.init) {
                    try? await Task.sleep(for: .seconds(delay))
                }
                let list = store.paymentList(route)
                for case let .summed(sum) in list.entries where sum.title.localizedCaseInsensitiveContains(text) {
                    withAnimation(SumMotion.animation(reduceMotion: reduceMotion)) { _ = menu.openSums.insert(sum.key) }
                    break
                }
            }
            #endif
        }
    }

    /// This list's selection while it selects.
    private var listSelection: PaymentSelection? { selecting?.belongs(to: route) == true ? selecting : nil }

    /// A tap on a row while selecting: its payments ticked or unticked (a summed row's all at once).
    private func tick(_ entry: PaymentListEntry) {
        guard selecting?.belongs(to: route) == true else { return }
        selecting?.toggle(entry, in: store)
    }

    private func connectSlide() {
        let store = store, route = route, selecting = $selecting, steps = $slideSteps, scroll = $scroll
        slide.shownRows = {
            store.paymentList(route).entries
                .map { ($0.id, store.selectionIDs(for: $0)) }
        }
        slide.ticked = {
            // What is ticked of the list as it is now, as the bar's actions take it: never a payment that left it.
            guard let selection = selecting.wrappedValue, selection.belongs(to: route) else { return nil }
            return selection.live(in: store)
        }
        slide.tick = { ids in
            guard selecting.wrappedValue?.belongs(to: route) == true else { return }
            selecting.wrappedValue?.ids = ids
            steps.wrappedValue += 1
        }
        slide.scrollTo = { y in scroll.wrappedValue.scrollTo(y: y) }
    }

    /// The bar's Category: the change window for what is ticked.
    private func openCategory() {
        guard let ticking = listSelection else { return }
        changing = SelectionCategoryChange(ids: ticking.live(in: store), route: route, store: store) { outcome in
            changing = nil
            ended(outcome)
        }
    }

    /// The bar's Name: Apple's alert with the name's field.
    private func openName() {
        guard let ticking = listSelection else { return }
        renaming = SelectionRename(ids: ticking.live(in: store), store: store) { outcome in
            renaming = nil
            ended(outcome)
        }
    }

    /// What the bar's Paid back depends on: the ticked payments as they are now, in the dashboard as it is now.
    private var paybackKey: PaybackOfferKey? {
        listSelection.map { PaybackOfferKey(ids: $0.live(in: store), revision: store.revision) }
    }

    private func openPayback() {
        guard let ticking = listSelection, !openingPayback else { return }
        let ids = ticking.live(in: store)
        openingPayback = true
        paybackTask = Task {
            defer {
                openingPayback = false
                paybackTask = nil
            }
            do {
                guard let group = try await store.paybackGroup(ids: ids) else {
                    paybackReady = false
                    return
                }
                // Only for the selection it was asked for: not once the ticks changed or selecting ended meanwhile.
                guard !Task.isCancelled, PaymentSelection.stillAsks(ids, now: listSelection?.live(in: store)) else { return }
                paybackWindow = PaybackWindow(store: store, group: group) { message, batch in
                    paybackWindow = nil
                    ended(.done(message: message, undo: batch))
                }
            } catch {
                if let message = error.ledgerFailureMessage { undo = UndoOffer(message: message) }
            }
        }
    }

    /// An action is done: selecting ends, the list shows the store as it is now, and the undo bar says what happened.
    /// Its Undo puts it back, or says it cannot (the data changed since). Not done: a line says why, still selecting.
    private func ended(_ outcome: SelectionOutcome) {
        switch outcome {
        case let .failed(problem):
            undo = UndoOffer(message: problem)
        case let .done(message, batchUndo):
            withAnimation(SelectionMotion.animation(reduceMotion: reduceMotion)) { selecting = nil }
            undo = UndoOffer(message: message) {
                do {
                    let outcome = try await batchUndo.perform()
                    if outcome == .unavailable { undo = UndoOffer(message: outcome.message) }
                } catch {
                    if let message = error.ledgerFailureMessage { undo = UndoOffer(message: message) }
                }
            }
        }
    }

    #if DEBUG
    private func debugSelection() async {
        guard !store.isSample, let count = LaunchArguments.value("-selectPayments") else {
            if LaunchArguments.current.contains("-sampleUndoRefused") {
                undo = UndoOffer(message: BatchUndoOutcome.unavailable.message)
            }
            return
        }
        for _ in 0..<40 where store.dashboard == nil { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .milliseconds(500))
        withAnimation(SelectionMotion.animation(reduceMotion: reduceMotion)) { selecting = PaymentSelection(route: route) }
        try? await Task.sleep(for: .milliseconds(600))
        let list = store.paymentList(route)
        let selectable = list.entries.filter { !store.selectionIDs(for: $0).isEmpty }
        if count == "all" { selecting?.toggleAll(in: store) }
        else if count.contains(",") || LaunchArguments.value("-selectRows") != nil {
            // `-selectPayments <i,j,…>` (or `-selectRows`): those rows, counted from 1.
            let rows = (LaunchArguments.value("-selectRows") ?? count).split(separator: ",").compactMap { Int($0) }
            for row in rows where selectable.indices.contains(row - 1) { tick(selectable[row - 1]) }
        } else {
            for entry in selectable.prefix(Int(count) ?? 0) { tick(entry) }
        }
        if LaunchArguments.current.contains("-sampleUndoRefused") {
            undo = UndoOffer(message: BatchUndoOutcome.unavailable.message)
        }
        let arguments = LaunchArguments.current
        if arguments.contains("-selectionPayback") {
            for _ in 0..<40 where !paybackReady { try? await Task.sleep(for: .milliseconds(100)) }
            try? await Task.sleep(for: .milliseconds(400))
            openPayback()
        }
        if arguments.contains("-selectionWindow") {
            try? await Task.sleep(for: .milliseconds(400))
            openCategory()
            guard let window = changing else { return }
            if LaunchArguments.value("-selectionMode") == "add" { window.mode = .add }
            try? await Task.sleep(for: .milliseconds(900))
            for name in (LaunchArguments.value("-samplePick") ?? "").split(separator: ",") {
                window.select(String(name))
            }
            guard arguments.contains("-selectionSave") else { return }
            try? await Task.sleep(for: .milliseconds(600))
            await window.save()
            guard let answer = LaunchArguments.value("-selectionAnswer") else { return }
            try? await Task.sleep(for: .milliseconds(1200))
            switch answer {
            case "remove", "keep": await window.answerRemoveCurrent(remove: answer == "remove")
            default: window.answer(answer == "all" ? .all : .onlySelected)
            }
            if case .merchant = window.question, let next = LaunchArguments.value("-selectionAnswerNext") {
                try? await Task.sleep(for: .milliseconds(1200))
                window.answer(next == "all" ? .all : .onlySelected)
            }
        }
        if arguments.contains("-selectionName") {
            try? await Task.sleep(for: .milliseconds(400))
            openName()
            guard let model = renaming else { return }
            if let text = LaunchArguments.value("-selectionNameText") { model.text = text }
            guard arguments.contains("-selectionRename") else { return }
            try? await Task.sleep(for: .milliseconds(900))
            model.isAsking = false
            await model.rename()
            guard let answer = LaunchArguments.value("-selectionRenameAnswer") else { return }
            try? await Task.sleep(for: .milliseconds(1200))
            await model.answer(all: answer == "all")
        }
    }
    #endif

    /// Add up (the swipe, the long press): this name's payments in this category as one row, every month.
    private func addUp(_ row: TransactionRow) {
        guard let name = PaymentList.nameKey(row.transaction) else { return }
        let category = store.sumCategoryKey(route.category)
        withAnimation(SumMotion.animation(reduceMotion: reduceMotion)) {
            store.sums.setName(name, in: category, sums: true)
        }
    }

    /// Separate: the summed row's payments single again in this category, every month.
    private func separate(_ sum: SummedPayments) {
        let category = store.sumCategoryKey(route.category)
        withAnimation(SumMotion.animation(reduceMotion: reduceMotion)) {
            menu.openSums.remove(sum.key)
            store.sums.setName(sum.key, in: category, sums: false)
        }
    }
}

// MARK: - Settings → Dashboard
