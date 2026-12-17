import Foundation
import Testing
@testable import Aresium

/// The month page's bar (`IncomeBar`): a side's money against the month's income, from the counted totals in cents; the
/// four largest categories and the rest; the empty part that is left; the words under it; and the pieces' widths.
struct IncomeBarTests {
    private typealias Row = IncomeBar.Row

    /// €2,600 in, €1,690 out over seven categories: Gifts and two at €100 after Rent and Groceries.
    private static let spending = [
        Row(name: "Rent", cents: 78_000, color: "#5B8DEF"), Row(name: "Groceries", cents: 42_200, color: "#26E07A"),
        Row(name: "Cash", cents: 10_000, color: "#F5A623"), Row(name: "Hobbies", cents: 8_800, color: "#B36BFF"),
        Row(name: "Gifts", cents: 15_000, color: "#FF5D73"), Row(name: "Books", cents: 10_000, color: "#4FC3F7"),
        Row(name: "Bus", cents: 5_000, color: nil),
    ]

    // MARK: the expenses side

    @Test func expensesFillTheIncomeWithTheFourLargestThenTheRest() throws {
        let bar = try #require(IncomeBar(side: .expenses, income: 260_000, expenses: 169_000, rows: Self.spending,
                                         withCents: false, language: .english))
        // Largest first; Cash and Books are equal and keep the dashboard's order.
        #expect(bar.segments.map(\.part) == [.category("Rent"), .category("Groceries"), .category("Gifts"),
                                             .category("Cash"), .rest])
        #expect(bar.segments.map(\.cents) == [78_000, 42_200, 15_000, 10_000, 23_800])
        #expect(bar.segments.map(\.rank) == [0, 1, 2, 3, nil])
        #expect(bar.segments.map(\.color) == ["#5B8DEF", "#26E07A", "#FF5D73", "#F5A623", nil])
        // Each piece is its part of the income; what is left stays empty.
        #expect(bar.segments.map(\.fraction) == [78_000, 42_200, 15_000, 10_000, 23_800].map { Double($0) / 260_000 })
        #expect(bar.empty == 0.35)
        #expect(abs(bar.segments.map(\.fraction).reduce(0, +) + bar.empty - 1) < 1e-12)
        #expect(bar.caption == .left(spent: "65%", left: "€910"))
    }

    @Test func spentMoreThanCameInFillsTheBarAndSaysHowMuchMore() throws {
        let bar = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 112_300,
                                         rows: [Row(name: "Rent", cents: 100_000, color: nil),
                                                Row(name: "Groceries", cents: 12_300, color: nil)],
                                         withCents: false, language: .english))
        #expect(bar.empty == 0, "no part is left")
        #expect(bar.segments.map(\.fraction) == [100_000.0 / 112_300, 12_300.0 / 112_300], "the bar is the spending")
        #expect(bar.caption == .over(spent: "112%", over: "€123"))
        let german = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 112_300, rows: [],
                                            withCents: false, language: .german))
        #expect(german.caption == .over(spent: "112\u{a0}%", over: "123\u{a0}€"))
    }

    @Test func spendingAsMuchAsCameInLeavesNothing() throws {
        let bar = try #require(IncomeBar(side: .expenses, income: 50_000, expenses: 50_000,
                                         rows: [Row(name: "Rent", cents: 50_000, color: nil)], withCents: false,
                                         language: .english))
        #expect(bar.empty == 0 && bar.segments.map(\.fraction) == [1])
        #expect(bar.caption == .left(spent: "100%", left: "€0"))
    }

    @Test func aMonthWithoutIncomeIsTheExpensesAlone() throws {
        let rows = [Row(name: "Rent", cents: 30_000, color: nil), Row(name: "Groceries", cents: 20_000, color: nil)]
        for income in [0, -5_000] {
            let bar = try #require(IncomeBar(side: .expenses, income: income, expenses: 50_000, rows: rows,
                                             withCents: false, language: .english))
            #expect(bar.segments.map(\.fraction) == [0.6, 0.4] && bar.empty == 0)
            #expect(bar.caption == .noIncome, "no part left and no share of an income")
        }
    }

    @Test func nothingSpentLeavesTheWholeIncome() throws {
        let bar = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 0, rows: [], withCents: false,
                                         language: .english))
        #expect(bar.segments.isEmpty && bar.empty == 1)
        #expect(bar.caption == .left(spent: "0%", left: "€1,000"))
    }

    @Test func nothingToMeasureHasNoBar() {
        #expect(IncomeBar(side: .expenses, income: 0, expenses: 0, rows: [], withCents: false) == nil)
        #expect(IncomeBar(side: .expenses, income: 0, expenses: -500, rows: [], withCents: false) == nil)
        #expect(IncomeBar(side: .income, income: 0, expenses: 500, rows: [], withCents: false) == nil)
        #expect(IncomeBar(side: .income, income: -100, expenses: 0, rows: [], withCents: false) == nil)
    }

    // MARK: the income side

    @Test func theIncomeSideIsItsSourcesWithNoPartLeft() throws {
        let bar = try #require(IncomeBar(side: .income, income: 250_000, expenses: 400_000,
                                         rows: [Row(name: "Salary", cents: 200_000, color: "#26E07A"),
                                                Row(name: "Gifts", cents: 50_000, color: nil)],
                                         withCents: false, language: .english))
        #expect(bar.segments.map(\.part) == [.category("Salary"), .category("Gifts")])
        #expect(bar.segments.map(\.fraction) == [0.8, 0.2], "measured against the income, whatever was spent")
        #expect(bar.empty == 0 && bar.caption == .none)
        #expect(IncomeBarWording.spoken(bar.caption) == nil, "no words under it")
    }

    // MARK: rows that do not split the total

    @Test func rowsThatDoNotAddUpToTheTotalStayOnePiece() throws {
        // A payment in two categories: the rows add up to more than the counted total.
        let overlapping = [Row(name: "Groceries", cents: 50_000, color: nil), Row(name: "Hobbies", cents: 30_000, color: nil)]
        // A refund booked into a category: one row below zero.
        let negative = [Row(name: "Groceries", cents: 70_000, color: nil), Row(name: "Hobbies", cents: -10_000, color: nil)]
        // Fewer rows than the total holds.
        let short = [Row(name: "Groceries", cents: 40_000, color: nil)]
        for rows in [overlapping, negative, short] {
            let bar = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 60_000, rows: rows,
                                             withCents: false, language: .english))
            #expect(bar.segments == [IncomeBar.Segment(part: .whole, cents: 60_000, fraction: 0.6, rank: nil, color: nil)])
            #expect(bar.empty == 0.4 && bar.caption == .left(spent: "60%", left: "€400"))
        }
    }

    @Test func fourOrFewerCategoriesHaveNoRest() throws {
        let rows = Array(Self.spending.prefix(4))
        let total = rows.reduce(0) { $0 + $1.cents }
        let bar = try #require(IncomeBar(side: .expenses, income: 300_000, expenses: total, rows: rows,
                                         withCents: false, language: .english))
        #expect(bar.segments.count == 4 && !bar.segments.contains { $0.part == .rest })
        // A category at €0 gets no piece.
        let withZero = rows + [Row(name: "Bus", cents: 0, color: nil)]
        #expect(IncomeBar.segments(withZero, whole: total, scale: 300_000).count == 4)
    }

    // MARK: the share of the income

    @Test func aShareBelowHalfAPercentSaysLessThanOne() throws {
        func spent(_ cents: Int, _ language: AppLanguage = .english) throws -> String {
            let bar = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: cents, rows: [],
                                             withCents: false, language: language))
            guard case let .left(spent, _) = bar.caption else { Issue.record("\(bar.caption)"); return "" }
            return spent
        }
        #expect(try spent(400) == "<1%")
        #expect(try spent(499) == "<1%")
        #expect(try spent(500) == "1%", "half a percent rounds up")
        #expect(try spent(1) == "<1%", "any spending is more than 0 %")
        #expect(try spent(64_500) == "65%")
        #expect(try spent(400, .german) == "<1\u{a0}%")
    }

    /// The words come from the amount as it shows: in whole euros a shortfall below half a euro reads €0, so it is
    /// nothing left, never "€0 more than came in"; from half a euro on it is €1 more.
    @Test func aDifferenceThatRoundsToNothingIsNothingLeft() throws {
        func caption(_ expenses: Int, withCents: Bool = false) throws -> IncomeBar.Caption {
            try #require(IncomeBar(side: .expenses, income: 100_000, expenses: expenses, rows: [], withCents: withCents,
                                   language: .english)).caption
        }
        #expect(try caption(100_001) == .left(spent: "100%", left: "€0"))
        #expect(try caption(100_049) == .left(spent: "100%", left: "€0"))
        #expect(try caption(100_050) == .over(spent: "100%", over: "€1"))
        #expect(try caption(100_001, withCents: true) == .over(spent: "100%", over: "€0.01"), "cents show the cent")
        #expect(try caption(99_951) == .left(spent: "100%", left: "€0"))
    }

    @Test func amountsKeepTheirCentsWhereTheStatementShowsCents() throws {
        let cents = try #require(IncomeBar(side: .expenses, income: 100_050, expenses: 50_000, rows: [], withCents: true,
                                           language: .english))
        #expect(cents.caption == .left(spent: "50%", left: "€500.50"))
        let over = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 100_001, rows: [], withCents: true,
                                          language: .german))
        #expect(over.caption == .over(spent: "100\u{a0}%", over: "0,01\u{a0}€"))
    }

    @Test func hugeAmountsNeverTrap() throws {
        let bar = try #require(IncomeBar(side: .expenses, income: .max, expenses: .max,
                                         rows: [Row(name: "Rent", cents: .max, color: nil),
                                                Row(name: "Groceries", cents: .max, color: nil)],
                                         withCents: false, language: .english))
        #expect(bar.segments.map(\.part) == [.whole] && bar.empty == 0)
        let small = try #require(IncomeBar(side: .expenses, income: .max, expenses: 1, rows: [], withCents: false,
                                           language: .english))
        #expect(small.caption != .noIncome)
    }

    // MARK: the words

    @Test func theWordsInBothLanguages() {
        #expect(IncomeBarWording.spent("65%", language: .english) == "65% of your income spent")
        #expect(IncomeBarWording.left("€897", language: .english) == "€897 left")
        #expect(IncomeBarWording.over("€123", language: .english) == "€123 more than came in")
        #expect(IncomeBarWording.noIncome(language: .english) == "No income this month")
        #expect(IncomeBarWording.spent("65\u{a0}%", language: .german) == "65\u{a0}% deiner Einnahmen ausgegeben")
        #expect(IncomeBarWording.left("897\u{a0}€", language: .german) == "897\u{a0}€ übrig")
        #expect(IncomeBarWording.over("123\u{a0}€", language: .german) == "123\u{a0}€ mehr ausgegeben")
        #expect(IncomeBarWording.noIncome(language: .german) == "Keine Einnahmen in diesem Monat")
        #expect(IncomeBarWording.spoken(.left(spent: "65%", left: "€897"), language: .english)
                    == "65% of your income spent, €897 left")
        #expect(IncomeBarWording.spoken(.over(spent: "112%", over: "€123"), language: .english)
                    == "112% of your income spent, €123 more than came in")
        #expect(IncomeBarWording.spoken(.noIncome, language: .english) == "No income this month")
    }

    // MARK: the widths

    @Test func thePiecesFillTheBarWithTheirGaps() throws {
        let bar = try #require(IncomeBar(side: .expenses, income: 260_000, expenses: 169_000, rows: Self.spending,
                                         withCents: false, language: .english))
        let widths = bar.widths(in: 362, gap: 2, least: 3)
        #expect(widths.segments.count == 5)
        #expect(abs(widths.segments.reduce(0, +) + widths.empty + 2 * 5 - 362) < 1e-9, "five gaps between six parts")
        #expect(widths.segments.allSatisfy { $0 >= 3 })
        #expect(abs(widths.empty - 352 * 0.35) < 1e-9, "the part left as wide as its share")
        // A full bar has no empty part and one gap fewer.
        let full = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 112_300,
                                          rows: [Row(name: "Rent", cents: 100_000, color: nil),
                                                 Row(name: "Groceries", cents: 12_300, color: nil)],
                                          withCents: false, language: .english))
        let fullWidths = full.widths(in: 100, gap: 2, least: 3)
        #expect(fullWidths.empty == 0 && abs(fullWidths.segments.reduce(0, +) - 98) < 1e-9)
        // Nothing spent: the whole bar is the part left.
        let none = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 0, rows: [], withCents: false))
        let noneWidths = none.widths(in: 100, gap: 2, least: 3)
        #expect(noneWidths.segments.isEmpty && noneWidths.empty == 100)
    }

    @Test func aSmallPieceStillShows() {
        #expect(close(IncomeBar.fit([0.98, 0.01, 0.01], into: 100, least: 3), [94, 3, 3]))
        #expect(close(IncomeBar.fit([0.5, 0.5], into: 100, least: 3), [50, 50]))
        #expect(close(IncomeBar.fit([0.9, 0.1], into: 5, least: 3), [4.5, 0.5]), "too narrow for the least: in proportion")
        #expect(IncomeBar.fit([0, 0], into: 100, least: 3) == [0, 0])
        #expect(IncomeBar.fit([1], into: 0, least: 3) == [0])
    }

    private func close(_ widths: [Double], _ expected: [Double]) -> Bool {
        widths.count == expected.count && zip(widths, expected).allSatisfy { abs($0 - $1) < 1e-9 }
    }
}
