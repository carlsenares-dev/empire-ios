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
                == day + " · Card payment")
        #expect(MonthPagesWording.datedLine("2026-12-14", listLine: "", language: .english) == day)
    }

    @Test func aListNamesEachDayOnceOverItsFirstRow() {
        let days = ["2026-12-14", "2026-12-14", "2026-12-12", "2026-12-01", "2026-12-01"]
        let headings = days.indices.map { PaymentDays.heading(at: $0, days: days) }
        #expect(headings == ["2026-12-14", nil, "2026-12-12", "2026-12-01", nil])
        #expect(PaymentDays.heading(at: 5, days: days) == nil)
        #expect(PaymentDays.heading(at: 0, days: []) == nil)
    }
}
