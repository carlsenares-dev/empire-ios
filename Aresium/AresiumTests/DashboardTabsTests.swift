import Foundation
import Testing
@testable import Aresium

/// The three tabs' places on the cover: where a link leads, what reaches every tab, and the start as it opens.
@MainActor
struct DashboardTabsTests {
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

    private let nimbo = PaymentNameRoute(key: "merchant:nimbo supermarkt gmbh", title: "NIMBO Supermarkt GmbH")

    /// Pages open in every tab, a day and a payment over Month's, a month picked, and `tab` shown.
    private func deep(in store: DashboardStore, showing tab: DashboardTab, layout: DashboardLayout = .numbers) -> DashboardCover {
        let cover = DashboardCover(layout: LayoutChoice(layout))
        store.showCurrent(month: "2025-08")
        cover.places.month.side = .income
        cover.places.month.open(DashboardRoute(monthPage: "2025-09", side: .expenses))
        cover.places.month.open(store.route(category: "Groceries", side: .expenses, scope: .month("2025-09")))
        cover.places.month.payment = store.dashboard?.transactions.first
        cover.places.month.day = DayRoute(date: "2025-09-05", side: .expenses)
        cover.places.history.open(store.route(category: "Groceries", side: .expenses, scope: .overview))
        cover.places.search.open(DashboardRoute(name: nimbo))
        cover.tab = tab
        return cover
    }

    @Test func eachLinkLeadsIntoItsTab() {
        #expect(AresiumURL.start.tab == .month && AresiumURL.review("2025-09").tab == .month)
        #expect(AresiumURL.category("Groceries").tab == .month)
        #expect(AresiumURL.importData.tab == nil, "the file picker opens over the tab shown")
    }

    /// The links' contract (`DashboardLayoutTests.linksLeadToTheSamePagesFromEveryLayout`) from every tab and in every layout:
    /// each leads into Month, and the other tabs keep their pages.
    @Test(arguments: DashboardTab.allCases, DashboardLayout.allCases)
    func linksLeadToTheSamePagesFromEveryTab(tab: DashboardTab, layout: DashboardLayout) async throws {
        let store = try await store()

        func follow(_ link: AresiumURL) -> DashboardCover {
            let cover = deep(in: store, showing: tab, layout: layout)
            let before = cover.places
            cover.receive(link, in: store)
            #expect(cover.follow(in: store) == link && cover.follow(in: store) == nil, "once")
            #expect(cover.tab == (link.tab ?? tab))
            #expect(cover.places.history.path == before.history.path && cover.places.search.path == before.search.path,
                    "the other tabs keep their pages")
            return cover
        }

        var month = follow(.start).places.month
        #expect(month.path.isEmpty && month.current && month.side == .expenses && month.day == nil && month.payment == nil)
        #expect(store.currentMonth?.key == "2025-10", "the newest month, as the widget shows it")

        month = follow(.review("2025-09")).places.month
        #expect(month.path.isEmpty && month.current && month.side == .expenses && month.day == nil)
        #expect(store.currentMonth?.key == "2025-09", "the review's month")

        month = follow(.category("Groceries")).places.month
        #expect(month.path.map(\.category) == ["Groceries"] && month.path.map(\.month) == ["2025-10"])

        month = follow(.category("No such category")).places.month
        #expect(month.path.isEmpty, "a stale name opens Month's root")

        let imported = follow(.importData)
        #expect(imported.places.month.path.count == 2 && imported.places.month.day != nil, "Import leaves every page")
    }

    /// The data gone, or another layout put in use: every tab starts anew, on Month.
    @Test(arguments: DashboardTab.allCases)
    func everyTabStartsAnew(tab: DashboardTab) async throws {
        let store = try await store()
        var cover = deep(in: store, showing: tab)
        cover.receive(.review("2025-09"), in: store)
        cover.closeAll()
        #expect(cover.tab == .month && cover.link == nil)
        for each in DashboardTab.allCases { #expect(cover.places[each].path.isEmpty && cover.places[each].day == nil) }

        cover = deep(in: store, showing: tab)
        cover.showStart(in: store)
        #expect(cover.tab == .month && store.currentChoice == nil && store.currentMonth?.key == "2025-10")
        for each in DashboardTab.allCases {
            let place = cover.places[each]
            #expect(place.path.isEmpty && place.side == .expenses && place.day == nil && place.payment == nil)
            #expect(place.selection == nil && place.quickSort == nil && place.typedBalance == nil)
        }
        #expect(cover.places.month.current && !cover.places.history.current)
    }

    /// The tab shown names the place the header, the windows and a root's pages act on; the others stay as they are.
    @Test func theShownPlaceIsTheTabs() async throws {
        let store = try await store()
        let cover = deep(in: store, showing: .history)
        let before = cover.places
        cover.place.day = DayRoute(date: "2025-08-05", side: .expenses)
        cover.place.back()
        #expect(cover.places.history.day?.date == "2025-08-05" && cover.places.history.path.isEmpty)
        #expect(cover.places.month.path == before.month.path && cover.places.month.day == before.month.day)
        cover.tab = .search
        #expect(cover.place.path == [DashboardRoute(name: nimbo)])
    }

    /// A name renamed, a category renamed or removed and an import's payments taken away reach the pages and selections of
    /// every tab, whichever shows.
    @Test func whatTheDataChangesReachesEveryTab() async throws {
        let store = try await store()
        let cover = deep(in: store, showing: .history)
        cover.places.history.path = [DashboardRoute(name: nimbo), DashboardRoute(name: nimbo, month: "2025-09")]
        let renamed = PaymentNameRoute(key: "own:weekly shop", title: "Weekly shop")
        cover.everyPlace.change { $0.follow(nimbo, to: renamed) }
        #expect(cover.places.search.path == [DashboardRoute(name: renamed)])
        #expect(cover.places.history.path == [DashboardRoute(name: renamed), DashboardRoute(name: renamed, month: "2025-09")])

        let list = try #require(cover.places.month.path.last)
        cover.places.month.selection = PaymentSelection(route: list, ids: ["kept", "removed"])
        cover.everyPlace.change { $0.selection?.ids.subtract(["removed"]) }
        #expect(cover.places.month.selection?.ids == ["kept"])

        let phone = try #require(store.phone)
        try await phone.rename("groceries", to: "Fiktiv Vorrat")
        let categories = try await phone.categories()
        cover.everyPlace.change { $0.followCategories(categories) }
        #expect(cover.places.month.path.last?.category == "Fiktiv Vorrat")
        #expect(cover.places.month.selection?.route == cover.places.month.path.last, "the selection follows its list")
        #expect(cover.places.history.path.count == 2 && cover.places.search.path == [DashboardRoute(name: renamed)],
                "other pages stay")

        #expect(!cover.places.any(\.choosesCategories))
        cover.places.search.choosesCategories = true
        #expect(cover.places.any(\.choosesCategories))
    }

    /// The launch arguments' pages show in the tab that has them, whatever the layout: what lay over Overview in History,
    /// Search's page as the Search tab, the rest in Month; `-tab` chooses.
    @Test(arguments: DashboardLayout.allCases)
    func launchArgumentsShowTheirPagesInTheirTab(layout: DashboardLayout) {
        var asked = DashboardPlace(current: false, side: .income)
        asked.path = [.fixedCosts(.income)]
        var cover = DashboardCover(layout: LayoutChoice(layout))
        cover.showLaunched(asked, arguments: [])
        #expect(cover.tab == .history && cover.places.history.path == [.fixedCosts(.income)])
        #expect(!cover.places.history.current && cover.places.history.side == .income && cover.places.month.path.isEmpty)

        var search = DashboardPlace()
        search.path = [.search]
        cover = DashboardCover(layout: LayoutChoice(layout))
        cover.showLaunched(search, arguments: [])
        #expect(cover.tab == .search && cover.places.search.path.isEmpty)

        var month = DashboardPlace()
        month.path = [.accounts(month: "2025-09")]
        cover = DashboardCover(layout: LayoutChoice(layout))
        cover.showLaunched(month, arguments: [])
        #expect(cover.tab == .month && cover.places.month.path == [.accounts(month: "2025-09")] && cover.places.month.current)

        cover = DashboardCover(layout: LayoutChoice(layout))
        cover.showLaunched(month, arguments: ["-tab", "history"])
        #expect(cover.tab == .history && cover.places.history.path == [.accounts(month: "2025-09")])
        #expect(DashboardTab(launch: ["-tab", "search"]) == .search)
        for arguments in [[], ["-tab"], ["-tab", "overview"]] { #expect(DashboardTab(launch: arguments) == nil) }
    }
}
