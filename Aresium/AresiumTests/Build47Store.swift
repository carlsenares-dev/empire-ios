import Foundation
import SwiftData
import Testing
@testable import Aresium

/// A store in euros as build 47 left it, `Fixtures/ledger-v11.store`: what somebody has who updates. Its imports don't say
/// which account their file was for by itself. It was written once, by the app whose newest store version is 11 and whose
/// export schema is 13; `write` refuses in any other. Everything in it is made up.
@MainActor
enum Build47Store {
    typealias F = OutsideFiles
    typealias B = OutsideBooking

    static let file = EuroPathStore.folder.appending(path: "ledger-v11.store")
    /// The accounts of the statements for the second and the third bank below.
    nonisolated static let ibans = ["DE79000000000000000002", "DE09000000000000000001"]

    /// The banks whose tables are in it, each with bookings no other one has.
    nonisolated enum Bank: Int, CaseIterable, Sendable {
        /// Tables from January to March.
        case n26
        /// Tables from January to June, and a statement from March to June: the same payments in two accounts.
        case vr
        /// A table from January to March, and a statement from April to June.
        case c24
        /// A table without headings, in January.
        case bare

        /// `each`: how many a month, on its first days.
        func bookings(_ months: ClosedRange<Int>) -> [B] {
            let each = [10, 20, 10, 3][rawValue]
            return months.flatMap { month in
                (1...each).map { day in
                    B(String(format: "2026-%02d-%02d", month, day), -(rawValue * 100_000 + month * 1_000 + day * 10 + rawValue),
                      "Quarz Laden \(rawValue)\(day)", "Einkauf \(month)", "EUR")
                }
            }
        }

        /// As its bank exports them, without an account number.
        func table(_ bookings: [B], name: String) -> ImportFile {
            switch self {
            case .n26: Build47Store.n26(bookings, name: name)
            case .vr: F.bank(bookings, name: name)
            case .c24: Build47Store.c24(bookings, name: name)
            case .bare: Build47Store.bare(bookings, name: name)
            }
        }
    }

    nonisolated static func n26(_ bookings: [B], name: String = "n26.csv") -> ImportFile {
        rows(["Booking Date", "Value Date", "Partner Name", "Partner Iban", "Type", "Payment Reference", "Amount (EUR)"],
             bookings.map { [$0.day, $0.day, $0.shop, "", "Presentment", $0.text, $0.amount] }, name: name)
    }

    nonisolated static func c24(_ bookings: [B], name: String = "c24.csv") -> ImportFile {
        rows(["Transaktionstyp", "Buchungsdatum", "Betrag", "Zahlungsempfänger", "Verwendungszweck", "Beschreibung"],
             bookings.map { ["Karte", $0.germanDay, $0.amount.replacingOccurrences(of: ".", with: ","), $0.shop, $0.text, ""] }, name: name)
    }

    /// No headings: the day, the shop and the amount.
    nonisolated static let bareLayout = CsvLayout(separator: ";", header: [], columnCount: 3, dateFormat: "YYYY-MM-DD", numberFormat: "en",
                                                  columns: .init(date: 0, amount: 2, counterparty: [1]))
    nonisolated static func bare(_ bookings: [B], name: String = "bare.csv") -> ImportFile {
        ImportFile(name: name, data: F.data(bookings.map { [$0.day, $0.shop, $0.amount] }))
    }

    nonisolated private static func rows(_ headings: [String], _ cells: [[String]], name: String) -> ImportFile {
        ImportFile(name: name, data: F.data([headings] + cells, separator: ","))
    }

    // MARK: writing it

    static func write(to target: URL = file) async throws {
        guard LedgerSchemaCurrent.versionIdentifier == Schema.Version(11, 0, 0), LedgerExport.currentSchema == 13
        else { throw EuroPathStore.Problem.otherSchema }
        let storage = PhoneTest.storage(), phone = try await PhoneTest.backend(storage: storage)
        _ = try await phone.setHomeCurrency(.euro)
        try await phone.saveLayout(bareLayout)
        let files = [Bank.n26.table(Bank.n26.bookings(1...3), name: "n26-1.csv"), Bank.vr.table(Bank.vr.bookings(1...6), name: "vr-1.csv"),
                     F.camt(Bank.vr.bookings(3...6), number: ibans[0], name: "vr-3.xml"), Bank.c24.table(Bank.c24.bookings(1...3), name: "c24-1.csv"),
                     F.camt(Bank.c24.bookings(4...6), number: ibans[1], name: "c24-4.xml")]
        for result in try await phone.importFiles(files) { #expect(!result.failed && !result.asks && result.already == 0, "\(result)") }
        // It names no currency.
        #expect(try await phone.importConfirmed([Bank.bare.table(Bank.bare.bookings(1...1), name: "bare-1.csv")]).first?.added == 3)
        try EuroPathStore.fixTimes(in: phone.ledger.modelContainer)
        try EuroPathStore.copyAsOneFile(storage.storeURL, to: target)
        try? FileManager.default.removeItem(at: storage.root)
    }

    // MARK: opening it

    /// A copy of it, opened by this app as an update does.
    static func opened() async throws -> PhoneStorage {
        let storage = PhoneTest.storage()
        try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: file, to: storage.storeURL)
        return storage
    }
}
