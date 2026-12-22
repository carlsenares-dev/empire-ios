import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.serialized)
struct HomeCurrencyEuroOutsideTests {
    @Test func euroImportsStillPublishTheSameTotalsAndReviewText() async throws {
        try await HomeProposal.$region.withValue(Locale.Region("JP")) {
            try await HomeCurrency.$screen.withValue(.init()) {
                let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
                let market = ("04.10.2025", "Orchard Market", "Produce", -3200)
                let first = ImportAttempt(file: PhoneTest.vrBank([
                    market, ("06.10.2025", "Orchard Workshop", "Payment", 9000)
                ], name: "first.csv"))
                let second = ImportAttempt(file: PhoneTest.vrBank([
                    market, ("08.10.2025", "Orchard Market", "Bread", -800)
                ], name: "second.csv"))
                let imported = try await phone.importFiles(attempts: [first, second])
                #expect(imported.map(\.added) == [2, 1] && imported.map(\.already) == [0, 1])
                let account = try #require(imported.first?.accountID)
                let payments = try await phone.ledger.payments()
                for payment in payments where payment.amountValue < 0 {
                    _ = try await phone.switchCategory(id: payment.id, to: "Groceries")
                }
                let publisher = WidgetSnapshotPublisher.temporary()
                let store = DashboardStore(phone: phone, widgetPublisher: publisher)
                await store.reload()
                let dashboard = try #require(store.dashboard)
                #expect(dashboard.homeCurrency == .euro && HomeCurrency.current == .euro)
                #expect(dashboard.total.expense == 40 && dashboard.total.income == 90)
                #expect(dashboard.total.categories.first { $0.name == "Groceries" }?.total == 40)
                #expect(publisher.store.load()?.expense == 40 && publisher.store.load()?.income == 90)

                let now = try #require(ReceiptDay.date("2025-11-02"))
                let reviews = MessagePlan.requests(
                    preferences: MessagePreferences(enabled: true, importReminder: false, interval: .fortnight),
                    history: MessageHistory(accountImports: [account: now]),
                    context: MessageContext(storeOpen: true, language: .english),
                    dashboard: dashboard, accountsByMonth: ["2025-10": [account]], now: now, calendar: ReceiptDay.calendar
                )
                #expect(reviews.map(\.body) == ["October: 40 € spent, 90 € in. Most on Groceries: 40 €."])

                let plan = try await phone.deletionPlan(first.id)
                #expect(plan.retainedIn.isEmpty)
                try await phone.deleteImport(first.id, plan: plan)
                #expect(store.dashboard?.total.expense == 40 && store.dashboard?.total.income == 0)
                #expect(publisher.store.load()?.expense == 40 && publisher.store.load()?.income == 0)
            }
        }
    }
}
