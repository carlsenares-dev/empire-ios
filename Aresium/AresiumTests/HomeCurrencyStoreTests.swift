import Foundation
import JavaScriptCore
import SwiftData
import Testing
@testable import Aresium

/// A store as a new version of the app finds it in another country: pounds are proposed there.
@MainActor
enum HomeTest {
    static let pounds = HomeCurrency("GBP")!, dollars = HomeCurrency("USD")!
    static let day = "2025-10-10"
    static let account = LedgerAccount(id: "bank:fictional", name: "Fictional Bank")

    /// Whether one of the two files `EuroPathStore` writes is there.
    nonisolated static func isRecorded(_ name: String) -> Bool {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        return FileManager.default.fileExists(atPath: folder.appending(path: "Fixtures/" + name).path)
    }

    /// In this region, which decides what a new store is offered.
    static func open<T>(_ region: String = "GB", _ body: () async throws -> T) async rethrows -> T {
        try await HomeProposal.$region.withValue(Locale.Region(region)) { try await body() }
    }

    static func row(_ id: String, _ currency: String = "GBP", name: String = "Fictional Shop", day: String = day,
                    amount: String = "-20.00") -> BankTxn {
        BankTxn(externalId: id, bookingDate: day, amount: amount, currency: currency, description: "Fictional purchase",
                counterparty: name)
    }

    static func file(_ rows: [BankTxn], problems: [StatementProblem]? = nil) -> BankFile {
        BankFile(format: "csv", transactions: rows, statementProblems: problems)
    }

    /// Writes a store of version 10 with that version's own models.
    static func writeV10(_ storage: PhoneStorage, _ fill: @escaping @Sendable (ModelContext) throws -> Void = { _ in }) async throws {
        try await Task.detached {
            try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
            let schema = Schema(versionedSchema: LedgerSchemaV10.self)
            let config = ModelConfiguration("Aresium", schema: schema, url: storage.storeURL, cloudKitDatabase: .none)
            let context = ModelContext(try ModelContainer(for: schema, configurations: config))
            try fill(context)
            try context.save()
        }.value
    }

    static func opened(_ storage: PhoneStorage) async throws -> PhoneLedger {
        try await Task.detached { try storage.open() }.value
    }
}

extension PhoneLedger {
    /// The stored codes of the settings rows, as they are.
    func settingsForTest() throws -> [String] { try fetch(FetchDescriptor<StoredSettings>()).map(\.homeCurrency) }

    func insertSettingsForTest(_ code: String) throws {
        modelContext.insert(StoredSettings(homeCurrency: code))
        try saveChanges()
    }

    /// Payments put straight into the store, without a settings row: an upgrade that was cut off.
    func insertPaymentForTest(_ payment: LedgerPayment) throws {
        modelContext.insert(StoredPayment(payment))
        try saveChanges()
    }

    func stamps() throws -> [String: String?] {
        Dictionary(uniqueKeysWithValues: try allStoredPayments().map { ($0.externalId, $0.homeAtImport) })
    }
}

/// The store's home currency, each payment's home at its import, and the breaks of other currencies.
@MainActor
@Suite(.serialized)
struct HomeCurrencyStoreTests {
    private typealias T = HomeTest

    // MARK: older stores

    @Test(.enabled(if: HomeTest.isRecorded("ledger-v10.store") && HomeTest.isRecorded("ledger-export12.json")))
    func aStoreOfVersionTenKeepsEveryRowAndIsInEuros() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: EuroPathStore.storeFile, to: storage.storeURL)
        let recorded = try LedgerExport.decode(Data(contentsOf: EuroPathStore.exportFile))
        #expect(!recorded.payments.isEmpty)
        for _ in 0..<2 {
            // Also where another currency would be proposed.
            let now = try await T.open { try await T.opened(storage).export() }
            #expect(now.homeCurrency == "EUR" && now.schema == LedgerExport.currentSchema)
            #expect(now.payments.allSatisfy { $0.homeAtImport == nil })
            #expect(now.payments == recorded.payments && now.accounts == recorded.accounts)
            #expect(now.receipts == recorded.receipts && now.imports == recorded.imports)
            #expect(now.deletionGaps == recorded.deletionGaps && now.categories == recorded.categories)
            #expect(now.learned == recorded.learned && now.layouts == recorded.layouts && now.shopNames == recorded.shopNames)
            #expect(now.nameRules == recorded.nameRules && now.fixedCostMarks == recorded.fixedCostMarks)
        }
    }

    enum Old: CaseIterable { case empty, onlyALayout, onlyACategory, payment }

    @Test(arguments: Old.allCases) func anUpgradedStoreIsInEurosOnceItHoldsAmounts(kind: Old) async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let layout = BankFormatTests.layout, id = UUID()
        let key = LedgerPayment.key(account: "fictional", source: "bank", externalId: "one")
        let payment = LedgerPayment(id: "one", account: "fictional", source: "bank", externalId: "one", bookingDate: T.day,
                                    amount: "-13.25", currency: "GBP", text: "Fictional purchase", raw: .null,
                                    category: "groceries", categorySource: .manual, extraCategories: [], sequence: 1,
                                    importIDs: [id], checkAgainst: [], keyImports: [key: [id]])
        try await T.writeV10(storage) { context in
            switch kind {
            case .empty: break
            case .onlyALayout:
                context.insert(LedgerSchemaV10.Layout(id: "layout", layout: try JSONEncoder().encode(layout), savedAt: .now))
            case .onlyACategory: context.insert(LedgerSchemaV10.Chosen(id: "groceries", customName: nil, order: 0))
            case .payment:
                context.insert(LedgerSchemaV10.Account(id: "fictional", name: "Fictional", iban: nil, bank: nil, currency: "EUR"))
                context.insert(LedgerSchemaV10.ImportRecord(LedgerImport(id: id, account: "fictional", fileName: "f.csv",
                    importedAt: .distantPast, earlier: false, newCount: 1, alreadyCount: 0, markedCount: 0)))
                context.insert(LedgerSchemaV10.Payment(payment))
            }
        }
        try await T.open {
            for _ in 0..<2 {
                let ledger = try await T.opened(storage)
                #expect(try await ledger.settingsForTest() == (kind == .payment ? ["EUR"] : []))
                #expect(try await ledger.homeCurrency() == (kind == .payment ? .euro : nil))
                #expect(try await ledger.allStoredPayments() == (kind == .payment ? [payment] : []))
                #expect(try await ledger.layouts() == (kind == .onlyALayout ? [layout] : []))
            }
        }
    }

    /// Installed before the home currency was kept, never filled, then updated: the first file counts, as in a new store.
    @Test(arguments: ["GBP", "USD", "EUR"])
    func anEmptyUpgradedStoreTakesTheCurrencyOfItsFirstFile(code: String) async throws {
        let file = try #require(HomeCurrency(code)), storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        try await T.writeV10(storage)
        try await T.open {
            // Opened once and closed again before the first file.
            #expect(try await T.opened(storage).settingsForTest().isEmpty)
            let ledger = try await T.opened(storage)
            #expect(try await ledger.countedHome() == T.pounds, "the region's until then")
            let added = try await ledger.add(T.file([T.row("a", file.code)]), account: T.account, fileName: "a.csv", home: file)
            #expect(added.firstHome == file && added.added == 1)
            #expect(try await ledger.stamps() == ["a": file.code])
            #expect(try await T.opened(storage).settingsForTest() == [file.code])
        }
    }

    @Test func aStoreOfVersionNineIsInEurosAndKeepsItsBalance() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let row = LedgerPayment(id: "legacy", account: "fictional", source: "bank", externalId: "legacy", bookingDate: T.day,
                                amount: "-13.25", currency: "EUR", text: "Fictional purchase", balance: "86.75",
                                raw: .object(["Fictional balance": .string("86.75")]), categorySource: .none,
                                extraCategories: [], sequence: 0)
        try await PhoneStoreTests.writeV9(storage, payments: [row])
        let ledger = try await T.open { try await T.opened(storage) }
        #expect(try await ledger.settingsForTest() == ["EUR"])
        let kept = try #require(try await ledger.allStoredPayments().first)
        #expect(kept.balanceEvidence?.map(\.cents) == [8675] && kept.homeAtImport == nil)
    }

    @Test(arguments: ["ledger-v1/ledger.store", "ledger-v2.store", "ledger-v3.store"])
    func theEarliestStoresAreInEuros(name: String) async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: EuroPathStore.folder.appending(path: name), to: storage.storeURL)
        let ledger = try await T.open { try await T.opened(storage) }
        #expect(try await ledger.settingsForTest() == ["EUR"])
        #expect(try await ledger.stamps().values.allSatisfy { $0 == nil })
    }

    @Test func amountsWithoutASettingsRowAreInEuros() async throws {
        let phone = try await PhoneCountingTests.backend()
        let key = LedgerPayment.key(account: T.account.id, source: "bank", externalId: "old")
        try await phone.ledger.insertPaymentForTest(LedgerPayment(id: "old", account: T.account.id, source: "bank",
            externalId: "old", bookingDate: T.day, amount: "-1.00", currency: "EUR", text: "Fictional",
            categorySource: .none, extraCategories: [], sequence: 1, keyImports: [key: [UUID()]]))
        try await T.open {
            #expect(try await phone.ledger.homeCurrency() == .euro)
            let added = try await phone.ledger.add(T.file([T.row("new")]), account: T.account, fileName: "f.csv")
            #expect(added.firstHome == nil)
            #expect(try await phone.ledger.settingsForTest() == ["EUR"])
            #expect(try await phone.ledger.stamps() == ["old": nil, "new": "EUR"])
        }
    }

    /// Opens this store again after its settings row was lost, as an upgrade that was cut off leaves it.
    private func reopenedWithoutARow(_ storage: PhoneStorage, _ phone: PhoneBackend) async throws -> PhoneBackend {
        try await phone.ledger.deleteSettingsForTest()
        #expect(try await phone.ledger.settingsForTest().isEmpty)
        return try await PhoneTest.backend(storage: storage)
    }

    @Test func openingWritesTheEurosOfAStoreWhoseUpgradeWasCutOff() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        var phone = try await PhoneTest.backend(storage: storage)
        let attempt = UUID()
        _ = try await phone.ledger.add(T.file([T.row("one", "EUR")]), account: T.account, fileName: "one.csv", attemptID: attempt)
        try await T.open {
            phone = try await reopenedWithoutARow(storage, phone)
            #expect(try await phone.ledger.settingsForTest() == ["EUR"])
            // Without its last payment the store is still the one it was.
            try await phone.deleteImport(attempt, plan: phone.deletionPlan(attempt))
            #expect(try await phone.ledger.summary().payments == 0)
            #expect(try await phone.ledger.homeCurrency() == .euro)
            let next = try await phone.ledger.add(T.file([T.row("two")]), account: T.account, fileName: "two.csv")
            #expect(next.firstHome == nil)
            #expect(try await phone.ledger.settingsForTest() == ["EUR"])
        }
    }

    @Test(arguments: Entry.allCases) func openingWritesTheEurosOfAnEntryByHandToo(entry: Entry) async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let phone = try await PhoneTest.backend(storage: storage)
        // The account for the typed balance, with a file that decides nothing.
        _ = try await phone.ledger.add(T.file([], problems: [StatementProblem(reason: "balance", firstDay: T.day, lastDay: T.day)]),
                                       account: T.account, fileName: "problem.xml")
        #expect(try await T.open { try await PhoneTest.backend(storage: storage).ledger.settingsForTest() }.isEmpty,
                "a store without amounts stays undecided")
        try await enter(entry, in: phone)
        let reopened = try await T.open { try await reopenedWithoutARow(storage, phone) }
        #expect(try await reopened.ledger.settingsForTest() == ["EUR"])
    }

    @Test func aRowThatCannotBeReadCountsAsEurosAndStays() async throws {
        let phone = try await PhoneCountingTests.backend()
        try await phone.ledger.insertSettingsForTest("no currency")
        try await T.open {
            #expect(try await phone.ledger.homeCurrency() == .euro)
            _ = try await phone.ledger.add(T.file([T.row("one")]), account: T.account, fileName: "f.csv")
            #expect(try await phone.ledger.settingsForTest() == ["no currency"])
            #expect(try await phone.ledger.stamps() == ["one": "EUR"])
            #expect(try await phone.export().homeCurrency == "EUR")
            // The person's own choice replaces it.
            #expect(try await phone.ledger.setHomeCurrency(.euro))
            #expect(try await phone.ledger.settingsForTest() == ["EUR"])
        }
    }

    // MARK: a new store

    @Test func aNewStoreHasNoRowUntilSomethingDecidesIt() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        try await T.open {
            for _ in 0..<3 {
                let ledger = try await T.opened(storage)
                #expect(try await ledger.settingsForTest().isEmpty)
                #expect(try await ledger.homeCurrency() == nil)
                try await ledger.choose("groceries")
                try await ledger.saveLayout(BankFormatTests.layout)
            }
        }
    }

    enum Entry: CaseIterable { case cash, receipt, typedBalance }

    private func enter(_ entry: Entry, in phone: PhoneBackend) async throws {
        switch entry {
        case .cash:
            try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 5, date: T.day, what: "Fictional kiosk"))
        case .receipt:
            _ = try await phone.saveReceipt(ReceiptDraft(date: T.day, shop: "Fictional shop", total: 9, currency: "EUR",
                                                         method: .card, category: nil, categorySource: .none, rows: [],
                                                         from: "text"))
        case .typedBalance:
            let token = await phone.ledger.batchObserver().token
            _ = try await phone.ledger.setTypedBalance(TypedBalance(day: T.day, cents: 100), accountID: T.account.id,
                                                       today: "2025-10-30", matching: token)
        }
    }

    /// An account whose only file had a problem and no payment: nothing is decided yet.
    private func undecided() async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.ledger.add(T.file([], problems: [StatementProblem(reason: "balance", firstDay: T.day, lastDay: T.day)]),
                                       account: T.account, fileName: "problem.xml")
        #expect(try await phone.ledger.settingsForTest().isEmpty)
        return phone
    }

    @Test(arguments: Entry.allCases) func theFirstEntryByHandDecides(entry: Entry) async throws {
        for (region, code) in [("GB", "GBP"), ("BH", "EUR")] {
            let phone = try await undecided()
            try await T.open(region) { try await enter(entry, in: phone) }
            #expect(try await phone.ledger.settingsForTest() == [code])
        }
    }

    @Test(arguments: [Entry.cash, .receipt]) func theFirstEntryByHandDecidesInAnEmptyUpgradedStoreToo(entry: Entry) async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        try await T.writeV10(storage)
        try await T.open {
            let phone = try await PhoneTest.backend(storage: storage)
            try await enter(entry, in: phone)
            #expect(try await phone.ledger.settingsForTest() == ["GBP"])
        }
    }

    @Test(arguments: Entry.allCases) func anEntryThatIsNotSavedDecidesNothing(entry: Entry) async throws {
        let phone = try await undecided()
        await phone.ledger.failNextSaveForTesting()
        await #expect(throws: (any Error).self) { try await T.open { try await enter(entry, in: phone) } }
        #expect(try await phone.ledger.settingsForTest().isEmpty)
        #expect(try await phone.ledger.receipts().isEmpty)
        #expect(try await phone.ledger.accounts().allSatisfy { $0.typedBalance == nil })
    }

    @Test func removingABalanceDecidesNothing() async throws {
        let phone = try await undecided()
        let token = await phone.ledger.batchObserver().token
        #expect(try await !phone.ledger.setTypedBalance(nil, accountID: T.account.id, today: T.day, matching: token))
        #expect(try await phone.ledger.settingsForTest().isEmpty)
    }

    // MARK: the first import

    @Test func theFirstFileDecidesAndEveryPaymentIsStamped() async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend(), ledger = phone.ledger
            let attempt = UUID()
            let first = try await ledger.add(T.file([T.row("a"), T.row("b", "EUR", name: "Fictional Isle")]), account: T.account,
                                             fileName: "a.csv", attemptID: attempt)
            #expect(first.firstHome == T.pounds && first.added == 2)
            let next = try await ledger.add(T.file([T.row("c", day: "2025-10-12")]), account: T.account, fileName: "b.csv",
                                            home: T.dollars)
            #expect(next.firstHome == nil)
            #expect(try await ledger.homeCurrency() == T.pounds)
            #expect(try await ledger.stamps() == ["a": "GBP", "b": "GBP", "c": "GBP"])
            // The same attempt again, also after the home changed.
            _ = try await ledger.setHomeCurrency(T.dollars)
            let replayed = try await ledger.add(T.file([T.row("a")]), account: T.account, fileName: "a.csv", attemptID: attempt)
            #expect(replayed.firstHome == nil && replayed.added == 2)
            #expect(try await ledger.settingsForTest() == ["USD"])
            #expect(try await ledger.stamps() == ["a": "GBP", "b": "GBP", "c": "GBP"])
        }
    }

    @Test func aFilesOwnCurrencyIsTakenOverTheRegions() async throws {
        try await T.open {
            let ledger = try await PhoneCountingTests.backend().ledger
            let added = try await ledger.add(T.file([T.row("a", "USD")]), account: T.account, fileName: "a.csv", home: T.dollars)
            #expect(added.firstHome == T.dollars)
            #expect(try await ledger.stamps() == ["a": "USD"])
        }
    }

    @Test func aFileWithoutANewPaymentDecidesNothing() async throws {
        try await T.open {
            let phone = try await undecided()
            #expect(try await phone.ledger.add(T.file([]), account: T.account, fileName: "empty.csv").firstHome == nil)
            #expect(try await phone.ledger.settingsForTest().isEmpty)
            // Everything in it is there already: the row that is missing stays missing.
            let ledger = try await PhoneCountingTests.backend().ledger
            _ = try await ledger.add(T.file([T.row("a")]), account: T.account, fileName: "a.csv")
            try await ledger.deleteSettingsForTest()
            let again = try await ledger.add(T.file([T.row("a")]), account: T.account, fileName: "a.csv")
            #expect(again.already == 1 && again.firstHome == nil)
            #expect(try await ledger.settingsForTest().isEmpty)
        }
    }

    @Test func aFailedImportLeavesNeitherPaymentsNorRowNorLayout() async throws {
        try await T.open {
            let ledger = try await PhoneCountingTests.backend().ledger
            await ledger.failNextSaveForTesting()
            await #expect(throws: CocoaError.self) {
                try await ledger.add(T.file([T.row("a")]), account: T.account, fileName: "a.csv", saving: BankFormatTests.layout)
            }
            #expect(try await ledger.settingsForTest().isEmpty)
            #expect(try await ledger.summary().isEmpty)
            #expect(try await ledger.homeCurrency() == nil)
            _ = try await ledger.add(T.file([T.row("a")]), account: T.account, fileName: "a.csv", saving: BankFormatTests.layout)
            #expect(try await ledger.layouts() == [BankFormatTests.layout])
            #expect(try await ledger.settingsForTest() == ["GBP"])
        }
    }

    // MARK: the stamp stays

    @Test func anOverlapKeepsTheStampAndANewRowTakesTodaysHome() async throws {
        try await T.open {
            let ledger = try await PhoneCountingTests.backend().ledger
            _ = try await ledger.add(T.file([T.row("a")]), account: T.account, fileName: "a.csv")
            #expect(try await ledger.setHomeCurrency(T.dollars))
            let next = try await ledger.add(T.file([T.row("a"), T.row("b", day: "2025-10-12")]), account: T.account, fileName: "b.csv")
            #expect(next.already == 1 && next.added == 1)
            #expect(try await ledger.stamps() == ["a": "GBP", "b": "USD"])
        }
    }

    @Test func deletingTheFirstImportKeepsTheStampOfWhatAnotherKeeps() async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend(), ledger = phone.ledger
            let first = UUID()
            _ = try await ledger.add(T.file([T.row("a"), T.row("gone", day: "2025-10-11")]), account: T.account,
                                     fileName: "a.csv", attemptID: first)
            _ = try await ledger.setHomeCurrency(T.dollars)
            // The same booking under another id: it is matched by what it says.
            let copy = try await ledger.add(T.file([T.row("copy")]), account: T.account, fileName: "b.csv")
            #expect(copy.already == 1 && copy.added == 0)
            try await phone.deleteImport(first, plan: phone.deletionPlan(first))
            let kept = try #require(try await ledger.allStoredPayments().first)
            #expect(try await ledger.allStoredPayments().count == 1)
            #expect(kept.key == LedgerPayment.key(account: T.account.id, source: "bank", externalId: "copy"), "its key moved")
            #expect(kept.homeAtImport == "GBP")
            // Deleted and imported again, a payment is a new one.
            _ = try await ledger.add(T.file([T.row("gone", day: "2025-10-11")]), account: T.account, fileName: "c.csv")
            #expect(try await ledger.stamps()["gone"] == .some("USD"))
        }
    }

    @Test func aRestoreKeepsTheStamps() async throws {
        try await T.open {
            let source = try await PhoneCountingTests.backend()
            _ = try await source.ledger.add(T.file([T.row("a")]), account: T.account, fileName: "a.csv")
            _ = try await source.ledger.setHomeCurrency(T.dollars)
            _ = try await source.ledger.add(T.file([T.row("b", day: "2025-10-12")]), account: T.account, fileName: "b.csv")
            let phone = try await PhoneCountingTests.backend(engine: source.engine)
            try await phone.restore(source.export().encoded())
            #expect(try await phone.ledger.stamps() == ["a": "GBP", "b": "USD"])
            #expect(try await phone.ledger.settingsForTest() == ["USD"])
        }
    }

    @Test func aShopFromAbroadSortsTheSameWhateverTheHomeIsLater() async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend(chosen: ["groceries"]), ledger = phone.ledger
            _ = try await ledger.add(T.file([T.row("first", name: "Sainsbury's")]), account: T.account, fileName: "a.csv")
            _ = try await ledger.setHomeCurrency(.euro)
            _ = try await ledger.add(T.file([T.row("later", name: "Sainsbury's", day: "2025-10-12")]), account: T.account,
                                     fileName: "b.csv")
            for home in [HomeCurrency.euro, T.pounds] {
                _ = try await ledger.setHomeCurrency(home)
                for payment in try await ledger.allStoredPayments() {
                    try await ledger.setCategory(payment.id, category: nil, source: .none)
                }
                try await phone.sort()
                let sorted = Dictionary(uniqueKeysWithValues: try await ledger.allStoredPayments().map { ($0.externalId, $0.category) })
                #expect(sorted == ["first": "groceries", "later": nil], "\(home.code)")
            }
            #expect(try await ledger.transferContext(payments: ledger.allStoredPayments(), accounts: [], transactionIDs: [])
                .map(\.homeAtImport) == ["GBP", "EUR"])
        }
    }

    // MARK: changing it

    @Test func changingTheHomeAndBackTouchesNothingElse() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let phone = try await AppLanguage.$scoped.withValue(.english) { try await EuroPathStore.fill(storage) }
        let before = try await phone.export()
        #expect(before.homeCurrency == "EUR" && before.payments.allSatisfy { $0.homeAtImport == "EUR" })
        #expect(before.payments.contains { !($0.paysBack ?? []).isEmpty } && before.receipts.contains { $0.paymentID != nil })
        try await T.open {
            #expect(try await !phone.ledger.setHomeCurrency(.euro))
            #expect(try await phone.ledger.setHomeCurrency(T.pounds))
            var there = try await phone.export()
            #expect(there.homeCurrency == "GBP")
            there.homeCurrency = "EUR"
            #expect(there == before)
            #expect(try await phone.ledger.pendingImportWork().isEmpty)
            // A change that is not saved is no change.
            await phone.ledger.failNextSaveForTesting()
            await #expect(throws: CocoaError.self) { try await phone.ledger.setHomeCurrency(T.dollars) }
            #expect(try await phone.ledger.homeCurrency() == T.pounds)
            #expect(try await phone.ledger.setHomeCurrency(.euro))
        }
        #expect(try await phone.export() == before)
        #expect(try await phone.ledger.pendingImportWork().isEmpty)
        // A whole made-up store passes what a restore checks.
        try LedgerExport.decode(before.encoded()).validate(catalog: #require(phone.catalog))
    }

    // MARK: breaks

    private func problem(_ first: String?, _ last: String?, _ currencies: [String]?) -> StatementProblem {
        StatementProblem(reason: "balance", firstDay: first, lastDay: last, currencies: currencies)
    }

    private func imported(_ file: BankFile, in phone: PhoneBackend) async throws -> LedgerImport {
        let id = UUID()
        _ = try await phone.ledger.add(file, account: T.account, fileName: "f.xml", attemptID: id,
                                       at: try #require(ReceiptDay.date("2025-10-30")))
        return try #require(try await phone.ledger.importRecords().first { $0.id == id })
    }

    @Test func eachCurrencyHasItsOwnBreak() async throws {
        let phone = try await PhoneCountingTests.backend()
        let rows = [T.row("p", "GBP", day: "2025-01-12"), T.row("p2", "GBP", day: "2025-01-20"), T.row("e", "EUR", day: "2025-10-08")]
        let record = try await imported(T.file(rows, problems: [problem("2025-01-10", "2025-01-15", ["GBP"]),
                                                                problem("2025-10-05", "2025-10-09", ["EUR"])]), in: phone)
        #expect(record.balanceBreaks == [CurrencyBreak(currency: "GBP", firstDay: "2025-01-10", lastDay: "2025-01-20")])
        // The euro's window is as it always was: from every problem and every booking.
        #expect(record.balanceBreakFirstDay == "2025-01-10" && record.balanceBreakLastDay == "2025-10-09")
        // Open sides, as for the euro.
        let open = try await imported(T.file([T.row("s", "SEK", day: "2025-03-03")], problems: [problem(nil, nil, ["SEK"])]), in: phone)
        #expect(open.balanceBreaks == [CurrencyBreak(currency: "SEK", firstDay: "1900-01-01", lastDay: "2025-10-31")])
        #expect(try await phone.export().imports.first { $0.id == record.id }?.balanceBreaks == record.balanceBreaks)
    }

    @Test(arguments: [[], nil] as [[String]?])
    func aProblemThatNamesNoCurrencyCountsForAllInTheFile(currencies: [String]?) async throws {
        let phone = try await PhoneCountingTests.backend()
        let rows = [T.row("p", "GBP"), T.row("c", "CHF", day: "2025-10-11"), T.row("e", "EUR", day: "2025-10-12")]
        let record = try await imported(T.file(rows, problems: [problem("2025-10-09", "2025-10-10", currencies)]), in: phone)
        #expect(record.balanceBreaks == [CurrencyBreak(currency: "CHF", firstDay: "2025-10-09", lastDay: "2025-10-11"),
                                         CurrencyBreak(currency: "GBP", firstDay: "2025-10-09", lastDay: "2025-10-10")])
    }

    @Test func aFileInEurosOnlyHasNoOtherBreak() async throws {
        let phone = try await PhoneCountingTests.backend()
        let record = try await imported(T.file([T.row("e", "EUR")], problems: [problem(T.day, T.day, [])]), in: phone)
        #expect(record.balanceBreaks == nil && record.balanceBreakFirstDay == T.day)
        #expect(try await imported(T.file([T.row("p", "GBP")]), in: phone).balanceBreaks == nil)
    }

    private func gaps(_ phone: PhoneBackend) async throws -> [String] {
        try await phone.ledger.deletionGaps().map { "\($0.currency) \($0.firstDay) \($0.lastDay)" }
    }

    @Test func deletingAnImportLeavesAGapForEachWindow() async throws {
        let phone = try await PhoneCountingTests.backend()
        let record = try await imported(T.file([T.row("p", "GBP")], problems: [problem("2025-10-09", "2025-10-12", ["GBP"])]), in: phone)
        try await phone.deleteImport(record.id, plan: phone.deletionPlan(record.id))
        #expect(try await phone.ledger.allStoredPayments().isEmpty)
        // The deleted booking's own gap, today's euro gap, and the window's.
        #expect(try await gaps(phone) == ["EUR 2025-10-09 2025-10-12", "GBP 2025-10-09 2025-10-12", "GBP 2025-10-10 2025-10-10"])
    }

    @Test func aRecordFromBeforeLeavesTheEuroGapOnly() async throws {
        let phone = try await PhoneCountingTests.backend()
        let id = UUID()
        let record = LedgerImport(id: id, account: T.account.id, fileName: "f.xml", importedAt: .distantPast, earlier: false,
                                  newCount: 0, alreadyCount: 0, markedCount: 0, balanceBreakFirstDay: "2025-10-02",
                                  balanceBreakLastDay: "2025-10-06")
        try await phone.restore(LedgerExport(schema: 12, exported: T.day, accounts: [T.account], payments: [], categories: [],
                                             learned: [], layouts: [], imports: [record]).encoded())
        try await phone.deleteImport(id, plan: phone.deletionPlan(id))
        #expect(try await gaps(phone) == ["EUR 2025-10-02 2025-10-06"])
    }

    @Test func aFileWithoutAReadableRowBreaksTheAccountsCurrencies() async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend()
            // An odd stored code is written as its three letters, or left out: the backup has to restore.
            _ = try await phone.ledger.add(T.file([T.row("p", "GBP"), T.row("s", " sek ", day: "2025-10-11"),
                                                   T.row("x", "francs", day: "2025-10-12")]), account: T.account,
                                           fileName: "f.csv", home: T.dollars)
            let window = problem("2025-10-13", "2025-10-14", [])
            let record = try await imported(T.file([], problems: [window]), in: phone)
            #expect(record.balanceBreaks?.map(\.currency) == ["GBP", "SEK", "USD"])
            #expect(record.balanceBreaks?.allSatisfy { $0.firstDay == "2025-10-13" && $0.lastDay == "2025-10-14" } == true)
            let backup = try await phone.export().encoded()
            try LedgerExport.decode(backup).validate(catalog: #require(phone.catalog))
            try await phone.deleteImport(record.id, plan: phone.deletionPlan(record.id))
            #expect(try await gaps(phone) == ["EUR", "GBP", "SEK", "USD"].map { "\($0) 2025-10-13 2025-10-14" })
        }
    }

    // MARK: the engine's tables

    @Test func theHomeCurrenciesAreTheEngines() async throws {
        let table = Dictionary(uniqueKeysWithValues: HomeCurrency.all.map { ($0.code, $0.decimals) })
        #expect(try await PhoneTest.engine().homeCurrencies() == table)
    }

    /// Asks the engine about every three letters; it names the code it refuses.
    @Test func theReadableCurrenciesAreTheEngines() throws {
        let script = try #require(Bundle.main.url(forResource: "aresium-engine", withExtension: "js"))
        let context = try #require(JSContext())
        context.evaluateScript(try String(contentsOf: script, encoding: .utf8))
        let answer = context.evaluateScript("""
        (() => { const letters = [..."ABCDEFGHIJKLMNOPQRSTUVWXYZ"], taken = [];
          for (const a of letters) for (const b of letters) for (const c of letters) {
            try { AresiumEngine.readReceipt({ observations: [], codes: [], assumedCurrency: a + b + c }); taken.push(a + b + c); }
            catch (error) { if (!String(error.message).includes("is not a currency code")) taken.push("? " + error.message); }
          }
          return taken; })()
        """)
        #expect(context.exception == nil)
        #expect(answer?.toArray() as? [String] == ReadableCurrency.codes)
    }
}

private extension PhoneLedger {
    func deleteSettingsForTest() throws {
        for settings in try fetch(FetchDescriptor<StoredSettings>()) { modelContext.delete(settings) }
        try saveChanges()
    }
}
