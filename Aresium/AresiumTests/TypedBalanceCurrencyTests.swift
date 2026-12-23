import Foundation
import Testing
@testable import Aresium

/// A typed balance's currency: the home currency for a new one, its own for the saved one.
@MainActor
struct TypedBalanceCurrencyTests {
    private typealias T = HomeTest
    private static let yen = HomeCurrency("JPY")!
    private static let gap = "\u{a0}"

    private func shown(_ body: () async throws -> Void) async throws {
        try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
            try await T.open { try await body() }
        }
    }

    /// A store with one payment and no balance, on the screens in its home currency.
    private func store(_ home: HomeCurrency) async throws -> DashboardStore {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        _ = try await phone.ledger.add(T.file([T.row("a", home.code)]), account: T.account, fileName: "fictional.csv", home: home)
        try await phone.refresh()
        let store = DashboardStore(phone: phone)
        await store.reload()
        #expect(store.error == nil && HomeCurrency.current == home)
        return store
    }

    private func sheet(_ store: DashboardStore, _ purpose: TypedBalanceModel.Purpose, account: String = T.account.id,
                       language: AppLanguage = .english) async -> TypedBalanceModel {
        let sheet = TypedBalanceModel(accountID: account, name: "Fictional Bank", store: store, purpose: purpose,
                                      now: { ReceiptDay.date("2025-10-30") ?? .now }, language: language)
        await sheet.load()
        return sheet
    }

    private func save(_ balance: TypedBalance, in store: DashboardStore) async throws {
        try await store.setTypedBalance(balance, accountID: T.account.id, matching: try #require(store.currentLedgerRevision))
    }

    private func saved(_ store: DashboardStore, account: String = T.account.id) async throws -> TypedBalance? {
        try await store.phone?.ledger.account(account)?.typedBalance
    }

    // MARK: a new balance

    @Test(arguments: [("EUR", "0.00", "-1,234.50", "€", -123_450, "-1234.50"), ("GBP", "0.00", "£1,234.50", "£", 123_450, "1234.50"),
                      ("CHF", "0.00", "1'234.50 CHF", "CHF", 123_450, "1234.50"), ("JPY", "0", "¥1,234", "¥", 123_400, "1234")])
    func aNewBalanceIsInTheHomeCurrency(code: String, placeholder: String, typed: String, symbol: String, cents: Int,
                                        field: String) async throws {
        try await shown {
            let store = try await store(try #require(HomeCurrency(code)))
            let sheet = await sheet(store, .enter(day: nil))
            #expect(sheet.currency == code && sheet.replaces == nil && sheet.missing == "Type the balance.")
            #expect(TypedBalanceAmount.placeholder(currency: sheet.digits, language: .english) == placeholder)
            sheet.amountText = typed
            #expect(await sheet.save(), "\(sheet.missing ?? "")")
            #expect(try await saved(store) == TypedBalance(day: "2025-10-30", cents: cents, currency: code))
            #expect(store.dashboard?.accounts?.latest.totalCents == cents, "it counts")
            let again = await self.sheet(store, .edit)
            #expect(again.currency == code && again.amountText == field && !again.hasChanges)
        }
    }

    @Test func decimalsAreRefusedInACurrencyWithoutThem() async throws {
        try await shown {
            let store = try await store(Self.yen)
            let sheet = await sheet(store, .enter(day: nil)), german = await self.sheet(store, .enter(day: nil), language: .german)
            sheet.amountText = "12.50"
            german.amountText = "12,50"
            #expect(sheet.hint == "JPY has no decimals." && !sheet.canSave)
            #expect(german.hint == "JPY hat keine Nachkommastellen.")
            #expect(await sheet.save() == false)
            sheet.amountText = "12a"
            #expect(sheet.hint == "Type the balance as a number.")
        }
    }

    // MARK: the saved balance

    /// The balance an earlier build saved in euros, once the store counts in pounds: it shows nowhere, is replaced only
    /// after a question, and counts again when the euros come back.
    @Test(.enabled(if: HomeTest.isRecorded("ledger-v10.store")))
    func theBalanceOfAnOldStoreUnderPounds() async throws {
        try await shown {
            let (phone, storage) = try await T.oldStore()
            defer { try? FileManager.default.removeItem(at: storage.root) }
            let store = DashboardStore(phone: phone), account = "paypal"
            await store.reload()
            let old = TypedBalance(day: "2025-10-20", cents: 12_345)
            #expect(try await saved(store, account: account) == old && store.dashboard?.typedBalanceAccounts == [account])
            @MainActor func page() throws -> BankAccountPage {
                try #require(store.accountPage(account, month: nil, language: .english))
            }
            #expect(try page().editsTypedBalance && page().balance != nil)

            try await store.changeHome(to: T.pounds)
            #expect(HomeCurrency.current == T.pounds && store.dashboard?.typedBalanceAccounts == [])
            #expect(store.accountPage(account, month: nil) == nil, "without a payment in pounds the account isn't listed at all")
            _ = try await phone.ledger.add(T.file([T.row("pounds")]), account: try #require(try await phone.ledger.account(account)),
                                           fileName: "pounds.csv")
            await store.reload()
            #expect(try !page().editsTypedBalance && page().balance == nil && page().offersBalanceEntry)

            // Entered for its own day too, it is not edited but replaced.
            for day in ["2025-10-20", "2025-10-30"] {
                let sheet = await sheet(store, .enter(day: day), account: account)
                #expect(sheet.currency == "GBP" && sheet.replaces == old && !sheet.editsSaved, "\(day)")
                #expect(sheet.amountText.isEmpty && sheet.day == day && !sheet.hasChanges, "\(day)")
                sheet.amountText = "62"
                #expect(sheet.canSave)
                #expect(await sheet.save() == false, "never replaced unasked")
                #expect(await sheet.remove() == false)
                #expect(try await saved(store, account: account) == old, "Cancel leaves it")
            }
            try await store.changeHome(to: .euro)
            #expect(store.dashboard?.typedBalanceAccounts == [account] && store.error == nil)
            #expect(try page().editsTypedBalance && page().balance != nil, "it counts again")
            let euros = await sheet(store, .enter(day: "2025-10-20"), account: account)
            #expect(euros.editsSaved && euros.currency == "EUR" && euros.amountText == "123.45")

            try await store.changeHome(to: T.pounds)
            let sheet = await sheet(store, .enter(day: "2025-10-20"), account: account)
            sheet.amountText = "£62"
            #expect(await sheet.save(replacing: old))
            #expect(try await saved(store, account: account) == TypedBalance(day: "2025-10-20", cents: 6_200, currency: "GBP"))
            #expect(store.dashboard?.typedBalanceAccounts == [account])
        }
    }

    @Test func theQuestionWritesTheSavedBalanceInItsCurrency() {
        func question(_ cents: Int, _ code: String, _ home: HomeCurrency, _ language: AppLanguage = .english) -> String {
            TypedBalanceModel.replaceQuestion(TypedBalance(day: "2025-10-01", cents: cents, currency: code), home: home, language: language)
        }
        let day = "1\(Self.gap)October\(Self.gap)2025", german = "1.\(Self.gap)Oktober\(Self.gap)2025"
        #expect(question(5_000, "EUR", .euro) == "Replace the balance of \(day) (€50.00)?")
        #expect(question(5_000, "EUR", T.pounds) == "Replace the balance of \(day) (EUR\(Self.gap)50.00)?")
        #expect(question(-5_000, "EUR", T.pounds) == "Replace the balance of \(day) (−EUR\(Self.gap)50.00)?")
        #expect(question(5_000, "EUR", T.pounds, .german) == "Den Kontostand vom \(german) (50,00\(Self.gap)EUR) ersetzen?")
        #expect(question(5_000, "GBP", T.pounds) == "Replace the balance of \(day) (£50.00)?")
        #expect(question(500_000, "JPY", .euro) == "Replace the balance of \(day) (JPY\(Self.gap)5,000)?")
        #expect(question(TypedBalanceAmount.limit, "EUR", T.pounds) == "Replace the balance of \(day) (EUR\(Self.gap)90,071,992,547,409.91)?")
    }

    /// Only the day changes: the cents stay, which the shown text can't always give back.
    @Test(arguments: [9_007_199_254_740_991, -9_007_199_254_740_991, 4_503_599_627_370_497, 5, -41_10])
    func anotherDayKeepsEveryCent(cents: Int) async throws {
        try await shown {
            let store = try await store(T.pounds)
            try await save(TypedBalance(day: "2025-10-20", cents: cents, currency: "GBP"), in: store)
            let sheet = await sheet(store, .edit)
            #expect(sheet.cents == cents && !sheet.hasChanges)
            sheet.date = try #require(ReceiptDay.date("2025-10-21"))
            #expect(sheet.canSave)
            #expect(await sheet.save())
            #expect(try await saved(store) == TypedBalance(day: "2025-10-21", cents: cents, currency: "GBP"))
        }
    }

    /// An old balance with decimals in a currency that has none: another day saves, and another amount can't have them.
    @Test func anOldYenBalanceKeepsItsDecimals() async throws {
        try await shown {
            let store = try await store(Self.yen)
            try await save(TypedBalance(day: "2025-10-20", cents: 1_250, currency: "JPY"), in: store)
            let sheet = await sheet(store, .edit)
            #expect(sheet.amountText == "12.50" && sheet.missing == nil)
            sheet.date = try #require(ReceiptDay.date("2025-10-21"))
            #expect(await sheet.save())
            #expect(try await saved(store) == TypedBalance(day: "2025-10-21", cents: 1_250, currency: "JPY"))
            let again = await self.sheet(store, .edit)
            again.amountText = "12.60"
            #expect(again.missing == "JPY has no decimals.")
        }
    }

    /// A refused write leaves the text of the balance it was filled from: that amount is saved, not the other one's.
    @Test func anotherBalanceSavedMeanwhileIsRefusedAndNeverMixedUp() async throws {
        try await shown {
            let store = try await store(T.pounds)
            try await save(TypedBalance(day: "2025-10-20", cents: 5_000, currency: "GBP"), in: store)
            let sheet = await sheet(store, .edit)
            sheet.date = try #require(ReceiptDay.date("2025-10-22"))
            let other = TypedBalance(day: "2025-10-21", cents: 7_000, currency: "GBP")
            try await save(other, in: store)
            #expect(await sheet.save() == false)
            #expect(sheet.problem == "Your data changed meanwhile, so nothing was saved. Check the balance and save again.")
            #expect(try await saved(store) == other && sheet.amountText == "50.00")
            #expect(await sheet.save())
            #expect(try await saved(store) == TypedBalance(day: "2025-10-22", cents: 5_000, currency: "GBP"))
        }
    }

    /// The home currency changed while the sheet was open: refused, and then it asks about the balance in the old one.
    @Test func anotherHomeMeanwhileIsRefused() async throws {
        try await shown {
            let store = try await store(T.pounds)
            let old = TypedBalance(day: "2025-10-20", cents: 5_000, currency: "GBP")
            try await save(old, in: store)
            let sheet = await sheet(store, .enter(day: "2025-10-20"))
            #expect(sheet.editsSaved)
            sheet.amountText = "60"
            try await store.changeHome(to: .euro)
            #expect(await sheet.save() == false)
            #expect(try await saved(store) == old)
            #expect(sheet.currency == "EUR" && sheet.replaces == old && sheet.amountText == "60")
            #expect(await sheet.save() == false, "asks first now")
            #expect(await sheet.save(replacing: old))
            #expect(try await saved(store) == TypedBalance(day: "2025-10-20", cents: 6_000))
        }
    }

    // MARK: backup

    @Test func balancesInTwoCurrenciesComeBack() async throws {
        try await shown {
            let store = try await store(T.pounds)
            let phone = try #require(store.phone)
            _ = try await phone.ledger.add(T.file([T.row("b", name: "Fictional Books")]), account: LedgerAccount(id: "bank:second", name: "Second Fictional Bank"),
                                           fileName: "second.csv")
            await store.reload()
            try await save(TypedBalance(day: "2025-10-20", cents: 5_000), in: store)
            try await store.setTypedBalance(TypedBalance(day: "2025-10-20", cents: 6_000, currency: "GBP"), accountID: "bank:second",
                                            matching: try #require(store.currentLedgerRevision))
            let restored = try await PhoneCountingTests.backend()
            try await restored.restore(try await phone.export().encoded())
            #expect(try await restored.ledger.account(T.account.id)?.typedBalance?.currency == "EUR")
            #expect(try await restored.ledger.account("bank:second")?.typedBalance?.currency == "GBP")
            #expect(try await restored.dashboard().typedBalanceAccounts == ["bank:second"])
        }
    }
}
