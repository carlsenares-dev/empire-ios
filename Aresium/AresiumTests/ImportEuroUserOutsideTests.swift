import Foundation
import Testing
@testable import Aresium

/// Someone in Germany who adds up in euros and imports files Aresium recognises: no window ever, and exactly the files' bookings.
/// The files are the made-up ones in `Engine/`; their bookings are written out here by hand.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportEuroUserOutsideTests {
    private typealias T = HomeTest

    nonisolated struct Known: Sendable, CustomTestStringConvertible {
        let name: String, account: String
        let lines: [String]
        var testDescription: String { name }
    }

    private nonisolated static let dkb = ["2025-02-03 1800 EUR", "2025-02-04 -1000 EUR", "2025-02-06 -40.5 EUR"]
    nonisolated static let files = [
        Known(name: "vrbank.csv", account: "bank:volksbank:VR Bank", lines: ["2025-02-03 -12.34 EUR", "2025-02-05 23.45 EUR"]),
        Known(name: "camt.xml", account: "", lines: ["2025-02-03 -12.34 EUR", "2025-02-05 23.45 EUR"]),
        Known(name: "paypal.csv", account: "paypal", lines: ["2025-02-03 -20 EUR", "2025-02-03 20 EUR", "2025-02-04 3.5 EUR"]),
        Known(name: "dkb.csv", account: "iban:DE09000000000000000001", lines: dkb),
        Known(name: "xlsx-dkb.xlsx", account: "iban:DE09000000000000000001", lines: dkb),
        Known(name: "zip-camt.zip", account: "iban:DE57000000000000000010", lines: ["2025-10-14 -12.3 EUR", "2025-10-15 34.56 EUR", "2025-10-16 -7.89 EUR"]),
    ]

    @Test(arguments: files, [nil, "EUR"] as [String?]) func aKnownFileAsksNothing(_ known: Known, home: String?) async throws {
        try await T.open("DE") {
            let desk = try await OutsideDesk.open(home), file = try PhoneTest.fixture(known.name)
            for round in 0..<3 {
                await desk.give(file)
                #expect(desk.imports.question == nil && !desk.imports.canRetry)
                let result = try #require(desk.result(of: known.name))
                // The ZIP has one booking in two of its files.
                #expect(result.added == (round == 0 ? known.lines.count : 0))
                #expect(try await desk.lines() == known.lines)
            }
            #expect(try await desk.phone.ledger.homeCurrency() == .euro)
            #expect(try await desk.phone.ledger.accounts().count == 1)
            if !known.account.isEmpty { #expect(Set(try await desk.homes().values) == [known.account]) }
            #expect(try await desk.phone.ledger.layouts().isEmpty)
        }
    }

    /// All of them together, in any order, and once more: still no window, and each account has its own bookings.
    @Test(arguments: [[0, 1, 2, 3, 4, 5], [5, 4, 3, 2, 1, 0], [4, 2, 0, 5, 1, 3]]) func allTogether(order: [Int]) async throws {
        try await T.open("DE") {
            let desk = try await OutsideDesk.open(nil), known = order.map { Self.files[$0] }
            for _ in 0..<2 {
                await desk.give(try known.map { try PhoneTest.fixture($0.name) })
                #expect(desk.imports.question == nil && !desk.imports.canRetry)
            }
            for file in Self.files where !file.account.isEmpty {
                #expect(try await desk.lines(in: file.account) == file.lines, "\(file.name)")
            }
            // The table and the workbook are one account's.
            #expect(try await desk.lines().count == 13)
        }
    }

    /// The same person with a table of their own, whose columns are saved and which states its currency.
    @Test func aSavedTableAsksNothing() async throws {
        try await T.open("DE") {
            let desk = try await OutsideDesk.open("EUR", layouts: [OutsideFiles.layout()])
            let bookings = [OutsideBooking("2025-03-02", -500, "Quarz Kiosk", "Snack", "EUR"), OutsideBooking("2025-03-04", -250, "Tavrix", "Pen", "EUR")]
            for part in [[bookings[0]], bookings, [bookings[1]]] {
                await desk.give(OutsideFiles.table(part))
                #expect(desk.imports.question == nil && !desk.imports.canRetry)
            }
            #expect(try await desk.lines() == bookings.lines())
            #expect(try await desk.phone.ledger.accounts().count == 1)
        }
    }

    /// Pounds, dollars and back in Settings leave a euro store as it was: its files are found again without a question.
    @Test func afterATripThroughPounds() async throws {
        try await T.open("DE") {
            let desk = try await OutsideDesk.open("EUR"), file = try PhoneTest.fixture("vrbank.csv")
            await desk.give(file)
            let before = try await desk.phone.export()
            for home in [T.pounds, T.dollars, .euro] { _ = try await desk.phone.setHomeCurrency(home) }
            #expect(try await desk.phone.export() == before)
            await desk.give(file)
            #expect(desk.imports.question == nil && desk.result(of: file.name)?.added == 0)
        }
    }
}
