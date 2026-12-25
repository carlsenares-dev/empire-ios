import Foundation
import Testing
@testable import Aresium

/// One account whose bank writes files of two kinds, which can name a booking differently: it counts once, whatever sent the file to
/// the account. Files of one kind are told apart as before. Every file is made up and read by the real engine.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportTwoFormatsTests {
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking
    private static let number = "iban:" + F.iban

    /// Ten bookings a month, as the statement and as the table name them: three have another name, one has none in the table.
    private static func statement(_ months: ClosedRange<Int>, _ code: String = "EUR") -> [B] { rows(months, code, ["QG*BERLIN 0042", "LW HOLDING", "TVRX 77", "Quarz Bank"]) }
    private static func table(_ months: ClosedRange<Int>, _ code: String = "EUR") -> [B] { rows(months, code, ["Quarz Garden", "Lumen Works", "Tavrix Books", ""]) }
    private static func rows(_ months: ClosedRange<Int>, _ code: String, _ names: [String]) -> [B] {
        months.flatMap { month in
            (1...10).map { day in
                let name = day % 2 == 0 && day < 10 ? names[day / 2 - 1] : "Quarz Kiosk \(day)"
                return B(String(format: "2026-%02d-%02d", month, day), -(month * 10_000 + day * 10), name, name.isEmpty ? "" : "Purchase", code)
            }
        }
    }

    /// The statement from January to June, and the table of March, which is from the same account.
    private static func both() async throws -> OutsideDesk {
        let desk = try await OutsideDesk.open("EUR")
        #expect(try await desk.add(F.camt(statement(1...6), name: "statement")) == 60)
        #expect(try await desk.add(F.bank(table(3...3), name: "march"), .sameAccount) == 0)
        return desk
    }

    // MARK: whatever sends a file there

    @Test func laterFilesOfTheOtherKind() async throws {
        let desk = try await Self.both()
        #expect(try await desk.add(F.bank(Self.table(3...4), name: "april")) == 0)
        #expect(desk.result(of: "april")?.already == 20)
        #expect(try await desk.phone.ledger.importMarks().isEmpty)
        #expect(try await desk.lines() == Self.statement(1...6).lines())
        // What the store has keeps its name.
        #expect(try await desk.payments().contains { $0.counterparty == "Tavrix Books" } == false)
    }

    /// Either kind first, then by turns, each file with a month the store has and one it hasn't.
    @Test(arguments: [true, false], ["EUR", "GBP"]) func byTurns(tableFirst: Bool, home: String) async throws {
        let desk = try await OutsideDesk.open(home)
        for month in 1...5 {
            let months = max(1, month - 1)...month, isTable = (month % 2 == 1) == tableFirst
            let file = isTable ? F.bank(Self.table(months, home), name: "\(month)") : F.camt(Self.statement(months, home), name: "\(month)")
            if month == 1, isTable, home != "EUR" { try await desk.take(file, to: .new("Mine")) } else {
                // Its kind is new once: from then on the account has both.
                #expect(try await desk.add(file, month == 2 ? .sameAccount : nil) == 10, "file \(month)")
            }
            #expect(try await desk.lines() == Self.statement(1...month, home).lines(), "file \(month)")
        }
        #expect(try await desk.phone.ledger.accounts().count == 1)
        #expect(try await desk.phone.ledger.importMarks().isEmpty)
    }

    /// The file belongs to one account and is moved to the one that has its payments.
    @Test func anotherAccountIsPicked() async throws {
        let desk = try await OutsideDesk.open("EUR")
        #expect(try await desk.add(F.bank(Self.table(2...2), name: "february")) == 10)
        #expect(try await desk.add(F.camt(Self.statement(3...3), name: "march")) == 10)
        await desk.give(F.bank(Self.table(3...3), name: "table"))
        let window = try await desk.window()
        #expect(window.overlap?.beginsAccount == false && window.account != nil)
        window.changeAccount(to: .stored(Self.number))
        await window.settled()
        #expect(window.question?.content?.newCount == 0 && window.question?.content?.alreadyCount == 10)
        try await desk.yes(window)
        #expect(try await desk.lines() == (Self.table(2...2) + Self.statement(3...3)).lines())
    }

    /// Two payments aren't enough for a question: the person picks the account by hand.
    @Test(arguments: ["GBP", "USD"]) func anAccountPickedWithoutAQuestion(home: String) async throws {
        let desk = try await OutsideDesk.open(home)
        #expect(try await desk.add(F.camt(Self.statement(1...1, home), name: "statement")) == 10)
        let two = [1, 3].map { Self.table(1...1, home)[$0] }
        await desk.give(F.bank(two, name: "table"))
        let window = try await desk.window()
        #expect(window.overlap == nil && !window.canConfirm)
        window.changeAccount(to: .stored(Self.number))
        await window.settled()
        #expect(window.question?.content?.newCount == 0)
        try await desk.yes(window)
        #expect(try await desk.lines() == Self.statement(1...1, home).lines())
    }

    /// A table that names the account's number goes to its account without a question. It is another format than the statement.
    @Test(arguments: [true, false]) func oneNumber(tableFirst: Bool) async throws {
        let desk = try await OutsideDesk.open("EUR")
        let table = F.bank(Self.table(1...3), number: F.iban, name: "table"), statement = F.camt(Self.statement(1...3), name: "statement")
        #expect(try await desk.add(tableFirst ? table : statement) == 30)
        #expect(try await desk.add(tableFirst ? statement : table) == 0)
        #expect(try await desk.phone.ledger.importMarks().isEmpty)
        // Two kinds of statement are one format: a name written anew is a payment to check.
        guard !tableFirst else { return }
        var again = Self.statement(1...3)
        again[0].shop = "River Books"
        #expect(try await desk.add(F.mt940(again, code: "EUR", name: "again")) == 1)
        #expect(desk.result(of: "again")?.marked == 1)
    }

    // MARK: one kind

    /// A payment that both kinds brought is found by the table's own words. Another name in the same table is another booking.
    @Test func theSameKindIsToldApart() async throws {
        let desk = try await Self.both()
        var march = Self.table(3...3)
        march[0].shop = "River Books"
        #expect(try await desk.add(F.bank(march, name: "again")) == 1)
        #expect(desk.result(of: "again")?.marked == 1)
        #expect(try await desk.add(F.bank(Self.table(3...3) + [B("2026-03-01", -30_010, "Novel Shop", "Second", "EUR")], name: "one more")) == 1)
    }

    /// The person names a new account for a file of a kind the stored one has, and then says that it is from that one: what the
    /// question says it adds is what it adds.
    @Test func theQuestionSaysWhatIsAdded() async throws {
        let desk = try await OutsideDesk.open("GBP"), rows = Self.table(1...1, "GBP")
        try await desk.take(F.bank(rows, name: "table"), to: .new("Mine"))
        var again = rows
        again[0].shop = "River Books"
        await desk.give(F.bank(again, name: "again"))
        let window = try await desk.window()
        window.changeAccount(to: .new("Other"))
        await window.settled()
        #expect(window.overlap?.rows.count == 10 && window.overlap?.adds == 1)
        #expect(await window.says(.sameAccount))
        await desk.imports.pendingImportsFinished()
        #expect(desk.result(of: "again")?.added == 1 && desk.result(of: "again")?.marked == 1)
    }

    /// An import that doesn't know its tables could be of the file's format: nothing is taken for the same then.
    @Test func anImportOfUnknownFormat() async throws {
        let desk = try await OutsideDesk.open("EUR"), rows = Self.table(1...1)
        #expect(try await desk.add(F.camt(rows, name: "statement")) == 10)
        #expect(try await desk.add(F.bank(rows, number: F.iban, name: "table")) == 0)
        var export = try await desk.phone.export()
        let place = try #require(export.imports.firstIndex { $0.fileName == "table" })
        export.imports[place].tables = nil
        let other = try await OutsideDesk.open(nil)
        try await other.phone.restore(export.encoded())
        var again = rows
        again[0].shop = "River Books"
        #expect(try await other.add(F.bank(again, number: F.iban, name: "again")) == 1)
        #expect(other.result(of: "again")?.marked == 1)
    }

    // MARK: an import has one format

    private static func zip(_ files: [ImportFile], name: String) -> ImportFile {
        .zip(files.map { ($0.name, $0.data) }, name: name)
    }

    enum Mix: CaseIterable { case statementAndTable, tableAndStatement, twoTables, withoutHeadings, separators, camtAndMt940 }

    /// A ZIP with files in two formats isn't imported, whether they have the same month or one after the other. One by one, each payment
    /// counts once.
    @Test(arguments: Mix.allCases, [1, 2]) func aZipOfTwoFormats(_ mix: Mix, second: Int) async throws {
        var bare = F.layout(hasNumber: true), commas = F.layout(hasNumber: true)
        (bare.header, bare.columnCount) = ([], 6)
        commas.separator = ","
        let desk = try await OutsideDesk.open("EUR", layouts: [F.layout(hasNumber: true), bare, commas])
        let statement = F.camt(Self.statement(1...1), name: "a.xml"), table = F.bank(Self.table(1...1), number: F.iban, name: "a.csv")
        let own = F.table(Self.table(second...second), number: F.iban, name: "b.csv"), months = Set([1, second])
        let files = switch mix {
        case .statementAndTable: [statement, F.bank(Self.table(second...second), number: F.iban, name: "b.csv")]
        case .tableAndStatement: [table, F.camt(Self.statement(second...second), name: "b.xml")]
        case .twoTables: [table, own]
        case .withoutHeadings: [statement, ImportFile(name: "b.csv", data: Data(own.data.drop { $0 != 0x0A }.dropFirst()))]
        case .separators: [F.table(Self.table(1...1), number: F.iban, name: "a.csv"),
                           ImportFile(name: "b.csv", data: Data(String(decoding: own.data, as: UTF8.self).replacing(";", with: ",").utf8))]
        case .camtAndMt940: [statement, F.mt940(Self.statement(second...second), code: "EUR", name: "b.sta")]
        }
        await desk.give(Self.zip(files, name: "both.zip"))
        #expect(desk.reason(of: "both.zip") == .severalFormats)
        #expect(try await desk.payments().isEmpty)
        #expect(try await desk.fileNames().isEmpty)
        #expect(try await desk.add(files[0]) == 10)
        // CAMT and MT940 are one format: the names are the same here.
        #expect(try await desk.add(files[1]) == (months.count - 1) * 10)
        #expect(try await desk.phone.ledger.importMarks().isEmpty)
    }

    /// The files of one format in a ZIP are one import, however their headings are spelled: the statement's payments are known.
    @Test func aZipOfOneFormat() async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: [F.layout(hasNumber: true)]), rows = Self.table(1...2)
        let first = F.table(Array(rows.prefix(12)), number: F.iban, name: "a.csv"), second = F.table(Array(rows.suffix(12)), number: F.iban, name: "b.csv")
        let spelled = Data(String(decoding: second.data, as: UTF8.self).replacing("\"Name\"", with: "\"NAME\"").utf8)
        #expect(spelled != second.data)
        #expect(try await desk.add(Self.zip([first, ImportFile(name: "b.csv", data: spelled)], name: "tables.zip")) == 20)
        #expect(try await desk.add(F.camt(Self.statement(1...2), name: "statement")) == 0)
        #expect(desk.result(of: "statement")?.already == 20)
    }

    /// One of the files names the account's number and the other leaves it out: they are one table, so a later file of it without the
    /// number has no other format, and another payment of a known one's day and amount is new.
    @Test func aZipWhereOneFileShowsTheNumber() async throws {
        let desk = try await OutsideDesk.open("EUR"), february = Self.table(2...2)
        #expect(try await desk.add(Self.zip([F.bank(Self.table(1...1), number: F.iban, name: "a.csv"), F.bank(february, name: "b.csv")], name: "both.zip")) == 20)
        let other = B(february[7].day, february[7].cents, "River Books", "Order", "EUR")
        #expect(try await desk.add(F.bank(Array(february.prefix(4)) + [other], name: "later"), .sameAccount) == 1)
        #expect(desk.result(of: "later")?.marked == 1)
        #expect(try await desk.add(F.camt(Self.statement(1...2), name: "statement")) == 0)
    }

    /// A store of build 47 whose imports are one of a ZIP: no import kept its kind or its tables.
    private static func updated(_ desk: OutsideDesk, name: String = "Export.ZIP") async throws -> OutsideDesk {
        var export = try await desk.phone.export().beforeFileAccounts()
        let first = try #require(export.imports.last)
        export.imports = [LedgerImport(id: first.id, account: first.account, fileName: name, importedAt: first.importedAt, earlier: false,
                                       newCount: export.payments.count, alreadyCount: 0, markedCount: 0)]
        for index in export.payments.indices {
            export.payments[index].importIDs = [first.id]
            export.payments[index].keyImports = [export.payments[index].key: [first.id]]
        }
        let updated = try await OutsideDesk.open(nil)
        try await updated.phone.restore(try export.encoded())
        return updated
    }

    /// There a ZIP could hold a statement beside a table, all in the statement's account. Another payment of a day and an amount that it
    /// has isn't left out, whether it comes in a table without the account's number, with it, or in a statement, and whatever the ZIP's
    /// name was.
    @Test(arguments: 0..<3, ["Export.ZIP", "year.csv"]) func aMixedZipFromBefore(later: Int, name: String) async throws {
        let before = try await OutsideDesk.open("EUR"), february = Self.table(2...2)
        #expect(try await before.add(F.camt(Self.statement(1...1), name: "a")) == 10)
        #expect(try await before.add(F.bank(february, number: F.iban, name: "b")) == 10)
        let desk = try await Self.updated(before, name: name), other = B(february[7].day, february[7].cents, "River Books", "Order", "EUR")
        let files = [F.bank(Array(february.prefix(4)) + [other], name: "later"), F.bank([other], number: F.iban, name: "later"), F.camt([other], name: "later")]
        #expect(try await desk.add(files[later], later == 0 ? .sameAccount : nil) == 1)
        #expect(desk.result(of: "later")?.marked == 1)
    }

    /// The same where the table came first in the ZIP, so that the account is the table's: its id tells only of that one.
    @Test(arguments: ["Export.ZIP", "year.csv"]) func aMixedZipInATablesAccount(name: String) async throws {
        let before = try await OutsideDesk.open("EUR", layouts: [F.layout()]), january = Self.table(1...1)
        #expect(try await before.add(F.table(Self.table(2...2) + january.prefix(6), name: "a")) == 16)
        #expect(try await before.add(F.camt(january, name: "b"), .sameAccount) == 4)
        let desk = try await Self.updated(before, name: name), other = B(january[7].day, january[7].cents, "River Books", "Order", "EUR")
        #expect(try await desk.add(F.camt(Array(january[3..<7]) + [other], name: "later"), .sameAccount) == 1)
        #expect(desk.result(of: "later")?.marked == 1)
    }

    /// A ZIP of statements, or of tables, from there: what the other one names differently is known.
    @Test(arguments: [true, false]) func aZipOfOneFormatFromBefore(statements: Bool) async throws {
        let before = try await OutsideDesk.open("EUR"), files = [F.camt(Self.statement(1...1), name: "statement"), F.bank(Self.table(1...1), number: F.iban, name: "table")]
        #expect(try await before.add(files[statements ? 0 : 1]) == 10)
        let desk = try await Self.updated(before)
        #expect(try await desk.add(files[statements ? 1 : 0]) == 0)
        #expect(desk.result(of: statements ? "table" : "statement")?.already == 10)
        #expect(try await desk.phone.ledger.importMarks().isEmpty)
    }

    /// Headings like the names of a statement's fields: such a table is a table, in a ZIP and from before.
    @Test(arguments: [["Acct", "BookgDt", "Name", "Text", "Amt", "Ccy"], ["Acct", "ValDt", ":61:", ":86:", "Amt", "Ccy"]])
    func aTableWithAStatementsWords(_ header: [String]) async throws {
        var layout = F.layout(hasNumber: true)
        layout.header = header
        func file(_ rows: [B], _ name: String) -> ImportFile {
            let own = F.table(rows, number: F.iban, name: name).data
            return ImportFile(name: name, data: Data((layout.header.joined(separator: ";") + "\n").utf8) + own.drop { $0 != 0x0A }.dropFirst())
        }
        let before = try await OutsideDesk.open("EUR", layouts: [layout]), rows = Self.table(1...2)
        #expect(try await before.add(Self.zip([file(Array(rows.prefix(10)), "a.csv"), file(Array(rows.suffix(10)), "b.csv")], name: "both.zip")) == 20)
        let desk = try await Self.updated(before, name: "table.csv"), other = B(rows[7].day, rows[7].cents, "River Books", "Order", "EUR")
        #expect(try await desk.add(file([other], "later")) == 1)
        #expect(desk.result(of: "later")?.marked == 1)
        #expect(try await desk.add(F.camt(Self.statement(1...2), name: "statement")) == 0)
        // One beside a statement is refused.
        await desk.give(Self.zip([F.camt(Self.statement(3...3), name: "a.xml"), file(Self.table(3...3), "b.csv")], name: "mixed.zip"))
        #expect(desk.reason(of: "mixed.zip") == .severalFormats)
    }

    /// A table with a column more or less, such as an empty one at the end of each line, is the same one: in a store of build 47, which has
    /// only its rows, and now.
    @Test(arguments: [true, false], [true, false]) func aTableWithOneMoreColumn(isOld: Bool, isFirst: Bool) async throws {
        func file(_ rows: [B], _ name: String, hasMore: Bool) -> ImportFile {
            let lines = String(decoding: F.table(rows, number: F.iban, name: name).data, as: UTF8.self).components(separatedBy: "\n")
            return ImportFile(name: name, data: Data(lines.map { $0.isEmpty || !hasMore ? $0 : $0 + ";" }.joined(separator: "\n").utf8))
        }
        let before = try await OutsideDesk.open("EUR", layouts: [F.layout(hasNumber: true)]), january = Self.table(1...1)
        #expect(try await before.add(file(january, "table", hasMore: isFirst)) == 10)
        let desk = isOld ? try await Self.updated(before, name: "table.csv") : before
        let other = B(january[7].day, january[7].cents, "River Books", "Order", "EUR")
        #expect(try await desk.add(file(Array(january.prefix(4)) + [other], "later", hasMore: !isFirst)) == 1)
        #expect(desk.result(of: "later")?.marked == 1)
    }

    /// The reader tells by the files, not by the payments it takes from them: a statement that only repeats the table's, or has none, and
    /// an Excel file, which it doesn't read in a ZIP.
    @Test(arguments: 0..<3) func aZipIsToldByItsFiles(other: Int) async throws {
        let desk = try await OutsideDesk.open("EUR"), rows = Self.table(1...1)
        let others = [F.camt(rows, name: "b.xml"), F.camt([], name: "b.xml"), F.excel(rows, name: "b.xlsx")]
        await desk.give(Self.zip([F.bank(rows, number: F.iban, name: "a.csv"), others[other]], name: "both.zip"))
        #expect(desk.reason(of: "both.zip") == .severalFormats)
        #expect(try await desk.payments().isEmpty)
    }

    /// The statement and the table are the same payments only where they have the same amount, to its last decimal.
    @Test func anAmountWithMoreDecimals() async throws {
        let desk = try await OutsideDesk.open("EUR")
        func file(_ file: ImportFile, _ amount: String, _ decimals: String) -> ImportFile {
            ImportFile(name: file.name, data: Data(String(decoding: file.data, as: UTF8.self).replacingOccurrences(of: amount, with: decimals).utf8))
        }
        let one = B("2026-01-05", -1_250, "Quarz Garden", "KARTE", "EUR"), two = B("2026-01-05", -1_250, "River Books", "Order", "EUR")
        #expect(try await desk.add(file(F.camt([one], name: "statement"), "12.50", "12.501")) == 1)
        // With three decimals the table's amount could be thousands.
        #expect(try await desk.add(file(F.bank([two], number: F.iban, name: "table"), "12,50", "12,5040")) == 1)
        #expect(desk.result(of: "table")?.marked == 1)
        #expect(try await desk.payments().compactMap { Double($0.amount) }.sorted() == [-12.504, -12.501])
    }

    // MARK: which one

    /// One payment is stored, the other kind has three of its day and amount: the one with its name is known, in any order.
    @Test(arguments: 0..<6) func theOneWithTheNameIsKnown(order: Int) async throws {
        let desk = try await OutsideDesk.open("EUR"), more = Array(Self.table(1...1).filter { $0.shop.hasPrefix("Quarz Kiosk") })
        func seven(_ shop: String, _ text: String = "Purchase") -> B { B("2026-01-20", -700, shop, text, "EUR") }
        #expect(try await desk.add(F.bank(more + [seven("Quarz Kiosk")], name: "table")) == more.count + 1)
        var left = [seven("Tavrix"), seven("Quarz Kiosk"), seven("Quarz Kiosk", "Second")]
        let first = left.remove(at: order % 3), second = left.remove(at: order / 3)
        #expect(try await desk.add(F.camt(more + [first, second] + left, name: "statement"), .sameAccount) == 2)
        #expect(try await desk.payments().filter { $0.amountValue == -7 }.compactMap(\.counterparty).sorted() == ["Quarz Kiosk", "Quarz Kiosk", "Tavrix"])
    }

    /// Three tables of one account. A row of the last one whose words an earlier file had for a payment of another row can't be a payment
    /// that came with those: the row that can be either takes that one, in any order.
    @Test(arguments: [true, false]) func aRowWithOneChoiceGetsIt(flexibleFirst: Bool) async throws {
        let other = CsvLayout(separator: ";", header: ["Day", "Who", "What", "Sum", "Currency"], dateFormat: "YYYY-MM-DD", numberFormat: "en",
                              columns: .init(date: 0, amount: 3, counterparty: [1], text: [2], currency: 4))
        let desk = try await OutsideDesk.open("EUR", layouts: [F.layout(), other])
        let more = Self.table(1...1).filter { $0.shop.hasPrefix("Quarz Kiosk") }
        func seven(_ shop: String, _ text: String = "Purchase") -> B { B("2026-01-20", -700, shop, text, "EUR") }
        #expect(try await desk.add(F.table(more + [seven("Beta"), seven("Epsilon"), seven("Delta")], name: "first")) == more.count + 3)
        // "Gamma" is taken for Beta, "Delta" is there.
        let second = F.data([other.header] + F.cells(more + [seven("Gamma"), seven("Delta")], hasCurrency: true))
        #expect(try await desk.add(ImportFile(name: "second", data: second), .sameAccount) == 0)
        // Beta takes its own payment, which leaves Gamma only Epsilon. The one without a name could be Delta too.
        let rest = [seven("", "Order"), seven("Beta"), seven("Gamma")]
        #expect(try await desk.add(Build47Store.n26(more + (flexibleFirst ? rest : rest.reversed()), name: "third"), .sameAccount) == 0)
        #expect(try await desk.phone.ledger.importMarks().isEmpty)
        #expect(try await desk.payments().count == more.count + 3)
    }

    /// Every way three rows can fit three payments: as many pairs as there can be, and a row that agrees is never the one that is left.
    @Test func asManyPairsAsCanBeMade() {
        func size(_ canPair: (Int, Int) -> Bool) -> Int {
            [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]].map { order in (0..<3).count { canPair($0, order[$0]) } }.max() ?? 0
        }
        for bits in 0..<512 {
            func canPair(_ row: Int, _ candidate: Int) -> Bool { bits & (1 << (row * 3 + candidate)) != 0 }
            for agreeing in [0, 0b001_010_100, 0b111_000_010, 0b110_011_101, 511] {
                func agrees(_ row: Int, _ candidate: Int) -> Bool { agreeing & (1 << (row * 3 + candidate)) != 0 }
                let pairs = ImportGroupMatch.asManyPairs(of: [0, 1, 2], with: [0, 1, 2], canPair: canPair, fits: agrees)
                #expect(pairs.allSatisfy { canPair($0.key, $0.value) } && Set(pairs.values).count == pairs.count, "\(bits)")
                #expect(pairs.count == size(canPair), "\(bits): \(pairs)")
                let fitting = pairs.keys.count { row in (0..<3).contains { canPair(row, $0) && agrees(row, $0) } }
                #expect(fitting >= size { canPair($0, $1) && agrees($0, $1) }, "\(bits) \(agreeing): \(pairs)")
            }
        }
    }

    // MARK: what is stored

    /// Deleted, the table's kind is new again; left out, it is still the account's.
    @Test(arguments: [true, false]) func withoutTheTablesImports(isDeleted: Bool) async throws {
        let desk = try await Self.both()
        #expect(try await desk.add(F.bank(Self.table(3...4), name: "april")) == 0)
        for name in ["march", "april"] {
            if isDeleted { try await desk.deleteImport(of: name) } else { try await desk.leaveOut(name) }
        }
        #expect(try await desk.lines() == Self.statement(1...6).lines())
        #expect(try await desk.add(F.bank(Self.table(3...4), name: "again"), isDeleted ? .sameAccount : nil) == 0)
        #expect(try await desk.lines() == Self.statement(1...6).lines())
    }

    @Test func aRestoredBackup() async throws {
        let desk = try await OutsideDesk.open(nil)
        try await desk.phone.restore(try await Self.both().phone.export().encoded())
        #expect(try await desk.add(F.bank(Self.table(6...7), name: "july")) == 10)
        #expect(try await desk.lines() == (Self.statement(1...6) + Self.table(7...7)).lines())
    }

    /// The imports of an older store don't say which kind their file was: it is their account's.
    @Test(arguments: [true, false]) func anOlderStore(hasNumber: Bool) async throws {
        let desk = OutsideDesk(try await PhoneTest.backend(storage: Build47Store.opened())), number = Build47Store.ibans[1]
        try await desk.phone.saveLayout(F.layout())
        let before = try await desk.lines(), stored = Build47Store.Bank.c24.bookings(4...6)
        let table = stored.enumerated().map { $0.offset % 4 == 0 ? B($0.element.day, $0.element.cents, "River Books \($0.offset)", "Order", "EUR") : $0.element }
        #expect(try await desk.add(hasNumber ? F.bank(table, number: number, name: "table") : F.table(table, name: "table"), hasNumber ? nil : .sameAccount) == 0)
        #expect(try await desk.lines() == before)
        #expect(try await desk.phone.ledger.importMarks().isEmpty)
    }

    /// Two accounts with the same fee every month: each one's files count it.
    @Test func twoAccountsKeepTheirOwn() async throws {
        let desk = try await OutsideDesk.open("EUR"), card = Self.rows(1...4, "EUR", ["One", "Two", "Three", "Four"]).map { B($0.day, $0.cents - 1, $0.shop, $0.text, "EUR") }
        func fees(_ months: ClosedRange<Int>) -> [B] { months.map { B("2026-0\($0)-28", -490, "", "Fee", "EUR") } }
        #expect(try await desk.add(F.camt(Self.statement(1...3) + fees(1...3), name: "statement")) == 33)
        #expect(try await desk.add(F.bank(fees(1...3), name: "card"), .other) == 3)
        #expect(try await desk.add(F.bank(Array(card.suffix(10)) + fees(4...4), name: "card's april")) == 11)
        #expect(try await desk.add(F.camt(Self.statement(4...4) + fees(4...4), name: "april")) == 11)
        #expect(try await desk.lines().count { $0.contains(" -4.9 ") } == 8)
    }
}

private extension OutsideDesk {
    /// Gives a file and answers what its window asks: with `answer` whether another account's payments are the same, which it has to
    /// ask then; anything else with Yes. Returns how many payments it added.
    func add(_ file: ImportFile, _ answer: ImportAnswers.Overlap.Answer? = nil, at place: SourceLocation = #_sourceLocation) async throws -> Int {
        await give(file)
        if let answer {
            let window = try await window(), overlap = try #require(window.overlap, "\(file.name) doesn’t ask", sourceLocation: place)
            #expect(await window.says(answer), sourceLocation: place)
            await imports.pendingImportsFinished()
            if answer == .sameAccount { #expect(result(of: file.name)?.added == overlap.adds, "not what the window said", sourceLocation: place) }
        } else if imports.question != nil {
            let window = try await window()
            #expect(window.overlap == nil, "\(file.name) asks", sourceLocation: place)
            try await yes(window)
        }
        #expect(imports.question == nil, "\(file.name) still asks", sourceLocation: place)
        return try #require(result(of: file.name), sourceLocation: place).added
    }
}
