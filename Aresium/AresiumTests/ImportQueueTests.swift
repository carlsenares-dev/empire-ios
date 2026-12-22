import Foundation
import Testing
@testable import Aresium

/// The import's queue: what waits for an answer, for Retry and for the first file. Every file here is made up.
@MainActor
struct ImportQueueTests {
    typealias T = HomeTest
    typealias Q = ImportQuestionTests

    @MainActor struct Setup {
        let phone: PhoneBackend
        let dashboard: DashboardStore
        let imports: ImportStore
        let work: PhoneWork

        func give(_ files: [ImportFile]) async {
            imports.debugImport(files)
            await imports.importAndWait()
        }

        /// The files stored so far, in order.
        func stored() async throws -> [String] {
            try await phone.ledger.importRecords().reversed().compactMap(\.fileName)
        }
    }

    /// A store in which a file named by `german`'s columns asks for its currency; `decided`: with a payment of its own.
    private func setup(decided: Bool = false) async throws -> Setup {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        try await phone.saveLayout(Q.german)
        if decided { _ = try await phone.ledger.add(T.file([T.row("own", "EUR")]), account: T.account, fileName: "own.csv") }
        let dashboard = DashboardStore(phone: phone, showsCurrency: false)
        return Setup(phone: phone, dashboard: dashboard,
                     imports: ImportStore(dashboard: dashboard, background: PhoneActivity(), bannerScheduler: ImportTestTimer().schedule),
                     work: PhoneWork(phone))
    }

    private static func bank(_ name: String, _ amount: String) -> ImportFile { Q.bank([(amount, "EUR")], name: name) }
    private static func open(_ name: String, _ amount: String) -> ImportFile {
        Q.table(["01.10.2025;Fiktiv Laden \(name);Eins;-\(amount)"], name: name)
    }
    private static let damaged = ImportFile(name: "damaged.zip", data: Data([0x50, 0x4B, 0x03, 0x04, 1, 2, 3]))

    // MARK: the first file

    @Test func theOthersWaitForTheFirstFilesAnswerAndFollowInOrder() async throws {
        let s = try await setup()
        await s.give([Self.open("a.csv", "1,00"), Self.bank("b.csv", "2,00"), Self.bank("c.csv", "3,00")])
        #expect(try await s.stored().isEmpty)
        #expect(s.imports.layoutQueue.count == 1 && s.imports.waitingCount == 2 && !s.imports.canRetry)
        #expect(s.imports.banner?.results.map(\.name) == ["a.csv"] && s.imports.banner?.success == true)
        // Neither another try nor another file overtakes it.
        await s.give([Self.bank("d.csv", "4,00")])
        #expect(try await s.stored().isEmpty)
        #expect(s.imports.waitingCount == 3 && s.work.count(.importFiles) == 1)

        try await s.imports.confirmCurrency()
        #expect(try await s.stored() == ["a.csv", "b.csv", "c.csv", "d.csv"])
        #expect(s.imports.banner?.results.map(\.name) == ["a.csv", "b.csv", "c.csv", "d.csv"])
        #expect(s.imports.layoutQueue.isEmpty && s.imports.waitingCount == 0 && s.imports.banner?.success == true)
    }

    @Test func cancelLeavesTheFirstFileOutAndTheOthersGoOn() async throws {
        let s = try await setup()
        await s.give([Self.open("a.csv", "1,00"), Self.bank("b.csv", "2,00"), Self.open("c.csv", "3,00")])
        s.imports.skipped(try #require(s.imports.layoutQueue.first))
        #expect(s.imports.isBusy, "the others go on by themselves")
        await s.imports.pendingImportsFinished()
        // The next one decides what the store adds up in, so the last one only asks for itself.
        #expect(try await s.stored() == ["b.csv"])
        #expect(s.imports.currencyRequest?.attempt.file.name == "c.csv")
        s.imports.skipped(try #require(s.imports.layoutQueue.first))
        #expect(!s.imports.isBusy && s.imports.waitingCount == 0)
        #expect(try await s.stored() == ["b.csv"])
    }

    @Test func anErrorInTheFirstFileHoldsNothingUp() async throws {
        let s = try await setup()
        await s.give([Self.damaged, Self.open("b.csv", "2,00"), Self.bank("c.csv", "3,00")])
        #expect(try await s.stored().isEmpty)
        #expect(s.imports.currencyRequest?.attempt.file.name == "b.csv")
        #expect(s.imports.canRetry && s.imports.waitingCount == 2)
        let request = try #require(s.imports.currencyRequest)
        s.imports.confirmed(.currency(request), choice: ImportChoice(rows: "EUR"))
        await s.imports.pendingImportsFinished()
        #expect(try await s.stored() == ["b.csv", "c.csv"])
        // The failed file still says why, and still waits for Retry.
        #expect(s.imports.banner?.results.map(\.name) == ["damaged.zip", "b.csv", "c.csv"])
        #expect(s.imports.canRetry && s.imports.waitingCount == 1 && s.imports.banner?.success == false)
    }

    @Test func aLayoutQuestionHoldsTheOthersToo() async throws {
        let s = try await setup()
        let unknown = try PhoneTest.fixture("unknown-fiktivbank.csv")
        await s.give([unknown, Self.bank("b.csv", "2,00")])
        let request = try #require(s.imports.layoutRequest)
        #expect(try await s.stored().isEmpty)
        s.imports.confirmed(.layout(request), choice: ImportChoice(rows: "EUR", layout: request.readings[0].layout))
        await s.imports.importAndWait()
        #expect(try await s.stored() == [unknown.name, "b.csv"])
    }

    // MARK: a store with a home

    @Test func otherFilesImportWhileOneWaits() async throws {
        let s = try await setup(decided: true)
        await s.give([Self.open("a.csv", "1,00"), Self.bank("b.csv", "2,00"), Self.open("c.csv", "3,00")])
        #expect(try await s.stored() == ["own.csv", "b.csv"])
        #expect(s.imports.layoutQueue.count == 2 && s.imports.waitingCount == 0)
        #expect(!s.imports.offersQuickSort, "the import isn't over while a file asks")
        try await s.imports.confirmCurrency()
        #expect(try await s.stored() == ["own.csv", "b.csv", "a.csv"] && !s.imports.offersQuickSort)
        try await s.imports.confirmCurrency("USD")
        #expect(try await s.stored() == ["own.csv", "b.csv", "a.csv", "c.csv"])
        #expect(s.imports.layoutQueue.isEmpty && s.imports.offersQuickSort)
        #expect(try await s.phone.ledger.payments().map(\.currency).sorted() == ["EUR", "EUR", "EUR", "USD"])
    }

    @Test func aFailedFileDoesNotBlockAConfirmedOne() async throws {
        let s = try await setup(decided: true)
        await s.give([Self.damaged, Self.open("b.csv", "2,00")])
        #expect(s.imports.canRetry && s.imports.waitingCount == 1)
        let request = try #require(s.imports.currencyRequest)
        s.imports.confirmed(.currency(request), choice: ImportChoice(rows: "EUR"))
        await s.imports.pendingImportsFinished()             // by itself, without Retry
        #expect(try await s.stored() == ["own.csv", "b.csv"])
        #expect(s.imports.canRetry && s.imports.waitingCount == 1)
        #expect(s.imports.banner?.message.hasSuffix(", 1 file failed") == true)
        // Retry takes the failed one.
        await s.imports.importAndWait()
        #expect(s.imports.banner?.results.map(\.name) == ["damaged.zip"] && s.imports.canRetry)
        s.imports.discard()
        #expect(!s.imports.canRetry && s.imports.waitingCount == 0)
    }

    @Test func aFileAnswersOnce() async throws {
        let s = try await setup(decided: true)
        await s.give([Self.open("a.csv", "1,00")])
        let question = try #require(s.imports.layoutQueue.first)
        s.imports.confirmed(question, choice: ImportChoice(rows: "SEK"))
        s.imports.confirmed(question, choice: ImportChoice(rows: "NOK"))
        s.imports.skipped(question)
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.payments().map(\.currency).sorted() == ["EUR", "SEK"])
    }

    /// The answer about the columns stays when the currency is asked next, and with it the account of the first reading.
    @Test func answersAddUp() async throws {
        let s = try await setup(decided: true)
        await s.give([Q.bank([("1,200", ""), ("13,00", "")])])
        let first = try #require(s.imports.currencyRequest)
        #expect(first.attempt.choice == ImportChoice(account: first.attempt.choice.account))
        #expect(first.attempt.choice.account?.id == "bank:volksbank:VR Bank")
        // Yen make the amounts unclear, so the columns are asked about; then it reads through.
        s.imports.confirmed(.currency(first), choice: ImportChoice(rows: "JPY"))
        await s.imports.importAndWait()
        let layout = try #require(s.imports.layoutRequest)
        s.imports.confirmed(.layout(layout), choice: ImportChoice(layout: layout.readings[0].layout))
        await s.imports.importAndWait()
        #expect(s.imports.layoutQueue.isEmpty)
        let stored = try await s.phone.ledger.payments().filter { $0.currency == "JPY" }
        #expect(stored.count == 2 && stored.allSatisfy { $0.account == "bank:volksbank:VR Bank" })
    }

    // MARK: Retry, interruptions, deletion

    @Test func anInterruptedImportKeepsTheAnswer() async throws {
        let s = try await setup()
        await s.give([Self.open("a.csv", "1,00"), Self.bank("b.csv", "2,00")])
        s.work.intercept[.importFiles] = { throw CancellationError() }
        try await s.imports.confirmCurrency("SEK")
        #expect(try await s.stored().isEmpty)
        #expect(s.imports.canRetry && s.imports.waitingCount == 2 && s.imports.layoutQueue.isEmpty)
        #expect(s.imports.banner?.files.count == 2)
        await s.imports.importAndWait()
        #expect(try await s.stored() == ["a.csv", "b.csv"])
        #expect(try await s.phone.ledger.payments().map(\.currency) == ["SEK", "EUR"])
        #expect(!s.imports.canRetry && s.imports.waitingCount == 0)
    }

    /// A file that was interrupted has no result of its own; it is still named beside what came in after it.
    @Test func anInterruptedFileIsNamedBesideTheNextResult() async throws {
        let s = try await setup(decided: true)
        await s.give([Self.open("a.csv", "1,00")])
        s.work.intercept[.importFiles] = { throw PhoneWork.Failure() }
        await s.give([Self.bank("b.csv", "2,00")])
        let request = try #require(s.imports.currencyRequest)
        s.imports.confirmed(.currency(request), choice: ImportChoice(rows: "EUR"))
        await s.imports.pendingImportsFinished()
        #expect(s.imports.banner?.files == ["b.csv: Fictional store failure", "a.csv: 1 new, 0 already there"])
        #expect(s.imports.banner?.success == false && s.imports.canRetry)
    }

    @Test func deletingTheDataDropsWhatWaits() async throws {
        let s = try await setup()
        await s.give([Self.damaged, Self.open("a.csv", "1,00"), Self.bank("b.csv", "2,00")])
        #expect(s.imports.layoutQueue.count == 1 && s.imports.waitingCount == 2)
        s.imports.storeDeletionStarted()
        // The deletion failed: everything is still there.
        #expect(s.imports.layoutQueue.count == 1 && s.imports.waitingCount == 2)
        s.imports.storeDeleted()
        #expect(s.imports.layoutQueue.isEmpty && s.imports.waitingCount == 0 && !s.imports.canRetry)
        await s.give([Self.bank("c.csv", "3,00")])
        #expect(try await s.stored() == ["c.csv"], "nothing holds the next file")
    }

    @Test func aFileBeingImportedIsThereAgainWhenTheDeletionFails() async throws {
        let s = try await setup(decided: true)
        let entered = TestSignal(), resume = TestSignal()
        await s.give([Self.open("a.csv", "1,00")])
        s.work.intercept[.importFiles] = { entered.send(); await resume.wait() }
        let request = try #require(s.imports.currencyRequest)
        s.imports.confirmed(.currency(request), choice: ImportChoice(rows: "SEK"))
        let task = Task { await s.imports.importAndWait() }
        await entered.wait()
        s.imports.storeDeletionStarted()
        resume.send()
        await task.value
        #expect(s.imports.waitingCount == 1 && s.imports.layoutQueue.isEmpty)
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.payments().map(\.currency).sorted() == ["EUR", "SEK"], "once, in the answered currency")
    }

    // MARK: the windows

    @Test func aFileThatAsksIsNamedAndDidNotFail() async throws {
        let s = try await setup(decided: true)
        let unknown = try PhoneTest.fixture("unknown-fiktivbank.csv")
        await s.give([Self.open("a.csv", "1,00"), unknown])
        #expect(s.imports.banner?.success == true && !s.imports.canRetry)
        #expect(s.imports.banner?.message.contains("failed") == false)
        #expect(s.imports.banner?.files.first == "a.csv: This file doesn’t say the currency of every payment.")
        #expect(s.imports.layoutRequest?.file.name == unknown.name, "each asks in its own window")
        #expect(s.phone.summary.payments == 1, "it is never answered by itself")
    }
}
