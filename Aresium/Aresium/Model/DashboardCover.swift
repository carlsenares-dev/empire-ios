import Observation
import SwiftUI

@MainActor @Observable
final class DashboardCover {
    let layout: LayoutChoice
    /// The tab shown.
    var tab = DashboardTab.month
    /// Where each tab's stack is (pushed screens, the page, the open payment), kept while another tab shows.
    var places = DashboardPlaces()
    /// The shown tab's place: where the header's back and Select act, and where a day, the quick sort and a typed balance
    /// open (`dashboardWindows`).
    var place: DashboardPlace {
        get { places[tab] }
        set { places[tab] = newValue }
    }
    /// Every tab's place, for what the data changes on their pages.
    var everyPlace: EveryPlace { EveryPlace { [self] change in places.changeEach(change) } }
    var showsSettings = false
    /// The slot: where something from outside leads, not followed yet.
    private(set) var link: AresiumURL?
    /// How many links followed led to Month's root (`start`, a month's `review`): the Month screen shows its top for each,
    /// so the month led to shows its figures.
    private(set) var monthRootLinks = 0
    @ObservationIgnored let windows = AppWindows()

    init(layout: LayoutChoice) { self.layout = layout }

    // MARK: something from outside

    func receive(_ link: AresiumURL, in store: DashboardStore) {
        self.link = link
        makeWay(in: store)
    }

    /// The link that waits, followed in the tab it leads into (`AresiumURL.tab`); the other tabs keep their pages.
    func follow(in store: DashboardStore) -> AresiumURL? {
        guard let link else { return nil }
        self.link = nil
        if let tab = link.tab {
            let shown = self.tab == tab
            self.tab = tab
            // Changing the store's month can redraw views that read the tab's place.
            var destination = places[tab]
            // Pages closed in a tab not shown: the system closes them only as the tab lays itself out, and then sets the path
            // to where that led, over a page opened meanwhile. A new stack has none to close.
            if !shown, !destination.path.isEmpty { destination.stacks &+= 1 }
            destination.follow(link, in: store)
            places[tab] = destination
        }
        switch link {
        case .start, .review: monthRootLinks += 1
        case .category, .importData: break
        }
        return link
    }

    func forgetLink() { link = nil }

    /// A tap on a tab of the new look's bar: that tab shows with the page it was left on; a tap on the tab that shows
    /// takes its stack back to its root, as the system's tab bar does.
    func choose(_ tab: DashboardTab) {
        if self.tab == tab {
            places[tab].path = []
        } else {
            self.tab = tab
        }
    }

    /// The app gone to the background (`ContentView`'s scene phase): the month chosen goes (`DashboardStore.appLeft`), and so
    /// does the link that waits, which would lead somewhere long after it came.
    func appLeft(_ store: DashboardStore) {
        store.appLeft()
        forgetLink()
    }

    /// A page pushed from a tab's root, unless a link waits: what came from outside wins, as on the pages pushed
    /// (`DashboardStack`).
    func open(_ route: DashboardRoute, in tab: DashboardTab) {
        if link == nil { places[tab].open(route) }
    }

    func makeWay(in store: DashboardStore) {
        Task { windows.makeWay(animated: true) {} }
    }

    /// The data is gone or opens anew: nothing stays, and nothing waits.
    func closeAll() {
        places = DashboardPlaces()
        tab = .month
        showsSettings = false
        link = nil
    }

    /// The start screen as it opens: Month's root on its own month, expenses, and nothing pushed in any tab. So it shows when
    /// another layout is put in use, which may have none of the pages open before.
    func showStart(in store: DashboardStore) {
        places = DashboardPlaces()
        tab = .month
        store.showReview(month: nil)
    }

}

#if DEBUG
extension DashboardCover {
    /// The place the launch arguments ask for, in the tab that shows it: `-tab month|history|accounts|search`, else
    /// Search for its page, History for what lies over Overview (`-sampleOverview`, `-openMonthPage`,
    /// `-openFixedCosts`), else Month.
    func showLaunched(_ place: DashboardPlace, arguments: [String]) {
        var place = place
        var tab: DashboardTab = place.current ? .month : .history
        if place.path.first == .search {
            place.path.removeFirst()                            // the Search tab's root is that page
            tab = .search
        }
        if arguments.contains("-openAccounts") { tab = .accounts }
        tab = DashboardTab(launch: arguments) ?? tab
        place.current = tab != .history
        places[tab] = place
        self.tab = tab
    }
}
#endif
