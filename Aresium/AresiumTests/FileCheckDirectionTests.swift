import Foundation
import Testing
@testable import Aresium

/// The question under an unknown file's payments when most of them would count as money in. Every file is made up and read by
/// the real engine.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct FileCheckDirectionTests {
    private static let old = "Does this look right?"
    /// The old question with what is said before it.
    private static func said(_ example: String? = nil) -> String {
        "Most payments in this file would count as money coming in\(example.map { ", for example \($0)" } ?? ""). \(old)"
    }
    /// A card whose purchases have no minus: 13 purchases over 743.65, and 500.00 paid to the card.
    private static let purchases = [("02", "SUPERMARKET", 5420), ("03", "COFFEE BAR", 475), ("05", "FUEL STOP", 3890), ("07", "BOOKSHOP", 2199),
                                    ("09", "PHARMACY", 1260), ("11", "CINEMA", 1800), ("13", "HOTEL", 22000), ("15", "TRAIN", 6400),
                                    ("17", "RESTAURANT", 7125), ("19", "HARDWARE STORE", 8310), ("21", "FLOWERS", 2950), ("23", "SHOES", 9999),
                                    ("26", "BAKERY", 2537)]
    private static let card = table(purchases.map { ("2026-03-" + $0.0, $0.1, $0.2) } + [("2026-03-28", "PAYMENT THANK YOU", -50_000)])

    /// A table no bank of the engine's has.
    private static func table(_ rows: [(day: String, name: String, cents: Int)], more: [String] = []) -> ImportFile {
        lines("Date,Description,Amount", rows.map { "\($0.day),\($0.name),\(amount($0.cents))" } + more)
    }

    private static func lines(_ header: String, _ rows: [String]) -> ImportFile {
        ImportFile(name: "Fictional.csv", data: Data(([header] + rows).joined(separator: "\n").appending("\n").utf8))
    }

    private static func amount(_ cents: Int) -> String { (cents < 0 ? "-" : "") + String(format: "%d.%02d", abs(cents) / 100, abs(cents) % 100) }

    private func open(_ file: ImportFile, home: String = "USD") async throws -> (OutsideDesk, FileCheckModel) {
        let desk = try await OutsideDesk.open(home)
        await desk.give(file)
        let window = try await desk.window()
        #expect(window.step == .reading(0))
        return (desk, window)
    }

    /// The question as the window asks it.
    private func asked(_ window: FileCheckModel, _ language: AppLanguage = .english) -> String {
        FileCheckWording.asks(window.mostlyIncoming, home: window.currency.total, language: language)
    }

    @Test func aCardWhosePurchasesHaveNoMinusIsNamedAndNoTurnsIt() async throws {
        let (desk, window) = try await open(Self.card)
        // The largest of all of them, not of the three that are shown.
        #expect(!window.payments.contains { $0.name == "HOTEL" })
        #expect(asked(window) == Self.said("$220.00 (HOTEL)"))

        window.no()
        #expect(asked(window) == Self.old, "nothing is said about it until it is read")
        await window.settled()
        #expect(window.reading?.reason == .invertSign)
        #expect(asked(window) == Self.old)
        try await desk.yes(window)
        let month = try #require(try await desk.phone.dashboard().byMonth["2026-03"])
        #expect(abs(month.expense - 743.65) < 0.001)
        #expect(try await desk.payments().count { $0.amountValue < 0 } == 13)
    }

    @Test func anOrdinaryAccountIsAskedAsBefore() async throws {
        let (_, window) = try await open(Self.table([("2026-03-02", "EMPLOYER", 210_000), ("2026-03-14", "SUPERMARKET", -5420),
                                                     ("2026-03-16", "CINEMA", -1800), ("2026-03-20", "RENT", -90_000)]))
        #expect(window.mostlyIncoming == nil && asked(window) == Self.old)
    }

    @Test func twoPaymentsAreTooFew() async throws {
        let (_, window) = try await open(Self.table([("2026-03-14", "SUPERMARKET", 5420), ("2026-03-16", "CINEMA", 1800)]))
        #expect(window.payments.allSatisfy { !$0.amount.hasPrefix("-") } && asked(window) == Self.old)
        // One more is enough.
        let (_, three) = try await open(Self.table([("2026-03-14", "SUPERMARKET", 5420), ("2026-03-16", "CINEMA", 1800), ("2026-03-17", "BAKERY", -300)]))
        #expect(asked(three) == Self.said("$54.20 (SUPERMARKET)"))
    }

    @Test func asManyInAsOutIsAskedAsBefore() async throws {
        let (_, window) = try await open(Self.table([("2026-03-02", "EMPLOYER", 210_000), ("2026-03-14", "SUPERMARKET", -5420),
                                                     ("2026-03-16", "CINEMA", -1800), ("2026-03-20", "REFUND", 90_000)]))
        #expect(asked(window) == Self.old)
    }

    /// A savings account: that is right, and Yes imports it.
    @Test func onlyInterestIsAskedAboutAndImported() async throws {
        let (desk, window) = try await open(Self.table([("2026-01-31", "INTEREST", 412), ("2026-02-28", "INTEREST", 398), ("2026-03-31", "INTEREST", 431)]))
        #expect(asked(window) == Self.said("$4.31 (INTEREST)"))
        #expect(window.canConfirm)
        try await desk.yes(window)
        #expect(try await desk.lines() == ["2026-01-31 4.12 USD", "2026-02-28 3.98 USD", "2026-03-31 4.31 USD"])
    }

    @Test func paymentsThatAreNotBookedDontTipTheCount() async throws {
        let booked = ["2026-03-14,SUPERMARKET,-54.20,Posted", "2026-03-16,CINEMA,-18.00,Posted", "2026-03-20,REFUND,12.00,Posted"]
        let pending = (21...24).map { "2026-03-\($0),HOTEL,220.00,Pending" }
        let (_, window) = try await open(Self.lines("Date,Description,Amount,Status", booked + pending))
        #expect(window.question?.payments == 3 && asked(window) == Self.old)
        // With most of the booked ones coming in, the example is one of those.
        let (_, more) = try await open(Self.lines("Date,Description,Amount,Status", booked + pending + ["2026-03-25,SALARY,90.00,Posted", "2026-03-26,GIFT,30.00,Posted"]))
        #expect(more.question?.payments == 5 && asked(more) == Self.said("$90.00 (SALARY)"))
        // Booked, they do.
        let (_, all) = try await open(Self.lines("Date,Description,Amount,Status", booked + pending.map { $0.replacing("Pending", with: "Posted") }))
        #expect(all.question?.payments == 7 && asked(all) == Self.said("$220.00 (HOTEL)"))
    }

    @Test func withoutNamesTheSentenceIsShort() async throws {
        let (_, window) = try await open(Self.lines("Date,Description,Amount", ["2026-03-14,,54.20", "2026-03-16,,18.00", "2026-03-20,,220.00"]))
        #expect(window.mostlyIncoming != nil)
        #expect(asked(window) == Self.said())
        #expect(asked(window, .german) == "Die meisten Buchungen in dieser Datei würden als Geldeingang zählen. Sieht das richtig aus?")
        // The largest that has a name is the example, though one without is larger.
        let (_, one) = try await open(Self.lines("Date,Description,Amount", ["2026-03-14,SUPERMARKET,54.20", "2026-03-16,CINEMA,18.00", "2026-03-20,,220.00"]))
        #expect(asked(one) == Self.said("$54.20 (SUPERMARKET)"))
    }

    @Test func inGermanAndInAnotherCurrency() async throws {
        let (_, window) = try await open(Self.card)
        #expect(asked(window, .german) == "Die meisten Buchungen in dieser Datei würden als Geldeingang zählen, zum Beispiel 220,00\u{a0}$ (HOTEL). Sieht das richtig aus?")
        // An amount no total counts has its code, as in the rows.
        window.changeRows(to: "CHF")
        await window.settled()
        #expect(asked(window) == Self.said("CHF\u{a0}220.00 (HOTEL)"))
    }

    /// Another account for the same payments: the question doesn't change on the way.
    @Test func itStaysWhileTheSamePaymentsAreAskedAboutAgain() async throws {
        let (_, window) = try await open(Self.card)
        let question = asked(window)
        #expect(question == Self.said("$220.00 (HOTEL)"))
        window.changeAccount(to: .new("Fictional card"))
        #expect(!window.canConfirm && asked(window) == question)
        await window.settled()
        #expect(window.canConfirm && asked(window) == question)
    }

    // MARK: what the sentence must not do

    /// The dates can be read two ways, and money comes in either way: a Yes to the sentence alone would say nothing about the day.
    @Test func everySuggestionStillAsksWhetherItLooksRight() async throws {
        try await HomeTest.open("US") {
            let (_, window) = try await open(Self.lines("Date,Description,Amount", ["03/04/2026,ACME,500.00", "03/05/2026,BONUS,20.00", "03/06/2026,CAFE,-7.00"]))
            #expect(window.payments.map(\.day) == ["2026-03-04", "2026-03-05", "2026-03-06"] && asked(window) == Self.said("$500.00 (ACME)"))
            window.no()
            await window.settled()
            #expect(window.payments.map(\.day) == ["2026-04-03", "2026-05-03", "2026-06-03"] && asked(window) == Self.said("$500.00 (ACME)"))
            window.back()
            await window.settled()
            #expect(window.step == .reading(0) && asked(window) == Self.said("$500.00 (ACME)"))
            while window.reading != nil, window.reading?.reason != .invertSign { window.no(); await window.settled() }
            #expect(window.reading?.reason == .invertSign && asked(window) == Self.old)
        }
    }

    /// Nothing of a refused file is imported, so nothing of it would count.
    @Test func aRefusedFileSaysOnlyWhy() async throws {
        let (_, window) = try await open(Self.table([("2026-03-01", "ACME", 50_000), ("2026-03-02", "BONUS", 2000), ("2026-03-03", "CAFE", -700)],
                                                    more: ["2026-03-04,EXTRA,"]))
        #expect(window.problem?.contains("Nothing was imported") == true)
        #expect(window.mostlyIncoming == nil && asked(window) == Self.old)
        let columns = try await columnCheck(window)
        #expect(columns.previewProblem?.contains("Nothing was imported") == true)
        #expect(columns.question.map { $0.mostlyIncoming == nil } == true)
    }

    @Test func aLongNameIsCut() async throws {
        let long = String(repeating: "W", count: 900), whole = String(repeating: "M", count: 40)
        let (_, window) = try await open(Self.table([("2026-03-01", "A", 100), ("2026-03-02", "B", 200), ("2026-03-03", long, 300)]))
        #expect(asked(window).count < 160, "it stands over the buttons")
        #expect(asked(window) == Self.said("$3.00 (\(long.prefix(40))…)"))
        let (_, fits) = try await open(Self.table([("2026-03-01", "A", 100), ("2026-03-02", "B", 200), ("2026-03-03", whole, 300)]))
        #expect(asked(fits) == Self.said("$3.00 (\(whole))"))
    }

    // MARK: the column check

    private func columnCheck(_ window: FileCheckModel) async throws -> ColumnCheckModel {
        while window.step != .columns { try #require(window.canSayNo); window.no(); await window.settled() }
        #expect(window.mostlyIncoming == nil)
        return try #require(window.columns)
    }

    @Test func theColumnCheckKnowsItToo() async throws {
        let (_, window) = try await open(Self.card)
        let columns = try await columnCheck(window)
        #expect(columns.canImport && columns.question?.mostlyIncoming?.example?.name == "HOTEL")
        let (_, account) = try await open(Self.table([("2026-03-14", "SUPERMARKET", -5420), ("2026-03-16", "CINEMA", -1800), ("2026-03-20", "RENT", -90_000)]))
        #expect(try await columnCheck(account).question.map { $0.mostlyIncoming == nil } == true)
    }

    /// Another amount column can turn the payments, so what was said about the old one goes at once. Another account can't.
    @Test func anotherColumnTakesTheSentenceBack() async throws {
        let (_, window) = try await open(Self.lines("Date,Description,Amount,Other", ["2026-03-01,A,1.00,-1.00", "2026-03-02,B,2.00,-2.00", "2026-03-03,C,3.00,-3.00"]))
        let columns = try await columnCheck(window)
        #expect(columns.question?.mostlyIncoming?.example?.name == "C")
        columns.changeAccount(to: .new("Fictional card"))
        #expect(columns.isReading && columns.question?.mostlyIncoming?.example?.name == "C")
        await columns.settled()
        #expect(columns.question?.mostlyIncoming?.example?.name == "C")

        columns.choose(.amount, column: 3)
        #expect(columns.isReading && columns.question?.mostlyIncoming == nil)
        await columns.settled()
        #expect(columns.preview.map(\.amount) == ["-1.00", "-2.00", "-3.00"] && columns.question?.mostlyIncoming == nil)
        columns.choose(.amount, column: 2)
        await columns.settled()
        #expect(columns.question?.mostlyIncoming?.example?.name == "C")
    }
}
