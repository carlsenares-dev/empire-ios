import SwiftUI

/// The dashboard's tabs, each a stack of its own (`DashboardPlaces`).
nonisolated enum DashboardTab: String, CaseIterable, Hashable, Sendable {
    case month, history, accounts, search

    /// The tabs on the new look's tab bar, in order; Search stands beside it.
    static let onBar: [DashboardTab] = [.month, .history, .accounts]

    /// The tab's name, on the bar and for VoiceOver.
    func title(language: AppLanguage = .current) -> String {
        switch self {
        case .month: language.string("Month")
        case .history: language.string("History")
        case .accounts: language.string("Accounts")
        case .search: language.string("Search")
        }
    }

    /// The tab's symbol on the new look's bar.
    var symbol: String {
        switch self {
        case .month: "calendar"
        case .history: "chart.bar.xaxis"
        case .accounts: "creditcard"
        case .search: "magnifyingglass"
        }
    }

    /// Whether the chosen tab's symbol is drawn filled: only Month's calendar, the others keep their lines.
    var fillsWhenChosen: Bool { self == .month }
}

extension AresiumURL {
    /// The tab a link leads into: Month for the start, a month and a category; nil for Import, whose file picker opens over
    /// whatever shows.
    var tab: DashboardTab? {
        switch self {
        case .start, .review, .category: .month
        case .importData: nil
        }
    }
}

/// Where each tab's stack is. What the data changes on the pages (a category or a name renamed, a category removed, an
/// import's payments taken away) reaches every place, shown or not (`changeEach`).
struct DashboardPlaces {
    var month = DashboardPlace()
    var history = DashboardPlace(current: false)
    var accounts = DashboardPlace()
    var search = DashboardPlace()

    subscript(tab: DashboardTab) -> DashboardPlace {
        get {
            switch tab {
            case .month: month
            case .history: history
            case .accounts: accounts
            case .search: search
            }
        }
        set {
            switch tab {
            case .month: month = newValue
            case .history: history = newValue
            case .accounts: accounts = newValue
            case .search: search = newValue
            }
        }
    }

    /// Each place in turn.
    mutating func changeEach(_ change: (inout DashboardPlace) -> Void) {
        change(&month)
        change(&history)
        change(&accounts)
        change(&search)
    }

    /// Whether any place does.
    func any(_ test: (DashboardPlace) -> Bool) -> Bool { DashboardTab.allCases.contains { test(self[$0]) } }
}

/// Every place of one dashboard, changed at once: the tabs' four (`DashboardCover.everyPlace`), or the tour's one.
struct EveryPlace {
    let change: ((inout DashboardPlace) -> Void) -> Void

    /// A dashboard of one stack (the tour).
    static func one(_ place: Binding<DashboardPlace>) -> EveryPlace {
        EveryPlace { change in change(&place.wrappedValue) }
    }
}

#if DEBUG
extension DashboardTab {
    /// `-tab month|history|accounts|search`: the tab shown at launch.
    init?(launch arguments: [String]) {
        guard let index = arguments.firstIndex(of: "-tab"), arguments.indices.contains(index + 1),
              let tab = DashboardTab(rawValue: arguments[index + 1]) else { return nil }
        self = tab
    }
}
#endif
