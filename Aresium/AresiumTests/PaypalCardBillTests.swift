import Testing
@testable import Aresium

@MainActor @Suite(.ownHomeCurrency)
struct PaypalCardBillTests {
    @Test func aBillShowsBookedAndCountedAmountsAndItsShareOfEachPurchase() throws {
        var row = CardPurchaseTestData.row("bill", amount: -500, name: "Card statement")
        row.counted = -490
        row.cardPurchases = [.init(payment: "first", cents: 400), .init(payment: "second", cents: 600)]
        let first = CardPurchaseTestData.row("first", amount: -10, name: "Willow Press", date: "2025-10-04")
        let second = CardPurchaseTestData.row("second", amount: -6, name: "Wren Tea", date: "2025-10-05")
        var dashboard = CardPurchaseTestData.dashboard()
        dashboard.transactions = [row, first, second]
        let catalog = CategoryCatalog(defaults: [], builtIns: [], looks: [:],
                                      custom: CategoryLook(icon: "tag", color: "gray"))
        var detail = Self.detail(row)
        detail.applyDashboard(from: dashboard, catalog: catalog)
        let bill = try #require(detail.paypalCardBill)
        #expect(detail.amount == -500 && detail.countedAmount == -490 && detail.paidBack == nil)
        #expect(bill.countedAmount(language: .english) == "−€490.00")
        #expect(bill.bookedLine(language: .english) == "€500.00 booked, €10.00 already counted at PayPal")
        #expect(PaybackWording.rowAmount(row, language: .english) == "−490.00")
        #expect(PaybackWording.rowLine(row, name: { _ in nil }, language: .german) ==
                "500,00\u{a0}€ abgebucht, 10,00\u{a0}€ schon bei PayPal gezählt")
        #expect(bill.purchases.map(\.payment) == ["first", "second"])
        #expect(bill.purchases.map(\.place) == ["Willow Press", "Wren Tea"])
        #expect(bill.purchases.map(\.amount) == [-10, -6])
        #expect(bill.purchases.map(\.cents) == [400, 600])
        let now = try #require(ReceiptDay.date("2025-12-01"))
        // What it cost only where a part was taken off: of the 10 it is 4, of the 6 all.
        #expect(bill.purchaseLine(bill.purchases[0], now: now, language: .english) == "4\u{a0}Oct, purchase of €10.00")
        #expect(bill.purchaseLine(bill.purchases[1], now: now, language: .english) == "5\u{a0}Oct")
        #expect(bill.deductionAmount(bill.purchases[0], language: .german) == "4,00\u{a0}€")
        var purchase = Self.detail(first)
        purchase.applyDashboard(from: dashboard, catalog: catalog)
        #expect(purchase.paypalCardBill == nil && purchase.countedAmount == -10)

        row.counted = 0
        row.cardPurchases = [.init(payment: "first", cents: 50000)]
        dashboard.transactions = [row, first]
        detail.applyDashboard(from: dashboard, catalog: catalog)
        #expect(detail.paypalCardBill?.countedAmount(language: .english) == "€0.00")
        #expect(PaybackWording.countsNothing(row))
    }

    @Test func summedPaymentsNameBothAdjustmentsAndKeepTheCountedTotal() {
        var bill = CardPurchaseTestData.row("bill", amount: -500, name: "Card statement")
        bill.counted = -490
        bill.cardPurchases = [.init(payment: "first", cents: 1000)]
        var other = CardPurchaseTestData.row("other", amount: -25, name: "Card statement")
        other.counted = -20
        other.paidBack = 5
        let sum = SummedPayments(key: "card", rows: [bill, other].map { .init(transaction: $0, tagged: false) })
        #expect(sum.total == -510)
        #expect(SumWording.adjustments(sum, language: .english) == "€5.00 back, €10.00 already counted at PayPal")
        #expect(SumWording.spoken(sum, language: .english).contains("€10.00 already counted at PayPal"))
        #expect(PaybackWording.summedLine(original: 0, counted: 10, cardPurchaseCents: 1000, language: .german) ==
                "10,00\u{a0}€ schon bei PayPal gezählt")
    }

    @Test func reconciliationShowsItsOwnLineWithTheBookedDifference() throws {
        let projection = try CardPurchaseTestData.accounts(cardAdjustment: -1000)
        let english = try #require(AccountsPage(projection, names: [:], months: [], savings: "Savings",
                                                  ownTransfers: "Own transfers", language: .english)?.card("2025-11"))
        let card = try #require(english.lines.first { $0.title == "PayPal purchases by card" })
        #expect(card.amount == "−€10.00")
        #expect(english.onAccounts.amount == "−€10.00")
        #expect(!english.lines.contains { $0.detail?.contains("paid back") == true })
        let german = try #require(AccountsPage(projection, names: [:], months: [], savings: "Sparen",
                                                 ownTransfers: "Umbuchungen", language: .german)?.card("2025-11"))
        #expect(german.lines.contains { $0.title == "PayPal-Einkäufe mit Karte" && $0.amount == "−10,00\u{a0}€" })
    }

    private static func detail(_ row: Transaction) -> TransactionDetail {
        TransactionDetail(id: row.id, place: row.place, amount: row.amount, currency: "EUR", bookingDate: row.date,
                          valueDate: nil, balance: nil, category: row.categoryName, categoryColor: "gray",
                          tags: [], categorized: true, description: row.place, counterparty: nil, account: "Juniper",
                          iban: nil, source: "bank", externalId: row.id, raw: .null)
    }
}
