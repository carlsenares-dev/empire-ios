import Foundation
import Testing
@testable import Aresium

/// What the app is known not to get right when one account's files come in several formats, or two accounts' files in one. Each test says what
/// happens today, so that a change shows; none of it is a promise. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportFormatLimitsOutsideTests {
    private typealias S = SeveralFormats
    private typealias Row = SeveralFormats.Row

    private static let day = "2026-02-10"

    /// A desk whose one account took these days of January in these formats.
    private static func desk(_ formats: [S.Format], _ home: String = "EUR") async throws -> (desk: OutsideDesk, mine: Set<String>) {
        let desk = try await OutsideDesk.open(home, layouts: S.layouts)
        var mine: Set<String> = []
        for (index, format) in formats.enumerated() {
            let file = S.file(format, january(format), home, name: "january \(format)")
            mine.insert(try #require(try await desk.givesTruly(file, mine).result.accountID))
            #expect(try await desk.payments().count == 6, "\(index)")
        }
        #expect(mine.count == 1)
        return (desk, mine)
    }
    /// Written the same way by all of them.
    private static func january(_ format: S.Format) -> [Row] { (1...6).map { Row(S.day(1, $0), -1_000 - $0, "Quarz Shop \($0)", "Purchase \($0)") } }

    private static func count(_ desk: OutsideDesk) async throws -> Int { try await desk.countedLines().count { $0.hasPrefix("2026-02") } }

    // MARK: counted once instead of twice

    /// Two different payments of one day and amount, each only in one format's files: they count as one, without a word. So does the second of two
    /// equal purchases that comes in a file of its own, after a file of the other format had the first.
    @Test(arguments: ["Tavrix Books", "Quarz Cafe"], ["EUR", "GBP"]) func limitTwoPaymentsThatNoFileHasTogether(second: String, home: String) async throws {
        let (desk, mine) = try await Self.desk([.statement, .table], home), written = "QZ*CAFE 4711"
        try await desk.brings(S.file(.statement, [Row(Self.day, -1_250, written, "KARTE")], home, name: "statement"), to: mine, new: 1)
        try await desk.brings(S.file(.table, [Row(Self.day, -1_250, second)], home, name: "table"), to: mine, new: 0, known: 1)
        #expect(try await Self.count(desk) == 1, "there are two")
        #expect(try await desk.payments().filter { $0.bookingDate.hasPrefix(Self.day) }.map(\.counterparty) == [written])
        // A file of either format that has both puts it right.
        try await desk.brings(S.file(.table, [Row(Self.day, -1_250, "Quarz Cafe"), Row(Self.day, -1_250, second)], home, name: "both"), to: mine, new: 1, known: 1)
        #expect(try await Self.count(desk) == 2)
    }

    /// A Yes for a file that is another account's, with little on this one's days that it doesn't have: what both accounts have on one day counts
    /// once, in that file and in every later one of its format. Deleting those imports puts it right.
    @Test(arguments: ["EUR", "GBP"]) func limitAWrongYes(home: String) async throws {
        func rows(_ months: ClosedRange<Int>, isMine: Bool) -> [Row] {
            months.flatMap { month -> [Row] in
                let fee = Row(S.day(month, 25), -500, isMine ? "Quarz Bank" : "Tavrix Bank", "Fee")
                // The other account buys something only every third month.
                return isMine ? [fee, Row(S.day(month, 10), -1_000 - month, "Quarz Shop")] : month % 3 == 1 ? [fee, Row(S.day(month, 12), -2_000 - month, "Quarz Shop")] : [fee]
            }
        }
        let desk = try await OutsideDesk.open(home, layouts: S.layouts)
        let mine = try #require(try await desk.brings(S.file(.table, rows(1...6, isMine: true), home, name: "mine"), to: [], new: 12).result.accountID)
        let window = try #require(try await desk.opens(S.file(.other, rows(1...6, isMine: false), home, name: "theirs")))
        #expect(window.overlap?.rows.count == 6 && window.overlap?.adds == 2)
        #expect(await window.says(.sameAccount), "which it isn’t")
        await desk.imports.pendingImportsFinished()
        #expect(desk.result(of: "theirs")?.added == 2)
        // Each has its fee of July.
        try await desk.brings(S.file(.table, rows(7...7, isMine: true), home, name: "mine 7"), to: [mine], new: 2)
        try await desk.brings(S.file(.other, rows(7...7, isMine: false), home, name: "theirs 7"), to: [mine], new: 1, known: 1)
        #expect(try await desk.countedLines().count { $0.contains(" -5 ") } == 7, "there are fourteen")
        for name in ["theirs", "theirs 7"] { try await desk.deleteImport(of: name) }
        #expect(try await desk.countedLines() == rows(1...7, isMine: true).map { $0.line(home) }.sorted())
    }

    /// Two accounts at one bank, whose tables show no number: in euros the second one's first table goes to the first account without a word,
    /// where few of the payments are on days it has.
    @Test func limitTheSecondAccountsFirstTableInEuros() async throws {
        let (desk, mine) = try await Self.desk([.table])
        let theirs = [Row(S.day(1, 6), -700, "Tavrix Books"), Row(Self.day, -800, "Tavrix Books")]
        let taken = try await desk.givesTruly(S.file(.table, theirs, "EUR", name: "theirs"), [])
        #expect(taken.asked == [] && mine.contains(taken.result.accountID ?? "") && taken.result.added == 2)
    }

    // MARK: counted twice

    /// The two formats have another day or another amount for one payment: it counts twice, and nothing says so.
    @Test(arguments: [Row("2026-02-11", -1_250, "Quarz Cafe"), Row("2026-02-10", -1_251, "Quarz Cafe")], ["EUR", "GBP"])
    func limitAnotherDayOrAmount(_ row: SeveralFormats.Row, home: String) async throws {
        let (desk, mine) = try await Self.desk([.statement, .table], home)
        try await desk.brings(S.file(.statement, [Row(Self.day, -1_250, "QZ*CAFE 4711", "KARTE")], home, name: "statement"), to: mine, new: 1)
        try await desk.brings(S.file(.table, [row], home, name: "table"), to: mine, new: 1)
        #expect(try await Self.count(desk) == 2, "there is one")
    }

    /// Two kinds of statement with one account number count as one format: what they write differently is new, and to be checked.
    @Test(arguments: [[S.Format.statement, .mt940], [.mt940, .statement]]) func limitTwoKindsOfStatement(_ formats: [SeveralFormats.Format]) async throws {
        let (desk, mine) = try await Self.desk(formats)
        try await desk.brings(S.file(formats[0], [Row(Self.day, -1_250, "QZ*CAFE 4711", "KARTE")], "EUR", name: "one"), to: mine, new: 1)
        try await desk.brings(S.file(formats[1], [Row(Self.day, -1_250, "Quarz Noodles", "Purchase")], "EUR", name: "other"), to: mine, new: 1, marked: 1)
        #expect(try await Self.count(desk) == 2, "there is one")
    }

    /// The bank writes a payment another way in a later file of the same format: it is new, and to be checked, also where the other format has it.
    @Test func limitWrittenAnotherWayInOneFormat() async throws {
        let (desk, mine) = try await Self.desk([.statement, .table])
        try await desk.brings(S.file(.table, [Row(Self.day, -1_250, "Quarz Cafe")], "EUR", name: "table"), to: mine, new: 1)
        try await desk.brings(S.file(.statement, [Row(Self.day, -1_250, "QZ*CAFE 4711", "KARTE")], "EUR", name: "statement"), to: mine, new: 0, known: 1)
        try await desk.brings(S.file(.table, [Row(Self.day, -1_250, "Tavrix GmbH", "Sagt danke")], "EUR", name: "later"), to: mine, new: 1, marked: 1)
        #expect(try await Self.count(desk) == 2, "there is one")
    }

    /// A table without headings that the published version imported: all such tables shared one account there, but the payments' original rows tell
    /// that it is one. What its first statement writes differently is known after the Yes.
    @Test func aTableWithoutHeadingsFromAnOlderVersion() async throws {
        let desk = OutsideDesk(try await PhoneTest.backend(storage: try await Build47Store.opened())), january = Build47Store.Bank.bare.bookings(1...1)
        let mine = try #require(try await desk.payments().first { $0.counterparty == january[0].shop && $0.bookingDate.hasPrefix(january[0].day) }).account
        let written = january.map { Row($0.day, $0.cents, "", "KARTE") }
        let window = try #require(try await desk.opens(S.file(.statement, written, "EUR", number: S.number(5), name: "statement")))
        #expect(window.overlap?.account == mine && window.overlap?.rows.count == 3 && window.overlap?.adds == 0, "nothing is new")
        #expect(await window.says(.sameAccount))
        await desk.imports.pendingImportsFinished()
        #expect(desk.result(of: "statement")?.added == 0 && desk.result(of: "statement")?.already == 3)
        #expect(try await desk.countedLines(in: mine) == january.lines(open: "EUR"))
    }

    /// Whoever changes the columns of a bank's table still has files of one format. The second of two payments of one day and amount, in a later
    /// file without the first, is added, and to be checked.
    @Test func changedColumnsAreTheSameFormat() async throws {
        let desk = try await OutsideDesk.open("EUR")
        let march = (1...9).map { OutsideBooking(S.day(3, $0), -1_000 - $0, "Quarz Shop \($0)", "Purchase \($0)", "EUR") }
        let mine = try #require(try await desk.givesTruly(OutsideFiles.bank(march, name: "march"), []).result.accountID)
        let twin = OutsideBooking(S.day(3, 5), -1_005, "Tavrix Books", "Atlas", "EUR"), april = OutsideBooking(S.day(4, 2), -900, "Lumen Fuel", "Diesel", "EUR")
        let file = OutsideFiles.bank([twin, april], name: "april")
        let header = String(decoding: file.data, as: UTF8.self).components(separatedBy: "\n")[0].components(separatedBy: ";")
        // As the bank's own, but the name and the text the other way round.
        let columns = CsvLayout.Columns(date: 1, valueDate: 2, amount: 6, sign: 8, counterparty: [5], text: [3], currency: 7)
        let layout = CsvLayout(separator: ";", header: header, dateFormat: "DD.MM.YYYY", numberFormat: "de", columns: columns)
        let attempt = try await desk.phone.confirming(ImportAttempt(file: file, choice: ImportChoice(layout: layout)))
        let result = try #require(try await desk.phone.importFiles(attempts: [attempt]).first)
        #expect(result.accountID == mine && result.added == 2 && result.already == 0 && result.marked == 1)
        #expect(try await desk.countedLines().count == 11)
    }

    /// The first file of a second format shares only two payments with the account: nobody asks, it begins an account of its own, and the two count
    /// twice. The next larger overlap asks about the two accounts, each time.
    @Test func limitTwoSharedPaymentsAreTooFew() async throws {
        let (desk, mine) = try await Self.desk([.table])
        let march = (1...4).map { Row(S.day(3, $0), -3_000 - $0, "QZ*\($0)", "KARTE") }
        let taken = try await desk.givesTruly(S.file(.statement, Self.january(.statement).suffix(2) + march, "EUR", name: "statement"), mine)
        let own = try #require(taken.result.accountID)
        #expect(taken.asked == [] && taken.result.added == 6 && !mine.contains(own))
        #expect(try await desk.countedLines().count == 6 + 6, "there are ten")
        for name in ["all", "all again"] {
            let all = try await desk.givesTruly(S.file(.table, Self.january(.table) + march.map { Row($0.day, $0.cents, "Tavrix Books") }, "EUR", name: name), mine.union([own]))
            #expect(all.asked == [.samePayments(own, found: 4)] && all.result.added == 0 && all.result.leftOut.map(\.count) == [4])
        }
        #expect(try await desk.countedLines().count == 12)
    }

    // MARK: questions, and what a deletion takes along

    /// Two accounts whose tables are of one kind and show no number: every table asks which account it is from, in euros too, and both have statements.
    @Test func limitEveryTableOfTwoAccountsAsks() async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: S.layouts)
        func rows(_ month: Int, isMine: Bool, _ format: S.Format) -> [Row] {
            (1...6).map { Row(S.day(month, $0 * 2 + (isMine ? 0 : 1)), -(month * 1_000 + $0), format == .statement ? "" : "Quarz Shop \($0)", "Purchase \($0)") }
        }
        var ids: [Bool: String] = [:]
        for isMine in [true, false] {
            let number = S.number(isMine ? 2 : 1), statement = S.file(.statement, rows(1, isMine: isMine, .statement), "EUR", number: number, name: "statement \(isMine)")
            ids[isMine] = try await desk.givesTruly(statement, [], name: isMine ? "Mine" : "Theirs").result.accountID
        }
        for month in 1...3 {
            for isMine in [true, false] {
                let id = try #require(ids[isMine])
                let taken = try await desk.givesTruly(S.file(.table, rows(month, isMine: isMine, .table), "EUR", name: "table \(month) \(isMine)"), [id])
                #expect(taken.result.accountID == id && taken.result.added == (month == 1 ? 0 : 6) && taken.result.marked == 0)
                #expect(taken.asked == (month == 1 && isMine ? [.sameAccount(id, found: 6)] : [.account]), "\(month) \(isMine): \(taken.asked)")
            }
        }
    }

    /// Payments were left out of a file, as another account has them. With that account's import they go, and count again only with the file.
    @Test func limitLeftOutPaymentsGoWithTheOtherAccount() async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: S.layouts), february = (1...5).map { Row(S.day(2, $0), -2_000 - $0, "Tavrix Books") }
        let number = try #require(try await desk.givesTruly(S.file(.statement, Self.january(.statement), "EUR", name: "january"), []).result.accountID)
        let table = try #require(try await desk.givesTruly(S.file(.table, february, "EUR", name: "table"), []).result.accountID)
        let statement = S.file(.statement, february.map { Row($0.day, $0.cents, "", "KARTE") }, "EUR", name: "february")
        #expect(try await desk.givesTruly(statement, [number, table]).result.leftOut.map(\.count) == [5])
        #expect(try await Self.count(desk) == 5)
        try await desk.deleteImport(of: "table")
        #expect(try await Self.count(desk) == 0, "there are five")
        #expect(try await desk.givesTruly(ImportFile(name: "again", data: statement.data), [number]).result.added == 5)
    }

    /// One ZIP with the statement and the table of a month: an import has one format, so it is refused.
    @Test func twoFormatsInOneZip() async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: S.layouts)
        let written = (1...6).map { Row(S.day(2, $0), -2_000 - $0, "QZ*\($0) 4711", "KARTE") }, rows = written.map { Row($0.day, $0.cents, "Tavrix Books") }
        let statement = S.file(.statement, written, "EUR", name: "statement"), table = S.file(.numberedTable, rows, "EUR", name: "table")
        await desk.give(.zip([("statement.xml", statement.data), ("table.csv", table.data)], name: "both"))
        #expect(desk.reason(of: "both") == .severalFormats)
        #expect(try await Self.count(desk) == 0)
        #expect(try await desk.givesTruly(statement, []).result.added == 6)
        #expect(try await desk.givesTruly(table, []).result.added == 0)
        #expect(try await Self.count(desk) == 6)
    }
}
