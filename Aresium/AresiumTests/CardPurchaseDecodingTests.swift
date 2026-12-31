import Foundation
import Testing
@testable import Aresium

@MainActor
struct CardPurchaseDecodingTests {
    @Test(arguments: [false, true])
    func readsTheNewFieldsAndAnOlderDashboard(hasCardFields: Bool) throws {
        var row = CardPurchaseTestData.row("bill", amount: -10, name: "Card bill")
        let fields = [CardPurchase(payment: "shop", cents: 1000)]
        let candidate = PaypalCard(account: "current", purchases: 1, cents: 1000,
                                   bill: .init(payment: "bill", day: row.date, cents: 1000))
        var dashboard = CardPurchaseTestData.dashboard()
        if hasCardFields {
            row.counted = 0
            row.cardPurchases = fields
            dashboard.paypalCard = [candidate]
        }
        dashboard.transactions = [row]
        dashboard.accounts = try CardPurchaseTestData.accounts(cardAdjustment: hasCardFields ? -1000 : nil)
        let decoded = try Dashboard.decode(JSONEncoder().encode(dashboard))
        #expect(decoded.paypalCard == (hasCardFields ? [candidate] : nil))
        #expect(decoded.transactions.first?.cardPurchases == (hasCardFields ? fields : nil))
        #expect(decoded.transactions.first?.countedAmount == (hasCardFields ? 0 : -10))
        #expect(decoded.accounts?.months["2025-11"]?.paypalCardAdjustmentCents == (hasCardFields ? -1000 : nil))
    }

    @MainActor
    @Test
    func bundledEngineProjectsTheCandidateAndAdjustsOnlyWithAnAccount() async throws {
        let day = "2025-10-03", billDay = "2025-11-05"
        let purchase = SourcePayment(id: "shop", externalId: "shop-file", accountId: "paypal", date: day,
                                     amount: -10, currency: "EUR", description: "Lark Paper",
                                     raw: .object(["Type": .string("Express Checkout Payment"),
                                                   "Transaction ID": .string("shop-file")]), tags: [])
        let funding = SourcePayment(id: "funding", externalId: "funding-file", accountId: "paypal", date: day,
                                    amount: 10, currency: "EUR", description: "General Card Deposit",
                                    raw: .object(["Type": .string("General Card Deposit"), "Status": .string("Completed"),
                                                  "Reference Txn ID": .string("shop-file")]), tags: [])
        let bill = SourcePayment(id: "bill", externalId: "bill-file", accountId: "current", date: billDay,
                                 amount: -500, currency: "EUR", description: "Kreditkartenabrechnung", tags: [])
        let rows = [purchase, funding, bill]
        let ledger = EnginePhoneLedger(importSpans: [
            .init(accountId: "current", source: "bank", firstDay: day, lastDay: billDay, isIncluded: true),
            .init(accountId: "paypal", source: "paypal", firstDay: day, lastDay: day, isIncluded: true),
        ], excludedPaymentIds: [], transferContext: rows.map {
            SortingPayment(description: $0.description, source: $0.id == "bill" ? "bank" : "paypal",
                           account: $0.accountId ?? "", amount: $0.amount, currency: $0.currency,
                           date: $0.date, raw: $0.raw, externalId: $0.externalId, id: $0.id)
        }, accounts: [.init(id: "current", typedBalance: nil), .init(id: "paypal", typedBalance: nil)],
           balanceObservations: [], balanceBreaks: [])
        let categories = [SourceCategory(name: "Own transfers", icon: "arrow.left.arrow.right", color: "gray",
                                         excludeFromTotals: true, id: CategoryCatalog.ownTransfers)]
        let engine = try PhoneTest.engine()
        for account in [nil, "current"] {
            let input = DashboardSourceInput(transactions: rows, categories: categories, today: "2025-11-06",
                                             phoneLedger: ledger, homeCurrency: "EUR", cardPurchasesPaidFrom: account)
            let dashboard = try await engine.dashboard(input)
            #expect(dashboard.paypalCard == [.init(account: "current", purchases: 1, cents: 1000,
                                                   bill: .init(payment: "bill", day: billDay, cents: 50000))])
            let row = try #require(dashboard.transactions.first { $0.id == "bill" })
            #expect(row.amount == -500)
            #expect(row.countedAmount == (account == nil ? -500 : -490))
            #expect(row.cardPurchases == (account == nil ? nil : [.init(payment: "shop", cents: 1000)]))
            #expect(dashboard.byMonth["2025-10"]?.expense == 10)
            #expect(dashboard.byMonth["2025-11"]?.expense == (account == nil ? 500 : 490))
            #expect(dashboard.accounts?.error == nil)
            #expect(dashboard.accounts?.months["2025-11"]?.paypalCardAdjustmentCents == (account == nil ? nil : -1000))
        }
    }
}

enum CardPurchaseTestData {
    static func row(_ id: String, amount: Double, name: String, date: String = "2025-11-05") -> Transaction {
        Transaction(id: id, date: date, day: 5, month: String(date.prefix(7)), amount: amount,
                    categoryName: "Shopping", tags: [], place: name, city: "", categoriesIn: ["Shopping"], incomeBuckets: [])
    }

    static func dashboard() -> Dashboard {
        Dashboard(version: 2, months: [], categories: [], incomeBuckets: [], transactions: [],
                  overview: .init(expense: [], income: [], balance: []),
                  total: .init(expense: 0, income: 0, categories: [], incomeBuckets: []),
                  byMonth: [:], spend: [:], income: [:], pick: .init(spend: [], income: []))
    }

    static func accounts(cardAdjustment: Int?) throws -> AccountsProjection {
        var month: [String: Any] = [
            "asOf": "2025-11-05", "knownCount": 1, "accountCount": 1, "totalCents": 50000, "rows": [],
            "changeSinceStartCents": -1000, "bookedChangeCents": -1000, "resultCents": cardAdjustment == nil ? -1000 : 0,
            "savingsAndInvestingCents": 0, "ownTransfersCents": 0, "paybackAdjustmentCents": 0,
            "receiptAndCashEntriesCents": 0, "coveredCashCents": 0, "paypalFoldingTimingCents": 0,
            "savingsAndInvestingOutCents": 0, "savingsAndInvestingInCents": 0, "ownTransfersOutCents": 0,
            "ownTransfersInCents": 0, "notCountedGrossCents": 0,
        ]
        month["paypalCardAdjustmentCents"] = cardAdjustment
        let json = try JSONSerialization.data(withJSONObject: ["months": ["2025-11": month],
                                                               "latest": ["asOf": "2025-11-05", "knownCount": 1,
                                                                          "accountCount": 1, "totalCents": 50000, "rows": []]])
        return try JSONDecoder().decode(AccountsProjection.self, from: json)
    }
}
