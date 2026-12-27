import Foundation
import Testing
@testable import Aresium

@MainActor
struct TypedAmountOutsideTests {
    @Test(arguments: [
        ("EUR", "8.216,45 €", 8_216.45),
        ("GBP", "£6,407.3", 6_407.3),
        ("USD", "$2,814,706.92", 2_814_706.92),
        ("CHF", "CHF 4'608.25", 4_608.25),
        ("CHF", "8’106.55 CHF", 8_106.55)
    ])
    func pastingAnAmountWrittenLocally(code: String, text: String, value: Double) throws {
        let home = try #require(HomeCurrency(code))
        #expect(ReceiptAmount.read(text, currency: home) == .value(value))
        #expect(ReceiptAmount.typed(text, currency: home) == value)
    }

    @Test(arguments: [" ", "\u{00a0}", "\u{202f}"])
    func copyingThousandsFromFormattedText(gap: String) {
        #expect(ReceiptAmount.read("4\(gap)207\(gap)689,30 €") == .value(4_207_689.30))
    }

    @Test(arguments: ["38 ,65 €", "38, 65 €", "38 .65 €", "38. 65 €", "38 . 65 €"])
    func leavingSpaceBesideTheDecimalSeparator(text: String) {
        #expect(ReceiptAmount.read(text) == .value(38.65))
    }

    @Test(arguments: ["-£86.75", "+86,75 EUR", "paid USD 86.75", "86.75 CHF refund"])
    func copyingAnAmountWithSignsAndWords(text: String) {
        #expect(ReceiptAmount.read(text) == .value(86.75))
    }

    @Test(arguments: ["47.286", "47,286"])
    func typingThreeDigitsAfterASeparator(text: String) {
        for code in ["EUR", "GBP", "USD", "CHF"] {
            #expect(ReceiptAmount.read(text, currency: .digits(of: code)) == .value(47_286), "\(code)")
        }
        for code in ["KWD", "OMR"] {
            #expect(ReceiptAmount.read(text, currency: .digits(of: code)) == .value(47.286), "\(code)")
        }
    }

    @Test(arguments: ["¥4,875.25", "4.875,25 JPY"])
    func pastingYenWithAFraction(text: String) {
        let yen = HomeCurrency.digits(of: "JPY")
        #expect(ReceiptAmount.read(text, currency: yen) == .noDecimals)
        #expect(ReceiptAmount.typed(text, currency: yen) == nil)
        #expect(ReceiptAmount.read("¥4,875", currency: yen) == .value(4_875))
    }

    @Test(arguments: ["43.6017.25", "43,6017,25", "43.60 17.25", "£43.60 £17.25", "43,60 €\n17,25 €", "43 GBP 17", "43 17"])
    func addingASecondAmountToTheSameField(text: String) {
        for code in ["EUR", "JPY", "KWD"] {
            let currency = HomeCurrency.digits(of: code)
            #expect(ReceiptAmount.read(text, currency: currency) == .noNumber, "\(code)")
            #expect(ReceiptAmount.typed(text, currency: currency) == nil, "\(code)")
        }
    }

    @Test(arguments: ["18.09.2031", "09/18/2031", "+1 (202) 555-0143", "ZZ00 TEST 0000 0000 0042"])
    func pastingADatePhoneOrAccountByMistake(text: String) {
        #expect(ReceiptAmount.read(text) == .noNumber)
        #expect(ReceiptAmount.typed(text) == nil)
    }

    @Test func enteringAnAmountAtTheBillionLimit() {
        #expect(ReceiptAmount.read("$999,999,999.99") == .value(999_999_999.99))
        for text in ["1000000000", "£1,000,000,000.00", "1.000.000.000,01 €"] {
            #expect(ReceiptAmount.read(text) == .noNumber, "\(text)")
            #expect(ReceiptAmount.typed(text) == nil, "\(text)")
        }
    }

    @Test func clearingTheFieldOrLeavingItWithoutAPositiveAmount() {
        for text in ["", " \t\n", "\u{00a0}\u{202f}"] {
            #expect(ReceiptAmount.read(text) == .empty, "\(text.debugDescription)")
            #expect(ReceiptAmount.typed(text) == nil, "\(text.debugDescription)")
        }
        for text in ["CHF only", "-£", "0", "0,00 €"] {
            #expect(ReceiptAmount.read(text) == .noNumber, "\(text)")
            #expect(ReceiptAmount.typed(text) == nil, "\(text)")
        }
    }

    @Test func correctingAnInvalidCashEntryAmount() async throws {
        try await HomeTest.open("CH") {
            let home = try #require(HomeCurrency("CHF"))
            let phone = try await phone(in: home)
            let day = try #require(ReceiptDay.date(HomeTest.day))
            let entry = CashEntryModel(direction: .out, phone: phone, today: day, language: .english)
            await entry.load()
            entry.what = "Fictional stall"
            for text in ["CHF 2’407.35 CHF 26.80", "CHF 1’000’000’000.00"] {
                entry.amountText = text
                #expect(!entry.canSave, "\(text)")
                #expect(entry.draft() == nil, "\(text)")
            }

            entry.amountText = "CHF 2’407.35"
            #expect(entry.canSave)
            let saved = try #require(await entry.save())
            #expect(saved.total == "2407.35")
            #expect(saved.currency == "CHF")
        }
    }

    @Test func typingBehindAPrefilledReceiptTotal() async throws {
        let phone = try await phone(in: .euro)
        let check = ReceiptCheckModel(reading: reading(currency: "EUR"), phone: phone, home: .euro, language: .english)
        await check.load()
        #expect(check.canSave)
        #expect(check.totalText == "43.60")

        check.totalText += "17.25"
        #expect(!check.canSave)
        #expect(check.draft() == nil)

        check.totalText = "17,25 €"
        #expect(check.canSave)
        #expect(check.draft()?.total == 17.25)
    }

    @Test func correctingTheHomeCostOfAForeignCashReceipt() async throws {
        try await HomeTest.open {
            let home = HomeTest.pounds
            let phone = try await phone(in: home)
            let check = ReceiptCheckModel(reading: reading(currency: "CHF"), phone: phone, home: home, language: .english)
            await check.load()
            check.method = .cash
            #expect(check.needsHomeAmount)

            check.homeText = "£36.80 £32.45"
            #expect(!check.canSave)
            #expect(await check.save() == nil)

            check.homeText = "£36. 80"
            #expect(check.canSave)
            let draft = try #require(check.draft())
            #expect(draft.total == 43.60)
            #expect(draft.receipt().euroAmount == "36.80")
            #expect(draft.homeAmountCurrency == "GBP")
        }
    }

    @Test func replacingThePrefilledRepaymentShare() async throws {
        try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
            try await HomeTest.open {
                let home = HomeTest.pounds
                let phone = try await PhoneCountingTests.backend(chosen: ["groceries", "other"])
                let rows = [HomeTest.row("shared-meal", "GBP", amount: "-44.50"),
                            HomeTest.row("friend-share", "GBP", name: "Fictional Friend", amount: "22.25")]
                _ = try await phone.ledger.add(HomeTest.file(rows), account: HomeTest.account, fileName: "shares.csv", home: home)
                try await phone.refresh()
                let store = DashboardStore(phone: phone)
                await store.reload()
                let expense = try #require(store.dashboard?.transactions.first { $0.amount == -44.50 })
                let page = store.transactionDetailStore(for: expense)
                await page.load()
                await page.paybacks.load()
                page.paybacks.begin(detail: try #require(page.detail))
                let share = try #require(page.paybacks.window)
                await share.load()
                share.toggle(try #require(share.suggestions?.first))
                share.next()
                #expect(share.canConfirm)

                share.amountText = "£8.25 £4.50"
                #expect(!share.canConfirm)

                share.amountText = "£8,25"
                #expect(share.canConfirm)
                #expect(await share.confirm())
                #expect(store.dashboard?.total.expense == 36.25)
            }
        }
    }

    @Test func renamingACashEntryWithAnOversizedStoredAmount() async throws {
        let phone = try await phone(in: .euro)
        let before = LedgerReceipt(id: "cash-gift", date: HomeTest.day, time: nil, shop: "Fictional giver",
                                   total: "1250000000.75", currency: "EUR", euroAmount: nil, method: .cash,
                                   category: nil, categorySource: .none, rows: [], from: "text", paymentID: nil,
                                   created: .distantPast, direction: .in, kind: .manual)
        try await phone.ledger.addReceipt(before)
        let stored = try #require(try await phone.receipt(before.id))
        let entry = CashEntryModel(editing: stored, phone: phone, language: .english)
        await entry.load()
        entry.what = "Fictional neighbour"
        #expect(entry.canSave)
        _ = try #require(await entry.save())

        let saved = try #require(try await phone.receipt(before.id))
        #expect(saved.shop == "Fictional neighbour")
        #expect(saved.total == before.total)
    }

    @Test func renamingAReceiptWithUnusualStoredAmountText() async throws {
        let phone = try await phone(in: .euro)
        let before = LedgerReceipt(id: "foreign-slip", date: HomeTest.day, time: nil, shop: "Fictional cafe",
                                   total: "0047.5", currency: "CHF", euroAmount: "52.700", method: .cash,
                                   category: nil, categorySource: .none, rows: [], from: "text", paymentID: nil,
                                   created: .distantPast, homeAmountCurrency: "EUR")
        try await phone.ledger.addReceipt(before)
        let stored = try #require(try await phone.receipt(before.id))
        let check = ReceiptCheckModel(editing: stored, phone: phone, home: .euro, language: .english)
        await check.load()
        check.shop = "Fictional bakery"
        #expect(check.canSave)
        #expect(await check.save() == .updated)

        let saved = try #require(try await phone.receipt(before.id))
        #expect(saved.shop == "Fictional bakery")
        #expect(saved.total == before.total)
        #expect(saved.euroAmount == before.euroAmount)
    }

    private func phone(in home: HomeCurrency) async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.ledger.setHomeCurrency(home)
        return phone
    }

    private func reading(currency: String) -> ReceiptReading {
        ReceiptReading(shop: "Fictional cafe", date: HomeTest.day, total: 43.60, currency: currency, method: .card,
                       from: "text", rows: [], sure: .init(shop: true, date: true, total: true, method: true), currencySource: .stated)
    }
}
