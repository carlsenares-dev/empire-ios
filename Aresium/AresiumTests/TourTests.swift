import Foundation
import SwiftUI
import Testing
@testable import Aresium

/// The tour, in all three layouts: its steps go on when the person does the thing or taps Next, the graph's, the search's and
/// the Settings rows' steps only point and go on, no card promises what the layout's screens don't do, adding up works on the
/// tour's own choices in memory, and it runs on a made-up store of its own that is deleted when it ends, at any step, without
/// touching the person's store or settings.
@MainActor
struct TourTests {
    private static let now = Calendar.current.date(from: DateComponents(year: 2025, month: 10, day: 27, hour: 12))!

    /// A folder of the test's own in the worktree's build folder; the tour makes its own folder inside.
    private static func parent() -> URL {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "build/test-tours/\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// In the layout Graph, unless a test says otherwise; never the simulator's own setting.
    private static func model(in parent: URL, layout: DashboardLayout = .graph) -> TourModel {
        TourModel(layout: layout, graphMoves: true) {
            try await TourWorld.make(in: parent, now: now, makeEngine: { try PhoneTest.engine() })
        }
    }

    /// The tour's folders in `parent`.
    private static func tourFolders(in parent: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix(TourWorld.folderPrefix) }
    }

    /// The person's settings and choices the tour must never write, as the app's own defaults hold them.
    private static let personsKeys = [PaymentSums.key, DashboardLayout.key, GraphMotionSetting.key, SplitBarSetting.key,
                                      PhoneBackend.ownNamesKey, AresiumMessages.preferencesKey, AresiumMessages.historyKey,
                                      AresiumMessages.progressKey]

    private static func personsDefaults() -> [String: Data] {
        var values: [String: Data] = [:]
        for key in personsKeys {
            if let value = UserDefaults.standard.object(forKey: key) {
                values[key] = (try? NSKeyedArchiver.archivedData(withRootObject: value, requiringSecureCoding: false))
                    ?? Data()
            }
        }
        return values
    }

    /// The category list on top of the tour's dashboard, as its rows show.
    private func shownList(_ tour: TourModel) throws -> PaymentList {
        let world = try #require(tour.world)
        let route = try #require(tour.place.path.last)
        #expect(route.isCategoryList)
        return world.dashboard.paymentList(category: route.category, month: try #require(route.month), side: route.side)
    }

    @Test func eachStepGoesOnWhenThePersonDoesTheThing() async throws {
        let before = Self.personsDefaults()
        let parent = Self.parent()
        let tour = Self.model(in: parent)
        await tour.start()
        #expect(tour.phase == .running)
        #expect(tour.step == .welcome)
        #expect(tour.target == nil)
        #expect(tour.count == 23)
        let world = try #require(tour.world)
        #expect(world.root.deletingLastPathComponent().standardizedFileURL == parent.standardizedFileURL)
        #expect(world.phone.summary.payments > 100)

        tour.next()
        #expect(tour.step == .income)
        #expect(tour.target == .sides)
        var place = tour.place
        place.side = .income                                   // the swipe
        tour.update(place)
        #expect(tour.step == .overview)
        #expect(tour.target == .overview)
        #expect(tour.place.side == .income, "the income page stays")

        place = tour.place
        place.current = false                                  // Overview
        tour.update(place)
        #expect(tour.step == .fixedCosts)
        #expect(tour.target == .averageLine && tour.holdsTheScreen)
        #expect(!tour.place.current && tour.place.side == .expenses, "Overview's spending line")
        #expect(tour.number == 4 && tour.count == 23)
        tour.next()
        #expect(tour.step == .graph)
        #expect(tour.target == .graph, "the graph itself, on the start screen")
        #expect(tour.holdsTheScreen)
        #expect(!tour.place.current, "Overview stays for the graph")
        #expect(tour.number == 5 && tour.count == 23)

        place = tour.place
        place.side = .expenses                                  // the person moves the page: the step asks nothing
        tour.update(place)
        place = tour.place
        place.open(DashboardRoute(monthPage: "2025-09", side: .expenses))   // a tap on a month opens its page
        tour.update(place)
        #expect(tour.step == .graph, "only Next goes on from the graph")
        #expect(tour.target == .graph, "the month's page has its own graph")
        place = tour.place
        place.day = DayRoute(date: "2025-09-14", side: .expenses)
        tour.update(place)
        #expect(tour.step == .graph)
        tour.next()

        #expect(tour.step == .search)
        #expect(tour.place.path.isEmpty && tour.place.day == nil, "back on the start screen, the day's sheet closed")
        #expect(tour.target == .search && tour.holdsTheScreen)
        #expect(tour.number == 6)
        place = tour.place
        place.open(.search)                                                   // the magnifying glass
        tour.update(place)
        #expect(tour.step == .search, "only Next goes on from the search")
        #expect(tour.target == nil && !tour.holdsTheScreen, "free to type and open a name")
        let found = try #require(world.dashboard.searchNames("NIMBO").first, "the tour's search runs on its own store")
        place = tour.place
        place.open(DashboardRoute(name: PaymentNameRoute(key: found.key, title: found.shownName)))
        tour.update(place)
        #expect(tour.step == .search && tour.target == nil)
        tour.next()
        #expect(tour.step == .category)
        #expect(tour.place.path.isEmpty, "back on the start screen")
        #expect(tour.place.current && tour.place.side == .expenses, "back on this month's expenses")
        let groceries = try #require(world.firstCategory)
        #expect(tour.target == .category(groceries))

        place = tour.place
        place.path.append(world.dashboard.route(category: groceries, side: .expenses, current: true))   // the row
        tour.update(place)
        #expect(tour.step == .payment)
        let first = try #require(world.dashboard.transactions(category: groceries, month: "2025-10", side: .expenses).first)
        #expect(tour.target == .payment(first.transaction.id))
        #expect(!tour.rowShortcuts, "the ringed row opens its page: no swipe or menu here")

        place = tour.place
        place.payment = first.transaction                       // the payment's page
        tour.update(place)
        #expect(tour.step == .rename)
        #expect(tour.target == .paymentName)

        // The name, renamed for the whole shop: saved in the tour's store, which moves on.
        let detail = world.dashboard.transactionDetailStore(for: first.transaction)
        await detail.prepareRename()
        #expect(detail.offersRename)
        tour.paymentRecategorised()
        #expect(tour.step == .rename, "only a saved name moves on")
        await detail.rename(to: "Fiktiv Supermarkt", scope: .shop)
        #expect(detail.detail?.place == "Fiktiv Supermarkt")
        #expect(tour.step == .switchCategory)
        #expect(tour.target == .change)

        // The category's chip → another category → Save: the shop question comes, as in real use; the answer moves on.
        detail.beginRecategorisation()
        let eatingOut = try #require(try await world.phone.categories().name(of: "eating-out"))
        detail.select(eatingOut)
        await detail.save()
        let question = try #require(detail.followUp)
        #expect(question.count > 3)
        #expect(tour.step == .switchCategory, "still waiting for the answer")
        detail.answer(.all)
        await waitForState { tour.step == .payback }

        #expect(tour.step == .payback)
        let trip = try #require(world.paybackTrip)
        #expect(tour.place.payment?.id == trip, "the trip's page")
        #expect(tour.target == .payback && tour.holdsTheScreen)
        #expect(tour.place.path.last?.isCategoryList == true, "the list stays under the page")
        place = tour.place
        place.payment = nil                                      // the page swiped away: free, nothing moves on
        tour.update(place)
        #expect(tour.step == .payback && tour.target == nil && !tour.holdsTheScreen)
        tour.next()
        #expect(tour.step == .select)
        #expect(tour.place.payment == nil, "the payment closes: the list under it")

        #expect(tour.target == .selectIcon)
        #expect(tour.holdsTheScreen && !tour.rowShortcuts)
        let listRoute = try #require(tour.place.path.last)
        place = tour.place
        place.selection = PaymentSelection(route: listRoute)
        tour.update(place)
        #expect(tour.step == .select, "selecting asks nothing of the step")
        #expect(tour.target == nil && !tour.holdsTheScreen, "the list, its bar and its windows are free to try")
        place = tour.place
        place.selection?.toggleAll(in: world.dashboard)
        tour.update(place)
        #expect(world.dashboard.selectionSummary(try #require(tour.place.selection).ids).canSwitch)
        tour.next()
        #expect(tour.step == .addUp)
        #expect(tour.place.selection == nil, "Next ends selecting")

        // The swipe's Add up on the ringed single row: the name as one row, in the tour's choices.
        var list = try shownList(tour)
        guard case let .payment(row, true)? = list.entries.first(where: {
            if case .payment(_, true) = $0 { true } else { false }
        }) else { Issue.record("no single row with a name to add up"); return }
        #expect(tour.target == .payment(row.transaction.id))
        #expect(tour.holdsTheScreen && tour.rowShortcuts, "the ringed row swipes; the back swipe stays off")
        let name = try #require(PaymentList.nameKey(row.transaction))
        let category = world.dashboard.sumCategoryKey(groceries)
        world.dashboard.sums.setName(name, in: category, sums: true)
        #expect(tour.step == .sumIcon)
        #expect(tour.addedUpName == name)
        #expect(try shownList(tour).summed(name) != nil, "the name is one row now")
        #expect(tour.target == .sumIcon)
        #expect(!tour.rowShortcuts)

        // The icon: every name in the list added up (another grocer has several payments too, so it was off).
        list = try shownList(tour)
        #expect(list.sumKeys.count >= 2 && !list.allSummed)
        world.dashboard.sums.toggleCategory(category, names: list.sumKeys)
        #expect(tour.step == .allFrom)
        #expect(try shownList(tour).allSummed)
        #expect(tour.target == .summed(name), "the same row as at Add up")
        #expect(tour.rowShortcuts)

        // Separate meanwhile: the ring follows the name to its first row; All opens the name's page and moves on.
        world.dashboard.sums.setName(name, in: category, sums: false)
        #expect(tour.step == .allFrom)
        let firstOfName = try #require(try shownList(tour).rows.first { PaymentList.nameKey($0.transaction) == name })
        #expect(tour.target == .payment(firstOfName.transaction.id))
        let nameRoute = try #require(world.dashboard.nameRoute(for: firstOfName.transaction))
        place = tour.place
        place.open(nameRoute)
        tour.update(place)
        #expect(tour.step == .categories)
        #expect(tour.place.path.last?.isNamePage == true, "the name's page stays under the gear")
        #expect(tour.target == .settings)

        tour.openSettings()
        #expect(tour.target == .dataRows)
        tour.settingsRowTapped(.lockRow)
        tour.settingsRowTapped(.messagesRow)
        #expect(tour.step == .categories, "a row answers only its own step")
        tour.setCategoriesShown(true)
        #expect(tour.target == nil, "free to choose and add categories")
        try await world.phone.addCustom(named: "Fiktiv-Kategorie", side: .spend)
        tour.next()
        #expect(tour.step == .messages)
        #expect(tour.showsSettings && !tour.showsCategories, "back in the tour's Settings, at Messages")
        #expect(tour.target == .messagesRow)
        tour.closeSettings()
        #expect(tour.target == .settings, "closed: the gear again")
        tour.openSettings()
        tour.settingsRowTapped(.messagesRow)
        #expect(tour.step == .lock && tour.target == .lockRow)
        tour.settingsRowTapped(.contactRow)
        #expect(tour.step == .lock)
        tour.settingsRowTapped(.lockRow)
        #expect(tour.step == .dashboardSettings && tour.target == .dashboardRows)
        tour.settingsRowTapped(.dashboardRows)
        #expect(tour.step == .contact && tour.target == .contactRow)
        tour.settingsRowTapped(.contactRow)
        #expect(tour.step == .importFiles)
        #expect(!tour.showsSettings && tour.place.path.isEmpty)
        #expect(tour.target == .importButton)

        tour.importTapped()
        #expect(tour.step == .quickSort)
        let notSorted = try #require(tour.place.path.last)
        #expect(notSorted.category == CategoryName.uncategorised && notSorted.month == "2025-10" && tour.place.current)
        #expect(tour.target == .quickSortCard && tour.holdsTheScreen)
        place = tour.place
        place.quickSort = QuickSortFlow(store: world.dashboard)            // the card's tap
        tour.update(place)
        #expect(tour.step == .quickSort && tour.target == nil, "its cards are free to sort")
        let card = try #require(tour.place.quickSort?.card)
        let pick = try #require(card.choices.first?.name)
        await card.sort(pick)
        #expect(tour.place.quickSort?.sortedPayments == card.ids.count, "sorted on the tour's store")
        place = tour.place
        place.quickSort = nil                                               // Done
        tour.update(place)
        #expect(tour.step == .done)
        #expect(tour.target == nil)
        tour.next()
        #expect(tour.phase == .ended)
        #expect(Self.tourFolders(in: parent).isEmpty, "the made-up store is deleted")
        #expect(Self.personsDefaults() == before, "the person's choices, settings, names and messages untouched")
    }

    /// Numbers, where the steps' own screens are pages over the start screen, by doing each thing.
    @Test func inNumbersTheStepsRunOverPushedPages() async throws {
        let before = Self.personsDefaults()
        let tour = Self.model(in: Self.parent(), layout: .numbers)
        await tour.start()
        let dashboard = try #require(tour.world?.dashboard)
        #expect(tour.count == 24)
        tour.next()

        #expect(tour.step == .month && tour.target == .month("2025-09") && tour.holdsTheScreen, "the newest month that is over")
        dashboard.showCurrent(month: "2025-09")                  // its row
        #expect(tour.step == .overview && tour.target == .overview)
        #expect(dashboard.currentMonth?.key == "2025-09" && tour.place.path.isEmpty, "its numbers stay above")
        dashboard.showCurrent(month: "2025-08")
        #expect(tour.step == .overview, "a month answers only its own step")

        var place = tour.place
        place.open(.overview())                                  // the link
        tour.update(place)
        #expect(tour.step == .fixedCosts && tour.target == .averageLine && tour.holdsTheScreen)
        #expect(tour.place.path == [.overview()], "the page opened stays")
        place = tour.place
        place.open(.fixedCosts(.expenses))
        tour.update(place)
        #expect(tour.step == .fixedCosts && tour.target == nil && !tour.holdsTheScreen, "free to try")
        place = tour.place
        place.back()
        tour.update(place)
        #expect(tour.target == .averageLine, "the ring returns")
        tour.next()

        #expect(tour.step == .graph && tour.target == .graph && tour.place.path == [.overview()])
        place = tour.place
        place.open(DashboardRoute(monthPage: "2025-07", side: .expenses))            // a tap on the graph
        tour.update(place)
        #expect(tour.step == .graph && tour.target == nil && !tour.holdsTheScreen, "a month's page has no graph here: free")
        place = tour.place
        place.back()
        tour.update(place)
        #expect(tour.target == .graph)
        tour.next()

        #expect(tour.step == .search && tour.target == .search && tour.place.path.isEmpty)
        place = tour.place
        place.open(.search)
        tour.update(place)
        #expect(tour.step == .search && tour.target == nil)
        tour.next()

        #expect(tour.step == .cards && tour.target == .expensesCard && tour.place.path.isEmpty)
        place = tour.place
        place.open(DashboardRoute(monthPage: "2025-08", side: .expenses))            // the card
        tour.update(place)
        let groceries = try #require(tour.world?.firstCategory)
        #expect(tour.step == .category && tour.target == .category(groceries) && tour.holdsTheScreen)
        #expect(tour.place.path == [DashboardRoute(monthPage: "2025-08", side: .expenses)])
        place = tour.place
        place.open(dashboard.route(category: groceries, side: .expenses, scope: .month("2025-08")))                 // the row
        tour.update(place)
        #expect(tour.step == .payment)
        #expect(tour.place.path.map(\.month) == [nil, "2025-08"], "the month's page stays under its list")
        let first = try #require(dashboard.transactions(category: groceries, month: "2025-08", side: .expenses).first)
        #expect(tour.target == .payment(first.transaction.id))
        place = tour.place
        place.payment = first.transaction
        tour.update(place)
        #expect(tour.step == .rename && tour.target == .paymentName)
        tour.end()
        #expect(Self.personsDefaults() == before, "the person's layout and the rest untouched")
    }

    /// The new look's tour runs on the Month screen, its month's page and a category's page, as the person's Month tab
    /// does: never on the old start screen or the old month's page, and without the steps of History's and Search's
    /// tabs, which its one stack does not have.
    @Test func inTheNewLookTheStepsRunOnTheMonthScreenAndItsPages() async throws {
        let before = Self.personsDefaults()
        let tour = TourModel(layout: .standard, newLook: true, graphMoves: true) { [parent = Self.parent()] in
            try await TourWorld.make(in: parent, now: Self.now, makeEngine: { try PhoneTest.engine() })
        }
        await tour.start()
        let world = try #require(tour.world)
        let dashboard = world.dashboard
        #expect(tour.steps == [.welcome, .month, .cards, .category, .payment, .rename, .switchCategory, .payback, .select,
                               .addUp, .sumIcon, .allFrom, .categories, .messages, .lock, .dashboardSettings, .contact,
                               .importFiles, .quickSort, .done])
        tour.next()

        #expect(tour.step == .month && tour.target == .month("2025-09") && tour.holdsTheScreen, "the newest month that is over")
        #expect(dashboard.monthRoot().months.contains { $0.key == "2025-09" }, "a row of the Month screen's months")
        dashboard.showCurrent(month: "2025-09")                                  // its row
        #expect(tour.step == .cards && tour.target == .expensesCard && tour.place.path.isEmpty)

        var place = tour.place
        place.open(.monthCategories(month: "2025-09", side: .expenses))           // the card
        tour.update(place)
        let groceries = try #require(world.firstCategory)
        #expect(tour.step == .category && tour.target == .category(groceries) && tour.holdsTheScreen)
        #expect(tour.place.path == [.monthCategories(month: "2025-09", side: .expenses)], "the month's page")
        #expect(tour.text == "Tap a category: its months, and the link to each month's payments.")
        place = tour.place
        let categoryPage = dashboard.categoryRoute(groceries, side: .expenses, month: "2025-09")
        place.open(categoryPage)                                                  // the row
        tour.update(place)
        // The category's page: the step stays, its ring on the link to the month's payments.
        #expect(tour.step == .category && tour.place.path.count == 2 && tour.place.path.last == categoryPage)
        #expect(tour.target == .paymentsLink && tour.holdsTheScreen)
        let link = try #require(dashboard.categoryPage(groceries, side: .expenses, month: "2025-09")?.paymentsRoute)
        // Back from the category's page: the row again.
        place = tour.place
        place.back()
        tour.update(place)
        #expect(tour.step == .category && tour.target == .category(groceries))
        place = tour.place
        place.open(categoryPage)
        tour.update(place)
        place = tour.place
        place.open(link)                                                          // the link
        tour.update(place)
        #expect(tour.step == .payment)
        // Its payments as the category's page links to them, over that page.
        #expect(tour.place.path.count == 3 && tour.place.path.map(\.monthScreenPage) == [.categories, .category, nil])
        let list = try #require(tour.place.path.last)
        #expect(list.isCategoryList && list.category == groceries && list.month == "2025-09")
        let first = try #require(dashboard.transactions(category: groceries, month: "2025-09", side: .expenses).first)
        #expect(tour.target == .payment(first.transaction.id))

        // Back on the category's page when Settings' first step comes: back to the Month screen, whose gear it rings.
        while tour.step != .allFrom { tour.next() }
        place = tour.place
        place.path = Array(place.path.prefix(2))
        tour.update(place)
        tour.next()
        #expect(tour.step == .categories && tour.place.path.isEmpty && tour.target == .settings)
        while tour.step != .dashboardSettings { tour.next() }
        #expect(tour.text == "Choose the accent and the chrome here, and add up same names in every list.")
        tour.end()
        #expect(Self.personsDefaults() == before)
    }

    /// The new look's tour started at a step (DEBUG `-tour`): the category step on the month's page; the quick sort's on
    /// Not sorted's payments, which its row opens there without a category's page.
    @Test func inTheNewLookAStepPreparesTheNewPages() async throws {
        let model = { (parent: URL) in
            TourModel(layout: .standard, newLook: true, graphMoves: true) {
                try await TourWorld.make(in: parent, now: Self.now, makeEngine: { try PhoneTest.engine() })
            }
        }
        let category = model(Self.parent())
        await category.start(at: .category)
        let month = try #require(category.world?.dashboard.currentMonth?.key)
        #expect(category.step == .category && category.place.path == [.monthCategories(month: month, side: .expenses)])
        // Next on the category's page: its month's payments, as its link opens them.
        let world = try #require(category.world)
        let groceries = try #require(world.firstCategory)
        var place = category.place
        place.open(world.dashboard.categoryRoute(groceries, side: .expenses, month: month))
        category.update(place)
        #expect(category.step == .category && category.target == .paymentsLink)
        category.next()
        #expect(category.step == .payment && category.place.path.count == 3)
        #expect(category.place.path.last?.isCategoryList == true && category.place.path.last?.month == month)
        category.end()

        let graph = model(Self.parent())
        await graph.start(at: .graph)
        #expect(graph.step == .cards, "History's steps are not the new look's tour")
        graph.end()

        let quickSort = model(Self.parent())
        await quickSort.start(at: .quickSort)
        #expect(quickSort.place.path.first == .monthCategories(month: month, side: .expenses))
        #expect(quickSort.place.path.count == 2 && quickSort.place.path.last?.category == CategoryName.uncategorised)
        #expect(quickSort.place.path.last?.isCategoryList == true)
        quickSort.end()
    }

    /// In Categories the three numbers take the dots' place, and their tap does what the swipe does.
    @Test func inCategoriesTheIncomeStepPointsAtTheThreeNumbers() async throws {
        let tour = Self.model(in: Self.parent(), layout: .categories)
        await tour.start(at: .income)
        defer { tour.end() }
        #expect(tour.target == .sides && !tour.holdsTheScreen, "the swipe needs the whole page")
        #expect(tour.text == "Swipe sideways or tap Income: your income by category.")
        var place = tour.place
        place.side = .income
        tour.update(place)
        #expect(tour.step == .overview && tour.target == .overview)
        place = tour.place
        place.current = false
        tour.update(place)
        #expect(tour.step == .fixedCosts && tour.target == .averageLine)
    }

    /// Every step's control is on the screen Next gets ready: its page is open, and its row is one that page shows.
    @Test(arguments: DashboardLayout.allCases)
    func nextGetsEachStepsScreenReady(layout: DashboardLayout) async throws {
        let before = Self.personsDefaults()
        let parent = Self.parent()
        let tour = Self.model(in: parent, layout: layout)
        await tour.start()
        let pushes = layout == .numbers
        let monthPage = pushes ? [DashboardRoute(monthPage: "2025-10", side: .expenses)] : []
        var seen: [TourStep] = []
        while tour.phase == .running {
            seen.append(tour.step)
            #expect(tour.number == seen.count)
            let dashboard = try #require(tour.world?.dashboard)
            let place = tour.place
            switch tour.step {
            case .welcome, .done:
                #expect(place.path.isEmpty && place.payment == nil && tour.target == nil)
            case .income:
                #expect(place.path.isEmpty && place.current && place.side == .expenses && tour.target == .sides)
            case .month:
                let months = try #require(dashboard.resultMonths).years.flatMap(\.rows)
                #expect(place.path.isEmpty && tour.target == .month("2025-09") && months.contains { $0.month == "2025-09" })
            case .overview:
                #expect(place.path.isEmpty && place.current && tour.target == .overview)
            case .fixedCosts, .graph:
                #expect(pushes ? place.path == [.overview()] : place.path.isEmpty && !place.current && place.side == .expenses)
                #expect(tour.target == (tour.step == .graph ? .graph : .averageLine))
                #expect(dashboard.fixedCosts(side: .expenses) != nil)
            case .search:
                #expect(place.path.isEmpty && place.day == nil && tour.target == .search)
            case .cards:
                #expect(place.path.isEmpty && tour.target == .expensesCard)
            case .category:
                #expect(place.path == monthPage && place.current && place.side == .expenses)
                let name = try #require(tour.world?.firstCategory)
                #expect(tour.target == .category(name))
                #expect(dashboard.rows(side: .expenses, scope: .month("2025-10")).contains { $0.category.name == name })
            case .payment:
                #expect(Array(place.path.dropLast()) == monthPage)
                #expect(place.path.last?.month == "2025-10", "this month's payments of a category")
                #expect(place.path.last?.categoryID == TourData.firstCategory, "the tour's page follows a category rename")
                let first = try #require(try shownList(tour).rows.first)
                #expect(tour.target == .payment(first.transaction.id))
            case .rename:
                #expect(place.payment != nil && tour.target == .paymentName, "a payment's page")
            case .switchCategory:
                #expect(place.payment != nil && tour.target == .change, "a payment's page")
            case .payback:
                #expect(place.payment?.id == tour.world?.paybackTrip, "the made-up trip's page")
                #expect(place.payment?.paidBack == 64 && tour.target == .payback)
            case .select:
                #expect(place.payment == nil && place.path.last?.isCategoryList == true && tour.target == .selectIcon)
            case .addUp, .allFrom:
                #expect(place.payment == nil && place.path.last?.isCategoryList == true)
                if case .payment? = tour.target {} else { Issue.record("a single row at \(tour.step)") }
                #expect(tour.rowShortcuts && tour.holdsTheScreen)
            case .sumIcon:
                #expect(place.path.last?.isCategoryList == true && tour.target == .sumIcon)
            case .categories:
                #expect(place.payment == nil && tour.target == .settings)
            case .messages: #expect(tour.showsSettings && tour.target == .messagesRow)
            case .lock: #expect(tour.showsSettings && tour.target == .lockRow)
            case .dashboardSettings: #expect(tour.showsSettings && tour.target == .dashboardRows)
            case .contact: #expect(tour.showsSettings && tour.target == .contactRow)
            case .importFiles: #expect(!tour.showsSettings && place.path.isEmpty && tour.target == .importButton)
            case .quickSort:
                #expect(Array(place.path.dropLast()) == monthPage)
                #expect(place.path.last?.category == CategoryName.uncategorised && tour.target == .quickSortCard)
            }
            if tour.holdsTheScreen && !tour.step.swipesRows { #expect(!tour.rowShortcuts, "\(tour.step)") }
            tour.next()
        }
        #expect(seen == TourStep.steps(in: layout))
        #expect(Self.tourFolders(in: parent).isEmpty)
        #expect(Self.personsDefaults() == before, "the person's layout and the rest untouched")
    }

    /// Which steps a layout has, and what their cards say: none points at or speaks of what its screens don't show.
    @Test func theStepsAndTheirWordsFollowTheLayout() async throws {
        #expect(DashboardLayout.allCases.map { TourStep.steps(in: $0).count } == [24, 22, 23])
        #expect(TourStep.steps(in: .numbers).prefix(9)
                == [.welcome, .month, .overview, .fixedCosts, .graph, .search, .cards, .category, .payment])
        #expect(TourStep.steps(in: .categories).prefix(7)
                == [.welcome, .income, .overview, .fixedCosts, .search, .category, .payment])
        #expect(TourStep.steps(in: .graph).prefix(8)
                == [.welcome, .income, .overview, .fixedCosts, .graph, .search, .category, .payment])
        let rest = DashboardLayout.allCases.map { TourStep.steps(in: $0).drop { $0 != .payment } }
        #expect(rest[0] == rest[1] && rest[1] == rest[2], "from the payment on they are the same")
        for step in TourStep.steps(in: .categories) {
            #expect(!step.text(.english, in: .categories).localizedCaseInsensitiveContains("graph"))
            #expect(!step.text(.german, in: .categories).localizedCaseInsensitiveContains("diagramm"))
        }
        #expect(TourStep.graph.text(.english, in: .graph).contains("the day"))
        #expect(!TourStep.graph.text(.english, in: .numbers).contains("the day"), "a month's page there has no days to tap")
        #expect(!TourStep.graph.text(.german, in: .numbers).contains("Tag"))

        // A DEBUG start at a step the layout leaves out starts at the next one it has.
        let started = Self.model(in: Self.parent(), layout: .categories)
        await started.start(at: .graph)
        #expect(started.step == .search && started.number == 5)
        started.end()
    }

    /// The fixed costs step follows Overview, frees the real page for exploration, and Next restores the graph.
    @Test func fixedCostsCanBeExploredUntilNext() async throws {
        let tour = Self.model(in: Self.parent())
        await tour.start(at: .fixedCosts)
        defer { tour.end() }
        let dashboard = try #require(tour.world?.dashboard)
        #expect(tour.number == 4 && tour.target == .averageLine && tour.holdsTheScreen)
        let line = try #require(AverageLine(average: dashboard.monthlyAverage(side: .expenses),
                                           fixedCosts: dashboard.fixedCosts(side: .expenses),
                                           side: .expenses, scope: .overview))
        #expect(line.fixed != nil, "the highlighted line includes the fixed costs button")
        var place = tour.place
        place.open(.fixedCosts(.expenses))
        tour.update(place)
        #expect(tour.step == .fixedCosts && tour.target == nil && !tour.holdsTheScreen)
        let rent = try #require(dashboard.fixedCosts(side: .expenses)?.running.first { $0.cents == 90_000 })
        place = tour.place
        place.open(try #require(dashboard.nameRoute(for: rent.newest)))
        tour.update(place)
        #expect(tour.step == .fixedCosts && tour.target == nil && tour.rowShortcuts)
        place = tour.place
        place.path = []
        tour.update(place)
        #expect(tour.target == .averageLine && tour.holdsTheScreen, "the ring returns on Overview")
        place = tour.place
        place.open(.fixedCosts(.expenses))
        tour.update(place)
        tour.next()
        #expect(tour.step == .graph && tour.target == .graph)
        #expect(tour.place.path.isEmpty && !tour.place.current, "Next returns to Overview's graph")
    }

    /// The real engine finds the sample's contracts, while varying shopping trips do not look like fixed costs.
    @Test(arguments: [(2025, 10, 27), (2025, 11, 1), (2025, 11, 3), (2026, 2, 28)])
    func sampleHasBelievableFixedCosts(date: (Int, Int, Int)) async throws {
        let now = try #require(Calendar.current.date(from: DateComponents(year: date.0, month: date.1,
                                                                          day: date.2, hour: 12)))
        let world = try await TourWorld.make(in: Self.parent(), now: now, makeEngine: { try PhoneTest.engine() })
        defer { world.delete() }
        let dashboard = world.dashboard
        #expect(dashboard.monthlyAverage(side: .expenses) != nil)
        let list = try #require(dashboard.fixedCosts(side: .expenses))
        for name in ["Fiktiv Hausverwaltung", "Musikabo Fiktiv", "Videoabo Fiktiv", "Fiktiv Versicherung AG"] {
            let entry = try #require(list.running.first { $0.name == name }, "\(name) is running")
            #expect(entry.cadence == .monthly && entry.nextDue > entry.last)
        }
        let insurance = try #require(list.running.first { $0.name == "Fiktiv Versicherung AG" })
        let insuranceCategory = try #require(try await world.phone.categories().name(of: "insurance"))
        #expect(insurance.category.name == insuranceCategory)
        let shopping = ["NIMBO", "WOLKORA", "Fiktivstern", "Lumora", "Baeckerei"]
        for entry in list.running + list.ended + list.takenOut {
            #expect(!shopping.contains { entry.name.localizedCaseInsensitiveContains($0) }, "\(entry.name) is shopping")
        }
        let payments = try #require(dashboard.dashboard?.transactions)
        #expect(payments.filter { $0.place.contains("NIMBO") }.count > 20, "enough repeat visits for adding up")
        #expect(Set(dashboard.dashboard?.accountNames.values.map { $0 } ?? []) == [TourData.accountName],
                "the tour names no real bank")
    }

    /// Every card has its German, and the cards about the new features say what they show, in both languages.
    @Test func theCardsSayWhatTheyShowInBothLanguages() {
        for layout in DashboardLayout.allCases {
            for step in TourStep.steps(in: layout) {
                let english = step.text(.english, in: layout), german = step.text(.german, in: layout)
                #expect(!german.isEmpty && german != english, "\(step) has its German")
                #expect(!english.contains("!") && !german.contains("!"), "no exclamation marks")
            }
        }
        #expect(TourStep.fixedCosts.text(.english, in: .graph)
                == "Your average month and its fixed costs. Tap to see rent, subscriptions and insurance, and when each is due.")
        #expect(TourStep.fixedCosts.text(.german, in: .graph)
                == "Dein durchschnittlicher Monat und was davon fix ist. Tippe hier für Miete, Abos und Versicherungen und wann sie fällig sind.")
        #expect(TourStep.graph.text(.english, in: .graph) == "Hold the graph and slide to read each month. A tap opens the month, or the day where it shows days.")
        #expect(TourStep.graph.text(.german, in: .graph) == "Halte den Finger auf dem Diagramm und zieh: jeder Monat mit seiner Zahl. Antippen öffnet den Monat, zeigt es Tage, den Tag.")
        #expect(TourStep.search.text(.english, in: .graph) == "Search a name, your own or the bank's. A tap shows all its payments.")
        #expect(TourStep.search.text(.german, in: .graph).contains("Namen") && TourStep.search.text(.german, in: .graph).contains("Bank"))
        #expect(TourStep.categories.text(.english, in: .graph) == "Choose categories and add your own. Hold a category to rename or delete it.")
        #expect(TourStep.categories.text(.german, in: .graph).contains("Umbenennen oder Löschen"))
        #expect(TourStep.addUp.text(.german, in: .graph).contains("Summieren"))
        #expect(TourStep.allFrom.text(.german, in: .graph).contains("Alle"))
        #expect(TourStep.select.text(.english, in: .graph) == "Tap to select several payments and move, rename or link them at once.")
        #expect(TourStep.select.text(.german, in: .graph)
                == "Tippe hier, um mehrere Buchungen auszuwählen und auf einmal zu verschieben, umzubenennen oder zu verknüpfen.")
        #expect(TourStep.importFiles.text(.english, in: .graph) == "Files from your bank, receipts and cash come in here.")
        #expect(TourStep.quickSort.text(.english, in: .graph)
                == "What an import leaves Not sorted, you go through here name by name. One tap sorts all of a name's payments.")
        #expect(TourStep.quickSort.text(.german, in: .graph)
                == "Was nach einem Import nicht sortiert ist, gehst du hier Name für Name durch. Einmal tippen sortiert alle Buchungen eines Namens.")
        #expect(TourStep.month.text(.english, in: .numbers) == "Tap a month: its numbers show above.")
        #expect(TourStep.cards.text(.german, in: .numbers) == "Tippe auf Ausgaben: der Monat nach Kategorien.")
        // The new look's own cards: the category's page, and Display's chrome.
        for step in TourStep.steps(in: .standard, newLook: true) {
            let english = step.text(.english, in: .standard, newLook: true)
            let german = step.text(.german, in: .standard, newLook: true)
            #expect(!german.isEmpty && german != english, "\(step) has its German")
            #expect(!english.contains("silver") && !german.contains("Silber"), "no silver card in the new look")
        }
        #expect(TourStep.category.text(.german, in: .standard, newLook: true)
                == "Tippe auf eine Kategorie: ihre Monate und der Weg zu den Buchungen jedes Monats.")
        // Settings' card points at Display: Add up same names and the light on the silver card, no layout any more.
        for layout in DashboardLayout.allCases {
            #expect(TourStep.dashboardSettings.text(.english, in: layout)
                    == "Add up same names in every list here, and choose whether the light on the silver card moves when you tilt.")
            #expect(TourStep.dashboardSettings.text(.german, in: layout)
                    == "Hier summierst du gleiche Namen in jeder Liste und wählst, ob sich das Licht auf der Silberkarte beim Neigen bewegt.")
        }
    }

    @Test func theTourScrollsOnlyAsFarAsItTakes() throws {
        // Shown already, wholly in the upper 60 %: no scroll.
        #expect(TourScrollPlace(frame: CGRect(x: 0, y: 100, width: 300, height: 60), height: 600).scrollAnchor == nil)
        // Its lower edge just past it: brought to the end of the shown part.
        let near = TourScrollPlace(frame: CGRect(x: 0, y: 340, width: 300, height: 60), height: 600)
        let anchor = try #require(near.scrollAnchor)
        let top = anchor.y * (600 - 60)                     // where its top lands with that anchor
        #expect(abs(top + 60 - 360) < 0.001, "its lower edge at 60 % of the height")
        // Above the top (scrolled past), or taller than the shown part: its top at the top.
        #expect(TourScrollPlace(frame: CGRect(x: 0, y: -40, width: 300, height: 60), height: 600).scrollAnchor != nil)
        #expect(TourScrollPlace(frame: CGRect(x: 0, y: 500, width: 300, height: 500), height: 600).scrollAnchor?.y == 0)
        // With the accessibility text sizes the card is higher: only the upper half shows.
        #expect(TourScrollPlace.shownPart(at: .xxxLarge) == 0.6 && TourScrollPlace.shownPart(at: .accessibility1) == 0.5)
        let large = TourScrollPlace(frame: CGRect(x: 0, y: 280, width: 300, height: 60), height: 600, shownPart: 0.5)
        #expect(abs(try #require(large.scrollAnchor).y * (600 - 60) + 60 - 300) < 0.001)
    }

    @Test func addingUpInTheTourIsInMemoryOnly() async throws {
        let before = Self.personsDefaults()
        let tour = Self.model(in: Self.parent())
        await tour.start(at: .addUp)
        let world = try #require(tour.world)
        #expect(world.dashboard.offersSums)
        #expect(!world.dashboard.sums.isKept && world.dashboard.sums.choices == SumChoices(), "empty, in memory")
        world.dashboard.sums.setEverywhere(true)
        #expect(tour.step == .sumIcon, "a name added up moves on")
        world.dashboard.sums.toggleCategory("id:groceries", names: ["merchant:fiktiv"])
        #expect(tour.step == .allFrom)
        world.dashboard.sums.setName("merchant:fiktiv", sums: false)
        #expect(tour.step == .allFrom, "only All moves on from here")
        tour.end()
        #expect(Self.personsDefaults() == before)
    }

    /// Ending at any step: the person's store is as it was, the tour's folder is gone.
    @Test(arguments: TourStep.allCases)
    func endingAtAnyStepLeavesThePersonsStoreAndDeletesTheTours(step: TourStep) async throws {
        // The person's own store, with payments, categories and a learned shop.
        let personal = PhoneTest.storage()
        let person = try await PhoneTest.backend(storage: personal, chosen: ["groceries", "eating-out"])
        _ = try await person.importFiles([PhoneTest.vrBank([("01.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -2000),
                                                           ("02.10.2025", "Fiktiv Laden", "Einkauf", -500)])])
        let payment = try #require(try await person.ledger.payments().first)
        let eatingOut = try #require(try await person.categories().name(of: "eating-out"))
        _ = try await person.switchCategory(id: payment.id, to: eatingOut)
        let before = try await person.ledger.export(on: Self.now)

        let parent = Self.parent()
        let layout = try #require(DashboardLayout.allCases.first { TourStep.steps(in: $0).contains(step) })
        let tour = Self.model(in: parent, layout: layout)
        await tour.start(at: step)
        #expect(tour.step == step)
        let world = try #require(tour.world)
        #expect(!world.root.path.hasPrefix(personal.root.path) && !personal.root.path.hasPrefix(world.root.path))
        // Changes in the tour: a payment moved and its shop learned, a category of one's own.
        let moved = try #require(try await world.phone.ledger.payments().first)
        _ = try await world.phone.switchCategory(id: moved.id, to: eatingOut)
        try await world.phone.addCustom(named: "Tour-Kategorie", side: .spend)
        #expect(FileManager.default.fileExists(atPath: world.root.path))

        tour.end()
        #expect(tour.phase == .ended)
        #expect(tour.world == nil)
        #expect(!FileManager.default.fileExists(atPath: world.root.path))
        #expect(Self.tourFolders(in: parent).isEmpty)
        #expect(try await person.ledger.export(on: Self.now) == before, "the person's store is untouched")
        // Opened again from the disk: the same.
        let reopened = try await PhoneTest.backend(storage: personal)
        #expect(try await reopened.ledger.export(on: Self.now) == before)
    }

    @Test func endingWhileTheStoreIsMadeDeletesIt() async throws {
        let parent = Self.parent()
        var tour: TourModel?
        let model = TourModel(layout: .numbers) {
            tour?.end()                                         // "End tour" while the store is being filled
            return try await TourWorld.make(in: parent, now: Self.now, makeEngine: { try PhoneTest.engine() })
        }
        tour = model
        await model.start()
        #expect(model.phase == .ended)
        #expect(model.world == nil)
        #expect(Self.tourFolders(in: parent).isEmpty)
    }

    @Test func leftoverToursAreRemovedAndNothingElse() throws {
        let parent = Self.parent()
        let left = parent.appending(path: TourWorld.folderPrefix + "left")
        let other = parent.appending(path: "aresium-sample-phone-kept")
        for folder in [left, other] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        TourWorld.removeLeftovers(in: parent)
        #expect(!FileManager.default.fileExists(atPath: left.path))
        #expect(FileManager.default.fileExists(atPath: other.path))
    }

    @Test func leftoverCleanupKeepsToursBeingBuiltAndUsed() async throws {
        let parent = Self.parent()
        let files = FileManager.default
        let stale = parent.appending(path: TourWorld.folderPrefix + "left")
        try files.createDirectory(at: stale, withIntermediateDirectories: true)
        let world = try await TourWorld.make(in: parent, now: Self.now) {
            let building = try #require(Self.tourFolders(in: parent).first {
                $0.lastPathComponent != stale.lastPathComponent
            })
            TourWorld.removeLeftovers(in: parent)
            #expect(!files.fileExists(atPath: stale.path))
            // Stop before importing if cleanup deleted the open database.
            try #require(files.fileExists(atPath: building.path))
            return try PhoneTest.engine()
        }
        defer { world.delete() }
        #expect(world.phone.summary.payments > 100)
        TourWorld.removeLeftovers(in: parent)
        #expect(files.fileExists(atPath: world.root.path))
    }

    /// The tour opens on "this month": on the 1st its payments are all there, dated the 1st.
    @Test func theMadeUpMonthIsFullOnAnyDay() throws {
        let first = Calendar.current.date(from: DateComponents(year: 2025, month: 11, day: 1, hour: 9))!
        let filled = TourData.sampleCSV(now: first, fillThisMonth: true).split(separator: "\n").filter { $0.contains(".11.2025") }
        #expect(filled.count > 20)
        #expect(filled.allSatisfy { $0.contains(";01.11.2025;") })
        // The samples keep the days as they come: only the 1st's payments.
        let plain = TourData.sampleCSV(now: first).split(separator: "\n").filter { $0.contains(".11.2025") }
        #expect(plain.count == 1)
        // Every month's payments stay within the months up to today.
        let late = TourData.sampleCSV(now: Self.now, fillThisMonth: true).split(separator: "\n")
        #expect(!late.contains { $0.contains(".11.2025") || $0.contains("28.10.2025") || $0.contains("31.10.2025") })
    }
}
