import Foundation
import SwiftData
import Testing
@testable import Aresium

/// What an import keeps of its file besides its payments: the account it was for by itself, and what was left out of it.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportFileAccountTests {
    private typealias Old = Build47Store
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    /// The store of an update opens, twice, with everything it had. Its imports know nothing about their files' accounts.
    @Test func aStoreFromBefore() async throws {
        let storage = try await Old.opened()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        for _ in 0..<2 {
            let ledger = try await HomeTest.opened(storage), export = try await ledger.export()
            #expect(export.schema == 14 && export.homeCurrency == "EUR")
            #expect(export.imports.count == 6 && export.imports.allSatisfy { $0.fileAccount == nil && $0.leftOutPayments == nil })
            let expected = [Old.Bank.n26.bookings(1...3), Old.Bank.vr.bookings(1...6), Old.Bank.vr.bookings(3...6),
                            Old.Bank.c24.bookings(1...6), Old.Bank.bare.bookings(1...1)].joined()
            #expect(export.payments.map { B.line($0.bookingDate, Decimal(string: $0.amount) ?? 0, $0.currency) }.sorted()
                    == Array(expected).lines())
            #expect(export.accounts.count == 6 && export.accounts.contains { $0.id == "layout:;" }, "\(export.accounts.map(\.id))")
        }
    }

    /// Every new import keeps the account of its file; a backup carries it, and what was left out, also of an account that is gone.
    @Test func aBackupCarriesIt() async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: [F.layout()])
        let bookings = [B("2026-03-02", -500, "Quarz", "Fee", "EUR")]
        for file in [F.table(bookings, name: "table"), F.bank(bookings, name: "bank"), F.camt(bookings, name: "camt")] { try await desk.take(file) }
        var export = try await desk.phone.export()
        #expect(export.imports.count == 3)
        #expect(export.imports.allSatisfy { $0.fileAccount == $0.account && $0.leftOutPayments == nil })
        export.imports[0].leftOutPayments = [Self.gone()]

        let other = try await OutsideDesk.open(nil)
        try await other.phone.restore(try export.encoded())
        #expect(try await other.phone.export() == export)
    }

    /// What a file left out for an account that is gone.
    private static func gone(_ payments: [String] = ["gone-1", "gone-2"], account: String = "bank:gone") -> LeftOutPayments {
        LeftOutPayments(payments: payments, account: account, name: "Gone")
    }

    enum Broken: CaseIterable { case none, olderWithAccount, olderWithLeftOut, noAccount, noPayments, noPaymentID, noOtherAccount }

    /// An older backup never has these fields, not even empty, and a new one only whole.
    @Test(arguments: Broken.allCases) func aBackupThatCantBe(_ broken: Broken) async throws {
        let desk = try await OutsideDesk.open("EUR")
        try await desk.take(F.camt([B("2026-03-02", -500, "Quarz", "Fee", "EUR")]))
        var export = try await desk.phone.export()
        switch broken {
        case .none: export = export.beforeFileAccounts()
        case .olderWithAccount: export.schema = 13
        case .olderWithLeftOut:
            export = export.beforeFileAccounts()
            export.imports[0].leftOutPayments = [Self.gone()]
        case .noAccount: export.imports[0].fileAccount = ""
        case .noPayments: export.imports[0].leftOutPayments = [Self.gone([])]
        case .noPaymentID: export.imports[0].leftOutPayments = [Self.gone(["gone-1", ""])]
        case .noOtherAccount: export.imports[0].leftOutPayments = [Self.gone(account: "")]
        }
        let other = try await OutsideDesk.open(nil), before = try await other.phone.export(), data = try export.encoded()
        guard broken != .none else {
            try await other.phone.restore(data)
            return #expect(try await other.phone.export().payments == export.payments)
        }
        await #expect(throws: LedgerError.self) { try await other.phone.restore(data) }
        #expect(try await other.phone.export() == before)
    }
}
