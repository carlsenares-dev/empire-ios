import Foundation
import Testing
@testable import Aresium

struct PaymentRowLookTests {
    @Test func theSpokenRowKeepsTheSignAndTheDay() {
        let spoken = PaymentRowSpeech.label(title: "Bakery", day: "Monday, 14 December 2026", line: "Card payment",
                                            marks: [], amount: "+12.50 €")
        #expect(spoken == "Bakery, Monday, 14 December 2026, Card payment, +12.50 €")
        let expense = PaymentRowSpeech.label(title: "Rent", day: "1 December", line: "", marks: ["Waiting"],
                                             amount: "−800.00 €")
        #expect(expense == "Rent, 1 December, Waiting, −800.00 €")
    }

    @MainActor @Test func aRowWithoutDayHeadingsStartsItsLineWithItsDay() {
        let day = MonthPagesWording.shortDay("2026-12-14", language: .english)
        #expect(day.contains("14") && day.contains("Dec") && !day.contains("2026"), "\(day)")
        #expect(MonthPagesWording.datedLine("2026-12-14", listLine: "Card payment", language: .english)
                == day + ", Card payment")
        #expect(MonthPagesWording.datedLine("2026-12-14", listLine: "", language: .english) == day)
    }

    @Test func aListNamesEachDayOnceOverItsFirstRow() {
        let days = ["2026-12-14", "2026-12-14", "2026-12-12", "2026-12-01", "2026-12-01"]
        let headings = days.indices.map { PaymentDays.heading(at: $0, days: days) }
        #expect(headings == ["2026-12-14", nil, "2026-12-12", "2026-12-01", nil])
        #expect(PaymentDays.heading(at: 5, days: days) == nil)
        #expect(PaymentDays.heading(at: 0, days: []) == nil)
    }

    @Test func aDayHeadingsTotalIsMoneyInLessMoneyOut() {
        let totals = PaymentDays.totals([(day: "2026-12-14", amount: -12.5), (day: "2026-12-14", amount: 40),
                                         (day: "2026-12-12", amount: -3)])
        #expect(totals == ["2026-12-14": 27.5], "the 12th has one payment, whose row already shows its amount")
        #expect(PaymentDays.shownTotal(-3, payments: 1) == nil)
        #expect(PaymentDays.shownTotal(-3, payments: 2) == -3)
        #expect(PaymentDays.totalText(-12.5, language: .english) == Money.transaction(-12.5, language: .english))
        #expect(PaymentDays.totalText(27.5, language: .german) == Money.transaction(27.5, language: .german))
        let zero = PaymentDays.totalText(0.004, language: .english)
        #expect(!zero.contains("+") && !zero.contains("−") && !zero.contains("-") && zero.contains("0"), "\(zero)")
    }

    @Test func aSearchResultShowsOneSignedFigure() {
        let result = NameSearchResult(key: "kornblick", shownName: "KORNBLICK SAGT DANKE 0412", matchedName: nil,
                                      count: 3, moneyOut: 36, moneyIn: 3, newestDate: "2025-10-02",
                                      categoryName: "Fictional groceries")
        #expect(SearchPage.figure(result, language: .english) == Money.transaction(-33, language: .english))
        let back = NameSearchResult(key: "refund", shownName: "Refund", matchedName: nil, count: 1, moneyOut: 0,
                                    moneyIn: 20, newestDate: "2025-10-02", categoryName: "Fictional groceries")
        #expect(SearchPage.figure(back, language: .german) == Money.transaction(20, language: .german))
    }

    @MainActor @Test func aRowsMarksExplainItsAmount() {
        var payment = Transaction(id: "p", date: "2026-11-02", day: 2, month: "2026-11", amount: -100,
                                  categoryName: "Fictional groceries", tags: [], place: "Kornblick", city: "",
                                  categoriesIn: ["Fictional groceries"], incomeBuckets: [])
        #expect(LookPaymentLabel.markSymbols(payment, tagged: false).isEmpty)
        #expect(LookPaymentLabel.markSymbols(payment, tagged: true) == ["tag"])
        payment.paidBack = 60
        #expect(LookPaymentLabel.markSymbols(payment, tagged: false) == ["arrow.uturn.backward"])
    }
}
