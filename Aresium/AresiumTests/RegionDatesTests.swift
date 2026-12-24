import Foundation
import Testing
@testable import Aresium

/// Dates on a phone in the United States are American; in every other region English stays British, and German is the
/// same everywhere. Numbers and amounts are the same in every region.
@MainActor
struct RegionDatesTests {
    /// One text of a screen, as it reads with British dates, with American ones and in German.
    struct Case {
        let name: String
        let british: String, american: String, german: String
        let make: @MainActor (AppLanguage) throws -> String
    }

    private static let others: [Locale.Region] = [.unitedKingdom, .ireland, .australia, .newZealand, .canada, .germany]

    private static func at<Value>(_ region: Locale.Region, _ make: () throws -> Value) rethrows -> Value {
        try AppLanguage.$scopedRegion.withValue(region, operation: make)
    }

    /// The text with plain spaces: the no-break, thin and narrow ones have a test of their own.
    private static func plain(_ text: String) -> String {
        ["\u{a0}", "\u{202f}", "\u{2009}"].reduce(text) { $0.replacingOccurrences(of: $1, with: " ") }
    }

    private static func imported(_ instant: String) throws -> LedgerImport {
        LedgerImport(id: UUID(), account: "fictional-bank", fileName: "fictional.csv",
                     importedAt: try #require(ISO8601DateFormatter().date(from: instant)),
                     earlier: false, newCount: 1, alreadyCount: 0, markedCount: 0)
    }

    private static let berlin = TimeZone(identifier: "Europe/Berlin")!

    /// Two imports in one minute: their names say the time and the number too.
    private static func twins(_ text: (ImportNames, LedgerImport) -> String) throws -> String {
        let first = try imported("2025-11-14T16:52:01Z"), second = try imported("2025-11-14T16:52:07Z")
        return text(ImportNames([first, second], timeZone: berlin), second)
    }

    /// The days of an imported file's payments.
    private static func days(_ first: String, _ last: String, language: AppLanguage) throws -> String {
        let record = try imported("2026-12-01T12:00:00Z")
        let entry = ImportListEntry(record: record, accountName: "", firstDay: first, lastDay: last, openMarks: 0)
        return try #require(ImportPresentation.range(entry, language: language))
    }

    private static let now = WidgetFormatting.date("2026-11-24")!
    private static let november20 = ReceiptDay.date("2026-11-20")!

    private static let cases: [Case] = [
        Case(name: "a payment's page", british: "Friday, 20 November 2026", american: "Friday, November 20, 2026",
             german: "Freitag, 20. November 2026") {
            try #require(PaymentWording.date("2026-11-20", language: $0)) },
        Case(name: "a fixed cost's last payment", british: "last 1 Nov", american: "last Nov 1",
             german: "zuletzt am 1. Nov.") {
            FixedCostWording.last("2026-11-01", referenceDay: "2026-11-24", language: $0) },
        Case(name: "a fixed cost's next payment", british: "next 3 Jan 2027", american: "next Jan 3, 2027",
             german: "nächste am 3. Jan. 2027") {
            FixedCostWording.nextDue("2027-01-03", referenceDay: "2026-11-24", language: $0) },
        Case(name: "a date on its own", british: "20 Nov 2026", american: "Nov 20, 2026", german: "20. Nov. 2026") {
            DayWording.short(november20, language: $0) },
        Case(name: "a range of months", british: "Apr – Dec 2026", american: "Apr – Dec 2026", german: "Apr.–Dez. 2026") {
            DayWording.months("2026-04", "2026-12", language: $0) },
        Case(name: "a day's heading", british: "Monday 14 December", american: "Monday, December 14",
             german: "Montag, 14. Dezember") { MonthPagesWording.dayHeading("2026-12-14", language: $0) },
        Case(name: "a day's page", british: "14 December 2026", american: "December 14, 2026",
             german: "14. Dezember 2026") {
            MonthPagesWording.date("2026-12-14", language: $0) },
        Case(name: "a payment's row", british: "14 Dec, Groceries", american: "Dec 14, Groceries",
             german: "14. Dez., Groceries") {
            MonthPagesWording.datedLine("2026-12-14", listLine: "Groceries", language: $0) },
        Case(name: "summed payments", british: "4 – 28 Nov", american: "Nov 4 – 28", german: "4.–28. Nov.") {
            SumWording.days(from: "2026-11-04", to: "2026-11-28", language: $0) },
        Case(name: "a day in the graph", british: "Thu 1 Oct", american: "Thu, Oct 1", german: "Do. 1. Okt.") {
            try #require(ChartReading.dayTitles(month: "2026-10", count: 31, language: $0).first) },
        Case(name: "the accounts' day", british: "2 December", american: "December 2", german: "2. Dezember") {
            AccountsPage.day("2026-12-02", language: $0) },
        Case(name: "the accounts' short day", british: "2 Dec", american: "Dec 2", german: "2. Dez.") {
            AccountsPage.shortDay("2026-12-02", language: $0) },
        Case(name: "a balance's question", british: "Replace the balance of 1 October 2025 (€50.00)?",
             american: "Replace the balance of October 1, 2025 (€50.00)?",
             german: "Den Kontostand vom 1. Oktober 2025 (50,00 €) ersetzen?") {
            TypedBalanceModel.replaceQuestion(TypedBalance(day: "2025-10-01", cents: 5_000), home: .euro, language: $0) },
        Case(name: "cash", british: "the withdrawal of 18 Oct", american: "the withdrawal of Oct 18",
             german: "der Abhebung vom 18. Okt.") {
            CashWording.source(kind: .withdrawal, date: "2026-10-18", language: $0) },
        Case(name: "a receipt", british: "19 Dec 2026", american: "Dec 19, 2026", german: "19. Dez. 2026") {
            ReceiptPageWording.shortDate("2026-12-19", language: $0) },
        Case(name: "a name found", british: "12 payments, 14 Oct", american: "12 payments, Oct 14",
             german: "12 Buchungen, 14. Okt.") {
            SearchPage.line(count: 12, newestDate: "2026-10-14", category: "", now: now, language: $0) },
        Case(name: "money paid back", british: "29 Oct 2025", american: "Oct 29, 2025", german: "29. Okt. 2025") {
            PaybackWording.day("2025-10-29", now: now, language: $0) },
        Case(name: "an import", british: "Import 14 Nov 2025, 17:52 (2)", american: "Import Nov 14, 2025, 5:52 PM (2)",
             german: "Import 14. Nov. 2025, 17:52 (2)") { language in
            try twins { $0.title($1, language: language) } },
        Case(name: "a payment's import", british: "From the 2nd import at 17:52 on 14 Nov 2025",
             american: "From the 2nd import at 5:52 PM on Nov 14, 2025",
             german: "Aus dem 2. Import um 17:52 am 14. Nov. 2025") { language in
            try twins { $0.source($1, language: language) } },
        Case(name: "a file's days", british: "4 Oct 2025 – 28 Nov 2026", american: "Oct 4, 2025 – Nov 28, 2026",
             german: "4. Okt. 2025 – 28. Nov. 2026") { try days("2025-10-04", "2026-11-28", language: $0) },
        Case(name: "a file's one day", british: "4 Oct 2025", american: "Oct 4, 2025", german: "4. Okt. 2025") {
            try days("2025-10-04", "2025-10-04", language: $0) },
        Case(name: "a payment in the file check", british: "3 Oct 2025", american: "Oct 3, 2025", german: "3. Okt. 2025") {
            PreviewPayment(BankTxn(externalId: "p", bookingDate: "2025-10-03", amount: "-4.00", currency: "EUR",
                                   description: "Fictional purchase"), language: $0).date },
        Case(name: "the widget", british: "up to 3 Dec", american: "up to Dec 3", german: "bis 3. Dez.") { language in
            try AppLanguage.$scoped.withValue(language) { try #require(WidgetFormatting.freshness("2026-12-03")) } },
        Case(name: "the widget's last data", british: "last data 3 Dec", american: "last data Dec 3",
             german: "letzte Daten 3. Dez.") { language in
            try AppLanguage.$scoped.withValue(language) { try #require(WidgetFormatting.lastData("2026-12-03")) } },
        Case(name: "a month", british: "December 2026", american: "December 2026", german: "Dezember 2026") {
            MonthRoot.title("2026-12", language: $0) },
    ]

    @Test func englishDatesAreAmericanInTheUnitedStates() throws {
        for one in Self.cases {
            let text = try Self.at(.unitedStates) { try one.make(.english) }
            #expect(Self.plain(text) == one.american, "\(one.name)")
        }
    }

    @Test func englishDatesStayBritishInEveryOtherRegion() throws {
        for region in Self.others {
            for one in Self.cases {
                let text = try Self.at(region) { try one.make(.english) }
                #expect(Self.plain(text) == one.british, "\(one.name), \(region.identifier)")
            }
        }
    }

    @Test func germanDatesAreTheSameInEveryRegion() throws {
        for region in Self.others + [.unitedStates] {
            for one in Self.cases {
                let text = try Self.at(region) { try one.make(.german) }
                #expect(Self.plain(text) == one.german, "\(one.name), \(region.identifier)")
            }
        }
    }

    /// An American date stays on one line as the others do; on a payment's page the year may take the next line.
    @Test func anAmericanDateNeverBreaksInside() {
        Self.at(.unitedStates) {
            #expect(DayWording.short(Self.november20, language: .english) == "Nov\u{a0}20,\u{a0}2026")
            #expect(MonthPagesWording.dayHeading("2026-12-14", language: .english) == "Monday, December\u{a0}14")
            #expect(PaymentWording.date("2026-11-20", language: .english) == "Friday, November\u{a0}20, 2026")
            #expect(FixedCostWording.last("2026-11-01", referenceDay: "2026-11-24", language: .english) == "last Nov\u{a0}1")
        }
    }

    /// The clock and the week's first day, which the date and time pickers take from the locale, follow the region too.
    @Test func theClockAndTheWeekFollowTheRegion() throws {
        let record = try Self.imported("2026-12-19T12:00:00Z")          // the 19th in every time zone a test runs in
        let american = Self.at(.unitedStates) { Self.plain(ImportPresentation.imported(record, language: .english)) }
        let british = Self.at(.australia) { Self.plain(ImportPresentation.imported(record, language: .english)) }
        #expect(american.hasPrefix("Imported Dec 19, 2026 at ") && american.hasSuffix("M"), "\(american)")
        #expect(british.hasPrefix("Imported 19 Dec 2026 at ") && !british.hasSuffix("M"), "\(british)")

        let us = Self.at(.unitedStates) { AppLanguage.english.locale }
        let uk = Self.at(.canada) { AppLanguage.english.locale }
        #expect(us.hourCycle == .oneToTwelve && us.firstDayOfWeek == .sunday)
        #expect(uk.hourCycle == .zeroToTwentyThree && uk.firstDayOfWeek == .monday)
    }

    /// Without a region set by a test it is the phone's, the one chosen in iOS and not the language's: an American
    /// English on a phone in Germany.
    @Test func theRegionIsThePhones() {
        let american = Locale.current.region == .unitedStates
        #expect(AppLanguage.english.locale.identifier == (american ? "en_US" : "en_GB"))
        #expect(Locale(identifier: "en_US@rg=dezzzz").region == .germany)
        #expect(Locale(identifier: "en_DE").region == .germany)
    }

    /// Every number and amount the app writes, with American dates and with British ones.
    @Test(arguments: [AppLanguage.english, .german])
    func numbersAndAmountsAreTheSameInEveryRegion(language: AppLanguage) {
        func written() -> [String] {
            let values = [0, 0.005, 0.5, 1, 12.345, 99.5, 1_234.5, 12_345.67, 1_234_567.89, 2_345_678_901.2]
            var all: [String] = []
            for value in values {
                for currency in HomeCurrency.all {
                    all += [Money.total(value, currency: currency, language: language),
                            Money.precise(-value, currency: currency, language: language),
                            Money.signedTotal(-value, currency: currency, language: language),
                            Money.transaction(value, currency: currency, language: language),
                            ShortAmount.parts(value, currency: currency, language: language).text,
                            ReceiptAmount.field(value, currency: currency, language: language)]
                }
                for code in ["EUR", "USD", "JPY", "GBP", "CAD", "KWD", "XYZ", "no code"] {
                    all += [ReceiptAmount.foreignAsPrinted(value, currency: code, language: language),
                            ForeignMoney.signed(-value, code: code, language: language),
                            ForeignMoney.amount(Decimal(value), code: code, language: language)]
                }
                all += [value.formatted(.number.locale(language.locale)),
                        value.formatted(.percent.locale(language.locale)), language.string("\(Int(value)) payments")]
            }
            return all + [ExpenseShares.label(1, of: 3, language: language), ExpenseShares.note(language: language)]
        }
        let american = Self.at(.unitedStates, written), british = Self.at(.unitedKingdom, written)
        for (one, other) in zip(american, british) where one != other {
            Issue.record("\(one) in the United States, \(other) elsewhere")
        }
        #expect(american.count == british.count)
        let dollars = Self.at(.unitedStates) { ReceiptAmount.foreignAsPrinted(25, currency: "USD", language: .english) }
        #expect(dollars == "US$25.00")
    }
}
