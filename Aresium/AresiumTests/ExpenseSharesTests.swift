import Foundation
import Testing
@testable import Aresium

@MainActor
struct ExpenseSharesTests {
    private func rows(_ totals: [(String, Double)]) -> [CategoryTotal] {
        totals.map { CategoryTotal(name: $0.0, total: $0.1) }
    }

    // MARK: the arithmetic

    @Test func aShareIsTheCategorysExactTotalOverTheMonthsExpenses() {
        let shares = ExpenseShares(rows([("Rent", 750), ("Groceries", 249.99), ("Fees", 0.01)]), total: 1_000)
        #expect(shares.shares.map(\.id) == ["Rent", "Groceries", "Fees"])
        #expect(shares.shares.map(\.fraction) == [0.75, 0.24999, 0.00001])
        #expect(!shares.addsAboveWhole)
        // Over the month's expenses, not over the rows: rows that add up to less keep their part of the whole.
        let some = ExpenseShares(rows([("Rent", 500)]), total: 1_000)
        #expect(some.shares.map(\.fraction) == [0.5] && !some.addsAboveWhole)
    }

    @Test func overlapAddsAboveOneHundredPercentAndSetsTheFlag() {
        // One payment of €20 in Groceries with Hobbies as an extra category: each row has it, the month once.
        let shares = ExpenseShares(rows([("Groceries", 20), ("Hobbies", 20)]), total: 20)
        #expect(shares.shares.map(\.fraction) == [1, 1] && shares.addsAboveWhole)
        #expect(shares.shares.map(\.label) == ["100%", "100%"])
        // A cent above the whole is above it; the whole itself is not.
        #expect(ExpenseShares(rows([("A", 10.01), ("B", 10)]), total: 20.00).addsAboveWhole)
        #expect(!ExpenseShares(rows([("A", 10), ("B", 10)]), total: 20.00).addsAboveWhole)
        #expect(!ExpenseShares(rows([("A", 0.1), ("B", 0.2)]), total: 0.3).addsAboveWhole, "no binary rest")
    }

    @Test func theIncomeSideIsOverTheMonthsIncome() async throws {
        // The bundled sample's October: four income rows of 3,200 + 3,200 + 25 + 10 against 3,235 of income.
        let store = DashboardStore(sample: try Dashboard.sample())
        await store.reload()
        let income = try #require(store.shares(side: .income, scope: .month("2025-10"), language: .english))
        let total = try #require(store.totals(.month("2025-10"))?.income)
        #expect(total == 3_235)
        #expect(income.shares.map(\.id) == store.rows(side: .income, scope: .month("2025-10")).map(\.category.name))
        let parts: [Double?] = [3_200.0 / 3_235, 3_200.0 / 3_235, 25.0 / 3_235, 10.0 / 3_235]
        #expect(income.shares.map(\.fraction) == parts)
        // 98.9 % → 99, 0.77 % → 1, 0.31 % → <1.
        #expect(income.shares.map(\.label) == ["99%", "99%", "1%", "<1%"])
        #expect(income.addsAboveWhole)
        let expenses = try #require(store.shares(side: .expenses, scope: .month("2025-10"), language: .english))
        let rows = store.rows(side: .expenses, scope: .month("2025-10"))
        let expected: [Double?] = rows.map { $0.total > 0 ? $0.total / 1_040 : nil }
        #expect(expenses.shares.map(\.fraction) == expected)
    }

    @Test func aPaymentInTwoCategoriesCountsOnceInTheMonthAndInEachShare() async throws {
        let (_, store) = try await NumbersTest.store([
            NumbersTest.payment("shop", "2025-09-02", "-20.00", category: "groceries", extra: ["hobbies"]),
            NumbersTest.payment("other", "2025-09-03", "-30.00", category: "other"),
        ])
        #expect(store.totals(.month("2025-09"))?.expense == 50)
        let shares = try #require(store.shares(side: .expenses, scope: .month("2025-09"), language: .english))
        let byName = Dictionary(uniqueKeysWithValues: shares.shares.map { ($0.id, $0) })
        #expect(byName["Groceries"]?.fraction == 0.4 && byName["Hobbies"]?.fraction == 0.4)
        #expect(byName["Other"]?.fraction == 0.6)
        #expect(shares.addsAboveWhole)
        #expect(store.shares(side: .expenses, scope: .overview) != nil)
        #expect(store.shares(side: .expenses, scope: .month("2020-01")) == nil, "no month, no shares")
    }

    // MARK: the labels

    @Test func labelsAreRoundedPerRowWithLessThanOneForUnderHalfAPercent() {
        let shares = ExpenseShares(rows([("A", 334.45), ("B", 335), ("C", 5), ("D", 4.99), ("E", 0.01)]), total: 1_000)
        // 33.445 % → 33, 33.5 % → 34 (half away from zero), 0.5 % → 1, 0.499 % → <1; rows need not add up to 100.
        #expect(shares.shares.map(\.label) == ["33%", "34%", "1%", "<1%", "<1%"])
        let german = ExpenseShares(rows([("A", 335), ("D", 4.99)]), total: 1_000, language: .german)
        #expect(german.shares.map(\.label) == ["34\u{a0}%", "<1\u{a0}%"])
    }

    @Test func noLabelForAZeroOrNegativeTotalOrAMonthWithoutExpenses() {
        let shares = ExpenseShares(rows([("A", 10), ("B", 0), ("C", -5)]), total: 10)
        #expect(shares.shares.map(\.label) == ["100%", nil, nil])
        #expect(shares.shares.map(\.fraction) == [1, nil, nil])
        let none = ExpenseShares(rows([("A", 10)]), total: 0)
        #expect(none.shares.map(\.label) == [nil] && none.shares.map(\.fraction) == [nil] && !none.addsAboveWhole)
        #expect(ExpenseShares(rows([("A", 10)]), total: -3).shares.first?.label == nil)
    }

    @Test func noShareTrapsOnAnyAmountTheEngineAccepts() {
        // €500,000,000,000,000: 200 times its cents is beyond Int, not beyond the shares' arithmetic.
        let huge = ExpenseShares(rows([("Rent", 500_000_000_000_000)]), total: 500_000_000_000_000, language: .english)
        #expect(huge.shares.map(\.label) == ["100%"] && huge.shares.map(\.fraction) == [1] && !huge.addsAboveWhole)
        let half = ExpenseShares(rows([("Rent", 250_000_000_000_000), ("Fees", 1)]), total: 500_000_000_000_000,
                                 language: .english)
        #expect(half.shares.map(\.label) == ["50%", "<1%"] && half.shares.first?.fraction == 0.5)
        let twice = ExpenseShares(rows([("A", 500_000_000_000_000), ("B", 500_000_000_000_000)]),
                                  total: 500_000_000_000_000, language: .english)
        #expect(twice.addsAboveWhole && twice.shares.map(\.label) == ["100%", "100%"])
        // Beyond Int's cents (about €92 quadrillion) an amount stops at the edge: still no trap.
        let beyond = ExpenseShares(rows([("A", 1e30), ("B", 1e30)]), total: 1e30, language: .english)
        #expect(beyond.shares.map(\.label) == ["100%", "100%"] && beyond.addsAboveWhole)
    }

    @Test func theOverlapNoteInEnglishAndGerman() {
        #expect(ExpenseShares.note(language: .english)
                == "A payment in more than one category counts in each, so the shares add up to more than 100%.")
        #expect(ExpenseShares.note(language: .german)
                == "Eine Buchung in mehreren Kategorien zählt in jeder, daher ergeben die Anteile mehr als 100\u{a0}%.")
    }
}
