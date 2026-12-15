import SwiftUI

/// The dashboard's three tabs: Month, History and Search (the system's search tab), each a stack of its own
/// (`DashboardCover.places`) that keeps its pages while another tab shows; a tap on the tab shown goes back to its root, as
/// the system does. Month's root is under the app's header; History's and Search's are under the navigation bar with the
/// gear. Every pushed page has the app's header (`top`), in each tab.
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

    var body: some View {
        TabView(selection: $cover.tab) {
            Tab("Month", systemImage: "calendar", value: DashboardTab.month) {
                stack(.month, chooseLayout: chooseLayout, root: month)
            }
            Tab("History", systemImage: "chart.xyaxis.line", value: DashboardTab.history) {
                stack(.history, bar: RootBar(title: String(localized: "History"), openSettings: openSettings),
                      root: history)
            }
            if showsSearch {
                Tab("Search", systemImage: "magnifyingglass", value: DashboardTab.search, role: .search) {
                    stack(.search, bar: RootBar(title: String(localized: "Search"), openSettings: openSettings)) {
                        SearchScreen(store: store, palette: palette, band: band) { cover.open($0, in: .search) }
                    }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { ownBottom = $0 }
        .overlay(alignment: .bottom) { bottom().padding(.bottom, tabBar) }
        .onChange(of: showsSearch, initial: true) { _, shows in
            if !shows, cover.tab == .search { cover.tab = .month }         // no tab of that name to show
        }
    }

    private func stack<Root: View>(_ tab: DashboardTab, bar: RootBar? = nil, chooseLayout: (() -> Void)? = nil,
                                   @ViewBuilder root: @escaping () -> Root) -> some View {
        DashboardStack(store: store, palette: palette, place: place(tab), layout: layout, graphMoves: graphMoves,
                       band: band, chooseLayout: chooseLayout, openGuide: openGuide, bar: bar, top: top, root: root)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { tabBottoms[tab] = $0 }
    }

    /// The tab bar's height over the shell's bottom, as the tab shown keeps clear of it (none with the keyboard up, which
    /// covers the bar).
    private var tabBar: CGFloat { max(0, (tabBottoms[cover.tab] ?? 0) - ownBottom) }

    private func place(_ tab: DashboardTab) -> Binding<DashboardPlace> {
        switch tab {
        case .month: $cover.places.month
        case .history: $cover.places.history
        case .search: $cover.places.search
        }
    }
}
