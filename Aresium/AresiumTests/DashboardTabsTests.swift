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
        cover.places.accounts.open(.allPayments(month: "2025-09"))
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
            #expect(cover.places.history.path == before.history.path && cover.places.search.path == before.search.path
                        && cover.places.accounts.path == before.accounts.path, "the other tabs keep their pages")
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

    /// A tap on another tab of the bar shows it with the page it was left on, every tab keeping its own; a tap on the
    /// tab shown takes only that tab back to its root, as the system's bar does.
    @Test func theBarSwitchesTabsAndATapOnTheShownOneGoesToItsRoot() {
        let cover = DashboardCover(layout: LayoutChoice(.numbers))
        let monthPage = DashboardRoute(monthPage: "2025-09", side: .expenses)
        cover.places.month.open(monthPage)
        cover.places.history.open(.fixedCosts(.income))
        cover.places.accounts.open(.allPayments(month: "2025-09"))

        cover.choose(.history)
        #expect(cover.tab == .history && cover.place.path == [.fixedCosts(.income)])
        cover.choose(.accounts)
        #expect(cover.tab == .accounts && cover.place.path == [.allPayments(month: "2025-09")])
        cover.choose(.month)
        #expect(cover.tab == .month && cover.place.path == [monthPage], "each tab keeps its place")

        cover.choose(.month)
        #expect(cover.tab == .month && cover.places.month.path.isEmpty, "the tab shown goes back to its root")
        #expect(cover.places.history.path == [.fixedCosts(.income)]
                    && cover.places.accounts.path == [.allPayments(month: "2025-09")], "the others keep theirs")
        cover.choose(.search)
        #expect(cover.tab == .search)
    }

    /// The bar holds Month, History and Accounts in that order, Search beside it, each with its name in both
    /// languages; only Month's symbol is filled when chosen.
    @Test func theBarNamesItsTabs() {
        #expect(DashboardTab.onBar == [.month, .history, .accounts])
        #expect(DashboardTab.onBar.map { $0.title(language: .english) } == ["Month", "History", "Accounts"])
        #expect(DashboardTab.onBar.map { $0.title(language: .german) } == ["Monat", "Verlauf", "Konten"])
        #expect(DashboardTab.search.title(language: .english) == "Search"
                    && DashboardTab.search.title(language: .german) == "Suche")
        #expect(DashboardTab.allCases.filter(\.fillsWhenChosen) == [.month])
    }

    /// NIMBO's name with the key the dashboard gives it (`nimbo` stands for a name's pages only).
    private func nimboName(in store: DashboardStore) throws -> PaymentNameRoute {
        let key = try #require(store.dashboard?.transactions.first { $0.place == nimbo.title }?.nameKey)
        return PaymentNameRoute(key: key, title: nimbo.title)
    }

    /// One of NIMBO's payments, renamed on its page (as from any list) for `scope`.
    private func rename(_ month: String, to name: String, scope: PaymentNameScope, in store: DashboardStore) async throws {
        let payment = try #require(store.dashboard?.transactions.first { $0.place == nimbo.title && $0.month == month })
        let page = store.transactionDetailStore(for: payment)
        await page.prepareRename()
        await page.rename(to: name, scope: scope)
        #expect(page.saveError == nil)
    }

    /// A name renamed, a category renamed or removed and an import's payments taken away reach the pages and selections of
    /// every tab, whichever shows.
    @Test func whatTheDataChangesReachesEveryTab() async throws {
        let store = try await store()
        let cover = deep(in: store, showing: .history)
        let nimbo = try nimboName(in: store)
        cover.places.search.path = [DashboardRoute(name: nimbo)]
        cover.places.history.path = [DashboardRoute(name: nimbo), DashboardRoute(name: nimbo, month: "2025-09")]
        try await rename("2025-09", to: "Weekly shop", scope: .shop, in: store)
        #expect(Set(store.nameMoves.payments.keys) == [nimbo.key], "the store tells which name moved")
        cover.everyPlace.change { $0.follow(store.nameMoves, in: store.dashboard) }
        let renamed = PaymentNameRoute(key: "own:weekly shop", title: "Weekly shop")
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

    /// A payment renamed alone leaves its name's month without payments of the name: that month's page goes in every tab,
    /// the pages over it stay, and the name's page stays. A name's page pushed from the payment's page before the move was
    /// followed is not there twice.
    @Test func aNameMovedLeavesNoEmptyMonthAndNoPageTwice() async throws {
        let store = try await store()
        let cover = deep(in: store, showing: .month)
        let nimbo = try nimboName(in: store)
        cover.places.history.path = [DashboardRoute(name: nimbo), DashboardRoute(name: nimbo, month: "2025-09")]
        cover.places.search.path = [DashboardRoute(name: nimbo, month: "2025-09"), .search]
        let month = cover.places.month.path
        try await rename("2025-09", to: "Fiktiv Party", scope: .payment, in: store)
        cover.everyPlace.change { $0.follow(store.nameMoves, in: store.dashboard) }
        #expect(cover.places.history.path == [DashboardRoute(name: nimbo)])
        #expect(cover.places.search.path == [.search])
        #expect(cover.places.month.path == month, "pages of other names stay")

        let weekly = PaymentNameRoute(key: "own:weekly shop", title: "Weekly shop")
        cover.places.search.path = [DashboardRoute(name: nimbo), DashboardRoute(name: weekly)]
        try await rename("2025-10", to: "Weekly shop", scope: .shop, in: store)
        cover.everyPlace.change { $0.follow(store.nameMoves, in: store.dashboard) }
        #expect(cover.places.search.path == [DashboardRoute(name: weekly)], "once")
        #expect(cover.places.history.path == [DashboardRoute(name: weekly)])
    }

    /// What became of the names: a name gone leads to where its payments are now, one spelt otherwise or with a month
    /// fewer is told with its newest payment, and one unchanged is not told.
    @Test func theNamesMovedAreToldOnce() async throws {
        let store = try await store()
        let nimbo = try nimboName(in: store)
        let before = try #require(store.dashboard?.nameGroups)
        let unchanged = try #require(store.dashboard)
        #expect(NameMoves.payments(from: before, to: unchanged).isEmpty)
        #expect(NameMoves.payments(from: nil, to: unchanged).isEmpty, "nothing before")

        try await rename("2025-09", to: "Fiktiv Party", scope: .payment, in: store)
        let alone = try #require(store.dashboard)
        let newest = try #require(alone.nameGroups?[nimbo.key]?.allRows.first)
        #expect(NameMoves.payments(from: before, to: alone) == [nimbo.key: newest.id], "a month fewer")

        try await rename("2025-10", to: "Weekly shop", scope: .shop, in: store)
        let moved = try #require(store.dashboard)
        let id = try #require(NameMoves.payments(from: alone.nameGroups, to: moved)[nimbo.key])
        #expect(moved.transactions.first { $0.id == id }?.nameKey == "own:weekly shop")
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
        cover = DashboardCover(layout: LayoutChoice(layout))
        cover.showLaunched(DashboardPlace(), arguments: ["-tab", "accounts"])
        #expect(cover.tab == .accounts && cover.places.accounts.current && cover.places.accounts.path.isEmpty)
        #expect(DashboardTab.allCases == [.month, .history, .accounts, .search])
        for arguments in [[], ["-tab"], ["-tab", "overview"]] { #expect(DashboardTab(launch: arguments) == nil) }
    }
}
