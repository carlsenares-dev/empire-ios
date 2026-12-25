import Foundation
import Testing
@testable import Aresium

/// The store changes between a person's answer and their Yes. Then nothing is written, the window comes back and names the
/// change, what was picked stays picked, and a second Yes stores the file as it is shown now. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportChangedMeanwhileOutsideTests {
    private typealias T = HomeTest
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    nonisolated enum Kind: CaseIterable { case knownTable, unknownTable, statement }
    nonisolated enum Event: CaseIterable {
        case home, columns, nameTaken, sameFile, earlierDeleted, restoredWithout, restoredWith
    }

    private static let earlier = [B("2026-03-01", -1_100, "Quarz Cafe", "Lunch", nil), B("2026-03-04", -320, "Quarz Cafe", "Coffee", nil)]
    private static let later = [B("2026-03-04", -320, "Quarz Cafe", "Coffee", nil), B("2026-03-09", -2_475, "Tavrix Books", "Atlas", nil),
                                B("2026-03-12", 5_000, "Lumen Works", "Refund", nil)]
    private static let all = [earlier[0]] + later

    private static func file(_ kind: Kind, _ bookings: [B], name: String) -> ImportFile {
        switch kind {
        case .knownTable: F.table(bookings, hasCurrency: false, name: name)
        case .unknownTable: F.unknown(bookings, hasCurrency: false, name: name)
        case .statement: F.camt(bookings, name: name)
        }
    }

    /// Each kind of file with each change that can happen to it. A backup is restored only into a store without data, which a
    /// saved layout is; a statement has no columns and its account needs no name.
    nonisolated static let cases: [(Kind, Event)] = Kind.allCases.flatMap { kind in
        Event.allCases.filter { event in
            switch event {
            case .restoredWithout, .restoredWith: kind != .knownTable
            case .columns, .nameTaken: kind != .statement
            default: true
            }
        }.map { (kind, $0) }
    }

    @Test(arguments: cases) func aYesToWhatIsNoLongerSoStoresNothing(_ kind: Kind, _ event: Event) async throws {
        try await T.open("GB") {
            let known = kind == .knownTable ? [F.layout(hasCurrency: false)] : []
            let desk = try await OutsideDesk.open("GBP", layouts: known)
            let holdsEarlier = event == .earlierDeleted
            if holdsEarlier { try await desk.take(Self.file(kind, Self.earlier, name: "earlier"), rows: "USD", to: .new("Mine")) }

            await desk.give(Self.file(kind, Self.later, name: "later"))
            let window = try await desk.window()
            await desk.pick(rows: "USD", account: holdsEarlier ? nil : .new("Mine"), in: window)
            #expect(window.question?.content?.newCount == (holdsEarlier ? 2 : 3))
            let columns = window.question?.layout

            switch event {
            case .home: _ = try await desk.phone.setHomeCurrency(T.dollars)
            case .columns:
                var other = try #require(columns)
                (other.columns.counterparty, other.columns.text) = (other.columns.text, other.columns.counterparty)
                try await desk.phone.saveLayout(other)
            case .nameTaken:
                let other = ImportAttempt(file: F.bank([B("2026-03-02", -900)]), choice: ImportChoice(goesTo: .new("mine")))
                #expect(try await desk.phone.importFiles(attempts: [desk.phone.confirming(other)]).first?.added == 1)
            case .sameFile:
                let choice = ImportChoice(rows: "USD", layout: kind == .unknownTable ? columns : nil, goesTo: .new("Mine"))
                let same = ImportAttempt(file: Self.file(kind, Self.later, name: "same"), choice: choice)
                #expect(try await desk.phone.importFiles(attempts: [desk.phone.confirming(same)]).first?.added == 3)
            case .earlierDeleted: try await desk.deleteImport(of: "earlier")
            case .restoredWithout, .restoredWith:
                let other = try await OutsideDesk.open("GBP")
                if event == .restoredWith {
                    try await other.take(Self.file(kind, Self.later, name: "backup"), rows: "USD", to: .new("Mine"))
                } else {
                    try await other.take(F.bank([B("2026-01-02", -900)], name: "backup"), to: .new("Other"))
                }
                try await desk.phone.restore(try await other.phone.export().encoded())
            }

            let before = try await desk.phone.export()
            #expect(await window.yes())
            await desk.imports.pendingImportsFinished()
            #expect(try await desk.phone.export() == before, "nothing is written")
            #expect(!desk.imports.canRetry)
            let again = try await desk.window()
            #expect(again.whatChanged?.isEmpty == false, "it says what changed")
            switch event {
            case .home: #expect(again.whatChanged?.contains("USD") == true)
            case .columns: #expect(again.whatChanged?.contains("columns") == true)
            case .restoredWithout: #expect(again.whatChanged?.contains("backup") == true)
            // The backup brought an account with the name typed here, which the line may name instead.
            case .restoredWith: #expect(["backup", "account"].contains { again.whatChanged?.contains($0) == true })
            case .nameTaken, .sameFile, .earlierDeleted: break
            }
            #expect(again.currency.rows == "USD", "what was picked stays picked")

            // The name now belongs to another account: this one needs its own, or the person means the one that is there.
            if event == .nameTaken {
                #expect(!again.canConfirm && again.account?.problem(language: .english) != nil)
                again.changeAccount(to: .new("Mine too"))
            } else if kind != .statement, [.sameFile, .restoredWith].contains(event) {
                again.changeAccount(to: .stored(try await desk.account("Mine")))
            }
            await again.settled()
            let shown = try #require(again.question?.content)
            try await desk.yes(again)
            #expect(desk.imports.question == nil && !desk.imports.canRetry)
            #expect(desk.result(of: "later")?.added == shown.newCount && desk.result(of: "later")?.already == shown.alreadyCount)

            let extra: [B] = switch event {
            case .nameTaken: [B("2026-03-02", -900)]
            case .restoredWithout: [B("2026-01-02", -900)]
            default: []
            }
            #expect(try await desk.lines() == (Self.later + extra).lines(open: "USD"))
            #expect(shown.newCount == ([.sameFile, .restoredWith].contains(event) ? 0 : 3))
        }
    }

    /// Changes, one after the other, each after a new Yes: every one of them brings the window back.
    @Test func everyYesIsComparedAnew() async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout(hasCurrency: false)])
        await desk.give(Self.file(.knownTable, Self.all, name: "all"))
        for code in ["USD", "GBP", "EUR", "GBP"] {
            let window = try await desk.window()
            await desk.pick(rows: "GBP", account: .new("Mine"), in: window)
            _ = try await desk.phone.setHomeCurrency(try #require(HomeCurrency(code)))
            let before = try await desk.phone.export()
            try await desk.yes(window)
            #expect(try await desk.phone.export() == before)
            #expect(try await desk.window().whatChanged?.contains(code) == true)
        }
        try await desk.yes(try await desk.window())
        #expect(try await desk.lines() == Self.all.lines())
        #expect(try await desk.phone.ledger.accounts().map(\.name) == ["Mine"])
    }

    /// The store of a first file still adds up in nothing when its window opens; Settings decides it before the Yes.
    @Test(arguments: ["EUR", "USD"]) func theHomeIsDecidedElsewhere(code: String) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(nil)
            await desk.give(Self.file(.unknownTable, Self.all, name: "first"))
            let window = try await desk.window()
            await desk.pick(rows: "GBP", account: .new("Mine"), in: window)
            _ = try await desk.phone.setHomeCurrency(try #require(HomeCurrency(code)))
            let before = try await desk.phone.export()
            try await desk.yes(window)
            #expect(try await desk.phone.export() == before)
            let again = try await desk.window()
            #expect(again.whatChanged?.contains(code) == true)
            try await desk.yes(again)
            #expect(try await desk.phone.ledger.homeCurrency()?.code == code, "the file doesn't change it back")
            #expect(try await desk.lines() == Self.all.lines())
        }
    }

    /// The account the window proposed, which nobody picked by hand, is gone: the payments don't go to another one unseen.
    @Test func theProposedAccountIsDeleted() async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout()])
        let first = [B("2026-03-01", -1_100)], second = [B("2026-04-02", -900), B("2026-04-03", -100)]
        try await desk.take(F.table(first, name: "first"), to: .new("Mine"))
        let old = try await desk.account("Mine")
        await desk.give(F.table(second, name: "second"))
        let window = try await desk.window()
        #expect(window.account?.question.chosen == .stored(old))
        try await desk.deleteImport(of: "first")
        let before = try await desk.phone.export()
        try await desk.yes(window)
        #expect(try await desk.phone.export() == before)
        let again = try await desk.window()
        // The columns it was read with went with the account's last import: the file asks how it looks again.
        #expect(again.whatChanged?.contains("reads differently") == true)
        #expect(again.account?.question.chosen != .stored(old))
        await desk.pick(account: .new("Mine again"), in: again)
        try await desk.yes(again)
        #expect(try await desk.lines() == second.lines())
        #expect(try await desk.phone.ledger.accounts().map(\.name) == ["Mine again"])
    }

    /// Bookings that can't be read don't matter in euros, and stop the file in pounds. The home changes to pounds just before
    /// the Yes is stored: nothing is written. Back in euros the same file is stored, and its result counts the unread one.
    @Test func aFileThatIsRefusedAfterTheYesLeavesNothing() async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: [F.layout(hasCurrency: false)])
        let good = [B("2026-03-01", -1_100, "Quarz Cafe", "Lunch", nil), B("2026-03-09", -2_475, "Tavrix", "Atlas", nil), B("2026-03-20", -50, "Tavrix", "Fee", nil)]
        let rows = [F.layout(hasCurrency: false).header] + F.cells(good, hasCurrency: false) + [["2026-03-21", "Quarz Kiosk", "Snack", "?"]]
        let file = ImportFile(name: "unread", data: F.data(rows))
        await desk.give(file)
        let window = try await desk.window()
        await desk.pick(rows: "GBP", in: window)
        try #require(window.canConfirm)
        _ = try await desk.phone.setHomeCurrency(T.pounds)
        let before = try await desk.phone.export()
        try await desk.yes(window)
        #expect(try await desk.phone.export() == before)
        #expect(desk.imports.canRetry != (desk.imports.question != nil), "it waits in one place")
        if desk.imports.question != nil {
            let refused = try await desk.window()
            #expect(!refused.canConfirm && refused.problem != nil)
        }
        await desk.retry()
        #expect(try await desk.phone.export() == before, "pounds refuse it each time")

        _ = try await desk.phone.setHomeCurrency(.euro)
        if desk.imports.question != nil { try await desk.skip(); await desk.give(file) } else { await desk.retry() }
        if desk.imports.question != nil {
            let last = try await desk.window()
            await desk.pick(rows: "GBP", in: last)
            try await desk.yes(last)
        }
        #expect(try await desk.lines() == good.lines())
        #expect(desk.result(of: "unread")?.skippedBookedCount == 1)
    }
}
