import Foundation
import Testing
@testable import Aresium

nonisolated extension MonthlyAverage {
    /// An average over every month from `first` to `last`, `without` those the engine left out between them.
    init(cents: Int, count: Int, first: String, last: String, without: Set<String> = []) {
        var months: [String] = [], key = first
        while key <= last {
            if !without.contains(key) { months.append(key) }
            let year = Int(key.prefix(4)) ?? 0, month = Int(key.suffix(2)) ?? 0
            key = month == 12 ? String(format: "%04d-01", year + 1) : String(format: "%04d-%02d", year, month + 1)
        }
        precondition(months.count == count, "\(first) to \(last) are \(months.count) months, not \(count)")
        self.init(cents: cents, count: count, first: first, last: last, months: months)
    }
}

/// A made-up store for the number types: payments restored with their categories, so each test sets exactly what
/// counts where. Phone mode, "today" 2025-10-30 unless a test moves it (October is then the running month).
@MainActor
enum NumbersTest {
    static let account = "fictional-numbers"

    static func payment(_ id: String, _ day: String, _ amount: String, category: String? = "other",
                        name: String? = nil, extra: [String] = []) -> LedgerPayment {
        LedgerPayment(id: id, account: account, source: "bank", externalId: "fictional-" + id, bookingDate: day,
                      amount: amount, currency: "EUR", text: "Fictional purchase",
                      counterparty: name ?? "Fictional " + id, category: category,
                      categorySource: category == nil ? .none : .manual, extraCategories: extra, sequence: 0)
    }

    static func store(_ payments: [LedgerPayment], chosen: [String] = ["other", "groceries", "hobbies", "salary"],
                      today: String = "2025-10-30", clock: (() -> Date)? = nil,
                      language: AppLanguage = .english) async throws -> (PhoneBackend, DashboardStore) {
        let phone = try await PhoneCountingTests.backend()
        phone.today = { today }
        try await phone.ledger.restore(LedgerExport(schema: 10, exported: today,
            accounts: [LedgerAccount(id: account, name: "Fictional Bank")], payments: payments,
            categories: chosen.enumerated().map { ChosenCategory(id: $0.element, order: $0.offset) },
            learned: [], layouts: []), catalog: #require(phone.catalog))
        try await phone.refresh()
        let store = DashboardStore(phone: phone, clock: clock)
        await store.reload(language: language)
        #expect(store.error == nil)
        return (phone, store)
    }

    static func day(_ day: String) throws -> Date { try #require(ReceiptDay.date(day)) }

    static func month(_ key: String, partial: Bool = false, leftOut: Bool = false) -> Month {
        Month(key: key, label: key, short: key, year: Int(key.prefix(4)) ?? 0, month: Int(key.suffix(2)) ?? 0, days: 30,
              partial: partial, coverage: leftOut ? .leftOut : nil)
    }

    static func totals(_ income: Double, _ expense: Double) -> Totals {
        Totals(expense: expense, income: income, categories: [], incomeBuckets: [])
    }
}

@MainActor
struct StatementFiguresTests {
    private func figures(_ income: Double, _ expense: Double, soFar: Bool = false,
                         _ language: AppLanguage) -> StatementFigures {
        StatementFigures(MonthResult(orZero: NumbersTest.totals(income, expense), soFar: soFar), language: language)
    }

    @Test func wholeEurosThatDoNotAddUpShowCentsOnAllThree() {
        // 10 − 11 would say −1 against a result that rounds to 0: all three show cents.
        let german = figures(10.49, 10.51, .german)
        #expect(german.withCents)
        #expect(german.income == "+10,49\u{a0}€" && german.expenses == "−10,51\u{a0}€" && german.result == "−0,02\u{a0}€")
        let english = figures(10.49, 10.51, .english)
        #expect(english.income == "+€10.49" && english.expenses == "−€10.51" && english.result == "−€0.02")
        // The other way round: 1,001 − 500 would say 501 against a result of 500.40.
        let up = figures(1_000.60, 500.20, .english)
        #expect(up.withCents && up.income == "+€1,000.60" && up.expenses == "−€500.20" && up.result == "+€500")
    }

    @Test func wholeEurosThatAddUpStayWhole() {
        let english = figures(2_664.20, 1_767.10, .english)
        #expect(!english.withCents)
        #expect(english.income == "+€2,664" && english.expenses == "−€1,767" && english.result == "+€897")
        let german = figures(2_664.20, 1_767.10, .german)
        #expect(german.income == "+2.664\u{a0}€" && german.expenses == "−1.767\u{a0}€" && german.result == "+897\u{a0}€")
    }

    @Test func theResultIsTheMonthsOwnNeverFromRoundedTotals() {
        // Rounded totals give 10 − 11 = −1; the month's own result is −0.02, and that is what shows.
        let month = MonthResult(orZero: NumbersTest.totals(10.49, 10.51), soFar: false)
        #expect(month.value == -0.02)
        #expect(StatementFigures(month, language: .english).result == "−€0.02")
        // No binary rest: 0.3 − 0.1 is 0.2, which rounds to €0 like both totals.
        let small = figures(0.3, 0.1, .english)
        #expect(!small.withCents && small.income == "€0" && small.expenses == "€0" && small.result == "+€0.20")
    }

    @Test func aMonthWithoutIncome() {
        let english = figures(0, 315.40, .english)
        #expect(!english.withCents)
        #expect(english.income == "€0" && english.expenses == "−€315" && english.result == "−€315")
        let german = figures(0, 315.40, .german)
        #expect(german.income == "0\u{a0}€" && german.expenses == "−315\u{a0}€" && german.result == "−315\u{a0}€")
    }

    @Test func aNegativeResult() {
        let english = figures(1_200, 1_515.40, soFar: true, .english)
        #expect(!english.withCents && english.soFar)
        #expect(english.income == "+€1,200" && english.expenses == "−€1,515" && english.result == "−€315")
        let german = figures(1_200, 1_515.40, .german)
        #expect(german.income == "+1.200\u{a0}€" && german.expenses == "−1.515\u{a0}€" && german.result == "−315\u{a0}€")
    }

    @Test func minusTwelveThousandThreeHundredFortyFiveSixtySeven() {
        // In cents: 1 − 12,346 would say −12,345 against a result that rounds to −12,346.
        let german = figures(0.50, 12_346.17, .german)
        #expect(german.withCents)
        #expect(german.income == "+0,50\u{a0}€" && german.expenses == "−12.346,17\u{a0}€"
                && german.result == "−12.346\u{a0}€")
        let english = figures(0.50, 12_346.17, .english)
        #expect(english.income == "+€0.50" && english.expenses == "−€12,346.17" && english.result == "−€12,346")
        // In whole euros where they add up: 0 − 12,346 = −12,346.
        let whole = figures(0, 12_345.67, .german)
        #expect(!whole.withCents && whole.income == "0\u{a0}€" && whole.expenses == "−12.346\u{a0}€"
                && whole.result == "−12.346\u{a0}€")
    }

    @Test func halfAEuroRoundsAwayFromZeroOnBothSides() {
        // 10,50 € income and 11 € expenses: 11 − 11 would say 0 against a result of −0,50, which rounds to −1.
        let down = figures(10.50, 11, .german)
        #expect(down.withCents)
        #expect(down.income == "+10,50\u{a0}€" && down.expenses == "−11,00\u{a0}€" && down.result == "−0,50\u{a0}€")
        let english = figures(10.50, 11, .english)
        #expect(english.income == "+€10.50" && english.expenses == "−€11.00" && english.result == "−€0.50")
        // The other way round: 11 − 11 against +0,50, which rounds to +1.
        let up = figures(11, 10.50, .english)
        #expect(up.withCents && up.income == "+€11.00" && up.expenses == "−€10.50" && up.result == "+€0.50")
        // Where whole euros add up, x,50 rounds away from zero on either side: 11 − 0 = 11 and 0 − 11 = −11.
        let income = figures(10.50, 0, .english)
        #expect(!income.withCents && income.income == "+€11" && income.expenses == "€0" && income.result == "+€11")
        let expenses = figures(0, 10.50, .german)
        #expect(!expenses.withCents && expenses.income == "0\u{a0}€" && expenses.expenses == "−11\u{a0}€"
                && expenses.result == "−11\u{a0}€")
    }

    @Test func noStatementTrapsOnAnyAmount() {
        let huge = figures(500_000_000_000_000, 0, .english)
        #expect(!huge.withCents && huge.income == "+€500,000,000,000,000" && huge.expenses == "€0"
                && huge.result == "+€500,000,000,000,000")
        // Beyond Int's cents the amounts stop at its edge rather than trap.
        let beyond = figures(0, 1e30, .english)
        #expect(beyond.expenses.hasPrefix("−€") && beyond.result.hasPrefix("−€"))
    }

    @Test func theStoreGivesEachMonthItsStatementFromItsResult() async throws {
        let (_, store) = try await NumbersTest.store([
            NumbersTest.payment("pay", "2025-09-01", "10.49", category: "salary"),
            NumbersTest.payment("shop", "2025-09-02", "-10.51", category: "groceries"),
            NumbersTest.payment("later", "2025-10-02", "-40.00", category: "groceries"),
        ])
        let september = try #require(store.statement(.month("2025-09"), language: .german))
        #expect(september.income == "+10,49\u{a0}€" && september.expenses == "−10,51\u{a0}€"
                && september.result == "−0,02\u{a0}€" && !september.soFar)
        let october = try #require(store.statement(.month("2025-10"), language: .english))
        #expect(october.soFar && october.income == "€0" && october.expenses == "−€40" && october.result == "−€40")
        #expect(store.statement(.overview) == nil, "Overview is no month")
        #expect(store.statement(.month("2020-01")) == nil)
        let result = try #require(store.result(.month("2025-09")))
        #expect(september == StatementFigures(result, language: .german))
    }
}

@MainActor
struct CentsTests {
    @Test func wholeEurosRoundAsMoneyShowsThem() {
        // Half a euro away from zero, on both sides of zero, as `Money.total` rounds (not to the even euro).
        #expect([50, -50, 49, -49, 250, -250, 1_050, -1_050, 36_950, -36_950].map(Cents.whole)
                == [1, -1, 0, 0, 3, -3, 11, -11, 370, -370])
        for amount in [0.50, -0.50, 2.50, -2.50, 10.50, -10.50, 11.49, -11.49, 369.50, -369.50, 12_345.50, -12_345.50] {
            let euros = Double(Cents.whole(Cents.of(amount)))
            #expect(Money.total(euros, language: .english) == Money.total(amount, language: .english), "\(amount)")
            #expect(Money.total(euros, language: .german) == Money.total(amount, language: .german), "\(amount)")
        }
    }

    @Test func noAmountTrapsCentsOrEuros() {
        #expect(Cents.of(500_000_000_000_000) == 50_000_000_000_000_000)
        // Beyond Int's range an amount stops at ±Int.max (never Int.min, so negating it is safe); not a number is 0.
        #expect(Cents.of(1e30) == .max && Cents.of(-1e30) == -.max && Cents.of(-9.3e16) == -.max)
        #expect(Cents.of(.infinity) == .max && Cents.of(-.infinity) == -.max && Cents.of(.nan) == 0)
        #expect(Cents.whole(.max) == 92_233_720_368_547_758 && Cents.whole(-.max) == -92_233_720_368_547_758)
        // Sums are wide; back in Int they stop at the edge too.
        let twice = Cents.sum([1e30, 1e30])
        #expect(twice == 2 * Int128(Int.max))
        #expect(Cents.clamped(twice) == .max && Cents.clamped(-twice) == -.max)
        #expect(Cents.divided(twice, by: 2) == .max && Cents.divided(-twice, by: 4) == -(Int.max / 2 + 1))
        #expect(Cents.divided(15_001, by: 2) == 7_501 && Cents.divided(-15_001, by: 2) == -7_501)
        #expect(Cents.signed(euros: -40, language: .english) == "−€40" && Cents.signed(euros: 0, language: .english) == "€0")
    }
}
