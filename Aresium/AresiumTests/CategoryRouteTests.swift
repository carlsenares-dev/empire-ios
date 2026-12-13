import Foundation
import Testing
@testable import Aresium

@MainActor
struct CategoryRouteTests {
    @Test func currentOpensThisMonthsPaymentsAndOverviewTheMonths() {
        #expect(CategoryRoute.route(category: "Groceries", side: .expenses, current: true, currentMonth: "2025-10")
                == DashboardRoute(category: "Groceries", side: .expenses, month: "2025-10"))
        #expect(CategoryRoute.route(category: "Groceries", side: .expenses, current: false, currentMonth: "2025-10")
                == DashboardRoute(category: "Groceries", side: .expenses))
        // Before the dashboard has a month (still loading): the months, never an empty list.
        #expect(CategoryRoute.route(category: "Salary", side: .income, current: true, currentMonth: nil)
                == DashboardRoute(category: "Salary", side: .income))
    }

    @Test func theStoreRoutesWithItsCurrentMonthInBothModes() async throws {
        let server = DashboardStore(sample: try! Dashboard.sample())
        await server.reload()
        let route = server.route(category: "Groceries", side: .expenses, current: true)
        #expect(route.month == "2025-10")
        #expect(!server.transactions(category: route.category, month: route.month ?? "", side: .expenses).isEmpty)

        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        _ = try await phone.importFiles([PhoneTest.vrBank([("03.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -2000)])])
        let store = DashboardStore(phone: phone)
        await store.reload()
        let name = try #require(store.rows(side: .expenses, current: true).first?.category.name)
        let phoneRoute = store.route(category: name, side: .expenses, current: true)
        #expect(phoneRoute.month == "2025-10")
        #expect(store.transactions(category: name, month: "2025-10", side: .expenses).count == 1)
        #expect(store.route(category: name, side: .expenses, current: false).month == nil)
    }
}
