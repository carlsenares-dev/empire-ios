import Foundation
import Testing
@testable import Aresium

// What the question about another account costs people who don't need it. One bank account's files for a year, in whatever format the bank
// offers, need at most one answer; two accounts at two banks need none; PayPal beside the bank is no other bank account. In pounds
// and dollars a table shows the line about its account, with the right one chosen. The year is `OrdinaryYear`'s.

@MainActor
enum QuietYear {
    private typealias F = OutsideFiles

    nonisolated enum Format: Sendable { case table, numberedTable, camt, mt940 }

    static func file(_ format: Format, _ bookings: [OutsideBooking], _ code: String, name: String) -> ImportFile {
        switch format {
        case .table: F.bank(bookings, name: name)
        case .numberedTable: F.bank(bookings, number: F.iban, name: name)
        case .camt: F.camt(bookings, name: name)
        case .mt940: F.mt940(bookings, code: code, name: name)
        }
    }

    /// Takes the year's files, each in the next one of the formats, and returns what was asked for each. Payments that look alike are
    /// told apart. At the end the year is there once.
    static func year(_ way: OrdinaryYear.Way, _ formats: [Format], _ home: String, accounts: Int) async throws -> [[OutsideQuestion]] {
        let entries = OrdinaryYear.entries(home), desk = try await OutsideDesk.open(home)
        var asked: [[OutsideQuestion]] = [], mine: Set<String> = [], seen: Set<Int> = [], checks = 0
        for (index, rows) in OrdinaryYear.files(way, entries).enumerated() {
            let name = "\(way) \(index + 1)", bookings = rows.map { entries[$0].booking }
            let taken = try await desk.givesTruly(file(formats[index % formats.count], bookings, home, name: name), mine)
            asked.append(taken.asked)
            mine.insert(try #require(taken.result.accountID))
            seen.formUnion(rows)
            let there = seen.map { entries[$0].booking }.lines().reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
            checks += try await desk.checksTruly { there[(try? desk.line($0)) ?? "", default: 0] }
        }
        #expect(try await desk.countedLines() == seen.map { entries[$0].booking }.lines())
        #expect(mine.count == accounts)
        let sum = seen.reduce(0) { $0 + entries[$1].booking.cents }, total = try await desk.phone.dashboard(language: .english).total
        #expect(Int(((total.income - total.expense) * 100).rounded()) == sum)
        // Equal payments on one day that a week's overlap brings again in another format are shown to be told apart; nothing else is.
        #expect(way == .months ? checks == 0 : checks <= 16, "\(checks)")
        return asked
    }

    /// What a file without a question costs: in pounds and dollars every other one is a table, whose line needs a Yes.
    static func onlyTheLine(_ index: Int, _ home: String) -> [OutsideQuestion] { home != "EUR" && index % 2 == 0 ? [.yes] : [] }
}

@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportQuietYearOutsideTests {
    /// Every file shows its account's number, whatever its format: no window at all.
    @Test(arguments: ["EUR", "GBP", "USD"], [OrdinaryYear.Way.months, .overlapping]) func formatsWithANumber(home: String, way: OrdinaryYear.Way) async throws {
        let asked = try await QuietYear.year(way, [.numberedTable, .camt, .mt940], home, accounts: 1)
        #expect(asked.allSatisfy { $0.isEmpty }, "\(asked)")
    }
}

@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportMixedYearOutsideTests {
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking
    private typealias U = UkUsFiles

    /// Tables without a number in turn with statements. With a week in common the first statement asks once, and that is all for the year.
    @Test(arguments: ["EUR", "GBP", "USD"]) func tablesAndStatementsWithAWeekInCommon(home: String) async throws {
        let asked = try await QuietYear.year(.overlapping, [.table, .camt, .table, .mt940], home, accounts: 1)
        #expect(asked.joined().count { $0 != .yes } == 1 && asked[1].first?.other != nil, "\(asked)")
        #expect(asked.enumerated().allSatisfy { $0.offset == 1 || $0.element == QuietYear.onlyTheLine($0.offset, home) }, "\(asked)")
    }

    /// The same without a day in common: nothing is asked, as nothing shows that it is one account, and every payment is there once.
    @Test(arguments: ["EUR", "GBP", "USD"]) func tablesAndStatementsWithoutADayInCommon(home: String) async throws {
        let asked = try await QuietYear.year(.months, [.table, .camt], home, accounts: 2)
        #expect(asked.enumerated().allSatisfy { $0.element == QuietYear.onlyTheLine($0.offset, home) }, "\(asked)")
    }

    /// Somebody who downloads the table and the statement of each month: asked once, about the first statement.
    @Test(arguments: ["EUR", "GBP"]) func bothOfEachMonth(home: String) async throws {
        let entries = OrdinaryYear.entries(home).filter { !$0.isLate }, desk = try await OutsideDesk.open(home)
        var mine: Set<String> = [], asked: [OutsideQuestion] = [], checks: [Int] = [], seen: [B] = []
        for month in 1...6 {
            let bookings = entries.filter { $0.month == month }.map(\.booking)
            seen += bookings
            let there = seen.lines().reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
            for format in [QuietYear.Format.table, .camt] {
                let taken = try await desk.givesTruly(QuietYear.file(format, bookings, home, name: "\(format) \(month)"), mine)
                asked += taken.asked.filter { $0 != .yes }
                mine.insert(try #require(taken.result.accountID))
                checks.append(try await desk.checksTruly { there[(try? desk.line($0)) ?? "", default: 0] })
            }
        }
        #expect(checks.allSatisfy { $0 <= 4 }, "two equal purchases on a day, twice a month: \(checks)")
        #expect(asked.count == 1 && mine.count == 1, "\(asked)")
        #expect(try await desk.countedLines() == seen.lines())
    }

    /// Two accounts at two banks, a table of each every month, with the same fee on the same day and money moved between them.
    @Test(arguments: ["EUR", "GBP", "USD"]) func twoAccountsAtTwoBanks(home: String) async throws {
        let entries = TwoAccounts.entries(home), desk = try await OutsideDesk.open(home, layouts: [F.layout()])
        var ids: [TwoAccounts.Real: String] = [:]
        for month in 1...6 {
            for real in TwoAccounts.Real.allCases {
                let bookings = entries.filter { $0.real == real && $0.booking.day.hasPrefix("2026-0\(month)") }.map(\.booking), name = "\(real) \(month)"
                let taken = try await desk.givesTruly(real == .everyday ? F.bank(bookings, name: name) : F.table(bookings, name: name),
                                                      ids[real].map { [$0] } ?? [], name: real.name)
                // In pounds the second account's first table has to be told apart from the account that is there.
                let isOpen = month == 1 && real == .household, line: [OutsideQuestion] = home == "EUR" ? [] : isOpen ? [.account] : [.yes]
                #expect(taken.asked == line, "\(name)")
                ids[real] = taken.result.accountID
            }
        }
        for (real, id) in ids { #expect(try await desk.lines(in: id) == entries.filter { $0.real == real }.map(\.booking).lines()) }
    }

    /// The year in the bank's table, and then once more the whole year as a statement: one question, whatever comes first.
    @Test(arguments: ["EUR", "GBP"], [false, true]) func theWholeYearOnceMore(home: String, statementFirst: Bool) async throws {
        let entries = OrdinaryYear.entries(home), desk = try await OutsideDesk.open(home), all = entries.map(\.booking)
        let table = F.bank(all, name: "table"), statement = F.camt(all, name: "statement")
        let first = try await desk.givesTruly(statementFirst ? statement : table, []), mine = try #require(first.result.accountID)
        let second = try await desk.givesTruly(statementFirst ? table : statement, [mine])
        #expect(second.asked == [.sameAccount(mine, found: all.count)] && second.result.added == 0 && second.result.already == all.count)
        #expect(try await desk.countedLines() == all.lines())
    }

    // MARK: PayPal

    /// PayPal's file and the bank's have the same payments: each is asked for nothing about the other, in either order.
    @Test(arguments: [false, true]) func payPalInEuros(payPalFirst: Bool) async throws {
        let bookings = (1...9).map { B("2026-03-\(10 + $0)", -1_000 - $0 * 7, "Quarz Shop \($0)", "PayPal", "EUR") }
        let rows = bookings.enumerated().map { index, booking in
            let amount = booking.amount.replacingOccurrences(of: ".", with: ",")
            return "\(booking.germanDay),\(booking.shop),Allgemeine Zahlung,EUR,\"\(amount)\",\"\(amount)\",FICTIONAL-PAY-\(index),Debit,"
        }
        let payPal = ImportFile(name: "paypal.csv", data: Data(((["Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Absender E-Mail-Adresse"] + rows)
            .joined(separator: "\n") + "\n").utf8))
        for bank in [F.bank(bookings, name: "bank"), F.camt(bookings, name: "bank")] {
            let desk = try await OutsideDesk.open("EUR")
            for file in payPalFirst ? [payPal, bank] : [bank, payPal] {
                #expect(try await desk.givesTruly(file, []).asked == [], "\(file.name)")
                #expect(desk.result(of: file.name)?.added == 9 && desk.result(of: file.name)?.leftOut == [])
            }
            #expect(try await desk.phone.ledger.accounts().contains { $0.id == "paypal" })
            #expect(try await desk.lines() == (bookings + bookings).lines())
        }
    }

    @Test(arguments: [false, true]) func payPalInPounds(payPalFirst: Bool) async throws {
        try await HomeTest.open("GB") {
            let cells = try U.cells("paypal-gb.csv"), columns = try ["Date", "Net", "Currency"].map { try #require(cells[0].firstIndex(of: $0)) }
            let bookings = try cells.dropFirst().filter { $0[columns[2]] == "GBP" }.map { row in
                let cents = try #require(Decimal(string: row[columns[1]].replacingOccurrences(of: ",", with: ""))) * 100
                return B(row[columns[0]].split(separator: "/").reversed().joined(separator: "-"), NSDecimalNumber(decimal: cents).intValue, "PayPal", "Payment")
            }
            #expect(bookings.count == 25)
            for bank in [F.bank(bookings, name: "bank"), F.camt(bookings, name: "bank")] {
                let desk = try await OutsideDesk.open("GBP"), files = [try U.file("paypal-gb.csv"), bank]
                for file in payPalFirst ? files : files.reversed() {
                    let (asked, result) = try await desk.givesTruly(file, [])
                    #expect(asked.allSatisfy { $0 == .yes } && result.leftOut == [], "\(file.name): \(asked)")
                    if file.name == "bank" { #expect(result.added == 25) }
                }
                #expect(try await desk.phone.ledger.accounts().count == 2)
            }
        }
    }
}
