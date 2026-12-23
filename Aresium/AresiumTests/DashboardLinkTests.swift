import Foundation
import Testing
@testable import Aresium

/// Where links and back lead from pages open in a tab (`DashboardPlace`).
@MainActor
struct DashboardLinkTests {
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

    /// A place with pages open, a month picked and a payment open.
    private func deep(in store: DashboardStore) -> DashboardPlace {
        var place = DashboardPlace()
        place.side = .income
        store.showCurrent(month: "2025-08")
        place.open(.monthCategories(month: "2025-09", side: .expenses))
        place.open(store.route(category: "Groceries", side: .expenses, scope: .month("2025-09")))
        place.payment = store.dashboard?.transactions.first
        return place
    }

    @Test func linksLeadToTheSamePagesFromEveryPlace() async throws {
        let store = try await store()

        var place = deep(in: store)
        place.follow(.start, in: store)
        #expect(place.path.isEmpty && place.current && place.side == .expenses)
        #expect(store.currentMonth?.key == "2025-10", "the newest month, as the widget shows it")

        place = deep(in: store)
        place.follow(.review("2025-09"), in: store)
        #expect(place.path.isEmpty && place.current && place.side == .expenses)
        #expect(store.currentMonth?.key == "2025-09", "the review's month")
        #expect(store.result(.current)?.value == -60)

        place = deep(in: store)
        place.follow(.category("Groceries"), in: store)
        #expect(place.path.map(\.category) == ["Groceries"] && place.path.map(\.month) == ["2025-10"])
        place.back()
        #expect(place.path.isEmpty && place.current, "back to the tab's root")

        place = deep(in: store)
        place.follow(.category("No such category"), in: store)
        #expect(place.path.isEmpty)
    }

    /// The same category's link again leads to the same page, but as a new arrival: the stack gives its page a new
    /// identity, so it opens on the link's month and not on a month chosen there before.
    @Test func aLinkToThePageOpenAlreadyIsANewArrival() async throws {
        let store = try await store()
        var place = DashboardPlace()
        place.follow(.category("Groceries"), in: store)
        let path = place.path, links = place.links
        #expect(path.map(\.month) == ["2025-10"])
        place.follow(.category("Groceries"), in: store)
        #expect(place.path == path && place.links == links + 1)
        place.follow(.importData, in: store)
        #expect(place.path == path && place.links == links + 1, "Import opens over the page, which stays")
    }

    /// Back from a page returns to the screen it was opened from, one by one.
    @Test func backReturnsToWhereAPageWasOpenedFrom() async throws {
        let store = try await store()
        var place = deep(in: store)
        #expect(place.path.count == 2)
        place.back()
        #expect(place.path == [.monthCategories(month: "2025-09", side: .expenses)])
        place.back()
        #expect(place.path.isEmpty && store.currentMonth?.key == "2025-08", "the month picked holds")
    }
}
