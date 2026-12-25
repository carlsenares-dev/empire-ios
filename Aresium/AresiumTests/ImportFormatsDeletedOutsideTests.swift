import Foundation
import Testing
@testable import Aresium

/// One account whose statement and table have some of the same payments, written differently. An import of either is deleted or left out and
/// given again, on this phone or on one with its backup, and in the store an older version left: every payment that is in an import that
/// counts is counted once, and nothing else. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportFormatsDeletedOutsideTests {
    private typealias S = SeveralFormats
    private typealias Row = SeveralFormats.Row

    private static let life = S.life(1...5, seed: 3)
    private static func entries(_ months: ClosedRange<Int>) -> [S.Entry] { life.filter { months.contains($0.month) } }
    private static func file(_ format: S.Format, _ months: ClosedRange<Int>, _ home: String, name: String? = nil) -> ImportFile {
        S.file(format, entries(months).map { $0.row(in: format) }, home, name: name ?? "\(format)")
    }
    private static func lines(_ months: [Int], _ home: String) -> [String] { life.filter { months.contains($0.month) }.map { $0.line(home) }.sorted() }

    /// January to March in the first format and February to April in the second, asked about once where their kinds differ.
    private static func desk(_ first: S.Format, _ second: S.Format, _ home: String) async throws -> OutsideDesk {
        let desk = try await OutsideDesk.open(home, layouts: S.layouts)
        let mine = try #require(try await desk.brings(file(first, 1...3, home), to: [], new: entries(1...3).count).result.accountID)
        let taken = try await desk.brings(file(second, 2...4, home), to: [mine], new: entries(4...4).count, known: entries(2...3).count)
        #expect(taken.asked.count { $0 != .yes } == (first.kind == second.kind ? 0 : 1) && taken.result.accountID == mine)
        return desk
    }
    /// Deletes an import. With the last one of a learnt table its columns are forgotten, and the person confirms them again.
    private static func delete(_ name: String, in desk: OutsideDesk) async throws {
        try await desk.deleteImport(of: name)
        for layout in S.layouts { try await desk.phone.saveLayout(layout) }
    }
    private static func accounts(_ desk: OutsideDesk) async throws -> Set<String> { Set(try await desk.phone.ledger.accounts().map(\.id)) }

    nonisolated static let pairs: [[SeveralFormats.Format]] = [[.statement, .table], [.table, .statement], [.table, .other], [.numberedTable, .statement], [.mt940, .numberedOther]]

    /// One of the two is deleted: what only it had goes, and the rest stays. The same file again brings back only that, and then neither format
    /// brings anything.
    @Test(arguments: pairs, ["EUR", "GBP"]) func oneIsDeletedAndGivenAgain(_ formats: [SeveralFormats.Format], home: String) async throws {
        for (deleted, left, gone) in [(0, [2, 3, 4], 1), (1, [1, 2, 3], 4)] {
            let desk = try await Self.desk(formats[0], formats[1], home), months = deleted == 0 ? 1...3 : 2...4
            // What the page says before: how many go, and how many the other import has too.
            let plan = try await desk.phone.deletionPlan(try await desk.record("\(formats[deleted])").id)
            #expect(plan.deleted.count == Self.entries(gone...gone).count && plan.shared == Self.entries(2...3).count)
            try await Self.delete("\(formats[deleted])", in: desk)
            #expect(try await desk.countedLines() == Self.lines(left, home), "\(deleted)")
            let again = try await desk.brings(Self.file(formats[deleted], months, home, name: "again"), to: Self.accounts(desk),
                                              new: Self.entries(gone...gone).count, known: Self.entries(2...3).count)
            #expect(again.asked.count { $0 != .yes } <= 1)
            #expect(try await Self.accounts(desk).count == 1)
            for (index, format) in formats.enumerated() {
                try await desk.brings(Self.file(format, 1...4, home, name: "all \(index)"), to: Self.accounts(desk), new: 0, known: Self.entries(1...4).count)
            }
            #expect(try await desk.countedLines() == Self.lines([1, 2, 3, 4], home), "\(deleted)")
        }
    }

    /// Both are deleted, and one of them comes back: nothing remembers the other.
    @Test func bothAreDeleted() async throws {
        let desk = try await Self.desk(.statement, .table, "EUR")
        for name in ["statement", "table"] { try await desk.deleteImport(of: name) }
        #expect(try await desk.payments().isEmpty)
        try await desk.brings(Self.file(.table, 2...4, "EUR", name: "again"), to: [], new: Self.entries(2...4).count)
        #expect(try await desk.countedLines() == Self.lines([2, 3, 4], "EUR"))
    }

    /// The first import is left out, and the account goes on with the other format, also over the days that don't count now. Whatever is put back
    /// in after that, and in whatever order, each payment counts once.
    @Test(arguments: pairs, ["EUR", "GBP"]) func oneIsLeftOut(_ formats: [SeveralFormats.Format], home: String) async throws {
        let desk = try await Self.desk(formats[0], formats[1], home), first = try await desk.record("\(formats[0])").id
        try await desk.phone.setImportLeftOut(first, to: true)
        #expect(try await desk.countedLines() == Self.lines([2, 3, 4], home), "the other import has two of its months")
        let taken = try await desk.givesTruly(Self.file(formats[1], 1...4, home, name: "all"), Self.accounts(desk))
        #expect(taken.result.marked == 0 && taken.asked.allSatisfy { $0 == .yes })
        #expect(try await desk.countedLines() == Self.lines([1, 2, 3, 4], home))
        try await desk.phone.setImportLeftOut(first, to: false)
        #expect(try await desk.countedLines() == Self.lines([1, 2, 3, 4], home), "January isn’t there twice")
        for name in ["\(formats[1])", "all"] {
            try await desk.phone.setImportLeftOut(try await desk.record(name).id, to: true)
            #expect(try await desk.countedLines() == Self.lines(name == "all" ? [1, 2, 3] : [1, 2, 3, 4], home), "\(name)")
        }
        // The first format's next file has April, which is left out with the other one's files.
        try await desk.givesTruly(Self.file(formats[0], 3...4, home, name: "april"), Self.accounts(desk))
        #expect(try await desk.countedLines() == Self.lines([1, 2, 3, 4], home))
        try await desk.phone.setImportLeftOut(try await desk.record("all").id, to: false)
        #expect(try await desk.countedLines() == Self.lines([1, 2, 3, 4], home))
        #expect(try await Self.accounts(desk).count == 1)
    }

    /// Three formats have the same months. Two of them go, in any order, and the payments stay as long as one has them.
    @Test(arguments: [[0, 1], [1, 0], [0, 2], [2, 1], [1, 2]]) func twoOfThreeGo(_ deleted: [Int]) async throws {
        let formats: [S.Format] = [.statement, .table, .other], desk = try await OutsideDesk.open("EUR", layouts: S.layouts), count = Self.entries(1...2).count
        for (index, format) in formats.enumerated() {
            try await desk.brings(Self.file(format, 1...2, "EUR"), to: Self.accounts(desk), new: index == 0 ? count : 0, known: index == 0 ? 0 : count)
        }
        for index in deleted {
            try await Self.delete("\(formats[index])", in: desk)
            #expect(try await desk.countedLines() == Self.lines([1, 2], "EUR"), "\(formats[index])")
        }
        for index in deleted {
            let isFirst = index == deleted[0]
            try await desk.brings(Self.file(formats[index], 1...3, "EUR", name: "again \(index)"), to: Self.accounts(desk),
                                  new: isFirst ? Self.entries(3...3).count : 0, known: isFirst ? count : Self.entries(1...3).count)
        }
        #expect(try await desk.countedLines() == Self.lines([1, 2, 3], "EUR"))
        #expect(try await Self.accounts(desk).count == 1)
    }

    /// Two equal purchases, of which the table's file had only the first: with the statement's import the second goes, and comes back once.
    @Test(arguments: ["EUR", "GBP"]) func theSecondOfTwoGoesWithItsImport(home: String) async throws {
        let desk = try await Self.desk(.statement, .table, home), day = "2026-05-12"
        let written = [Row(day, -1_250, "QZ*CAFE", "KARTE", reference: "ST-A"), Row(day, -1_250, "QZ*CAFE", "KARTE", reference: "ST-B")]
        let mine = try await Self.accounts(desk), statement = S.file(.statement, written, home, name: "two")
        func count() async throws -> Int { try await desk.countedLines().count { $0.hasPrefix(day) } }
        try await desk.brings(statement, to: mine, new: 2)
        try await desk.brings(S.file(.table, [Row(day, -1_250, "Quarz Cafe")], home, name: "one"), to: mine, new: 0, known: 1)
        #expect(try await count() == 2)
        try await desk.deleteImport(of: "two")
        #expect(try await count() == 1)
        try await desk.brings(ImportFile(name: "two again", data: statement.data), to: mine, new: 1, known: 1)
        try await desk.deleteImport(of: "one")
        #expect(try await count() == 2)
        try await desk.brings(S.file(.table, [Row(day, -1_250, "Quarz Cafe"), Row(day, -1_250, "Quarz Cafe")], home, name: "both"), to: mine, new: 0, known: 2)
        #expect(try await count() == 2)
    }

    // MARK: a backup

    /// A backup between two formats, restored elsewhere: the next files, and deleting an import, do there what they do here.
    @Test(arguments: zip(pairs, ["EUR", "GBP", "EUR", "GBP", "GBP"])) func aBackupInBetween(_ formats: [SeveralFormats.Format], home: String) async throws {
        let here = try await Self.desk(formats[0], formats[1], home), there = try await here.restoredElsewhere()
        for desk in [here, there] {
            let mine = try await Self.accounts(desk)
            for (index, format) in formats.enumerated() {
                try await desk.brings(Self.file(format, 1...5, home, name: "all \(index)"), to: mine, new: index == 0 ? Self.entries(5...5).count : 0,
                                      known: Self.entries(1...(index == 0 ? 4 : 5)).count)
            }
            for name in ["\(formats[0])", "all 0"] { try await Self.delete(name, in: desk) }
            #expect(try await desk.countedLines() == Self.lines([1, 2, 3, 4, 5], home))
            try await desk.brings(Self.file(formats[0], 3...5, home, name: "again"), to: mine, new: 0, known: Self.entries(3...5).count)
            #expect(try await desk.countedLines() == Self.lines([1, 2, 3, 4, 5], home))
        }
    }

    /// The backup of the version before keeps which tables an import had. Where every file shows the account's number, that says which format it was.
    @Test(arguments: [[S.Format.statement, .numberedTable], [.numberedOther, .mt940], [.numberedTable, .numberedOther]], ["EUR", "GBP"])
    func anOlderBackupOfNumberedFiles(_ formats: [SeveralFormats.Format], home: String) async throws {
        let old = try await Self.desk(formats[0], formats[1], home), new = try await OutsideDesk.open(nil)
        try await new.phone.restore(try await old.phone.export().beforeFileAccounts().encoded())
        let mine = try await Self.accounts(new)
        // April was only in the second format, January only in the first.
        try await new.brings(Self.file(formats[0], 3...5, home, name: "one"), to: mine, new: Self.entries(5...5).count, known: Self.entries(3...4).count)
        try await new.brings(Self.file(formats[1], 1...5, home, name: "other"), to: mine, new: 0, known: Self.entries(1...5).count)
        #expect(try await new.countedLines() == Self.lines([1, 2, 3, 4, 5], home))
    }

    /// In backups from before imports kept their tables, and from before there were imports, the payments still show which format they came
    /// from: another format's rows are known, and a payment that the same format writes another way is new and to be checked, never lost.
    @Test(arguments: [[S.Format.statement, .numberedTable], [.numberedOther, .statement], [.numberedTable, .numberedOther]], [13, 12, 8])
    func importsWithoutTheirTables(_ formats: [SeveralFormats.Format], schema: Int) async throws {
        let old = try await OutsideDesk.open("EUR", layouts: S.layouts), months = 1...2, count = Self.entries(months).count
        let mine: Set = [try #require(try await old.brings(Self.file(formats[0], months, "EUR"), to: [], new: count).result.accountID)]
        let export = try await old.phone.export(), new = try await OutsideDesk.open(nil)
        let backup = switch schema {
        case 13: export.beforeFileAccounts()
        case 12: export.beforeHomeCurrency(schema: schema)
        default: export.beforeImportHistory(schema: schema)
        }
        try await new.phone.restore(try backup.encoded())
        for layout in S.layouts { try await new.phone.saveLayout(layout) }
        // The rent under another name.
        let rent = try #require(Self.entries(1...1).first { $0.text == "Rent" }), again = Row(rent.day, rent.cents, "Tavrix GmbH", "Sagt danke")
        try await new.brings(S.file(formats[0], [again], "EUR", name: "another name"), to: mine, new: 1, marked: 1)
        #expect(try await new.checksTruly { _ in 2 } == 1)
        try await new.brings(Self.file(formats[1], months, "EUR"), to: mine, new: 0, known: count)
        #expect(try await new.countedLines().count == count + 1)
    }

    // MARK: a store of an older version

    /// The bank's statement writes every second shop another way and leaves the others out.
    private static func written(_ bookings: [OutsideBooking]) -> [Row] {
        bookings.enumerated().map { index, booking in
            index % 2 == 0 ? Row(booking.day, booking.cents, "QZ*\(booking.shop.uppercased()) 4711", "Kartenzahlung") : Row(booking.day, booking.cents, "", "KARTE")
        }
    }

    /// Whose store has only tables of a bank: its first statement is asked about once, and brings only what is new. After that the two take
    /// turns.
    @Test func theFirstStatementAfterAnUpdate() async throws {
        let bank = Build47Store.Bank.n26, desk = OutsideDesk(try await PhoneTest.backend(storage: try await Build47Store.opened())), first = bank.bookings(1...1)[0]
        let mine: Set = [try #require(try await desk.payments().first { $0.counterparty == first.shop && $0.bookingDate.hasPrefix(first.day) }).account]
        let last = 3, each = bank.bookings(1...1).count, others = try await desk.countedLines().count - each * last
        func statement(_ months: ClosedRange<Int>) -> ImportFile {
            S.file(.statement, Self.written(bank.bookings(months)), "EUR", number: S.number(5), name: "statement \(months)")
        }
        let asked = try await desk.brings(statement(1...(last + 1)), to: mine, new: each, known: each * last).asked
        #expect(asked == [.sameAccount(mine.first ?? "", found: each * last)])
        for (index, months) in [last...(last + 2), (last + 1)...(last + 3), 1...(last + 3), 1...(last + 3)].enumerated() {
            let file = index % 2 == 0 ? bank.table(bank.bookings(months), name: "table \(months)") : statement(months)
            let taken = try await desk.givesTruly(file, mine)
            #expect(taken.result.added == (index < 2 ? each : 0) && taken.result.already == each * (index < 2 ? 2 : last + 3), "\(months)")
            #expect(taken.result.marked == 0 && taken.asked.allSatisfy { $0 == .yes }, "\(months): \(taken.asked)")
        }
        #expect(try await desk.countedLines(in: mine.first) == bank.bookings(1...(last + 3)).lines(open: "EUR"))
        #expect(try await desk.countedLines().count == others + each * (last + 3), "nothing else has changed")
    }

    /// Whose store has an account's statements: the bank's table with the number on it, the first of its format, brings only what is new. So does the
    /// statement with what only the table had.
    @Test(arguments: [Build47Store.Bank.vr, .c24]) func theFirstNumberedTableAfterAnUpdate(_ bank: Build47Store.Bank) async throws {
        let desk = OutsideDesk(try await PhoneTest.backend(storage: try await Build47Store.opened())), number = Build47Store.ibans[bank == .vr ? 0 : 1]
        let mine: Set = ["iban:" + number], start = bank == .vr ? 3 : 4, each = bank.bookings(1...1).count, before = try await desk.countedLines()
        func table(_ months: ClosedRange<Int>) -> ImportFile { S.file(.numberedTable, Self.written(bank.bookings(months)), "EUR", number: number, name: "table \(months)") }
        #expect(try await desk.brings(table(start...7), to: mine, new: each, known: each * (7 - start)).asked == [])
        let statement = OutsideFiles.camt(bank.bookings(6...8), number: number, name: "statement")
        #expect(try await desk.brings(statement, to: mine, new: each, known: each * 2).asked == [])
        #expect(try await desk.brings(table(start...8), to: mine, new: 0, known: each * (9 - start)).asked == [])
        #expect(try await desk.countedLines() == (before + bank.bookings(7...8).lines()).sorted())
    }
}
