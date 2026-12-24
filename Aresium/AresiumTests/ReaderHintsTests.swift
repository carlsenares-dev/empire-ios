import Foundation
import Testing
@testable import Aresium

/// How the iPhone's region decides a bank file that can be read two ways. Every file is made up and read by the real engine.
@MainActor
@Suite(.ownHomeCurrency)
struct ReaderHintsTests {
    private typealias T = HomeTest
    private typealias Q = ImportQuestionTests

    /// Two days that read either way.
    private static let slashes = ImportFile(name: "fictional.csv", data: Data("""
        Date,Name,Amount
        01/02/2026,Fictional Shop,-1.50
        03/04/2026,Fictional Cafe,-2.50

        """.utf8))

    // MARK: from the region

    @Test(arguments: [
        ("en_GB", "GBP", ReaderHints(dateOrder: .dmy, decimalMark: ".")), ("de_GB", "GBP", ReaderHints(dateOrder: .dmy, decimalMark: ".")),
        ("en_US", "USD", ReaderHints(dateOrder: .mdy, decimalMark: ".")), ("de_US", "USD", ReaderHints(dateOrder: .mdy, decimalMark: ".")),
        ("de_DE", "EUR", nil), ("en_DE", "EUR", nil), ("fr_FR", "EUR", nil), ("ja_JP", "JPY", nil), ("en_CA", "CAD", nil),
    ] as [(String, String, ReaderHints?)])
    func theRegionDecidesNotTheLanguage(locale: String, currency: String, hints: ReaderHints?) async throws {
        let region = try #require(Locale(identifier: locale).region)
        try await T.open(region.identifier) {
            for language in [AppLanguage.english, .german] {
                let options = AppLanguage.$scoped.withValue(language) { ReadBasis().options() }
                #expect(options == ReaderOptions(defaultCurrency: currency, hints: hints), "\(locale), app in \(language)")
            }
        }
    }

    @Test func aBasisCarriesTheAnswers() {
        let basis = ReadBasis(counted: T.pounds, hints: ReaderHints(dateOrder: .dmy, decimalMark: "."))
        #expect(basis.options(rows: "SEK", dateOrder: .mdy)
                == ReaderOptions(defaultCurrency: "GBP", assumedCurrency: "SEK",
                                 hints: ReaderHints(dateOrder: .dmy, decimalMark: "."), answeredDateOrder: .mdy))
    }

    @Test(arguments: [("GB", "DD/MM/YYYY", "2026-02-01"), ("US", "MM/DD/YYYY", "2026-01-02")])
    func anUnclearDateStartsTheRegionsWay(region: String, format: String, day: String) async throws {
        try await T.open(region) {
            let phone = try await PhoneTest.backend()
            let asked = try #require(try await phone.importFiles([Self.slashes]).first)
            let first = try #require(asked.readings.first)
            #expect(first.layout.dateFormat == format && first.preview.first?.day == day)
            #expect(asked.readings.contains { $0.reason == .dateFormat && $0.layout.dateFormat != format }, "the other way stays")
        }
    }

    // MARK: a German region

    @Test func aGermanFileUnderAGermanRegionReadsAsBefore() async throws {
        try await T.open("DE") {
            let phone = try await PhoneTest.backend(), file = FileCheckTests.cardFile
            let plain = ReaderOptions(defaultCurrency: "EUR")
            let asked = try #require(try await phone.importFiles([file]).first)
            #expect(asked.readings == (try await phone.engine.readings(file.data, layouts: [], options: plain)))
            #expect(asked.layoutGuess == (try await phone.engine.readBankFile(file.data, layouts: [], options: plain).needsLayout))
            #expect(asked.readings.map(\.reason) == [nil, .dateFormat, .invertSign, .counterpartyText])
            #expect(asked.readings.first?.preview.map(\.day) == ["2025-04-03", "2025-04-05", "2025-04-07"])
            #expect(asked.readings.first?.layout.numberFormat == "de")
        }
    }

    // MARK: every read

    /// The bundled engine, with a version that lists the options each file was read with.
    private static func watchedEngine() throws -> AresiumEngine {
        let url = try #require(Bundle.main.url(forResource: "aresium-engine", withExtension: "js"))
        return try AresiumEngine(script: String(contentsOf: url, encoding: .utf8) + """

        (() => {
          const real = globalThis.AresiumEngine, reads = [], watched = { ...real };
          for (const name of ["readBankFile", "readCsv", "readingsOfUnknownFile"]) {
            watched[name] = (...input) => { reads.push({ name, options: input[2] ?? {} }); return real[name](...input); };
          }
          Object.defineProperty(watched, "version", { get: () => JSON.stringify(reads) });
          globalThis.AresiumEngine = watched;
        })();
        """)
    }

    private nonisolated struct Read: Decodable {
        struct Options: Decodable, Equatable {
            struct Hints: Decodable, Equatable, Sendable { var dateOrder: String?, decimalMark: String? }
            var defaultCurrency: String?, assumedCurrency: String?, hints: Hints?, answeredDateOrder: String?
        }
        let name: String
        let options: Options
    }

    /// The first reading of an unknown table, its readings, the reading for a changed currency, the save, and the look for
    /// a recognised bank's account.
    @Test(arguments: [("GB", Read.Options.Hints(dateOrder: "dmy", decimalMark: ".")), ("DE", nil)]
        as [(String, Read.Options.Hints?)])
    private func everyReadOfAFileGetsTheSameHints(region: String, hints: Read.Options.Hints?) async throws {
        try await T.open(region) {
            let engine = try Self.watchedEngine()
            let phone = try await PhoneCountingTests.backend(engine: engine)
            var attempt = ImportAttempt(file: Self.slashes)
            let asked = try #require(try await phone.importFiles(attempts: [attempt]).first)
            attempt.basis = asked.basis
            let layout = try #require(asked.readings.first?.layout)
            _ = try await phone.answer(for: attempt, assuming: "SEK", layout: layout)
            attempt.choice = ImportChoice(rows: "SEK", layout: layout)
            attempt = try await phone.confirming(attempt)
            #expect(try await phone.importFiles(attempts: [attempt]).first?.added == 2)

            // The amounts of a recognised bank are unclear: its account is looked up with one more read.
            let bank = Q.bank([("1,200", ""), ("13,00", "")])
            let unclear = try #require(try await phone.importFiles(attempts: [
                ImportAttempt(file: bank, choice: ImportChoice(rows: "NOK"))]).first)
            #expect(unclear.layoutGuess != nil && unclear.askedAccount != nil)

            let reads = try JSONDecoder().decode([Read].self, from: Data(try await engine.version().utf8))
            #expect(reads.count { $0.name == "readBankFile" } == 6 && reads.count { $0.name == "readingsOfUnknownFile" } == 2)
            #expect(reads.allSatisfy { $0.options.hints == hints && $0.options.answeredDateOrder == nil })
            let home = region == "GB" ? "GBP" : "EUR"
            #expect(reads.prefix(2).allSatisfy { $0.options.defaultCurrency == home && $0.options.assumedCurrency == nil })
            #expect(reads.suffix(3).allSatisfy { $0.options.assumedCurrency == "NOK" }, "the account's look too")
        }
    }

    // MARK: a column picked by hand

    /// "-1,200" under a heading that names no currency: nothing guesses the amounts, and the picked column still counts
    /// them right.
    @Test func anAmountPickedByHandTakesTheFilesNumbers() async throws {
        try await T.open("GB") {
            let phone = try await PhoneTest.backend()
            let file = ImportFile(name: "fictional.csv", data: Data("""
                Date,Name,Reference,Amount
                01/12/2026,Fictional Shop,A1,"-1,200"
                14/12/2026,Fictional Cafe,A2,-35
                15/12/2026,Fictional Cafe,A3,-7

                """.utf8))
            let asked = try #require(try await phone.importFiles([file]).first)
            let guess = try #require(asked.layoutGuess)
            #expect(guess.layout == nil && guess.numberFormat == "en" && asked.readings.isEmpty)
            var draft = LayoutDraft(guess: guess)
            #expect(draft.numberFormat == "en")
            draft.choose(.date, column: 0)
            draft.choose(.amount, column: 3)
            let layout = try #require(draft.layout)
            let saved = try #require(try await phone.importFiles(attempts: [
                try await phone.confirming(ImportAttempt(file: file, choice: ImportChoice(rows: "GBP", layout: layout)))]).first)
            #expect(saved.added == 3 && !saved.failed)
            #expect(Set(try await phone.ledger.payments().map(\.amount)) == ["-1200.00", "-35.00", "-7.00"])
        }
    }

    @Test func aGermanAmountPickedByHandKeepsItsComma() async throws {
        try await T.open("DE") {
            let file = Q.table(["01.12.2026;Fiktiv Laden;Eins;-1.200", "14.12.2026;Fiktiv Laden;Zwei;-35",
                                "15.12.2026;Fiktiv Laden;Drei;-7"], header: "Datum;Name;Zweck;Umsatz")
            let asked = try #require(try await PhoneTest.backend().importFiles([file]).first)
            let guess = try #require(asked.layoutGuess)
            #expect(guess.layout == nil && guess.numberFormat == "de" && LayoutDraft(guess: guess).numberFormat == "de")
        }
    }

    /// What a guess without a layout and without a word about its numbers starts with.
    @Test func withoutAWordTheCheckStartsWithTheComma() {
        var guess = LayoutGuess(layout: nil, confidence: 0, unsure: [], missing: ["amount"], separator: ";",
                                header: ["Datum", "Umsatz"], headerRow: 0, columns: [], preview: [])
        #expect(LayoutDraft(guess: guess).numberFormat == "de")
        guess.numberFormat = "en"
        #expect(LayoutDraft(guess: guess).numberFormat == "en")
    }
}
