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
        // No row with money.
        let nothing = [Row(name: "Groceries", cents: 0, color: nil)]
        for rows in [overlapping, negative, nothing, []] {
            let bar = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 60_000, rows: rows,
                                             withCents: false, language: .english))
            #expect(bar.segments == [IncomeBar.Segment(part: .whole, cents: 60_000, fraction: 0.6, rank: nil, color: nil)])
            #expect(bar.empty == 0.4 && bar.caption == .left(spent: "60%", left: "€400"))
        }
    }

    @Test func moneyInNoRowJoinsTheRest() throws {
        // €600 counted, €400 of it in a row: the €200 in none is the rest.
        let bar = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 60_000,
                                         rows: [Row(name: "Groceries", cents: 40_000, color: "#26E07A")],
                                         withCents: false, language: .english))
        #expect(bar.segments == [
            IncomeBar.Segment(part: .category("Groceries"), cents: 40_000, fraction: 0.4, rank: 0, color: "#26E07A"),
            IncomeBar.Segment(part: .rest, cents: 20_000, fraction: 0.2, rank: nil, color: nil),
        ])
    }

    @Test func rowsRoundedToTheCentStillSplitTheBar() {
        // €1,000.00 counted; three rows rounded to the cent on their own add up to €1,000.01. Three rows and the total
        // can be off by half a cent each: up to two cents over is rounding. The cent comes off the smallest piece.
        let over = [Row(name: "Rent", cents: 33_334, color: nil), Row(name: "Groceries", cents: 33_333, color: nil),
                    Row(name: "Hobbies", cents: 33_334, color: nil)]
        let split = IncomeBar.segments(over, whole: 100_000, scale: 200_000)
        #expect(split.map(\.part) == [.category("Rent"), .category("Hobbies"), .category("Groceries")])
        #expect(split.map(\.cents) == [33_334, 33_334, 33_332] && split.map(\.rank) == [0, 1, 2])
        // Two cents over: still rounding, the smallest piece two cents less.
        let twoOver = [33_334, 33_334, 33_334].map { Row(name: "R\($0)", cents: $0, color: nil) }
        #expect(IncomeBar.segments(twoOver, whole: 100_000, scale: 200_000).map(\.cents) == [33_334, 33_334, 33_332])
        // Three cents over: more than rounding, one plain piece.
        let threeOver = [Row(name: "A", cents: 33_335, color: nil), Row(name: "B", cents: 33_334, color: nil),
                         Row(name: "C", cents: 33_334, color: nil)]
        #expect(IncomeBar.segments(threeOver, whole: 100_000, scale: 200_000).map(\.part) == [.whole])
        // A cent short: the cent is the rest.
        let short = [Row(name: "A", cents: 33_333, color: nil), Row(name: "B", cents: 33_333, color: nil),
                     Row(name: "C", cents: 33_333, color: nil)]
        let withRest = IncomeBar.segments(short, whole: 100_000, scale: 200_000)
        #expect(withRest.last == IncomeBar.Segment(part: .rest, cents: 1, fraction: 1.0 / 200_000, rank: nil, color: nil))
        #expect(withRest.reduce(0) { $0 + $1.cents } == 100_000)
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

    // MARK: the pieces at each ratio to the income

    /// Groceries €300, Rent €200, Hobbies €100: €600 spent.
    private static let three = [Row(name: "Groceries", cents: 30_000, color: nil), Row(name: "Rent", cents: 20_000, color: nil),
                                Row(name: "Hobbies", cents: 10_000, color: nil)]

    @Test func underTheIncomeThePiecesAndWhatIsLeftShareTheBar() throws {
        // €1,000 in, €600 out: each piece its share of the income, €400 left. 106 wide with 2 between four parts: 100.
        let bar = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 60_000, rows: Self.three,
                                         withCents: false, language: .english))
        #expect(close(bar.segments.map(\.fraction), [0.3, 0.2, 0.1]) && bar.empty == 0.4 && bar.incomeMark == nil)
        let layout = bar.layout(in: 106, gap: 2)
        #expect(close(layout.segments, [30, 20, 10]) && abs(layout.empty - 40) < 1e-9 && layout.incomeEnd == nil)
    }

    @Test func atTheIncomeThePiecesFillTheBar() throws {
        // €600 in, €600 out: 64 wide with 2 between three pieces: 60, split 30, 20, 10; nothing left, no mark.
        let bar = try #require(IncomeBar(side: .expenses, income: 60_000, expenses: 60_000, rows: Self.three,
                                         withCents: false, language: .english))
        #expect(close(bar.segments.map(\.fraction), [0.5, 1.0 / 3, 1.0 / 6]) && bar.empty == 0)
        let layout = bar.layout(in: 64, gap: 2)
        #expect(close(layout.segments, [30, 20, 10]) && layout.empty == 0 && layout.incomeEnd == nil)
    }

    @Test func overTheIncomeEveryPieceShowsAndAMarkWhereTheIncomeEnds() throws {
        // €400 in, €600 out: the bar is the €600, split into all three. The income ends €100 into Rent's €200 (after
        // Groceries' €300): in 64 wide, Groceries 30, a gap of 2, then half of Rent's 20: 42.
        let bar = try #require(IncomeBar(side: .expenses, income: 40_000, expenses: 60_000, rows: Self.three,
                                         withCents: false, language: .english))
        #expect(bar.segments.map(\.part) == [.category("Groceries"), .category("Rent"), .category("Hobbies")])
        #expect(close(bar.segments.map(\.fraction), [0.5, 1.0 / 3, 1.0 / 6]) && bar.empty == 0)
        #expect(bar.incomeMark == 40_000 && bar.caption == .over(spent: "150%", over: "€200"))
        let layout = bar.layout(in: 64, gap: 2)
        #expect(close(layout.segments, [30, 20, 10]) && layout.empty == 0)
        #expect(abs(try #require(layout.incomeEnd) - 42) < 1e-9)
    }

    @Test func aShareTooSmallToSeeIsNotDrawnAndASmallOneKeepsItsWidth() throws {
        // €1,000 in: Salary €999.88, Interest €0.12. In 302 wide Interest would be 300 × 0.00012 = 0.036: it is not
        // drawn and takes no gap, so Salary has all 302 at its own share.
        let income = try #require(IncomeBar(side: .income, income: 100_000, expenses: 0,
                                            rows: [Row(name: "Salary", cents: 99_988, color: nil),
                                                   Row(name: "Interest", cents: 12, color: nil)],
                                            withCents: false, language: .english))
        #expect(income.segments.map(\.cents) == [99_988, 12], "the piece is there, too narrow to draw")
        let tiny = income.layout(in: 302, gap: 2)
        #expect(close(tiny.segments, [302 * 0.99988, 0]) && tiny.empty == 0)
        // €980 and €20 of €1,000 spent: in 102 wide, 100 to share: 98 and 2, no least width for the small one.
        let spent = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 100_000,
                                           rows: [Row(name: "Rent", cents: 98_000, color: nil),
                                                  Row(name: "Bus", cents: 2_000, color: nil)],
                                           withCents: false, language: .english))
        #expect(close(spent.layout(in: 102, gap: 2).segments, [98, 2]))
    }

    @Test func thePiecesFillTheBarWithTheirGaps() throws {
        let bar = try #require(IncomeBar(side: .expenses, income: 260_000, expenses: 169_000, rows: Self.spending,
                                         withCents: false, language: .english))
        let layout = bar.layout(in: 362, gap: 2)
        #expect(layout.segments.count == 5 && layout.segments.allSatisfy { $0 > 0 })
        #expect(abs(layout.segments.reduce(0, +) + layout.empty + 2 * 5 - 362) < 1e-9, "five gaps between six parts")
        #expect(abs(layout.empty - 352 * 0.35) < 1e-9, "the part left as wide as its share")
        // A full bar has no empty part and one gap fewer; the income (€1,000 of €1,123) ends inside Rent's €1,000.
        let full = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 112_300,
                                          rows: [Row(name: "Rent", cents: 100_000, color: nil),
                                                 Row(name: "Groceries", cents: 12_300, color: nil)],
                                          withCents: false, language: .english))
        let fullLayout = full.layout(in: 100, gap: 2)
        #expect(fullLayout.empty == 0 && abs(fullLayout.segments.reduce(0, +) - 98) < 1e-9)
        #expect(abs(try #require(fullLayout.incomeEnd) - 98 * 100_000 / 112_300) < 1e-9)
        // Nothing spent: the whole bar is the part left.
        let none = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 0, rows: [], withCents: false))
        let noneLayout = none.layout(in: 100, gap: 2)
        #expect(noneLayout.segments.isEmpty && noneLayout.empty == 100)
    }

    private func close(_ widths: [Double], _ expected: [Double]) -> Bool {
        widths.count == expected.count && zip(widths, expected).allSatisfy { abs($0 - $1) < 1e-9 }
    }
}
