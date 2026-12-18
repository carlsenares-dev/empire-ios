import Foundation
import Testing
@testable import Aresium

@MainActor
struct YearTotalTests {
    @Test func aYearOfHugeMonthsAddsUpWithoutOverflow() {
        let month = Int.max / 2 + 1   // two such months pass Int's range
        let cents = MonthRoot.yearCents([month, month, 3])
        #expect(cents == Int128(month) * 2 + 3)
        #expect(cents > Int128(Int.max))
        #expect(MonthRoot.yearCents([]) == 0)
        #expect(!Money.signedTotal(Double(cents) / 100, language: .english).isEmpty)
    }
}
