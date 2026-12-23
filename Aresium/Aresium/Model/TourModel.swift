import Foundation
import Observation
import os

/// Every step, in the order of all layouts. The raw value names a step (DEBUG `-tour <n>`); the card counts the steps a tour
/// shows (`steps(in:)`).
nonisolated enum TourStep: Int, CaseIterable, Sendable {
    case welcome = 1, income, month, overview, fixedCosts, graph, search, cards, category, payment, rename, switchCategory,
         payback, select, addUp, sumIcon, allFrom, categories, messages, lock, dashboardSettings, contact, importFiles,
         quickSort, done

    /// The steps a tour in this layout shows: those whose control is on its screens. The new look's tour (`newLook`) runs
    /// on the Month screen and the pages it opens: Overview, its average and graph (History) and Search are tabs there,
    /// which its one stack does not have.
    static func steps(in layout: DashboardLayout, newLook: Bool = false) -> [TourStep] {
        allCases.filter { step in
            switch step {
            case .income: !newLook && layout.start == .pages
            case .month, .cards: newLook || layout.start == .numbers
            case .overview, .fixedCosts, .search: !newLook
            case .graph: !newLook && layout.showsGraph(.overview)
            default: true
            }
        }
    }

    /// The card's sentence. It promises only what the layout's screens do (`newLook`: the new look's).
    func text(_ language: AppLanguage = .current, in layout: DashboardLayout, newLook: Bool = false) -> String {
        if newLook, let text = newLookText(language) { return text }
        return switch self {
        case .welcome: language.string("This is Aresium with made-up sample data.")
        case .income:
            layout.head(.current) == .dots ? language.string("Swipe sideways: your income.")
                                           : language.string("Swipe sideways or tap Income: your income by category.")
        case .month: language.string("Tap a month: its numbers show above.")
        case .overview: language.string("Overview shows all months.")
        case .fixedCosts:
            language.string("Your average month and its fixed costs. Tap to see rent, subscriptions and insurance, and when each is due.")
        case .graph:
            // A month's page shows its days only where it has a graph.
            layout.showsGraph(.current)
                ? language.string("Hold the graph and slide to read each month. A tap opens the month, or the day where it shows days.")
                : language.string("Hold the graph and slide to read each month. A tap opens the month.")
        case .search: language.string("Search a name, your own or the bank’s. A tap shows all its payments.")
        case .cards: language.string("Tap Expenses: the month by category.")
        case .category: language.string("Tap a category: the month’s payments.")
        case .payment: language.string("Every payment in detail.")
        case .rename: language.string("Tap the name to rename it, for this payment or all from this shop.")
        case .switchCategory: language.string("Sorted wrong? Tap the category. If asked, choose whether Aresium remembers the shop.")
        case .payback:
            language.string("Paid back by someone? If you like, link the payment here: then only your share counts.")
        case .select: language.string("Tap to select several payments and move, rename or link them at once.")
        case .addUp: language.string("Swipe a payment left: Add up makes one row of its name.")
        case .sumIcon: language.string("Open More and choose Sum same names.")
        case .allFrom: language.string("Swipe the row again: All shows every payment of the name. Hold a row for more.")
        case .categories: language.string("Choose categories and add your own. Hold a category to rename or delete it.")
        case .messages: language.string("Reminders to import and a review of each month, made on this iPhone.")
        case .lock: language.string("Protect Aresium with Face ID or a code of your own.")
        case .dashboardSettings:
            language.string("Add up same names in every list here, and choose whether the light on the silver card moves when you tilt.")
        case .contact: language.string("Questions, ideas, problems? Write to us here.")
        case .importFiles: language.string("Files from your bank, receipts and cash come in here.")
        case .quickSort:
            language.string("What an import leaves Not sorted, you go through here name by name. One tap sorts all of a name’s payments.")
        case .done: language.string("Done. Now with your own data.")
        }
    }

    /// The new look's own sentence where its screens differ: a category opens its page over the months, Display has the
    /// chrome's choices.
    private func newLookText(_ language: AppLanguage) -> String? {
        switch self {
        case .category: language.string("Tap a category: its months, and the link to each month’s payments.")
        case .dashboardSettings:
            language.string("Choose the accent and the chrome here, and add up same names in every list.")
        default: nil
        }
    }

    /// While a control is pointed at, the rest takes no taps; the swipe to income needs the whole page.
    var holdsTheRest: Bool { self != .income }

    /// The steps that show a row's swipe: its swipe and long press work on the row the ring is on (the back swipe stays
    /// off, as the header's arrow takes no taps).
    var swipesRows: Bool { self == .addUp || self == .allFrom }
}

/// The real controls the tour points at; each marks itself with `.tourAnchor(_:)`.
nonisolated enum TourTarget: Hashable, Sendable {
    case graph, importButton, settings
    /// What turns the start screen's pages: the Expenses/Income dots, or the three numbers.
    case sides
    /// The way to Overview: the start screen's switch, or its link.
    case overview
    case month(String), expensesCard
    case search
    case averageLine
    /// A category's row on the pages of categories, by the name the dashboard shows.
    case category(String)
    /// A category's page's link to its month's payments (the new look).
    case paymentsLink
    /// A payment's row in a month's list, by its id.
    case payment(String)
    case summed(String)
    case paymentName
    /// The category's chip and its pen on a payment's page.
    case change
    case payback
    case sumIcon
    case selectIcon
    case quickSortCard
    /// The tour's Settings: Data's Categories, Messages, the Lock section, Look and Lists (the old look: Dashboard's
    /// rows) and Contact & support.
    case dataRows, messagesRow, lockRow, dashboardRows, contactRow
}

/// The tour's state, one model that tests drive step by step: the step, where its dashboard is (`DashboardPlace`), which
/// of its sheets are open, and the made-up world under it. Look around (`lookAround`) is a tour without cards or steps:
/// the app's tabs over the same made-up world, with a tab and stacks of its own (`tabs`).
@MainActor @Observable
final class TourModel {
    /// Where the step's card begins on screen (global), as it is drawn (`TourGuide.cardTop`).
    var cardTop: CGFloat?
    enum Phase: Equatable {
        /// The made-up store is being filled.
        case preparing
        case running
        /// The made-up store could not be made.
        case failed(String)
        /// Ended: the made-up store is deleted.
        case ended
    }

    private(set) var phase = Phase.preparing
    private(set) var step = TourStep.welcome
    /// The guided tour: its steps and their cards over one stack (`place`). Look around has neither.
    let guided: Bool
    /// Look around's tabs: the tab shown and each tab's stack, in memory and never the app's (its links, windows and
    /// layout are its own too). Emptied when it ends.
    let tabs = DashboardCover(layout: LayoutChoice(.standard))
    /// The layout of the tour's dashboard: the one in use when it starts, which its screens and its steps follow.
    let layout: DashboardLayout
    /// The new look: the tour runs on the Month screen, its month's page and the category's page.
    let newLook: Bool
    /// "Graph moves away when scrolling" (`GraphMotionSetting`), as it was when the tour started.
    let graphMoves: Bool
    /// The steps this tour shows, in order (`TourStep.steps(in:)`).
    let steps: [TourStep]
    /// Where the tour's dashboard is: its pushed screens, Current or Overview, the page, the open payment.
    private(set) var place = DashboardPlace()
    /// The tour's Settings (its categories, and the rows to point at), and its category picker pushed there.
    private(set) var showsSettings = false
    private(set) var showsCategories = false
    var showsGuide = false
    /// The name the person added up at the Add up step (its key), so the next swipe step points at the same row.
    private(set) var addedUpName: String?
    private(set) var world: TourWorld?
    @ObservationIgnored private let makeWorld: () async throws -> TourWorld
    private static let log = Logger(subsystem: "de.ares-empire.aresium", category: "tour")

    init(layout: DashboardLayout, newLook: Bool = false, graphMoves: Bool = GraphMotionSetting.moves(),
         guided: Bool = true, makeWorld: @escaping () async throws -> TourWorld = TourModel.inShownCurrency) {
        self.layout = layout
        self.newLook = newLook
        self.graphMoves = graphMoves
        self.guided = guided
        self.steps = guided ? TourStep.steps(in: layout, newLook: newLook) : []
        self.makeWorld = makeWorld
    }

    /// The made-up world in the currency the app shows, so starting it changes no symbol.
    static let inShownCurrency: () async throws -> TourWorld = { try await TourWorld.make(currency: .current) }

    /// Look around with sample data: the tabs over the made-up world, without cards; its screens in the standard layout.
    static func lookAround(makeWorld: @escaping () async throws -> TourWorld = TourModel.inShownCurrency) -> TourModel {
        TourModel(layout: .standard, graphMoves: GraphMotionSetting.movesByDefault, guided: false, makeWorld: makeWorld)
    }

    /// How many steps this tour shows, and the current one's place among them (the card's "Step 3 of 18").
    var count: Int { steps.count }
    var number: Int { (steps.firstIndex(of: step) ?? 0) + 1 }

    /// The current card's sentence.
    var text: String { step.text(in: layout, newLook: newLook) }

    /// The step after the current one; nil at the last.
    var nextStep: TourStep? {
        guard let index = steps.firstIndex(of: step), steps.indices.contains(index + 1) else { return nil }
        return steps[index + 1]
    }

    /// Fills the made-up store, then shows `first` (the welcome; DEBUG screenshots start at any step; a step this tour
    /// leaves out starts at the one after it).
    func start(at first: TourStep = .welcome) async {
        guard phase == .preparing, world == nil else { return }
        do {
            let world = try await makeWorld()
            guard phase == .preparing else {
                world.delete()                      // ended while it was being made
                return
            }
            self.world = world
            world.dashboard.onRecategorised = { [weak self] in self?.paymentRecategorised() }
            world.dashboard.onRenamed = { [weak self] in self?.paymentRenamed() }
            world.dashboard.sums.onChange = { [weak self] in self?.sumsChanged() }
            world.dashboard.onMonthPicked = { [weak self] in self?.monthPicked() }
            phase = .running
            go(to: steps.first { $0.rawValue >= first.rawValue } ?? .welcome)
        } catch {
            Self.log.error("the tour's store was not made: \(String(describing: error), privacy: .public)")
            phase = .failed(error.localizedDescription)
        }
    }

    /// End tour (on the card at every step, the one button at the last): the made-up store is deleted; the app is as it
    /// was before.
    func end() {
        guard phase != .ended else { return }
        phase = .ended
        // Its sheets close with it, and Look around's tabs keep nothing of it.
        place.payment = nil
        closeSheets()
        tabs.closeAll()
        world?.delete()
        world = nil
    }

    /// "Next": the following step (the last ends the tour).
    func next() {
        guard phase == .running else { return }
        if let next = nextStep { go(to: next) } else { end() }
    }

    // MARK: what the person does

    /// The tour's dashboard moved (a swipe, Overview, a month, a category, a payment or a name's page opened, Back).
    /// Doing what the step asks moves on. The graph's step asks nothing (a tap on a month may open its page there, on a
    /// day a day's), nor the search's (the search and the names it opens are free to try there): Next goes on.
    func update(_ new: DashboardPlace) {
        let old = place
        place = new
        guard phase == .running else { return }
        let done: Bool
        switch step {
        case .income: done = new.side == .income && old.side != .income
        case .overview: done = scope(of: new) == .overview && scope(of: old) != .overview
        case .cards: done = new.path.count > old.path.count && new.path.last.map(Self.isMonthsCategories) == true
        // A category's payments in a month: the row opens them, or (the new look) the category's page, whose link does.
        case .category: done = new.path.count > old.path.count && new.path.last?.isCategoryList == true
        case .payment: done = new.payment != nil && old.payment == nil
        case .allFrom: done = new.path.count > old.path.count && new.path.last?.isNamePage == true
        case .quickSort: done = old.quickSort != nil && new.quickSort == nil
        default: done = false
        }
        if done { next() }
    }

    /// A month was chosen for the start screen (a row of Numbers' months).
    func monthPicked() {
        if phase == .running && step == .month { next() }
    }

    /// The gear: the tour's Settings.
    func openSettings() { showsSettings = true }

    func closeSettings() {
        showsSettings = false
        showsCategories = false
    }

    /// Settings → Categories, pushed or popped.
    func setCategoriesShown(_ shown: Bool) { showsCategories = shown }

    /// The import button: in the tour it only answers the import step (no file is picked into the made-up store).
    func importTapped() {
        if phase == .running && step == .importFiles { next() }
    }

    /// A row of the tour's Settings (Own names, Messages, the Lock, the Dashboard's switches, Contact & support): in the
    /// tour it only answers the step that points at it. No lock is set, no message planned, no form opens, nothing is
    /// sent, no setting changes.
    func settingsRowTapped(_ row: TourTarget) {
        if phase == .running && target == row { next() }
    }

    /// A payment's category change finished (its sheet closed, the shop question answered).
    func paymentRecategorised() {
        if phase == .running && step == .switchCategory { next() }
    }

    /// A payment's name was saved (on its page, the shop's other payments asked about).
    func paymentRenamed() {
        if phase == .running && step == .rename { next() }
    }

    /// The tour's choices of adding up changed (in memory, its own): the Add up step goes on once a name is added up
    /// in the list (the swipe's or the long press's Add up), the icon's step with its tap.
    func sumsChanged() {
        guard phase == .running else { return }
        switch step {
        case .addUp:
            guard let list = shownList?.list, let sum = list.firstSummed else { return }
            addedUpName = sum.key
            next()
        case .sumIcon:
            next()
        default:
            break
        }
    }

    // MARK: where the tour points

    /// The control the current step points at, nil when none (the first and last step; while the person works in a
    /// sheet the step leads to, or looks at a page the step does not point into).
    var target: TourTarget? {
        guard phase == .running else { return nil }
        switch step {
        case .welcome, .done: return nil
        case .income: return .sides
        case .month: return monthRow.map { .month($0) }
        case .overview: return .overview
        // On the fixed costs page and the names it opens, nothing: free to try until Next, as at Search.
        case .fixedCosts: return scope(of: place) == .overview && side == .expenses ? .averageLine : nil
        // Overview's graph, and that of a month it opens; a month's page without one, nothing: free to try until Next.
        case .graph: return scope(of: place).map(layout.showsGraph) == true ? .graph : nil
        // The magnifying glass on the start screen; on the search's page and the names it opens, nothing: free to try.
        case .search: return place.path.isEmpty ? .search : nil
        case .cards: return place.path.isEmpty ? .expensesCard : nil
        // The row; on the category's page it opens (the new look), its link to the month's payments.
        case .category: return categoryPageLinks ? .paymentsLink : firstCategory.map { .category($0) }
        case .payment: return firstPayment.map { .payment($0.id) }
        case .rename: return place.payment != nil ? .paymentName : firstPayment.map { .payment($0.id) }
        case .switchCategory: return place.payment != nil ? .change : firstPayment.map { .payment($0.id) }
        // The sample's trip on its page (and the payment it opens from its link, on the same sheet); closed, nothing.
        case .payback: return place.payment != nil ? .payback : nil
        // The list's select icon; while the person tries selecting, nothing: the list, its bar and its windows are free.
        case .select: return place.payment == nil && place.selection == nil && offersSelection ? .selectIcon : nil
        case .addUp: return place.payment == nil ? addUpRow.map { .payment($0.id) } : nil
        case .sumIcon: return place.payment == nil && shownList?.list.canSum == true ? .sumIcon : nil
        case .allFrom: return place.payment == nil ? allFromRow : nil
        case .categories: return showsCategories ? nil : showsSettings ? .dataRows : .settings
        case .messages: return showsSettings ? .messagesRow : .settings
        case .lock: return showsSettings ? .lockRow : .settings
        case .dashboardSettings: return showsSettings ? .dashboardRows : .settings
        case .contact: return showsSettings ? .contactRow : .settings
        case .importFiles: return .importButton
        // Not sorted's card; while the quick sort is open, nothing: its cards are free to sort on the tour's store.
        case .quickSort: return place.quickSort == nil && notSortedShown ? .quickSortCard : nil
        }
    }

    var holdsTheScreen: Bool { target != nil && step.holdsTheRest }

    /// The rows' swipe and long press: wherever the tour does not hold the screen, and at the steps that show the swipe
    /// (`TourStep.swipesRows`) on the row the ring is on (the veil keeps the other rows' touches off).
    var rowShortcuts: Bool { !holdsTheScreen || step.swipesRows }

    /// What the pages of categories on top of a place count: the start screen's, a month's page or Overview's; nil on every
    /// other screen, the start screen of Numbers and the new look's Month screen included.
    private func scope(of place: DashboardPlace) -> DashboardScope? {
        guard let page = place.path.last else {
            return !newLook && layout.start == .pages ? DashboardScope(current: place.current) : nil
        }
        if let month = page.monthPage { return .month(month) }
        if page.monthScreenPage == .categories, let month = page.month { return .month(month) }
        return page.overview ? .overview : nil
    }

    /// A month's categories on one side: the page an Expenses card opens (Numbers' or the new look's).
    private static func isMonthsCategories(_ route: DashboardRoute) -> Bool {
        route.monthPage != nil || route.monthScreenPage == .categories
    }

    /// The side those pages show: the start screen's, or the one a page opened on (it turns only where the tour points at
    /// nothing).
    private var side: DashboardSide { place.path.last?.side ?? place.side }

    /// The month step's row: the newest month that is over and isn't the one shown above already (the new look: among
    /// the Month screen's months).
    private var monthRow: String? {
        guard place.path.isEmpty, let dashboard = world?.dashboard else { return nil }
        if newLook {
            let root = dashboard.monthRoot()
            // Among the open year's months, the ones the list shows.
            let open = root.years.first { year in year.months.contains { $0.key == root.chosen } }?.months ?? root.months
            let rows = open.filter { $0.key != root.chosen }
            return (rows.first { !$0.running } ?? rows.first)?.key
        }
        guard let months = dashboard.resultMonths else { return nil }
        let rows = months.years.flatMap(\.rows).filter { $0.month != dashboard.currentMonth?.key }
        return (rows.first { !$0.running } ?? rows.first)?.month
    }

    /// The category row the category step points at: the tour's first category when the page shows it, else the
    /// page's first row (the new look: its first category, as Not sorted opens no category's page there).
    private var firstCategory: String? {
        guard let dashboard = world?.dashboard, let scope = scope(of: place) else { return nil }
        let rows = dashboard.rows(side: side, scope: scope)
        if let preferred = world?.firstCategory, rows.contains(where: { $0.category.name == preferred }) { return preferred }
        if newLook { return rows.first { $0.category.name != CategoryName.uncategorised }?.category.name }
        return rows.first?.category.name
    }

    /// A category's page is on top and links to its month's payments (`CategoryPage.paymentsRoute`).
    private var categoryPageLinks: Bool {
        guard let dashboard = world?.dashboard, let page = place.path.last, page.monthScreenPage == .category else {
            return false
        }
        return dashboard.categoryPage(page.category, side: page.side, month: page.month)?.paymentsRoute != nil
    }

    /// The category's month list on top of the tour's dashboard, as its rows show (names added up as chosen), if one is.
    private var shownList: (route: DashboardRoute, list: PaymentList)? {
        guard let dashboard = world?.dashboard, let route = place.path.last, route.isCategoryList else { return nil }
        return (route, dashboard.paymentList(route))
    }

    private var notSortedShown: Bool {
        guard let dashboard = world?.dashboard, let route = shownList?.route else { return false }
        return dashboard.offersQuickSort(on: route)
    }

    /// The month list on screen can select (the select step's icon shows).
    private var offersSelection: Bool {
        guard let dashboard = world?.dashboard, let route = shownList?.route else { return false }
        return dashboard.offersSelection(on: route)
    }

    /// The first payment of the month list on screen, if one is (a single row: nothing is added up before the Add up
    /// step).
    private var firstPayment: Transaction? {
        guard let dashboard = world?.dashboard, let route = place.path.last, route.isCategoryList else { return nil }
        return dashboard.paymentList(route).rows.first?.transaction
    }

    /// The Add up step's row: the list's first single row whose name has more payments there (its swipe offers Add up).
    private var addUpRow: Transaction? {
        guard let list = shownList?.list else { return nil }
        for case let .payment(row, addsUp) in list.entries where addsUp { return row.transaction }
        return nil
    }

    /// The All step's row: the name added up at the Add up step (its summed row, or its first row when separated
    /// again), else the list's first name with more payments there.
    private var allFromRow: TourTarget? {
        guard let list = shownList?.list else { return nil }
        if let key = addedUpName, list.sumKeys.contains(key) {
            if list.summed(key) != nil { return .summed(key) }
            if let row = list.rows.first(where: { PaymentList.nameKey($0.transaction) == key }) {
                return .payment(row.transaction.id)
            }
        }
        for entry in list.entries {
            switch entry {
            case let .summed(sum): return .summed(sum.key)
            case let .payment(row, addsUp) where addsUp: return .payment(row.transaction.id)
            default: continue
            }
        }
        return nil
    }

    // MARK: getting each step's screen ready

    private func go(to step: TourStep) {
        self.step = step
        prepare(step)
    }

    /// What a step needs on screen, without undoing what the person just did: the step before's action stays (the
    /// income page stays after the swipe, Overview for the graph after it was tapped, the name's page the swipe's All
    /// opened while the gear is pointed at).
    private func prepare(_ step: TourStep) {
        place.selection = nil
        switch step {
        case .welcome, .month, .search, .cards, .importFiles, .done: toStart()
        // This month's expenses, also when the person looked at Overview or at income before.
        case .income, .category: showPages(.current)
        case .overview:
            toStart()
            place.current = true
        // Overview's line and its months: the ones a hold on the graph reads and a tap opens.
        case .fixedCosts, .graph: showPages(.overview)
        case .payment:
            closeSheets()
            showList()
        case .rename, .switchCategory:
            closeSheets()
            showList()
            if place.payment == nil { place.payment = firstPayment }
        case .payback:
            closeSheets()
            showList()
            place.payment = world?.paybackTrip.flatMap { world?.dashboard.bankPayment($0) } ?? place.payment
        case .select, .addUp, .sumIcon, .allFrom:
            // The list under the payment's page, which closes.
            closeSheets()
            place.payment = nil
            showList()
        case .categories:
            // The gear is in every screen's header: the page stays, the payment closes. The new look's pages of the
            // Month screen have no gear: back to the nearest that has one.
            closeSheets()
            place.payment = nil
            if newLook {
                while place.path.last?.monthScreenPage != nil { place.path.removeLast() }
            }
        case .quickSort:
            // This month's Not sorted list, with the card at its top.
            showMonthList(CategoryName.uncategorised)
        case .messages, .lock, .dashboardSettings, .contact:
            // The tour's Settings, open on its rows (the category picker closes).
            showsGuide = false
            showsCategories = false
            place.payment = nil
            showsSettings = true
        }
    }

    private func toStart() {
        closeSheets()
        place.payment = nil
        place.path = []
    }

    private func closeSheets() {
        showsSettings = false
        showsCategories = false
        showsGuide = false
        place.quickSort = nil
    }

    /// The expenses by category of the month shown or of Overview: on the start screen, or on the page that its card or its
    /// link opens, where it has none itself.
    private func showPages(_ scope: DashboardScope) {
        toStart()
        place.side = .expenses
        if newLook {
            // The month's page, as the Expenses card opens it (the new look's tour has no Overview).
            guard let month = world?.dashboard.currentMonth?.key else { return }
            place.path = [.monthCategories(month: month, side: .expenses)]
            return
        }
        switch layout.start {
        case .pages:
            place.current = scope.isMonth
        case .numbers:
            guard scope.isMonth else { return place.path = [.overview()] }
            guard let month = world?.dashboard.currentMonth?.key else { return }
            place.path = [DashboardRoute(monthPage: month, side: .expenses)]
        }
    }

    /// A category's payments in the month shown, over the page whose row opens them: in the new look the month's page,
    /// then the category's page and its link to the month's payments (Not sorted's row opens its payments itself).
    private func showMonthList(_ category: String?) {
        showPages(.current)
        guard let dashboard = world?.dashboard, let category = category ?? firstCategory else { return }
        guard newLook, let month = dashboard.currentMonth?.key else {
            return place.path.append(dashboard.route(category: category, side: .expenses, scope: .current))
        }
        if category != CategoryName.uncategorised {
            place.path.append(dashboard.categoryRoute(category, side: .expenses, month: month))
        }
        place.path.append(dashboard.route(category: category, side: .expenses, scope: .month(month)))
    }

    /// A category's month list on top of the stack: the one shown, or the one a page shown was opened from (back to
    /// it); in the new look, on a category's page, its month's payments as its link opens them; else the month's of the
    /// tour's first category.
    private func showList() {
        if let index = place.path.lastIndex(where: \.isCategoryList) {
            if index < place.path.count - 1 { place.path.removeSubrange((index + 1)...) }
            return
        }
        if newLook, let dashboard = world?.dashboard, let page = place.path.last, page.monthScreenPage == .category,
           let month = page.month {
            return place.path.append(dashboard.route(category: page.category, side: page.side, scope: .month(month)))
        }
        showMonthList(nil)
    }
}

extension DashboardRoute {
    /// A category's payments in one month (not a name's, the Cash page's, a month's page or a page of the Month
    /// screen, which carry a month too).
    var isCategoryList: Bool { month != nil && !cash && name == nil && monthPage == nil && monthScreenPage == nil }
    /// A name's page with its months (not one of its month's pages).
    var isNamePage: Bool { name != nil && month == nil }
}

extension PaymentList {
    /// The first name added up in the list, if any.
    var firstSummed: SummedPayments? {
        for case let .summed(sum) in entries { return sum }
        return nil
    }
}

/// The tour's made-up world: a phone store in a temporary folder of its own, filled through the real import with
/// `TourData`, and the dashboard, imports and widget numbers that go with it (the widget numbers in that folder too, never
/// the App Group). `delete()` removes the folder; nothing here ever opens `PhoneStorage.standard`.
@MainActor
final class TourWorld {
    /// The folder's name starts with this; a folder left by a tour that never ended (the app was closed) is removed at
    /// the next launch (`removeLeftovers`).
    static let folderPrefix = "aresium-tour-"
    /// Roots are registered before opening their stores so cleanup also spares tours still being built.
    private static var liveRoots: Set<URL> = []

    let root: URL
    let phone: PhoneBackend
    let dashboard: DashboardStore
    let imports: ImportStore
    /// The name the dashboard shows for the tour's first category (Groceries in the app's language).
    let firstCategory: String?
    let paybackTrip: String?
    private static let log = Logger(subsystem: "de.ares-empire.aresium", category: "tour")

    private init(root: URL, phone: PhoneBackend, dashboard: DashboardStore, imports: ImportStore, firstCategory: String?,
                 paybackTrip: String?) {
        self.root = root
        self.phone = phone
        self.dashboard = dashboard
        self.imports = imports
        self.firstCategory = firstCategory
        self.paybackTrip = paybackTrip
    }

    isolated deinit { Self.liveRoots.remove(root) }

    /// Makes and fills the store in a new folder inside `parent` (the app's temporary folder; tests give their own).
    /// Its file is in `currency`, which decides what it adds up in.
    static func make(in parent: URL = FileManager.default.temporaryDirectory, now: Date = .now,
                     currency: HomeCurrency = .euro,
                     makeEngine: () async throws -> AresiumEngine = { try await AresiumEngine.bundledForPhone() }) async throws -> TourWorld {
        let root = parent.appending(path: folderPrefix + UUID().uuidString, directoryHint: .isDirectory)
        liveRoots.insert(root)
        do {
            let storage = PhoneStorage(root: root)
            let ledger = try await Task.detached { try storage.open() }.value
            let phone = PhoneBackend(ledger: ledger, engine: try await makeEngine(),
                                     defaults: UserDefaults(suiteName: "aresium.phone.tour")!)
            phone.today = { LedgerExport.day(now) }
            try await phone.load()
            for id in TourData.chosen { try await ledger.choose(id) }
            try await phone.addCustom(named: TourData.customName(), side: .spend)
            _ = try await phone.importFiles([TourData.bankFile(now: now, currency: currency)])
            try await ledger.renameMadeUpAccounts(to: TourData.accountName)
            try await phone.refresh()
            let trip = try await TourData.linkSamplePayback(in: phone)
            let widgetFolder = root.appending(path: "widget", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: widgetFolder, withIntermediateDirectories: true)
            // The tour's own folder and open gate: never the App Group's, whatever the lock.
            let widget = WidgetSnapshotPublisher(store: WidgetSnapshotStore(directory: widgetFolder),
                                                 gate: WidgetGate(allowsAmounts: true), reloadTimelines: {})
            // Beside the person's own store: this one must not change what their amounts are written in.
            let dashboard = DashboardStore(phone: phone, widgetPublisher: widget,
                                           sums: PaymentSums(), showsCurrency: false)
            await dashboard.reload()
            if let error = dashboard.error { throw TourError.dashboard(error) }
            let first = try await phone.categories().name(of: TourData.firstCategory)
            return TourWorld(root: root, phone: phone, dashboard: dashboard, imports: ImportStore(dashboard: dashboard),
                             firstCategory: first, paybackTrip: trip)
        } catch {
            try? FileManager.default.removeItem(at: root)
            liveRoots.remove(root)
            throw error
        }
    }

    /// Deletes the made-up store's folder (only ever a tour's own).
    func delete() {
        guard root.lastPathComponent.hasPrefix(Self.folderPrefix) else { return }
        defer { Self.liveRoots.remove(root) }
        do { try FileManager.default.removeItem(at: root) }
        catch { Self.log.error("the tour's folder was not deleted: \(String(describing: error), privacy: .public)") }
    }

    /// Removes tour folders left by earlier launches, sparing stores this process is opening or using.
    static func removeLeftovers(in parent: URL = FileManager.default.temporaryDirectory) {
        let folders = (try? FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? []
        let livePaths = Set(liveRoots.map { $0.resolvingSymlinksInPath().standardizedFileURL.path })
        for folder in folders where folder.lastPathComponent.hasPrefix(folderPrefix)
            && !livePaths.contains(folder.resolvingSymlinksInPath().standardizedFileURL.path) {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    enum TourError: LocalizedError {
        case dashboard(String)
        var errorDescription: String? {
            switch self { case .dashboard(let message): message }
        }
    }
}
