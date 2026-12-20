import Foundation
import Testing
@testable import Aresium

/// The pure functions that turn data into what a screen shows, with `PhoneSample.oddLines`' inputs, and that sample
/// loading through the import.
@MainActor
struct OddDataTests {
    @Test func amountsKeepEveryDigitInBothLanguages() {
        #expect(Money.precise(9_999_999.99, language: .german) == "9.999.999,99\u{a0}€")
        #expect(Money.precise(9_999_999.99, language: .english) == "€9,999,999.99")
        #expect(Money.precise(-50_000_000, language: .german) == "-50.000.000,00\u{a0}€")
        #expect(Money.precise(-50_000_000, language: .english) == "-€50,000,000.00")
        #expect(Money.total(1_234_567.89, language: .english) == "€1,234,568")
        #expect(Money.precise(0.01, language: .english) == "€0.01")
        #expect(Money.transaction(-9_999_999.99, language: .english) == "−9,999,999.99")
        #expect(Money.transaction(-0.01, language: .german) == "−0,01")
        #expect(Money.signedTotal(-50_000_000, language: .english) == "−€50,000,000")
        for value in [9_999_999.99, -50_000_000, 1_234_567.89, 0, 0.01] {
            for language in [AppLanguage.english, .german] {
                let text = Money.precise(value, language: language)
                #expect(!text.contains("e") && !text.contains("E"), "\(text)")
            }
        }
    }

    @Test func shortAmountsChangeUnitWithoutReadingAThousandOfOne() {
        #expect(ShortAmount.parts(9_999_999.99, language: .english).text == "€10.0M")
        #expect(ShortAmount.parts(-50_000_000, language: .english).text == "€50.0M")
        #expect(ShortAmount.parts(1_234_567.89, language: .english).text == "€1.23M")
        #expect(ShortAmount.parts(999_999.99, language: .english).text == "€1.00M")
        #expect(ShortAmount.parts(9_999_999.99, language: .german).number == "10,0")
        #expect(ShortAmount.parts(0.01, language: .english).text == Money.totalOrCents(0.01, language: .english))
        #expect(ShortAmount.parts(0, language: .english).text == Money.totalOrCents(0, language: .english))
    }

    @Test func dayHeadingsForTheOddDates() {
        let old = MonthPagesWording.dayHeading("1999-12-31", language: .english)
        #expect(old.contains("Friday") && old.contains("31") && old.contains("December"), "\(old)")
        let german = MonthPagesWording.dayHeading("1999-12-31", language: .german)
        #expect(german.contains("Freitag") && german.contains("31") && german.contains("Dezember"), "\(german)")
        let next = MonthPagesWording.dayHeading("2027-12-19", language: .english)
        #expect(next.contains("Sunday") && next.contains("19"), "\(next)")
        #expect(MonthPagesWording.dayHeading("not a day", language: .english) == "not a day")
    }

    @Test func graphScalesHoldTheOddValues() {
        for values in [[9_999_999.99, 0.01, 0], [0.01], [1_234_567.89, 5_000_049.99]] {
            let scale = MonthGraph.scale(values)
            let highest = values.max() ?? 0
            #expect(scale.top.isFinite && scale.top >= highest, "\(values)")
            #expect(scale.grid.allSatisfy { $0 > 0 && $0 < scale.top }, "\(values)")
        }
        #expect(MonthGraph.scale([0, 0]).top == 1 && MonthGraph.scale([]).grid.isEmpty)
        #expect(MonthGraph.scale([.nan, .infinity, 5]).top.isFinite)
        let signed = MonthGraph.signedScale([-50_000_000, 1_234_567.89, 0])
        #expect(signed.bottom <= -50_000_000 && signed.top >= 1_234_567.89)
        #expect(signed.grid.allSatisfy { $0 > signed.bottom && $0 < signed.top && $0 != 0 })
        #expect(signed.grid.count < 20, "a readable number of lines")
    }

    @Test func listTotalsOfTheOddDay() {
        let day = (0..<200).map { -Double(100 + ($0 * 37) % 900) / 100 }
        let cents = day.map { Int(($0 * 100).rounded()) }.reduce(0, +)
        let total = try? #require(ListTotal.shown(Double(cents) / 100, payments: 200, rows: 200))
        #expect(total?.payments == 200 && Int(((total?.amount ?? 0) * 100).rounded()) == cents)
        #expect(ListTotal.shown(-0.01, payments: 1, rows: 1) == nil)
    }

    @Test func theOddSampleLoadsAndEachMonthAddsUpItsPayments() async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries", "salary"])
        phone.today = { "2025-10-15" }
        let now = try #require(Calendar(identifier: .gregorian).date(from: DateComponents(year: 2025, month: 10, day: 15, hour: 12)))
        _ = try await phone.importFiles([ImportFile(name: "odd.csv", data: Data(PhoneSample.oddLines(now: now).utf8))])
        let dashboard = try await phone.dashboard()
        #expect(dashboard.transactions.count >= 240)
        #expect(dashboard.transactions.contains { $0.date.hasPrefix("1999-12-31") })
        #expect(dashboard.overview.expense.count == dashboard.months.count)
        for (index, month) in dashboard.months.enumerated() where index < dashboard.overview.expense.count {
            let rows = dashboard.transactions.filter { $0.month == month.key && !$0.isForeignCurrency && $0.coveredBy == nil }
            let out = rows.filter { !$0.categoriesIn.isEmpty }.map { Int((-$0.countedAmount * 100).rounded()) }.reduce(0, +)
            let into = rows.filter { !$0.incomeBuckets.isEmpty }.map { Int(($0.countedAmount * 100).rounded()) }.reduce(0, +)
            #expect(Int((dashboard.overview.expense[index] * 100).rounded()) == out, "\(month.key) out")
            #expect(Int((dashboard.overview.income[index] * 100).rounded()) == into, "\(month.key) in")
        }
        let busy = dashboard.transactions.filter { $0.date.hasPrefix("2025-09-10") }
        #expect(busy.count == 200)
    }
}
