import Foundation
import Testing
@testable import Aresium

/// How long an answer about PayPal purchases paid by card holds while accounts come and go: through real imports,
/// deletions and files left out, with made-up files and the real engine.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct CardPurchaseAccountsTests {
    /// A store with one account that has card bills, and PayPal's file.
    private struct Desk {
        let phone: PhoneBackend
        let dashboard: DashboardStore
        /// The account with the card bills, and its import.
        let account: String
        let bills: UUID

        init(defaults: UserDefaults = PhoneTest.defaults()) async throws {
            phone = try await PhoneTest.backend(chosen: ["groceries", "cash"], defaults: defaults)
            _ = try await phone.setHomeCurrency(.euro)
            dashboard = DashboardStore(phone: phone, showsCurrency: false)
            let today = try #require(ReceiptDay.date(phone.today()))
            let results = try await phone.importFiles([PaypalCardSample.account(now: today), PaypalCardSample.paypal(now: today)])
            account = try #require(results.first?.accountID)
            bills = try #require(results.first?.attemptID)
            await dashboard.reload()
        }

        /// Imports a file, which has to be stored without a question, and shows the new numbers.
        @discardableResult
        func give(_ file: ImportFile) async throws -> (account: String, id: UUID) {
            let result = try #require(try await phone.importFiles([file]).first)
            await dashboard.reloadAfterTransactionChange()
            return (try #require(result.accountID), try #require(result.attemptID))
        }

        func delete(_ id: UUID) async throws {
            try await phone.deleteImport(id, plan: try await phone.deletionPlan(id))
            await dashboard.reloadAfterTransactionChange()
        }

        func leaveOut(_ id: UUID, _ leftOut: Bool) async throws {
            try await phone.setImportLeftOut(id, to: leftOut)
            await dashboard.reloadAfterTransactionChange()
        }

        func answer(_ choice: PaypalCardQuestion.Choice) async throws {
            try await dashboard.answerPaypalCard(choice, matching: dashboard.currentLedgerRevision)
        }

        /// The answer as it is kept, as Settings shows it, and as it reached the counting are the same one.
        func holds(_ id: String) -> Bool {
            phone.cardPurchaseAnswer?.accountID == id && dashboard.paypalCardSetting?.answer?.accountID == id
                && dashboard.paypalCardQuestion == nil && takenOff == 25_519
        }

        var asksAgain: Bool { phone.cardPurchaseAnswer == nil && dashboard.paypalCardQuestion != nil && takenOff == 0 }

        /// What came off card bills, in cents.
        var takenOff: Int {
            (dashboard.dashboard?.transactions ?? []).flatMap { $0.cardPurchases ?? [] }.reduce(0) { $0 + $1.cents }
        }
    }

    /// Without an account number in the file, two accounts of one bank get the same id, one after the other.
    private func numberless(_ day: String, _ shop: String, name: String) -> ImportFile {
        PhoneTest.vrBank([(day, shop, "Made-up purchase", -1_200)], name: name)
    }

    @Test func aNewAccountWithADeletedOnesIDIsAskedAbout() async throws {
        let desk = try await Desk()
        #expect(desk.asksAgain)
        let old = try await desk.give(numberless("02.09.2025", "Alder Books", name: "old.csv"))
        try await desk.answer(.account(desk.account))
        #expect(desk.holds(desk.account))
        try await desk.delete(old.id)
        #expect(desk.holds(desk.account), "another account's deletion changes nothing about it")
        let new = try await desk.give(numberless("03.10.2025", "Cedar Tools", name: "new.csv"))
        #expect(new.account == old.account)
        #expect(desk.asksAgain)
    }

    @Test func anAccountThatWasLeftOutIsAskedAboutOnceItCounts() async throws {
        let desk = try await Desk()
        let other = try await desk.give(numberless("02.09.2025", "Alder Books", name: "other.csv"))
        try await desk.leaveOut(other.id, true)
        try await desk.answer(.account(desk.account))
        #expect(desk.holds(desk.account), "a left-out account doesn't stand against the answer")
        try await desk.leaveOut(other.id, false)
        #expect(desk.asksAgain)
    }

    @Test func leavingOutAndTakingBackInKeepsTheAnswer() async throws {
        let desk = try await Desk()
        let other = try await desk.give(numberless("02.09.2025", "Alder Books", name: "other.csv"))
        try await desk.answer(.account(desk.account))
        for id in [other.id, desk.bills] {
            try await desk.leaveOut(id, true)
            #expect(desk.phone.cardPurchaseAnswer?.accountID == desk.account)
            #expect(desk.dashboard.paypalCardSetting?.answer?.accountID == desk.account)
            try await desk.leaveOut(id, false)
            #expect(desk.holds(desk.account))
        }
    }

    @Test func aNewBankAccountWithdrawsTheAnswerButAPaypalFileDoesNot() async throws {
        let desk = try await Desk()
        try await desk.answer(.account(desk.account))
        let more = ["Datum,Name,Typ,Status,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Zugehöriger Transaktionscode",
                    "20.10.2025,Kiosk Fernblick,Allgemeine Zahlung,Abgeschlossen,EUR,\"-3,20\",\"-3,20\",MADEUP-LATER-BUY,Soll,"]
        try await desk.give(ImportFile(name: "PayPal later.csv", data: Data((more.joined(separator: "\n") + "\n").utf8)))
        #expect(desk.holds(desk.account))
        try await desk.give(numberless("02.09.2025", "Alder Books", name: "other.csv"))
        #expect(desk.asksAgain)
    }

    @Test func theAnswerGoesWithTheLastImportOfItsAccount() async throws {
        let desk = try await Desk()
        try await desk.answer(.account(desk.account))
        try await desk.delete(desk.bills)
        #expect(desk.phone.cardPurchaseAnswer == nil)
        let today = try #require(ReceiptDay.date(desk.phone.today()))
        #expect(try await desk.give(PaypalCardSample.account(now: today)).account == desk.account)
        #expect(desk.asksAgain, "the same account again is a new question")
    }

    @Test func noStaysThroughAllOfIt() async throws {
        let desk = try await Desk()
        try await desk.answer(.no)
        let other = try await desk.give(numberless("02.09.2025", "Alder Books", name: "other.csv"))
        try await desk.leaveOut(other.id, true)
        try await desk.leaveOut(other.id, false)
        try await desk.delete(other.id)
        try await desk.delete(desk.bills)
        let today = try #require(ReceiptDay.date(desk.phone.today()))
        try await desk.give(PaypalCardSample.account(now: today))
        #expect(desk.phone.cardPurchaseAnswer == .no && desk.dashboard.paypalCardSetting?.answer == .no)
        #expect(desk.dashboard.paypalCardQuestion == nil && desk.takenOff == 0)
    }

    /// The app can end after a deletion was stored and before the answer was: opening the store catches up.
    @Test func openingTheStoreForgetsAnAccountThatIsGone() async throws {
        let defaults = PhoneTest.defaults(), desk = try await Desk(defaults: defaults)
        let old = try await desk.give(numberless("02.09.2025", "Alder Books", name: "old.csv"))
        try await desk.answer(.account(desk.account))
        _ = try await desk.phone.ledger.deleteImport(old.id, plan: try await desk.phone.deletionPlan(old.id))
        #expect(CardPurchaseAnswer.read(from: defaults) == .account(id: desk.account, knownAccounts: [desk.account, old.account]))

        let phone = try await reopened(desk, defaults: defaults)
        #expect(phone.cardPurchaseAnswer == .account(id: desk.account, knownAccounts: [desk.account]))
        #expect(CardPurchaseAnswer.read(from: defaults) == phone.cardPurchaseAnswer)
        let new = try await phone.importFiles([numberless("03.10.2025", "Cedar Tools", name: "new.csv")])
        #expect(new.first?.accountID == old.account && phone.cardPurchaseAnswer == nil)
        #expect(PaypalCardQuestion(dashboard: try await phone.dashboard(), answer: phone.cardPurchaseAnswer) != nil)
    }

    @Test(arguments: [true, false]) func openingTheStoreKeepsAnAnswerThatHolds(yes: Bool) async throws {
        let defaults = PhoneTest.defaults(), desk = try await Desk(defaults: defaults)
        try await desk.give(numberless("02.09.2025", "Alder Books", name: "other.csv"))
        try await desk.answer(yes ? .account(desk.account) : .no)
        let answer = try #require(desk.phone.cardPurchaseAnswer)
        let phone = try await reopened(desk, defaults: defaults)
        #expect(phone.cardPurchaseAnswer == answer && CardPurchaseAnswer.read(from: defaults) == answer)
    }

    private func reopened(_ desk: Desk, defaults: UserDefaults) async throws -> PhoneBackend {
        let phone = PhoneBackend(ledger: desk.phone.ledger, engine: try PhoneTest.engine(), defaults: defaults)
        phone.today = desk.phone.today
        try await phone.load()
        return phone
    }

    /// The person may close the app in the middle of an import: the file is stored, the rest waits.
    @Test func anInterruptedImportWithdrawsTheAnswerToo() async throws {
        let desk = try await Desk()
        try await desk.answer(.account(desk.account))
        var work: Task<[PhoneImportResult], any Error>?
        desk.phone.beforeStore = { work?.cancel() }
        work = Task { try await desk.phone.importFiles([numberless("02.09.2025", "Alder Books", name: "other.csv")]) }
        await #expect(throws: CancellationError.self) { _ = try await work?.value }
        #expect(try await desk.phone.ledger.accounts().count == 3, "it is stored")
        #expect(desk.phone.cardPurchaseAnswer == nil)
    }

    /// Something was saved after the question came on screen: it says so, and the next tap works.
    @Test func anAnswerThatComesTooLateCanBeGivenAgain() async throws {
        let desk = try await Desk()
        let shown = try #require(desk.dashboard.paypalCardQuestion)
        _ = try await desk.phone.importFiles([numberless("02.09.2025", "Alder Books", name: "other.csv")])
        for (language, text) in [(AppLanguage.english, "The data changed. Please answer again."),
                                 (.german, "Die Daten haben sich geändert. Bitte antworte noch einmal.")] {
            do {
                try await desk.dashboard.answerPaypalCard(.account(desk.account), matching: shown.revision)
                Issue.record("an answer to old numbers was taken")
            } catch {
                AppLanguage.$scoped.withValue(language) { #expect(error.localizedDescription == text) }
            }
        }
        #expect(desk.phone.cardPurchaseAnswer == nil)
        let again = try #require(desk.dashboard.paypalCardQuestion)
        #expect(again.revision != shown.revision)
        try await desk.dashboard.answerPaypalCard(.account(desk.account), matching: again.revision)
        #expect(desk.holds(desk.account))
    }
}
