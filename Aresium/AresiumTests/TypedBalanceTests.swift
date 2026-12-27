import Foundation
import Testing
@testable import Aresium

@MainActor
struct TypedBalanceTests {
    // MARK: - the amount as typed

    @Test(arguments: [("62", 6_200), ("62,5", 6_250), ("62.05", 6_205), ("-41,10", -4_110), ("−41,10", -4_110),
                      ("+50", 5_000), ("0", 0), ("-0,00", 0), ("1.234,56", 123_456), ("1,234.56", 123_456),
                      ("1.000", 100_000), ("62,00 €", 6_200), ("€ 1 234,50", 123_450), ("1.234.567,8", 123_456_780)])
    func aTypedAmountReadsInEitherLanguagesWay(text: String, cents: Int) {
        #expect(TypedBalanceAmount.cents(text) == cents)
    }

    @Test(arguments: ["", " ", "-", "abc", "12a", "1,2,3", "1.23.4", "1..2", "--5", "5-", ",50", "1.234,567",
                      "12,34,56", "100000000000000"])
    func anythingElseIsNoAmount(text: String) {
        #expect(TypedBalanceAmount.cents(text) == nil)
    }

    @Test(arguments: [("€1,234.56", 123_456), ("-€62.00", -6_200), ("€ -62", -6_200), ("+€ 50", 5_000),
                      ("1 234.56", 123_456), ("€ 1 234 567.89", 123_456_789), ("1,234,567", 123_456_700),
                      ("1 234,56 €", 123_456), ("−1.234,56 €", -123_456), ("-62 €", -6_200), ("62€", 6_200),
                      ("1\u{a0}234,56\u{a0}€", 123_456), ("1\u{202f}234,56", 123_456), (" 62,50 ", 6_250),
                      ("0,50", 50), ("100.000", 10_000_000), ("1\u{2009}234", 123_400)])
    func spacesAndTheEuroSignOnlyWhereAmountsHaveThem(text: String, cents: Int) {
        #expect(TypedBalanceAmount.cents(text) == cents)
    }

    @Test(arguments: ["12 34", "1€2", "1€2,50", "1 2 3", "12 34,5", "1 234 56", "1234 567", "62 ,50", "1. 234",
                      "1 234.567,8", "€62€", "6€2", "62 € 5", "€", "- 62", "-€-62", "€+-62", "62-",
                      "0,125", "0.125", "000.000", "01.234"])
    func misplacedSpacesOrEuroSignsAreNoAmount(text: String) {
        #expect(TypedBalanceAmount.cents(text) == nil)
    }

    @Test func theFieldWritesTheSavedBalanceBack() {
        #expect(TypedBalanceAmount.field(-4_110, language: .english) == "-41.10")
        #expect(TypedBalanceAmount.field(123_456, language: .german) == "1234,56")
        #expect(TypedBalanceAmount.cents(TypedBalanceAmount.field(-4_110, language: .german)) == -4_110)
    }

    // MARK: - the sheet's writes

    @Test func saveTypesABalanceTodayAndTheSheetOpensOnItAgain() async throws {
        let (store, accountID) = try await Self.store()
        let model = Self.sheet(store, accountID, .enter(day: nil))
        await model.load()
        #expect(model.existing == nil && model.day == "2025-10-30" && !model.canSave)
        #expect(model.missing == "Type the balance." && model.hint == nil)   // the greyed Save says it
        model.amountText = "12a"
        #expect(model.missing == "Type the balance as a number." && !model.canSave)
        #expect(model.hint == "Type the balance as a number.")
        model.amountText = "12 34"
        #expect(model.missing == "Type the balance as a number." && !model.canSave)
        model.amountText = "107,67"
        #expect(model.canSave && model.hasChanges)
        #expect(await model.save())
        let latest = try #require(store.dashboard?.accounts?.latest)
        #expect(latest.totalCents == 10_767 && latest.rows.first?.source == "typed")
        #expect(latest.rows.first?.sourceDay == "2025-10-30")

        let again = Self.sheet(store, accountID, .edit)
        await again.load()
        #expect(again.existing == TypedBalance(day: "2025-10-30", cents: 10_767) && again.editsSaved)
        #expect(again.amountText == "107.67" && !again.hasChanges && !again.canSave)
        again.amountText = "107,67"            // the same amount, written the other way: no change
        #expect(!again.hasChanges)
        again.date = try #require(ReceiptDay.date("2025-10-29"))
        #expect(again.canSave)
        #expect(await again.save(), "an edit moves the saved balance to its new day without asking")
        #expect(store.dashboard?.accounts?.latest.rows.first?.sourceDay == "2025-10-29")
    }

    @Test func theSheetOpensOnTheDayItIsEnteredFor() async throws {
        let (store, accountID) = try await Self.store()
        // A day after today never: the sheet opens on today.
        let later = Self.sheet(store, accountID, .enter(day: "2025-11-30"))
        await later.load()
        #expect(later.day == "2025-10-30")
        // An earlier month's end: the sheet opens on it, nothing changed yet, and it saves there.
        let model = Self.sheet(store, accountID, .enter(day: "2025-10-01"))
        await model.load()
        #expect(model.existing == nil && model.replaces == nil && model.day == "2025-10-01" && !model.hasChanges)
        model.amountText = "50"
        #expect(await model.save())
        #expect(store.dashboard?.accounts?.latest.rows.first?.sourceDay == "2025-10-01")
    }

    @Test func editOpensOnTheSavedBalanceAndEnteringOnItsDayDoesToo() async throws {
        let (store, accountID) = try await Self.store()
        let saved = TypedBalance(day: "2025-10-01", cents: 5_000)
        try await Self.save(saved, store: store, accountID: accountID)
        for purpose in [TypedBalanceModel.Purpose.edit, .enter(day: "2025-10-01")] {
            let sheet = Self.sheet(store, accountID, purpose)
            await sheet.load()
            #expect(sheet.existing == saved && sheet.replaces == nil && sheet.editsSaved, "\(purpose)")
            #expect(sheet.amountText == "50.00" && sheet.day == "2025-10-01" && !sheet.hasChanges, "\(purpose)")
        }
        let sheet = Self.sheet(store, accountID, .enter(day: "2025-10-01"))
        await sheet.load()
        sheet.amountText = "60"
        #expect(await sheet.save(), "its own day: an edit, nothing to ask")
        #expect(try await store.phone?.ledger.account(accountID)?.typedBalance == TypedBalance(day: "2025-10-01", cents: 6_000))
    }

    @Test func enteringForAnotherDayAsksBeforeItReplacesTheSavedBalance() async throws {
        let (store, accountID) = try await Self.store()
        let saved = TypedBalance(day: "2025-10-01", cents: 5_000)
        try await Self.save(saved, store: store, accountID: accountID)
        let sheet = Self.sheet(store, accountID, .enter(day: "2025-10-15"))
        await sheet.load()
        #expect(sheet.existing == saved && sheet.replaces == saved && !sheet.editsSaved)
        #expect(sheet.amountText.isEmpty && sheet.day == "2025-10-15" && !sheet.hasChanges)
        sheet.amountText = "62"
        #expect(sheet.canSave)
        #expect(await sheet.save() == false, "never replaced unasked")
        #expect(await sheet.save(replacing: TypedBalance(day: "2025-10-01", cents: 4_000)) == false,
                "only the balance the person was asked about")
        #expect(await sheet.remove() == false, "Remove belongs to the saved balance's own sheet")
        #expect(try await store.phone?.ledger.account(accountID)?.typedBalance == saved)
        #expect(await sheet.save(replacing: saved))
        #expect(try await store.phone?.ledger.account(accountID)?.typedBalance == TypedBalance(day: "2025-10-15", cents: 6_200))
    }

    @Test func aRefusalThatShowsAnotherSavedBalanceNeedsANewAnswer() async throws {
        let (store, accountID) = try await Self.store()
        let first = TypedBalance(day: "2025-10-01", cents: 5_000)
        try await Self.save(first, store: store, accountID: accountID)
        let sheet = Self.sheet(store, accountID, .enter(day: "2025-10-15"))
        await sheet.load()
        #expect(sheet.replaces == first)
        // Another balance is saved while the sheet is open: the ledger moves on.
        let other = TypedBalance(day: "2025-10-05", cents: 7_000)
        try await Self.save(other, store: store, accountID: accountID)
        sheet.amountText = "62"
        #expect(await sheet.save(replacing: first) == false)
        #expect(sheet.problem == "Your data changed meanwhile, so nothing was saved. Check the balance and save again.")
        #expect(sheet.existing == other && sheet.replaces == other)
        #expect(sheet.amountText == "62" && sheet.day == "2025-10-15", "what was typed stays")
        #expect(await sheet.save(replacing: first) == false, "the answer about the earlier balance no longer counts")
        #expect(try await store.phone?.ledger.account(accountID)?.typedBalance == other)
        #expect(await sheet.save(replacing: other))
        #expect(try await store.phone?.ledger.account(accountID)?.typedBalance == TypedBalance(day: "2025-10-15", cents: 6_200))
    }

    @Test func aSavedBalanceThatCannotBeReadIsNeitherReplacedNorRemoved() async throws {
        struct ReadFailed: Error {}
        let (store, accountID) = try await Self.store()
        let saved = TypedBalance(day: "2025-10-01", cents: 5_000)
        try await Self.save(saved, store: store, accountID: accountID)
        for purpose in [TypedBalanceModel.Purpose.enter(day: "2025-10-15"), .edit] {
            let sheet = TypedBalanceModel(accountID: accountID, name: "Fiktivbank", store: store, purpose: purpose,
                                          now: Self.today, language: .english, read: { _ in throw ReadFailed() })
            await sheet.load()
            #expect(sheet.unread && sheet.problem != nil && sheet.replaces == nil)
            sheet.amountText = "62"
            #expect(!sheet.canSave)
            #expect(await sheet.save() == false)
            #expect(await sheet.save(replacing: saved) == false)
            #expect(await sheet.remove() == false)
        }
        #expect(try await store.phone?.ledger.account(accountID)?.typedBalance == saved)
    }

    @Test func aFailedReadAfterARefusalLeavesNoRemove() async throws {
        struct ReadFailed: Error {}
        let (store, accountID) = try await Self.store()
        let saved = TypedBalance(day: "2025-10-01", cents: 5_000)
        try await Self.save(saved, store: store, accountID: accountID)
        var reads = 0
        let sheet = TypedBalanceModel(accountID: accountID, name: "Fiktivbank", store: store, purpose: .edit,
                                      now: Self.today, language: .english, read: { id in
            reads += 1
            guard reads == 1 else { throw ReadFailed() }
            return try await store.phone?.ledger.account(id)?.typedBalance
        })
        await sheet.load()
        #expect(sheet.existing == saved && sheet.editsSaved)
        // Another balance is saved while the sheet is open; the read after the refusal fails.
        let other = TypedBalance(day: "2025-10-05", cents: 7_000)
        try await Self.save(other, store: store, accountID: accountID)
        #expect(await sheet.remove() == false)
        #expect(sheet.unread && sheet.existing == nil && !sheet.editsSaved && !sheet.canSave)
        #expect(await sheet.remove() == false)
        #expect(try await store.phone?.ledger.account(accountID)?.typedBalance == other)
    }

    @Test func aSecondLoadKeepsWhatWasTyped() async throws {
        let (store, accountID) = try await Self.store()
        let sheet = Self.sheet(store, accountID, .enter(day: nil))
        await sheet.load()
        sheet.amountText = "62"
        await sheet.load()
        #expect(sheet.amountText == "62" && sheet.hasChanges)
    }

    @Test func theReplaceQuestionNamesTheSavedBalance() {
        let saved = TypedBalance(day: "2025-10-01", cents: -4_110)
        #expect(TypedBalanceModel.replaceQuestion(saved, language: .english)
                == "Replace the balance of 1\u{a0}October\u{a0}2025 (−€41.10)?")
        #expect(TypedBalanceModel.replaceQuestion(saved, language: .german)
                == "Den Kontostand vom 1.\u{a0}Oktober\u{a0}2025 (−41,10\u{a0}€) ersetzen?")
    }

    @Test func aStaleRevisionIsRefusedNotOverwrittenAndTheSecondSaveGoesThrough() async throws {
        let (store, accountID) = try await Self.store()
        let phone = try #require(store.phone)
        let model = Self.sheet(store, accountID, .enter(day: nil))
        await model.load()
        // Another file arrives while the sheet is open: the ledger moves on.
        _ = try await phone.importFiles([PhoneTest.vrBank([("02.10.2025", "Fiktiv Laden", "Einkauf", -500)])])
        model.amountText = "-41,10"
        #expect(await model.save() == false)
        #expect(model.problem == "Your data changed meanwhile, so nothing was saved. Check the balance and save again.")
        #expect(try await phone.ledger.account(accountID)?.typedBalance == nil)
        #expect(model.amountText == "-41,10" && model.hasChanges)
        #expect(await model.save())
        #expect(try await phone.ledger.account(accountID)?.typedBalance == TypedBalance(day: "2025-10-30", cents: -4_110))
    }

    @Test func theFieldsTakeNoEditsWhileASaveOrARemoveRuns() async throws {
        let (store, accountID) = try await Self.store()
        let model = Self.sheet(store, accountID, .enter(day: nil))
        #expect(!model.editable)
        await model.load()
        #expect(model.editable)
        model.amountText = "50"
        let work = PhoneWork(try #require(store.phone))
        func holdTheNextLoad() -> (entered: TestSignal, release: TestSignal) {
            let entered = TestSignal(), release = TestSignal()
            work.intercept[.dashboard] = { entered.send(); await release.wait() }
            return (entered, release)
        }
        let savingHold = holdTheNextLoad()
        let saving = Task { await model.save() }
        await savingHold.entered.wait()
        #expect(model.working == .save && !model.editable)
        savingHold.release.send()
        #expect(await saving.value)
        #expect(model.working == nil && model.editable)

        let saved = Self.sheet(store, accountID, .edit)
        await saved.load()
        let removingHold = holdTheNextLoad()
        let removing = Task { await saved.remove() }
        await removingHold.entered.wait()
        #expect(saved.working == .remove && !saved.editable)
        removingHold.release.send()
        #expect(await removing.value)
        #expect(saved.working == nil && saved.editable)
    }

    @Test func removeOnlyForASavedBalanceAndNoDayAfterToday() async throws {
        let (store, accountID) = try await Self.store()
        let model = Self.sheet(store, accountID, .enter(day: nil))
        await model.load()
        #expect(await model.remove() == false)

        model.amountText = "50"
        model.date = try #require(ReceiptDay.date("2025-10-31"))
        #expect(await model.save() == false)
        #expect(model.problem == "Pick a day up to today.")
        #expect(try await store.phone?.ledger.account(accountID)?.typedBalance == nil)
        model.date = try #require(ReceiptDay.date("2025-10-30"))
        #expect(await model.save())

        let saved = Self.sheet(store, accountID, .edit)
        await saved.load()
        #expect(saved.existing != nil)
        #expect(await saved.remove())
        #expect(try await store.phone?.ledger.account(accountID)?.typedBalance == nil)
        #expect(store.dashboard?.accounts?.latest.totalCents == nil)
    }

    // MARK: - made-up data

    /// The phone's today (`PhoneCountingTests.backend`), at noon.
    private static func today() -> Date { ReceiptDay.date("2025-10-30") ?? .now }

    private static func sheet(_ store: DashboardStore, _ accountID: String,
                              _ purpose: TypedBalanceModel.Purpose) -> TypedBalanceModel {
        TypedBalanceModel(accountID: accountID, name: "Fiktivbank", store: store, purpose: purpose, now: today,
                          language: .english)
    }

    /// A typed balance saved as another sheet would.
    private static func save(_ balance: TypedBalance, store: DashboardStore, accountID: String) async throws {
        try await store.setTypedBalance(balance, accountID: accountID, matching: try #require(store.currentLedgerRevision))
    }

    /// A store over one made-up statement without balances: its account's balance is unknown until one is typed.
    private static func store() async throws -> (DashboardStore, String) {
        let phone = try await PhoneCountingTests.backend()
        let file = ImportFile(name: "fiktivbank.xml", data: Data("""
            <Document><BkToCstmrStmt><Stmt>
              <Acct><Id><IBAN>DE84000000000000000009</IBAN></Id><Ccy>EUR</Ccy></Acct>
              <Ntry><Amt Ccy="EUR">12.34</Amt><CdtDbtInd>DBIT</CdtDbtInd><BookgDt><Dt>2025-10-02</Dt></BookgDt>
                <AcctSvcrRef>FICT-TB-OUT</AcctSvcrRef><AddtlNtryInf>Fictional books</AddtlNtryInf></Ntry>
            </Stmt></BkToCstmrStmt></Document>
            """.utf8))
        let imported = try #require(try await phone.importFiles([file]).first)
        let accountID = try #require(imported.accountID)
        let store = DashboardStore(phone: phone)
        await store.reload()
        #expect(store.dashboard?.accounts?.latest.totalCents == nil)
        return (store, accountID)
    }
}
