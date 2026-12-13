import SwiftUI

struct RecentlyViewedPage: View {
    let hunt: Int?
    let store: ArestemisStore
    @Bindable var navigation: AppNavigation

    var body: some View {
        List {
            Text(RecentlyViewedWords.line())
                .font(AppFont.text(13)).foregroundStyle(Ink.muted).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4).padding(.bottom, 6)
                .plainRow()
            content
        }
        .listingsList()
        .refreshable { await store.loadRecent(hunt: hunt) }
        .provinceWall()
        .navigationTitle(RecentlyViewedWords.title())
        .navigationBarTitleDisplayMode(.inline)
        // Loaded with New or the search's listings; asked here when it was not, never in a loop after a failure.
        .task(id: store.recentList(hunt: hunt).loaded) {
            let list = store.recentList(hunt: hunt)
            if !list.loaded && list.error == nil { await store.loadRecent(hunt: hunt) }
        }
    }

    @ViewBuilder private var content: some View {
        let list = store.recentList(hunt: hunt)
        let matches = store.recentMatches(hunt: hunt)
        if matches.isEmpty {
            Group {
                if !list.loaded && list.error == nil {
                    CalmMessage(text: String(localized: "Loading listings…"), loading: true)
                } else if let error = list.error {
                    CalmMessage(text: error, action: (String(localized: "Try again"), {
                        Task { await store.loadRecent(hunt: hunt) }
                    }))
                } else {
                    CalmMessage(text: RecentlyViewedWords.empty())
                }
            }
            .padding(.top, 20)
            .plainRow()
        } else {
            // Over every search, each row names its search (unless the account has one).
            let names = hunt == nil && store.hunts.count > 1
            ForEach(matches) { match in
                ListingRow(match: match, store: store, hunt: names ? text(of: match) : nil) {
                    navigation.listingsPath.append(.match(match.id))
                }
            }
        }
    }

    private func text(of match: Match) -> HuntText? {
        store.card(match.huntID).map { HuntText($0, sites: store.siteNames) }
    }
}
