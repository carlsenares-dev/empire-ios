import Foundation
import Testing
@testable import Aresium

/// The same file again, files that overlap, and a file inside another's days, in any order: every booking is stored once, and
/// no stored payment ever changes its id or its account. The expected payments are the bookings themselves, all made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportTwiceOutsideTests {
    private typealias T = HomeTest
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking
    private typealias U = UkUsFiles

    enum Kind: CaseIterable { case table, numbered, bank, camt, mt940, excel }

    private static func file(_ kind: Kind, _ bookings: [B], name: String) -> ImportFile {
        switch kind {
        case .table: F.table(bookings, name: name)
        case .numbered: F.table(bookings, number: F.iban, name: name)
        case .bank: F.bank(bookings, name: name)
        case .camt: F.camt(bookings, name: name)
        case .mt940: F.mt940(bookings, name: name)
        case .excel: F.excel(bookings, name: name)
        }
    }

    /// Two equal coffees on one day, the same amount at two shops on another, a monthly fee, and one day with money both ways.
    private static let month = [
        B("2026-03-02", -500, "Quarz Bank", "Fee"), B("2026-03-05", -320, "Quarz Cafe", "Coffee"), B("2026-03-05", -320, "Quarz Cafe", "Coffee"),
        B("2026-03-08", -1_999, "Tavrix Books", "Atlas"), B("2026-03-08", -1_999, "Lumen Garden", "Seeds"),
        B("2026-03-11", -700, "Quarz Kiosk", "Snack"), B("2026-03-11", 700, "Quarz Kiosk", "Refund"),
        B("2026-03-20", 184_000, "Lumen Works", "Salary"), B("2026-04-02", -500, "Quarz Bank", "Fee"),
    ]
    private static func days(_ range: ClosedRange<String>) -> [B] { month.filter { range.contains($0.day) } }

    private static let parts: [String: [B]] = [
        "start": days("2026-03-01"..."2026-03-08"), "middle": days("2026-03-05"..."2026-03-20"), "inside": days("2026-03-08"..."2026-03-11"),
        "end": days("2026-03-11"..."2026-04-30"), "all": month,
    ]

    /// After each file the store has exactly the bookings of the files so far.
    @Test(arguments: Kind.allCases, [
        ["start", "start", "middle", "inside", "end", "all"], ["all", "inside", "end", "start", "middle", "all"],
        ["inside", "middle", "start", "end", "middle"], ["end", "start", "middle", "all", "inside"],
    ])
    func everyBookingIsStoredOnce(_ kind: Kind, order: [String]) async throws {
        for home in ["GBP", "EUR"] {
            let known = [F.layout(), F.layout(hasNumber: true)]
            let desk = try await OutsideDesk.open(home, layouts: kind == .table || kind == .numbered ? known : [])
            var seen: Set<Int> = [], homes: [String: String] = [:]
            for (place, name) in order.enumerated() {
                let part = try #require(Self.parts[name])
                let isNew = Self.month.indices.filter { Self.month[$0].day >= part[0].day && Self.month[$0].day <= part[part.count - 1].day }
                let added = isNew.filter { seen.insert($0).inserted }.count
                let pick: AccountPick? = place == 0 ? nil : .stored(try #require(homes.values.first))
                let result = try await desk.take(Self.file(kind, part, name: "\(place)-\(name)"), to: pick)
                #expect(result.added == added && result.already == part.count - added, "\(home) \(order) at \(place)")
                #expect(try await desk.lines() == seen.map { Self.month[$0] }.lines(), "\(home) \(order) at \(place)")
                let now = try await desk.homes()
                #expect(homes.allSatisfy { now[$0.key] == $0.value }, "a payment changed its id or account")
                homes = now
                #expect(Set(now.values).count == 1)
            }
            #expect(seen.count == Self.month.count)
        }
    }

    /// The account of an overlapping file is proposed by itself, so a quick Yes doubles nothing.
    @Test(arguments: [Kind.table, .bank, .excel]) func anOverlappingFileIsProposedItsAccount(_ kind: Kind) async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: kind == .table ? [F.layout()] : [])
        try await desk.take(Self.file(kind, Self.days("2026-03-01"..."2026-03-20"), name: "first"), to: .new("Mine"))
        let mine = try await desk.account("Mine")
        for name in ["middle", "inside", "end", "all"] {
            await desk.give(Self.file(kind, try #require(Self.parts[name]), name: name))
            let window = try await desk.window()
            #expect(window.account?.question.chosen == .stored(mine), "\(name)")
            try await desk.yes(window)
        }
        #expect(try await desk.lines() == Self.month.lines())
    }

    /// Downloaded at noon, a file ends in the middle of a day; the next one has that day whole, with an equal second coffee.
    @Test(arguments: Kind.allCases) func aDayThatWasNotOverYet(_ kind: Kind) async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: kind == .table || kind == .numbered ? [F.layout(), F.layout(hasNumber: true)] : [])
        let noon = [B("2026-03-04", -900, "Tavrix", "Map"), B("2026-03-05", -320, "Quarz Cafe", "Coffee")]
        let evening = noon + [B("2026-03-05", -320, "Quarz Cafe", "Coffee"), B("2026-03-05", -1_250, "Lumen Garden", "Seeds")]
        try await desk.take(Self.file(kind, noon, name: "noon"), to: .new("Mine"))
        let first = try await desk.homes()
        #expect(try await desk.take(Self.file(kind, evening, name: "evening")).added == 2)
        #expect(try await desk.lines() == evening.lines())
        #expect(try await desk.take(Self.file(kind, noon, name: "noon again")).added == 0)
        let last = try await desk.homes()
        #expect(first.allSatisfy { last[$0.key] == $0.value } && last.count == 4)
    }

    /// Newest first or oldest first: the order of a file's lines makes no new payments.
    @Test(arguments: [Kind.table, .bank, .excel]) func theOtherWayRound(_ kind: Kind) async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: kind == .table ? [F.layout()] : [])
        try await desk.take(Self.file(kind, Self.month, name: "up"), to: .new("Mine"))
        let result = try await desk.take(Self.file(kind, Self.month.reversed(), name: "down"))
        #expect(result.added == 0 && result.already == Self.month.count)
        #expect(try await desk.lines() == Self.month.lines())
    }

    /// A table saved as CSV and as an Excel file is the same table.
    @Test(arguments: [false, true]) func theTableAsAWorkbook(excelFirst: Bool) async throws {
        let desk = try await OutsideDesk.open("GBP"), files = [F.unknown(Self.month), F.excel(Self.month)]
        try await desk.take(files[excelFirst ? 1 : 0], to: .new("Mine"))
        let second = files[excelFirst ? 0 : 1]
        await desk.give(second)
        // It is told apart only by its separator, so the person says that it is the same account.
        #expect(await (try await desk.window()).says(.sameAccount))
        await desk.imports.pendingImportsFinished()
        let result = try #require(desk.result(of: second.name))
        #expect(result.added == 0 && result.already == Self.month.count)
        #expect(try await desk.lines() == Self.month.lines())
    }

    /// Statements and tables of one numbered account, each in turn. Equal twins have a test of their own below.
    @Test(arguments: [[Kind.camt, .numbered, .mt940], [.mt940, .camt, .numbered], [.numbered, .mt940, .camt]], ["GBP", "EUR"])
    func oneAccountInThreeFormats(order: [Kind], home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: [F.layout(hasNumber: true)])
        let bookings = Self.month.filter { $0.text != "Coffee" }
        for (place, kind) in order.enumerated() {
            let result = try await desk.take(Self.file(kind, bookings, name: "\(kind)"))
            #expect(result.added == (place == 0 ? bookings.count : 0), "\(kind) after \(order.prefix(place))")
        }
        #expect(try await desk.lines() == bookings.lines())
        #expect(Set(try await desk.homes().values) == ["iban:" + F.iban])
    }

    /// Two equal coffees on one day are in the bank's statement and in its table: these are the same two.
    @Test(arguments: [[Kind.camt, .numbered], [.numbered, .camt], [.mt940, .numbered]], ["GBP", "EUR"])
    func equalTwinsInAStatementAndATable(order: [Kind], home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: [F.layout(hasNumber: true)])
        let coffees = [B("2026-03-05", -320, "Quarz Cafe", "Coffee", home), B("2026-03-05", -320, "Quarz Cafe", "Coffee", home)]
        for (place, kind) in order.enumerated() {
            let result = try await desk.take(kind == .mt940 ? F.mt940(coffees, code: home) : Self.file(kind, coffees, name: "\(kind)"))
            #expect(result.added == (place == 0 ? 2 : 0) && result.already == 2 * place && result.marked == 0)
        }
        #expect(try await desk.lines() == coffees.lines())
    }

    /// The same two in a statement of two spellings, which is one kind of file. Nothing tells which is which, so both new ones
    /// are marked, and the answer to each leaves the two that there are.
    @Test(arguments: ["GBP", "EUR"]) func equalTwinsInTwoStatementsAreMarked(home: String) async throws {
        let desk = try await OutsideDesk.open(home)
        let coffees = [B("2026-03-05", -320, "Quarz Cafe", "Coffee", home), B("2026-03-05", -320, "Quarz Cafe", "Coffee", home)]
        var first: Set<String> = []
        for (place, kind) in [Kind.camt, .mt940].enumerated() {
            // The statement written here names its currency at the top.
            let result = try await desk.take(kind == .mt940 ? F.mt940(coffees, code: home) : Self.file(kind, coffees, name: "\(kind)"))
            #expect(result.added == 2 && result.marked == 2 * place)
            if place == 0 { first = Set(try await desk.payments().map(\.id)) }
        }
        let copies = try await desk.payments().filter { !first.contains($0.id) }
        #expect(copies.count == 2 && copies.allSatisfy { Set($0.checkAgainst ?? []) == first })
        for (copy, kept) in zip(copies, first.sorted()) {
            let plan = try await desk.phone.mergePlan(copy.id, keeping: kept)
            try await desk.phone.answerImportMark(copy.id, keeping: kept, plan: plan)
        }
        #expect(try await Set(desk.payments().map(\.id)) == first)
        #expect(try await desk.lines() == coffees.lines())
        #expect(try await desk.phone.dashboard(language: .english).total.expense == 6.40)
    }

    // MARK: whole bank files

    nonisolated struct Bank: Sendable, CustomTestStringConvertible {
        let region: String, name: String
        /// Money in, money out and the number of payments of each month.
        let months: [String: [Int]]
        var testDescription: String { name }
    }

    nonisolated static let banks = [
        Bank(region: "GB", name: "monzo", months: ["2026-09": [125_049, 221_363, 11], "2026-10": [130_970, 82_649, 14], "2026-11": [0, 59_563, 6]]),
        Bank(region: "GB", name: "lloyds", months: ["2026-09": [239_500, 115_498, 12], "2026-10": [236_500, 162_324, 13], "2026-11": [42, 106_889, 6]]),
        Bank(region: "US", name: "chase", months: ["2026-09": [257_000, 236_584, 11], "2026-10": [736_950, 249_343, 14], "2026-11": [245_000, 180_373, 5]]),
        Bank(region: "US", name: "bofa", months: ["2026-09": [187_500, 156_292, 8], "2026-10": [406_230, 144_594, 10], "2026-11": [187_500, 129_694, 4]]),
    ]

    /// Two files of one bank that share the days from 18 October, in either order and once more: each month adds up to the rows
    /// of both, the shared ones once. In and out are in pence or cents, counted from the files.
    @Test(arguments: banks, [false, true]) func twoFilesOfOneBank(_ bank: Bank, secondFirst: Bool) async throws {
        // The columns of Lloyds, whose money in has no decimals, are told apart only in pounds and dollars.
        for home in (bank.name == "lloyds" ? [nil, "USD"] : [nil, "EUR"]) as [String?] {
            try await T.open(bank.region) {
                let desk = try await OutsideDesk.open(home), files = [bank.name + ".csv", bank.name + ".2.csv"]
                let order = secondFirst ? files.reversed() + [files[0]] : files + [files[0]]
                var homes: [String: String] = [:]
                for name in order {
                    try await desk.take(U.file(name))
                    let now = try await desk.homes()
                    #expect(homes.allSatisfy { now[$0.key] == $0.value })
                    homes = now
                }
                var months: [String: [Int]] = [:]
                for payment in try await desk.payments() {
                    let cents = NSDecimalNumber(decimal: try #require(Decimal(string: payment.amount)) * 100).intValue
                    months[String(payment.bookingDate.prefix(7)), default: [0, 0, 0]][cents > 0 ? 0 : 1] += abs(cents)
                    months[String(payment.bookingDate.prefix(7)), default: [0, 0, 0]][2] += 1
                }
                #expect(months == bank.months, "\(home ?? "undecided")")
                #expect(try await desk.phone.ledger.accounts().count == 1)
            }
        }
    }
}
