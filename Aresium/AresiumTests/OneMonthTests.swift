import Foundation
import Testing
@testable import Aresium

@MainActor
struct OneMonthTests {

    @Test func oneMonthOfPaymentsGivesEachGraphItsOnePoint() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let file = try PhoneTest.fixture("unknown-fiktivbank.csv")
        let first = try await phone.importFiles([file])
        try await phone.saveLayout(try #require(first.first?.readings.first?.layout))
        let added = try await phone.importConfirmed([file])
        #expect(added.first?.added ?? 0 > 0)

        let store = DashboardStore(phone: phone)
        await store.reload()
        let dashboard = try #require(store.dashboard)
        #expect(dashboard.months.map(\.key) == ["2025-02"])
        #expect(store.rangeLabel(current: false) == dashboard.months[0].title())
        #expect(!store.rangeLabel(current: false).contains("–"))

        let overview = store.startChart(side: .expenses, current: false)
        #expect(overview.count == 1 && overview.first?.value ?? 0 > 0)
        #expect(ChartAxis.singlePointDomain(overview) == -1...1)
        let category = try #require(store.rows(side: .expenses, current: false).first)
        let points = store.categoryChart(category.category.name, side: .expenses)
        #expect(points.count == 1 && ChartAxis.singlePointDomain(points) != nil)
    }
}
