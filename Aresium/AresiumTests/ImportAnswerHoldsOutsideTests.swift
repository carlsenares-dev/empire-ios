import Foundation
import Testing
@testable import Aresium

/// An answer about another account's payments holds for exactly what the window showed. When the store changes before it is saved, nothing
/// is written and the window comes back; a file that broke off before it was saved is saved by the same answer, and one that broke
/// off after it gives the same result. At the end every payment counts as often as it is there. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportAnswerHoldsOutsideTests {
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    private static let number = "iban:" + F.iban

    private static func month(_ month: Int, _ days: ClosedRange<Int>, _ code: String = "EUR") -> [B] {
        days.map { B(String(format: "2026-%02d-%02d", month, $0), -(month * 1_000 + $0 * 10), "Quarz Shop \($0)", "Purchase", code) }
    }

    /// What the person says, and whether the statement's account is there already.
    nonisolated struct Answer: Sendable, CustomTestStringConvertible {
        let answer: ImportAnswers.Overlap.Answer, hasOwn: Bool
        var isTheSame: Bool { answer != .other }
        var testDescription: String { "\(answer)\(hasOwn ? ", its account is there" : "")" }
    }
    nonisolated static let answers = [Answer(answer: .sameAccount, hasOwn: false), Answer(answer: .leaveOut, hasOwn: true),
                                      Answer(answer: .other, hasOwn: false), Answer(answer: .other, hasOwn: true)]

    private static let march = month(3, 1...8), april = month(4, 1...4), january = month(1, 1...3)
    private static let file = march + april

    /// A table's account has March; the statement of March and April is open, which has January already where its account is there.
    private static func open(_ answer: Answer) async throws -> (desk: OutsideDesk, table: String, window: FileCheckModel) {
        let desk = try await OutsideDesk.open("EUR")
        if answer.hasOwn { try await desk.take(F.camt(january, name: "january")) }
        let table = try #require(try await desk.take(F.bank(march, name: "march")).accountID)
        let window = try #require(try await desk.opens(F.camt(file, name: "file")))
        #expect(window.overlap?.rows.count == 8 && window.overlap?.beginsAccount == !answer.hasOwn)
        return (desk, table, window)
    }

    // MARK: the store changes

    nonisolated enum Event: CaseIterable { case nothing, moreThere, deleted, leftOut, inItsOwnAccount, restored }

    private static func happens(_ event: Event, in desk: OutsideDesk, table: String) async throws {
        switch event {
        case .nothing: break
        case .moreThere:
            let more = ImportAttempt(file: F.bank(march.suffix(2) + april.prefix(2), name: "more"))
            #expect(try await desk.phone.importFiles(attempts: [more]).first?.added == 2)
        case .deleted: try await desk.deleteImport(of: "march")
        case .leftOut: try await desk.leaveOut("march")
        case .inItsOwnAccount:
            let said = ImportAnswers(overlaps: [.init(account: table, payments: try await desk.rowsHad(byAll: table), answer: .other)])
            let same = try await desk.phone.confirming(ImportAttempt(file: F.camt(march, name: "own"), choice: ImportChoice(answers: said)))
            #expect(try await desk.phone.importFiles(attempts: [same]).first?.added == 8)
        case .restored:
            let backup = try await desk.phone.export().encoded()
            for name in try await desk.fileNames() { try await desk.deleteImport(of: name) }
            try await desk.phone.restore(backup)
        }
    }

    /// Everything that counts at the end, for somebody who answers truly each time they are asked.
    private static func atTheEnd(_ event: Event, _ answer: Answer) -> [B] {
        let own = answer.hasOwn ? january : []
        return switch event {
        case .nothing, .restored: own + (answer.isTheSame ? file : march + file)
        case .moreThere: own + (answer.isTheSame ? file : march + april.prefix(2) + file)
        case .deleted, .leftOut: own + file
        // Somebody else imported them twice.
        case .inItsOwnAccount: own + march + file
        }
    }
    private static func mine(_ table: String, _ answer: Answer) -> Set<String> { answer.isTheSame ? [table, number] : [number] }

    /// While the window is open. What is shown there isn't so any more, so the answer to it saves nothing, unless what it says is right.
    @Test(arguments: Event.allCases, answers) func beforeTheAnswer(_ event: Event, _ answer: Answer) async throws {
        let (desk, table, window) = try await Self.open(answer)
        try await Self.happens(event, in: desk, table: table)
        let before = try await desk.phone.export(), isAll = await window.says(answer.answer)
        await desk.imports.pendingImportsFinished()
        if event == .nothing { #expect(isAll && desk.imports.question == nil) }
        if event == .moreThere || event == .restored {
            #expect(desk.imports.question != nil, "it has ten by now, not eight, or is another store")
            #expect(try await desk.phone.export() == before)
        }
        try await desk.answersTruly(Self.mine(table, answer))
        #expect(desk.result(of: "file")?.failed == false && !desk.imports.canRetry)
        #expect(try await desk.countedLines() == Self.atTheEnd(event, answer).lines())
        #expect(try await desk.fileNames().count { $0 == "file" } == 1)
    }

    nonisolated enum Moment: CaseIterable { case answered, interrupted }

    /// After the answer: right before the file is saved, or while it waits for Retry. Nothing is written and the window is back; without a
    /// change Retry saves it with the answer it has.
    @Test(arguments: Event.allCases, answers) func betweenTheAnswerAndTheSave(_ event: Event, _ answer: Answer) async throws {
        for moment in Moment.allCases {
            let (desk, table, window) = try await Self.open(answer), asShown = try await desk.phone.export()
            var before = asShown
            desk.work.intercept[.importFiles] = {
                if moment == .interrupted { throw CancellationError() }
                try await Self.happens(event, in: desk, table: table)
                before = try await desk.phone.export()
            }
            #expect(await window.says(answer.answer))
            await desk.imports.pendingImportsFinished()
            if moment == .interrupted {
                #expect(desk.imports.canRetry && desk.imports.question == nil)
                #expect(try await desk.phone.export() == asShown)
                try await Self.happens(event, in: desk, table: table)
                before = try await desk.phone.export()
                await desk.retry()
            }
            if event == .nothing {
                #expect(desk.imports.question == nil && !desk.imports.canRetry, "\(moment): it was answered")
            } else {
                #expect(try await desk.phone.export() == before, "\(moment): nothing is written")
                #expect(desk.imports.question != nil, "\(moment)")
                if desk.imports.question != nil { #expect(try await desk.window().whatChanged?.isEmpty == false, "\(moment): it says what changed") }
                try await desk.answersTruly(Self.mine(table, answer))
            }
            let result = try #require(desk.result(of: "file"))
            #expect(!result.failed && !desk.imports.canRetry)
            #expect(try await desk.countedLines() == Self.atTheEnd(event, answer).lines(), "\(moment)")
            #expect(try await desk.fileNames().count { $0 == "file" } == 1)
            #expect(result.added + result.already + result.leftOut.reduce(0) { $0 + $1.count } == 12, "every row of the file is told")
        }
    }

    /// The payments are saved, and then the import breaks off. Retry gives the same result again, also when the other account is gone by
    /// then, and saves nothing twice.
    @Test(arguments: answers, [false, true]) func afterTheSave(_ answer: Answer, isGone: Bool) async throws {
        let (desk, _, window) = try await Self.open(answer)
        desk.phone.beforeSort = { throw CancellationError() }
        #expect(await window.says(answer.answer))
        await desk.imports.pendingImportsFinished()
        desk.phone.beforeSort = nil
        #expect(desk.imports.canRetry && desk.imports.question == nil)
        let saved = try await desk.record("file")
        if isGone { try await desk.deleteImport(of: "march") }
        let before = try await desk.countedLines()
        await desk.retry()
        #expect(!desk.imports.canRetry && desk.imports.question == nil)
        let result = try #require(desk.result(of: "file"))
        #expect(result.added == (answer.isTheSame ? 4 : 12))
        #expect(result.already == (answer.answer == .sameAccount ? 8 : 0) && result.leftOut.map(\.count) == (answer.answer == .leaveOut ? [8] : []))
        #expect(result.leftOut == saved.leftOutPayments ?? [])
        #expect(try await desk.record("file") == saved)
        #expect(try await desk.countedLines() == before)
        #expect(try await desk.fileNames().count { $0 == "file" } == 1)
    }

    /// In pounds the account's line comes after "No". An answer given before it holds until the Yes, and is asked again when the store changed
    /// in between; the name that was typed stays.
    @Test(arguments: [Event.nothing, .moreThere, .restored]) func theLineAfterTheAnswer(_ event: Event) async throws {
        let march = Self.month(3, 1...8, "GBP"), april = Self.month(4, 1...4, "GBP"), desk = try await OutsideDesk.open("GBP")
        let first = try #require(try await desk.take(F.camt(march, name: "march")).accountID)
        let window = try #require(try await desk.opens(F.bank(march + april, name: "file")))
        #expect(await window.says(.other) == false)
        #expect(window.overlap == nil && window.account?.question.chosen == nil && !window.canConfirm)
        await desk.pick(account: .new("Theirs"), in: window)
        #expect(window.canConfirm && window.question?.content?.newCount == 12)
        switch event {
        case .moreThere: #expect(try await desk.phone.importFiles([F.camt(april, name: "april")]).first?.added == 4)
        case .restored:
            let backup = try await desk.phone.export().encoded()
            try await desk.deleteImport(of: "march")
            try await desk.phone.restore(backup)
        default: break
        }
        let before = try await desk.phone.export()
        #expect(await window.yes())
        await desk.imports.pendingImportsFinished()
        if event != .nothing {
            #expect(try await desk.phone.export() == before)
            let again = try await desk.window()
            #expect(again.whatChanged?.isEmpty == false)
            #expect(again.overlap?.rows.count == (event == .moreThere ? 12 : 8), "it is asked again")
            _ = await again.says(.other)
            if desk.imports.question != nil {
                #expect(again.account?.question.name == "Theirs", "what was picked stays picked")
                try await desk.yes(again)
            }
        }
        #expect(desk.imports.question == nil && desk.result(of: "file")?.added == 12)
        #expect(try await desk.lines(in: desk.account("Theirs")) == (march + april).lines())
        #expect(try await desk.lines(in: first) == (event == .moreThere ? march + april : march).lines())
    }

    // MARK: several files at once

    /// The same file twice in one go: the answer to the first doesn't speak for the second, and nothing is there twice.
    @Test(arguments: answers) func theSameFileTwice(_ answer: Answer) async throws {
        let desk = try await OutsideDesk.open("EUR")
        if answer.hasOwn { try await desk.take(F.camt(Self.january, name: "january")) }
        let table = try #require(try await desk.take(F.bank(Self.march, name: "march")).accountID)
        await desk.give(F.camt(Self.file, name: "first"), F.camt(Self.file, name: "second"))
        let asked = try await desk.answersTruly(Self.mine(table, answer))
        let question = answer.hasOwn ? OutsideQuestion.samePayments(table, found: 8) : .sameAccount(table, found: 8)
        // What was left out of the first is still only in the other account.
        #expect(asked == (answer.answer == .leaveOut ? [question, question] : [question]))
        let first = try await desk.record("first"), second = try #require(desk.result(of: "second"))
        #expect(first.leftOutPayments?.map(\.count) == (answer.answer == .leaveOut ? [8] : nil))
        #expect(first.newCount == (answer.isTheSame ? 4 : 12) && second.added == 0)
        #expect(second.already == (answer.answer == .leaveOut ? 4 : 12))
        #expect(second.leftOut.map(\.count) == (answer.answer == .leaveOut ? [8] : []))
        #expect(try await desk.countedLines() == Self.atTheEnd(.nothing, answer).lines())
    }

    /// The statement and the next table come together, in both orders. The second file is compared with what the first one left.
    @Test(arguments: [false, true], ["EUR", "GBP"]) func theStatementAndTheNextTable(tableFirst: Bool, home: String) async throws {
        let march = Self.month(3, 1...8, home), april = Self.month(4, 1...8, home), desk = try await OutsideDesk.open(home, layouts: [F.layout()])
        let mine = try #require(try await desk.take(F.bank(march, name: "march"), to: .new("Mine")).accountID)
        let statement = F.camt(march + april.prefix(4), name: "statement"), table = F.bank(april, name: "april")
        await desk.give(tableFirst ? [table, statement] : [statement, table])
        let asked = try await desk.answersTruly([mine])
        #expect(asked.compactMap(\.other) == [mine])
        #expect(asked.contains(.sameAccount(mine, found: tableFirst ? 12 : 8)))
        #expect(try await desk.lines(in: mine) == (march + april).lines())
        #expect(try await desk.phone.ledger.accounts().count == 1)
    }

    /// Two new tables come together, and the second one's payments are there only since the first one's answer.
    @Test func theSecondFileMeetsWhatTheFirstBrought() async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: [F.layout()])
        let mine = try #require(try await desk.take(F.bank(Self.march, name: "march")).accountID)
        await desk.give(F.camt(Self.file, name: "statement"), F.table(Self.april + Self.month(5, 1...2), name: "table"))
        let asked = try await desk.answersTruly([mine])
        #expect(asked == [.sameAccount(mine, found: 8), .sameAccount(mine, found: 4)])
        #expect(try await desk.lines(in: mine) == (Self.file + Self.month(5, 1...2)).lines())
    }

    /// Cancel after the answer about another account: nothing of the file stays, and given again it asks again.
    @Test func cancelledAfterTheAnswer() async throws {
        let march = Self.month(3, 1...8, "GBP"), desk = try await OutsideDesk.open("GBP")
        let first = try #require(try await desk.take(F.camt(march, name: "march")).accountID), before = try await desk.phone.export()
        for _ in 0..<2 {
            let window = try #require(try await desk.opens(F.bank(march, name: "file")))
            #expect(window.overlap?.account == first)
            #expect(await window.says(.other) == false)
            window.cancel()
            await desk.imports.pendingImportsFinished()
            #expect(desk.imports.question == nil && !desk.imports.canRetry)
            #expect(try await desk.phone.export() == before)
        }
    }
}
