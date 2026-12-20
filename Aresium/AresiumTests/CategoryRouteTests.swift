import Foundation
import Testing
@testable import Aresium

@MainActor
struct CategoryRouteTests {
    @Test func currentOpensThisMonthsPaymentsAndOverviewTheMonths() {
        #expect(CategoryRoute.route(category: "Groceries", side: .expenses, current: true, currentMonth: "2025-10")
                == DashboardRoute(category: "Groceries", side: .expenses, month: "2025-10"))
        #expect(CategoryRoute.route(category: "Groceries", side: .expenses, current: false, currentMonth: "2025-10")
                == .categoryPage("Groceries", side: .expenses, month: nil, id: nil))
        // Before the dashboard has a month (still loading): the months, never an empty list.
        #expect(CategoryRoute.route(category: "Salary", side: .income, current: true, currentMonth: nil)
                == .categoryPage("Salary", side: .income, month: nil, id: nil))
    }

    @Test func aCategoryWithoutAMonthOpensItsPage() {
        let page = CategoryRoute.route(category: "Groceries", side: .expenses, current: false, currentMonth: nil)
        #expect(page.screenPage == .category && page.month == nil && !page.isCategoryList)
        // The bare route (a category and nothing else) lands on the same page.
        #expect(DashboardRoute(category: "Groceries", side: .expenses).screenPage == .category)
        #expect(DashboardRoute(category: "Salary", side: .income, categoryID: "salary").screenPage == .category)
        // Every other page keeps its own: a category's month, a name, the month's pages, no category at all.
        #expect(DashboardRoute(category: "Groceries", side: .expenses, month: "2025-10").screenPage == nil)
        #expect(DashboardRoute(name: PaymentNameRoute(key: "nimbo", title: "NIMBO")).screenPage == nil)
        #expect(DashboardRoute.allPayments(month: "2025-10").screenPage == .allPayments)
        #expect(DashboardRoute(category: "", side: .expenses).screenPage == nil)
        #expect(DashboardRoute.search.screenPage == nil && DashboardRoute.overview().screenPage == nil)
        #expect(DashboardRoute(category: "", side: .expenses, cash: true).screenPage == nil)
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
        let months = store.route(category: name, side: .expenses, current: false)
        #expect(months.month == nil && months.screenPage == .category && months.categoryID != nil)
    }

    @Test func aLinkFromOneMonthKeepsThatMonth() {
        let name = PaymentNameRoute(key: "nimbo", title: "NIMBO")
        #expect(NameLink.route(name, month: "2025-09", paymentsInMonth: 3) == DashboardRoute(name: name, month: "2025-09"))
        #expect(NameLink.route(name, month: "2025-09", paymentsInMonth: 1) == DashboardRoute(name: name),
                "one payment in the month: the link opens every month, not the same payment again")
        #expect(NameLink.route(name, month: nil, paymentsInMonth: 3) == DashboardRoute(name: name))
        #expect(CategoryRoute.route(category: "Groceries", side: .expenses, current: true, currentMonth: "2025-09")
            == DashboardRoute(category: "Groceries", side: .expenses, month: "2025-09"))
    }

    @Test func listsOfOneMonthGiveTheirMonthToTheirLinks() {
        let name = PaymentNameRoute(key: "nimbo", title: "NIMBO")
        #expect(DashboardRoute(category: "Groceries", side: .expenses, month: "2025-09").paymentsMonth == "2025-09")
        #expect(DashboardRoute.allPayments(month: "2025-09").paymentsMonth == "2025-09")
        #expect(DashboardRoute.dayPage("2025-09-14").paymentsMonth == "2025-09")
        #expect(DashboardRoute(name: name, month: "2025-09").paymentsMonth == nil)
        #expect(DashboardRoute(name: name).paymentsMonth == nil)
        #expect(DashboardRoute.search.paymentsMonth == nil)
        #expect(DashboardRoute(category: "", side: .expenses, fixedCosts: true).paymentsMonth == nil)
        #expect(DashboardRoute.categoryPage("Groceries", side: .expenses, month: "2025-09", id: nil).paymentsMonth == nil)
        #expect(DashboardRoute.monthCategories(month: "2025-09", side: .expenses).paymentsMonth == nil)
    }

    @Test func theLinksSayWhatTheyOpen() {
        #expect(NameWording.allFrom("NIMBO", month: "2025-12", thisYear: 2025, language: .english)
            == "All from NIMBO in December")
        #expect(NameWording.allFrom("NIMBO", month: "2025-12", thisYear: 2025, language: .german)
            == "Alle von NIMBO im Dezember")
        #expect(NameWording.allFrom("NIMBO", month: "2024-12", thisYear: 2025, language: .english)
            == "All from NIMBO in December 2024")
        #expect(NameWording.allFrom("NIMBO", month: nil, thisYear: 2025, language: .english) == "All from NIMBO")
        #expect(CategoryPage.allMonthsLink("Groceries", language: .english) == "Groceries in every month")
        #expect(CategoryPage.allMonthsLink("Lebensmittel", language: .german) == "Lebensmittel in allen Monaten")
    }
}
