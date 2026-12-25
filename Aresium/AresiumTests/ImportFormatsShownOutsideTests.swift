import Foundation
import Testing
@testable import Aresium

/// What is said before a file of a second format is saved is what the save does, also where the two formats write every payment differently: the
/// question's numbers, the window's, and those of a window that waits while the store changes. Every file is made up, and the numbers are
/// counted from its rows.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportFormatsShownOutsideTests {
    private typealias S = SeveralFormats
    private typealias Row = SeveralFormats.Row

    /// A payment a day from the 1st, each with an amount of its own, as a format writes it: no two formats have one word in common.
    private static func month(_ month: Int, _ days: ClosedRange<Int>, _ format: S.Format, times: Int = 1) -> [Row] {
        days.flatMap { day -> [Row] in
            let row: Row = switch format {
            case .statement, .mt940: Row(S.day(month, day), -(month * 1_000 + day), "QZ*\(day)4711", "KARTENZAHLUNG")
            case .table, .numberedTable: Row(S.day(month, day), -(month * 1_000 + day), "Tavrix Shop \(day)", "Purchase")
            case .other, .numberedOther: Row(S.day(month, day), -(month * 1_000 + day), "", "Order \(month)-\(day)")
            }
            return Array(repeating: row, count: times)
        }
    }
    private static func numbers(_ text: String?) -> [Int] { (text ?? "").split { !$0.isNumber }.compactMap { Int($0) } }

    nonisolated struct Size: Sendable, CustomTestStringConvertible {
        /// So many days are there already and so many are new. The stored payments are there so often, and the file's.
        let there: Int, new: Int, stored: Int, given: Int
        var testDescription: String { "\(there) days there, \(new) new, \(stored) times stored, \(given) times in the file" }
        var added: Int { new * given + there * max(0, given - stored) }
        var count: Int { (there + new) * given }
    }
    nonisolated static let sizes = [Size(there: 3, new: 0, stored: 1, given: 1), Size(there: 9, new: 1, stored: 1, given: 1), Size(there: 12, new: 9, stored: 1, given: 1),
                                    Size(there: 6, new: 2, stored: 2, given: 1), Size(there: 6, new: 2, stored: 2, given: 2), Size(there: 5, new: 1, stored: 2, given: 3)]

    /// The first file of a second format: the question says how many of its payments are there and how many are added, in both languages, and a Yes
    /// does that. A No imports all of them into another account.
    @Test(arguments: sizes, ["EUR", "GBP"]) func theQuestionsNumbers(_ size: Size, home: String) async throws {
        for answer in [ImportAnswers.Overlap.Answer.sameAccount, .other] {
            let desk = try await OutsideDesk.open(home, layouts: S.layouts), stored = Self.month(3, 1...size.there, .table, times: size.stored)
            let mine = try #require(try await desk.brings(S.file(.table, stored, home, name: "table"), to: [], new: stored.count).result.accountID)
            let rows = Self.month(3, 1...(size.there + size.new), .statement, times: size.given)
            let window = try #require(try await desk.opens(S.file(.statement, rows, home, name: "statement"))), overlap = try #require(window.overlap)
            let shared = size.there * min(size.stored, size.given)
            #expect(overlap.account == mine && overlap.rows.count == shared && overlap.count == size.count && overlap.adds == size.added)
            // The first pairs are those with different names, which all of them are.
            #expect(overlap.pairs.count == 3 && overlap.pairs.allSatisfy { $0.hasTwoNames && $0.stored.contains("Tavrix") })
            for language in [AppLanguage.english, .german] {
                let words = OverlapWords(overlap, language: language)
                #expect(Self.numbers(words.found.replacingOccurrences(of: overlap.name, with: "")) == [shared, size.count], "\(words.found)")
                #expect(Self.numbers(words.yesDoes?.replacingOccurrences(of: overlap.name, with: "")) == [size.added], "\(words.yesDoes ?? "")")
            }
            #expect(await window.says(answer))
            await desk.imports.pendingImportsFinished()
            let result = try #require(desk.result(of: "statement")), isSame = answer == .sameAccount
            #expect(result.added == (isSame ? size.added : size.count) && result.already == (isSame ? size.count - size.added : 0) && result.marked == 0)
            #expect((result.accountID == mine) == isSame)
            #expect(try await desk.countedLines().count == stored.count + result.added)
        }
    }

    /// A later table in pounds and dollars shows how many of its payments are new, and those are the ones its Yes adds.
    @Test(arguments: sizes, ["GBP", "USD"]) func theWindowsNumbers(_ size: Size, home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: S.layouts), january = Self.month(1, 1...5, .table)
        let mine = try #require(try await desk.brings(S.file(.table, january, home, name: "table"), to: [], new: 5).result.accountID)
        let statement = S.file(.statement, Self.month(1, 1...5, .statement) + Self.month(3, 1...size.there, .statement, times: size.stored), home, name: "statement")
        try await desk.brings(statement, to: [mine], new: size.there * size.stored, known: 5)
        let rows = Self.month(3, 1...(size.there + size.new), .table, times: size.given), window = try #require(try await desk.opens(S.file(.table, rows, home, name: "march")))
        #expect(window.overlap == nil && window.stop == nil && window.canConfirm && window.account?.question.chosen == .stored(mine))
        let content = try #require(window.question?.content)
        #expect(content.newCount == size.added && content.alreadyCount == size.count - size.added && content.changedAmount == 0)
        let before = Set(try await desk.homes().keys)
        #expect(content.outcomes.allSatisfy { if case let .known(id) = $0 { before.contains(id) } else { $0 == .new } })
        try await desk.yes(window)
        let result = try #require(desk.result(of: "march"))
        #expect(result.added == size.added && result.already == size.count - size.added && result.marked == 0)
        #expect(try await desk.homes().count == before.count + size.added)
    }

    /// While a table's window is open, a statement brings payments of the table under other names. What the window showed isn't so any more: its Yes
    /// writes nothing, it says so, and shows the numbers that are saved then.
    @Test(arguments: ["GBP", "USD"]) func theStoreChangesWhileTheWindowIsOpen(home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: S.layouts)
        let mine = try #require(try await desk.brings(S.file(.table, Self.month(1, 1...5, .table), home, name: "table"), to: [], new: 5).result.accountID)
        try await desk.brings(S.file(.statement, Self.month(1, 1...5, .statement), home, name: "statement"), to: [mine], new: 0, known: 5)
        let window = try #require(try await desk.opens(S.file(.table, Self.month(3, 1...8, .table), home, name: "march")))
        #expect(window.question?.content?.newCount == 8)
        let more = try #require(try await desk.phone.importFiles([S.file(.statement, Self.month(3, 3...10, .statement), home, name: "more")]).first)
        #expect(more.added == 8 && !more.asks)
        let before = try await desk.phone.export()
        #expect(await window.yes())
        await desk.imports.pendingImportsFinished()
        #expect(try await desk.phone.export() == before)
        let again = try await desk.window()
        #expect(again.whatChanged?.isEmpty == false && again.question?.content?.newCount == 2 && again.question?.content?.alreadyCount == 6)
        try await desk.yes(again)
        #expect(desk.result(of: "march")?.added == 2 && desk.result(of: "march")?.already == 6)
        #expect(try await desk.countedLines() == (Self.month(1, 1...5, .table) + Self.month(3, 1...10, .table)).map { $0.line(home) }.sorted())
    }

    /// The save breaks off before or after the payments are written. Retry ends with the same numbers, and nothing is there twice.
    @Test(arguments: [false, true], ["EUR", "GBP"]) func interrupted(isAfterTheSave: Bool, home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: S.layouts)
        let mine = try #require(try await desk.brings(S.file(.table, Self.month(1, 1...9, .table), home, name: "table"), to: [], new: 9).result.accountID)
        let window = try #require(try await desk.opens(S.file(.statement, Self.month(1, 3...12, .statement), home, name: "statement")))
        if isAfterTheSave { desk.phone.beforeSort = { throw CancellationError() } } else { await desk.phone.ledger.failNextSaveForTesting() }
        #expect(await window.says(.sameAccount))
        await desk.imports.pendingImportsFinished()
        desk.phone.beforeSort = nil
        #expect(desk.imports.canRetry)
        #expect(try await desk.countedLines().count == (isAfterTheSave ? 12 : 9))
        await desk.retry()
        let result = try #require(desk.result(of: "statement"))
        #expect(!desk.imports.canRetry && result.added == 3 && result.already == 7 && result.accountID == mine)
        #expect(try await desk.countedLines() == Self.month(1, 1...12, .table).map { $0.line(home) }.sorted())
    }

    /// Both formats of two months in one go, on an account that has taken both before: nothing is asked in euros, each table shows its line in pounds,
    /// and each file is compared with what the ones before it left.
    @Test(arguments: ["EUR", "GBP"], [false, true]) func severalFilesAtOnce(home: String, tableFirst: Bool) async throws {
        let desk = try await OutsideDesk.open(home, layouts: S.layouts)
        let mine = try #require(try await desk.brings(S.file(.table, Self.month(1, 1...9, .table), home, name: "table"), to: [], new: 9).result.accountID)
        try await desk.brings(S.file(.statement, Self.month(1, 1...9, .statement), home, name: "statement"), to: [mine], new: 0, known: 9)
        let formats: [S.Format] = tableFirst ? [.table, .statement] : [.statement, .table]
        await desk.give((2...3).flatMap { month in formats.map { S.file($0, Self.month(month, 1...12, $0), home, name: "\($0) \(month)") } })
        #expect(try await desk.answersTruly([mine]).allSatisfy { $0 == .yes && home != "EUR" })
        for month in 2...3 {
            let results = try formats.map { try #require(desk.result(of: "\($0) \(month)")) }
            #expect(results.map(\.added).reduce(0, +) == 12 && results.map(\.already).reduce(0, +) == 12 && results.allSatisfy { $0.marked == 0 })
        }
        #expect(try await desk.countedLines() == (Self.month(1, 1...9, .table) + Self.month(2, 1...12, .table) + Self.month(3, 1...12, .table)).map { $0.line(home) }.sorted())
    }

    /// Many payments that only the other format brought, all under other names, on days the account has: the file isn't stopped as one that
    /// doesn't fit. One of another account, whose amounts are others, still is.
    @Test(arguments: [S.Format.statement, .table, .other]) func aFileThatFitsIsNotStopped(_ format: SeveralFormats.Format) async throws {
        let formats = [S.Format.statement, .table, .other], desk = try await OutsideDesk.open("EUR", layouts: S.layouts)
        var mine: Set<String> = []
        for (index, each) in formats.enumerated() {
            let january = S.file(each, Self.month(1, 1...5, each), "EUR", name: "\(each)")
            mine.insert(try #require(try await desk.brings(january, to: mine, new: index == 0 ? 5 : 0, known: index == 0 ? 0 : 5).result.accountID))
        }
        let first = formats.first { $0 != format } ?? .table
        try await desk.brings(S.file(first, Self.month(3, 1...20, first), "EUR", name: "march"), to: mine, new: 20)
        let strangers = Self.month(3, 1...20, format).map { Row($0.day, $0.cents - 50_000, $0.shop, $0.text) }
        let window = try await desk.stops(S.file(format, strangers, "EUR", name: "strangers"))
        #expect(window.stop?.knownDays?.missing == 18, "the first and the last day aren’t sure to be complete")
        try await desk.skip()
        #expect(try await desk.brings(S.file(format, Self.month(3, 1...20, format), "EUR", name: "march too"), to: mine, new: 0, known: 20).asked == [])
        #expect(try await desk.countedLines().count == 25)
    }
}
