import Foundation
import Testing
@testable import Aresium

/// What somebody who updates imports next: `Build47Store` has tables and statements of the same banks, some of them as two accounts. Every
/// file finds an account that is there, payments the other one has are asked about each time, and with true answers nothing more counts
/// twice than before.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportAfterUpdateOutsideTests {
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking
    private typealias Bank = Build47Store.Bank

    /// The store, and the accounts of one bank: its table's, and its statement's where it has one.
    private static func open(_ bank: Bank) async throws -> (desk: OutsideDesk, table: String, statement: String?) {
        let desk = OutsideDesk(try await PhoneTest.backend(storage: try await Build47Store.opened())), homes = try await desk.payments()
        func account(_ month: Int) -> Set<String> {
            let first = bank.bookings(month...month)[0]
            return Set(homes.filter { $0.bookingDate.hasPrefix(first.day) && $0.counterparty == first.shop }.map(\.account))
        }
        let table = try #require(account(1).first)
        return (desk, table, account(6).subtracting([table]).first)
    }
    private static func statement(_ bank: Bank, _ months: ClosedRange<Int>, name: String) -> ImportFile {
        F.camt(bank.bookings(months), number: Build47Store.ibans[bank == .vr ? 0 : 1], name: name)
    }

    @Test func tablesGoOn() async throws {
        let (desk, table, _) = try await Self.open(.n26), before = try await desk.lines(in: table)
        for (months, added) in [(4...4, 10), (1...6, 20)] {
            let next = try await desk.givesTruly(Bank.n26.table(Bank.n26.bookings(months), name: "n26 \(months)"), [table])
            #expect(next.asked == [] && next.result.accountID == table && next.result.added == added, "\(months)")
        }
        #expect(before == Bank.n26.bookings(1...3).lines())
        #expect(try await desk.lines(in: table) == Bank.n26.bookings(1...6).lines())
    }

    /// One bank account that was stored as two: January to June from tables, March to June from statements.
    @Test(arguments: [false, true]) func storedAsTwo(leavesOut: Bool) async throws {
        let (desk, table, statement) = try await Self.open(.vr), iban = try #require(statement), before = try await desk.lines(), all = Bank.vr.bookings
        let half = try #require(try await desk.opens(Self.statement(.vr, 1...6, name: "half a year")))
        #expect(half.overlap?.account == table && half.overlap?.rows.count == 40 && half.overlap?.beginsAccount == false)
        #expect(await half.says(leavesOut ? .leaveOut : .other))
        await desk.imports.pendingImportsFinished()
        let result = try #require(desk.result(of: "half a year"))
        #expect(result.accountID == iban && result.already == 80 && result.added == (leavesOut ? 0 : 40) && result.leftOut.map(\.count) == (leavesOut ? [40] : []))
        #expect(try await desk.lines() == (before + (leavesOut ? [] : all(1...2).lines())).sorted())
        guard leavesOut else { return }

        // The answer was for that file only.
        let more = try await desk.givesTruly(Self.statement(.vr, 1...7, name: "until July"), [table, iban])
        #expect(more.asked == [.samePayments(table, found: 40)] && more.result.added == 20)
        // July is in the statement's account only, and the table brings it once more.
        let august = try await desk.givesTruly(Bank.vr.table(all(7...8), name: "August"), [table, iban])
        #expect(august.asked == [.samePayments(iban, found: 20)] && august.result.added == 20 && august.result.accountID == table)
        #expect(try await desk.lines() == (before + all(7...8).lines()).sorted())
        #expect(try await desk.phone.ledger.accounts().map(\.id).count { $0 == table || $0 == iban } == 2)
    }

    /// January to March from a table, April to June from a statement: the half year as either of them brings nothing.
    @Test(arguments: [false, true]) func oneAfterTheOther(isTable: Bool) async throws {
        let (desk, table, statement) = try await Self.open(.c24), iban = try #require(statement), before = try await desk.lines(), all = Bank.c24.bookings
        let file = isTable ? Bank.c24.table(all(1...6), name: "half a year") : Self.statement(.c24, 1...6, name: "half a year")
        let half = try await desk.givesTruly(file, [table, iban]), other = isTable ? iban : table
        #expect(half.asked == [.samePayments(other, found: 30)] && half.result.accountID == (isTable ? table : iban))
        #expect(half.result.added == 0 && half.result.already == 30 && half.result.leftOut.map(\.count) == [30])
        #expect(try await desk.lines() == before)
        // The next month as the other one, which nobody has.
        let july = isTable ? Self.statement(.c24, 7...7, name: "July") : Bank.c24.table(all(7...7), name: "July")
        let next = try await desk.givesTruly(july, [table, iban])
        #expect(next.asked == [] && next.result.accountID == other && next.result.added == 10)
        #expect(try await desk.lines() == (before + all(7...7).lines()).sorted())
    }
}
