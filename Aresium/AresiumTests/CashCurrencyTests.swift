import Foundation
import Testing
@testable import Aresium

extension HomeTest {
    /// The store an earlier build made (`EuroPathStore`), with that build's cash entries and typed balance, all in euros.
    /// The caller removes `storage.root`.
    static func oldStore() async throws -> (phone: PhoneBackend, storage: PhoneStorage) {
        let storage = PhoneTest.storage()
        try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/ledger-v10.store")
        try FileManager.default.copyItem(at: fixture, to: storage.storeURL)
        let phone = PhoneBackend(ledger: try await opened(storage), engine: try PhoneTest.engine(), defaults: PhoneTest.defaults())
        phone.today = { "2025-10-30" }
        try await phone.load()
        return (phone, storage)
    }
}

/// A cash entry's currency: the home currency for a new one, its own for a saved one.
@MainActor
struct CashCurrencyTests {
    private typealias T = HomeTest
    private static let yen = HomeCurrency("JPY")!, francs = HomeCurrency("CHF")!

    private func phone(_ home: HomeCurrency) async throws -> PhoneBackend {
        let phone = try await PhoneTest.backend(chosen: ["groceries", "cash", "eating-out", "salary"])
        _ = try await phone.ledger.setHomeCurrency(home)
        return phone
    }

    private func window(_ phone: PhoneBackend, _ direction: ReceiptDirection = .out,
                        language: AppLanguage = .english) async throws -> CashEntryModel {
        let window = CashEntryModel(direction: direction, phone: phone, today: try #require(ReceiptDay.date("2025-10-20")), language: language)
        await window.load()
        return window
    }

    private func edit(_ id: String, in phone: PhoneBackend, language: AppLanguage = .english) async throws -> CashEntryModel {
        let window = CashEntryModel(editing: try #require(try await phone.receipt(id)), phone: phone, language: language)
        await window.load()
        return window
    }

    private func stored(_ total: String, _ currency: String, id: String = "entry", cost: String? = nil, in costCurrency: String? = nil,
                        direction: ReceiptDirection = .out, paidFrom: String? = nil, created: Double = 1_000) -> LedgerReceipt {
        LedgerReceipt(id: id, date: "2025-10-18", time: nil, shop: "Fictional kiosk", total: total, currency: currency, euroAmount: cost,
                      method: .cash, category: nil, categorySource: .none, rows: [], from: "text", paymentID: nil,
                      created: Date(timeIntervalSince1970: created), direction: direction, kind: .manual, paidFrom: paidFrom,
                      homeAmountCurrency: costCurrency)
    }

    // MARK: a new entry

    @Test(arguments: [("EUR", "0.00", "0,00", "12.50"), ("GBP", "0.00", "0,00", "12.50"), ("CHF", "0.00", "0,00", "12.50"),
                      ("JPY", "0", "0", "1200")])
    func aNewEntryIsInTheHomeCurrency(code: String, english: String, german: String, typed: String) async throws {
        try await T.open {
            let home = try #require(HomeCurrency(code))
            let phone = try await phone(home)
            let window = try await window(phone)
            #expect(window.currency == code && window.digits == home && window.amountText.isEmpty)
            #expect(ReceiptAmount.placeholder(currency: window.digits, language: .english) == english)
            #expect(ReceiptAmount.placeholder(currency: window.digits, language: .german) == german)
            #expect(window.missing == "Type the amount." && window.hint == nil)
            window.amountText = typed
            window.what = "Fictional kiosk"
            let saved = try #require(await window.save())
            #expect(saved.currency == code && saved.totalValue == Double(typed) && saved.euroAmount == nil && saved.homeAmountCurrency == nil)
            #expect(try await phone.receipt(saved.id) == saved)
            #expect(try await phone.dashboard().total.expense == Double(typed), "it counts")
            let again = try await edit(saved.id, in: phone)
            #expect(again.currency == code && again.amountText == typed && !again.hasChanges && again.canSave)
        }
    }

    /// The first entry of a new store settles its home; the window shows that currency before.
    @Test func theFirstEntryOfANewStoreIsInTheProposedCurrency() async throws {
        try await T.open {
            let phone = try await PhoneTest.backend(chosen: ["groceries"])
            #expect(try await phone.ledger.homeCurrency() == nil && HomeCurrency.current == .euro)
            let window = try await window(phone)
            #expect(window.currency == "GBP")
            window.amountText = "5"
            #expect(try #require(await window.save()).currency == "GBP")
            #expect(try await phone.ledger.homeCurrency() == T.pounds)
        }
    }

    @Test func decimalsAreRefusedInACurrencyWithoutThem() async throws {
        try await T.open("JP") {
            let phone = try await phone(Self.yen)
            let window = try await self.window(phone), german = try await self.window(phone, language: .german)
            window.amountText = "12.50"
            german.amountText = "12,50"
            #expect(window.hint == "JPY has no decimals." && !window.canSave && window.draft() == nil)
            #expect(german.hint == "JPY hat keine Nachkommastellen.")
            window.amountText = "abc"
            #expect(window.hint == "Type the amount.")
            window.amountText = "1,200"
            #expect(window.missing == nil && window.amount == 1_200)
        }
    }

    // MARK: a saved entry

    @Test(.enabled(if: HomeTest.isRecorded("ledger-v10.store")))
    func theEntriesOfAnOldStoreKeepTheirEurosUnderPounds() async throws {
        try await T.open {
            let (phone, storage) = try await T.oldStore()
            defer { try? FileManager.default.removeItem(at: storage.root) }
            let before = try #require(try await phone.receipts().first { $0.shop == "Flohmarkt am Lehmwinkel" })
            let source = try #require(before.paidFrom)
            #expect(before.total == "22.40" && before.currency == "EUR")
            // In euros it is offered the withdrawal it was paid from.
            let euros = try await edit(before.id, in: phone)
            #expect(euros.offersPaidFrom && euros.sources?.contains { $0.id == source } == true)
            _ = try await phone.setHomeCurrency(T.pounds)

            // Its name, through the page's Edit: all else stays, the source it was paid from too.
            let page = ReceiptPageModel(id: before.id, phone: phone) {}
            await page.load()
            #expect(!page.hasPaidFrom && page.movement == nil)
            await page.beginEdit()
            guard case .entry(let window)? = page.editing?.phase else { Issue.record("no entry window"); return }
            #expect(window.currency == "EUR" && window.amountText == "22.40" && !window.hasChanges)
            #expect(!window.offersPaidFrom && window.sources == [])
            window.what = "Fictional market"
            await page.saveEntry(window)
            var expected = before
            expected.shop = "Fictional market"
            #expect(try await phone.receipt(before.id) == expected)

            // Its amount: still in euros.
            let amount = try await edit(before.id, in: phone)
            amount.amountText = "23"
            _ = try #require(await amount.save())
            expected.total = "23.00"
            #expect(try await phone.receipt(before.id) == expected)

            // A new one is in pounds, and the Cash page has only that.
            let new = try await self.window(phone)
            #expect(new.currency == "GBP")
            new.amountText = "8"
            let added = try #require(await new.save())
            #expect(added.currency == "GBP")
            let dashboard = try await phone.dashboard()
            #expect(dashboard.cash?.movements.map(\.id) == [added.id] && dashboard.total.expense == 8)

            // Every entry can be found in the list of receipts, and back in euros the old ones count again.
            #expect(try await phone.receipts().contains { $0.id == before.id })
            _ = try await phone.setHomeCurrency(.euro)
            let movements = try #require(try await phone.dashboard().cash?.movements)
            #expect(movements.first { $0.id == before.id }?.paidFrom == [source])
            #expect(movements.first { $0.id == before.id }?.amount == -23 && !movements.contains { $0.id == added.id })
        }
    }

    /// Whatever a backup holds goes back as it is, until the person types another amount.
    @Test(arguments: [("12.5", "chf", nil, nil), ("12.50", "JPY", nil, nil), ("1.234", "BHD", nil, nil), ("100.00", "CHF", "90.0", nil),
                      ("100.00", "CHF", "80.00", "GBP")] as [(String, String, String?, String?)])
    func aNewNameLeavesTheStoredAmountAlone(total: String, currency: String, cost: String?, costCurrency: String?) async throws {
        try await T.open {
            for home in [HomeCurrency.euro, T.pounds, Self.yen] {
                let phone = try await phone(home)
                let before = stored(total, currency, cost: cost, in: costCurrency, direction: .in)
                try await phone.ledger.addReceipt(before)
                let window = try await edit("entry", in: phone)
                #expect(window.currency == currency.uppercased() && !window.hasChanges && window.canSave, "under \(home.code)")
                window.what = "Fictional friend"
                _ = try #require(await window.save())
                var expected = before
                expected.shop = "Fictional friend"
                #expect(try await phone.receipt("entry") == expected, "under \(home.code)")
                // The same amount written another way is no change; another amount is, and what the old one cost goes.
                let again = try await edit("entry", in: phone)
                again.amountText = "77"
                #expect(again.hasChanges)
                _ = try #require(await again.save())
                let changed = try #require(try await phone.receipt("entry"))
                #expect(changed.total == "77.00" && changed.currency == currency && changed.euroAmount == nil && changed.homeAmountCurrency == nil)
            }
        }
    }

    /// An old amount with decimals in a currency that has none stays in sight, and a new one can't have them.
    @Test func anOldYenAmountShowsItsDecimals() async throws {
        let phone = try await phone(.euro)
        try await phone.ledger.addReceipt(stored("12.50", "JPY"))
        let window = try await edit("entry", in: phone)
        #expect(window.amountText == "12.50" && window.missing == nil)
        window.amountText = "12,50"
        #expect(!window.hasChanges && window.missing == nil, "the same amount")
        window.amountText = "12.60"
        #expect(window.missing == "JPY has no decimals.")
        window.amountText = "13"
        #expect(window.missing == nil && window.hasChanges)
    }

    /// Dinars have three decimals: they are typed, saved and shown again with them.
    @Test func threeDecimalsAreKept() async throws {
        let phone = try await phone(.euro)
        try await phone.ledger.addReceipt(stored("1.250", "KWD"))
        let window = try await edit("entry", in: phone)
        #expect(window.amountText == "1.250" && !window.hasChanges)
        window.amountText = "12.345"
        #expect(window.hasChanges && window.canSave)
        #expect(try #require(await window.save()).total == "12.345")
        let again = try await edit("entry", in: phone)
        #expect(again.amountText == "12.345" && !again.hasChanges && again.amount == 12.345)
        again.amountText = "12345"
        #expect(again.hasChanges && again.amount == 12_345)
    }

    /// An entry's currency can't be chosen in its window. When the home currency changed meanwhile, an entry in dinars stays
    /// one, and a new one, typed before the store was read, stays the amount that was typed.
    @Test func anotherHomeCurrencyChangesNoAmount() async throws {
        let phone = try await phone(.euro)
        try await phone.ledger.addReceipt(stored("12.34", "KWD"))
        let new = CashEntryModel(phone: phone, home: .euro, today: try #require(ReceiptDay.date("2025-10-20")), language: .english)
        new.amountText = "12.34"
        _ = try await phone.ledger.setHomeCurrency(T.pounds)
        await new.load()
        #expect(new.currency == "GBP" && new.amount == 12.34)
        let window = try await edit("entry", in: phone)
        #expect(window.currency == "KWD" && window.amountText == "12.340" && window.amount == 12.34 && !window.hasChanges)
        window.what = "Fictional friend"
        #expect(try #require(await window.save()).total == "12.34")
    }

    // MARK: Paid from

    @Test func onlyWhatCountsAtHomeIsPaidFromASource() async throws {
        try await T.open {
            let phone = try await phone(T.pounds)
            let gift = try await phone.addCashEntry(CashEntryDraft(direction: .in, amount: 50, date: "2025-10-10", what: "Fictional friend",
                                                                   currency: "GBP"))
            try await phone.ledger.addReceipt(stored("20.00", "EUR"))
            try await phone.ledger.addReceipt(stored("20.00", "EUR", id: "costed", cost: "17.00", in: "GBP"))
            for (id, offered) in [("entry", false), ("costed", true)] {
                let page = ReceiptPageModel(id: id, phone: phone) {}
                await page.load()
                #expect(page.home == T.pounds && page.hasPaidFrom == offered, "\(id)")
                let window = try await edit(id, in: phone)
                #expect(window.offersPaidFrom == offered && window.sources?.map(\.id) == (offered ? [gift.id] : []), "\(id)")
            }
            await #expect(throws: LedgerError.notFound) { try await phone.setPaidFrom("entry", to: gift.id) }
            #expect(try await phone.receipt("entry")?.paidFrom == nil)
            try await phone.setPaidFrom("costed", to: gift.id)
            #expect(try await phone.dashboard().cash?.movements.first { $0.id == gift.id }?.left == 33)
        }
    }

    // MARK: backup

    @Test func entriesInTwoCurrenciesComeBack() async throws {
        try await T.open {
            let source = try await phone(T.pounds)
            try await source.ledger.addReceipt(stored("22.40", "EUR", id: "euros"))
            try await source.ledger.addReceipt(stored("8.00", "GBP", id: "pounds", created: 2_000))
            let backup = try await source.export()
            let phone = try await PhoneTest.backend()
            try await phone.restore(backup.encoded())
            #expect(try await phone.export().receipts == backup.receipts && backup.receipts.count == 2)
            let codes = Dictionary(uniqueKeysWithValues: try await phone.receipts().map { ($0.id, $0.currency) })
            #expect(codes == ["euros": "EUR", "pounds": "GBP"])
            #expect(try await phone.dashboard().total.expense == 8)
            #expect(try await edit("euros", in: phone).currency == "EUR")
        }
    }
}
