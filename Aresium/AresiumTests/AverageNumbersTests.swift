import Foundation
import Testing
@testable import Aresium

/// Made-up months for the averages: groceries every month, a hobby only in July, salary every month. October runs.
@MainActor
enum AverageData {
    /// The first payment on `firstDay` of June (by day 7 June counts for the average, after it June does not).
    static func payments(firstDay: Int = 5) -> [LedgerPayment] {
        let june = String(format: "2025-06-%02d", firstDay)
        return [
            NumbersTest.payment("g6", june, "-100.00", category: "groceries", name: "Fiktiv Markt"),
            NumbersTest.payment("p6", june, "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("p7", "2025-07-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("g7", "2025-07-03", "-150.00", category: "groceries", name: "Fiktiv Markt"),
            NumbersTest.payment("h7", "2025-07-10", "-60.00", category: "hobbies", name: "Fiktiv Hobby"),
            NumbersTest.payment("p8", "2025-08-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("g8", "2025-08-04", "-120.00", category: "groceries", name: "Fiktiv Markt"),
            NumbersTest.payment("p9", "2025-09-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("g9", "2025-09-02", "-130.00", category: "groceries", name: "Fiktiv Markt"),
            NumbersTest.payment("p10", "2025-10-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("g10", "2025-10-02", "-40.00", category: "groceries", name: "Fiktiv Markt"),
        ]
    }

    static func key(_ store: DashboardStore, payment id: String) throws -> String {
        try #require(store.dashboard?.transactions.first { $0.id == id }?.nameKey)
    }
}

@MainActor
struct BaselineTests {
    @Test func aBaselineCountsEveryEligibleMonthIncludingMonthsWithZero() throws {
        let side = MonthlyAverage(cents: 14_000, count: 4, first: "2025-06", last: "2025-09")
        let months = ["2025-06", "2025-07", "2025-08", "2025-09"].map { NumbersTest.month($0) }
            + [NumbersTest.month("2025-10", partial: true)]
        let hobby = try #require(side.over(months) { $0 == "2025-07" ? 60 : 0 })
        #expect(hobby.cents == 1_500 && hobby.count == 4 && hobby.first == "2025-06" && hobby.last == "2025-09")
        #expect(side.over(months) { _ in 0 }?.cents == 0, "a category with zero in every month averages €0")
    }

    @Test func leftOutAndIneligibleMonthsNeverCount() throws {
        // The engine counted July, September and October: June began after day 7, August is left out, November runs.
        let side = MonthlyAverage(cents: 1, count: 3, first: "2025-07", last: "2025-10", without: ["2025-08"])
        let months = [NumbersTest.month("2025-06"), NumbersTest.month("2025-07"),
                      NumbersTest.month("2025-08", leftOut: true), NumbersTest.month("2025-09"),
                      NumbersTest.month("2025-10"), NumbersTest.month("2025-11", partial: true)]
        let totals = ["2025-06": 900.0, "2025-07": 30, "2025-08": 900, "2025-09": 60, "2025-10": 0, "2025-11": 900]
        #expect(side.eligible(in: months)?.map(\.key) == ["2025-07", "2025-09", "2025-10"])
        #expect(side.over(months) { totals[$0] ?? 0 }?.cents == 3_000)
        // The months it counted are no longer all there: no baseline rather than a different one.
        #expect(side.over(months.filter { $0.key != "2025-09" }) { totals[$0] ?? 0 } == nil)
    }

    /// The engine leaves out the month of the first payment when that came after day 7, also where an import covers
    /// months before it: February is then missing between months that count.
    @Test func aMonthMissingInTheMiddleHidesNoComparison() async throws {
        let phone = try await PhoneTest.backend(chosen: ["other"])
        phone.today = { "2025-05-04" }
        _ = try await phone.importFiles([ImportFile(name: "paypal.csv", data: Data("""
        Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben
        08.01.2025,,Bankgutschrift auf PayPal-Konto,EUR,"12,00","12,00",FICTIONAL-FUND,Credit
        10.02.2025,Fiktiv Buchladen,Allgemeine Zahlung,EUR,"-30,00","-30,00",FICTIONAL-PAY-1,Debit
        02.04.2025,Fiktiv Buchladen,Allgemeine Zahlung,EUR,"-60,00","-60,00",FICTIONAL-PAY-2,Debit

        """.utf8))])
        let store = DashboardStore(phone: phone)
        await store.reload()
        let bar = try #require(store.dashboard).barMonths
        #expect(bar.map(\.key) == ["2025-01", "2025-02", "2025-03", "2025-04"])
        let side = try #require(store.monthlyAverage(side: .expenses))
        #expect(side.months == ["2025-01", "2025-03", "2025-04"] && side.count == 3 && side.cents == 2_000)
        #expect(side.eligible(in: bar)?.map(\.key) == side.months)

        let april = AverageComparison(amount: 60, month: "2025-04", average: side, months: bar, language: .english)
        #expect(april?.words == "€40 over the average of €20")
        #expect(AverageComparison(amount: 30, month: "2025-02", average: side, months: bar) == nil, "not counted")
        let rows = store.differenceRows(side: .expenses, language: .english).rows
        #expect(rows.map(\.month) == ["2025-04", "2025-03", "2025-02", "2025-01"])
        #expect(rows.map(\.difference) == ["+€40", "−€20", nil, "−€20"])
        // An average the app makes itself keeps the same months.
        let shop = try AverageData.key(store, payment: #require(store.dashboard?.transactions.first).id)
        #expect(store.nameAverage(shop, side: .expenses) == side)
    }

    @Test func anAverageOfItsOwnNamesItsMonths() {
        let average = MonthlyAverage.of(months: ["2025-06", "2025-08"]) { _ in 10 }
        #expect(average?.months == ["2025-06", "2025-08"] && average?.count == 2)
        let bar = ["2025-06", "2025-07", "2025-08"].map { NumbersTest.month($0) }
        #expect(average?.eligible(in: bar)?.map(\.key) == ["2025-06", "2025-08"])
        #expect(average?.eligible(in: bar.dropLast()) == nil, "one is not there any more")
        #expect(average?.eligible(in: [bar[0], bar[1], NumbersTest.month("2025-08", partial: true)]) == nil)
    }

    @Test func fewerThanTwoEligibleMonthsGiveNoBaseline() {
        #expect(MonthlyAverage.of(months: ["2025-09"]) { _ in 100 } == nil)
        #expect(MonthlyAverage.of(months: []) { _ in 100 } == nil)
        #expect(MonthlyAverage.of(months: ["2025-08", "2025-09"]) { $0 == "2025-08" ? 100 : 50.01 }?.cents == 7_501)
    }

    @Test func noBaselineTrapsOnAnyAmount() {
        let months = ["2025-08", "2025-09"]
        #expect(MonthlyAverage.of(months: months) { $0 == "2025-08" ? 500_000_000_000_000 : 0 }?.cents
                == 25_000_000_000_000_000)
        // Two months beyond Int's cents add up past Int.max without a trap; their average stops at the edge.
        #expect(MonthlyAverage.of(months: months) { _ in 1e30 }?.cents == .max)
        #expect(MonthlyAverage.of(months: months) { $0 == "2025-08" ? 1e30 : -1e30 }?.cents == 0)
    }

    @Test func theStoreBuildsCategoryAndShopBaselinesOnTheEnginesMonths() async throws {
        let (_, store) = try await NumbersTest.store(AverageData.payments())
        let side = try #require(store.monthlyAverage(side: .expenses))
        #expect(side.cents == 14_000 && side.count == 4 && side.first == "2025-06" && side.last == "2025-09",
                "June starts on day 5, so it counts; October runs")
        #expect(store.categoryAverage("Groceries", side: .expenses)?.cents == 12_500)
        #expect(store.categoryAverage("Hobbies", side: .expenses)?.cents == 2_000,
                "from July, its first month with money; August and September at €0")
        let hobby = try AverageData.key(store, payment: "h7"), market = try AverageData.key(store, payment: "g9")
        let work = try AverageData.key(store, payment: "p9")
        #expect(store.nameAverage(hobby, side: .expenses)?.cents == 1_500)
        #expect(store.nameAverage(market, side: .expenses)?.cents == 12_500)
        #expect(store.nameAverage(work, side: .income)?.cents == 100_000)
        #expect(store.nameAverage(work, side: .expenses)?.cents == 0)
    }

    @Test func anEarliestMonthThatStartedAfterDaySevenNeverCounts() async throws {
        let (_, store) = try await NumbersTest.store(AverageData.payments(firstDay: 15))
        let side = try #require(store.monthlyAverage(side: .expenses))
        #expect(side.first == "2025-07" && side.count == 3 && side.cents == 15_333)
        #expect(store.categoryAverage("Groceries", side: .expenses)?.cents == 13_333)
        let market = try AverageData.key(store, payment: "g9")
        #expect(store.nameAverage(market, side: .expenses)?.cents == 13_333)
    }

    @Test func oneAndTwoMonthsOfData() async throws {
        let all = AverageData.payments()
        // One finished month (September) and the running October: no average, so no baseline.
        let (_, one) = try await NumbersTest.store(all.filter { ["g9", "p9", "g10", "p10"].contains($0.id) })
        #expect(one.monthlyAverage(side: .expenses) == nil)
        #expect(one.categoryAverage("Groceries", side: .expenses) == nil)
        let market = try AverageData.key(one, payment: "g9")
        #expect(one.nameAverage(market, side: .expenses) == nil)
        // Two finished months: a baseline over both.
        let (_, two) = try await NumbersTest.store(all.filter { ["g8", "p8", "g9", "p9", "g10", "p10"].contains($0.id) })
        #expect(two.monthlyAverage(side: .expenses)?.count == 2)
        #expect(two.categoryAverage("Groceries", side: .expenses)?.cents == 12_500)
    }
}

@MainActor
struct AverageComparisonTests {
    private let months = ["2025-06", "2025-07", "2025-08", "2025-09"].map { NumbersTest.month($0) }
        + [NumbersTest.month("2025-10", partial: true)]
    private var average: MonthlyAverage { MonthlyAverage(cents: 36_900, count: 4, first: "2025-06", last: "2025-09") }

    private func compare(_ amount: Double, _ month: String = "2025-09", average: MonthlyAverage? = nil,
                         months: [Month]? = nil, language: AppLanguage = .english) -> AverageComparison? {
        AverageComparison(amount: amount, month: month, average: average ?? self.average, months: months ?? self.months,
                          language: language)
    }

    @Test func overTheAverageInWords() throws {
        let english = try #require(compare(422))
        #expect(english.words == "€53 over the average of €369")
        #expect(english.direction == .over && english.differenceCents == 5_300 && english.differenceEuros == 53)
        #expect(english.amount == "€422" && english.average == "€369" && english.difference == "€53")
        #expect(compare(422, language: .german)?.words == "53\u{a0}€ über dem Durchschnitt von 369\u{a0}€")
    }

    @Test func underTheAverageInWords() throws {
        let english = try #require(compare(316))
        #expect(english.words == "€53 under the average of €369" && english.direction == .under)
        #expect(english.differenceCents == -5_300)
        #expect(compare(316, language: .german)?.words == "53\u{a0}€ unter dem Durchschnitt von 369\u{a0}€")
        #expect(compare(0)?.words == "€369 under the average of €369", "a month with €0 compares too")
    }

    @Test func exactlyOnlyWhenAmountAndAverageMatchToTheCent() throws {
        let english = try #require(compare(369))
        #expect(english.words == "Exactly the average of €369" && english.direction == .exactly)
        #expect(english.differenceCents == 0 && english.differenceEuros == 0)
        #expect(compare(369, language: .german)?.words == "Genau der Durchschnitt von 369\u{a0}€")
        #expect(compare(369.01)?.direction == .about)
    }

    @Test func aShownDifferenceOfZeroIsAboutTheAverage() throws {
        // €369.40 and €368.60 both show as €369 against €369: no difference shown, but not exactly the average.
        let above = try #require(compare(369.40))
        #expect(above.words == "About the average of €369" && above.direction == .about)
        #expect(above.amount == "€369" && above.differenceEuros == 0 && above.differenceCents == 40)
        let below = try #require(compare(368.60))
        #expect(below.direction == .about && below.differenceCents == -40)
        #expect(compare(369.40, language: .german)?.words == "Etwa der Durchschnitt von 369\u{a0}€")
    }

    @Test func theDifferenceIsTheRoundedAmountLessTheRoundedAverage() throws {
        // €422.40 against €368.60: exactly €53.80, but €422 and €369 are shown, so it says €53.
        let average = MonthlyAverage(cents: 36_860, count: 4, first: "2025-06", last: "2025-09")
        let shown = try #require(compare(422.40, average: average))
        #expect(shown.words == "€53 over the average of €369" && shown.amount == "€422" && shown.average == "€369")
        #expect(shown.differenceEuros == 53 && shown.differenceCents == 5_380)
        #expect(compare(422.40, average: average, language: .german)?.words
                == "53\u{a0}€ über dem Durchschnitt von 369\u{a0}€")
        // €421.60 against €371.40: exactly €50.20, shown €422 − €371 = €51. No cents in a comparison.
        let odd = try #require(compare(421.60, average: MonthlyAverage(cents: 37_140, count: 4, first: "2025-06",
                                                                         last: "2025-09")))
        #expect(odd.words == "€51 over the average of €371" && odd.differenceCents == 5_020)
        let under = try #require(compare(316.60, average: average))
        #expect(under.words == "€52 under the average of €369" && under.direction == .under)
    }

    @Test func halfAEuroRoundsAwayFromZeroInAmountAndAverage() throws {
        // €369.50 shows as €370 against an average of €369.49 shown as €369: one cent apart, €1 as shown.
        let over = try #require(compare(369.50, average: MonthlyAverage(cents: 36_949, count: 4, first: "2025-06",
                                                                          last: "2025-09")))
        #expect(over.words == "€1 over the average of €369" && over.amount == "€370")
        #expect(over.differenceEuros == 1 && over.differenceCents == 1)
        let half = MonthlyAverage(cents: 36_950, count: 4, first: "2025-06", last: "2025-09")
        let under = try #require(compare(369.49, average: half))
        #expect(under.words == "€1 under the average of €370" && under.differenceEuros == -1 && under.differenceCents == -1)
        #expect(compare(369.49, average: half, language: .german)?.words == "1\u{a0}€ unter dem Durchschnitt von 370\u{a0}€")
        #expect(compare(369.50, average: half)?.direction == .exactly)
        // €368.50 is €369 as shown, the average's €369 too: half a euro under, shown as about the average.
        let about = try #require(compare(368.50))
        #expect(about.words == "About the average of €369" && about.differenceEuros == 0 && about.differenceCents == -50)
    }

    @Test func noComparisonTrapsOnAnyAmount() throws {
        let huge = try #require(compare(500_000_000_000_000))
        #expect(huge.words == "€499,999,999,999,631 over the average of €369")
        #expect(huge.differenceCents == 50_000_000_000_000_000 - 36_900 && huge.direction == .over)
        // Beyond Int's cents: the amount stops at the edge, and so does its difference from any average.
        #expect(compare(1e30)?.differenceCents == .max - 36_900)
        let lowest = MonthlyAverage(cents: -.max, count: 4, first: "2025-06", last: "2025-09")
        let widest = try #require(compare(1e30, average: lowest))
        #expect(widest.differenceCents == .max && widest.direction == .over)
    }

    @Test func noComparisonForTheRunningMonthOrALeftOutMonth() {
        #expect(compare(10, "2025-10") == nil, "the running month")
        let leftOut = [NumbersTest.month("2025-06"), NumbersTest.month("2025-07"), NumbersTest.month("2025-08", leftOut: true),
                       NumbersTest.month("2025-09"), NumbersTest.month("2025-10")]
        let around = MonthlyAverage(cents: 36_900, count: 4, first: "2025-06", last: "2025-10", without: ["2025-08"])
        #expect(compare(10, "2025-08", average: around, months: leftOut) == nil, "a left-out month")
        #expect(compare(10, "2025-09", average: around, months: leftOut) != nil)
    }

    @Test func noComparisonForAnEarliestMonthThatStartedAfterDaySeven() {
        // The engine left June out (its data started after day 7), so its average starts in July.
        let late = MonthlyAverage(cents: 36_900, count: 3, first: "2025-07", last: "2025-09")
        #expect(compare(10, "2025-06", average: late) == nil)
        #expect(compare(10, "2025-07", average: late) != nil)
    }

    @Test func noComparisonBelowThreeEligibleMonths() {
        let two = MonthlyAverage(cents: 36_900, count: 2, first: "2025-08", last: "2025-09")
        #expect(compare(422, "2025-09", average: two) == nil)
        #expect(AverageComparison.leastMonths == 3)
    }

    @Test func noComparisonWhileTheAverageIsNotBuilt() {
        // The store gives no average while it is built in the background (`monthlyAverage(side:)`), nor below two months.
        #expect(AverageComparison(amount: 422, month: "2025-09", average: nil, months: months) == nil)
        // An average whose months are no longer all there (the dashboard changed meanwhile) compares nothing either.
        #expect(compare(422, months: months.filter { $0.key != "2025-07" }) == nil)
    }
}

@MainActor
struct DifferenceRowsTests {
    private let bar = ["2025-06", "2025-07", "2025-08", "2025-09"].map { NumbersTest.month($0) }
        + [NumbersTest.month("2025-10", partial: true)]
    private let average = MonthlyAverage(cents: 10_000, count: 4, first: "2025-06", last: "2025-09")
    private let amounts = ["2025-06": 0.0, "2025-07": 150, "2025-08": 100, "2025-09": 60, "2025-10": 900]

    private func rows(average: MonthlyAverage?, months: [Month]? = nil, _ language: AppLanguage = .english) -> DifferenceRows {
        DifferenceRows(months: months ?? bar, amount: { amounts[$0] ?? 0 }, average: average, eligibleFrom: bar,
                       language: language)
    }

    @Test func oneSharedScaleIsTheLargestDifferenceInTheList() {
        let list = rows(average: average)
        #expect(list.scale == 10_000, "June's €0 is €100 under")
        #expect(list.average == "€100")
        #expect(list.rows.map(\.month) == ["2025-10", "2025-09", "2025-08", "2025-07", "2025-06"], "newest first")
        #expect(list.rows.map(\.differenceCents) == [nil, -4_000, 0, 5_000, -10_000])
        #expect(list.rows.map(\.stroke) == [nil, -0.4, nil, 0.5, -1])
        #expect(list.rows.map(\.difference) == [nil, "−€40", "€0", "+€50", "−€100"])
        #expect(rows(average: average, .german).rows.map(\.difference) == [nil, "−40\u{a0}€", "0\u{a0}€", "+50\u{a0}€",
                                                                          "−100\u{a0}€"])
    }

    @Test func everyEligibleMonthIsARowAlsoWithZero() {
        let june = rows(average: average).rows.last
        #expect(june?.month == "2025-06" && june?.amount == 0 && june?.amountText == "€0" && june?.counts == true)
    }

    @Test func noStrokeForAnExactMatch() {
        let august = rows(average: average).rows.first { $0.month == "2025-08" }
        #expect(august?.differenceCents == 0 && august?.stroke == nil && august?.difference == "€0")
    }

    @Test func monthsTheAverageDoesNotCountShowTheirAmountWithoutDifferenceOrStroke() {
        // June began after day 7 (the average starts in July), August is left out, November runs: none of them counts,
        // and their amounts (even €900) don't stretch the scale. July, September and October count.
        let months = [NumbersTest.month("2025-06"), NumbersTest.month("2025-07"), NumbersTest.month("2025-08", leftOut: true),
                      NumbersTest.month("2025-09"), NumbersTest.month("2025-10"), NumbersTest.month("2025-11", partial: true)]
        let amounts = ["2025-06": 900.0, "2025-07": 150, "2025-08": 100, "2025-09": 60, "2025-10": 100, "2025-11": 0]
        let late = MonthlyAverage(cents: 10_000, count: 3, first: "2025-07", last: "2025-10", without: ["2025-08"])
        let list = DifferenceRows(months: months, amount: { amounts[$0] ?? 0 }, average: late,
                                  eligibleFrom: months.filter { !$0.isLeftOut }, language: .english)
        let quiet = list.rows.filter { ["2025-06", "2025-08", "2025-11"].contains($0.month) }
        #expect(quiet.count == 3 && quiet.allSatisfy { $0.difference == nil && $0.stroke == nil && !$0.counts })
        #expect(quiet.map(\.amountText) == ["€0", "€100", "€900"])
        #expect(list.rows.first { $0.month == "2025-08" }?.leftOut == true)
        #expect(list.rows.first { $0.month == "2025-11" }?.running == true)
        #expect(list.rows.filter(\.counts).map(\.difference) == ["€0", "−€40", "+€50"])
        #expect(list.scale == 5_000 && list.rows.first { $0.month == "2025-07" }?.stroke == 1)
    }

    @Test func noDifferencesOrStrokesWhileTheAverageIsNotBuilt() {
        let list = rows(average: nil)
        #expect(list.rows.count == 5 && list.scale == 0 && list.average == nil)
        #expect(list.rows.allSatisfy { $0.difference == nil && $0.stroke == nil && $0.differenceCents == nil })
        #expect(list.rows.map(\.amountText) == ["€900", "€60", "€100", "€150", "€0"])
        // An average whose months aren't all there any more counts as none.
        let stale = MonthlyAverage(cents: 10_000, count: 5, first: "2025-05", last: "2025-09")
        #expect(rows(average: stale).rows.allSatisfy { $0.difference == nil })
    }

    @Test func noDifferencesOrStrokesBelowThreeMonths() {
        // Two finished months make an average, but nothing chart-like yet (`AverageComparison.leastMonths`).
        let two = MonthlyAverage(cents: 8_000, count: 2, first: "2025-08", last: "2025-09")
        let list = rows(average: two)
        #expect(list.rows.allSatisfy { $0.difference == nil && $0.stroke == nil && $0.differenceCents == nil })
        #expect(list.rows.map(\.amountText) == ["€900", "€60", "€100", "€150", "€0"] && list.average == nil)
        let three = MonthlyAverage(cents: 7_000, count: 3, first: "2025-07", last: "2025-09")
        #expect(rows(average: three).rows.compactMap(\.difference) == ["−€10", "+€30", "+€80"])
    }

    private var roundedAmounts: [String: Double] {
        ["2025-06": 369.40, "2025-07": 422.40, "2025-08": 368.60, "2025-09": 300, "2025-10": 10]
    }
    private var roundedAverage: MonthlyAverage { MonthlyAverage(cents: 36_860, count: 4, first: "2025-06", last: "2025-09") }

    @Test func aDifferenceIsTheRoundedAmountLessTheRoundedAverage() {
        let list = DifferenceRows(months: bar, amount: { roundedAmounts[$0] ?? 0 }, average: roundedAverage,
                                  eligibleFrom: bar, language: .english)
        // €422.40 against €368.60 is €53.80, shown as €422 − €369 = +€53; €300 − €369 = −€69.
        #expect(list.average == "€369")
        #expect(list.rows.map(\.amountText) == ["€10", "€300", "€369", "€422", "€369"])
        #expect(list.rows.map(\.difference) == [nil, "−€69", "€0", "+€53", "€0"])
        #expect(list.rows.map(\.differenceEuros) == [nil, -69, 0, 53, 0])
        #expect(list.rows.map(\.differenceCents) == [nil, -6_860, 0, 5_380, 80], "the exact cents stay")
        let german = DifferenceRows(months: bar, amount: { roundedAmounts[$0] ?? 0 }, average: roundedAverage,
                                    eligibleFrom: bar, language: .german)
        #expect(german.rows.map(\.difference) == [nil, "−69\u{a0}€", "0\u{a0}€", "+53\u{a0}€", "0\u{a0}€"])
    }

    @Test func strokesFromTheExactCentsAndNoneWhereTheShownDifferenceIsZero() {
        let list = DifferenceRows(months: bar, amount: { roundedAmounts[$0] ?? 0 }, average: roundedAverage,
                                  eligibleFrom: bar, language: .english)
        #expect(list.scale == 6_860)
        // June is 80 cents over but shows €0: no stroke.
        #expect(list.rows.map(\.stroke) == [nil, -1, nil, 5_380.0 / 6_860, nil])
    }

    @Test func halfAEuroRoundsAwayFromZeroInTheList() {
        // An average of €369.50 shows as €370. June: €369.50 → €370, exactly. July: €370.50 → €371, +€1.
        // August: €369.49 → €369, a cent under but −€1 as shown. September: €368.50 → €369, −€1. October runs: €0.50 → €1.
        let amounts = ["2025-06": 369.50, "2025-07": 370.50, "2025-08": 369.49, "2025-09": 368.50, "2025-10": 0.50]
        let average = MonthlyAverage(cents: 36_950, count: 4, first: "2025-06", last: "2025-09")
        let list = DifferenceRows(months: bar, amount: { amounts[$0] ?? 0 }, average: average, eligibleFrom: bar,
                                  language: .english)
        #expect(list.average == "€370")
        #expect(list.rows.map(\.amountText) == ["€1", "€369", "€369", "€371", "€370"])
        #expect(list.rows.map(\.differenceEuros) == [nil, -1, -1, 1, 0])
        #expect(list.rows.map(\.difference) == [nil, "−€1", "−€1", "+€1", "€0"])
        #expect(list.rows.map(\.differenceCents) == [nil, -100, -1, 100, 0])
        #expect(list.scale == 100 && list.rows.map(\.stroke) == [nil, -1, -0.01, 1, nil])
        let german = DifferenceRows(months: bar, amount: { amounts[$0] ?? 0 }, average: average, eligibleFrom: bar,
                                    language: .german)
        #expect(german.rows.map(\.difference) == [nil, "−1\u{a0}€", "−1\u{a0}€", "+1\u{a0}€", "0\u{a0}€"])
        #expect(german.average == "370\u{a0}€")
    }

    @Test func noListTrapsOnAnyAmount() {
        // June and October beyond Int's cents, July €500 trillion, September beyond it below zero.
        let amounts = ["2025-06": 1e30, "2025-07": 500_000_000_000_000, "2025-08": 0, "2025-09": -1e30, "2025-10": 1e30]
        let list = DifferenceRows(months: bar, amount: { amounts[$0] ?? 0 }, average: average, eligibleFrom: bar,
                                  language: .english)
        #expect(list.rows.first { $0.month == "2025-07" }?.difference == "+€499,999,999,999,900")
        #expect(list.rows.first { $0.month == "2025-06" }?.differenceCents == .max - 10_000)
        #expect(list.rows.first { $0.month == "2025-09" }?.differenceCents == -.max)
        #expect(list.scale == .max && list.rows.first { $0.month == "2025-09" }?.stroke == -1)
        #expect(list.rows.first?.differenceCents == nil, "the running month")
    }

    @Test func theStoresListsUseTheirOwnAverages() async throws {
        let (_, store) = try await NumbersTest.store(AverageData.payments())
        let groceries = store.differenceRows(category: "Groceries", side: .expenses, language: .english)
        #expect(groceries.rows.map(\.month) == ["2025-10", "2025-09", "2025-08", "2025-07", "2025-06"])
        #expect(groceries.rows.map(\.differenceCents) == [nil, 500, -500, 2_500, -2_500])
        #expect(groceries.rows.map(\.stroke) == [nil, 0.2, -0.2, 1, -1])
        #expect(groceries.rows.first?.amountText == "€40" && groceries.rows.first?.running == true)
        let hobbies = store.differenceRows(category: "Hobbies", side: .expenses, language: .english)
        #expect(hobbies.rows.map(\.differenceCents) == [nil, -2_000, -2_000, 4_000, nil],
                "months with €0 after July, its first month with money, are rows; June before it has no difference")
        let months = store.differenceRows(side: .expenses, language: .english)
        #expect(months.rows.map(\.differenceCents) == [nil, -1_000, -2_000, 7_000, -4_000])
        let market = try AverageData.key(store, payment: "g9")
        let shop = store.differenceRows(name: market, side: .expenses, language: .english)
        #expect(shop.rows.map(\.differenceCents) == groceries.rows.map(\.differenceCents))
        // The late first month: June shows its €100 without a difference.
        let (_, late) = try await NumbersTest.store(AverageData.payments(firstDay: 15))
        let june = late.differenceRows(category: "Groceries", side: .expenses).rows.last
        #expect(june?.month == "2025-06" && june?.amount == 100 && june?.differenceCents == nil && june?.stroke == nil)
    }
}

@MainActor
struct CategorySummaryMonthTests {
    @Test func aCategorySummaryForAnyMonthComparesItWithTheAverage() async throws {
        let (_, store) = try await NumbersTest.store(AverageData.payments())
        let september = try #require(store.categorySummary("Groceries", side: .expenses, month: "2025-09",
                                                           language: .english))
        #expect(september.month == "September 2025" && september.total == "€130" && september.average == "€125")
        #expect(september.comparison?.words == "€5 over the average of €125")
        #expect(september.spoken == "September 2025, €130 spent, €5 over the average of €125")
        let hobby = try #require(store.categorySummary("Hobbies", side: .expenses, month: "2025-08", language: .german))
        #expect(hobby.total == "0\u{a0}€" && hobby.comparison?.words == "20\u{a0}€ unter dem Durchschnitt von 20\u{a0}€")
        #expect(store.categorySummary("Groceries", side: .expenses, month: "2020-01") == nil)
    }

    @Test func theRunningMonthSaysSoFarAndHasNoComparison() async throws {
        let (_, store) = try await NumbersTest.store(AverageData.payments())
        let october = try #require(store.categorySummary("Groceries", side: .expenses, month: "2025-10",
                                                         language: .english))
        #expect(october.month == "October so far" && october.total == "€40" && october.comparison == nil)
        #expect(october.average == "€125")
        #expect(store.categorySummary("Groceries", side: .expenses, month: "2025-10", language: .german)?.month
                == "Oktober bisher")
    }

    @Test func theRunningMonthsFirstDays() async throws {
        // 3 November: November runs with one payment; Current opens on October, which is now finished and compares.
        let payments = AverageData.payments()
            + [NumbersTest.payment("g11", "2025-11-02", "-10.00", category: "groceries", name: "Fiktiv Markt")]
        let now = try NumbersTest.day("2025-11-03")
        let (_, store) = try await NumbersTest.store(payments, today: "2025-11-03", clock: { now })
        #expect(store.currentMonth?.key == "2025-10")
        let november = try #require(store.categorySummary("Groceries", side: .expenses, month: "2025-11",
                                                          language: .english))
        #expect(november.month == "November so far" && november.comparison == nil)
        #expect(store.statement(.month("2025-11"), language: .english)?.soFar == true)
        let october = try #require(store.categorySummary("Groceries", side: .expenses, month: "2025-10",
                                                         language: .english))
        // Five months now count: (100 + 150 + 120 + 130 + 40) / 5 = 108.
        #expect(october.month == "October 2025" && october.comparison?.words == "€68 under the average of €108")
        let rows = store.differenceRows(category: "Groceries", side: .expenses)
        #expect(rows.rows.first?.month == "2025-11" && rows.rows.first?.differenceCents == nil)
    }

    @Test func oneAndTwoMonthsOfDataHaveNoComparisonAndNoDifferences() async throws {
        let all = AverageData.payments()
        let (_, two) = try await NumbersTest.store(all.filter { ["g8", "p8", "g9", "p9", "g10", "p10"].contains($0.id) })
        let september = try #require(two.categorySummary("Groceries", side: .expenses, month: "2025-09"))
        #expect(september.comparison == nil && september.average != nil, "two months: a baseline, no comparison")
        let twoRows = two.differenceRows(category: "Groceries", side: .expenses, language: .english)
        #expect(twoRows.rows.allSatisfy { $0.differenceCents == nil && $0.stroke == nil })
        #expect(twoRows.rows.map(\.amountText) == ["€40", "€130", "€120"], "amounts still show")
        let (_, one) = try await NumbersTest.store(all.filter { ["g9", "p9", "g10", "p10"].contains($0.id) })
        let only = try #require(one.categorySummary("Groceries", side: .expenses, month: "2025-09"))
        #expect(only.comparison == nil && only.average == nil)
        #expect(one.differenceRows(category: "Groceries", side: .expenses).rows.allSatisfy { $0.differenceCents == nil })
    }
}
