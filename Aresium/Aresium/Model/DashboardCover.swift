import Observation
import SwiftUI

@MainActor @Observable
final class DashboardCover {
    let layout: LayoutChoice
    /// Where the start screen's lists rest, for the chooser's card of the layout in use.
    let startScroll = StartScroll()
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
    /// The chooser of the layouts while it is open, over the start screen or over Settings.
    private(set) var chooser: LayoutChooser?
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
            self.tab = tab
            // Changing the store's month can redraw views that read the tab's place.
            var destination = places[tab]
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

    /// A layout just taken in the chooser is in use first, so its start screen doesn't come after what was led to.
    func makeWay(in store: DashboardStore) {
        let chooser = chooser
        if let chooser {
            putInUse(from: chooser, in: store)
            chooser.giveWay()
        }
        // In an update of its own: in one with the new layout, the start screen kept the old month's name over the new month's
        // sums (a `ViewThatFits` under a sheet that goes at once).
        Task { closeWindow(under: chooser) }
    }

    /// The data is gone or opens anew: nothing stays, and nothing waits.
    func closeAll() {
        places = DashboardPlaces()
        tab = .month
        showsSettings = false
        chooser = nil
        link = nil
    }

    // MARK: the chooser

    func openChooser(from origin: LayoutChooser.Origin, hasStart: Bool) {
        guard chooser == nil else { return }
        chooser = LayoutChooser(origin: origin, inUse: layout.layout, hasStart: hasStart)
    }

    /// The layout taken in a chooser is put in use and the start screen shows as it opens in it: once, when its card fills the
    /// screen, or before that when something from outside comes. An old chooser's end changes nothing.
    func putInUse(from chooser: LayoutChooser, in store: DashboardStore) {
        guard chooser === self.chooser, let taken = chooser.takenOnce() else { return }
        layout.use(taken)
        showStart(in: store)
        startScroll.reset()
    }

    /// The start screen as it opens: Month's root on its own month, expenses, and nothing pushed in any tab. So it shows when
    /// another layout is put in use, which may have none of the pages open before.
    func showStart(in store: DashboardStore) {
        places = DashboardPlaces()
        tab = .month
        store.showReview(month: nil)
    }

    /// A chooser's own way out is over: what is under it looks as its last card does. After a layout was put in use Settings,
    /// which it was opened from, go with it.
    func ended(_ chooser: LayoutChooser) {
        guard chooser === self.chooser else { return }
        if chooser.hasStart, layout.layout != chooser.inUse { closeWindow(under: chooser) } else { self.chooser = nil }
    }

    /// The window that holds nothing closes; under the chooser at once and unseen, and the chooser goes after it.
    private func closeWindow(under chooser: LayoutChooser?) {
        windows.makeWay(animated: chooser == nil) { [self] in
            if let chooser, chooser === self.chooser { self.chooser = nil }
        }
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
        tab = DashboardTab(launch: arguments) ?? tab
        place.current = tab != .history
        places[tab] = place
        self.tab = tab
    }
}
#endif
