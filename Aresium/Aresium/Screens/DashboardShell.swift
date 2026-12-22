import SwiftUI

/// The dashboard's tabs: Month, History, Accounts and Search (the system's search tab), each a stack of its own
/// (`DashboardCover.places`) that keeps its pages while another tab shows; a tap on the tab shown goes back to its root,
/// as the system does. Month's root is under the app's header (in the new look the Month screen, with buttons of its
/// own); History's, Accounts' and Search's are under the navigation bar with the gear (in the new look History's and
/// Accounts' under a large title, Settings on the Month screen's gear). Every pushed page has the app's
/// header (`top`), in each tab. The tabs stand on the system's tab bar with icons in grey and chrome (`TabBarIcons`); it
/// steps aside while rows are being selected. A tab chosen goes through `DashboardCover.choose`, so the tab shown goes
/// back to its root. Look around shows the same tabs on its own cover, with its way out (`leave`) on each root.
struct DashboardShell<Top: View, Month: View, Bottom: View>: View {
    @Bindable var cover: DashboardCover
    let store: DashboardStore
    let palette: Palette
    let band: AresiumBand
    /// Search is offered (the person's store, not the bundled sample).
    let showsSearch: Bool
    let openSettings: () -> Void
    /// Look around's "Done" on History's and Search's roots (Month's root has its own); nil in the person's app.
    var leave: (() -> Void)? = nil
    /// Month's header (nil) or a pushed page's.
    @ViewBuilder let top: (DashboardRoute?) -> Top
    @ViewBuilder let month: () -> Month
    /// What stands at the bottom over every tab, once, above the tab bar (the import's result and offers): it stays as it is
    /// while another tab is chosen.
    @ViewBuilder let bottom: () -> Bottom
    /// How far each tab's content keeps clear of the bottom, and the shell itself: between them is the tab bar.
    @State private var tabBottoms: [DashboardTab: CGFloat] = [:]
    @State private var ownBottom: CGFloat = 0
    @Environment(\.chrome) private var chrome
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        // Every choice of a tab, also of the tab shown (which goes back to its root), through `choose`.
        TabView(selection: Binding(get: { cover.tab }, set: { cover.choose($0) })) {
            Tab(value: DashboardTab.month) {
                stack(.month, root: month)
            } label: { TabBarLabel(title: "Month", tab: .month, icons: icons) }
            Tab(value: DashboardTab.history) {
                stack(.history, bar: RootBar(title: String(localized: "History"), openSettings: openSettings, leave: leave)) {
                    HistoryScreen(store: store, place: $cover.places.history, open: { cover.open($0, in: .history) },
                                  chooseCategories: { cover.places.history.choosesCategories = true })
                }
            } label: { TabBarLabel(title: "History", tab: .history, icons: icons) }
            Tab(value: DashboardTab.accounts) {
                stack(.accounts, bar: RootBar(title: String(localized: "Accounts"), openSettings: openSettings, leave: leave)) {
                    AccountsScreen(store: store, open: { cover.open($0, in: .accounts) }, typeBalance: typeBalance)
                }
            } label: { TabBarLabel(title: "Accounts", tab: .accounts, icons: icons) }
            if showsSearch {
                Tab(value: DashboardTab.search, role: .search) {
                    stack(.search, bar: RootBar(title: String(localized: "Search"), openSettings: openSettings,
                                                leave: leave)) {
                        SearchScreen(store: store, palette: palette, band: band, status: true) { cover.open($0, in: .search) }
                    }
                } label: { TabBarLabel(title: "Search", tab: .search, icons: icons) }
            }
        }
        .tint(chrome.tabTint)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { ownBottom = $0 }
        .overlay(alignment: .bottom) {
            if !selecting { bottom().padding(.bottom, tabBar) }
        }
        .onChange(of: showsSearch, initial: true) { _, shows in
            if !shows, cover.tab == .search { cover.tab = .month }         // no tab of that name to show
        }
    }

    /// "Enter balance" on an account of the Accounts tab: its sheet for that purpose, named as the tab names the account.
    private func typeBalance(_ accountID: String, _ purpose: TypedBalanceModel.Purpose) {
        guard cover.link == nil else { return }
        let name = store.dashboard?.accountNames[accountID] ?? String(localized: "Account")
        cover.places.accounts.typedBalance = TypedBalanceModel(accountID: accountID, name: name, store: store,
                                                               purpose: purpose)
    }

    private func stack<Root: View>(_ tab: DashboardTab, bar: RootBar? = nil,
                                   @ViewBuilder root: @escaping () -> Root) -> some View {
        DashboardStack(store: store, palette: palette, place: place(tab),
                       band: band, bar: bar, top: top, root: root)
            .toolbar(selecting ? .hidden : .automatic, for: .tabBar)
            .background(SystemTabBarAccessibility(hidden: selecting))
            .background(TabBarChosenIcons(icons: icons, tabs: DashboardTab.allCases.filter { showsSearch || $0 != .search },
                                          chosen: cover.tab, barHidden: selecting))
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { tabBottoms[tab] = $0 }
    }

    private var icons: TabBarIcons {
        TabBarIcons(theme: chrome.theme, finish: chrome.finish, increasedContrast: contrast == .increased)
    }

    /// Rows are being selected: the tab bar steps aside for the selection's own bar.
    private var selecting: Bool { cover.place.selection != nil }

    /// The tab bar's height over the shell's bottom, as the tab shown keeps clear of it (none with the keyboard up, which
    /// covers the bar).
    private var tabBar: CGFloat { max(0, (tabBottoms[cover.tab] ?? 0) - ownBottom) }

    private func place(_ tab: DashboardTab) -> Binding<DashboardPlace> {
        switch tab {
        case .month: $cover.places.month
        case .history: $cover.places.history
        case .accounts: $cover.places.accounts
        case .search: $cover.places.search
        }
    }
}

/// Takes the system's tab bar out of VoiceOver while it is hidden (rows being selected): the hidden bar's items stay in
/// the accessibility tree otherwise, and VoiceOver would read tabs no one can see.
private struct SystemTabBarAccessibility: UIViewControllerRepresentable {
    let hidden: Bool

    func makeUIViewController(context: Context) -> Probe { Probe() }

    func updateUIViewController(_ probe: Probe, context: Context) {
        probe.hidden = hidden
        probe.apply()
    }

    final class Probe: UIViewController {
        var hidden = false

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            apply()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            apply()
        }

        func apply() { tabBarController?.tabBar.accessibilityElementsHidden = hidden }
    }
}
