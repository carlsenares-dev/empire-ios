import Foundation
import Testing
@testable import Aresium

@MainActor
struct NameHeaderTests {
    private func payment(_ place: String, transfer: Bool = false) -> Transaction {
        Transaction(id: "p", date: "2025-10-03", day: 3, month: "2025-10", amount: -12.5,
                    categoryName: transfer ? "Own transfers" : "Clothes", tags: [], place: place, city: "",
                    categoriesIn: transfer ? [] : ["Clothes"], incomeBuckets: [])
    }

    @Test func theHeaderNamesThePageAsItsRowsDo() {
        let raw = "Shop Kornblick//Sample City 1234"
        let header = PaymentNameRoute(key: "kornblick", title: raw).shownTitle(newest: payment(raw))
        #expect(header == MerchantNameRule.shown(raw, of: payment(raw)))
        #expect(header != raw)
    }

    @Test func aTransferAndANameWithoutPaymentsKeepTheTitle() {
        let route = PaymentNameRoute(key: "own", title: "Savings//Sample")
        #expect(route.shownTitle(newest: payment("Savings//Sample", transfer: true)) == "Savings//Sample")
        #expect(route.shownTitle(newest: nil) == "Savings//Sample")
    }
}
