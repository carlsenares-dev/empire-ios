import Foundation
import Testing
@testable import Aresium

/// What else two formats of one account can say differently of one payment: the value date, the balance after it, the amount without its last
/// zero, no currency at all, no headings, or a table nobody has seen. And files in which days alone tell little: the same coffee every
/// day, or any selection of a day's payments. What is counted is worked out from the rows. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportFormatsOddOutsideTests {
    private typealias S = SeveralFormats
    private typealias F = OutsideFiles
    private typealias Row = SeveralFormats.Row
    private typealias B = OutsideBooking

    /// Two payments a day, the second with a cent more, as a format writes them.
    private static func march(_ days: ClosedRange<Int>, _ format: S.Format) -> [Row] {
        days.flatMap { day in
            [0, 1].map { index in
                let date = S.day(3, day), cents = -(3_000 + day * 10 + index)
                return format == .statement ? Row(date, cents, "", "KARTE \(day)")
                    : Row(date, cents, "Tavrix Shop \(day)\(index)", format == .other ? "Order" : "Purchase")
            }
        }
    }
    private static func bookings(_ days: ClosedRange<Int>, _ code: String?) -> [B] { march(days, .table).map { B($0.day, $0.cents, $0.shop, $0.text, code) } }
    private static func lines(_ days: ClosedRange<Int>, _ home: String) -> [String] { march(days, .table).map { $0.line(home) }.sorted() }

    // MARK: other fields

    /// The statement values each payment a day later than the table does.
    @Test(arguments: ["EUR", "GBP"], [false, true]) func anotherValueDate(home: String, statementFirst: Bool) async throws {
        var text = String(decoding: S.file(.statement, Self.march(1...16, .statement), home, name: "").data, as: UTF8.self)
        for day in (1...16).reversed() { text = text.replacingOccurrences(of: "<ValDt><Dt>\(S.day(3, day))", with: "<ValDt><Dt>\(S.day(3, day + 1))") }
        let files = [ImportFile(name: "statement", data: Data(text.utf8)), S.file(.table, Self.march(1...16, .table), home, name: "table")]
        let desk = try await OutsideDesk.open(home)
        let mine = try #require(try await desk.brings(files[statementFirst ? 0 : 1], to: [], new: 32).result.accountID)
        #expect(try await desk.brings(files[statementFirst ? 1 : 0], to: [mine], new: 0, known: 32).asked == [.sameAccount(mine, found: 32)])
        #expect(try await desk.countedLines() == Self.lines(1...16, home))
    }

    /// Both tables show the balance after each payment, and list the two of a day the other way round, so the balances differ.
    @Test(arguments: ["EUR", "GBP"]) func anotherBalance(home: String) async throws {
        func balances(_ rows: [Row]) -> [Int] { rows.reduce(into: [Int]()) { $0.append(($0.last ?? 500_000) + $1.cents) } }
        func amount(_ cents: Int) -> String { B("2026-03-01", cents).amount }
        let first = Self.march(1...12, .table), bank = F.bank(first.map { B($0.day, $0.cents, $0.shop, $0.text, home) }, name: "bank")
        var lines = String(decoding: bank.data, as: UTF8.self).split(separator: "\n").map(String.init)
        for (index, balance) in balances(first).enumerated() { lines[index + 1] += amount(balance).replacingOccurrences(of: ".", with: ",") }

        let header = ["Date", "Name", "Text", "Amount", "Currency", "Balance"]
        let layout = CsvLayout(separator: ";", header: header, dateFormat: "YYYY-MM-DD", numberFormat: "en",
                               columns: .init(date: 0, amount: 3, counterparty: [1], text: [2], balance: 5, currency: 4))
        let second = (1...12).flatMap { Self.march($0...$0, .other).reversed() }.map { Row($0.day, $0.cents, "Order \($0.cents)", $0.text) }
        let cells = zip(second, balances(second)).map { [$0.day, $0.shop, $0.text, amount($0.cents), home, amount($1)] }
        let desk = try await OutsideDesk.open(home, layouts: [layout])
        let mine = try #require(try await desk.brings(ImportFile(name: "bank", data: Data((lines.joined(separator: "\n") + "\n").utf8)), to: [], new: 24).result.accountID)
        try await desk.brings(ImportFile(name: "table", data: F.data([header] + cells)), to: [mine], new: 0, known: 24)
        #expect(try await desk.countedLines() == Self.lines(1...12, home))
    }

    /// One table writes 12.5 and 650 where the statement has 12.50 and 650.00.
    @Test(arguments: ["EUR", "USD"]) func amountsWithoutTheirZeros(home: String) async throws {
        let amounts = [-1_250, -65_000, 123_000, -40, -1_999, 500], desk = try await OutsideDesk.open(home, layouts: S.layouts)
        let written = ["-12.5", "-650", "1230", "-0.4", "-19.99", "5"]
        let statement = amounts.enumerated().map { Row(S.day(3, $0.offset + 1), $0.element, "", "KARTE") }
        let mine = try #require(try await desk.brings(S.file(.statement, statement, home, name: "statement"), to: [], new: 6).result.accountID)
        let cells = written.enumerated().map { [S.day(3, $0.offset + 1), "Tavrix Shop", "Order", $0.element, home, "", ""] }
        try await desk.brings(ImportFile(name: "table", data: F.data([S.layout(hasNumber: false).header] + cells)), to: [mine], new: 0, known: 6)
        #expect(try await desk.countedLines() == statement.map { $0.line(home) }.sorted())
    }

    /// The table names no currency. In the one the person says, its payments are the statement's or others, and the window counts them so.
    @Test func aTableWithoutACurrency() async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout(hasCurrency: false)])
        let mine = try #require(try await desk.brings(S.file(.statement, Self.march(1...8, .statement), "GBP", name: "statement"), to: [], new: 16).result.accountID)
        let window = try #require(try await desk.opens(F.table(Self.bookings(1...9, nil), hasCurrency: false, name: "table")))
        await desk.pick(rows: "USD", in: window)
        #expect(window.overlap == nil, "nobody has them in dollars")
        await desk.pick(rows: "GBP", in: window)
        #expect(window.overlap?.account == mine && window.overlap?.rows.count == 16 && window.overlap?.adds == 2)
        #expect(await window.says(.sameAccount))
        await desk.imports.pendingImportsFinished()
        #expect(desk.result(of: "table")?.added == 2 && desk.result(of: "table")?.already == 16 && desk.result(of: "table")?.marked == 0)
        // The next one, of a known kind.
        try await desk.brings(S.file(.statement, Self.march(9...14, .statement), "GBP", name: "more"), to: [mine], new: 10, known: 2)
        let next = try #require(try await desk.opens(F.table(Self.bookings(9...15, nil), hasCurrency: false, name: "next")))
        await desk.pick(rows: "USD", in: next)
        #expect(next.question?.content?.newCount == 12 && next.question?.content?.alreadyCount == 2, "the ninth is in this table already, in pounds")
        await desk.pick(rows: "GBP", in: next)
        #expect(next.question?.content?.newCount == 2 && next.question?.content?.alreadyCount == 12)
        try await desk.yes(next)
        #expect(try await desk.countedLines() == Self.lines(1...15, "GBP"))
    }

    /// A table without headings, whose names are others than the statement's, in either order.
    @Test(arguments: [false, true]) func aTableWithoutHeadings(statementFirst: Bool) async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: [Build47Store.bareLayout])
        func file(_ isStatement: Bool, _ days: ClosedRange<Int>) -> ImportFile {
            isStatement ? S.file(.statement, Self.march(days, .statement), "EUR", name: "statement \(days)") : Build47Store.bare(Self.bookings(days, "EUR"), name: "bare \(days)")
        }
        let first = try await desk.givesTruly(file(statementFirst, 1...10), []), mine: Set = [try #require(first.result.accountID)]
        for (index, days) in [5...12, 11...16, 14...20, 1...20, 1...20].enumerated() {
            let taken = try await desk.givesTruly(file((index % 2 == 0) != statementFirst, days), mine), new = [4, 8, 8, 0, 0][index]
            #expect(taken.result.added == new && taken.result.already == days.count * 2 - new && taken.result.marked == 0, "\(days)")
            #expect(taken.asked.filter { $0 != .yes } == (index == 0 ? [.sameAccount(mine.first ?? "", found: 12)] : []), "\(days)")
        }
        #expect(try await desk.countedLines() == Self.lines(1...20, "EUR"))
    }

    /// A table whose columns the person confirms first: then it is asked whether it is the statement's account, and what is added is counted.
    @Test(arguments: ["EUR", "GBP"]) func aTableNobodyKnows(home: String) async throws {
        let desk = try await OutsideDesk.open(home)
        let mine = try #require(try await desk.brings(S.file(.statement, Self.march(1...8, .statement), home, name: "statement"), to: [], new: 16).result.accountID)
        let taken = try await desk.givesTruly(F.unknown(Self.bookings(3...10, home), name: "table"), [mine])
        #expect(taken.asked == [.sameAccount(mine, found: 12)] && taken.result.added == 4 && taken.result.already == 12 && taken.result.marked == 0)
        try await desk.brings(S.file(.statement, Self.march(5...12, .statement), home, name: "more"), to: [mine], new: 4, known: 12)
        #expect(try await desk.brings(F.unknown(Self.bookings(9...14, home), name: "next"), to: [mine], new: 4, known: 8).asked == (home == "EUR" ? [] : [.yes]))
        #expect(try await desk.countedLines() == Self.lines(1...14, home))
    }

    /// The statement comes as a ZIP of two that share some days: what is in both is one payment, and what the table has is known.
    @Test(arguments: ["EUR", "GBP"]) func aZipOfTwoStatements(home: String) async throws {
        let desk = try await OutsideDesk.open(home), rows = Self.march(4...16, .statement)
        let mine = try #require(try await desk.brings(S.file(.table, Self.march(1...12, .table), home, name: "table"), to: [], new: 24).result.accountID)
        let halves = [Array(rows.prefix(16)), Array(rows.suffix(16))].enumerated().map { (name: "\($0.offset).xml", data: S.file(.statement, $0.element, home, name: "").data) }
        let window = try #require(try await desk.opens(.zip(halves, name: "both")))
        #expect(window.overlap?.rows.count == 18 && window.overlap?.count == 26 && window.overlap?.adds == 8)
        #expect(await window.says(.sameAccount))
        await desk.imports.pendingImportsFinished()
        #expect(desk.result(of: "both")?.added == 8 && desk.result(of: "both")?.marked == 0 && desk.result(of: "both")?.accountID == mine)
        #expect(try await desk.countedLines() == Self.lines(1...16, home))
    }

    // MARK: days that tell little

    /// The same coffee at the same price every day beside the other payments: each day's is one, in files that take turns with a week in common and
    /// in ones of any months.
    @Test(arguments: [1, 2, 5], ["EUR", "GBP"]) func theSameCoffeeEveryDay(style: Int, home: String) async throws {
        let coffee = (1...4).flatMap { month in
            (1...28).map { S.Entry(place: 5_000 + month * 100 + $0, day: S.day(month, $0), cents: -320, shop: "Quarz Cafe", text: "Coffee", style: style) }
        }
        let life = (S.life(1...4, seed: style) + coffee).sorted { ($0.day, $0.place) < ($1.day, $1.place) }
        for formats in [[S.Format.statement, .table], [.table, .statement, .other]] {
            let turns = (1...4).map { S.Piece(format: formats[$0 % formats.count], from: $0 == 1 ? S.day(1, 1) : S.day($0 - 1, 22), to: S.day($0, 31), made: $0) }
            let others = formats.map { S.Piece(format: $0, from: S.day(1, 15), to: S.day(4, 14), made: 4) }
                + formats.map { S.Piece(format: $0, from: S.day(1, 1), to: S.day(4, 31), made: 5) }
            let course = try await S.live(S.joined(turns + others), life, home)
            #expect(course.wrong == nil && !course.isStoredAsTwo, "\(course.wrong ?? "stored as two")")
        }
    }

    /// Nine files with any selection of up to three payments of one amount a day, as filtered exports have them. What one format has shown under
    /// different names is as many payments: there are as many as the format with the most of them has shown, never fewer and never more.
    @Test(arguments: 1...4) func anySelectionOfADay(seed: Int) async throws {
        var numbers = TwoAccounts.Numbers(state: UInt64(6_700_417 * seed))
        _ = numbers.next(2)
        let formats: [S.Format] = [.statement, .table, .other], shops = ["Quarz Cafe", "Tavrix Books", "Lumen Fuel"]
        let days = (2...4).flatMap { month in (1...28).map { S.day(month, $0) } }
        let desk = try await OutsideDesk.open("EUR", layouts: S.layouts), january = S.life(1...1)
        var mine: Set<String> = [], shown: [S.Format: [Set<Int>]] = [:]
        for (index, format) in formats.enumerated() {
            let file = S.file(format, january.map { $0.row(in: format) }, "EUR", name: "\(format)")
            mine.insert(try #require(try await desk.brings(file, to: mine, new: index == 0 ? january.count : 0, known: index == 0 ? 0 : january.count).result.accountID))
            shown[format] = Array(repeating: [], count: days.count)
        }
        for index in 0..<9 {
            let format = formats[numbers.next(3)], selection = days.map { _ in Set((0..<3).filter { _ in numbers.next(2) == 0 }) }
            let rows = days.indices.flatMap { place in
                selection[place].sorted().map { shop -> Row in
                    let day = days[place], cents = -(1_000 + place)
                    return switch format {
                    case .statement: Row(day, cents, "", "KARTE \(["ALPHA", "BRAVO", "DELTA"][shop])", reference: "ST-\(place)-\(shop)")
                    case .other: Row(day, cents, ["Nordlicht", "Seeblick", "Waldheim"][shop], "Order", reference: "OT-\(place)-\(shop)")
                    default: Row(day, cents, shops[shop])
                    }
                }
            }
            let taken = try await desk.givesTruly(S.file(format, rows, "EUR", name: "\(index) \(format)"), mine)
            #expect(taken.asked.allSatisfy { $0 == .stop } && mine.contains(taken.result.accountID ?? ""))
            for place in days.indices { shown[format]?[place].formUnion(selection[place]) }
            let most = days.indices.map { place in formats.map { shown[$0]?[place].count ?? 0 }.max() ?? 0 }
            let counts = try await desk.countedLines().reduce(into: [String: Int]()) { $0[String($1.prefix(10)), default: 0] += 1 }
            let wrong = days.indices.filter { counts[days[$0], default: 0] != most[$0] }
            #expect(wrong.isEmpty, "\(index) \(format): \(wrong.prefix(4).map { "\(days[$0]) has \(counts[days[$0], default: 0]), not \(most[$0])" })")
            if !wrong.isEmpty { return }
        }
    }

    // MARK: not checked yet

    /// A payment the bank wrote another way waits to be checked when the statement comes, which is one of the two. The answer that they are the same
    /// leaves one, for every file after that.
    @Test(arguments: ["EUR", "GBP"]) func whileAPaymentWaitsToBeChecked(home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: S.layouts), day = "2026-04-10"
        let mine: Set = [try #require(try await desk.brings(S.file(.table, Self.march(1...5, .table), home, name: "table"), to: [], new: 10).result.accountID)]
        try await desk.brings(S.file(.statement, Self.march(1...5, .statement), home, name: "statement"), to: mine, new: 0, known: 10)
        let written = [Row(day, -1_250, "Quarz Cafe", "Two coffees"), Row(day, -1_250, "", "NOVEL ORDER")], statement = [Row(day, -1_250, "QZ*TAVRIX 4711", "KARTE")]
        try await desk.brings(S.file(.table, [written[0]], home, name: "first"), to: mine, new: 1)
        try await desk.brings(S.file(.table, [written[1]], home, name: "second"), to: mine, new: 1, marked: 1)
        let known = try await desk.givesTruly(S.file(.statement, statement, home, name: "april"), mine).result
        #expect(known.added == 0 && known.already == 1)
        let mark = try #require(try await desk.phone.ledger.importMarks().first), kept = try #require(mark.candidates.first).id
        try await desk.phone.answerImportMark(mark.id, keeping: kept, plan: try await desk.phone.mergePlan(mark.id, keeping: kept))
        for (name, file) in [("april 2", S.file(.statement, statement, home, name: "april 2")), ("first 2", S.file(.table, [written[0]], home, name: "first 2")),
                             ("second 2", S.file(.table, [written[1]], home, name: "second 2"))] {
            try await desk.brings(file, to: mine, new: 0, known: 1)
            #expect(try await desk.countedLines().count { $0.hasPrefix(day) } == 1, "\(name)")
        }
    }
}
