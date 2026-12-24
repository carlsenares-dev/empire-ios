import Foundation
import Testing
@testable import Aresium

/// What isn't the same payment, though day and amount are, in an account whose files come in several formats: two rows of one file, the
/// second of two equal purchases, another account's fee, another currency, and what the person said are two. What is counted is worked
/// out from the rows. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportFormatsApartOutsideTests {
    private typealias S = SeveralFormats
    private typealias Row = SeveralFormats.Row

    /// A desk whose one account took January in these formats, so a file of each of them goes there.
    private static func desk(_ formats: [S.Format], _ home: String) async throws -> (desk: OutsideDesk, mine: Set<String>, january: [String]) {
        let desk = try await OutsideDesk.open(home, layouts: S.layouts), january = S.life(1...1)
        var mine: Set<String> = []
        for (index, format) in formats.enumerated() {
            let file = S.file(format, january.map { $0.row(in: format) }, home, name: "january \(format)")
            let taken = try await desk.brings(file, to: mine, new: index == 0 ? january.count : 0, known: index == 0 ? 0 : january.count)
            mine.insert(try #require(taken.result.accountID))
        }
        #expect(mine.count == 1)
        return (desk, mine, january.map { $0.line(home) })
    }

    private static func lines(_ desk: OutsideDesk, since day: String = "2026-02-01") async throws -> [String] {
        try await desk.countedLines().filter { $0 >= day }
    }

    // MARK: how many there are

    nonisolated enum Looks: CaseIterable, Sendable {
        /// Equal purchases in one shop, purchases of one amount in different shops, and rows of which the statement never has a name.
        case twins, shops, nameless
    }

    /// The nth payment of a day as a format writes it.
    private static func row(_ looks: Looks, _ day: String, _ cents: Int, _ index: Int, _ format: S.Format) -> Row {
        let shop = looks == .twins ? "Quarz Cafe" : ["Quarz Cafe", "Tavrix Books", "Lumen Fuel"][index]
        return switch format {
        case .statement where looks == .nameless: Row(day, cents, "", "KARTENZAHLUNG")
        case .statement: Row(day, cents, "QZ*\(shop.uppercased()) 4711", "Card payment", reference: "ST-\(day)-\(index)")
        case .other, .numberedOther: Row(day, cents, String(shop.prefix(5)), "Order", reference: looks == .shops ? "OT-\(day)-\(index)" : nil)
        default: Row(day, cents, shop, "Purchase")
        }
    }

    /// On each of 84 days up to three equal payments, of which each of five files shows only the first so many, as banks add them one by one.
    /// After every file as many are there as the file with the most of them has shown.
    @Test(arguments: Looks.allCases, ["EUR", "USD"]) func asManyAsTheFileWithTheMost(_ looks: Looks, home: String) async throws {
        var numbers = TwoAccounts.Numbers(state: 8_191)
        let days = (2...4).flatMap { month in (1...28).map { S.day(month, $0) } }
        for formats in [[S.Format.statement, .table, .other, .statement, .table], [.numberedTable, .statement, .numberedTable, .numberedOther, .statement]] {
            var (desk, mine, _) = try await Self.desk(formats.reduce(into: [S.Format]()) { if !$0.contains($1) { $0.append($1) } }, home)
            var most = Array(repeating: 0, count: days.count)
            for (index, format) in formats.enumerated() {
                let counts = days.map { _ in numbers.next(4) }
                let rows = days.indices.flatMap { place in (0..<counts[place]).map { Self.row(looks, days[place], -(1_000 + place), $0, format) } }
                let new = zip(counts, most).reduce(0) { $0 + max(0, $1.0 - $1.1) }
                let taken = try await desk.takes(S.file(format, rows, home, name: "\(index) \(format)"), to: mine, new: new, known: rows.count - new)
                most = zip(counts, most).map { max($0, $1) }
                // Many more on days it has: it may be stopped, but is right.
                #expect(taken.problems.filter { $0 != "it is stopped" } == [], "\(index) \(format)")
                mine.insert(taken.result.accountID ?? "")
                let expected = days.indices.flatMap { Array(repeating: OutsideBooking.line(days[$0], Decimal(-(1_000 + $0)) / 100, home), count: most[$0]) }
                #expect(try await Self.lines(desk) == expected.sorted(), "\(index) \(format)")
                if index == 2 { desk = try await desk.restoredElsewhere() }
            }
            #expect(mine.count == 1)
        }
    }

    /// Both formats have two rows of one day and amount, from two shops or without a name: two payments, whichever format comes first.
    /// A third in the next file of either format is one more, and to be checked, as its file doesn't have the others.
    @Test(arguments: [[S.Format.statement, .table], [.table, .statement], [.other, .statement], [.numberedOther, .numberedTable]], ["EUR", "GBP"])
    func twoRowsOfOneFormat(_ formats: [SeveralFormats.Format], home: String) async throws {
        // A statement writes every payment without a name in the same words, so its third row would be one of the two.
        for looks in formats[1] == .statement ? [Looks.shops] : [.shops, .nameless] {
            let (desk, mine, _) = try await Self.desk(formats, home), day = "2026-02-10"
            for (index, format) in formats.enumerated() {
                let rows = (0..<2).map { Self.row(looks, day, -1_250, $0, format) }
                try await desk.brings(S.file(format, rows, home, name: "both \(format)"), to: mine, new: index == 0 ? 2 : 0, known: index == 0 ? 0 : 2)
            }
            #expect(try await Self.lines(desk).count == 2)
            try await desk.brings(S.file(formats[1], [Self.row(looks, day, -1_250, 2, formats[1])], home, name: "a third"), to: mine, new: 1, marked: 1)
            #expect(try await desk.checksTruly { _ in 3 } == 1)
            #expect(try await Self.lines(desk).count == 3)
            // The other format brings all three.
            try await desk.brings(S.file(formats[0], (0..<3).map { Self.row(looks, day, -1_250, $0, formats[0]) }, home, name: "all three"), to: mine, new: 0, known: 3)
            #expect(try await Self.lines(desk).count == 3)
        }
    }

    /// The person says that a payment one format brought later is another one: files in every format leave the two alone from then on.
    @Test(arguments: [false, true], ["EUR", "GBP"]) func keptApartOnTheReviewPage(statementHasBoth: Bool, home: String) async throws {
        let (desk, mine, _) = try await Self.desk([.statement, .table], home), day = "2026-02-10"
        func table(_ shops: [String], _ name: String) -> ImportFile { S.file(.table, shops.map { Row(day, -1_250, $0) }, home, name: name) }
        try await desk.brings(table(["Quarz Cafe"], "first"), to: mine, new: 1)
        try await desk.brings(table(["Tavrix Books"], "second"), to: mine, new: 1, marked: 1)
        let mark = try #require(try await desk.phone.ledger.importMarks().first)
        #expect(mark.payment.counterparty == "Tavrix Books" && mark.candidates.map(\.payment.counterparty) == ["Quarz Cafe"])
        try await desk.phone.answerImportMark(mark.id, keeping: nil)

        let written = [Row(day, -1_250, "", "KARTENZAHLUNG"), Row(day, -1_250, "QZ*TAVRIX BOOKS 4711", "Card payment")]
        try await desk.brings(S.file(.statement, statementHasBoth ? written : [written[1]], home, name: "statement"), to: mine, new: 0, known: statementHasBoth ? 2 : 1)
        try await desk.brings(table(["Quarz Cafe", "Tavrix Books"], "both"), to: mine, new: 0, known: 2)
        #expect(try await Self.lines(desk).count == 2)
        #expect(Set(try await desk.payments().filter { $0.bookingDate.hasPrefix(day) }.map(\.counterparty)) == ["Quarz Cafe", "Tavrix Books"])
        // A third row is one more.
        try await desk.brings(S.file(.statement, written + [Row(day, -1_250, "LUMEN FUEL", "Card payment")], home, name: "three"), to: mine,
                              new: 1, known: 2)
        #expect(try await Self.lines(desk).count == 3)
        #expect(try await desk.phone.ledger.importMarks().isEmpty)
    }

    /// The person says that the two are one, as the bank wrote it another way later. The other format's row is that one, and so are both
    /// ways of writing it.
    @Test(arguments: ["EUR", "GBP"]) func joinedOnTheReviewPage(home: String) async throws {
        let (desk, mine, _) = try await Self.desk([.statement, .table], home), day = "2026-02-10"
        let written = [Row(day, -1_250, "Quarz Cafe", "Two coffees"), Row(day, -1_250, "", "NOVEL ORDER")]
        func table(_ row: Row, _ name: String) -> ImportFile { S.file(.table, [row], home, name: name) }
        try await desk.brings(table(written[0], "first"), to: mine, new: 1)
        try await desk.brings(table(written[1], "second"), to: mine, new: 1, marked: 1)
        let mark = try #require(try await desk.phone.ledger.importMarks().first), kept = try #require(mark.candidates.first).id
        try await desk.phone.answerImportMark(mark.id, keeping: kept, plan: try await desk.phone.mergePlan(mark.id, keeping: kept))
        #expect(try await Self.lines(desk).count == 1)
        let statement = S.file(.statement, [Row(day, -1_250, "QZ*TAVRIX 4711", "KARTENZAHLUNG")], home, name: "statement")
        for file in [statement, table(written[0], "third"), table(written[1], "fourth"), ImportFile(name: "again", data: statement.data)] {
            try await desk.brings(file, to: mine, new: 0, known: 1)
            #expect(try await Self.lines(desk).count == 1, "\(file.name)")
        }
    }

    /// Both formats brought the first of two equal purchases. A table with only the second one, "new since the last file", adds it and has it
    /// checked; the statement with both then adds nothing.
    @Test(arguments: ["EUR", "GBP"]) func theSecondOneInAFileOfItsOwn(home: String) async throws {
        let (desk, mine, _) = try await Self.desk([.statement, .table], home), day = "2026-02-10"
        func rows(_ indices: [Int], _ format: S.Format) -> [Row] { indices.map { Self.row(.shops, day, -1_250, $0, format) } }
        try await desk.brings(S.file(.statement, rows([0], .statement), home, name: "one"), to: mine, new: 1)
        try await desk.brings(S.file(.table, rows([0], .table), home, name: "the same"), to: mine, new: 0, known: 1)
        try await desk.brings(S.file(.table, rows([1], .table), home, name: "the second"), to: mine, new: 1, marked: 1)
        #expect(try await desk.checksTruly { _ in 2 } == 1)
        try await desk.brings(S.file(.statement, rows([0, 1], .statement), home, name: "both"), to: mine, new: 0, known: 2)
        #expect(try await Self.lines(desk).count == 2)
    }

    // MARK: which one it is

    /// Of three rows for two payments, the one whose name and other account number are neither payment's is new, in whatever order the rows and
    /// the payments come.
    @Test(arguments: ["EUR", "GBP"]) func theOneThatFitsNobodyIsNew(home: String) async throws {
        let day = "2026-02-10", side = S.number(7)
        let stored = [Row(day, -1_250, "Quarz Kiosk", "KARTE 1"), Row(day, -1_250, "", "KARTE 2", side: side)]
        // The first can be either, the second only the one without a name, and the third contradicts both.
        let file = [Row(day, -1_250, "Quarz Kiosk", "Order 1"), Row(day, -1_250, "Tavrix Books", "Order 2", side: side),
                    Row(day, -1_250, "Lumen Fuel", "Order 3", side: S.number(8))]
        for payments in [stored, stored.reversed()] {
            for rows in TwoAccounts.orders(file) {
                let (desk, mine, january) = try await Self.desk([.statement, .other], home), before = Set(try await desk.homes().keys)
                try await desk.brings(S.file(.statement, payments, home, name: "statement"), to: mine, new: 2)
                let known = Set(try await desk.homes().keys)
                try await desk.brings(S.file(.other, rows, home, name: "table"), to: mine, new: 1, known: 2)
                let new = try await desk.payments().filter { !known.contains($0.id) }
                #expect(new.map(\.counterparty) == ["Lumen Fuel"], "\(rows.map(\.shop))")
                #expect(before.count == january.count && known.count == january.count + 2)
            }
        }
    }

    /// One payment is stored, and two rows of the file have its day and amount: the one with another name is new, not the one without any.
    @Test(arguments: [false, true]) func aRowWithoutANameIsTheKnownOne(isReversed: Bool) async throws {
        let (desk, mine, _) = try await Self.desk([.statement, .table], "EUR"), day = "2026-02-10"
        try await desk.brings(S.file(.statement, [Row(day, -1_250, "Quarz Kiosk", "KARTE")], "EUR", name: "statement"), to: mine, new: 1)
        let rows = [Row(day, -1_250, "Tavrix Books"), Row(day, -1_250, "", "Umsatz")]
        try await desk.brings(S.file(.table, isReversed ? rows.reversed() : rows, "EUR", name: "table"), to: mine, new: 1, known: 1)
        #expect(Set(try await desk.payments().filter { $0.bookingDate.hasPrefix(day) }.map(\.counterparty)) == ["Quarz Kiosk", "Tavrix Books"])
    }

    /// A known payment stays what it was: its name, its text and the category the person gave it. The file in the other format only adds that
    /// it has it too, and can go again.
    @Test(arguments: ["EUR", "GBP"]) func aKnownPaymentStaysAsItWas(home: String) async throws {
        let (desk, mine, _) = try await Self.desk([.statement, .table], home), day = "2026-02-10"
        try await desk.brings(S.file(.statement, [Row(day, -1_250, "QZ*TAVRIX 4711", "KARTE")], home, name: "statement"), to: mine, new: 1)
        func payment() async throws -> LedgerPayment { try #require(try await desk.payments().first { $0.bookingDate.hasPrefix(day) }) }
        _ = try await desk.phone.switchCategory(id: payment().id, to: "Groceries")
        let before = try await payment()
        #expect(before.category == "groceries" && before.counterparty == "QZ*TAVRIX 4711")
        func isTheSame(_ after: LedgerPayment) -> Bool {
            after.id == before.id && after.counterparty == before.counterparty && after.text == before.text && after.category == before.category
                && after.categorySource == before.categorySource && after.ownName == before.ownName && after.bookingDate == before.bookingDate
        }
        try await desk.brings(S.file(.table, [Row(day, -1_250, "Lumen Garden", "Plants")], home, name: "table"), to: mine, new: 0, known: 1)
        #expect(isTheSame(try await payment()))
        #expect(try await payment().importIDs?.count == 2)
        try await desk.deleteImport(of: "table")
        #expect(isTheSame(try await payment()))
        try await desk.brings(S.file(.table, [Row(day, -1_250, "Lumen Garden", "Plants")], home, name: "again"), to: mine, new: 0, known: 1)
        try await desk.deleteImport(of: "statement")
        let left = try await payment()
        #expect(left.category == "groceries" && left.categorySource == before.categorySource, "what the person chose stays")
        #expect(try await Self.lines(desk).count == 1)
    }

    /// The same number in another currency, and money back beside money spent, are other payments in every format.
    @Test(arguments: ["EUR", "GBP"]) func anotherCurrencyOrDirection(home: String) async throws {
        let (desk, mine, _) = try await Self.desk([.statement, .table], home), day = "2026-02-10"
        let written = [Row(day, -1_250, "QZ*CAFE", "KARTE"), Row("2026-02-11", 900, "QZ*FUEL", "GUTSCHRIFT")]
        try await desk.brings(S.file(.statement, written, home, name: "statement"), to: mine, new: 2)
        let others = [Row(day, -1_250, "Lumen Garden", "Plants", code: "USD"), Row("2026-02-11", -900, "Tavrix Books", "Map")]
        try await desk.brings(S.file(.table, others, home, name: "others"), to: mine, new: 2)
        let all = others + [Row(day, -1_250, "Quarz Cafe"), Row("2026-02-11", 900, "Lumen Fuel", "Refund")]
        try await desk.brings(S.file(.table, all, home, name: "all"), to: mine, new: 0, known: 4)
        #expect(try await Self.lines(desk) == (written + others).map { $0.line(home) }.sorted())
    }

    // MARK: two accounts

    /// Two accounts with the same two fees on the same days every month, kept apart by a No. Each one's files come in two formats, and each account
    /// has its own fees once.
    @Test(arguments: ["EUR", "GBP", "USD"]) func twoAccountsWithTheSameFees(home: String) async throws {
        func entries(_ months: ClosedRange<Int>, isMine: Bool) -> [S.Entry] {
            months.flatMap { month -> [S.Entry] in
                func entry(_ day: Int, _ cents: Int, _ shop: String, _ text: String, _ style: Int) -> S.Entry {
                    S.Entry(place: month * 10_000 + day * 100 + (isMine ? 1 : 2), day: S.day(month, day), cents: cents, shop: shop, text: text, style: style)
                }
                return (1...4).map { entry($0 * 6 + (isMine ? 0 : 1), -(month * 100 + $0 * 1_000 + (isMine ? 0 : 7)), "Quarz Shop \($0)", "Card \(month)\($0)", ($0 + month) % 8) }
                    + [entry(27, -500, "Quarz Bank", "Account fee", 2), entry(28, -1_099, "Lumen Stream", "Films", 5)]
            }
        }
        let desk = try await OutsideDesk.open(home, layouts: S.layouts), line: [OutsideQuestion] = home == "EUR" ? [] : [.yes]
        func give(_ months: ClosedRange<Int>, isMine: Bool, _ format: S.Format, to account: Set<String>, new: Int) async throws -> (asked: [OutsideQuestion], id: String) {
            let rows = entries(months, isMine: isMine).map { $0.row(in: format) }, name = "\(isMine ? "mine" : "theirs") \(format) \(months)"
            let taken = try await desk.givesTruly(S.file(format, rows, home, number: S.number(isMine ? 2 : 1), name: name), account, name: isMine ? "Mine" : "Theirs")
            #expect(taken.result.added == new && taken.result.already == rows.count - new && taken.result.marked == 0 && taken.result.leftOut.isEmpty, "\(name)")
            return (taken.asked, try #require(taken.result.accountID))
        }
        let mine = try await give(1...6, isMine: true, .table, to: [], new: 36)
        let theirs = try await give(1...6, isMine: false, .other, to: [], new: 36)
        #expect(mine.asked == line && theirs.asked.first == .sameAccount(mine.id, found: 12) && theirs.id != mine.id)
        // The statements, whose numbers tell them apart from then on.
        #expect(try await give(1...3, isMine: true, .statement, to: [mine.id], new: 0).asked == [.sameAccount(mine.id, found: 18)])
        #expect(try await give(1...3, isMine: false, .statement, to: [theirs.id], new: 0).asked == [.sameAccount(theirs.id, found: 18)])
        for month in 7...10 {
            // Each has a turn at being first, the table or the statement.
            for (index, isMine) in [month % 2 == 0, month % 2 != 0].enumerated() {
                let account = isMine ? mine.id : theirs.id, table: S.Format = isMine ? .table : .other
                for (place, format) in ((month + index) % 3 == 0 ? [.statement, table] : [table, .statement]).enumerated() {
                    let taken = try await give(month...month, isMine: isMine, format, to: [account], new: place == 0 ? 6 : 0)
                    #expect(taken.asked == (format == .statement ? [] : line) && taken.id == account, "\(month) \(format)")
                }
            }
        }
        for (id, isMine) in [(mine.id, true), (theirs.id, false)] {
            #expect(try await desk.countedLines(in: id) == entries(1...10, isMine: isMine).map { $0.line(home) }.sorted())
        }
        #expect(try await desk.phone.ledger.accounts().count == 2)
    }

    /// Another account took tables like this one's. The table goes there by itself, which the person changes to the account whose statement has the
    /// payments; written differently, all of them are known there.
    @Test(arguments: ["EUR", "GBP"]) func changedToTheAccountThatHasThem(home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: S.layouts), life = S.life(1...4)
        let mine = life.filter { $0.month < 4 }
        let theirs = S.life(1...3, seed: 9).map { S.Entry(place: $0.place, day: $0.day, cents: $0.cents - 1, shop: $0.shop, text: $0.text, style: $0.style) }
        let theirID = try #require(try await desk.givesTruly(S.file(.table, theirs.map { $0.row(in: .table) }, home, name: "theirs"), [], name: "Theirs").result.accountID)
        let myID = try #require(try await desk.givesTruly(S.file(.statement, mine.map { $0.row(in: .statement) }, home, name: "statement"), []).result.accountID)
        #expect(myID != theirID)
        let table = try await desk.givesTruly(S.file(.table, life.map { $0.row(in: .table) }, home, name: "table"), [myID])
        #expect(table.asked.contains(.account) && table.result.accountID == myID)
        #expect(table.result.added == life.count - mine.count && table.result.already == mine.count && table.result.marked == 0)
        let statement = try await desk.givesTruly(S.file(.statement, life.map { $0.row(in: .statement) }, home, name: "all"), [myID])
        #expect(statement.asked == [] && statement.result.added == 0 && statement.result.marked == 0)
        #expect(try await desk.countedLines(in: myID) == life.map { $0.line(home) }.sorted())
        #expect(try await desk.countedLines(in: theirID) == theirs.map { $0.line(home) }.sorted())
    }
}
