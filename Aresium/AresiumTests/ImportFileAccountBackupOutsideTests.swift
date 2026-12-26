import Foundation
import Testing
@testable import Aresium

/// A backup keeps which account each file was for and what was left out of it, so the next file does after a restore what it would have
/// done before. Backups of older versions, which don't say it, are restored as they always were. Everything is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportFileAccountBackupOutsideTests {
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    private static let number = "iban:" + F.iban

    private static func month(_ month: Int, _ days: ClosedRange<Int>, _ code: String = "EUR") -> [B] {
        days.map { B(String(format: "2026-%02d-%02d", month, $0), -(month * 1_000 + $0 * 10), "Quarz Shop \($0)", "Purchase", code) }
    }

    /// One account that took a bank's table and its statement, whose second statement brought nothing new.
    private static func joined(_ home: String) async throws -> (desk: OutsideDesk, id: String) {
        let desk = try await OutsideDesk.open(home), march = month(3, 1...8, home)
        let id = try #require(try await desk.take(F.bank(march, name: "table"), to: .new("Mine")).accountID)
        #expect(try await desk.givesTruly(F.camt(march + month(4, 1...3, home), name: "statement"), [id]).asked == [.sameAccount(id, found: 8)])
        return (desk, id)
    }

    /// Two accounts, the statement's and the table's; the statement of March left out what the table's has.
    private static func apart(_ home: String) async throws -> (desk: OutsideDesk, table: String) {
        let desk = try await OutsideDesk.open(home), march = month(3, 1...8, home)
        try await desk.take(F.camt(month(1, 1...3, home), name: "january"))
        let id = try #require(try await desk.take(F.bank(march, name: "table"), to: .new("Mine")).accountID)
        let left = try await desk.givesTruly(F.camt(march + month(4, 1...3, home), name: "statement"), [id, number])
        #expect(left.asked == [.samePayments(id, found: 8)] && left.result.leftOut.map(\.count) == [8])
        return (desk, id)
    }

    private static func restored(_ export: LedgerExport) async throws -> OutsideDesk {
        let new = try await OutsideDesk.open(nil)
        try await new.phone.restore(try export.encoded())
        return new
    }

    // MARK: today's backup

    @Test(arguments: ["EUR", "GBP"]) func theNextFileBehavesAsBefore(home: String) async throws {
        let (old, id) = try await Self.joined(home), export = try await old.phone.export()
        #expect(export.schema == 15 && LedgerExport.currentSchema == 15)
        #expect(Set(export.imports.map(\.fileAccount)) == [id, Self.number], "one account, two kinds")
        let new = try await Self.restored(export)
        #expect(try await new.phone.export().imports == export.imports)
        for desk in [old, new] {
            // New days, which only the kinds can bring together.
            let june = try await desk.givesTruly(F.camt(Self.month(6, 1...4, home), name: "june"), [id])
            let may = try await desk.givesTruly(F.bank(Self.month(5, 1...4, home), name: "may"), [id])
            #expect(june.asked == [] && june.result.accountID == id)
            #expect(may.asked == (home == "EUR" ? [] : [.yes]) && may.result.accountID == id)
            #expect(try await desk.phone.ledger.accounts().count == 1)
        }
    }

    @Test(arguments: ["EUR", "GBP"]) func whatWasLeftOutIsKept(home: String) async throws {
        let (old, table) = try await Self.apart(home), export = try await old.phone.export()
        let kept = try #require(export.imports.first { $0.fileName == "statement" })
        #expect(kept.leftOutPayments?.map(\.count) == [8] && kept.leftOutPayments?.map(\.account) == [table] && kept.fileAccount == Self.number)
        #expect(export.imports.count { $0.leftOutPayments != nil } == 1, "only where something was left out")
        let new = try await Self.restored(export)
        #expect(try await new.phone.export().imports == export.imports)
        for desk in [old, new] {
            // It isn't stored as an answer: the next larger overlap asks again.
            let next = try await desk.givesTruly(F.camt(Self.month(3, 1...8, home) + Self.month(5, 1...2, home), name: "next"), [table, Self.number])
            #expect(next.asked == [.samePayments(table, found: 8)] && next.result.added == 2 && next.result.leftOut.map(\.count) == [8])
            #expect(try await desk.countedLines() == [(1, 1...3), (3, 1...8), (4, 1...3), (5, 1...2)].flatMap { Self.month($0, $1, home) }.lines())
        }
    }

    /// The account the payments were left out for is deleted. The import still says how many and from where, here and after a restore.
    @Test func theNamedAccountIsGone() async throws {
        let (old, table) = try await Self.apart("EUR"), said = try await old.record("statement").leftOutPayments
        try await old.deleteImport(of: "table")
        #expect(try await old.phone.ledger.account(table) == nil)
        let export = try await old.phone.export(), new = try await Self.restored(export)
        for desk in [old, new] {
            #expect(try await desk.record("statement").leftOutPayments == said && said?.map(\.count) == [8])
            #expect(try await desk.phone.export().imports == export.imports)
            // Nobody has them now: the same file brings them back, once.
            let again = try await desk.givesTruly(F.camt(Self.month(3, 1...8) + Self.month(4, 1...3), name: "again"), [Self.number])
            #expect(again.asked == [] && again.result.added == 8 && again.result.already == 3)
            #expect(try await desk.countedLines() == (Self.month(1, 1...3) + Self.month(3, 1...8) + Self.month(4, 1...3)).lines())
        }
    }

    /// The app is closed and opened again: what kinds an account took and what was left out are in the store.
    @Test(arguments: ["EUR", "GBP"]) func closedAndOpened(home: String) async throws {
        let storage = PhoneTest.storage(), march = Self.month(3, 1...8, home)
        let first = OutsideDesk(try await PhoneTest.backend(storage: storage))
        _ = try await first.phone.setHomeCurrency(try #require(HomeCurrency(home)))
        let mine = try #require(try await first.take(F.bank(march, name: "table"), to: .new("Mine")).accountID)
        #expect(try await first.givesTruly(F.camt(march + Self.month(4, 1...3, home), name: "statement"), [mine]).asked == [.sameAccount(mine, found: 8)])
        let theirs = Self.month(3, 1...8, home).map { B($0.day, $0.cents - 5, $0.shop, $0.text, home) }
        let other = try await first.givesTruly(F.camt(march + theirs, number: Build47Store.ibans[1], name: "other"), [], name: "Other")
        #expect(other.asked == [], "two accounts that show different numbers")

        let second = OutsideDesk(try await PhoneTest.backend(storage: storage))
        #expect(try await second.phone.ledger.importRecords() == first.phone.ledger.importRecords())
        #expect(try await second.givesTruly(F.camt(Self.month(6, 1...4, home), name: "june"), [mine]).asked == [])
        let may = try await second.givesTruly(F.bank(Self.month(5, 1...4, home), name: "may"), [mine])
        #expect(may.asked == (home == "EUR" ? [] : [.yes]) && may.result.accountID == mine)
        #expect(try await second.phone.ledger.accounts().count == 2)
    }

    // MARK: backups that don't say it

    /// Today's backup without the two fields, and one of the version before: restored, they lose nothing. An account's own kind is its id
    /// then, so its tables go there; the statement has to be asked about once more, where it shares days.
    @Test(arguments: [15, 14, 13], ["EUR", "GBP"]) func withoutTheFields(schema: Int, home: String) async throws {
        let (old, id) = try await Self.joined(home), export = try await old.phone.export().beforeFileAccounts(schema: schema)
        let new = try await Self.restored(export), now = try await new.phone.export()
        #expect(now.schema == 15 && now.payments == export.payments && now.accounts == export.accounts)
        #expect(now.imports == export.imports && now.imports.allSatisfy { $0.fileAccount == nil && $0.leftOutPayments == nil }, "nothing is made up")
        #expect(try await new.givesTruly(F.bank(Self.month(5, 1...4, home), name: "may"), [id]).result.accountID == id)
        let june = try await new.givesTruly(F.camt(Self.month(4, 1...3, home) + Self.month(6, 1...4, home), name: "june"), [id])
        #expect(june.asked == [.sameAccount(id, found: 3)] && june.result.accountID == id)
        #expect(try await new.givesTruly(F.camt(Self.month(7, 1...4, home), name: "july"), [id]).asked == [], "from then on it is known")
        #expect(try await new.phone.ledger.accounts().count == 1)
        #expect(try await new.lines() == [(3, 1...8), (4, 1...3), (5, 1...4), (6, 1...4), (7, 1...4)].flatMap { Self.month($0, $1, home) }.lines())
    }

    /// Older versions had no such fields and no home currency.
    @Test(arguments: [12, 13]) func olderVersions(schema: Int) async throws {
        let (old, table) = try await Self.apart("EUR"), full = try await old.phone.export()
        let export = schema == 13 ? full.beforeFileAccounts() : full.beforeHomeCurrency(schema: schema), new = try await Self.restored(export)
        #expect(try await new.homes() == old.homes())
        #expect(try await new.countedLines() == old.countedLines())
        #expect(try await new.record("statement").leftOutPayments == nil)
        let next = try await new.givesTruly(F.camt(Self.month(3, 1...8), name: "next"), [table, Self.number])
        #expect(next.asked == [.samePayments(table, found: 8)] && next.result.added == 0)
        #expect(try await new.countedLines() == old.countedLines())
    }

    nonisolated enum Field: CaseIterable { case fileAccount, leftOut }

    /// A backup that says it is of the version before, and has one of the fields, isn't one: nothing of it is restored.
    @Test(arguments: Field.allCases, [12, 13]) func anOlderBackupWithANewField(_ field: Field, schema: Int) async throws {
        let (old, _) = try await Self.apart("EUR"), full = try await old.phone.export()
        var export = schema == 13 ? full.beforeFileAccounts() : full.beforeHomeCurrency(schema: schema)
        let index = try #require(full.imports.firstIndex { $0.fileName == "statement" })
        switch field {
        case .fileAccount: export.imports[index].fileAccount = full.imports[index].fileAccount
        case .leftOut: export.imports[index].leftOutPayments = full.imports[index].leftOutPayments
        }
        let new = try await OutsideDesk.open(nil), before = try await new.phone.export(), data = try export.encoded()
        await #expect(throws: (any Error).self) { try await new.phone.restore(data) }
        #expect(try await new.phone.export() == before)
        // The same without it is restored.
        export.imports[index].fileAccount = nil
        export.imports[index].leftOutPayments = nil
        try await new.phone.restore(try export.encoded())
        #expect(try await new.countedLines() == old.countedLines())
    }

    /// The store that an older version wrote, backed up by this one and restored: each bank's next table still finds its account.
    @Test func anOldStoreBackedUpAndRestored() async throws {
        let old = OutsideDesk(try await PhoneTest.backend(storage: try await Build47Store.opened())), new = try await Self.restored(try await old.phone.export())
        #expect(try await new.homes() == old.homes())
        for desk in [old, new] {
            let accounts = try await desk.homes().values
            for bank in [Build47Store.Bank.n26, .vr, .c24] {
                let shop = bank.bookings(1...1)[0].shop, january = try await desk.payments().filter { $0.counterparty == shop && $0.bookingDate.hasPrefix("2026-01-01") }
                #expect(january.count == 1)
                let mine = try #require(january.first?.account), rows = Self.month(8, 1...4).map { B($0.day, $0.cents - bank.rawValue, "\($0.shop) \(bank)", $0.text, "EUR") }
                let next = try await desk.givesTruly(bank.table(rows, name: "\(bank) 8"), [mine])
                #expect(next.asked == [] && next.result.accountID == mine, "\(bank)")
            }
            #expect(Set(try await desk.homes().values) == Set(accounts), "no account more")
        }
    }
}
