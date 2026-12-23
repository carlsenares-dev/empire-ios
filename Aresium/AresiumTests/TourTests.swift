import Foundation
import SwiftUI
import Testing
@testable import Aresium

/// The tour: its steps go on when the person does the thing or taps Next, the Settings rows' steps only point and go on,
/// adding up works on the tour's own choices in memory, and it runs on a made-up store of its own that is deleted when it
/// ends, at any step, without touching the person's store or settings.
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

    private static func model(in parent: URL) -> TourModel {
        TourModel {
            try await TourWorld.make(in: parent, now: now, makeEngine: { try PhoneTest.engine() })
        }
    }

    /// The tour's folders in `parent`.
    private static func tourFolders(in parent: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix(TourWorld.folderPrefix) }
    }

    /// The person's settings and choices the tour must never write, as the app's own defaults hold them.
    private static let personsKeys = [PaymentSums.key, PhoneBackend.ownNamesKey, AresiumMessages.preferencesKey,
                                      AresiumMessages.historyKey, AresiumMessages.progressKey]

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
        #expect(tour.count == 20)
        let world = try #require(tour.world)
        #expect(world.root.deletingLastPathComponent().standardizedFileURL == parent.standardizedFileURL)
        #expect(world.phone.summary.payments > 100)

        tour.next()
        #expect(tour.step == .month && tour.number == 2)
        tour.next()
        #expect(tour.step == .cards && tour.number == 3)
        tour.next()
        #expect(tour.step == .category && tour.number == 4)
        #expect(tour.place.path == [.monthCategories(month: "2025-10", side: .expenses)], "this month's expenses")
        let groceries = try #require(world.firstCategory)
        #expect(tour.target == .category(groceries))

        var place = tour.place
        place.open(world.dashboard.categoryRoute(groceries, side: .expenses, month: "2025-10"))          // the row
        tour.update(place)
        #expect(tour.step == .category && tour.target == .paymentsLink)
        place = tour.place
        place.open(try #require(world.dashboard.categoryPage(groceries, side: .expenses, month: "2025-10")?.paymentsRoute))
        tour.update(place)                                                                               // its link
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
        #expect(notSorted.category == CategoryName.uncategorised && notSorted.month == "2025-10")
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

    /// The tour runs on the Month screen, its month's page and a category's page, as the person's Month tab does.
    @Test func theStepsRunOnTheMonthScreenAndItsPages() async throws {
        let before = Self.personsDefaults()
        let tour = Self.model(in: Self.parent())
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
        #expect(tour.text == "Tap a category: its months, and the link to each month’s payments.")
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

    /// The tour started at a step (DEBUG `-tour`): the category step on the month's page; the quick sort's on Not sorted's
    /// payments, which its row opens there without a category's page.
    @Test func aStepPreparesItsPages() async throws {
        let category = Self.model(in: Self.parent())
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

        let quickSort = Self.model(in: Self.parent())
        await quickSort.start(at: .quickSort)
        #expect(quickSort.place.path.first == .monthCategories(month: month, side: .expenses))
        #expect(quickSort.place.path.count == 2 && quickSort.place.path.last?.category == CategoryName.uncategorised)
        #expect(quickSort.place.path.last?.isCategoryList == true)
        quickSort.end()
    }

    /// Every step's control is on the screen Next gets ready: its page is open, and its row is one that page shows.
    @Test func nextGetsEachStepsScreenReady() async throws {
        let before = Self.personsDefaults()
        let parent = Self.parent()
        let tour = Self.model(in: parent)
        await tour.start()
        let monthPage = [DashboardRoute.monthCategories(month: "2025-10", side: .expenses)]
        var seen: [TourStep] = []
        while tour.phase == .running {
            seen.append(tour.step)
            #expect(tour.number == seen.count)
            let dashboard = try #require(tour.world?.dashboard)
            let place = tour.place
            switch tour.step {
            case .welcome, .done:
                #expect(place.path.isEmpty && place.payment == nil && tour.target == nil)
            case .month:
                #expect(place.path.isEmpty && tour.target == .month("2025-09"))
                #expect(dashboard.monthRoot().months.contains { $0.key == "2025-09" })
            case .cards:
                #expect(place.path.isEmpty && tour.target == .expensesCard)
            case .category:
                #expect(place.path == monthPage)
                let name = try #require(tour.world?.firstCategory)
                #expect(tour.target == .category(name))
                #expect(dashboard.rows(side: .expenses, scope: .month("2025-10")).contains { $0.category.name == name })
            case .payment:
                let name = try #require(tour.world?.firstCategory)
                #expect(Array(place.path.dropLast())
                        == monthPage + [dashboard.categoryRoute(name, side: .expenses, month: "2025-10")])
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
        #expect(seen == TourStep.allCases)
        #expect(Self.tourFolders(in: parent).isEmpty)
        #expect(Self.personsDefaults() == before, "the person's settings untouched")
    }

    /// The steps in their order, each with the number `-tour <n>` starts it by.
    @Test func theStepsKeepTheirOrderAndNumbers() {
        #expect(TourStep.allCases.map(\.rawValue) == [1, 3] + Array(8...25))
        #expect(TourStep.welcome.rawValue == 1 && TourStep.month.rawValue == 3 && TourStep.cards.rawValue == 8)
        #expect(TourStep.dashboardSettings.rawValue == 21 && TourStep.done.rawValue == 25)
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
        for name in ["Hausverwaltung Dahlienwinkel", "Nadeltakt Musikabo", "Flimmerhain Videoabo", "Morgensteg Versicherung AG"] {
            let entry = try #require(list.running.first { $0.name == name }, "\(name) is running")
            #expect(entry.cadence == .monthly && entry.nextDue > entry.last)
        }
        let insurance = try #require(list.running.first { $0.name == "Morgensteg Versicherung AG" })
        let insuranceCategory = try #require(try await world.phone.categories().name(of: "insurance"))
        #expect(insurance.category.name == insuranceCategory)
        let shopping = ["NIMBO", "WOLKORA", "Finkenkorb", "Lindenhain", "Baeckerei"]
        for entry in list.running + list.ended + list.takenOut {
            #expect(!shopping.contains { entry.name.localizedCaseInsensitiveContains($0) }, "\(entry.name) is shopping")
        }
        let payments = try #require(dashboard.dashboard?.transactions)
        #expect(payments.filter { $0.place.contains("NIMBO") }.count > 20, "enough repeat visits for adding up")
        #expect(Set(dashboard.dashboard?.accountNames.values.map { $0 } ?? []) == [TourData.accountName],
                "the tour names no real bank")
    }

    /// Every card has its German, and the cards about features say what they show, in both languages.
    @Test func theCardsSayWhatTheyShowInBothLanguages() {
        for step in TourStep.allCases {
            let english = step.text(.english), german = step.text(.german)
            #expect(!german.isEmpty && german != english, "\(step) has its German")
            #expect(!english.contains("!") && !german.contains("!"), "no exclamation marks")
        }
        #expect(TourStep.month.text(.english) == "Tap a month: its numbers show above.")
        #expect(TourStep.cards.text(.german) == "Tippe auf Ausgaben: der Monat nach Kategorien.")
        #expect(TourStep.category.text(.english) == "Tap a category: its months, and the link to each month’s payments.")
        #expect(TourStep.category.text(.german)
                == "Tippe auf eine Kategorie: ihre Monate und der Weg zu den Buchungen jedes Monats.")
        #expect(TourStep.categories.text(.english) == "Choose categories and add your own. Hold a category to rename or delete it.")
        #expect(TourStep.categories.text(.german).contains("Umbenennen oder Löschen"))
        #expect(TourStep.addUp.text(.german).contains("Summieren"))
        #expect(TourStep.allFrom.text(.german).contains("Alle"))
        #expect(TourStep.select.text(.english) == "Tap to select several payments and move, rename or link them at once.")
        #expect(TourStep.select.text(.german)
                == "Tippe hier, um mehrere Buchungen auszuwählen und auf einmal zu verschieben, umzubenennen oder zu verknüpfen.")
        #expect(TourStep.dashboardSettings.text(.english)
                == "Choose the accent and the chrome here, and add up same names in every list.")
        #expect(TourStep.importFiles.text(.english) == "Files from your bank, receipts and cash come in here.")
        #expect(TourStep.quickSort.text(.english)
                == "What an import leaves Not sorted, you go through here name by name. One tap sorts all of a name’s payments.")
        #expect(TourStep.quickSort.text(.german)
                == "Was nach einem Import nicht sortiert ist, gehst du hier Name für Name durch. Einmal tippen sortiert alle Buchungen eines Namens.")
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
                                                           ("02.10.2025", "Tintenwinkel Schreibwaren", "Einkauf", -500)])])
        let payment = try #require(try await person.ledger.payments().first)
        let eatingOut = try #require(try await person.categories().name(of: "eating-out"))
        _ = try await person.switchCategory(id: payment.id, to: eatingOut)
        let before = try await person.ledger.export(on: Self.now)

        let parent = Self.parent()
        let tour = Self.model(in: parent)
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
        let model = TourModel {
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
