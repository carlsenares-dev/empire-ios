import Foundation
import Testing
@testable import Aresium

/// A cash receipt whose cost was typed in another home currency, restored into a store that counts in euros.
@MainActor
struct ReceiptRestoredCostTests {
    private func restored() async throws -> (phone: PhoneBackend, receipt: LedgerReceipt) {
        let source = try await PhoneTest.backend(chosen: ["groceries"])
        try await source.ledger.addReceipt(LedgerReceipt(
            id: "francs", date: "2025-10-20", time: nil, shop: "Fictional Kiosk", total: "12.50", currency: "CHF", euroAmount: "11.20",
            method: .cash, category: "groceries", categorySource: .manual, rows: ["Fictional row"], from: "text", paymentID: nil,
            created: Date(timeIntervalSince1970: 1_000), homeAmountCurrency: "GBP"))
        let phone = try await PhoneTest.backend()
        try await phone.restore(try await source.export().encoded())
        return (phone, try #require(try await phone.receipt("francs")))
    }

    @Test func anotherShopKeepsTheAmountItsCurrencyAndTheTotals() async throws {
        let (phone, before) = try await restored()
        #expect(before.euroAmount == "11.20" && before.homeAmountCurrency == "GBP")
        let expense = try await phone.dashboard().total.expense
        #expect(expense == 0, "pounds are in no euro total")

        let check = ReceiptCheckModel(editing: before, phone: phone, language: .english)
        await check.load()
        check.shop = "Fictional Corner"
        #expect(try #require(await check.save()) == .updated)

        var expected = before
        expected.shop = "Fictional Corner"
        #expect(try await phone.receipt("francs") == expected)
        #expect(try await phone.dashboard().total.expense == expense)
    }
}
