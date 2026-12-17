import SwiftUI

/// Look around with sample data (`TourModel.lookAround`): the app's tabs over the tour's made-up world, without
/// cards. Everything it shows and changes is its own: the made-up store and its widget numbers (in the tour's folder,
/// deleted when it ends), its tab and each tab's stack (`TourModel.tabs`, never the app's cover or places), the windows
/// its pages open, its Settings (the tour's sheet, which changes nothing) and the bank guide (nothing picked, nothing
/// sent). Nothing in it imports, restores or changes a setting: the import button says so, the band is only the word.
/// "Done" on each tab's root ends it; while its store is made, "Done" under the progress does.
struct LookAroundScreen<Header: View>: View {
    let tour: TourModel
    let palette: Palette
    /// The band that ends today's pages; a tap on it changes nothing here.
    let band: AresiumBand
    /// A pushed page's header, on the made-up store, with the tour's Settings behind its gear.
    @ViewBuilder let header: (DashboardRoute) -> Header

    var body: some View {
        Group {
            if tour.phase == .running, let world = tour.world {
                LookAroundShell(tour: tour, tabs: tour.tabs, world: world, palette: palette, band: band, header: header)
            } else {
                preparing
            }
        }
        .sheet(isPresented: Binding(get: { tour.showsSettings }, set: { if !$0 { tour.closeSettings() } })) {
            if let world = tour.world { TourSettingsSheet(tour: tour, world: world) }
        }
        .sheet(isPresented: Binding(get: { tour.showsGuide }, set: { tour.showsGuide = $0 })) {
            BankGuideSheet(importing: nil, outbox: nil)                 // nothing picked, no bank's name sent
        }
    }

    /// While the made-up store is filled (a moment), or when it could not be made: what is going on, and the way out.
    private var preparing: some View {
        VStack(spacing: 14) {
            Spacer()
            if case .failed = tour.phase {
                Text("The sample data could not be made.").aresiumType(.bodyStrong)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            } else {
                ProgressView().tint(AresiumColor.ink2)
                Text("Making up sample data…").aresiumType(.note).foregroundStyle(AresiumColor.ink2)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button(action: tour.end) {
                Text("Done", tableName: "Shared").aresiumType(.bodyStrong).foregroundStyle(AresiumColor.steel)
                    .padding(.horizontal, 24).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("endLookAround")
            .padding(.bottom, 30)
        }
        .foregroundStyle(AresiumColor.ink)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
    }
}

/// The tabs themselves, on Look around's own cover (`tabs`): the Month screen, History, Accounts and Search, the pages,
/// and the windows they open, all on the made-up store. The pages find their cover in the environment, so what they
/// ask for and what makes way is Look around's, never the app's.
private struct LookAroundShell<Header: View>: View {
    let tour: TourModel
    @Bindable var tabs: DashboardCover
    let world: TourWorld
    let palette: Palette
    let band: AresiumBand
    @ViewBuilder let header: (DashboardRoute) -> Header

    var body: some View {
        DashboardShell(cover: tabs, store: world.dashboard, palette: palette, layout: tour.layout,
                       graphMoves: tour.graphMoves, band: band, showsSearch: world.dashboard.offersSearch,
                       openGuide: { tour.showsGuide = true }, openSettings: tour.openSettings, leave: tour.end) { route in
            if let route { header(route) }
        } month: {
            MonthRootScreen(store: world.dashboard, paymentsToCheck: 0,
                            imports: ScreenHeader.Import(store: world.imports, choices: nil), wine: false,
                            toTop: tabs.monthRootLinks,
                            actions: MonthRootActions(open: { tabs.open($0, in: .month) },
                                                      chooseCategories: openCategories,
                                                      reviewPayments: {}, openImports: {},
                                                      openSettings: tour.openSettings,
                                                      openHistory: { tabs.tab = .history }, band: nil),
                            leave: tour.end)
        } history: {
            StartScreen(store: world.dashboard, palette: palette, current: .constant(false),
                        side: $tabs.places.history.side, layout: tour.layout, graphMoves: tour.graphMoves,
                        band: band, picksRange: false, openGuide: { tour.showsGuide = true },
                        openDay: { tabs.place.day = $0 }, openCategories: openCategories) {
                tabs.open($0, in: .history)
            }
        } bottom: {
            // "Not available with sample data" from the import button.
            ImportFeedback(store: world.imports, palette: palette) { tour.showsGuide = true }
        }
        .dashboardWindows(store: world.dashboard, palette: palette, shown: $tabs.place, every: tabs.everyPlace)
        // A page's "choose categories": the made-up store's, in its Settings.
        .onChange(of: tabs.places.any(\.choosesCategories)) { _, asked in
            guard asked else { return }
            tabs.places.changeEach { $0.choosesCategories = false }
            openCategories()
        }
        .readsWindows(tabs.windows)
        .environment(\.dashboardCover, tabs)
    }

    /// The made-up store's categories: in the tour's Settings, as the tour has them.
    private func openCategories() {
        tour.openSettings()
        tour.setCategoriesShown(true)
    }
}
