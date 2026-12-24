import Foundation
import Testing
@testable import Aresium

@MainActor @Suite(.ownHomeCurrency)
struct HomeCurrencyInterruptedImportOutsideTests {
    @Test func aFailedFirstSaveKeepsTheFileAnswerForRetryWithoutSettlingTheHome() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let phone = try await PhoneTest.backend(storage: storage, chosen: ["groceries"])
        let file = ImportFile(name: "vellum.csv", data: Data("""
        Datum;Empfänger;Verwendungszweck;Betrag
        08.10.2025;Fern Paper Mill;Vellum;-19,75
        09.10.2025;Kite Paper Shop;Card;-2,50

        """.utf8))
        var attempt = ImportAttempt(file: file)
        let before = try await phone.export()
        let asked = try #require(try await phone.importFiles(attempts: [attempt]).first)
        let guess = try #require(asked.layoutGuess)
        let layout = try #require(LayoutDraft(guess: guess).layout)
        attempt.choice = ImportChoice(rows: "GBP", layout: layout)
        attempt = try await phone.confirming(attempt)
        #expect(try await phone.export() == before)

        await phone.ledger.failNextSaveForTesting()
        await #expect(throws: CocoaError.self) {
            _ = try await phone.importFiles(attempts: [attempt])
        }
        #expect(try await phone.ledger.homeCurrency() == nil)
        #expect(try await phone.export() == before)
        #expect(try await phone.dashboard().total.expense == 0)

        let saved = try #require(try await phone.importFiles(attempts: [attempt]).first)
        #expect(saved.added == 2)
        let after = try await phone.export()
        #expect(after.homeCurrency == "GBP")
        #expect(after.imports.map(\.id) == [attempt.id])
        #expect(after.layouts.map(\.currency) == ["GBP"])
        #expect(after.payments.count == 2)
        #expect(after.payments.allSatisfy { $0.currency == "GBP" })
        #expect(try await phone.dashboard().total.expense == 22.25)

        let reopened = try await PhoneTest.backend(storage: storage)
        let replay = try #require(try await reopened.importFiles(attempts: [attempt]).first)
        #expect(replay.replayedAttempt)
        #expect(replay.question == nil)
        #expect(try await reopened.export() == after)
        #expect(try await reopened.dashboard().total.expense == 22.25)
    }

    @Test func cancellingTheNextFileLeavesTheEarlierImportAndItsHomeIntact() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let first = HomeCurrencyStatementTest.vr("twill.csv", [
            ("05", "Hedge Loom", "Twill", "18,25", "GBP"),
        ])
        var second = ImportAttempt(file: HomeCurrencyStatementTest.vr("linen.csv", [
            ("06", "Thimble Loom", "Linen", "7,50", ""),
        ]), choice: ImportChoice(rows: "EUR"))

        _ = try await phone.importMadeUp([first])
        second = try await phone.confirming(second)
        let before = try await phone.export()
        let suspension = TestSuspension()
        let work = PhoneWork(phone)
        work.intercept[.importFiles] = { try await suspension.sleep() }
        let task = Task { [second] in try await phone.importFiles(attempts: [second]) }
        await suspension.entered()
        task.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(try await phone.export() == before)
        #expect(try await phone.dashboard().total.expense == 18.25)

        let result = try #require(try await phone.importFiles(attempts: [second]).first)
        #expect(result.added == 1 && result.question == nil)
        _ = try await phone.importFiles(attempts: [second])
        let after = try await phone.export()
        #expect(after.homeCurrency == "GBP")
        #expect(after.imports.count == 2 && after.payments.count == 2)
        #expect(after.payments.first { $0.currency == "EUR" }?.amountValue == -7.50)
        #expect(try await phone.dashboard().total.expense == 18.25)
    }

    @Test func restoringAcrossCurrenciesSurvivesAFailedSaveAndAnInterruptedRefresh() async throws {
        let source = try await PhoneTest.backend(chosen: ["groceries"])
        let file = HomeCurrencyStatementTest.vr("carvings.csv", [
            ("01", "Larch Carvings", "Handle", "725", "JPY"),
            ("02", "Aspen Whittlery", "Peg", "275", "JPY"),
        ])
        try #require(try await source.importFiles([file]).first?.added == 2)
        let backup = try await source.export()
        let data = try backup.encoded()
        #expect(backup.homeCurrency == "JPY")
        #expect(try await source.dashboard().total.expense == 1000)

        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let target = try await PhoneTest.backend(storage: storage)
        let dashboard = DashboardStore(phone: target)
        await dashboard.reload()
        try await dashboard.changeHome(to: try #require(HomeCurrency("GBP")))
        let before = try await target.export()
        #expect(before.homeCurrency == "GBP")
        await target.ledger.failNextSaveForTesting()
        await #expect(throws: CocoaError.self) { try await target.restore(data) }
        #expect(try await target.export() == before)
        #expect(try await target.dashboard().homeCurrency.code == "GBP")

        // The backup was saved when its refresh began, so retrying the restore cannot add a second copy.
        target.beforeWork = { work in
            if work == .restoreRefresh { throw CancellationError() }
        }
        do {
            try await target.restore(data)
        } catch is CancellationError {
            // A cancellation can reach the caller after the save.
        }
        target.beforeWork = nil
        let restored = try await target.export()
        #expect(restored.homeCurrency == "JPY")
        #expect(restored.payments == backup.payments)
        #expect(restored.imports == backup.imports)
        await #expect(throws: LedgerError.notEmpty) { try await target.restore(data) }

        let reopened = try await PhoneTest.backend(storage: storage)
        let shown = try await reopened.dashboard()
        #expect(shown.homeCurrency.code == "JPY")
        #expect(shown.total.expense == 1000)
        #expect(try await reopened.export() == restored)
    }
}
