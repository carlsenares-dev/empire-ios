import Foundation
import SwiftData
import Testing
@testable import Aresium

/// Backups of schema 13 and what a restore makes of the older ones.
@MainActor
@Suite(.serialized)
struct HomeCurrencyBackupTests {
    private typealias T = HomeTest
    private static let fields = ["homeCurrency", "homeAtImport", "homeAmountCurrency", "balanceBreaks"]

    /// A store in pounds with a payment, a receipt, a typed balance and an import with a break; every new field is set.
    private func full(engine: AresiumEngine? = nil) async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend(engine: engine)
        let problem = StatementProblem(reason: "balance", firstDay: T.day, lastDay: T.day, currencies: ["GBP"])
        _ = try await phone.ledger.add(T.file([T.row("a")], problems: [problem]), account: T.account, fileName: "a.csv")
        try await phone.ledger.addReceipt(receipt("francs", amountCurrency: "GBP"))
        let token = await phone.ledger.batchObserver().token
        _ = try await phone.ledger.setTypedBalance(TypedBalance(day: T.day, cents: 100, currency: "GBP"), accountID: T.account.id,
                                                   today: "2025-10-30", matching: token)
        return phone
    }

    private func receipt(_ id: String, amountCurrency: String?) -> LedgerReceipt {
        LedgerReceipt(id: id, date: T.day, time: nil, shop: "Fictional kiosk", total: "12.50", currency: "CHF",
                      euroAmount: "11.20", method: .cash, category: nil, categorySource: .none, rows: [], from: "text",
                      paymentID: nil, created: Date(timeIntervalSince1970: 1_761_800_000), homeAmountCurrency: amountCurrency)
    }

    private func json(_ export: LedgerExport) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: export.encoded()) as? [String: Any])
    }

    private func data(_ object: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: object) }

    /// Refused as a file that can't be read, and the store is as it was.
    private func expectRefused(_ file: Data, by phone: PhoneBackend, _ comment: Comment) async throws {
        let settings = try await phone.ledger.settingsForTest()
        do {
            try await phone.restore(file)
            Issue.record("restored: \(comment)")
        } catch LedgerError.invalidExport {
        } catch { Issue.record("\(comment): \(error)") }
        #expect(try await phone.ledger.summary().isEmpty, comment)
        #expect(try await phone.ledger.settingsForTest() == settings, comment)
    }

    // MARK: schema 13

    @Test func everyFieldComesBack() async throws {
        try await T.open {
            let source = try await full()
            let backup = try await source.export()
            #expect(backup.schema == LedgerExport.currentSchema && backup.homeCurrency == "GBP")
            #expect(backup.payments.map(\.homeAtImport) == ["GBP"] && backup.receipts.map(\.homeAmountCurrency) == ["GBP"])
            #expect(backup.imports.first?.balanceBreaks == [CurrencyBreak(currency: "GBP", firstDay: T.day, lastDay: T.day)])
            #expect(backup.accounts.first?.typedBalance?.currency == "GBP")
            let phone = try await PhoneCountingTests.backend(engine: source.engine)
            // Replaced, not a reason to refuse.
            _ = try await phone.ledger.setHomeCurrency(T.dollars)
            try await phone.restore(backup.encoded())
            #expect(try await phone.export() == backup)
            #expect(try await phone.ledger.settingsForTest() == ["GBP"])
            // A correction keeps the currency of the amount.
            var changed = try #require(try await phone.ledger.receipts().first)
            changed.shop = "Another kiosk"
            try await phone.ledger.updateReceipt(changed)
            #expect(try await phone.ledger.receipts() == [changed])
        }
    }

    @Test func fieldsThatAreNotSetAreNotWritten() async throws {
        let source = try await PhoneCountingTests.backend()
        let key = LedgerPayment.key(account: T.account.id, source: "bank", externalId: "old")
        let payment = LedgerPayment(id: "old", account: T.account.id, source: "bank", externalId: "old", bookingDate: T.day,
                                    amount: "-1.00", currency: "EUR", text: "Fictional", categorySource: .none,
                                    extraCategories: [], sequence: 1)
        #expect(payment.key == key)
        try await source.restore(LedgerExport(schema: 10, exported: T.day, accounts: [T.account], payments: [payment],
                                              categories: [], learned: [], layouts: [], receipts: [receipt("r", amountCurrency: nil)]).encoded())
        let backup = try await source.export()
        #expect(backup.homeCurrency == "EUR")
        let text = String(decoding: try backup.encoded(), as: UTF8.self)
        for name in Self.fields.dropFirst() { #expect(!text.contains(name), "\(name)") }
        let phone = try await PhoneCountingTests.backend(engine: source.engine)
        try await phone.restore(backup.encoded())
        #expect(try await phone.export() == backup)
    }

    @Test func aBackupWithoutAmountsMayLeaveTheHomeOpen() async throws {
        try await T.open {
            let source = try await PhoneCountingTests.backend(chosen: ["groceries"])
            let backup = try await source.export()
            let text = String(decoding: try backup.encoded(), as: UTF8.self)
            #expect(backup.homeCurrency == nil && !text.contains("homeCurrency"))
            let phone = try await PhoneCountingTests.backend(engine: source.engine)
            _ = try await phone.ledger.setHomeCurrency(T.dollars)
            try await phone.restore(backup.encoded())
            #expect(try await phone.ledger.settingsForTest().isEmpty)
            #expect(try await phone.ledger.chosen() == backup.categories)
        }
    }

    @Test func oddCurrenciesAreRefused() async throws {
        try await T.open {
            let source = try await full()
            let good = try await source.export()
            let phone = try await PhoneCountingTests.backend(engine: source.engine)
            var bad: [(String, LedgerExport)] = []
            func add(_ name: String, _ change: (inout LedgerExport) -> Void) {
                var file = good
                change(&file)
                bad.append((name, file))
            }
            for code in ["XXX", "BHD", "gbp", " GBP", ""] { add("home \(code)") { $0.homeCurrency = code } }
            add("no home") { $0.homeCurrency = nil }
            add("no home, receipt only") { $0 = LedgerExport(exported: T.day, accounts: [], payments: [], categories: [], learned: [],
                                                            layouts: [], receipts: good.receipts) }
            add("no home, typed balance only") { $0 = LedgerExport(exported: T.day, accounts: good.accounts, payments: [],
                                                                  categories: [], learned: [], layouts: []) }
            for code in ["BHD", "usd", ""] { add("stamp \(code)") { $0.payments[0].homeAtImport = code } }
            for code in ["Gbp", "POUND", "", "ÄÖÜ"] {
                add("amount \(code)") { $0.receipts[0].homeAmountCurrency = code }
                add("break \(code)") { $0.imports[0].balanceBreaks = [CurrencyBreak(currency: code, firstDay: T.day, lastDay: T.day)] }
                add("typed \(code)") { $0.accounts[0].typedBalance?.currency = code }
            }
            add("break in euros") { $0.imports[0].balanceBreaks = [CurrencyBreak(currency: "EUR", firstDay: T.day, lastDay: T.day)] }
            add("break in euros, home euro") {
                $0.homeCurrency = "EUR"
                $0.imports[0].balanceBreaks = [CurrencyBreak(currency: "GBP", firstDay: T.day, lastDay: T.day),
                                               CurrencyBreak(currency: "EUR", firstDay: T.day, lastDay: T.day)]
            }
            add("break backwards") { $0.imports[0].balanceBreaks = [CurrencyBreak(currency: "GBP", firstDay: "2025-10-11", lastDay: T.day)] }
            add("break no day") { $0.imports[0].balanceBreaks = [CurrencyBreak(currency: "GBP", firstDay: "2025-02-30", lastDay: T.day)] }
            for (name, file) in bad { try await expectRefused(file.encoded(), by: phone, "\(name)") }
            // Codes that can't be a home currency are fine everywhere else.
            var fine = good
            fine.receipts[0].homeAmountCurrency = "BHD"
            fine.imports[0].balanceBreaks = [CurrencyBreak(currency: "KWD", firstDay: T.day, lastDay: T.day)]
            fine.accounts[0].typedBalance?.currency = "BGN"
            try await phone.restore(fine.encoded())
            #expect(try await phone.export() == fine)
        }
    }

    // MARK: older files

    @Test(.enabled(if: HomeTest.isRecorded("ledger-export12.json")))
    func theRecordedBackupOfSchemaTwelveIsInEuros() async throws {
        let file = try Data(contentsOf: EuroPathStore.exportFile)
        let recorded = try LedgerExport.decode(file)
        #expect(recorded.schema == 12)
        try await T.open {
            let phone = try await PhoneCountingTests.backend()
            try await phone.restore(file)
            let now = try await phone.export()
            #expect(now.homeCurrency == "EUR" && now.payments.count == recorded.payments.count)
            #expect(now.payments.allSatisfy { $0.homeAtImport == nil })
            #expect(now.receipts == recorded.receipts && now.imports == recorded.imports && now.accounts == recorded.accounts)
        }
    }

    @Test(arguments: 1...12) func everyOlderBackupIsInEuros(schema: Int) async throws {
        try await T.open {
            let source = try await PhoneCountingTests.backend()
            _ = try await source.ledger.add(T.file([T.row("a", "EUR")]), account: T.account, fileName: "a.csv", home: .euro)
            let export = try await source.export()
            let old = schema < 11 ? export.beforeImportHistory(schema: schema) : export.beforeHomeCurrency(schema: schema)
            let phone = try await PhoneCountingTests.backend(engine: source.engine)
            _ = try await phone.ledger.setHomeCurrency(T.dollars)
            try await phone.restore(old.encoded())
            #expect(try await phone.ledger.settingsForTest() == ["EUR"])
            #expect(try await phone.ledger.stamps() == ["a": nil])
            // One without a payment too.
            let empty = try await PhoneCountingTests.backend(engine: source.engine)
            var bare = old
            bare.payments = []
            bare.imports = []
            try await empty.restore(bare.encoded())
            #expect(try await empty.ledger.settingsForTest() == ["EUR"])
        }
    }

    @Test(arguments: [1, 5, 11, 12]) func aNewFieldInAnOlderFileIsRefused(schema: Int) async throws {
        let source = try await PhoneCountingTests.backend()
        _ = try await source.ledger.add(T.file([T.row("a", "EUR")]), account: T.account, fileName: "a.csv")
        if schema >= 2 { try await source.ledger.addReceipt(receipt("r", amountCurrency: nil)) }
        let export = try await source.export()
        let old = schema < 11 ? export.beforeImportHistory(schema: schema) : export.beforeHomeCurrency(schema: schema)
        let plain = try json(old)
        let values: [String: Any] = ["homeCurrency": "EUR", "homeAtImport": "EUR", "homeAmountCurrency": "EUR", "balanceBreaks": [Any]()]
        let phone = try await PhoneCountingTests.backend(engine: source.engine)
        for name in Self.fields {
            for value in [try #require(values[name]), NSNull()] {
                var file = plain
                let list = ["homeAtImport": "payments", "homeAmountCurrency": "receipts", "balanceBreaks": "imports"][name]
                if let list {
                    var rows = try #require(file[list] as? [[String: Any]])
                    // These schemas have no such rows; the field is looked for all the same.
                    if rows.isEmpty { rows = [[:]] }
                    rows[0][name] = value
                    file[list] = rows
                } else { file[name] = value }
                try await expectRefused(data(file), by: phone, "\(name) = \(value) in \(schema)")
            }
        }
        try await phone.restore(data(plain))
        #expect(try await phone.ledger.summary().payments == 1)
    }

    @Test func aTypedBalanceOfSchemaTwelveIsInEuros() async throws {
        let phone = try await PhoneCountingTests.backend()
        func file(_ currency: String, schema: Int) throws -> Data {
            var account = T.account
            account.typedBalance = TypedBalance(day: T.day, cents: 100, currency: currency)
            return try LedgerExport(schema: schema, exported: T.day, accounts: [account], payments: [], categories: [], learned: [],
                                    layouts: [], homeCurrency: schema < 13 ? nil : "EUR").encoded()
        }
        try await expectRefused(file("GBP", schema: 12), by: phone, "pounds in 12")
        try await phone.restore(file("EUR", schema: 12))
        #expect(try await phone.ledger.accounts().first?.typedBalance?.currency == "EUR")
        let other = try await PhoneCountingTests.backend(engine: phone.engine)
        try await other.restore(file("GBP", schema: 13))
        #expect(try await other.ledger.accounts().first?.typedBalance?.currency == "GBP")
    }

    @Test func aLayoutsNewerFieldsAreFineInSchemaTwelve() async throws {
        var layout = BankFormatTests.layout
        layout.idNumberFormat = "en"
        layout.currencyByAmount = ["2": 5]
        let file = LedgerExport(schema: 12, exported: T.day, accounts: [], payments: [], categories: [], learned: [], layouts: [layout])
        let phone = try await PhoneCountingTests.backend()
        try await phone.restore(file.encoded())
        #expect(try await phone.ledger.layouts() == [layout])
    }

    // MARK: names from before their rules

    @Test func aCategoryNameFromBeforeItsRulesSurvivesEveryBackup() async throws {
        let id = "custom-fictional"
        func names(_ phone: PhoneBackend) async throws -> [String?] { try await phone.ledger.chosen().map(\.name) }
        let five = LedgerExport(schema: 5, exported: T.day, accounts: [], payments: [], categories: [
            ChosenCategory(id: id, name: " Trip ", order: 0, side: "spend")], learned: [], layouts: [])
        let first = try await PhoneCountingTests.backend()
        try await first.restore(five.encoded())
        #expect(try await names(first) == [" Trip "])
        let backup = try await first.export()
        #expect(backup.schema == LedgerExport.currentSchema)
        let second = try await PhoneCountingTests.backend(engine: first.engine)
        try await second.restore(backup.encoded())
        #expect(try await names(second) == [" Trip "])
        #expect(try await second.export().categories == backup.categories)
        // Schema 12 keeps its rule, and a blank name is none.
        let third = try await PhoneCountingTests.backend(engine: first.engine)
        try await expectRefused(backup.beforeHomeCurrency(schema: 12).encoded(), by: third, "12")
        var blank = backup
        blank.categories[0].name = "  "
        try await expectRefused(blank.encoded(), by: third, "blank")
        blank.categories[0] = ChosenCategory(id: "groceries", name: " ", order: 0)
        try await expectRefused(blank.encoded(), by: third, "blank default")
        // Schema 5 also let two categories have one name.
        var twice = backup
        twice.categories.append(ChosenCategory(id: id + "-2", name: " Trip ", order: 1, side: "spend"))
        let catalog = try #require(first.catalog)
        #expect(throws: Never.self) { try twice.validate(catalog: catalog) }
    }

    // MARK: links

    @Test func aLinkIsInOneCurrencyWhicheverItIs() async throws {
        func rows(_ payer: String, _ expense: String) -> [LedgerPayment] {
            [("out", "-50.00", expense, nil), ("in", "60.00", payer, [LedgerPayback(payment: "out", amount: "20.00")])]
                .map { id, amount, currency, links in
                    LedgerPayment(id: id, account: T.account.id, source: "bank", externalId: id, bookingDate: T.day, amount: amount,
                                  currency: currency, text: "Fictional", categorySource: .none, extraCategories: [], sequence: 1,
                                  paysBack: links)
                }
        }
        for (payer, expense, fine) in [("EUR", "EUR", true), ("GBP", "GBP", true), ("GBP", "EUR", false), ("EUR", "GBP", false),
                                       ("EUR", " eur ", true), ("", "EUR", true), (" gbp", "GBP", true), ("", "GBP", false)] {
            #expect(fine == ((try? Paybacks.validateStored(payments: rows(payer, expense), transferIDs: [])) != nil), "\(payer) \(expense)")
        }
        let phone = try await PhoneCountingTests.backend()
        let ten = LedgerExport(schema: 10, exported: T.day, accounts: [T.account], payments: rows("GBP", "GBP"), categories: [],
                               learned: [], layouts: [])
        try await expectRefused(ten.encoded(), by: phone, "pounds in 10")
        var clean = ten
        clean.payments[1].paysBack = nil
        try await phone.restore(clean.encoded())
        var thirteen = try await phone.export()
        let index = try #require(thirteen.payments.firstIndex { $0.id == "in" })
        thirteen.payments[index].paysBack = [LedgerPayback(payment: "out", amount: "20.00")]
        let other = try await PhoneCountingTests.backend(engine: phone.engine)
        try await other.restore(thirteen.encoded())
        #expect(try await other.ledger.payment("in")?.paysBack?.count == 1)
    }

    @Test func aStoreWithALinkThatCannotBeReadStillExportsWithoutIt() async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.ledger.add(T.file([T.row("a", "EUR", amount: "20.00")]), account: T.account, fileName: "a.csv")
        try await phone.ledger.damageLinksForTest()
        let backup = try await phone.export()
        #expect(backup.payments.count == 1 && backup.payments[0].paysBack == nil)
        let other = try await PhoneCountingTests.backend(engine: phone.engine)
        try await other.restore(backup.encoded())
        #expect(try await other.ledger.summary().payments == 1)
    }

    @Test func aBackupInAnotherCurrencyThanTheRegionsIsTaken() async throws {
        let source = try await T.open { try await full() }
        let backup = try await source.export()
        #expect(backup.homeCurrency == "GBP")
        let phone = try await PhoneCountingTests.backend(engine: source.engine)
        #expect(HomeProposal.current == .euro)
        try await phone.restore(backup.encoded())
        #expect(try await phone.export() == backup)
    }
}

private extension PhoneLedger {
    func damageLinksForTest() throws {
        for payment in try fetch(FetchDescriptor<StoredPayment>()) { payment.paybackData = Data("invalid".utf8) }
        try saveChanges()
    }
}
