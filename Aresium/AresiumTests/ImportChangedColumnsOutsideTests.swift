import Foundation
import Testing
@testable import Aresium

/// A table's columns are confirmed another way than its earlier files were read. On days the account doesn't have yet nothing else
/// shows it, so the window says in one line how the earlier ones were read; it doesn't stop the file. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportChangedColumnsOutsideTests {
    private typealias B = OutsideBooking

    /// The days between 1 and 12 March, and one in July that is in June when day and month are swapped: both are new days.
    private static func march(_ code: String) -> [FitRow] {
        (1...12).map { FitRow(String(format: "2026-03-%02d", $0), -100 - $0, "Quarz Shop \($0)") }.in(code)
    }
    private static func july(_ code: String) -> [FitRow] {
        [FitRow("2026-07-06", -2_100, "Tavrix", "Map", valued: "2026-07-08"), FitRow("2026-07-06", 5_000, "Lumen Works", "Refund", valued: "2026-07-08")].in(code)
    }
    private static let right = FitTable.layout()

    private static func line(_ other: FitReading) -> String {
        switch other {
        case .dayAndMonth: "Earlier files were read with dates like \(LayoutDraft.example(of: "DD/MM/YYYY"))."
        case .outAndIn: "Earlier files used “Money out” as money out and “Money in” as money in."
        case .valueDate: "Earlier files used “Booked” as the date."
        }
    }

    /// The desk with March stored, and what a window would show for a file whose columns the person confirmed as `layout`.
    private static func desk(_ home: String, _ rows: [FitRow]? = nil) async throws -> OutsideDesk {
        let desk = try await OutsideDesk.open(home, layouts: [right])
        let rows = rows ?? march(home)
        try await desk.fits(FitTable.file(rows, name: "march"), added: rows.count, to: .new("Mine"))
        return desk
    }
    private static func shown(_ file: ImportFile, _ layout: CsvLayout, in desk: OutsideDesk) async throws -> (attempt: ImportAttempt, question: FileQuestion) {
        var attempt = ImportAttempt(file: file, choice: ImportChoice(layout: layout))
        let answer = try await desk.phone.answer(for: attempt, with: attempt.choice)
        guard case let .question(question) = answer else { throw EngineError.invalidAnswer("no question") }
        attempt.choice.yes = question.content
        return (attempt, question)
    }
    private static func says(_ question: FileQuestion) -> String? { question.earlier.map { FileCheckWording.earlier($0, language: .english) } }

    @Test(arguments: FitReading.allCases, ["EUR", "GBP", "USD"]) func newDaysReadAnotherWay(_ other: FitReading, home: String) async throws {
        let desk = try await Self.desk(home), july = Self.july(home), turned = other.turned(Self.right), before = try await desk.phone.export()
        let (attempt, question) = try await Self.shown(FitTable.file(july, name: "july"), turned, in: desk)
        #expect(Self.says(question) == Self.line(other))
        #expect(question.stop == nil && question.content?.newCount == 2, "it is a line, not a stop")
        #expect(try await desk.phone.export() == before)
        let result = try #require(try await desk.phone.importFiles(attempts: [attempt]).first)
        #expect(result.added == 2)
        #expect(try await desk.lines() == (Self.march(home).map(\.booking) + july.map(other.read)).lines().map { $0.replacingOccurrences(of: "GBP", with: home) })
        // From now on files are read as this one was, and back again the line names this reading.
        #expect(try await desk.phone.ledger.layouts().count == 1)
        let next = FitTable.file([FitRow("2026-09-08", -900, "Tavrix").in(home)], name: "september")
        #expect(Self.says(try await Self.shown(next, turned, in: desk).question) == nil)
        #expect(Self.says(try await Self.shown(next, Self.right, in: desk).question) != nil)
        try await desk.fits(next, added: 1)
        #expect(try await desk.lines().contains(B.line(other == .dayAndMonth ? "2026-08-09" : "2026-09-08", other == .outAndIn ? 9 : -9, home)))
    }

    /// The file has July and other bookings on March's days, so it is stopped and its columns can be changed. In the column check the line
    /// comes and goes with the columns that are chosen.
    @Test(arguments: FitReading.allCases) func theLineFollowsTheColumns(_ other: FitReading) async throws {
        let desk = try await Self.desk("GBP"), before = try await desk.phone.export()
        let strangers = (3...8).map { FitRow(String(format: "2026-03-%02d", $0), -4_000 - $0, "Lumen Works \($0)") }
        let window = try #require(try await desk.opens(FitTable.file(strangers + Self.july("GBP"), name: "july")))
        #expect(window.question?.earlier == nil && window.stop?.knownDays?.missing == 6)
        window.changeColumns()
        let columns = try #require(window.columns)
        await columns.settled()
        #expect(columns.question != nil && columns.question?.earlier == nil)
        switch other {
        case .dayAndMonth: columns.setDateFormat("MM/DD/YYYY")
        case .outAndIn:
            columns.choose(.debit, column: 5)
            columns.choose(.credit, column: 4)
        case .valueDate:
            columns.choose(.date, column: 1)
            columns.choose(.valueDate, column: 0)
        }
        await columns.settled()
        #expect(columns.question.flatMap(Self.says) == Self.line(other))
        await other.putRight(columns)
        #expect(columns.question != nil && columns.question?.earlier == nil)
        #expect(try await desk.phone.export() == before)
    }

    /// Where the rows are stored already, the file is stopped as well.
    @Test(arguments: FitReading.allCases, ["EUR", "GBP"]) func knownDaysStopAsWell(_ other: FitReading, home: String) async throws {
        let rows = (1...12).map { FitRow(String(format: "2026-03-%02d", $0), -100 - $0, "Quarz Shop \($0)", valued: String(format: "2026-03-%02d", $0 + 1)) }.in(home)
        let desk = try await Self.desk(home, rows), before = try await desk.phone.export()
        let (attempt, question) = try await Self.shown(FitTable.file(rows, name: "again"), other.turned(Self.right), in: desk)
        #expect(question.stop?.readDifferently?.isCertain == true && question.content == nil)
        #expect(Self.says(question) == Self.line(other))
        #expect(try await desk.phone.importFiles(attempts: [attempt]).first?.asks == true)
        #expect(try await desk.phone.export() == before)
    }

    /// The same columns under another name, headings with another spelling, a table nothing is stored of, or whose imports are gone:
    /// there is nothing to say.
    @Test(arguments: ["EUR", "GBP"]) func nothingToSay(home: String) async throws {
        let july = FitTable.file(Self.july(home), name: "july"), turned = FitReading.valueDate.turned(Self.right)
        let desk = try await Self.desk(home)
        var renamed = Self.right
        renamed.name = "Quarz Bank"
        var spelled = Self.right
        spelled.header = ["BOOKED", "valued", "Name", "Details", "Money-out", "money in", "Currency"]
        for layout in [Self.right, renamed, spelled] { #expect(Self.says(try await Self.shown(july, layout, in: desk).question) == nil) }

        #expect(Self.says(try await Self.shown(july, turned, in: desk).question) != nil)
        try await desk.deleteImport(of: "march")
        #expect(Self.says(try await Self.shown(july, turned, in: desk).question) == nil, "no payment was read the other way")

        let empty = try await OutsideDesk.open(home, layouts: [Self.right])
        try await empty.take(OutsideFiles.bank([B("2026-03-02", -500, "Quarz Bank", "Fee", home)], name: "other"), to: .new("Other"))
        #expect(Self.says(try await Self.shown(july, turned, in: empty).question) == nil, "only another table is there")
    }

    /// Two files of an unknown table wait. The first is confirmed one way, and the second, answered before that and interrupted,
    /// another way: it isn't stored by its old answer.
    @Test(arguments: ["EUR", "GBP"]) func anAnswerFromBeforeTheColumnsWereSaved(home: String) async throws {
        let desk = try await OutsideDesk.open(home), other = FitReading.valueDate, turned = other.turned(Self.right)
        let choice = ImportChoice(layout: turned, goesTo: .new("Mine")), july = FitTable.file(Self.july(home), name: "july")
        let old = try await desk.phone.confirming(ImportAttempt(file: july, choice: choice))
        let march = ImportAttempt(file: FitTable.file(Self.march(home), name: "march"), choice: ImportChoice(layout: Self.right, goesTo: .new("Mine")))
        #expect(try await desk.phone.importFiles(attempts: [desk.phone.confirming(march)]).first?.added == 12)
        let before = try await desk.phone.export()
        let result = try #require(try await desk.phone.importFiles(attempts: [old]).first)
        #expect(result.asks && result.added == 0 && result.change != nil)
        // Its new account's name is taken by now. With the account that has it picked, the window says how the first was read.
        #expect(result.question?.account?.problem == .nameTaken)
        var again = old
        again.choice.goesTo = .stored(try #require(try await desk.homes().values.first))
        again.choice.yes = nil
        guard case let .question(question) = try await desk.phone.answer(for: again, with: again.choice) else { throw EngineError.invalidAnswer("no question") }
        #expect(Self.says(question) == Self.line(other) && question.stop == nil && question.content?.newCount == 2)
        #expect(try await desk.phone.export() == before)
    }
}
