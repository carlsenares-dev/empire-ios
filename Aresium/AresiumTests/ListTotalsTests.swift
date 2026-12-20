import Foundation
import Testing
@testable import Aresium

@MainActor
struct ListTotalsTests {
    private func row(_ id: String, day: Int, amount: Double, transfer: Bool = false) -> TransactionRow {
        var transaction = Transaction(id: id, date: String(format: "2025-10-%02d", day), day: day, month: "2025-10", amount: amount,
                                      categoryName: transfer ? "Own transfers" : "Clothes", tags: [], place: "Shop " + id, city: "",
                                      categoriesIn: transfer ? [] : ["Clothes"], incomeBuckets: [])
        transaction.nameKey = id
        return TransactionRow(transaction: transaction, tagged: false)
    }

    private func result(_ key: String, count: Int, out: Double, in moneyIn: Double = 0,
                        notCounted: Bool = false) -> NameSearchResult {
        NameSearchResult(key: key, shownName: "Shop " + key, matchedName: nil, count: count, moneyOut: out, moneyIn: moneyIn,
                         newestDate: "2025-10-03", categoryName: "Clothes", notCounted: notCounted)
    }

    @Test func aListAddsUpItsPaymentsAsItsDayTotalsDo() {
        let list = PaymentList(rows: [row("a", day: 3, amount: -12.5), row("b", day: 4, amount: -20),
                                      row("c", day: 4, amount: 40), row("t", day: 5, amount: -100, transfer: true)]) { _ in false }
        let total = list.total
        #expect(total?.amount == 7.5, "money in less money out; the transfer between own accounts adds nothing")
        #expect(total?.payments == 3, "the transfer is not in the figure, so not in its count")
    }

    @Test func aCoveredRowAddsItsAdjustmentButIsNoPayment() {
        var adjustment = row("w:covered", day: 4, amount: 60).transaction
        adjustment.coveredBy = ["r1"]
        let covered = TransactionRow(transaction: adjustment, tagged: false)
        let list = PaymentList(rows: [row("a", day: 3, amount: -12.5), row("w", day: 4, amount: -100), covered]) { _ in false }
        #expect(list.total == ListTotal(amount: -52.5, payments: 2), "the adjustment is in the figure as its day counts it")
        #expect(ListTotal.payments(in: [row("a", day: 3, amount: -5), covered].map(\.transaction)) == 1)
    }

    @Test func eachPaymentCountsOnceAndOnlyWhenItsAmountIsInTheFigure() {
        let rows = [row("a", day: 3, amount: -12.5), row("a", day: 3, amount: -12.5), row("t", day: 5, amount: -100, transfer: true)]
        #expect(ListTotal.payments(in: rows.map(\.transaction)) == 1, "a payment listed on both sides counts once")
        #expect(ListTotal.over([row("a", day: 3, amount: -12.5), row("t", day: 5, amount: -100, transfer: true)].map(\.transaction)) == nil,
                "one payment in the figure: its row already shows it")
    }

    @Test func aListOfOnePaymentHasNoFigureOfItsOwn() {
        let list = PaymentList(rows: [row("a", day: 3, amount: -12.5)]) { _ in false }
        #expect(list.total == nil, "its row already shows the same amount")
        #expect(PaymentList(rows: []) { _ in false }.total == nil)
    }

    @Test func aSearchAddsUpTheCountedNamesFound() {
        let total = NameSearch.total([result("a", count: 3, out: 30), result("b", count: 2, out: 0, in: 50),
                                      result("t", count: 4, out: 400, notCounted: true)])
        #expect(total == ListTotal(amount: 20, payments: 5), "the name that counts on no side is left out")
    }

    @Test func aSearchWithOneCountedNameHasNoFigureOfItsOwn() {
        #expect(NameSearch.total([result("a", count: 3, out: 30)]) == nil, "its row shows the figure and the count")
        #expect(NameSearch.total([result("a", count: 3, out: 30), result("t", count: 1, out: 9, notCounted: true)]) == nil)
    }
}
