import SwiftUI

struct DashboardRoute: Hashable {
    var category: String
    let side: DashboardSide
    var month: String? = nil
    var cash = false
    var name: PaymentNameRoute? = nil
    var monthPage: String? = nil
    var accountsMonth: String? = nil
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
    case accounts
    /// One account (its id in the projection) over the months, opening on the route's month (the Accounts tab's rows).
    case account(String)
}

extension DashboardRoute {
    init(monthPage key: String, side: DashboardSide) {
        self.init(category: "", side: side, monthPage: key)
    }

    static func accounts(month: String) -> DashboardRoute {
        DashboardRoute(category: "", side: .expenses, accountsMonth: month)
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

    /// A month's accounts: how each changed in the month and its balance at the month's end.
    static func monthAccounts(month: String) -> DashboardRoute {
        DashboardRoute(category: "", side: .expenses, month: month, monthScreenPage: .accounts)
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
        case .categories, .allPayments, .accounts: month
        case let .day(date): String(date.prefix(7))
        case .category, .account: nil
        case nil: accountsMonth == nil ? (monthPage ?? month) : nil
        }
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
    var day: DayRoute?
    var selection: PaymentSelection?
    var quickSort: QuickSortFlow?
    /// An account's balance being typed (the Accounts page's "Type balance").
    var typedBalance: TypedBalanceModel?
    var choosesCategories = false
    /// How many links have led into this place (`follow(_:in:)`): the pages take it as their identity, so a page a link
    /// opens starts as the link opens it, also where the same page was open already with a month chosen on it.
    private(set) var links = 0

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
            path[index] = path[index].month.map { DashboardRoute(name: new, month: $0) } ?? DashboardRoute(name: new)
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
        day = nil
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

/// A tab's root headed by the navigation bar in place of the app's header: its title, and the gear to Settings; in Look
/// around "Done" before them, its way out.
struct RootBar {
    let title: String
    /// The gear; nil: none (the new look's History and Accounts, whose Settings are on the Month screen).
    var openSettings: (() -> Void)? = nil
    var leave: (() -> Void)? = nil
    /// The title large at the start, as a tab's root in the new look.
    var large = false
}

/// One stack of the dashboard: its root and every page it pushes. The windows its pages ask for hang over the whole
/// dashboard once (`dashboardWindows`), however many stacks it has.
struct DashboardStack<Top: View, Root: View>: View {
    let store: DashboardStore
    let palette: Palette
    @Binding var place: DashboardPlace
    let layout: DashboardLayout
    let graphMoves: Bool
    let band: AresiumBand
    var shortcuts = true
    var rowShortcuts: Bool? = nil
    private var rows: Bool { rowShortcuts ?? shortcuts }
    var chooseLayout: (() -> Void)? = nil
    var openGuide: (() -> Void)? = nil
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
                        if let screenPage = route.monthScreenPage {
                            // Before every page that reads `month`: a Month screen's page never falls through to a list.
                            monthScreenPage(screenPage, of: route)
                                .toolbar(.hidden, for: .navigationBar)
                                .backSwipe(shortcuts)
                                .tourSpotlight()
                        } else {
                            page(route)
                        }
                    }
                    // A link that leads here again opens its page anew (`DashboardPlace.links`).
                    .id(place.links)
                }
        }
    }

    @ViewBuilder private var rootPage: some View {
        if let bar {
            root()
                .background { Wall(palette: palette) }
                .navigationTitle(bar.title)
                .navigationBarTitleDisplayMode(bar.large ? .large : .inline)
                .toolbar {
                    if let leave = bar.leave {
                        ToolbarItem(placement: .topBarLeading) {
                            Button(action: leave) { Text("Done", tableName: "Shared") }
                                .accessibilityIdentifier("endLookAround")
                        }
                        .sharedBackgroundVisibility(.hidden)            // a plain word, as the Month screen's Done
                    }
                    if let openSettings = bar.openSettings {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(action: openSettings) {
                                Image(systemName: "gearshape").foregroundStyle(AresiumColor.steel)
                            }
                            .accessibilityLabel(String(localized: "Settings"))
                        }
                        .sharedBackgroundVisibility(.hidden)            // a plain symbol, as the Month screen's gear
                    }
                }
        } else {
            VStack(spacing: 0) {
                top(nil)
                root()
            }
            .background { Wall(palette: palette) }
            .gesture(EmptySpotHold(held: chooseLayout))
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
        } else if let month = route.accountsMonth {
            AccountsMonthScreen(store: store, month: month, palette: palette, band: band, typeBalance: typeBalance)
        } else if let month = route.monthPage {
            pages(.month(month), opensOn: route.side)
        } else if route.overview {
            pages(.overview, opensOn: route.side)
        } else if let name = route.name, let month = route.month {
            NameMonthScreen(route: name, month: month, store: store, palette: palette, band: band,
                            shortcuts: rows, pick: open)
        } else if let name = route.name {
            NameScreen(route: name, store: store, palette: palette, band: band,
                       showsGraph: layout.showsMonthsGraph, shortcuts: rows, pick: open)
        } else if route.cash, let month = route.month {
            CashScreen(month: month, store: store, palette: palette, band: band, shortcuts: rows,
                       pick: open)
        } else if route.cash {
            CashMonthsScreen(store: store, palette: palette, band: band, pick: open)
        } else if route.month != nil {
            TransactionsScreen(route: route, store: store, palette: palette, band: band,
                               selection: $place.payment, selecting: $place.selection, rowMenus: rows,
                               pick: open, quickSort: { place.quickSort = QuickSortFlow(store: store) },
                               openCategories: { place.choosesCategories = true })
        } else {
            CategoryScreen(route: route, store: store, palette: palette, graph: layout.showsMonthsGraph,
                           graphMoves: layout.graphMoves(setting: graphMoves), band: band, pick: open)
        }
    }

    /// The Month screen's pages, in its look: its month's categories on a side, its month's payments by day, a day's
    /// page, its month's accounts. Each opens the place's payment sheet only while it is the page on top.
    @ViewBuilder private func monthScreenPage(_ page: MonthScreenPage, of route: DashboardRoute) -> some View {
        let payment = Binding<Transaction?>(get: { place.path.last == route ? place.payment : nil },
                                            set: { place.payment = $0 })
        switch page {
        case .categories:
            MonthSideScreen(month: route.month ?? "", side: route.side, store: store, open: open, back: back)
        case .category:
            CategoryPageScreen(route: route, store: store, open: open, back: back)
        case .allPayments:
            AllPaymentsScreen(month: route.month ?? "", store: store, palette: palette, shortcuts: rows, payment: payment,
                              open: open, back: back)
        case let .day(date):
            DayPageScreen(date: date, store: store, palette: palette, shortcuts: rows, payment: payment, open: open,
                          back: back)
        case .accounts:
            MonthAccountsScreen(month: route.month ?? "", store: store, typeBalance: typeBalance, back: back)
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

    /// A month's page or Overview's.
    private func pages(_ scope: DashboardScope, opensOn side: DashboardSide) -> some View {
        let offers = layout.pagesOfferTheStart
        return PagesScreen(scope: scope, opensOn: side, store: store, palette: palette, layout: layout, graphMoves: graphMoves,
                           band: band, swipes: shortcuts && place.selection == nil,
                           openGuide: offers ? openGuide : nil, openDay: openDay,
                           openCategories: offers ? { place.choosesCategories = true } : nil, pick: open)
    }

    /// A page pushed (`DashboardPlace.open`), but not by a window that closes as a link waits: what came from outside wins.
    private func open(_ route: DashboardRoute) {
        if cover?.link == nil { place.open(route) }
    }

    private func openDay(_ day: DayRoute) { place.day = day }

    /// One page back in this stack.
    private func back() { place.back() }
}

extension View {
    /// What hangs over a dashboard once, however many stacks it has (`DashboardStack`): its first load; the data's changes
    /// followed in every place (a category renamed or removed, a name moved, an import's payments taken away from a
    /// selection); and the windows its pages ask for, over the place shown: a day's page, the quick sort and a typed
    /// balance. `rows`: the day's rows take their swipe and long press.
    func dashboardWindows(store: DashboardStore, palette: Palette, shown: Binding<DashboardPlace>, every: EveryPlace,
                          rows: Bool = true) -> some View {
        modifier(DashboardWindows(store: store, palette: palette, place: shown, every: every, rows: rows))
    }
}

private struct DashboardWindows: ViewModifier {
    let store: DashboardStore
    let palette: Palette
    @Binding var place: DashboardPlace
    let every: EveryPlace
    let rows: Bool
    /// A name's page asked for in the day's sheet (a row's All, a payment's "All from"): pushed once the sheet has
    /// gone, so it is one on the stack shown with the arrow and the back swipe.
    @State private var afterDay: DashboardRoute?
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
            .sheet(item: $place.day, onDismiss: dayClosed) { day in
                DaySheet(day: day, store: store, palette: palette, shortcuts: rows) { route in
                    afterDay = route
                    place.day = nil
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(item: $place.quickSort) { flow in
                QuickSortSheet(flow: flow, palette: palette)
            }
            .sheet(item: $place.typedBalance) { model in
                TypedBalanceSheet(model: model)
            }
            .asksForWindow { [place.day?.id, place.quickSort?.id, place.typedBalance?.id] }
    }

    /// The day's sheet closed: the name's page asked for in it, if any, unless a link waits.
    private func dayClosed() {
        guard let route = afterDay else { return }
        afterDay = nil
        if cover?.link == nil { place.open(route) }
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

struct StartScreen: View {
    let store: DashboardStore
    let palette: Palette
    /// Current (true) or Overview (false).
    @Binding var current: Bool
    @Binding var side: DashboardSide
    let layout: DashboardLayout
    /// The setting "Graph moves away when scrolling" (`GraphMotionSetting`), for the layout that follows it.
    let graphMoves: Bool
    let band: AresiumBand
    /// Current on the month it opens on, whatever month was chosen since (`DashboardScope.opening`).
    var asItOpens = false
    /// The Current/Overview switch above the pages, and Overview a page of its own where the layout has it so (the tour). A
    /// tab's root has neither: it shows the range `current` says, Month's or History's.
    var picksRange = true
    /// Where its lists rest (`StartScroll`); the chooser's cards are pictures of it.
    var rest = StartRest.unkept
    var openGuide: (() -> Void)? = nil
    var openDay: ((DayRoute) -> Void)? = nil
    var openCategories: (() -> Void)? = nil
    var openImports: (() -> Void)? = nil
    let pick: (DashboardRoute) -> Void

    var body: some View {
        let scope = DashboardScope(current: current || (picksRange && layout.overviewIsPage))
        let shown = asItOpens && scope == .current ? .opening : scope
        if layout.start == .numbers && scope.isMonth {
            NumbersScreen(store: store, palette: palette, scope: shown, band: band, openGuide: openGuide,
                          openCategories: openCategories, openImports: openImports, rest: rest, pick: pick)
        } else {
            VStack(spacing: 0) {
                if picksRange {
                    Picker("Range", selection: $current) {
                        Text("Current").tag(true)
                        Text("Overview").tag(false)
                    }
                    .pickerStyle(.segmented).frame(maxWidth: 260)
                    .tourAnchor(.overview)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 14).padding(.bottom, 2)
                }
                DashboardStatus(store: store, palette: palette)
                DashboardPages(store: store, palette: palette, scope: shown, side: $side,
                               layout: layout, graphMoves: graphMoves, band: band, openGuide: openGuide, openDay: openDay,
                               openCategories: openCategories, rest: rest, pick: pick)
            }
            .id(layout)                 // another layout starts at the top of its lists
        }
    }
}

struct PagesScreen: View {
    let scope: DashboardScope
    let store: DashboardStore
    let palette: Palette
    let layout: DashboardLayout
    let graphMoves: Bool
    let band: AresiumBand
    let swipes: Bool
    let openGuide: (() -> Void)?
    let openDay: (DayRoute) -> Void
    /// The category list, from the card shown while no category is chosen (nil: no card).
    let openCategories: (() -> Void)?
    let pick: (DashboardRoute) -> Void
    @State private var side: DashboardSide

    init(scope: DashboardScope, opensOn side: DashboardSide, store: DashboardStore, palette: Palette,
         layout: DashboardLayout, graphMoves: Bool, band: AresiumBand, swipes: Bool, openGuide: (() -> Void)?,
         openDay: @escaping (DayRoute) -> Void, openCategories: (() -> Void)?, pick: @escaping (DashboardRoute) -> Void) {
        self.scope = scope
        self.store = store
        self.palette = palette
        self.layout = layout
        self.graphMoves = graphMoves
        self.band = band
        self.swipes = swipes
        self.openGuide = openGuide
        self.openDay = openDay
        self.openCategories = openCategories
        self.pick = pick
        _side = State(initialValue: side)
    }

    var body: some View {
        VStack(spacing: 0) {
            DashboardStatus(store: store, palette: palette)
            DashboardPages(store: store, palette: palette, scope: scope, side: $side, layout: layout,
                           graphMoves: graphMoves, band: band, openGuide: openGuide, pushedSwipeEnabled: swipes, openDay: openDay,
                           openCategories: openCategories, pick: pick)
        }
    }
}

struct DashboardPages: View {
    let store: DashboardStore
    let palette: Palette
    let scope: DashboardScope
    @Binding var side: DashboardSide
    let layout: DashboardLayout
    let graphMoves: Bool
    let band: AresiumBand
    var openGuide: (() -> Void)? = nil
    /// A pushed screen's pages (Overview, a month's page): whether a sideways swipe turns them now (not while a list
    /// selects); they use a pan that leaves the back swipes theirs (`PushedPageRecognizer`). Nil: the start screen's pager.
    var pushedSwipeEnabled: Bool? = nil
    var openDay: ((DayRoute) -> Void)? = nil
    var openCategories: (() -> Void)? = nil
    var rest = StartRest.unkept
    /// The width and live drag offset of the pushed pages.
    @State private var width: CGFloat = 0
    @State private var drag: CGFloat = 0
    let pick: (DashboardRoute) -> Void
    /// How far the graph has gone up on the page shown, as its scroll last came to rest (0 at rest up to the graph's
    /// height): the other page takes the same place while it is out of sight, so switching pages never makes the graph
    /// jump (`GraphMotion`).
    @State private var graphAway: CGFloat = 0
    /// Where the pages stand while a finger or a tap moves them, for the line under the three numbers: read from the
    /// start screen's pager, set by the pushed pages' pan.
    @State private var turn = PageTurn()
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var head: DashboardLayout.Head { layout.head(scope) }
    /// The three numbers are the first part of each page's list.
    private var headScrolls: Bool { head == .threeNumbers && typeSize.isAccessibilitySize }

    var body: some View {
        if let swipes = pushedSwipes {
            // A pushed screen's pages: the head is part of the swipe area, so a sideways swipe on the dots or the three
            // numbers turns the pages as one on the pages does (a tap on them still picks a side).
            column.contentShape(Rectangle()).gesture(pagePan(swipes: swipes))
        } else {
            column
        }
    }

    /// The pushed screens' pan (Overview, a month's page), whether it may turn the pages now; nil on the start screen and
    /// a chooser's picture.
    private var pushedSwipes: Bool? { rest.isPicture ? nil : pushedSwipeEnabled }

    private var column: some View {
        VStack(spacing: 0) {
            switch head {
            case .dots:
                // The area of the dots reaching over the pages below lies above them (`zIndex`).
                PageDots(side: $side, palette: palette).tourAnchor(.sides).padding(.vertical, 2).zIndex(1)
            case .threeNumbers:
                if !headScrolls { threeNumbers(shown: true).zIndex(1) }
            }
            if case let .picture(_, chooser) = rest {
                // A card of the chooser: the page shown alone, cut off above the home indicator as the pager cuts it.
                page(side).modifier(PagerCut(chooser: chooser))
            } else if pushedSwipes != nil {
                pushedPages
            } else {
                TabView(selection: $side) {
                    ForEach(head.sides, id: \.self) { page in
                        self.page(page).tag(page)
                            .onGeometryChange(for: CGFloat?.self) { [sides = head.sides] proxy in
                                PageTurn.position(of: page, in: sides, proxy: proxy)
                            } action: { _, position in
                                if let position { turn.position = position }
                            }
                    }
                }.tabViewStyle(.page(indexDisplayMode: .never))
                .coordinateSpace(.named(GraphMotion.pages))
            }
        }
    }

    /// The pages side by side as the pager lays them, the one shown in place; the pan (`pagePan`) and a tap on the head
    /// slide them.
    private var pushedPages: some View {
        let shown = head.sides.firstIndex(of: side) ?? 0
        return ZStack {
            ForEach(Array(head.sides.enumerated()), id: \.element) { index, page in
                self.page(page)
                    .offset(x: CGFloat(index - shown) * width + drag)
                    .allowsHitTesting(page == side)
                    .accessibilityHidden(page != side)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .clipShape(SidesOnly())
        .coordinateSpace(.named(GraphMotion.pages))
    }

    /// The sideways pan of the pushed pages, coordinated with the two back swipes (`PushedPageRecognizer`). The line under
    /// the three numbers is set here, not read from where the pages lie: their slide is an animation, whose end alone
    /// the pages' geometry reports. It follows the finger, and after the release it slides back under the side shown
    /// (`turn.position` nil) in the pages' own animation, as it does after a tap on the head.
    private func pagePan(swipes: Bool) -> PushedPagePan {
        let sides = head.sides
        let shown = sides.firstIndex(of: side) ?? 0
        let second = shown == 1
        return PushedPagePan(enabled: swipes && sides.count == 2 && width > 0, second: second) { translation in
            guard !reduceMotion else { return }
            drag = PushedPageSwipe.offset(translation, width: width, second: second)
            turn.position = PushedPageSwipe.position(shown: shown, drag: drag, width: width)
        } ended: { translation, velocity in
            withAnimation(reduceMotion ? nil : .default) {
                drag = 0
                turn.position = nil
                if let translation, PushedPageSwipe.turns(translation, velocity: velocity, width: width, second: second) {
                    side = sides[1 - shown]
                }
            }
        }
    }

    private func threeNumbers(shown: Bool) -> some View {
        ThreeNumbersHead(store: store, palette: palette, scope: scope, side: $side,
                         turn: rest.isPicture ? nil : turn, shown: shown)
    }

    /// One side's page, knowing whether it is the one shown.
    private func page(_ page: DashboardSide) -> some View {
        StartPage(store: store, palette: palette, side: page, scope: scope, shown: page == side,
                  graph: layout.showsGraph(scope), graphMoves: layout.graphMoves(setting: graphMoves), graphAway: $graphAway,
                  band: band, openGuide: openGuide, openDay: openDay, openCategories: openCategories, rest: rest, pick: pick,
                  namesItself: head == .dots) {
            if headScrolls { threeNumbers(shown: page == side) }
        }
    }
}

/// Cuts off what lies beside a page, and nothing below it: the list goes on under the home indicator to the screen's edge.
private struct SidesOnly: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + 200))
    }
}

struct PageDots: View {
    @Binding var side: DashboardSide
    let palette: Palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(DashboardSide.allCases, id: \.self) { page in
                Button { withAnimation(reduceMotion ? nil : .default) { side = page } } label: {
                    Circle().fill(page == side ? palette.ink : palette.muted.opacity(0.5))
                        .frame(width: page == side ? 8 : 7, height: page == side ? 8 : 7)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(page.title)
                    .accessibilityAddTraits(page == side ? .isSelected : [])
            }
        }.padding(.vertical, -10)
    }
}

/// A page's side and total, as the start screen heads its pages: "Expenses" in its colour, the amount in the numbers'
/// font and "spent" (or "Income", "received"). The start screen writes whole euros, a day's page the cents.
struct SideTotal: View {
    let side: DashboardSide
    /// The amount written out; nil while there is none (the dashboard is loading).
    let total: String?
    let palette: Palette
    var caption: String? = nil

    var body: some View {
        HeadingAmount(title: side.title, color: side == .income ? palette.incomeText : palette.expenseText, amount: total,
                      caption: caption ?? side.caption, palette: palette)
    }
}

struct CategorySummaryView: View {
    let summary: CategorySummary
    let palette: Palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if let average = summary.average {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 14) { month; stat(CategorySummary.averageTitle(), average, palette.secondary) }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 0) {
                            month.frame(maxWidth: .infinity, alignment: .leading)
                            stat(CategorySummary.averageTitle(), average, palette.secondary)
                                .padding(.leading, 16).frame(maxWidth: .infinity, alignment: .leading)
                                .overlay(alignment: .leading) { Rectangle().fill(palette.line).frame(width: 1) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        VStack(alignment: .leading, spacing: 14) { month; stat(CategorySummary.averageTitle(), average, palette.secondary) }
                    }
                }
            } else {
                month
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: summary.spoken))
        .accessibilityAddTraits(.isHeader)
    }

    private var month: some View { stat(summary.month, summary.total, palette.ink) }

    private func stat(_ title: String, _ amount: String, _ ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            CapsLabel(text: title, color: palette.secondary)
            WholeWords(amount).font(TypeScale.figure).tracking(-0.5).foregroundStyle(ink)
        }
    }
}

extension EnvironmentValues {
    @Entry var showsSplitBar: Bool = SplitBarSetting.shownByDefault
}

/// One page: the graph (at the top of the list while it moves away, else fixed above it), the range line and the side's
/// total where the page names itself, the categories, and the Cash row.
private struct StartPage<Head: View>: View {
    let store: DashboardStore
    let palette: Palette
    let side: DashboardSide
    let scope: DashboardScope
    /// The page in view (the other waits beside it).
    let shown: Bool
    let graph: Bool
    let graphMoves: Bool
    @Binding var graphAway: CGFloat
    let band: AresiumBand
    var openGuide: (() -> Void)?
    var openDay: ((DayRoute) -> Void)?
    var openCategories: (() -> Void)?
    let rest: StartRest
    let pick: (DashboardRoute) -> Void
    /// The page starts with its range and its side's total; under the three numbers they would say the same twice.
    let namesItself: Bool
    /// What scrolls with the list at its top (the three numbers at the accessibility sizes).
    @ViewBuilder let head: Head
    @State private var position = ScrollPosition(edge: .top)
    /// Where this page's list last came to rest (how far it is scrolled).
    @State private var restingAt: CGFloat = 0
    /// The list's visible height: with the graph moving, a short list still scrolls far enough to take it away.
    @State private var visibleHeight: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.showsSplitBar) private var showsSplitBar
    private var rows: [DisplayRow] { store.rows(side: side, scope: scope) }
    private var moves: Bool { graph && graphMoves }

    var body: some View {
        VStack(spacing: 0) {
            if graph && !graphMoves { chart }
            ScrollViewReader { proxy in
                WordmarkScrollView {
                    VStack(spacing: 0) {
                        head
                        if moves { chart }
                        list
                    }
                    // The graph's height more than the screen, so even two rows can scroll it away as on the other page.
                    .frame(minHeight: moves ? GraphMotion.leastContent(visible: visibleHeight) : nil, alignment: .top)
                } band: { _ in band }
                .refreshable { await store.reload() }.scrollBounceBehavior(.always)
                .scrollPosition($position)
                .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { _, height in
                    visibleHeight = height
                }
                // Only when the scroll comes to rest, never per frame: the graph is part of the list and moves with it.
                .onScrollPhaseChange { _, phase, context in
                    guard phase == .idle else { return }
                    restingAt = GraphMotion.offset(context.geometry)
                    if shown && moves { graphAway = GraphMotion.away(restingAt) }
                }
                .onChange(of: graphAway) { _, away in follow(away) }
                .rests(rest, on: side, position: $position)
                .tourScrollsToTarget()
                // A page out of sight may not take a scroll (the pages lay out only what shows): it lines up again as
                // its first sliver comes into view. Only when that changes, not per frame of the swipe.
                .onGeometryChange(for: Bool.self) { proxy in
                    proxy.frame(in: .named(GraphMotion.pages)).minX.magnitude < proxy.size.width - 0.5
                } action: { _, inView in
                    if inView { follow(graphAway) }
                }
                #if DEBUG
                .task(id: store.dashboard == nil) {
                    guard store.dashboard != nil, shown, !rest.isPicture else { return }
                    // Screenshots: `-scrollToEnd` shows the band; `-scrollGraph <points>` scrolls the list that far
                    // (the graph halfway or wholly away).
                    try? await Task.sleep(for: .milliseconds(300))
                    if LaunchArguments.current.contains("-scrollToEnd") { proxy.scrollToWordmark() }
                    if let points = LaunchArguments.value("-scrollGraph").flatMap(Double.init) {
                        position.scrollTo(y: points)
                    }
                }
                #endif
            }
        }
    }

    /// The other page's list came to rest with the graph `away`: this page, out of sight, takes the same place.
    private func follow(_ away: CGFloat) {
        guard !shown, moves, let target = GraphMotion.follow(restingAt: restingAt, away: away) else { return }
        position.scrollTo(y: target)
        restingAt = target
    }

    private var chart: some View {
        SeriesChart(points: store.startChart(side: side, scope: scope),
                    color: palette.chartColor(income: side == .income), palette: palette,
                    xTitle: scope.isMonth ? String(localized: "Day") : String(localized: "Month"),
                    onPick: pickPoint)
        .frame(height: SeriesChart.dashboardHeight)
        .tourAnchor(shown ? .graph : nil)
    }

    /// What a short tap on the graph's point opens: a month's page on Overview, a day's page on a month's days.
    private var pickPoint: ((Int) -> Void)? {
        guard scope.isMonth else {
            return { index in if let route = store.monthPage(atChartIndex: index, side: side) { pick(route) } }
        }
        guard let openDay else { return nil }
        return { index in if let day = store.dayRoute(atChartIndex: index, side: side, scope: scope) { openDay(day) } }
    }

    /// The page's range and total on the wall, then the categories on one card under the split bar of how the
    /// total divides (point 1), the note on money paid back under the card, then Cash and Not counted.
    private var list: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                if namesItself {
                    RangeLine(store: store, palette: palette, scope: scope)
                    let total = store.totals(scope).map { Money.total(side == .income ? $0.income : $0.expense) }
                    SideTotal(side: side, total: total, palette: palette)
                    if let result = store.monthResult(scope) { MonthResultLine(result: result, side: side, palette: palette) }
                }
                if scope == .overview, let line = AverageLine(average: store.monthlyAverage(side: side),
                                          fixedCosts: store.fixedCosts(side: side), side: side, scope: scope) {
                    AverageLineView(line: line, palette: palette) { pick(.fixedCosts(side)) }
                        .tourAnchor(shown ? .averageLine : nil)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.wall).padding(.top, namesItself ? 6 : 4).padding(.bottom, 14)
            VStack(spacing: 0) {
                if let openCategories, store.waitsForCategories {
                    CategoriesCard(palette: palette, open: openCategories)
                        .padding(.horizontal, Spacing.card).padding(.bottom, Spacing.tight)
                }
                let rows = rows
                if !rows.isEmpty { categories(rows) }
                if let note = store.paybackNote(side: side, scope: scope) {
                    PaybackNoteLine(note: note, palette: palette).padding(.horizontal, Spacing.wall).padding(.top, 8)
                }
                if rows.isEmpty && !store.isLoading {
                    EmptyMessage(text: side == .income ? String(localized: "No income recorded.")
                                                               : String(localized: "No spending recorded."),
                                 palette: palette)
                    if let openGuide { GuideLink(action: openGuide).padding(.top, -14) }
                }
                if store.hasCash {
                    Button { pick(store.cashRoute(scope)) } label: {
                        CashRow(store: store, palette: palette, scope: scope)
                    }
                    .buttonStyle(.plain)
                    .insetCard(palette)
                    .padding(.top, 16)
                }
                if scope.isMonth, let month = store.monthKey(scope) {
                    NotCountedSection(rows: store.notCounted(month: month), foreign: store.foreignCurrency(month: month),
                                      palette: palette) {
                        pick(store.notCountedRoute($0, month: month, side: side))
                    } openForeign: {
                        pick(store.foreignCurrencyRoute(month: month, side: side))
                    }
                    .padding(.horizontal, 12).padding(.top, 8)
                }
            }
        }
    }

    /// The categories' card: the split bar of how the total divides, then each category's row (a month: that month's
    /// payments of the category; Overview: its months).
    private func categories(_ rows: [DisplayRow]) -> some View {
        let amountWidth = ValueRow.amountWidth(rows.map(\.total), at: typeSize)
        let shares = SplitShares(rows)
        let showBar = showsSplitBar && !shares.segments.isEmpty
        return VStack(spacing: 0) {
            if showBar {
                SplitBar(segments: shares.segments, spoken: shares.spoken(), palette: palette)
                    .padding(.horizontal, Spacing.inner).padding(.top, 16).padding(.bottom, 8)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { offset, row in
                if offset > 0 { CardDivider(palette: palette, inset: ValueRow.textInset(category: true)) }
                Button { pick(store.route(category: row.category.name, side: side, scope: scope)) } label: {
                    ValueRow(title: row.category.shownName, category: row.category, total: row.total, palette: palette,
                             amountWidth: amountWidth, share: shares.labels[offset])
                }.buttonStyle(.plain)
                    .tourAnchor(shown ? .category(row.category.name) : nil)
            }
        }
        .padding(.top, showBar ? 0 : 4)
        .padding(.bottom, 4)
        .insetCard(palette)
    }
}

enum GraphMotion {
    /// The pages' own space: a page beside the one shown stands a page's width away in it.
    nonisolated static let pages = "dashboard-pages"

    /// How far a list is scrolled, from its scroll geometry (never below its top while it is pulled to refresh).
    static func offset(_ geometry: ScrollGeometry) -> CGFloat {
        max(0, geometry.contentOffset.y + geometry.contentInsets.top)
    }

    /// How far the graph is away at that place: up to its height, after which the rows go on alone.
    static func away(_ offset: CGFloat, graph height: CGFloat = SeriesChart.dashboardHeight) -> CGFloat {
        min(max(0, offset), height)
    }

    /// Where a page out of sight scrolls when the page shown came to rest with the graph `away`: to the same place while
    /// the graph is partly there; with it wholly away, at least to where its own graph is gone (a page further down
    /// stays). nil when it already shows the graph as far away.
    static func follow(restingAt offset: CGFloat, away: CGFloat,
                       graph height: CGFloat = SeriesChart.dashboardHeight) -> CGFloat? {
        guard abs(Self.away(offset, graph: height) - away) > 0.5 else { return nil }
        return away >= height ? max(offset, height) : away
    }

    /// The least height of a page's content while the graph moves: the screen and the graph's height, so a short list
    /// can still take the graph away (only empty wall shows below its rows then, before the band).
    static func leastContent(visible: CGFloat, graph height: CGFloat = SeriesChart.dashboardHeight) -> CGFloat {
        visible + height
    }
}

struct CategoryScreen: View {
    let route: DashboardRoute
    let store: DashboardStore
    let palette: Palette
    /// The graph above the months (`DashboardLayout.showsMonthsGraph`).
    let graph: Bool
    let graphMoves: Bool
    let band: AresiumBand
    let pick: (DashboardRoute) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    private var category: Category? { store.category(route.category, side: route.side) }
    private var months: [MonthRow] { store.months(category: route.category, side: route.side) }

    var body: some View {
        let category = category
        let months = months
        let showsChart = graph && category != nil && !months.isEmpty
        // The top and the graph stand together: above the list while the graph stays, at the list's top while it moves.
        let headStays = showsChart && !graphMoves
        let summary = months.isEmpty ? nil : store.categorySummary(route.category, side: route.side)
        VStack(spacing: 0) {
            DashboardStatus(store: store, palette: palette)
            if headStays { head(summary, chart: true) }
            WordmarkScrollView {
                if category != nil {
                    VStack(spacing: 0) {
                        if !headStays { head(summary, chart: showsChart) }
                        if let note = store.paybackNote(side: route.side, scope: .overview, category: route.category) {
                            PaybackNoteLine(note: note, palette: palette).padding(.horizontal, Spacing.wall).padding(.top, 8)
                        }
                        if months.isEmpty {
                            EmptyMessage(text: store.emptyNumbersMessage, palette: palette)
                        } else {
                            // Newest first, as Numbers' months, so the latest stand right under the top; on one card

                            let amountWidth = ValueRow.amountWidth(months.map(\.total), at: typeSize)
                            CardHeading(title: String(localized: "Months"), palette: palette)
                                .padding(.top, 18).padding(.bottom, Spacing.tight)
                            VStack(spacing: 0) {
                                ForEach(Array(months.reversed().enumerated()), id: \.element.id) { offset, row in
                                    if offset > 0 { CardDivider(palette: palette) }
                                    Button { open(row.month.key) } label: {
                                        ValueRow(title: row.month.title(), category: nil, total: row.total, palette: palette,
                                                 quiet: row.month.partial, amountWidth: amountWidth)
                                    }.buttonStyle(.plain)
                                }
                            }
                            .insetCard(palette)
                        }
                    }
                } else { EmptyMessage(text: String(localized: "This category is no longer available."), palette: palette) }
            } band: { _ in band }
            .refreshable { await store.reload() }.scrollBounceBehavior(.always)
        }
    }

    @ViewBuilder private func head(_ summary: CategorySummary?, chart shows: Bool) -> some View {
        if let summary {
            CategorySummaryView(summary: summary, palette: palette).padding(.horizontal, Spacing.wall).padding(.top, 14)
                .padding(.bottom, shows ? 4 : 6)
        }
        if shows { chart(marking: summary == nil ? nil : store.monthKey(.current)) }
    }

    private func chart(marking month: String?) -> some View {
        SeriesChart(points: store.categoryChart(route.category, side: route.side),
                    color: palette.categoryLine(category?.color), palette: palette,
                    xTitle: String(localized: "Month"),
                    onPick: { index in if let month = store.monthKey(atChartIndex: index) { open(month) } },
                    marked: month.flatMap(store.chartIndex(ofMonth:)), showsXTitle: false)
        .frame(height: SeriesChart.dashboardHeight)
    }

    /// A month of this category: its payments.
    private func open(_ month: String) {
        pick(DashboardRoute(category: route.category, side: route.side, month: month, categoryID: route.categoryID))
    }
}

struct TransactionsScreen: View {
    let route: DashboardRoute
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
                LazyVStack(spacing: 0) {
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
                        // The day over its first row, as the month's list of payments groups them; its total only
                        // while no row adds up payments of several days (`PaymentList.dayTotals`).
                        if let day = PaymentDays.heading(at: index, days: days) {
                            PaymentDayHeading(date: day, total: totals.map { PaymentDays.totalText($0[day] ?? 0) })
                                .padding(.top, index == 0 ? 0 : 16)
                        }
                        let mark = ticking.map { SelectionMark(ticked: $0.isTicked(entry, in: store), palette: palette) }
                        switch entry {
                        case let .payment(row, addsUp):
                            PaymentRow(row: row, store: store, palette: palette, menu: menu, shortcuts: shortcuts,
                                       allFrom: pick, addUp: addsUp && store.offersSums ? { addUp(row) } : nil,
                                       shownAt: swiped?.id == row.id ? swiped?.points : nil, selection: mark) {
                                if ticking != nil { tick(entry) } else { selection = $0 }
                            }
                            .slideRow(entry.id, in: slide)
                            .transition(.opacity)
                        case let .summed(sum):
                            SummedPaymentGroup(sum: sum, store: store, palette: palette, menu: menu, shortcuts: shortcuts,
                                               separate: { separate(sum) }, allFrom: pick,
                                               shownAt: swiped?.id == sum.id ? swiped?.points : nil,
                                               selection: mark, select: { tick(entry) }) {
                                selection = $0
                            }
                            .slideRow(entry.id, in: slide)
                            .transition(.opacity)
                        }
                    }
                    if list.rows.isEmpty {
                        EmptyMessage(text: String(localized: "No transactions this month."), palette: palette)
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
            guard selecting else { return }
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
                selection = store.paymentList(route).rows
                    .first { $0.transaction.place.localizedCaseInsensitiveContains(arguments[index + 1]) }?.transaction
            }
            if !store.isSample, let text = LaunchArguments.value("-openName") {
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
            guard let selection = selecting.wrappedValue, selection.belongs(to: route) else { return nil }
            return selection.ids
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
        Task {
            defer { openingPayback = false }
            do {
                guard let group = try await store.paybackGroup(ids: ids) else {
                    paybackReady = false
                    return
                }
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

struct DashboardSettingsSection: View {
    let layout: DashboardLayout
    /// The Layout row: the chooser over Settings.
    let chooseLayout: () -> Void
    @Binding var splitBar: Bool
    /// The person's choices of adding up; nil in the bundled sample.
    var sums: PaymentSums? = nil
    @AppStorage(GraphMotionSetting.key) private var graphMoves = GraphMotionSetting.movesByDefault

    var body: some View {
        SettingsSection(String(localized: "Dashboard")) {
            DashboardSettingsRows(layout: layout, chooseLayout: chooseLayout, graphMoves: $graphMoves,
                                  splitBar: $splitBar, sumsEverywhere: sums.map { sums in
                                      Binding(get: { sums.choices.everywhere }, set: { sums.setEverywhere($0) })
                                  })
        }
    }
}

/// Settings → Dashboard's rows (one place for their words and look): Layout, Graph moves away (under it, in the layout that
/// offers it), Add up same names and Split bar. The person's Settings binds them to the saved settings; the tour's
/// Settings shows them as a picture of its own state (constant values, `TourSettingsSheet`).
struct DashboardSettingsRows: View {
    let layout: DashboardLayout
    let chooseLayout: () -> Void
    @Binding var graphMoves: Bool
    @Binding var splitBar: Bool
    /// Add up same names everywhere; nil: unavailable in the bundled sample.
    var sumsEverywhere: Binding<Bool>? = nil

    var body: some View {
        Button(action: chooseLayout) { SettingsRow(title: String(localized: "Layout"), value: layout.name()) }
            .buttonStyle(SettingsRowStyle())
            .accessibilityIdentifier("layout")
        if layout.offersGraphMotion {
            SettingsDivider()
            Toggle(isOn: $graphMoves) {
                Text("Graph moves away when scrolling").font(AppFont.text(15, weight: .medium))
                    .foregroundStyle(Ink.primary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 58)
            .accessibilityIdentifier("graphMoves")
        }
        if let sumsEverywhere {
            SettingsDivider()
            Toggle(isOn: sumsEverywhere) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add up same names").font(AppFont.text(15, weight: .medium)).foregroundStyle(Ink.primary)
                    Text("One row with the sum per name and month").font(AppFont.text(12))
                        .foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 58)
            .accessibilityIdentifier("sumEverywhere")
        }
        SettingsDivider()
        Toggle(isOn: $splitBar) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Split bar").font(TypeScale.rowTitle).foregroundStyle(Ink.primary)
                Text("Show each category’s share in a bar").font(AppFont.text(12))
                    .foregroundStyle(Ink.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 58)
        .accessibilityIdentifier("splitBar")
    }
}
