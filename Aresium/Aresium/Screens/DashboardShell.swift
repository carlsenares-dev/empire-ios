import SwiftUI

/// The dashboard's tabs: Month, History, Accounts and Search (the system's search tab), each a stack of its own
/// (`DashboardCover.places`) that keeps its pages while another tab shows; a tap on the tab shown goes back to its root,
/// as the system does. Month's root is under the app's header (in the new look the Month screen, with buttons of its
/// own); History's, Accounts' and Search's are under the navigation bar with the gear (in the new look History's and
/// Accounts' under a large title, Settings on the Month screen's gear). Every pushed page has the app's
/// header (`top`), in each tab. The new look shows the system's tab bar (`TabBarStyle.system`, Settings → Display's default), or hides it and draws its
/// own (`DashboardTabBar`, `TabBarStyle.own`) at the bottom as a bar inset, with Search beside it; it goes while the
/// keyboard is up, which covers the system's bar. The inset's room does not reach the pages inside the tabs' stacks (they
/// keep only the home indicator's), so every page of a tab keeps clear of the own bar by itself (`clearsTabBar`, from
/// `tabBarTop`) and scrolls under it. A tab chosen in either bar goes through `DashboardCover.choose`, so the tab shown goes back
/// to its root. Look around shows the same tabs on its own
/// cover, with its way out (`leave`) on each root.
struct DashboardShell<Top: View, Month: View, History: View, Bottom: View>: View {
    @Bindable var cover: DashboardCover
    let store: DashboardStore
    let palette: Palette
    let layout: DashboardLayout
    let graphMoves: Bool
    let band: AresiumBand
    /// Search is offered (the person's store, not the bundled sample).
    let showsSearch: Bool
    var chooseLayout: (() -> Void)? = nil
    let openGuide: () -> Void
    let openSettings: () -> Void
    /// Look around's "Done" on History's and Search's roots (Month's root has its own); nil in the person's app.
    var leave: (() -> Void)? = nil
    /// Month's header (nil) or a pushed page's.
    @ViewBuilder let top: (DashboardRoute?) -> Top
    @ViewBuilder let month: () -> Month
    @ViewBuilder let history: () -> History
    /// What stands at the bottom over every tab, once, above the tab bar (the import's result and offers): it stays as it is
    /// while another tab is chosen.
    @ViewBuilder let bottom: () -> Bottom
    /// How far each tab's content keeps clear of the bottom, and the shell itself: between them is the tab bar.
    @State private var tabBottoms: [DashboardTab: CGFloat] = [:]
    @State private var ownBottom: CGFloat = 0
    /// The keyboard is up: the new look's bar goes, as the keyboard covers the system's.
    @State private var keyboardUp = false
    /// Where the own bar's top stands on the screen (global), as last laid out.
    @State private var barTop: CGFloat?
    @Environment(\.showsRedesign) private var redesign
    @Environment(\.chrome) private var chrome

    /// How Search stands beside the new look's bar: its symbol alone in the chrome (`.plain`), or on a glass circle
    /// (`.glass`).
    private static var searchLook: DashboardSearchButton.Look { .plain }

    /// The system's tab bar or the app's own, as chosen in Settings → Display (`ChromeChoice.tabBar`).
    @AppStorage(ChromeChoice.tabBarKey) private var storedBar: String?
    private var barStyle: TabBarStyle { ChromeChoice.tabBar(storedBar) }

    var body: some View {
        // Every choice of a tab, also of the tab shown (which goes back to its root), through `choose`.
        TabView(selection: Binding(get: { cover.tab }, set: { cover.choose($0) })) {
            Tab("Month", systemImage: "calendar", value: DashboardTab.month) {
                stack(.month, chooseLayout: chooseLayout, root: month)
            }
            Tab("History", systemImage: redesign ? "chart.bar.xaxis" : "chart.xyaxis.line", value: DashboardTab.history) {
                if redesign {
                    stack(.history, bar: RootBar(title: String(localized: "History"), leave: leave, large: true)) {
                        HistoryScreen(store: store, place: $cover.places.history, open: { cover.open($0, in: .history) },
                                      chooseCategories: { cover.places.history.choosesCategories = true })
                    }
                } else {
                    stack(.history, bar: RootBar(title: String(localized: "History"), openSettings: openSettings,
                                                 leave: leave),
                          root: history)
                }
            }
            if redesign {
                Tab("Accounts", systemImage: "creditcard", value: DashboardTab.accounts) {
                    stack(.accounts, bar: RootBar(title: String(localized: "Accounts"), leave: leave, large: true)) {
                        AccountsScreen(store: store, open: { cover.open($0, in: .accounts) }, typeBalance: typeBalance)
                    }
                }
            }
            if showsSearch {
                Tab("Search", systemImage: "magnifyingglass", value: DashboardTab.search, role: .search) {
                    stack(.search, bar: RootBar(title: String(localized: "Search"), openSettings: openSettings,
                                                leave: leave)) {
                        SearchScreen(store: store, palette: palette, band: band, status: true) { cover.open($0, in: .search) }
                    }
                }
            }
        }
        .tint(redesign ? chrome.tabTint : nil)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { ownBottom = $0 }
        .overlay(alignment: .bottom) { bottom().padding(.bottom, tabBar) }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if ownBarShows {
                DashboardTabBar(chosen: cover.tab, search: showsSearch ? Self.searchLook : nil) { cover.choose($0) }
                    .padding(.bottom, Self.barDrop)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { barTop = $0 }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            keyboardUp = DashboardShellKeyboard.covers(note)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardUp = false
        }
        .onChange(of: showsSearch, initial: true) { _, shows in
            if !shows, cover.tab == .search { cover.tab = .month }         // no tab of that name to show
        }
        .onChange(of: redesign, initial: true) { _, shows in
            if !shows, cover.tab == .accounts { cover.tab = .month }        // only the new look has the tab
        }
    }

    /// "Enter balance" on an account of the Accounts tab: its sheet for that purpose, named as the tab names the account.
    private func typeBalance(_ accountID: String, _ purpose: TypedBalanceModel.Purpose) {
        guard cover.link == nil else { return }
        let name = store.dashboard?.accountNames[accountID] ?? String(localized: "Account")
        cover.places.accounts.typedBalance = TypedBalanceModel(accountID: accountID, name: name, store: store,
                                                               purpose: purpose)
    }

    private func stack<Root: View>(_ tab: DashboardTab, bar: RootBar? = nil, chooseLayout: (() -> Void)? = nil,
                                   @ViewBuilder root: @escaping () -> Root) -> some View {
        DashboardStack(store: store, palette: palette, place: place(tab), layout: layout, graphMoves: graphMoves,
                       band: band, chooseLayout: chooseLayout, openGuide: openGuide, bar: bar, top: top, root: root)
            .toolbar(redesign && barStyle == .own ? .hidden : .automatic, for: .tabBar)   // the own bar instead
            .background(SystemTabBarAccessibility(hidden: redesign && barStyle == .own))
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { tabBottoms[tab] = $0 }
            .environment(\.tabBarTop, ownBarShows ? barTop : nil)
    }

    /// The new look's own bar stands at the bottom: chosen in Settings, and the keyboard down.
    private var ownBarShows: Bool { redesign && barStyle == .own && !keyboardUp }

    /// How far the new look's bar reaches down into the space kept for the home indicator, so it stands as low as the
    /// system's bar does.
    private static var barDrop: CGFloat { -8 }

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

extension EnvironmentValues {
    /// Where the own tab bar's top stands on the screen (global) while it shows; nil with the system's bar and while the
    /// keyboard is up.
    @Entry var tabBarTop: CGFloat? = nil
}

extension View {
    /// Keeps a tab's page clear of the own tab bar (`tabBarTop`): the page's safe area ends where the bar's fade starts
    /// above the bar, so a list scrolled to its end shows its last row (and a page's end link) in full ink above both.
    /// Nothing changes with the system's bar or the keyboard up.
    func clearsTabBar() -> some View { modifier(ClearsTabBar()) }
}

private struct ClearsTabBar: ViewModifier {
    @Environment(\.tabBarTop) private var barTop
    @Environment(\.chrome) private var chrome
    /// Where the page's safe area ends on the screen (global), without the room added here: the page's own bottom, as it
    /// is laid out inside its safe area (the proxy's insets lie outside its frame).
    @State private var safeEnd: CGFloat?

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.bottom, room)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { safeEnd = $0 }
    }

    /// The part of the page under the bar and its fade (`BarFade`, which starts `fadeAbove` over the bar's top) that its
    /// safe area does not keep clear yet.
    private var room: CGFloat {
        guard let barTop, let safeEnd else { return 0 }
        return max(0, safeEnd - (barTop - CGFloat(chrome.tabBar.fadeAbove)))
    }
}

/// Whether a keyboard frame change leaves the keyboard over the bottom of the screen: a software keyboard, not the
/// small bar a hardware keyboard leaves.
private enum DashboardShellKeyboard {
    @MainActor static func covers(_ note: Notification) -> Bool {
        guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let screen = (note.object as? UIScreen) ?? UIScreen.screens.first else { return false }
        return frame.height > 120 && frame.minY < screen.bounds.height
    }
}

/// Takes the system's tab bar out of VoiceOver while the app's own bar stands in for it: the hidden bar's items stay in
/// the accessibility tree otherwise, and every tab would be read twice.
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
