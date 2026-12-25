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
        let timer: ImportTestTimer

        func give(_ files: [ImportFile]) async {
            imports.debugImport(files)
            await imports.importAndWait()
        }

        /// The file that asks is in this currency. Nothing is retried.
        func answer(_ code: String = "EUR") async throws {
            await imports.confirm(try #require(imports.question), ImportChoice(rows: code))
            await imports.pendingImportsFinished()
        }

        /// The files on the card, in order.
        var shown: [String]? { imports.banner?.results.map(\.name) }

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
        let dashboard = DashboardStore(phone: phone, showsCurrency: false), timer = ImportTestTimer()
        return Setup(phone: phone, dashboard: dashboard,
                     imports: ImportStore(dashboard: dashboard, background: PhoneActivity(), bannerScheduler: timer.schedule),
                     work: PhoneWork(phone), timer: timer)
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
        #expect(s.imports.question != nil && s.imports.waitingCount == 2 && !s.imports.canRetry)
        #expect(s.imports.banner?.results.map(\.name) == ["a.csv"] && s.imports.banner?.success == true)
        // Neither another try nor another file overtakes it.
        await s.give([Self.bank("d.csv", "4,00")])
        #expect(try await s.stored().isEmpty)
        #expect(s.imports.waitingCount == 3 && s.work.count(.importFiles) == 1)

        try await s.imports.confirmCurrency()
        #expect(try await s.stored() == ["a.csv", "b.csv", "c.csv", "d.csv"])
        #expect(s.imports.banner?.results.map(\.name) == ["a.csv", "b.csv", "c.csv", "d.csv"])
        #expect(s.imports.question == nil && s.imports.waitingCount == 0 && s.imports.banner?.success == true)
    }

    @Test func cancelLeavesTheFirstFileOutAndTheOthersGoOn() async throws {
        let s = try await setup()
        await s.give([Self.open("a.csv", "1,00"), Self.bank("b.csv", "2,00"), Self.open("c.csv", "3,00")])
        s.imports.skipped(try #require(s.imports.question))
        #expect(s.imports.isBusy, "the others go on by themselves")
        await s.imports.pendingImportsFinished()
        // The next one decides what the store adds up in, so the last one only asks for itself.
        #expect(try await s.stored() == ["b.csv"])
        #expect(s.imports.currencyRequest?.attempt.file.name == "c.csv")
        s.imports.skipped(try #require(s.imports.question))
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
        await s.imports.confirm(.confirm(request), ImportChoice(rows: "EUR"))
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
        await s.imports.confirm(.layout(request), ImportChoice(rows: "EUR", layout: request.readings[0].layout))
        await s.imports.importAndWait()
        #expect(try await s.stored() == [unknown.name, "b.csv"])
    }

    // MARK: a store with a home

    @Test func everyFileWaitsBehindAQuestion() async throws {
        let s = try await setup(decided: true)
        await s.give([Self.bank("b.csv", "2,00"), Self.open("a.csv", "1,00"), Self.bank("d.csv", "4,00"), Self.open("c.csv", "3,00")])
        #expect(try await s.stored() == ["own.csv", "b.csv"])
        #expect(s.imports.question != nil && s.imports.waitingCount == 2)
        #expect(!s.imports.offersQuickSort, "the import isn't over while a file asks")
        try await s.imports.confirmCurrency()
        #expect(try await s.stored() == ["own.csv", "b.csv", "a.csv", "d.csv"] && !s.imports.offersQuickSort)
        #expect(s.imports.waitingCount == 0)
        try await s.imports.confirmCurrency("USD")
        #expect(try await s.stored() == ["own.csv", "b.csv", "a.csv", "d.csv", "c.csv"])
        #expect(s.imports.question == nil && s.imports.offersQuickSort)
        #expect(try await s.phone.ledger.payments().map(\.currency).sorted() == ["EUR", "EUR", "EUR", "EUR", "USD"])
    }

    @Test func aFailedFileDoesNotBlockAConfirmedOne() async throws {
        let s = try await setup(decided: true)
        await s.give([Self.damaged, Self.open("b.csv", "2,00")])
        #expect(s.imports.canRetry && s.imports.waitingCount == 1)
        let request = try #require(s.imports.currencyRequest)
        await s.imports.confirm(.confirm(request), ImportChoice(rows: "EUR"))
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
        let question = try #require(s.imports.question)
        await s.imports.confirm(question, ImportChoice(rows: "SEK"))
        await s.imports.confirm(question, ImportChoice(rows: "NOK"))
        s.imports.skipped(question)
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.payments().map(\.currency).sorted() == ["EUR", "SEK"])
    }

    /// The answer about the columns stays when the currency is asked next, and with it the account of the first reading.
    @Test func answersAddUp() async throws {
        let s = try await setup(decided: true)
        await s.give([Q.unclearInEuros])
        let first = try #require(s.imports.currencyRequest)
        #expect(first.attempt.choice == ImportChoice(account: first.attempt.choice.account))
        #expect(first.attempt.choice.account?.id == "bank:volksbank:VR Bank")
        // Euros make the amounts unclear, so the columns are asked about; then it reads through.
        await s.imports.confirm(.confirm(first), ImportChoice(rows: "EUR"))
        await s.imports.importAndWait()
        let layout = try #require(s.imports.layoutRequest)
        await s.imports.confirm(.layout(layout), ImportChoice(layout: layout.readings[0].layout))
        await s.imports.importAndWait()
        #expect(s.imports.question == nil)
        let stored = try await s.phone.ledger.payments().filter { $0.externalId != "own" }
        #expect(stored.map(\.currency).sorted() == ["EUR", "EUR", "KWD"] && stored.allSatisfy { $0.account == "bank:volksbank:VR Bank" })
    }

    // MARK: the card of several files

    private static let three = [bank("a.csv", "1,00"), open("b.csv", "2,00"), open("c.csv", "3,00")]
    private static let names = ["a.csv", "b.csv", "c.csv"]

    @Test func theCardCoversEveryFileOfTheImport() async throws {
        let s = try await setup(decided: true)
        await s.give(Self.three)
        #expect(s.shown == ["a.csv", "b.csv"])
        try await s.answer()
        #expect(s.shown == Self.names && s.imports.banner?.message.hasPrefix("2 new, ") == true, "one still asks")
        try await s.answer()
        #expect(s.shown == Self.names && s.imports.banner?.files == Self.names.map { "\($0): 1 new, 0 already there" })
        #expect(s.imports.banner?.message.hasPrefix("3 new, 0 already there, ") == true && s.imports.banner?.success == true)
        // The next import has a card of its own.
        await s.give([Self.bank("d.csv", "4,00")])
        #expect(s.shown == ["d.csv"])
    }

    /// Two are imported, whichever of the others is skipped; it stands there as not imported.
    @Test(arguments: ["b.csv", "c.csv"]) func aSkippedFileTakesNoResultAway(skipped: String) async throws {
        let s = try await setup(decided: true)
        await s.give(Self.three)
        while let name = s.imports.currencyRequest?.attempt.file.name {
            // Whoever thinks longer than the card shows finds it again.
            s.timer.advance(by: .seconds(5))
            #expect(s.imports.banner == nil)
            if name == skipped {
                s.imports.skipped(try #require(s.imports.question))
                await s.imports.pendingImportsFinished()
            } else { try await s.answer() }
            #expect(s.shown == Self.names)
        }
        #expect(try await s.stored() == ["own.csv"] + Self.names.filter { $0 != skipped })
        #expect(s.imports.banner?.message.hasPrefix("2 new, 0 already there, ") == true && s.imports.banner?.success == true)
        #expect(s.imports.banner?.files.contains("\(skipped): This file doesn’t say the currency of every payment.") == true)
    }

    /// Skipped files alone bring nothing: their card doesn't come back.
    @Test func aSkippedFileAloneHasNoCard() async throws {
        let s = try await setup(decided: true)
        await s.give([Self.open("a.csv", "1,00")])
        s.timer.advance(by: .seconds(5))
        s.imports.skipped(try #require(s.imports.question))
        #expect(s.imports.banner == nil && !s.imports.isBusy)
    }

    /// The store changes twice while the second file is saved, so it fails. Retry takes it together with the third one's answer.
    @Test func aFileRetriedInTheImportHasItsLastResult() async throws {
        let s = try await setup(decided: true), phone = s.phone
        await s.give(Self.three)
        var homes = [HomeCurrency.euro, T.dollars]
        phone.beforeStore = { [unowned phone] in
            guard let home = homes.popLast() else { return }
            _ = try await phone.setHomeCurrency(home)
        }
        try await s.answer()
        #expect(s.shown == Self.names && s.imports.banner?.results.map(\.failed) == [false, true, false])
        #expect(s.imports.canRetry && s.imports.banner?.success == false && s.imports.currencyRequest?.attempt.file.name == "c.csv")
        await s.imports.confirm(try #require(s.imports.question), ImportChoice(rows: "EUR"))
        await s.imports.importAndWait()
        // The second one's currency is kept with their columns, so the third one asks once more.
        #expect(s.shown == Self.names && s.imports.banner?.results.map(\.added) == [1, 1, 0] && !s.imports.canRetry)
        try await s.answer()
        #expect(s.imports.question == nil && s.shown == Self.names)
        #expect(s.imports.banner?.results.map(\.added) == [1, 1, 1] && s.imports.banner?.success == true)
        #expect(try await s.stored().sorted() == Self.names + ["own.csv"])
    }

    /// An import that breaks off is over: its card says what came of each file, and Retry is an import of its own.
    @Test func anImportThatBreaksOffNamesEveryFileOnce() async throws {
        let s = try await setup(decided: true), why = "Import interrupted. Retry when you return to Aresium."
        await s.give(Self.three)
        s.work.intercept[.importFiles] = { throw CancellationError() }
        try await s.answer()
        #expect(s.imports.banner?.message == why && s.imports.banner?.files == ["a.csv: 1 new, 0 already there", "b.csv: \(why)", "c.csv: \(why)"])
        await s.imports.importAndWait()
        try await s.answer()
        #expect(s.shown == ["b.csv", "c.csv"] && s.imports.banner?.message.hasPrefix("2 new, ") == true)
    }

    /// A category chosen before the last answer sorts payments of the first file: the card counts them as sorted.
    @Test func whatIsSortedMeanwhileIsCounted() async throws {
        let s = try await setup(decided: true)
        await s.give([ImportThenCategoriesTests.bankFile, Self.open("b.csv", "2,00")])
        let before = try #require(s.imports.banner?.results.first)
        try await s.phone.choose("rent")
        try await s.answer()
        let after = try #require(s.imports.banner?.results.first)
        #expect(after.name == before.name && after.sorted == before.sorted + 1 && after.waiting == before.waiting - 1)
    }

    // MARK: Retry, interruptions, deletion

    @Test func anInterruptedImportKeepsTheAnswer() async throws {
        let s = try await setup()
        await s.give([Self.open("a.csv", "1,00"), Self.bank("b.csv", "2,00")])
        s.work.intercept[.importFiles] = { throw CancellationError() }
        try await s.imports.confirmCurrency("SEK")
        #expect(try await s.stored().isEmpty)
        #expect(s.imports.canRetry && s.imports.waitingCount == 2 && s.imports.question == nil)
        #expect(s.imports.banner?.files.count == 2)
        await s.imports.importAndWait()
        #expect(try await s.stored() == ["a.csv", "b.csv"])
        #expect(try await s.phone.ledger.payments().map(\.currency) == ["SEK", "EUR"])
        #expect(!s.imports.canRetry && s.imports.waitingCount == 0)
    }

    /// A file that was interrupted has no result of its own; it is still named beside what came in after it.
    @Test func anInterruptedFileIsNamedBesideTheNextResult() async throws {
        let s = try await setup(decided: true)
        s.work.intercept[.importFiles] = { throw PhoneWork.Failure() }
        await s.give([Self.bank("a.csv", "1,00")])
        s.imports.debugImport([Self.bank("b.csv", "2,00")])
        await s.imports.pendingImportsFinished()
        #expect(s.imports.banner?.files == ["a.csv: Fictional store failure", "b.csv: 1 new, 0 already there"])
        #expect(s.imports.banner?.success == false && s.imports.canRetry)
    }

    @Test func deletingTheDataDropsWhatWaits() async throws {
        let s = try await setup()
        await s.give([Self.damaged, Self.open("a.csv", "1,00"), Self.bank("b.csv", "2,00")])
        #expect(s.imports.question != nil && s.imports.waitingCount == 2)
        s.imports.storeDeletionStarted()
        // The deletion failed: everything is still there.
        #expect(s.imports.question != nil && s.imports.waitingCount == 2)
        s.imports.storeDeleted()
        #expect(s.imports.question == nil && s.imports.waitingCount == 0 && !s.imports.canRetry)
        await s.give([Self.bank("c.csv", "3,00")])
        #expect(try await s.stored() == ["c.csv"], "nothing holds the next file")
    }

    @Test func aFileBeingImportedIsThereAgainWhenTheDeletionFails() async throws {
        let s = try await setup(decided: true)
        let entered = TestSignal(), resume = TestSignal()
        await s.give([Self.open("a.csv", "1,00")])
        s.work.intercept[.importFiles] = { entered.send(); await resume.wait() }
        let request = try #require(s.imports.currencyRequest)
        await s.imports.confirm(.confirm(request), ImportChoice(rows: "SEK"))
        let task = Task { await s.imports.importAndWait() }
        await entered.wait()
        s.imports.storeDeletionStarted()
        resume.send()
        await task.value
        #expect(s.imports.waitingCount == 1 && s.imports.question == nil)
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
        #expect(s.phone.summary.payments == 1, "it is never answered by itself")
        try await s.imports.confirmCurrency()
        #expect(s.imports.layoutRequest?.file.name == unknown.name, "each asks in its own window")
    }
}
