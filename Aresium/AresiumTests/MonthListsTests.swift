import Foundation
import Testing
@testable import Aresium

@MainActor
struct MonthPaymentsTests {
    private func store() async throws -> DashboardStore {
        let foreign = LedgerPayment(id: "usd", account: NumbersTest.account, source: "bank", externalId: "fictional-usd",
                                    bookingDate: "2025-09-07", amount: "-15.00", currency: "USD",
                                    text: "Fictional purchase", counterparty: "Fiktiv Diner", category: "other",
                                    categorySource: .manual, extraCategories: [], sequence: 0)
        let (phone, store) = try await NumbersTest.store([
            NumbersTest.payment("atm", "2025-09-01", "-100.00", category: "cash", name: "Fiktiv Automat"),
            NumbersTest.payment("pay", "2025-09-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("shop", "2025-09-02", "-20.00", category: "groceries", name: "Fiktiv Markt",
                                extra: ["hobbies"]),
            NumbersTest.payment("other", "2025-09-05", "-30.00", category: "other", name: "Fiktiv Laden"),
            foreign,
            NumbersTest.payment("oct", "2025-10-02", "-40.00", category: "groceries", name: "Fiktiv Markt"),
        ], chosen: ["other", "groceries", "hobbies", "salary", "cash"])
        // A cash receipt paid from the withdrawal: covered by it, as the day page shows it.
        _ = try await phone.saveReceipt(ReceiptDraft(date: "2025-09-03", shop: "Fiktiv Kiosk", total: 12, currency: "EUR",
                                                     method: .cash, category: "groceries", categorySource: .manual,
                                                     rows: [], from: "text"))
        await store.reloadAfterTransactionChange(language: .english)
        return store
    }

    @Test func exactlyTheDayPagesRowsAndMarksNewestDayFirst() async throws {
        let store = try await store()
        let month = store.monthPayments("2025-09")
        #expect(month.days.map(\.date) == ["2025-09-05", "2025-09-03", "2025-09-02", "2025-09-01"],
                "newest first; the day with only dollars has nothing a day's page lists")
        for listed in month.days {
            let page = store.day(listed.date)
            for side in DashboardSide.allCases {
                #expect(listed[side].rows.map(\.id) == page[side].rows.map(\.id))
                #expect(listed[side].rows.map(\.row.tagged) == page[side].rows.map(\.row.tagged))
                #expect(listed[side].rows.map(\.category.name) == page[side].rows.map(\.category.name))
                #expect(listed[side].total == page[side].total)
            }
        }
        let second = try #require(month.days.first { $0.date == "2025-09-02" })
        // The payment with an extra category: once on the day, in its own category, untagged.
        #expect(second.expenses.rows.map(\.id) == ["shop"] && second.expenses.rows.first?.row.tagged == false)
        let first = try #require(month.days.first { $0.date == "2025-09-01" })
        #expect(first.income.rows.map(\.id) == ["pay"] && first.expenses.rows.map(\.id).contains("atm"))
        #expect(!month.days.flatMap { $0.expenses.rows + $0.income.rows }.contains { $0.id == "usd" },
                "not in euros: on no side, as on the day's page")
        let receipt = try #require(month.days.first { $0.date == "2025-09-03" })
        #expect(receipt.expenses.rows.first?.transaction.receiptId != nil)
    }

    /// The link to a month counts the payments its page lists, each once: in a month with both sides, and with a
    /// payment listed on both sides of its day.
    @Test func theCountHasEachListedPaymentOnce() async throws {
        let store = try await store()
        let month = store.monthPayments("2025-09")
        let expenses = Set(month.days.flatMap { $0.expenses.rows.map(\.id) })
        let income = Set(month.days.flatMap { $0.income.rows.map(\.id) })
        #expect(income.contains("pay") && expenses.isSuperset(of: ["atm", "shop", "other"]), "a month with both sides")
        #expect(expenses.isDisjoint(with: income))
        #expect(month.count == expenses.count + income.count)

        // The same payment on both sides of its day is one payment.
        var dashboard = try #require(store.dashboard)
        let salary = try #require(dashboard.transactions.first { $0.id == "pay" }?.incomeBuckets.first)
        let index = try #require(dashboard.transactions.firstIndex { $0.id == "other" })
        // The engine never lists one payment on both sides; a copy with an income bucket added stands in for it.
        var both = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(dashboard.transactions[index]))
            as? [String: Any])
        both["incomeBuckets"] = [salary]
        dashboard.transactions[index] = try JSONDecoder().decode(Transaction.self,
                                                                 from: JSONSerialization.data(withJSONObject: both))
        let day = DayPayments(date: "2025-09-05", dashboard: dashboard)
        #expect(day.expenses.rows.map(\.id) == ["other"] && day.income.rows.map(\.id) == ["other"])
        let listed = MonthPayments(month: "2025-09", days: month.days.map { $0.date == day.date ? day : $0 })
        #expect(listed.count == month.count)
    }

    @Test func aMonthWithoutPaymentsIsEmpty() async throws {
        let store = try await store()
        #expect(store.monthPayments("2025-08").isEmpty)
        #expect(store.monthPayments("2025-10").days.map(\.date) == ["2025-10-02"])
    }
}
