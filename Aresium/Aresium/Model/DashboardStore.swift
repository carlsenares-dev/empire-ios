import Foundation
import Observation

nonisolated enum DashboardSide: String, Codable, CaseIterable, Hashable, Sendable {
    case expenses, income
    var title: String { self == .expenses ? String(localized: "Expenses") : String(localized: "Income") }
    var caption: String { self == .expenses ? String(localized: "spent") : String(localized: "received") }
}

struct DisplayRow: Identifiable {
    let category: Category
    let total: Double
    var id: String { category.name }
}

struct MonthRow: Identifiable {
    let month: Month
    let total: Double
    var id: String { month.key }
}

struct TransactionRow: Identifiable {
    let transaction: Transaction
    let tagged: Bool
    var id: String { transaction.id }
}

nonisolated enum DashboardScope: Hashable {
    case current, opening, overview
    case month(String)

    /// The start screen's range picker: Current (true) or Overview (false).
    init(current: Bool) { self = current ? .current : .overview }

    /// A scope of one month (Current or a month's page): its graph is the days', a category opens that month's payments.
    var isMonth: Bool { self != .overview }

    /// The start screen's Current, with its way to another month.
    var isCurrent: Bool { self == .current || self == .opening }
}

enum CategoryRoute {
    /// A month's scope opens the category's payments in that month; without a month (Overview, or before the dashboard
    /// has one) the category's page over every month.
    static func route(category: String, side: DashboardSide, current: Bool, currentMonth: String?) -> DashboardRoute {
        guard current, let currentMonth else { return .categoryPage(category, side: side, month: nil, id: nil) }
        return DashboardRoute(category: category, side: side, month: currentMonth)
    }
}

extension Transaction {
    nonisolated static func listOrder(_ first: Transaction, _ second: Transaction) -> Bool {
        first.day == second.day ? first.date < second.date : first.day < second.day
    }
}

struct ChartPoint: Identifiable {
    let index: Int
    /// The axis's label: the day ("14") or the month ("Sep").
    let label: String
    let value: Double
    let title: String
    let running: Bool
    /// Lines with different segments never connect across an unknown balance.
    let segment: Int
    var id: Int { index }

    nonisolated init(index: Int, label: String, value: Double, title: String? = nil, running: Bool = false,
                     segment: Int = 0) {
        self.index = index
        self.label = label
        self.value = value
        self.title = title ?? label
        self.running = running
        self.segment = segment
    }
}

@MainActor @Observable
final class DashboardStore {
    private(set) var dashboard: Dashboard? {
        didSet { revision &+= 1 }
    }
    private(set) var revision = 0
    /// The names the last dashboard published moved (`NameMoves`); the dashboard's pages follow them.
    private(set) var nameMoves = NameMoves()
    let sums: PaymentSums
    /// The payment lists built since the dashboard or the choices last changed (`paymentList(category:month:side:)`).
    @ObservationIgnored var builtLists = PaymentListCache()
    @ObservationIgnored var builtNamePages = NamePageCache()
    @ObservationIgnored var builtNameSearch = NameSearchCache()
    @ObservationIgnored var builtDays = DayPaymentsCache()
    @ObservationIgnored var builtNotCounted = NotCountedCache()
    @ObservationIgnored var builtPaybackNames = PaybackNamesCache()
    @ObservationIgnored var builtResultMonths: (revision: Int, months: ResultMonths)?
    @ObservationIgnored var builtNameRanking: (revision: Int, ranking: NameRanking)?
    @ObservationIgnored var builtPaybackTotals: (revision: Int, totals: PaybackTotals)?
    @ObservationIgnored var builtMonthRoot: MonthRootCache?
    private(set) var builtQuickSort = QuickSortCache()
    private(set) var builtFixedCosts = FixedCostsCache()
    @ObservationIgnored private var averageEngine: AresiumEngine?
    var messages: AresiumMessages?
    enum CurrentChoice: Equatable {
        case month(String)
        case review(String)
        case newest
    }
    private(set) var currentChoice: CurrentChoice?
    private(set) var openedOn: String?
    @ObservationIgnored private let clock: (() -> Date)?
    @ObservationIgnored private var leftApp = false
    private(set) var isLoading = false
    private(set) var error: String?
    private let sample: Dashboard?
    let isSample: Bool
    let widgetPublisher: WidgetSnapshotPublisher
    /// Whether the app's amounts follow this store's currency. Not for a made-up store beside the person's own.
    @ObservationIgnored private let showsCurrency: Bool
    /// The home currency changed, and no dashboard counted in it has been shown yet.
    @ObservationIgnored private(set) var awaitsRebuild = false
    /// Counts how often another home currency came in place of the shown one: the person's choice, a restore, a first import.
    private(set) var homeChanges = 0
    /// What the store adds up in (nil: nothing has decided it), as last read, and whether the person just chose it.
    @ObservationIgnored var onHomeSettled: ((HomeCurrency?, _ chosen: Bool) -> Void)?
    /// The widgets' numbers could not be removed: older ones may still be there.
    @ObservationIgnored private var widgetIsStale = false
    /// Nil until the phone's store opens, and in the bundled sample.
    private(set) var phone: PhoneBackend?
    private var fetchGeneration = 0
    private(set) var lastSuccessfulLoad: Date?
    #if DEBUG
    @ObservationIgnored var beforePublish: ((Dashboard) async -> Void)?
    #endif
    /// The person's categories the shown dashboard was built with (`reloadIfCategoriesChanged`).
    @ObservationIgnored private var builtChosen: [ChosenCategory]?
    @ObservationIgnored private var publishedRevision: (BatchSaveObserver, LedgerRevision)?
    private var foregroundRefreshing = false
    /// Told when a payment's category change is finished: its sheet closed after Switch or Add, the shop question
    /// answered (the tour moves on with it).
    @ObservationIgnored var onRecategorised: (() -> Void)?
    @ObservationIgnored var onRenamed: (() -> Void)?
    @ObservationIgnored var onMonthPicked: (() -> Void)?

    init(phone: PhoneBackend? = nil, sample: Dashboard? = nil,
         widgetPublisher: WidgetSnapshotPublisher = .temporary(), sums: PaymentSums = PaymentSums(),
         clock: (() -> Date)? = nil, showsCurrency: Bool = true) {
        self.phone = phone
        self.showsCurrency = showsCurrency
        self.sample = sample
        self.widgetPublisher = widgetPublisher
        self.sums = sums
        self.clock = clock
        openedOn = clock.map { ReceiptDay.day($0()) }
        isSample = sample != nil
        phone?.admissionDidChange = { [weak self] in await self?.invalidateAdmission() }
        // The lock opened the widgets' gate (no lock after all, or one turned off, also after an earlier try failed):
        // they get the numbers shown now again, as none were kept for them while it was closed.
        widgetPublisher.gate.onOpen { [weak self] in self?.republishWidget() }
    }

    /// Show a different store and supersede any load still running on the previous one. `home`: what the store adds up
    /// in; nil while nothing has decided it.
    func use(_ phone: PhoneBackend?, home: HomeCurrency? = nil) {
        guard phone !== self.phone else { return }
        self.phone?.admissionDidChange = nil
        self.phone = phone
        phone?.admissionDidChange = { [weak self] in await self?.invalidateAdmission() }
        currentChoice = nil
        messages?.setStore(phone?.ledger)
        fetchGeneration += 1
        isLoading = false
        dashboard = nil
        publishedRevision = nil
        lastSuccessfulLoad = nil
        error = nil
        awaitsRebuild = false
        showCurrency(home ?? HomeProposal.current)
    }

    private func showCurrency(_ currency: HomeCurrency) {
        if showsCurrency { HomeCurrency.show(currency) }
    }

    func reload(language: AppLanguage = .current) async {
        guard !isLoading else { return }
        guard isSample || phone != nil else { return }
        isLoading = true
        error = nil
        let fetch = fetchGeneration
        let phone = phone
        let current = { fetch == self.fetchGeneration && phone === self.phone }
        defer { if current() { isLoading = false } }
        if widgetIsStale { clearWidget(reporting: false) }
        // Read before building: a category made meanwhile leaves this older, so the next check builds again.
        let chosen = phone?.summary.chosen
        do {
            let observer = await phone?.ledger.batchObserver()
            for _ in 0..<3 {
                let token = observer?.token
                let loaded: Dashboard
                if let sample { loaded = sample }
                else if let phone { loaded = try await phone.dashboard(language: language) }
                else { return }
                guard current() else { return }
                let groups = phone != nil ? await QuickSortCache.build(loaded) : []
                let marks = try await phone?.ledger.fixedCostMarks() ?? []
                let engine: AresiumEngine
                if let phone { engine = phone.engine }
                else if let averageEngine { engine = averageEngine }
                else {
                    engine = try await Task.detached(priority: .userInitiated) { try AresiumEngine.bundled() }.value
                    averageEngine = engine
                }
                let fixed = try await FixedCostsCache.build(loaded, marks: marks, engine: engine,
                                                            includeFixedCosts: phone != nil)
                #if DEBUG
                await beforePublish?(loaded)
                #endif
                guard current() else { return }
                if let token, loaded.ledgerRevision != token { continue }
                // Numbers in another currency are only for a task that still wants them. No await from here to `publish`.
                if awaitsRebuild || showsCurrency && loaded.homeCurrency != HomeCurrency.current { try Task.checkCancellation() }
                let publish = {
                    if let observer, let token { self.publishedRevision = (observer, token) }
                    else { self.publishedRevision = nil }
                    let moved = NameMoves.payments(from: self.dashboard?.nameGroups, to: loaded)
                    PickerTiming.measure("dashboard.publish") {
                        // In the same turn: no number is ever shown with another currency's symbol.
                        self.showCurrency(loaded.homeCurrency)
                        self.awaitsRebuild = false
                        self.dashboard = loaded
                        self.builtQuickSort = QuickSortCache(revision: self.revision, groups: groups)
                        self.builtFixedCosts = FixedCostsCache(revision: self.revision, analysis: fixed)
                        self.builtChosen = chosen
                        self.lastSuccessfulLoad = .now
                        do { try self.publishWidget(loaded) }
                        catch { self.error = error.localizedDescription }
                    }
                    if !moved.isEmpty { self.nameMoves = NameMoves(number: self.nameMoves.number + 1, payments: moved) }
                }
                if let observer, let token {
                    guard observer.publish(at: token, publish) else { continue }
                } else {
                    publish()
                }
                messages?.dashboardBuilt(loaded)
                return
            }
            // The store changed under every try. Numbers shown before stay; after a change of the currency there are none.
            if awaitsRebuild { throw BatchChangeError.changed }
        } catch {
            guard current() else { return }
            self.error = error.localizedDescription
        }
    }

    var emptyNumbersMessage: String {
        everyImportLeftOut ? String(localized: "No payments in the numbers.") : String(localized: "No payments recorded.")
    }

    var everyImportLeftOut: Bool {
        guard phone != nil, let dashboard else { return false }
        return dashboard.everyImportLeftOut
    }

    var currentLedgerRevision: LedgerRevision? { publishedRevision?.1 }

    /// The widgets' gate opened: they get the numbers shown now again (none were kept for them while it was closed).
    func republishWidget() {
        guard let dashboard else { return }
        do {
            if let (observer, token) = publishedRevision {
                _ = try observer.publish(at: token) { try publishWidget(dashboard) }
            } else if phone == nil {
                try publishWidget(dashboard)
            }
        } catch { self.error = error.localizedDescription }
    }

    private func publishWidget(_ dashboard: Dashboard) throws {
        try widgetPublisher.publish(dashboard)
        widgetIsStale = false
    }

    private func clearWidget(reporting: Bool = true) {
        do {
            try widgetPublisher.clear()
            widgetIsStale = false
        } catch {
            widgetIsStale = true
            if reporting { self.error = error.localizedDescription }
        }
    }

    /// Takes the numbers off the screens, out of the messages and out of the widgets, and supersedes a running load.
    private func dropShown() {
        fetchGeneration += 1
        isLoading = false
        dashboard = nil
        publishedRevision = nil
        messages?.dashboardBuilt(nil)
        clearWidget()
    }

    private func invalidateAdmission() async {
        dropShown()
        await reload()
    }

    // MARK: the home currency

    /// What the shown amounts are in; a view that reads it follows a change.
    var home: HomeCurrency {
        _ = homeChanges                                         // `current` itself can't be observed
        return dashboard?.homeCurrency ?? .current
    }

    /// What the store adds up in from now on. Throws when the choice was not saved; then nothing changed. A dashboard
    /// that can't be rebuilt leaves none, with its error, and amounts are written and read in the new currency.
    func changeHome(to currency: HomeCurrency) async throws {
        guard let phone else { throw BatchChangeError.unavailable }
        guard try await phone.setHomeCurrency(currency), phone === self.phone else { return }
        dropShown(for: currency)
        onHomeSettled?(currency, true)
        await reload()
    }

    /// After a restore or an import, which can decide the store's home currency: the results' offer hears of it. When that
    /// isn't the one shown, no number stays, and amounts are written and read in the saved one. The caller reloads.
    func homeSettled() async {
        guard let phone else { return }
        let decided: HomeCurrency?
        do { decided = try await phone.ledger.homeCurrency() } catch { return }
        guard phone === self.phone else { return }
        onHomeSettled?(decided, false)
        let home = decided ?? HomeProposal.current
        guard showsCurrency, home != HomeCurrency.current else { return }
        dropShown(for: home)
    }

    private func dropShown(for home: HomeCurrency) {
        dropShown()
        // Coming back to the app tries again at once.
        lastSuccessfulLoad = nil
        awaitsRebuild = true
        showCurrency(home)
        homeChanges += 1
    }

    /// Passing nil clears the typed closing. The edit is bound to the displayed ledger revision.
    func setTypedBalance(_ balance: TypedBalance?, accountID: String, matching token: LedgerRevision) async throws {
        guard let phone, token == currentLedgerRevision else { throw BatchChangeError.changed }
        guard try await phone.setTypedBalance(balance, accountID: accountID, matching: token), phone === self.phone else { return }
        await reloadAfterImport()
    }

    func reloadAfterImport() async {
        // Supersede a fetch started before the import, preserving the visible dashboard meanwhile.
        fetchGeneration += 1
        isLoading = false
        await reload()
    }

    func clear(clearWidget: Bool = true) {
        fetchGeneration += 1
        isLoading = false
        dashboard = nil
        publishedRevision = nil
        messages?.dashboardBuilt(nil)
        lastSuccessfulLoad = nil
        error = nil
        awaitsRebuild = false
        showCurrency(HomeProposal.current)
        if clearWidget { self.clearWidget() }
    }

    /// Tells the widgets whether red mode is on (otherwise they follow the home screen's light or dark).
    func setWidgetRedMode(_ red: Bool) {
        do { try widgetPublisher.setRedMode(red) } catch { self.error = error.localizedDescription }
    }

    func transactionDetailStore(for transaction: Transaction) -> TransactionDetailStore {
        TransactionDetailStore(transaction: transaction, dashboardStore: self)
    }

    // A refresh already in flight may predate the save. Supersede it so the new
    // dashboard always comes from a request made after the transaction changed.
    func reloadAfterTransactionChange(language: AppLanguage = .current) async {
        fetchGeneration += 1
        isLoading = false
        await reload(language: language)
    }

    func reloadIfCategoriesChanged() async {
        guard let phone, dashboard != nil, builtChosen != phone.summary.chosen else { return }
        await reloadAfterTransactionChange()
    }

    /// Coming to the foreground: the dashboard is built again when it is older than 5 minutes (a new day, a new month).
    func refreshOnForeground(now: Date = .now) async {
        messages?.refresh()
        guard !isSample, phone != nil, !foregroundRefreshing, !isLoading else { return }
        foregroundRefreshing = true
        defer { foregroundRefreshing = false }
        if lastSuccessfulLoad.map({ now.timeIntervalSince($0) > 5 * 60 }) ?? true { await reload() }
    }

    /// Widget category links carry a shown name and open the category's payments in the month shown. An old name after
    /// rename/removal opens the dashboard.
    func widgetCategoryRoute(_ name: String) -> DashboardRoute? {
        if let phone, let catalog = phone.catalog {
            let list = PhoneCategoryList(catalog: catalog, chosen: phone.summary.chosen)
            if list.id(named: name) == nil {
                let built = PhoneCategoryList(catalog: catalog, chosen: builtChosen ?? [])
                // Engine-only buckets may still be linked; a category from the older dashboard must not be.
                guard built.id(named: name) == nil,
                      dashboard?.categories.contains(where: { $0.name == name }) == true else { return nil }
            }
        }
        return route(category: name, side: .expenses, scope: .current)
    }

    /// A category's page on `side`, opening on `month` (from History: counting `period` until a month is chosen), with
    /// the category's stable id where the phone's list has one.
    func categoryRoute(_ name: String, side: DashboardSide, month: String?, period: HistoryPeriod? = nil) -> DashboardRoute {
        var id: String?
        if let phone, let catalog = phone.catalog {
            id = PhoneCategoryList(catalog: catalog, chosen: phone.summary.chosen).id(named: name)
        }
        return .categoryPage(name, side: side, month: month, id: id, period: period)
    }

    /// Where a tap on a category in the start screen leads (`CategoryRoute`).
    func route(category: String, side: DashboardSide, current: Bool) -> DashboardRoute {
        route(category: category, side: side, scope: DashboardScope(current: current))
    }

    /// Where a tap on a category of a page leads: that month's payments for a month's scope, its months in Overview.
    func route(category: String, side: DashboardSide, scope: DashboardScope) -> DashboardRoute {
        var route = CategoryRoute.route(category: category, side: side, current: scope.isMonth, currentMonth: monthKey(scope))
        if let phone, let catalog = phone.catalog {
            route.categoryID = PhoneCategoryList(catalog: catalog, chosen: phone.summary.chosen).id(named: category)
        }
        return route
    }

    /// The month a scope counts (`YYYY-MM`): Current's (`currentMonth`) or a month page's own; nil for Overview.
    func monthKey(_ scope: DashboardScope) -> String? {
        switch scope {
        case .current: currentMonth?.key
        case .opening: openingMonth?.key
        case .overview: nil
        case let .month(key): key
        }
    }

    /// A month's point on a graph over every month: its index (`monthKey(atChartIndex:)` the other way).
    func chartIndex(ofMonth key: String) -> Int? { dashboard?.months.firstIndex { $0.key == key } }

    /// The month a graph's point stands for, on a graph over every month (Overview's, a category's, a name's): its key.
    func monthKey(atChartIndex index: Int) -> String? {
        guard let months = dashboard?.months, months.indices.contains(index) else { return nil }
        return months[index].key
    }

    func monthPage(atChartIndex index: Int, side: DashboardSide) -> DashboardRoute? {
        monthKey(atChartIndex: index).map { DashboardRoute(monthPage: $0, side: side) }
    }

    /// The month Current shows: one chosen (`currentChoice`) while it is in the data, else the one it opens on.
    var currentMonth: Month? {
        guard let months = dashboard?.barMonths else { return nil }
        switch currentChoice {
        case let .month(key)?:
            if let month = dashboard?.selectableMonths.first(where: { $0.key == key }) { return month }
        case let .review(key)?: if let month = months.first(where: { $0.key == key }) { return month }
        case .newest?: return months.last
        case nil: break
        }
        return openingMonth
    }

    /// The month Current opens on: the rule's (`CurrentMonth`: in a month's first days the month before), else the newest.
    var openingMonth: Month? {
        guard let months = dashboard?.barMonths, let newest = months.last else { return nil }
        guard let openedOn, let key = CurrentMonth.opening(months: months.map(\.key), openedOn: openedOn) else {
            return newest
        }
        return months.first { $0.key == key } ?? newest
    }

    var currentOtherMonth: Month? { otherMonth(.current) }

    func otherMonth(_ scope: DashboardScope) -> Month? {
        guard let months = dashboard?.barMonths, let shown = monthKey(scope),
              let key = CurrentMonth.other(months: months.map(\.key), shown: shown, openedOn: openedOn) else {
            return nil
        }
        return months.first { $0.key == key }
    }

    /// A notification opens this month's totals, categories and graph on the existing dashboard root; nil: Current's
    /// own month again (`CurrentMonth`).
    func showReview(month: String?) { currentChoice = month.map(CurrentChoice.review) }

    func showCurrent(month key: String) {
        currentChoice = .month(key)
        onMonthPicked?()
    }

    /// A widget's link: the newest month, as the widget shows it.
    func showNewestMonth() { currentChoice = .newest }

    func appLeft() {
        currentChoice = nil
        leftApp = true
    }

    /// Today (`YYYY-MM-DD`) from the store's clock; nil without one (only the app's own dashboard has a clock).
    var today: String? { clock.map { ReceiptDay.day($0()) } }

    func appReturned() {
        guard leftApp else { return }
        leftApp = false
        if let clock { openedOn = ReceiptDay.day(clock()) }
        messages?.appOpenedAgain()
    }

    var waitsForCategories: Bool {
        guard let phone, phone.waitsForCategories else { return false }
        return dashboard?.transactions.isEmpty == false
    }

    /// The card that opens the category list in Not sorted's month list, where the quick sort's card stands once a
    /// category is chosen.
    func offersCategoriesCard(on route: DashboardRoute) -> Bool {
        waitsForCategories && route.isCategoryList && route.category == CategoryName.uncategorised
    }

    /// Phone mode with any cash movement: the dashboard shows the Cash row.
    var hasCash: Bool { dashboard?.cash?.movements.isEmpty == false }

    /// Where the Cash row leads: as a category, this month's page in Current, its months in Overview.
    func cashRoute(current: Bool) -> DashboardRoute { cashRoute(DashboardScope(current: current)) }

    /// Where a page's Cash row leads: that month's Cash page for a month's scope, its months in Overview.
    func cashRoute(_ scope: DashboardScope) -> DashboardRoute {
        DashboardRoute(category: "", side: .expenses, month: monthKey(scope), cash: true)
    }

    /// What the Cash row's line counts: this month's cash not accounted for (Current), or every month's (Overview).
    func cashUnaccounted(current: Bool) -> Double { cashUnaccounted(DashboardScope(current: current)) }

    /// The cash not accounted for in a scope's month, or in every month (Overview).
    func cashUnaccounted(_ scope: DashboardScope) -> Double {
        guard let cash = dashboard?.cash else { return 0 }
        guard scope.isMonth else { return cash.months.values.reduce(0) { $0 + $1.unaccounted } }
        return monthKey(scope).flatMap { cash.months[$0]?.unaccounted } ?? 0
    }

    /// A receipt row's cash movement (which tells a hand entry from a cash receipt).
    func cashMovement(_ receiptID: String?) -> CashMovement? {
        guard let receiptID else { return nil }
        return dashboard?.cash?.movements.first { $0.id == receiptID }
    }

    /// A month's name, from the dashboard's months, else from its key.
    func monthTitle(_ key: String) -> String {
        if let month = dashboard?.months.first(where: { $0.key == key }) { return month.title() }
        guard let date = ReceiptDay.date(key + "-01") else { return key }
        let calendar = ReceiptDay.calendar
        return date.formatted(Date.FormatStyle(date: .omitted, time: .omitted, locale: AppLanguage.current.locale,
                                               calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated).year())
    }

    func rangeLabel(current: Bool) -> String { rangeLabel(DashboardScope(current: current)) }

    /// The line above a page's heading: the scope's month, or Overview's first to last month.
    func rangeLabel(_ scope: DashboardScope) -> String {
        if scope.isMonth {
            if let month = month(scope), month.isLeftOut { return CurrentMonthWording.other(month) }
            return monthKey(scope).map { monthTitle($0) } ?? String(localized: "No payments")
        }
        guard let months = dashboard?.barMonths, let first = months.first, let last = months.last else {
            return String(localized: "No payments")
        }
        return first.key == last.key ? last.title() : "\(first.title()) – \(last.title())"
    }

    func totals(current: Bool) -> Totals? { totals(DashboardScope(current: current)) }

    /// A scope's totals: its month's, or every month's (Overview).
    func totals(_ scope: DashboardScope) -> Totals? {
        guard let dashboard else { return nil }
        guard scope.isMonth else { return dashboard.total }
        guard let key = monthKey(scope) else { return nil }
        if let month = month(scope), month.isLeftOut, !dashboard.hasLeftOutResult(month) { return nil }
        return dashboard.byMonth[key]?.totals
    }

    func rows(side: DashboardSide, current: Bool) -> [DisplayRow] { rows(side: side, scope: DashboardScope(current: current)) }

    /// A page's categories (expenses) or income buckets, with the scope's totals, largest first as the engine counted.
    func rows(side: DashboardSide, scope: DashboardScope) -> [DisplayRow] {
        guard let dashboard, let totals = totals(scope) else { return [] }
        let meta = side == .income ? dashboard.incomeBuckets : dashboard.categories
        let rows = side == .income ? totals.incomeBuckets : totals.categories
        return rows.compactMap { row in
            guard let category = meta.first(where: { $0.name == row.name }) else { return nil }
            return DisplayRow(category: category, total: row.total)
        }
    }

    /// A side's category; Own transfers and Savings & investing (on neither side) from either.
    func category(_ name: String, side: DashboardSide) -> Category? {
        (side == .income ? dashboard?.incomeBuckets : dashboard?.categories)?.first { $0.name == name }
            ?? dashboard?.categories.first { $0.kind == .transfer && $0.name == name }
    }

    func series(_ name: String, side: DashboardSide) -> Series? {
        side == .income ? dashboard?.income[name] : dashboard?.spend[name]
    }

    func months(category: String, side: DashboardSide) -> [MonthRow] {
        guard let dashboard else { return [] }
        return dashboard.barMonths.compactMap { month in
            guard let amount = categoryTotal(category, side: side, month: dashboard.byMonth[month.key]), amount > 0
            else { return nil }
            return MonthRow(month: month, total: amount)
        }
    }

    private func categoryTotal(_ category: String, side: DashboardSide, month: MonthData?) -> Double? {
        guard let month else { return nil }
        let rows = side == .income ? month.incomeBuckets : month.categories
        return rows.first { $0.name == category }?.total ?? 0
    }

    func transactions(category: String, month: String, side: DashboardSide?) -> [TransactionRow] {
        guard let side else {
            let transfers = dashboard?.transferNames ?? []
            return (dashboard?.transactions ?? []).filter {
                $0.month == month && $0.categoryName == category && $0.isNotCounted(transfers)
            }.sorted(by: Transaction.listOrder).map { TransactionRow(transaction: $0, tagged: false) }
        }
        return (dashboard?.transactions ?? []).filter {
            $0.month == month && (side == .income ? $0.incomeBuckets : $0.categoriesIn).contains(category)
        }.sorted(by: Transaction.listOrder).map {
            TransactionRow(transaction: $0, tagged: side == .income
                           ? $0.incomeBuckets.first != category : $0.categoryName != category)
        }
    }

    func startChart(side: DashboardSide, current: Bool) -> [ChartPoint] {
        startChart(side: side, scope: DashboardScope(current: current))
    }

    /// A page's graph: its month's days (Current, a month's page), or every month (Overview).
    func startChart(side: DashboardSide, scope: DashboardScope) -> [ChartPoint] {
        guard let dashboard else { return [] }
        guard scope.isMonth else {
            return monthPoints(dashboard.months.map { month in
                guard let data = dashboard.byMonth[month.key] else { return nil }
                return side == .income ? data.income : data.expense
            })
        }
        guard let key = monthKey(scope), totals(scope) != nil, let month = dashboard.byMonth[key] else { return [] }
        let values = side == .income ? month.dayIncome : month.dayExpense
        let titles = ChartReading.dayTitles(month: key, count: values.count)
        return values.enumerated().map {
            ChartPoint(index: $0.offset, label: String($0.offset + 1), value: $0.element, title: titles[$0.offset])
        }
    }

    /// The engine's account balances, with their original indices and gaps before any account is known.
    func balanceChart(_ scope: DashboardScope) -> [ChartPoint] {
        guard let dashboard else { return [] }
        guard scope.isMonth else { return monthPoints(dashboard.overview.balance) }
        guard let key = monthKey(scope), month(scope)?.isLeftOut != true, let month = dashboard.byMonth[key] else { return [] }
        let titles = ChartReading.dayTitles(month: key, count: month.dayBalance.count)
        return ChartBalances.points(month.dayBalance) { index, value, segment in
            ChartPoint(index: index, label: String(index + 1), value: value, title: titles[index], segment: segment)
        }
    }

    func categoryChart(_ name: String, side: DashboardSide) -> [ChartPoint] {
        guard let dashboard, series(name, side: side) != nil else { return [] }
        return monthPoints(dashboard.months.map { categoryTotal(name, side: side, month: dashboard.byMonth[$0.key]) })
    }

    private func monthPoints(_ values: [Double?]) -> [ChartPoint] {
        let months = dashboard?.months ?? []
        let eligible = Set(dashboard?.barMonths.map(\.key) ?? [])
        let visible = zip(months, values).map { month, value in eligible.contains(month.key) ? value : nil }
        return ChartBalances.points(visible) { index, value, segment in
            let month = months[index]
            return ChartPoint(index: index, label: month.shortTitle(), value: value, title: month.title(),
                              running: month.partial, segment: segment)
        }
    }
}

extension DashboardSide {
    /// The sides as every pair on screen puts them, income first (a month's page, History, Cash, All payments, a day's
    /// page). `allCases` keeps its own order, which category search and a layout's pages use.
    static let shown: [DashboardSide] = [.income, .expenses]
}
