import Foundation
import Testing
@testable import Aresium

@MainActor
struct DayTotalTests {
    private func row(_ id: String, day: Int, amount: Double, key: String, transfer: Bool = false) -> TransactionRow {
        var transaction = Transaction(id: id, date: String(format: "2025-10-%02d", day), day: day, month: "2025-10", amount: amount,
                                      categoryName: transfer ? "Own transfers" : "Clothes", tags: [], place: "Shop " + key, city: "",
                                      categoriesIn: transfer ? [] : ["Clothes"], incomeBuckets: [])
        transaction.nameKey = key
        return TransactionRow(transaction: transaction, tagged: false)
    }

    @Test func aListWithoutSumsTotalsEachDayAndCountsNoTransfer() {
        let rows = [row("t1", day: 3, amount: -100, key: "t", transfer: true),
                    row("t2", day: 3, amount: -100, key: "t", transfer: true), row("s", day: 3, amount: -12.5, key: "s"),
                    row("u", day: 4, amount: 40, key: "u")]
        let list = PaymentList(rows: rows) { _ in false }
        #expect(list.dayTotals == ["2025-10-03": -12.5], "the 4th has one payment, whose row shows its amount")
    }

    @Test func aSummedListHasNoDayTotals() throws {
        let rows = [row("a1", day: 1, amount: -10, key: "a"), row("b", day: 1, amount: -5, key: "b"),
                    row("a2", day: 2, amount: -20, key: "a")]
        let list = PaymentList(rows: rows) { $0 == "a" }
        #expect(list.entries.map(\.id) == ["b", "sum:a"])
        #expect(list.dayTotals == nil, "the summed row spans two days, so no heading's total could match its rows")
        #expect(!list.headsDays, "no single day over a row of two days: each row carries its own day")
        #expect(PaymentList(rows: rows) { _ in false }.headsDays)
        #expect(try #require(list.summed("a")).total == -30)
        #expect(PaymentList(rows: rows) { _ in false }.dayTotals == ["2025-10-01": -15])
    }

    @Test func summedTransfersStillLeaveTheListWithoutTotals() {
        let rows = [row("t1", day: 3, amount: -100, key: "t", transfer: true),
                    row("t2", day: 3, amount: -100, key: "t", transfer: true), row("s", day: 3, amount: -12.5, key: "s")]
        #expect(PaymentList(rows: rows) { $0 == "t" }.dayTotals == nil)
    }

    @Test func aDayOfPaymentsThatCountNowhereHasNoTotalAndTheListNoFigure() {
        let rows = [row("t1", day: 16, amount: -200, key: "t", transfer: true),
                    row("t2", day: 16, amount: -50, key: "u", transfer: true)]
        let list = PaymentList(rows: rows) { _ in false }
        #expect(list.dayTotals == [:], "a zero over two payments that count on no side would read as a wrong sum")
        #expect(list.total == nil)
        let mixed = PaymentList(rows: rows + [row("s", day: 16, amount: -12.5, key: "s")]) { _ in false }
        #expect(mixed.dayTotals == ["2025-10-16": -12.5])
        #expect(mixed.total == nil, "one payment in the figure, whose row shows the same amount; the two others count nowhere")
        let two = PaymentList(rows: rows + [row("s", day: 16, amount: -12.5, key: "s"), row("v", day: 16, amount: -2.5, key: "v")]) { _ in false }
        #expect(two.total == ListTotal(amount: -15, payments: 2), "the caption counts the payments the figure adds up")
        #expect(ListTotal.notCounted(2, language: .english) == "2 payments, not counted")
        #expect(ListTotal.notCounted(2, language: .german) == "2 Buchungen, nicht gezählt")
    }
}
