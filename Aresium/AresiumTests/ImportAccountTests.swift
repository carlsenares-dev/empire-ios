import Foundation
import Testing
@testable import Aresium

/// Which account a bank's file without an account number goes to: what its window proposes, what the person picks, and that
/// no payment ever changes its account. Every file is made up and read by the real engine.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportAccountTests {
    private typealias T = HomeTest
    private typealias Q = ImportQuestionTests
    private typealias F = UkUsFiles

    private struct Desk {
        let phone: PhoneBackend
        let imports: ImportStore

        func give(_ files: [ImportFile]) async {
            imports.debugImport(files)
            await imports.importAndWait()
        }

        /// The window of the file that asks, once it shows what a Yes does.
        func window() async throws -> FileCheckModel {
            let window = imports.window(for: try #require(imports.question), phone: phone)
            await window.settled()
            return window
        }

        /// The person picks the account, and says Yes.
        func take(_ file: ImportFile, to pick: AccountPick? = nil) async throws -> PhoneImportResult {
            await give([file])
            let window = try await window()
            if let pick { window.changeAccount(to: pick) }
            #expect(await window.confirms(), "\(file.name)")
            await imports.importAndWait()
            return try #require(imports.banner?.results.first)
        }

        func accounts() async throws -> [String] { try await phone.ledger.accounts().map(\.id) }
    }

    /// `home`: what the store adds up in already; nil: nothing has decided it.
    private func desk(home: HomeCurrency? = T.pounds, layouts: [CsvLayout] = []) async throws -> Desk {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        if let home { _ = try await phone.setHomeCurrency(home) }
        for layout in layouts { try await phone.saveLayout(layout) }
        return Desk(phone: phone, imports: ImportStore(dashboard: DashboardStore(phone: phone, showsCurrency: false),
                                                       background: PhoneActivity(), bannerScheduler: ImportTestTimer().schedule))
    }

    private static func table(_ rows: [String], name: String = "table.csv") -> ImportFile {
        Q.table(rows, header: Q.labelled.header.joined(separator: ";"), name: name)
    }

    // MARK: a new account

    /// The id made for the answer goes through the save, an interruption and Retry, and the next file finds the account.
    @Test func aNewAccountKeepsItsIdAndTakesTheNextFile() async throws {
        try await T.open("GB") {
            let desk = try await desk(home: nil), work = PhoneWork(desk.phone)
            await desk.give([try F.file("monzo.csv")])
            let window = try await desk.window()
            #expect(window.account?.question.choices.isEmpty == true)
            let proposed = try #require(window.account?.question.newName)
            #expect(window.account?.question.chosen == .new(proposed))
            #expect(window.account?.text(language: .english) == "Account: \(proposed) · 25 new, 0 already there")
            window.changeAccount(to: .new(" Monzo "))
            await window.settled()
            #expect(window.account?.text(language: .german) == "Konto: Monzo · 25 neu, 0 schon da")
            #expect(try await desk.accounts().isEmpty, "only the import makes it")

            work.intercept[.importFiles] = { throw CancellationError() }
            #expect(await window.yes())
            await desk.imports.importAndWait()
            #expect(desk.imports.canRetry)
            #expect(try await desk.accounts().isEmpty)
            await desk.imports.importAndWait()
            #expect(desk.imports.question == nil && !desk.imports.canRetry)
            let accounts = try await desk.phone.ledger.accounts(), record = try #require(try await desk.phone.ledger.importRecords().first)
            #expect(accounts.map(\.id) == [try #require(record.fileAccount)] && accounts.first?.name == "Monzo")
            let ids = Set(try await desk.phone.ledger.payments().map(\.id))
            #expect(ids.count == 25)

            await desk.give([try F.file("monzo.2.csv")])
            let next = try await desk.window()
            #expect(next.account?.question.chosen == .stored(accounts[0].id) && next.account?.question.name == "Monzo")
            let content = try #require(next.question?.content)
            #expect(content.newCount > 0 && content.alreadyCount > 0 && content.outcomes.count == 14)
            #expect(await next.yes())
            await desk.imports.importAndWait()
            #expect(try await desk.accounts() == accounts.map(\.id))
            let payments = try await desk.phone.ledger.payments()
            #expect(payments.count == 25 + content.newCount && ids.isSubset(of: Set(payments.map(\.id))))
            #expect(Set(payments.map(\.account)) == [accounts[0].id])
        }
    }

    @Test func aTakenNameIsRefused() async throws {
        let desk = try await desk(layouts: [Q.labelled])
        _ = try await desk.take(Self.table(["01.10.2025;Fiktiv Laden;Eins;-12,00;GBP"]), to: .new("Everyday"))
        await desk.give([Self.table(["09.10.2025;Fiktiv Laden;Neun;-9,00;GBP"])])
        let window = try await desk.window(), first = try await desk.accounts()
        for (name, english) in [("everyday ", "There is already an account with this name."), ("  ", "Type a name for the account.")] {
            window.changeAccount(to: .new(name))
            await window.settled()
            #expect(window.account?.problem(language: .english) == english && !window.canConfirm)
        }
        window.changeAccount(to: .new(try #require(window.account?.question.newName)))
        #expect(await window.confirms())
        await desk.imports.importAndWait()
        // The first one has the kind as its id, the second an id of its own.
        #expect(try await desk.accounts().count == 2 && first.allSatisfy { $0.hasPrefix("layout:") })
        #expect(try await desk.accounts().contains { $0.hasPrefix("acct:") })
    }

    // MARK: which one is proposed

    /// Two accounts at one bank: the same table and the same monthly fee. Each keeps its own, and none is proposed any more.
    @Test func twoAccountsKeepAnIdenticalFee() async throws {
        let desk = try await desk(layouts: [Q.labelled])
        let fee = "01.10.2025;Fiktiv Bank;Fee;-5,00;GBP"
        #expect(try await desk.take(Self.table([fee], name: "one.csv"), to: .new("One")).added == 1)
        let second = try await desk.take(Self.table([fee, "02.10.2025;Fiktiv Laden;Zwei;-2,00;GBP"], name: "two.csv"), to: .new("Two"))
        #expect(second.added == 2 && second.already == 0)
        let fees = try await desk.phone.ledger.payments().filter { $0.amountValue == -5 }
        #expect(Set(fees.map(\.account)).count == 2)

        await desk.give([Self.table(["20.10.2025;Fiktiv Laden;Drei;-3,00;GBP"], name: "three.csv")])
        let window = try await desk.window()
        #expect(window.account?.question.chosen == nil && window.account?.text(language: .english) == "Which account is this file from?")
        #expect(window.account?.question.choices.map(\.name) == ["Two", "One"], "the one booked last first")
        #expect(window.account?.question.choices.map(\.lastDay) == ["2025-10-02", "2025-10-01"])
        #expect(!window.canConfirm)
        #expect(await window.yes() == false)
        let two = try #require(second.accountID)
        window.changeAccount(to: .stored(two))
        #expect(await window.confirms())
        await desk.imports.importAndWait()
        #expect(try await desk.phone.ledger.payments().first { $0.amountValue == -3 }?.account == two)
    }

    /// Its days are all inside what the account has, and none of its payments is there: it may be another account's.
    @Test func anAccountWithNoneOfTheFilesPaymentsIsNotProposed() async throws {
        let desk = try await desk(layouts: [Q.labelled])
        _ = try await desk.take(Self.table(["01.10.2025;Fiktiv Laden;Eins;-1,00;GBP", "30.10.2025;Fiktiv Laden;Zwei;-2,00;GBP"]), to: .new("One"))
        for (days, isProposed) in [(["10", "12"], false), (["10", "30"], true), (["01"], true)] {
            await desk.give([Self.table(days.map { "\($0).10.2025;Fiktiv Kiosk;Neu;-7,00;GBP" })])
            let window = try await desk.window()
            #expect((window.account?.question.chosen != nil) == isProposed, "\(days)")
            window.cancel()
            await desk.imports.importAndWait()
        }
        // One of them known is enough.
        _ = try await desk.take(Self.table(["11.10.2025;Fiktiv Kiosk;Elf;-7,00;GBP"]), to: .stored(try await desk.accounts()[0]))
        await desk.give([Self.table(["11.10.2025;Fiktiv Kiosk;Elf;-7,00;GBP", "12.10.2025;Fiktiv Kiosk;Neu;-7,00;GBP"])])
        #expect(try await desk.window().account?.question.chosen == .stored(try await desk.accounts()[0]))
    }

    /// An account whose tables nobody kept: neither it nor a new account is proposed.
    @Test func anAccountWithUnknownTablesLeavesTheChoice() async throws {
        let desk = try await desk(layouts: [Q.labelled])
        _ = try await desk.phone.ledger.add(T.file([T.row("own", "GBP")]), account: T.account, fileName: "own.csv")
        await desk.give([Self.table(["10.10.2025;Fiktiv Kiosk;Neu;-7,00;GBP"])])
        let window = try await desk.window()
        #expect(window.account?.question.chosen == nil && window.account?.question.choices.map(\.id) == [T.account.id])
    }

    /// An import from before its tables were kept: its payments' original rows tell.
    @Test func anOlderImportIsKnownByItsRows() async throws {
        try await T.open("GB") {
            let desk = try await desk()
            var read = try await F.read(F.file("monzo.csv"), with: desk.phone.engine)
            read.tables = nil
            _ = try await desk.phone.ledger.add(read, account: LedgerAccount(id: "bank:old", name: "Old"), fileName: "monzo.csv")
            #expect(try await desk.phone.ledger.importRecords().first?.tables == nil)
            await desk.give([try F.file("monzo.2.csv")])
            let window = try await desk.window()
            #expect(window.account?.question.chosen == .stored("bank:old"))
            window.cancel()
            await desk.imports.importAndWait()
            // Another bank's file isn't its, and beside a stored account a new one isn't proposed.
            await desk.give([try F.file("lloyds.csv")])
            let other = try await desk.window()
            #expect(other.account?.question.chosen == nil && !other.canConfirm)
        }
    }

    /// The bank's statement with its number first, then a table of the same account without it: that is asked before the account.
    @Test func anAccountThatHasMostOfThePaymentsIsNamed() async throws {
        let desk = try await desk(layouts: [Q.labelled])
        let statement = Q.camt([("A", "GBP"), ("B", "GBP"), ("C", "GBP")])
        await desk.give([statement])
        #expect(desk.imports.question == nil, "it shows its account number")
        await desk.give([Self.table(["A", "B", "C"].map { "02.10.2025;;Einkauf \($0);-5,00;GBP" })])
        let window = try await desk.window()
        #expect(window.overlap?.account == "iban:DE79000000000000000002" && window.account == nil && !window.canConfirm)
    }

    // MARK: stores in euros

    /// Under pounds an account was picked for another bank's file. Under euros the table still goes where it went, without a word.
    @Test func aEuroStoreAsksNothingBesideAPickedAccount() async throws {
        let desk = try await desk(home: .euro, layouts: [Q.labelled])
        await desk.give([Self.table(["01.10.2025;Fiktiv Laden;Eins;-12,00;EUR"])])
        #expect(desk.imports.question == nil)
        let first = try await desk.accounts()
        #expect(first.count == 1 && first[0].hasPrefix("layout:"))

        _ = try await desk.phone.setHomeCurrency(T.pounds)
        _ = try await desk.take(Q.bank([("2,00", "GBP")], name: "other.csv"), to: .new("Other"))
        _ = try await desk.phone.setHomeCurrency(.euro)
        await desk.give([Self.table(["01.10.2025;Fiktiv Laden;Eins;-12,00;EUR", "05.10.2025;Fiktiv Laden;Zwei;-2,00;EUR"])])
        #expect(desk.imports.question == nil)
        let result = try #require(desk.imports.banner?.results.first)
        #expect(result.added == 1 && result.already == 1 && result.accountID == first[0])
    }

    /// A store kept in euros so far takes a file again under pounds, also with its headings spelled another way: nothing
    /// is added, and every payment keeps its id and its account.
    @Test(arguments: [false, true]) func anOldEuroStoreAddsNothingTwice(otherSpelling: Bool) async throws {
        let desk = try await desk(home: .euro)
        let rows = ["01.10.2025;Fiktiv Laden;Eins;-12,00", "02.10.2025;Fiktiv Kiosk;Zwei;-3,50"]
        await desk.give([Q.table(rows)])
        #expect(await (try await desk.window()).confirms())
        await desk.imports.importAndWait()
        let before = try await desk.phone.ledger.payments()
        #expect(before.count == 2)
        let header = otherSpelling ? "DATUM;Name;Zweck ;Betrag" : "Datum;Name;Zweck;Betrag"
        for home in [T.pounds, .euro] {
            _ = try await desk.phone.setHomeCurrency(home)
            await desk.give([Q.table(rows, header: header)])
            let window = try await desk.window()
            window.changeRows(to: "EUR")
            #expect(await window.confirms())
            await desk.imports.importAndWait()
            #expect(desk.imports.banner?.results.first?.added == 0 && desk.imports.banner?.results.first?.already == 2, "\(home.code)")
            #expect(try await desk.phone.ledger.payments().map { [$0.id, $0.account] } == before.map { [$0.id, $0.account] })
        }
        #expect(try await desk.accounts().count == 1)
    }

    /// Without a saved layout the headings make the account's id: another spelling of them finds the same account.
    @Test func anotherSpellingOfTheHeadingsIsTheSameAccount() async throws {
        let phone = try await PhoneTest.backend()
        _ = try await phone.setHomeCurrency(.euro)
        func attempt(_ header: String) async throws -> ImportAttempt {
            var layout = Q.german
            layout.header = header.components(separatedBy: ";")
            let file = Q.table(["01.10.2025;Fiktiv Laden;Eins;-12,00", "02.10.2025;Fiktiv Kiosk;Zwei;-3,50"], header: header)
            return try await phone.confirming(ImportAttempt(file: file, choice: ImportChoice(rows: "EUR", layout: layout)))
        }
        let first = try #require(try await phone.importFiles(attempts: [attempt("Datum;Name;Zweck;Betrag")]).first)
        let second = try #require(try await phone.importFiles(attempts: [attempt("DATUM;Name;Zweck ;Betrag")]).first)
        #expect(first.added == 2 && second.added == 0 && second.already == 2 && second.accountID == first.accountID)
    }

    /// The tour and the samples have nobody to ask: their files go where the window would propose, all to one account.
    @Test(arguments: ["GBP", "EUR"]) func madeUpFilesNeedNoAnswer(code: String) async throws {
        let desk = try await desk(home: HomeCurrency(code))
        let results = try await desk.phone.importMadeUp([
            Q.bank([("1,00", code)], name: "one.csv"), Q.camt([("A", code)]), Q.bank([("7,00", code)], name: "two.csv"),
        ])
        #expect(results.map(\.name) == ["one.csv", "camt.xml", "two.csv"] && results.allSatisfy { !$0.asks && $0.added == 1 })
        #expect(results[0].accountID == results[2].accountID && results[0].accountID != results[1].accountID)
        #expect(try await desk.accounts().count == 2)
    }

    /// A made-up file inside the days the account already has is proposed nowhere: it goes to the same account, too.
    @Test func aMadeUpFileWithoutAProposalGoesToTheSameAccount() async throws {
        let desk = try await desk(layouts: [Q.labelled])
        let results = try await desk.phone.importMadeUp([
            Self.table(["01.10.2025;Fiktiv Laden;Eins;-1,00;GBP", "10.10.2025;Fiktiv Laden;Zwei;-2,00;GBP"]),
            Self.table(["05.10.2025;Fiktiv Laden;Drei;-3,00;GBP"]),
        ])
        #expect(results.map(\.added) == [2, 1] && results.allSatisfy { !$0.asks })
        #expect(try await desk.accounts().count == 1)
    }

    // MARK: answers

    /// The picked account is gone before the Yes: nothing is written, and the window proposes afresh.
    @Test func aPickedAccountThatIsDeletedIsAskedAboutAgain() async throws {
        let desk = try await desk(layouts: [Q.labelled])
        _ = try await desk.take(Self.table(["01.10.2025;Fiktiv Laden;Eins;-1,00;GBP"]), to: .new("One"))
        _ = try await desk.take(Self.table(["01.10.2025;Fiktiv Laden;Eins;-1,00;GBP", "02.10.2025;Fiktiv Laden;Zwei;-1,00;GBP"]), to: .new("Two"))
        await desk.give([Self.table(["20.10.2025;Fiktiv Laden;Drei;-3,00;GBP"])])
        let window = try await desk.window()
        let two = try #require(try await desk.phone.ledger.accounts().first { $0.name == "Two" }).id
        window.changeAccount(to: .stored(two))
        await window.settled()
        #expect(window.canConfirm)

        let record = try #require(try await desk.phone.ledger.importRecords().first { $0.account == two }).id
        try await desk.phone.deleteImport(record, plan: try await desk.phone.deletionPlan(record))
        #expect(try await desk.accounts().count == 1)
        let before = try await desk.phone.export()
        #expect(await window.yes())
        await desk.imports.importAndWait()
        #expect(try await desk.phone.export() == before)
        let again = try await desk.window()
        #expect(again.whatChanged == "This file’s payments would go to another account now. Please check it again.")
        #expect(again.account?.question.name == "One")
        #expect(await again.confirms())
        await desk.imports.importAndWait()
        #expect(try await desk.phone.ledger.payments().allSatisfy { $0.account != two })
    }

    /// A confirmed file is interrupted, and meanwhile its payments go into another account. Its own account and rows are as shown, but
    /// now another one has the payments: nothing is written, and the window asks about them. The account named by hand stays picked.
    @Test func paymentsThatWentElsewhereMeanwhileAreShown() async throws {
        let desk = try await desk(), work = PhoneWork(desk.phone), file = Q.bank([("2,00", "GBP"), ("3,00", "GBP"), ("4,00", "GBP")])
        await desk.give([file])
        let window = try await desk.window()
        window.changeAccount(to: .new("First"))
        await window.settled()
        #expect(window.overlap == nil)
        work.intercept[.importFiles] = { throw CancellationError() }
        #expect(await window.yes())
        await desk.imports.importAndWait()
        #expect(desk.imports.canRetry)
        let other = try await desk.phone.confirming(ImportAttempt(file: file, choice: ImportChoice(goesTo: .new("Second"))))
        let second = try #require(try await desk.phone.importFiles(attempts: [other]).first)
        #expect(second.added == 3)

        let before = try await desk.phone.export()
        await desk.imports.importAndWait()
        #expect(try await desk.phone.export() == before)
        let again = try await desk.window()
        #expect(again.whatChanged == "Your stored payments have changed. Please check this file again.")
        #expect(again.overlap?.account == second.accountID && again.overlap?.rows.count == 3 && !again.canConfirm)
        #expect(await again.says(.other) == false)
        #expect(again.account?.question.chosen == .new("First") && again.canConfirm, "the person can still say that it is another account's")
        #expect(await again.confirms())
        await desk.imports.importAndWait()
        #expect(desk.imports.banner?.results.first?.added == 3 && desk.imports.question == nil)
    }

    /// The same with the account that was only proposed: a new one is no longer what the window proposes, so it isn't chosen.
    @Test func aProposedAccountIsProposedAfresh() async throws {
        let desk = try await desk(), work = PhoneWork(desk.phone), file = Q.bank([("2,00", "GBP"), ("3,00", "GBP")])
        for isInterrupted in [true, false] {
            await desk.give([file])
            let window = try await desk.window(), name = try #require(window.account?.question.newName)
            #expect(window.account?.question.chosen == .new(name))
            work.intercept[.importFiles] = { throw CancellationError() }
            #expect(await window.yes())
            await desk.imports.importAndWait()
            #expect(desk.imports.canRetry)
            guard isInterrupted else { break }
            let other = try await desk.phone.confirming(ImportAttempt(file: file, choice: ImportChoice(goesTo: .new("Second"))))
            let second = try #require(try await desk.phone.importFiles(attempts: [other]).first)
            let before = try await desk.phone.export()
            await desk.imports.importAndWait()
            #expect(try await desk.phone.export() == before)
            let again = try await desk.window()
            #expect(again.account?.question.chosen == .stored(try #require(second.accountID)) && again.question?.content?.newCount == 0)
            again.cancel()
            await desk.imports.importAndWait()
            try await desk.phone.deleteImport(try #require(second.attemptID), plan: try await desk.phone.deletionPlan(try #require(second.attemptID)))
        }
        // Nothing changed meanwhile: Retry saves what was confirmed, without a second window.
        await desk.imports.importAndWait()
        #expect(desk.imports.question == nil && desk.imports.banner?.results.first?.added == 2)
        #expect(try await desk.accounts().allSatisfy { $0.hasPrefix("bank:") })
    }

    /// An account number in the file decides over an earlier answer: there is nothing to ask.
    @Test func theFilesOwnNumberWinsOverAPick() async throws {
        let desk = try await desk(layouts: [Q.labelled])
        let picked = try await desk.take(Self.table(["01.10.2025;Fiktiv Laden;Eins;-1,00;GBP"]), to: .new("One"))
        let attempt = ImportAttempt(file: Q.camt([("A", "GBP")]), choice: ImportChoice(goesTo: .stored(try #require(picked.accountID))))
        let saved = try #require(try await desk.phone.importFiles(attempts: [attempt]).first)
        #expect(saved.accountID == "iban:DE79000000000000000002" && saved.added == 1)
    }

    /// PayPal has its own account: nothing about it is asked, and a bank's file is never offered it.
    @Test func paypalKeepsItsAccount() async throws {
        let desk = try await desk(home: T.pounds)
        await desk.give([try F.file("paypal-gb.csv")])
        #expect(desk.imports.question == nil)
        #expect(try await desk.accounts() == ["paypal"])
        await desk.give([try F.file("lloyds.csv")])
        #expect(try await desk.window().account?.question.choices.isEmpty == true)
    }
}
