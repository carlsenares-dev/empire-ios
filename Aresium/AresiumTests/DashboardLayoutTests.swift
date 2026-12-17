import Foundation
import SwiftUI
import Testing
@testable import Aresium

@MainActor
struct DashboardLayoutTests {
    // MARK: the choice

    @Test func everybodyStartsWithNumbers() {
        #expect(DashboardLayout.standard == .numbers && DashboardLayout.key == "aresium.layout")
        #expect(DashboardLayout.saved(in: PhoneTest.defaults()) == .numbers)
        #expect(LayoutChoice(defaults: PhoneTest.defaults()).layout == .numbers)
        // The old Graph switch is not carried over.
        let before = PhoneTest.defaults()
        before.set(true, forKey: "aresium.graph")
        #expect(DashboardLayout.saved(in: before) == .numbers)
    }

    @Test(arguments: DashboardLayout.allCases)
    func theChoiceIsKept(layout: DashboardLayout) {
        let defaults = PhoneTest.defaults()
        let choice = LayoutChoice(defaults: defaults)
        choice.use(layout)
        #expect(choice.layout == layout)
        #expect(LayoutChoice(defaults: defaults).layout == layout, "the next launch")
    }

    @Test func anUnknownValueReadsAsNumbers() {
        let defaults = PhoneTest.defaults()
        for value in ["accounts", "", "Graph"] {
            defaults.set(value, forKey: DashboardLayout.key)
            #expect(DashboardLayout.saved(in: defaults) == .numbers)
        }
        defaults.set(3, forKey: DashboardLayout.key)
        #expect(DashboardLayout.saved(in: defaults) == .numbers)
    }

    @Test func theLaunchArgumentStaysInMemory() {
        let defaults = PhoneTest.defaults()
        defaults.set("categories", forKey: DashboardLayout.key)
        let shown = LayoutChoice.forLaunch(arguments: ["-samplePhone", "-layout", "graph"], defaults: defaults)
        #expect(shown.layout == .graph)
        shown.use(.numbers)
        #expect(shown.layout == .numbers && defaults.string(forKey: DashboardLayout.key) == "categories")
        for arguments in [["-samplePhone"], ["-layout"], ["-layout", "unknown"]] {
            #expect(LayoutChoice.forLaunch(arguments: arguments, defaults: defaults).layout == .categories)
        }
    }

    /// The export carries the data, not how the dashboard looks.
    @Test func itIsNotInTheExport() throws {
        let source = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Aresium/Model/LedgerExport.swift"), encoding: .utf8)
        #expect(!source.contains("DashboardLayout") && !source.contains("LayoutChoice") && !source.contains(DashboardLayout.key))
    }

    @Test func theNamesInBothLanguages() {
        #expect(DashboardLayout.allCases.map { $0.name(.english) } == ["Numbers", "Categories", "Graph"])
        #expect(DashboardLayout.allCases.map { $0.name(.german) } == ["Zahlen", "Kategorien", "Diagramm"])
    }

    @Test func theStartScreen() {
        #expect(DashboardLayout.numbers.start == .numbers)
        #expect(DashboardLayout.categories.start == .pages && DashboardLayout.categories.head(.current) == .threeNumbers)
        #expect(DashboardLayout.graph.start == .pages && DashboardLayout.graph.head(.current) == .dots)
        #expect(!DashboardLayout.categories.showsGraph(.current) && DashboardLayout.graph.showsGraph(.current))
    }

    @Test func aMonthsPage() {
        let month = DashboardScope.month("2025-09")
        for layout in [DashboardLayout.numbers, .categories] {
            #expect(layout.head(month) == .threeNumbers && !layout.showsGraph(month))
        }
        #expect(DashboardLayout.graph.head(month) == .dots && DashboardLayout.graph.showsGraph(month))
    }

    @Test func overview() {
        #expect(DashboardLayout.numbers.overviewIsPage && DashboardLayout.numbers.showsGraph(.overview))
        #expect(DashboardLayout.numbers.head(.overview) == .dots)
        #expect(!DashboardLayout.categories.overviewIsPage && !DashboardLayout.categories.showsGraph(.overview))
        #expect(DashboardLayout.categories.head(.overview) == .threeNumbers)
        #expect(!DashboardLayout.graph.overviewIsPage && DashboardLayout.graph.showsGraph(.overview))
        #expect(DashboardLayout.graph.head(.overview) == .dots)
    }

    @Test func theGraphOverMonthsAndItsMotion() {
        #expect(DashboardLayout.allCases.map(\.showsMonthsGraph) == [true, false, true])
        #expect(DashboardLayout.allCases.map(\.offersGraphMotion) == [false, false, true])
        for setting in [true, false] {
            #expect(DashboardLayout.numbers.graphMoves(setting: setting), "always moves")
            #expect(DashboardLayout.graph.graphMoves(setting: setting) == setting)
        }
    }

    /// The dots' pages lie as before; under the three numbers they lie as those are named, so the line under them goes the
    /// way the pages go.
    @Test func thePagesOrder() {
        #expect(DashboardLayout.Head.dots.sides == [.expenses, .income])
        #expect(DashboardLayout.Head.threeNumbers.sides == [.income, .expenses])
    }

    // MARK: where links, back and another layout lead

    private func store() async throws -> DashboardStore {
        let phone = try await PhoneTest.backend(chosen: ["groceries", "salary"])
        _ = try await phone.importFiles([PhoneTest.vrBank([("01.08.2025", "Fiktiv Werke GmbH", "Gehalt", 200_000),
                                                           ("05.08.2025", "NIMBO Supermarkt GmbH", "NIMBO", -5_000),
                                                           ("05.09.2025", "NIMBO Supermarkt GmbH", "NIMBO", -6_000),
                                                           ("05.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -7_000)])])
        let store = DashboardStore(phone: phone)
        await store.reload()
        return store
    }

    /// In Numbers the pages stand in for the start screen's, which offered the guide and the categories' card; a month's page
    /// in the other layouts never did.
    @Test func thePagesOfNumbersOfferWhatTheStartScreenDid() {
        #expect(DashboardLayout.allCases.map(\.pagesOfferTheStart) == [true, false, false])
    }

    /// A place deep in a layout: the pages each can have open, with a month picked, a day and a payment open.
    private func deep(_ layout: DashboardLayout, in store: DashboardStore) -> DashboardPlace {
        var place = DashboardPlace()
        place.side = .income
        store.showCurrent(month: "2025-08")
        if layout.overviewIsPage { place.open(.overview(.income)) } else { place.current = false }
        place.open(DashboardRoute(monthPage: "2025-09", side: .expenses))
        place.open(store.route(category: "Groceries", side: .expenses, scope: .month("2025-09")))
        place.payment = store.dashboard?.transactions.first
        place.day = DayRoute(date: "2025-09-05", side: .expenses)
        return place
    }

    @Test(arguments: DashboardLayout.allCases)
    func linksLeadToTheSamePagesFromEveryLayout(layout: DashboardLayout) async throws {
        let store = try await store()

        var place = deep(layout, in: store)
        place.follow(.start, in: store)
        #expect(place.path.isEmpty && place.current && place.side == .expenses && place.day == nil)
        #expect(store.currentMonth?.key == "2025-10", "the newest month, as the widget shows it")

        place = deep(layout, in: store)
        place.follow(.review("2025-09"), in: store)
        #expect(place.path.isEmpty && place.current && place.side == .expenses && place.day == nil)
        #expect(store.currentMonth?.key == "2025-09", "the review's month")
        #expect(store.result(.current)?.value == -60)

        place = deep(layout, in: store)
        place.follow(.category("Groceries"), in: store)
        #expect(place.path.map(\.category) == ["Groceries"] && place.path.map(\.month) == ["2025-10"])
        place.back()
        #expect(place.path.isEmpty && place.current, "back to the start screen")

        place = deep(layout, in: store)
        place.follow(.category("No such category"), in: store)
        #expect(place.path.isEmpty)
    }

    /// The same category's link again leads to the same page, but as a new arrival: the stack gives its page a new
    /// identity, so it opens on the link's month and not on a month chosen there before.
    @Test func aLinkToThePageOpenAlreadyIsANewArrival() async throws {
        let store = try await store()
        var place = DashboardPlace()
        place.follow(.category("Groceries"), in: store)
        let path = place.path, links = place.links
        #expect(path.map(\.month) == ["2025-10"])
        place.follow(.category("Groceries"), in: store)
        #expect(place.path == path && place.links == links + 1)
        place.follow(.importData, in: store)
        #expect(place.path == path && place.links == links + 1, "Import opens over the page, which stays")
    }

    /// Back from a page returns to the screen it was opened from, one by one.
    @Test func backReturnsToWhereAPageWasOpenedFrom() async throws {
        let store = try await store()
        var place = deep(.numbers, in: store)
        #expect(place.path.count == 3)
        place.back()
        #expect(place.path.last?.monthPage == "2025-09")
        place.back()
        #expect(place.path.last == .overview(.income))
        place.back()
        #expect(place.path.isEmpty && store.currentMonth?.key == "2025-08", "the month picked holds")
    }

    @Test(arguments: DashboardLayout.allCases)
    func anotherLayoutStartsAsItOpens(layout: DashboardLayout) async throws {
        let store = try await store()
        let cover = DashboardCover(layout: LayoutChoice(layout))
        cover.places.history = deep(layout, in: store)
        cover.tab = .history
        cover.showStart(in: store)
        #expect(cover.tab == .month)
        let place = cover.places.month
        #expect(place.path.isEmpty && place.current && place.side == .expenses)
        #expect(place.day == nil && place.payment == nil && place.selection == nil && place.quickSort == nil)
        #expect(cover.places.history.path.isEmpty && cover.places.history.day == nil, "every tab")
        #expect(store.currentChoice == nil && store.currentMonth?.key == "2025-10")
    }

    @Test func overviewsRouteIsNoOtherPage() {
        let route = DashboardRoute.overview(.income)
        #expect(route.overview && route.side == .income)
        #expect(route.monthPage == nil && route.month == nil && route.name == nil && !route.cash && !route.fixedCosts && !route.search)
        #expect(!route.isCategoryList && !route.isNamePage)
        #expect(route != .overview(.expenses) && route != DashboardRoute(category: "", side: .income))
    }
}
